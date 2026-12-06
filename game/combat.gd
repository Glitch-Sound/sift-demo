extends RefCounted
## 行動を一刻みずつ実行し、描画と独立した戦闘ログを返す。

const Targets := preload("res://game/protocol_targets.gd")
const Modules := preload("res://game/combat_modules.gd")

const SUPPORT_PREFIX := "support:"
const ACTIONS := {"guard":"防御", "heal":"回復"}
const GEAR_PREFIX := "gear:"
const LOW_HP_TRIGGER := "ally_hp_cross_below"
const DOWN_TRIGGER := "ally_down"
const TRIGGER_SURCHARGE := 1
const TRIGGER_STATUSES := {"ally_status_burn":"burn","ally_status_shock":"shock","ally_status_virus":"virus","ally_status_delay":"delay"}
const TRIGGER_STATUS_NAMES := Modules.STATUS_NAMES
const ENEMY_ATTACK := "enemy_attack"
const RESULTS := {"win":"勝利", "escape":"敵逃走", "wipe":"全滅", "retreat":"逃走"}
const ACTION_RANK_LIMIT := 5
const UNIT_STAT_MAX := 100
const UNIT_ROLE_NAMES := {"balanced":"バランス","tank":"タンク","support":"サポート","attacker":"アタッカー"}
const DEFAULT_CYB_RULES := {"status_base":78,"support_base":80,"effect_gain":22,"damage_gain":0.03,"heal_gain":0.06,"disadvantage_relief":0.05}
const UNIT_STAT_KEYS := ["hp","attack","armor","speed","cyb"]

var data: Dictionary
var allies: Array
var enemies: Array
var maintenance: int
var result := ""
var opening_seconds := 0.0
var retreat_failed := false
var _retreat_round := 0
var round_number := 1
var history: Array = []
var metrics := {}
var executed := {}
var passed := {}
var triggered := {}
var _gear_names: Dictionary
var _order: Array = []
var _cursor := 0
var _due_action := {}
var _pending_triggers: Array[Dictionary] = []
var _triggered_this_round := {}
var _round_changed := false
var _retryable_stall := false
var _dry_rounds := 0
var _rng: RandomNumberGenerator
var _free_energy: bool

## 戦闘設定、両陣営の初期状態、現在のエネルギーとギアの表示名を受け取る。
func _init(config: Dictionary, players: Array, opponents: Array, reserve: int, gear_names := {}, rng: RandomNumberGenerator = null, free_energy := false) -> void:
	data = config
	_rng = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		_rng.seed = int(data.get("seed",0))
	_gear_names = gear_names.duplicate()
	allies = players.duplicate(true)
	enemies = opponents.duplicate(true)
	maintenance = reserve
	_free_energy = free_energy
	_prepare_side(allies,"ally")
	_prepare_side(enemies,"enemy")
	for actor in allies:
		metrics[actor.key] = {"name":actor.name,"damage":0,"taken":0,"healing":0}
		executed[actor.key] = {}
		passed[actor.key] = {}
		triggered[actor.key] = 0
	_start_round()

## 双方が生存し、現在のラウンドで未試行なら逃走できる。
func can_retreat() -> bool:
	return result.is_empty() and _retreat_round != round_number and not _living(allies).is_empty() and not _living(enemies).is_empty()

## 生存中の稼働ユニットの平均SPDを反映した逃走成功率を百分率で返す。
func retreat_chance() -> float:
	var living := _living(allies)
	var speed := 0
	for actor in living:
		speed += _stat(actor,"speed")
	var tuning: Dictionary = data.get("retreat",{})
	return clampf(float(tuning.get("base_percent",75)) + minf(100.0,float(speed) / maxi(1,living.size())) * float(tuning.get("spd_percent_per_point",0.15)),0.0,100.0)

## 0以上100未満の抽選値で逃走を判定する。失敗時も戦闘状態は試行記録以外変えない。
func try_retreat(roll: float) -> bool:
	if not can_retreat():
		return false
	_retreat_round = round_number
	var chance := retreat_chance()
	retreat_failed = chance < 100.0 and roll >= chance
	if not retreat_failed:
		_pending_triggers.clear()
		result = "retreat"
	return not retreat_failed

## 攻撃ログや被害を加えず、開発者モードの勝利として結果を返せる状態にする。
func skip_as_victory() -> void:
	_pending_triggers.clear()
	for enemy in enemies:
		enemy.hp = 0
	result = "win"

## 戦闘を1行動または1順番だけ進める。決着のみなら空の辞書を返す。
func step() -> Dictionary:
	var interrupt := _next_trigger()
	if not interrupt.is_empty():
		history.append(interrupt)
		return interrupt
	while result.is_empty():
		if _living(enemies).is_empty():
			result = "win"
			break
		if _living(allies).is_empty():
			result = "wipe"
			break
		if _cursor >= _order.size() and _due_action.is_empty():
			_dry_rounds = 0 if _round_changed else _dry_rounds + 1
			if not _round_changed and (not _retryable_stall or _dry_rounds >= int(data.reliability.dry_round_limit)):
				result = "escape"
				break
			round_number += 1
			_start_round()
		var actor: Dictionary
		if _due_action.is_empty():
			actor = _order[_cursor]
			_cursor += 1
			if actor.hp <= 0:
				continue
			var tick := _tick_damage(actor)
			if not tick.is_empty():
				if actor.hp > 0:
					_due_action = actor
				history.append(tick)
				return tick
		else:
			actor = _due_action
			_due_action = {}
			if actor.hp <= 0:
				continue
		actor.guard = false
		var event := _attempt(actor)
		_expire_status_turn(actor)
		history.append(event)
		if event.kind == "pass" and actor.team == "ally":
			_record_pass(actor.key, event.skips)
		return event
	return {}

## 発動名を表示用に変換する。固有技能は調整データの名前を使う。
static func action_name(action: String, config: Dictionary) -> String:
	if action.begins_with("skill:"):
		var skill: Dictionary = config.skills.get(action.trim_prefix("skill:"), {})
		return skill.get("name", action)
	if action == ENEMY_ATTACK:
		return "攻撃"
	if action == GEAR_PREFIX:
		return "攻撃ギア未設定"
	return ACTIONS.get(action, action)

## 判定対象を表示用に変換する。回復の閾値は調整値に合わせる。
static func target_name(target: String, config: Dictionary) -> String:
	return Targets.name_for(target,int(config.low_hp_percent))

## 発動と設定に共通する条件名。condition は条件IDで、省略時は味方HPの閾値。
static func trigger_condition_name(config: Dictionary, condition := LOW_HP_TRIGGER) -> String:
	var family := trigger_family(condition)
	if family == LOW_HP_TRIGGER:
		return "味方 HP が %d%% 未満になった瞬間" % trigger_threshold(config,condition)
	if family == DOWN_TRIGGER:
		return "味方が戦闘不能になった瞬間"
	if TRIGGER_STATUSES.has(family):
		return "味方に%sが付いた瞬間" % TRIGGER_STATUS_NAMES[TRIGGER_STATUSES[family]]
	return condition

static func trigger_conditions() -> Array:
	return [LOW_HP_TRIGGER] + TRIGGER_STATUSES.keys() + [DOWN_TRIGGER]

static func trigger_family(condition: String) -> String:
	if condition == LOW_HP_TRIGGER:
		return condition
	if condition.begins_with(LOW_HP_TRIGGER + ":") and Targets.key_for("low:" + condition.trim_prefix(LOW_HP_TRIGGER + ":")) == "low":
		return LOW_HP_TRIGGER
	return condition if condition == DOWN_TRIGGER or TRIGGER_STATUSES.has(condition) else ""

static func trigger_threshold(config: Dictionary, condition: String) -> int:
	return int(config.trigger_hp_percent) if condition == LOW_HP_TRIGGER else int(condition.get_slice(":",1))

static func trigger_actions_for(config: Dictionary, skills: Array, condition: String) -> Array:
	var family := trigger_family(condition)
	if family == LOW_HP_TRIGGER:
		return ["heal"]
	var effect := "revive" if family == DOWN_TRIGGER else ("cleanse" if TRIGGER_STATUSES.has(family) else "")
	if effect.is_empty():
		return []
	return skills.filter(func(key): return config.skills.get(key,{}).get("effect","") == effect).map(func(key): return "skill:" + key)

static func trigger_cost(config: Dictionary, action: String) -> int:
	var base: int = int(config.field_heal.cost) if action == "heal" else int(config.skills.get(action.trim_prefix("skill:"),{}).get("cost",0))
	return base + TRIGGER_SURCHARGE

## ユニットごとの実行上位を返す。同じ回数の内容は、最初に実行した順に並ぶ。
func action_rankings() -> Dictionary:
	var ranked := {}
	for actor in allies:
		ranked[actor.key] = _ranked_actions_for(actor)
	return ranked

func _ranked_actions_for(actor: Dictionary) -> Array:
	var counts := {}
	for event in history:
		if event.team != "ally" or event.actor_key != actor.key or event.kind in ["pass","status"]:
			continue
		if event.get("source") == "trigger":
			var trigger := ["trigger",event.condition,event.action]
			if not counts.has(trigger):
				var content := "%s → %s" % [trigger_condition_name(data,event.condition),
					_gear_names.get(event.action,action_name(event.action,data))]
				counts[trigger] = {"source":"trigger","content":content,"count":0,"first_seen":counts.size()}
			counts[trigger].count += 1
		else:
			var line_number := int(event.line)
			if not counts.has(line_number):
				var rule: Dictionary = actor.lines[line_number-1]
				var content := _protocol_content(rule.target,event.action)
				counts[line_number] = {"source":"protocol","line":line_number,"content":content,"count":0,"first_seen":counts.size()}
			counts[line_number].count += 1
	var ranked := counts.values()
	ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.first_seen < b.first_seen if a.count == b.count else a.count > b.count)
	return ranked.slice(0,ACTION_RANK_LIMIT)

func _prepare_side(side: Array, team: String) -> void:
	for index in side.size():
		var actor: Dictionary = side[index]
		actor.team = team
		actor.seat = index
		actor.guard = false
		actor.statuses = {}
		actor.modifiers = {}

func _start_round() -> void:
	_order = _living(allies) + _living(enemies)
	_order.sort_custom(_acts_before)
	for actor in _order:
		for key in actor.modifiers.keys():
			if int(actor.modifiers[key].expires) <= round_number:
				actor.modifiers.erase(key)
	_cursor = 0
	_round_changed = _has_pending_damage()
	_retryable_stall = false
	_triggered_this_round.clear()

func _acts_before(a: Dictionary,b: Dictionary) -> bool:
	var a_speed := _stat(a,"speed")
	var b_speed := _stat(b,"speed")
	if a_speed != b_speed:
		return a_speed > b_speed
	if a.team != b.team:
		return a.team == "ally"
	return a.seat < b.seat

func _refresh_pending_order() -> void:
	var pending := _order.slice(_cursor)
	pending.sort_custom(_acts_before)
	_order = _order.slice(0,_cursor) + pending

func _living(side: Array) -> Array:
	return side.filter(func(actor: Dictionary) -> bool: return int(actor.hp) > 0)

func _distance(a: Dictionary, b: Dictionary) -> int:
	return absi(int(a.row) - int(b.row)) + 1

func _choose_targets(actor: Dictionary, rule: String, effect: Dictionary, action: String) -> Dictionary:
	var key := Targets.key_for(rule)
	var info: Dictionary = Targets.definitions().get(key,{})
	if info.is_empty():
		return {"targets":[],"reason":"対象なし"}
	var special: String = Targets.SPECIAL.get(key,"")
	if not special.is_empty() and special != effect.get("pattern",effect.get("effect","")):
		return {"targets":[],"reason":"対応するモジュールなし"}
	var friendly: bool = info.side == "ally"
	var side := allies if (actor.team == "ally") == friendly else enemies
	var candidates := []
	var rejection := ""
	for target: Dictionary in side:
		if (int(target.hp) == 0) != (info.op == "down"):
			continue
		if not _matches_target(actor,target,rule,info,effect):
			continue
		var reason := _cannot_act(actor,target,rule,action,effect)
		if reason.is_empty():
			candidates.append(target)
		elif rejection.is_empty():
			rejection = reason
	if candidates.is_empty():
		return {"targets":[],"reason":rejection if not rejection.is_empty() else _cannot_act(actor,{},key,action,effect)}
	if info.op == "strip":
		var strip := _best_strip(candidates,info.arg)
		return {"targets":strip,"reason":"並んだ敵なし" if strip.is_empty() else ""}
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var left := _rank_target(actor,a,info)
		var right := _rank_target(actor,b,info)
		return left < right if left != right else a.seat < b.seat)
	return {"targets":[candidates[0]],"reason":""}

func _matches_target(actor: Dictionary, target: Dictionary, rule: String, info: Dictionary, effect: Dictionary) -> bool:
	match info.op:
		"self":
			return actor == target
		"threshold":
			return int(target.hp) * 100 < int(target.max_hp) * Targets.threshold(rule,int(data.low_hp_percent))
		"weak", "resist":
			var attribute: String = effect.get("attribute","") if info.arg == "weapon" else info.arg
			var ratio := Modules.multiplier(attribute,target.get("armor_attribute",""),data.get("combat_modules",{}))
			return ratio > 1.0 if info.op == "weak" else ratio < 1.0
		"state_on", "state_off":
			return target.statuses.has(info.arg) == (info.op == "state_on")
	return true

func _rank_target(actor: Dictionary, target: Dictionary, info: Dictionary) -> float:
	match info.op:
		"distance":
			return float(_distance(actor,target) * (-1 if info.arg == "max" else 1))
		"size":
			var size: Vector2i = target.get("formation_size",Vector2i(2,2))
			return float(size.x * size.y * (-1 if info.arg == "max" else 1))
		"threshold", "hp_ratio":
			return float(target.hp) / float(target.max_hp)
		"stat_min", "stat_max":
			var value := int(target.hp) if info.arg == "hp" else _stat(target,info.arg)
			return float(-value if info.op == "stat_max" else value)
	return 0.0

func _best_strip(candidates: Array, direction: String) -> Array:
	var lines := {}
	for target: Dictionary in candidates:
		var point: Vector2i = target.get("formation_cell",Vector2i(0,int(target.row)*2))
		var size: Vector2i = target.get("formation_size",Vector2i(2,2))
		var first := point.y if direction == "row" else point.x
		var length := size.y if direction == "row" else size.x
		for lane in range(first,first+length):
			if not lines.has(lane):
				lines[lane] = []
			lines[lane].append(target)
	var lanes := lines.keys()
	lanes.sort()
	var best := []
	for lane in lanes:
		if lines[lane].size() >= 2 and lines[lane].size() > best.size():
			best = lines[lane]
	return best

func _effect(actor: Dictionary, action: String) -> Dictionary:
	match action:
		ENEMY_ATTACK:
			return {"effect":"attack","power":actor.attack_power,"cost":0,"rate_key":"enemy","attribute":actor.get("attack_attribute",""),"status":actor.get("attack_status","")}
		"guard":
			return {"effect":"guard","power":0,"cost":0}
		"heal":
			return {"effect":"heal","power":data.field_heal.power,"cost":data.field_heal.cost}
	if action.begins_with(GEAR_PREFIX) and actor.gear_attacks.has(action):
		var profile: Dictionary = actor.get("weapon_profiles",{}).get(action,{})
		var effect := {"effect":"attack","power":actor.gear_attacks[action],"cost":0,"rate_key":"weapon"}
		effect.merge(profile,true)
		return effect
	if action.begins_with(SUPPORT_PREFIX) and actor.get("support_actions",{}).has(action):
		var support: Dictionary = actor.support_actions[action].duplicate()
		support.effect = "support"
		return support
	if action.begins_with("skill:"):
		var key := action.trim_prefix("skill:")
		if actor.skills.has(key):
			var effect: Dictionary = data.skills[key].duplicate()
			effect.rate_key = "attack_skill" if effect.effect == "attack" else "heal"
			effect.power = int(effect.power) + int(actor.get("skill_power_bonus",{}).get(key,0))
			return effect
	return {}

func _cannot_act(actor: Dictionary, target: Dictionary, target_rule: String, action: String, effect: Dictionary) -> String:
	if target.is_empty():
		return "範囲内に敵なし" if target_rule == "enemy" and int(effect.get("reach",0)) > 0 else ("瀕死の味方なし" if target_rule == "low" else "対象なし")
	if effect.is_empty():
		if action.begins_with(GEAR_PREFIX):
			return "攻撃ギア未設定" if action == GEAR_PREFIX else "攻撃ギア未採用"
		return "サポート未採用" if action.begins_with(SUPPORT_PREFIX) else "スキル未採用"
	match effect.effect:
		"attack":
			if target.team == actor.team:
				return "攻撃は敵のみ"
			if int(effect.get("reach",0)) > 0 and _distance(actor,target) > int(effect.reach):
				return "範囲内に敵なし"
		"support":
			if (int(effect.amount) > 0) != (actor.team == target.team):
				return "サポートの対象外"
			var current: Dictionary = target.modifiers.get(_modifier_key(effect),{})
			if not current.is_empty() and absi(int(current.amount)) >= absi(int(effect.amount)):
				return "同等以上の効果が適用中"
		"guard":
			if target != actor:
				return "防御は自身のみ"
		"cleanse":
			if target.team != actor.team or target.hp <= 0 or not target.statuses.has(effect.get("status","")):
				return "解除できる状態なし"
			if not _free_energy and maintenance < int(effect.cost):
				return "エネルギー不足"
		"heal", "revive":
			if target.team != actor.team:
				return "回復は味方のみ"
			if effect.effect == "revive" and target.hp > 0:
				return "戦闘不能の味方なし"
			if target.hp >= target.max_hp:
				return "HP満タン"
			if not _free_energy and maintenance < int(effect.cost):
				return "エネルギー不足"
	return ""

func _attempt(actor: Dictionary) -> Dictionary:
	var event := {"kind":"pass","actor":actor.name,"actor_key":actor.key,"team":actor.team,"round":round_number,
		"target":"","line":0,"action":"","damage":0,"heal":0,"spend":0,"skips":[]}
	if actor.lines.is_empty():
		_add_skip(event, 0, {}, "", "", "設定行なし")
	for index in actor.lines.size():
		var line: Dictionary = actor.lines[index]
		var effect := _effect(actor, line.action)
		var selection := _choose_targets(actor,line.target,effect,line.action)
		if not selection.reason.is_empty():
			_add_skip(event, index + 1, {}, line.target, line.action, selection.reason)
			continue
		var targets: Array = selection.targets
		event.kind = effect.effect
		event.target = "、".join(targets.map(func(target): return target.name))
		event.line = index + 1
		event.action = line.action
		if targets.size() > 1:
			_apply_strip(actor,targets,effect,event)
		else:
			var target: Dictionary = targets[0]
			_apply(actor, target, effect, event)
		if actor.team == "ally":
			var label := _line_label(event.line, line.target, line.action)
			executed[actor.key][label] = executed[actor.key].get(label, 0) + 1
		break
	return event

func _queue_hp_trigger(target: Dictionary, previous_hp: int) -> void:
	if target.team == "ally" and previous_hp > int(target.hp):
		_pending_triggers.append({"target":target,"previous_hp":previous_hp,"hp":target.hp,
			"family":DOWN_TRIGGER if target.hp == 0 else LOW_HP_TRIGGER,"owner":0})

func _trigger_matches(entry: Dictionary, condition: String) -> bool:
	var family := trigger_family(condition)
	if family != entry.family:
		return false
	var target: Dictionary = entry.target
	if family == LOW_HP_TRIGGER:
		var boundary := int(target.max_hp) * trigger_threshold(data,condition)
		return target.hp > 0 and int(entry.previous_hp)*100 >= boundary and int(entry.hp)*100 < boundary and int(target.hp)*100 < boundary
	if family == DOWN_TRIGGER:
		return target.hp == 0
	return target.hp > 0 and target.statuses.has(TRIGGER_STATUSES[family])

func _next_trigger() -> Dictionary:
	while not _pending_triggers.is_empty():
		var entry: Dictionary = _pending_triggers.front()
		if int(entry.owner) >= allies.size():
			_pending_triggers.pop_front()
			continue
		var actor: Dictionary = allies[entry.owner]
		entry.owner += 1
		if actor.hp <= 0 or _triggered_this_round.has(actor.key):
			continue
		for rule: Dictionary in actor.get("triggers",[]):
			if not _trigger_matches(entry,rule.condition) or rule.action not in trigger_actions_for(data,actor.skills,rule.condition):
				continue
			var target: Dictionary = entry.target
			var effect := _effect(actor,rule.action)
			effect.cost = trigger_cost(data,rule.action)
			if effect.effect == "cleanse":
				effect.status = TRIGGER_STATUSES[entry.family]
			if not _cannot_act(actor,target,"",rule.action,effect).is_empty():
				continue
			var event := {"kind":effect.effect,"source":"trigger","condition":rule.condition,"actor":actor.name,
				"actor_key":actor.key,"team":actor.team,"round":round_number,"target":target.name,
				"line":0,"action":rule.action,"damage":0,"heal":0,"spend":0,"skips":[]}
			_apply(actor,target,effect,event)
			_triggered_this_round[actor.key] = true
			triggered[actor.key] += 1
			return event
	return {}

func _line_label(number: int, target: String, action: String) -> String:
	if number == 0:
		return "設定行なし"
	return "%d行  %s" % [number,_protocol_content(target,action)]

func _protocol_content(target: String, action: String) -> String:
	return "%s / %s" % [target_name(target,data),_gear_names.get(action,action_name(action,data))]

func _add_skip(event: Dictionary, number: int, target: Dictionary, rule: String, action: String, reason: String) -> void:
	event.skips.append({"line":number, "target":target.get("name", target_name(rule,data)), "action":action, "reason":reason})

func _record_pass(actor: String, skips: Array) -> void:
	var reasons: Array[String] = []
	for skip in skips:
		reasons.append(skip.reason if skip.line == 0 else "%d行 %s" % [skip.line, skip.reason])
	var label := " / ".join(reasons)
	var counts: Dictionary = passed[actor]
	counts[label] = counts.get(label, 0) + 1

## 装備などを加える前の、指定レベルでの味方の能力。
static func grown_unit_stat(definition: Dictionary, stat: String, level: int) -> int:
	var late: Dictionary = definition.get("late_growth",{})
	var early_levels := mini(level,int(late.get("after_level",level)))-1
	var points := float(definition.growth[stat]) * early_levels
	if not late.is_empty():
		points += float(late.rates[stat]) * (level-1-early_levels)
	return int(definition[stat]) + floori(points)

## 敵の実戦能力。名前付き個体の指定値は地域倍率より優先する。
static func enemy_stats(definition: Dictionary, primary: Dictionary, scale: float, campaign: bool) -> Dictionary:
	var values := {}
	for stat: String in UNIT_STAT_KEYS:
		var factor := scale
		if stat in ["speed","cyb"]:
			factor = 1.0 + (scale-1.0)*0.4 if campaign else 1.0
		var amount := int(primary.get(stat,roundi(float(definition[stat])*factor)))
		values[stat] = maxi(amount,1 if stat == "hp" else 0)
	return values

## 追加効果または補助の発動率を百分率で求める。kind は該当する基礎値のキー。
static func cyb_effect_chance(rules: Dictionary, cyb: int, kind: String) -> int:
	return clampi(roundi(float(rules[kind]) + float(rules.effect_gain) * _cyb_fraction(cyb)),0,100)

static func _cyb_fraction(cyb: int) -> float:
	return clampf(float(cyb) / UNIT_STAT_MAX,0.0,1.0)

func _roll(rate: int) -> bool:
	return rate >= 100 or (rate > 0 and _rng.randi_range(1,100) <= rate)

func _apply_strip(actor: Dictionary, targets: Array, effect: Dictionary, event: Dictionary) -> void:
	var rates := targets.map(func(target): return _action_chance(actor,target,effect))
	var roll := _rng.randi_range(1,100) if rates.any(func(rate): return rate > 0 and rate < 100) else 1
	event.success_percent = int(rates.max())
	event.target_count = targets.size()
	var hits := 0
	var defeated := 0
	for index in targets.size():
		if roll > int(rates[index]):
			continue
		var hit := {"damage":0}
		_apply(actor,targets[index],effect,hit,true)
		event.damage += int(hit.damage)
		defeated += int(hit.defeated)
		event.hits = maxi(int(event.get("hits",1)),int(hit.get("hits",1)))
		hits += 1
	event.failed = hits == 0
	event.hit_targets = hits
	event.defeated_count = defeated
	if event.failed:
		_retryable_stall = _retryable_stall or event.success_percent > 0

func _action_chance(actor: Dictionary, target: Dictionary, effect: Dictionary) -> int:
	var base := 100
	if effect.effect == "support":
		base = cyb_effect_chance(data.get("cyb_rules",DEFAULT_CYB_RULES),_stat(actor,"cyb"),"support_base")
	elif effect.effect != "cleanse":
		var key: String = effect.get("rate_key",effect.effect)
		base = int(effect.rate) if effect.has("rate") else int(data.reliability[key])
	var exposed := _status_total(target,"delay",true) if actor.team != target.team else 0.0
	return clampi(roundi(float(base) - _status_total(actor,"shock") + exposed),0,100)

func _status_chance(actor: Dictionary,target: Dictionary,kind: String) -> int:
	var base := cyb_effect_chance(data.get("cyb_rules",DEFAULT_CYB_RULES),_stat(actor,"cyb"),"status_base")
	var exposed := _status_total(target,"virus",true) if kind != "virus" else 0.0
	return clampi(roundi(float(base) + exposed),0,100)

func _apply(actor: Dictionary, target: Dictionary, effect: Dictionary, event: Dictionary, hit_confirmed := false) -> void:
	var control: Dictionary = data.get("cyb_rules",DEFAULT_CYB_RULES)
	var cyb := _stat(actor,"cyb")
	var normalized := _cyb_fraction(cyb)
	event.success_percent = _action_chance(actor,target,effect)
	event.failed = not hit_confirmed and not _roll(event.success_percent)
	if effect.effect in ["heal","revive","cleanse"]:
		event.spend = 0 if _free_energy else int(effect.cost)
		maintenance -= event.spend
		_round_changed = _round_changed or event.spend > 0
	if event.failed:
		_retryable_stall = _retryable_stall or event.success_percent > 0
		return
	match effect.effect:
		"attack":
			var reduction := int(data.guard_reduction) if target.guard else 0
			var raw := maxi(0,int(effect.power) + _stat(actor,"attack") - _stat(target,"armor") - reduction)
			var ratio := Modules.multiplier(str(effect.get("attribute","")),str(target.get("armor_attribute","")),data.get("combat_modules",{}))
			var effective_ratio := minf(1.0,ratio + normalized * float(control.disadvantage_relief)) if ratio < 1.0 else ratio
			var per_hit := roundi(raw * effective_ratio * (1.0 + normalized * float(control.damage_gain)))
			var hits := int(effect.get("hits",1))
			event.hits = mini(hits,ceili(float(target.hp)/per_hit)) if per_hit > 0 else hits
			event.affinity = "有利" if ratio > 1.0 else ("不利" if ratio < 1.0 else "")
			event.guarded = reduction > 0
			_damage(actor,target,per_hit * event.hits,event)
			var status: String = effect.get("status","")
			if target.hp > 0 and not status.is_empty():
				var chance := _status_chance(actor,target,status)
				if _roll(chance):
					_apply_status(actor,target,status,int(effect.get("status_bonus",0)),event)
		"support":
			target.modifiers[_modifier_key(effect)] = {"stat":effect.stat,"amount":effect.amount,"expires":round_number+int(effect.duration)}
			event.amount = effect.amount
			event.stat = effect.stat
			_retryable_stall = true
		"guard":
			actor.guard = true
		"cleanse":
			target.statuses.erase(effect.status)
			if effect.status == "delay":
				_refresh_pending_order()
			event.cleared_status = TRIGGER_STATUS_NAMES[effect.status]
			_round_changed = true
		"heal", "revive":
			var factor := 1.0 - _status_total(target,"virus")/100.0 if effect.effect == "heal" else 1.0
			var healed := mini(maxi(1,roundi(int(effect.power) * (1.0 + normalized * float(control.heal_gain)) * factor)), int(target.max_hp - target.hp))
			event.heal = healed
			if effect.effect == "revive":
				target.statuses.clear()
				target.modifiers.clear()
				target.guard = false
			target.hp += healed
			_round_changed = true
			if actor.team == "ally":
				metrics[actor.key].healing += healed

func _modifier_key(effect: Dictionary) -> String:
	return str(effect.stat) + ("+" if int(effect.amount) > 0 else "-")

func _stat(actor: Dictionary, stat: String) -> int:
	var value := int(actor.get(stat,0))
	for effect in actor.modifiers.values():
		if effect.stat == stat and int(effect.expires) > round_number:
			value += int(effect.amount)
	if stat == "speed":
		value = roundi(float(value) * (1.0 - _status_total(actor,"delay")/100.0))
	return clampi(value,0,UNIT_STAT_MAX) if actor.team == "ally" and stat in UNIT_STAT_KEYS else maxi(0,value)

func _has_pending_damage() -> bool:
	return _order.any(func(actor: Dictionary): return actor.statuses.has("burn"))

func _status_rule(kind: String) -> Dictionary:
	return data.get("combat_modules",{}).get("statuses",{}).get(kind,Modules.DEFAULT_STATUSES.get(kind,{}))

func _status_total(actor: Dictionary, kind: String, secondary := false) -> float:
	var key := "secondary" if secondary else "amount"
	var total := 0.0
	for layer: Dictionary in actor.statuses.get(kind,[]):
		total += float(layer.get(key,0))
	return minf(total,float(_status_rule(kind).get("secondary_maximum" if secondary else "maximum",100)))

func _apply_status(actor: Dictionary, target: Dictionary, kind: String, bonus: int, event: Dictionary) -> void:
	var rule := _status_rule(kind)
	if rule.is_empty():
		return
	var resistant: bool = target.get("resistances",[]).has(kind)
	var factor := Modules.STATUS_RESISTANCE_FACTOR if resistant else 1.0
	if target.team == "ally":
		var family: String = TRIGGER_STATUSES.find_key(kind)
		_pending_triggers.append({"target":target,"family":family,"owner":0})
	var layers: Array = target.statuses.get_or_add(kind,[])
	layers.append({"turns":Modules.STATUS_TURNS,"amount":(int(rule.amount) + bonus) * factor,
		"secondary":int(rule.get("secondary",0)) * factor,"source":{"team":actor.team,"key":actor.key}})
	event.resisted = resistant
	event.status = kind
	event.status_name = Modules.STATUS_NAMES[kind]
	event.status_count = layers.size()
	if kind == "burn":
		_round_changed = true
	elif kind == "delay":
		_refresh_pending_order()

func _expire_status_turn(actor: Dictionary) -> void:
	for kind: String in actor.statuses.keys():
		var layers: Array = actor.statuses[kind]
		for layer: Dictionary in layers:
			layer.turns -= 1
		var active := layers.filter(func(layer): return int(layer.turns) > 0)
		if active.is_empty():
			actor.statuses.erase(kind)
		else:
			actor.statuses[kind] = active

func _tick_damage(target: Dictionary) -> Dictionary:
	var layers: Array = target.statuses.get("burn",[])
	if layers.is_empty():
		return {}
	var event := {"kind":"status","actor":target.name,"actor_key":target.key,"team":target.team,
		"round":round_number,"target":"","line":0,"action":Modules.STATUS_NAMES.burn,"damage":0,"heal":0,"spend":0,"skips":[]}
	var cap := float(_status_rule("burn").maximum)
	var total := 0.0
	var applied := 0
	for layer: Dictionary in layers:
		total = minf(cap,total + float(layer.amount))
		var intended := maxi(1,roundi(int(target.max_hp) * total / 100.0))
		if intended > applied:
			var hit := {}
			_damage(layer.source,target,intended-applied,hit)
			event.damage += hit.damage
			applied = intended
		if target.hp <= 0:
			break
	event.defeated = target.hp == 0
	return event

func _damage(actor: Dictionary, target: Dictionary, amount: int, event: Dictionary) -> void:
	var previous_hp: int = target.hp
	var damage := mini(previous_hp,amount)
	event.damage = damage
	target.hp -= damage
	_queue_hp_trigger(target,previous_hp)
	event.defeated = target.hp == 0
	_round_changed = _round_changed or damage > 0
	if actor.team == "ally":
		metrics[actor.key].damage += damage
	if target.team == "ally":
		metrics[target.key].taken += damage
