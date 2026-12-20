extends RefCounted
## 行動を一刻みずつ実行し、描画と独立した戦闘ログを返す。

const Locale := preload("res://game/localization.gd")
const Targets := preload("res://game/protocol_targets.gd")
const Modules := preload("res://game/combat_modules.gd")
const Formation := preload("res://game/battle_formation.gd")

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
const HATE_FRONT := 55
const HATE_REAR := 8
const HATE_OPENING := 30
const HATE_OPENING_DECAY := 10
const HATE_ACTION_DECAY := 4
const HATE_ATTACK := 7
const HATE_HEAL := 5
const HATE_ACTION_CAP := 60
const UNIT_STAT_MAX := 100
const WEAPON_ACCURACY_BONUS_MAX := 15
const ENEMY_STATUS_CHANCE_FACTOR := 0.50
const AI_STATUS_CHANCE_FACTOR := 0.25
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
var protocol_observations := {}
var protocol_knockouts := {}
var metrics := {}
var executed := {}
var passed := {}
var triggered := {}
var _gear_names: Dictionary
var _order: Array = []
var _cursor := 0
var _action_wave := 0
var _due_action := {}
var _pending_triggers: Array[Dictionary] = []
var _triggered_this_round := {}
var _round_changed := false
var _retryable_stall := false
var _dry_rounds := 0
var _rng: RandomNumberGenerator
var _hate_rng := RandomNumberGenerator.new()
var _free_energy: bool
var _opening_pending := true

## 戦闘設定、両陣営の初期状態、現在のエネルギーとギアの表示名を受け取る。
func _init(config: Dictionary, players: Array, opponents: Array, reserve: int, gear_names := {}, rng: RandomNumberGenerator = null, free_energy := false) -> void:
	data = config
	_rng = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		_rng.seed = int(data.get("seed",0))
	_hate_rng.seed = _rng.state ^ 0x4A7E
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
	if _opening_pending:
		_opening_pending = false
		if result.is_empty():
			for actor: Dictionary in _living(allies):
				if not _has_passive(actor,"rush_open"):
					continue
				var opening := _attempt(actor,true)
				if opening.kind != "pass":
					_mark_passive(opening,"rush_open")
					history.append(opening)
					return opening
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
		if _cursor >= _order.size() and _due_action.is_empty() and not _start_enemy_follow_up():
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
			var tick := _tick_damage(actor) if _action_wave == 0 else {}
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
		if _action_wave == 0:
			actor.guard = false
		var event := _attempt(actor)
		if _action_wave + 1 >= actions_per_round(actor):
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
		return Locale.text(skill.get("name",action))
	if action == ENEMY_ATTACK:
		return Locale.text("攻撃")
	if action == GEAR_PREFIX:
		return Locale.text("攻撃ギア未設定")
	return Locale.text(ACTIONS.get(action,action))

## 判定対象を表示用に変換する。回復の閾値は調整値に合わせる。
static func target_name(target: String, config: Dictionary) -> String:
	return Targets.name_for(target,int(config.low_hp_percent))

## 発動と設定に共通する条件名。condition は条件IDで、省略時は味方HPの閾値。
static func trigger_condition_name(config: Dictionary, condition := LOW_HP_TRIGGER) -> String:
	var family := trigger_family(condition)
	if family == LOW_HP_TRIGGER:
		return Locale.text("味方 HP が %d%% 未満になった瞬間") % trigger_threshold(config,condition)
	if family == DOWN_TRIGGER:
		return Locale.text("味方が戦闘不能になった瞬間")
	if TRIGGER_STATUSES.has(family):
		return Locale.text("味方に%sが付いた瞬間") % Locale.text(TRIGGER_STATUS_NAMES[TRIGGER_STATUSES[family]])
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
	var status: String = TRIGGER_STATUSES.get(family,"")
	return skills.filter(func(key):
		var skill: Dictionary = config.skills.get(key,{})
		return skill.get("effect","") == effect and (not skill.has("status") or skill.status == status)
	).map(func(key): return "skill:" + key)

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
		actor.passive_state = {}
		actor.hate_heat = 0

func _start_round() -> void:
	_action_wave = 0
	for actor: Dictionary in allies:
		actor.hate_heat = maxi(0,int(actor.hate_heat)-HATE_ACTION_DECAY)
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

## 追加行動は通常の行動順が終わってから第2・第3波に分ける。
static func actions_per_round(actor: Dictionary) -> int:
	return clampi(int(actor.get("tactics",{}).get("actions",1)),1,3) if actor.get("team","enemy") == "enemy" else 1

func _start_enemy_follow_up() -> bool:
	var next := _action_wave + 1
	var eligible := _living(enemies).filter(func(actor): return actions_per_round(actor) > next)
	if eligible.is_empty():
		return false
	_action_wave = next
	_order = eligible
	_order.sort_custom(_acts_before)
	_cursor = 0
	return true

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

func _target_distance(a: Dictionary, b: Dictionary) -> int:
	if not data.has("weapon_families") or not a.has("formation_cell") or not b.has("formation_cell"):
		return _distance(a,b)
	var first := _board_footprint(a)
	var second := _board_footprint(b)
	return _cell_gap(first.position.x,first.end.x,second.position.x,second.end.x) \
		+ _cell_gap(first.position.y,first.end.y,second.position.y,second.end.y)

func _board_footprint(actor: Dictionary) -> Rect2i:
	var cell: Vector2i = actor.formation_cell
	if actor.team == "enemy":
		cell.x += Formation.ALLY_SIZE.x
	return Rect2i(cell,actor.get("formation_size",Formation.UNIT_SIZE))

# Rect2i の終端は範囲外なので、隣り合う占有マス間は1とする。
func _cell_gap(a_start: int, a_end: int, b_start: int, b_end: int) -> int:
	return maxi(0,maxi(a_start-b_end+1,b_start-a_end+1))

func _choose_targets(actor: Dictionary, rule: String, effect: Dictionary, action: String) -> Dictionary:
	var key := Targets.key_for(rule)
	var info: Dictionary = Targets.definitions().get(key,{})
	if info.is_empty():
		return {"targets":[],"reason":Locale.text("対象なし")}
	var special: String = Targets.SPECIAL.get(key,"")
	if not special.is_empty() and special != effect.get("pattern",effect.get("effect","")):
		return {"targets":[],"reason":Locale.text("対応するモジュールなし")}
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
		return {"targets":strip,"reason":Locale.text("並んだ敵なし") if strip.is_empty() else ""}
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var left := _rank_target(actor,a,info)
		var right := _rank_target(actor,b,info)
		return left < right if left != right else a.seat < b.seat)
	var selected: Dictionary = _hate_pick(candidates) if effect.get("hate_lottery",false) else candidates[0]
	var pattern: String = effect.get("pattern","")
	if data.has("weapon_families") and pattern in ["row","column"]:
		var strip := _best_strip(_living(side),pattern,selected)
		if not strip.is_empty():
			return {"targets":strip,"reason":""}
	return {"targets":[selected],"reason":""}

## 通常の単体攻撃での標的確率。表示と抽選で同じ整数配分を使う。
func hate_percentages() -> Dictionary:
	var shares := _hate_shares(_living(allies))
	for actor: Dictionary in allies:
		if not shares.has(actor.key):
			shares[actor.key] = 0
	return shares

func _hate_weight(actor: Dictionary) -> int:
	var front: bool = actor.has("formation_cell") and Formation.ally_is_front(actor.formation_cell)
	var base := HATE_FRONT + maxi(0,HATE_OPENING-HATE_OPENING_DECAY*(round_number-1)) if front else HATE_REAR
	var modifier_total := 0
	for modifier: Dictionary in actor.modifiers.values():
		if modifier.stat == "hate" and int(modifier.expires) > round_number:
			modifier_total += int(modifier.amount)
	return maxi(1,base+int(actor.hate_heat)+modifier_total)

func _hate_shares(candidates: Array) -> Dictionary:
	if candidates.is_empty():
		return {}
	var total := 0
	var weights := {}
	var shares := {}
	var residues: Array[Dictionary] = []
	for actor: Dictionary in candidates:
		var weight := _hate_weight(actor)
		weights[actor.key] = weight
		total += weight
	var assigned := 0
	for actor: Dictionary in candidates:
		var scaled := int(weights[actor.key])*100
		var share := floori(float(scaled)/float(total))
		shares[actor.key] = share
		assigned += share
		residues.append({"key":actor.key,"remainder":scaled % total,"seat":actor.seat})
	residues.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.remainder > b.remainder if a.remainder != b.remainder else a.seat < b.seat)
	for index in 100-assigned:
		shares[residues[index].key] += 1
	return shares

func _hate_pick(candidates: Array) -> Dictionary:
	if candidates.size() == 1:
		return candidates[0]
	var shares := _hate_shares(candidates)
	var roll := _hate_rng.randi_range(1,100)
	for actor: Dictionary in candidates:
		roll -= int(shares[actor.key])
		if roll <= 0:
			return actor
	return candidates.back()

func _record_hate(actor: Dictionary, event: Dictionary) -> void:
	if actor.team != "ally":
		return
	var gain := HATE_ATTACK if event.kind == "attack" and int(event.get("damage",0)) > 0 else 0
	if int(event.get("heal",0)) > 0:
		gain += HATE_HEAL
	actor.hate_heat = mini(HATE_ACTION_CAP,int(actor.hate_heat)+gain)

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
			return float(_target_distance(actor,target) * (-1 if info.arg == "max" else 1))
		"size":
			var size: Vector2i = target.get("formation_size",Vector2i(2,2))
			return float(size.x * size.y * (-1 if info.arg == "max" else 1))
		"threshold", "hp_ratio":
			return float(target.hp) / float(target.max_hp)
		"stat_min", "stat_max":
			var value := int(target.hp) if info.arg == "hp" else _stat(target,info.arg)
			return float(-value if info.op == "stat_max" else value)
	return 0.0

func _best_strip(candidates: Array, direction: String, anchor := {}) -> Array:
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
		if (anchor.is_empty() or lines[lane].has(anchor)) and lines[lane].size() >= 2 and lines[lane].size() > best.size():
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
		"field_repair":
			return {"effect":"heal","power":int(actor.tactics.get("repair_power",clampi(roundi(float(actor.max_hp)*0.10),4,12))),"cost":0}
	if action.begins_with(GEAR_PREFIX) and actor.gear_attacks.has(action):
		var profile: Dictionary = actor.get("weapon_profiles",{}).get(action,{})
		var effect := {"effect":"attack","power":actor.gear_attacks[action],"cost":0,"rate_key":"weapon"}
		effect.merge(profile,true)
		return effect
	if action.begins_with(SUPPORT_PREFIX) and actor.get("support_actions",{}).has(action):
		var support: Dictionary = actor.support_actions[action].duplicate()
		support.effect = "support"
		if int(support.get("attack_hit_penalty",0)) > 0:
			support.modifier_source = str(actor.key) + ":" + action
		return support
	if action.begins_with("skill:"):
		var key := action.trim_prefix("skill:")
		if actor.skills.has(key):
			var effect: Dictionary = data.skills[key].duplicate()
			effect.rate_key = "attack_skill" if effect.effect == "attack" else "heal"
			effect.power = int(effect.power) + int(actor.get("skill_power_bonus",{}).get(key,0))
			return effect
	return {}

## actor が使える攻撃属性と状態付与の識別子を、表示順に重複なく返す。
func offensive_glyphs(actor: Dictionary) -> Array[String]:
	if actor.team == "enemy":
		return enemy_offensive_glyphs(actor)
	var available := {}
	var actions: Array = actor.get("gear_attacks",{}).keys()
	for key: String in actor.get("skills",[]):
		actions.append("skill:" + key)
	for action: String in actions:
		var effect := _effect(actor,action)
		if effect.get("effect","") == "attack":
			available[str(effect.get("attribute",""))] = true
			available[str(effect.get("status",""))] = true
	return _ordered_glyphs(available)

## 撃破時・図鑑も戦闘と同じ攻撃手段を使い、被弾中の状態は含めない。
static func enemy_offensive_glyphs(actor: Dictionary) -> Array[String]:
	var available := {}
	available[str(actor.get("attack_attribute",""))] = true
	var plan: Dictionary = actor.get("tactics",{})
	available[str(plan.get("firmware",{}).get("attribute",""))] = true
	if plan.is_empty() or plan.get("effects",[]).is_empty():
		available[str(actor.get("attack_status",""))] = true
	if not plan.is_empty():
		var extras: Array = plan.get("extras",[])
		var modes: Array = plan.get("moves",[]) + extras.slice(0,actions_per_round(actor)-1)
		for mode: String in modes:
			var action := {}
			_field_attack(action,{"mode":mode,"effects":plan.get("effects",[]),"chance":plan.get("chance",0),"extra":false})
			for status: String in action.get("field_effects",[]):
				available[status] = true
	return _ordered_glyphs(available)

static func _ordered_glyphs(available: Dictionary) -> Array[String]:
	var glyphs: Array[String] = []
	for key: String in Modules.ATTRIBUTES.keys() + Modules.STATUS_NAMES.keys():
		if available.has(key):
			glyphs.append(key)
	return glyphs

static func enemy_identity_form(actor: Dictionary) -> Dictionary:
	var defense: Array = []
	var armor: String = actor.get("armor_attribute","")
	if Modules.ATTRIBUTES.has(armor):
		defense.append(armor)
	for kind: String in Modules.STATUS_NAMES:
		if kind in actor.get("resistances",[]):
			defense.append(kind)
	var form := {"offense":enemy_offensive_glyphs(actor),"defense":defense,
		"armored":float(actor.get("field_protection",1.0)) < 1.0 or bool(actor.get("guard",false)),
		"actions":actions_per_round(actor),"firmware":not actor.get("tactics",{}).get("firmware",{}).is_empty(),
		"limit":bool(actor.get("guard_limit_visual",false))}
	if actor.get("intrusion",false):
		form.intrusion = true
	return form

func _cannot_act(actor: Dictionary, target: Dictionary, target_rule: String, action: String, effect: Dictionary) -> String:
	if target.is_empty():
		return Locale.text("範囲内に敵なし") if not data.has("weapon_families") and target_rule == "enemy" and int(effect.get("reach",0)) > 0 else (Locale.text("瀕死の味方なし") if target_rule == "low" else Locale.text("対象なし"))
	if effect.is_empty():
		if action.begins_with(GEAR_PREFIX):
			return Locale.text("攻撃ギア未設定") if action == GEAR_PREFIX else Locale.text("攻撃ギア未採用")
		return Locale.text("サポート未採用") if action.begins_with(SUPPORT_PREFIX) else Locale.text("スキル未採用")
	match effect.effect:
		"attack":
			if target.team == actor.team:
				return Locale.text("攻撃は敵のみ")
			if not data.has("weapon_families") and int(effect.get("reach",0)) > 0 and _distance(actor,target) > int(effect.reach):
				return Locale.text("範囲内に敵なし")
		"support":
			var targets_ally: bool = effect.stat == "hate" or int(effect.amount) > 0
			if targets_ally != (actor.team == target.team):
				return Locale.text("サポートの対象外")
			var current: Dictionary = target.modifiers.get(_modifier_key(effect),{})
			if not current.is_empty() and absi(int(current.amount)) >= absi(int(effect.amount)):
				return Locale.text("同等以上の効果が適用中")
		"guard":
			if target != actor:
				return Locale.text("防御は自身のみ")
		"shield":
			if target.team != actor.team or target.hp <= 0:
				return Locale.text("対象は生存中の味方のみ")
			if target.modifiers.has("shield:"+str(effect.status)):
				return Locale.text("同等以上の効果が適用中")
			if not _free_energy and maintenance < int(effect.cost):
				return Locale.text("エネルギー不足")
		"cleanse":
			if target.team != actor.team or target.hp <= 0 or not target.statuses.has(effect.get("status","")):
				return Locale.text("解除できる状態なし")
			if not _free_energy and maintenance < int(effect.cost):
				return Locale.text("エネルギー不足")
		"heal", "revive":
			if target.team != actor.team:
				return Locale.text("回復は味方のみ")
			if effect.effect == "heal" and _is_heal_locked(target):
				return Locale.text("感染で回復不可")
			if effect.effect == "revive" and target.hp > 0:
				return Locale.text("戦闘不能の味方なし")
			if target.hp >= target.max_hp:
				return Locale.text("HP満タン")
			if not _free_energy and maintenance < int(effect.cost):
				return Locale.text("エネルギー不足")
	return ""

func _enemy_tactic(actor: Dictionary) -> Dictionary:
	var plan: Dictionary = actor.get("tactics",{})
	if actor.team != "enemy" or plan.is_empty():
		return {}
	var moves: Array = plan.moves
	var extra := _action_wave > 0
	var follow_ups: Array = plan.get("extras",[])
	var mode: String
	if extra:
		mode = str(follow_ups[_action_wave-1]) if _action_wave-1 < follow_ups.size() else "guard"
	else:
		mode = str(moves[int(actor.enemy_turn)%moves.size()])
		actor.enemy_turn += 1
	var list: Array = actor.lines
	if mode == "guard":
		list = [{"target":"self","action":"guard"}]
	elif mode == "repair" and int(actor.get("repairs_left",0)) > 0:
		var self_only: bool = plan.get("repair_self",false)
		if not self_only or int(actor.hp)*2 < int(actor.max_hp):
			list = [{"target":"self" if self_only else "low:60","action":"field_repair"}]+actor.lines
	elif mode == "pressure":
		list = [{"target":"enemy_hp_min","action":ENEMY_ATTACK}]
	var firmware: Dictionary = plan.get("firmware",{})
	var signature := {}
	var phase_entered := false
	var warning := false
	# A rule cannot interrupt SPD order or act for a defeated actor.
	if not extra and not firmware.is_empty():
		var turn := int(actor.enemy_turn)
		var below := int(firmware.get("below",0))
		var state: Dictionary = actor.passive_state
		if below > 0 and not state.has("firmware_start") and turn >= int(firmware.start)-1 \
				and int(actor.hp)*100 <= int(actor.max_hp)*below:
			state.firmware_start = turn+1
			phase_entered = true
		var first := int(state.get("firmware_start",int(firmware.start) if below == 0 else 0))
		warning = below == 0 and turn == first-1
		if first > 0 and turn >= first and (turn-first)%int(firmware.every) == 0:
			signature = firmware
			mode = "strike"
			match firmware.mode:
				"shield":
					list = [{"target":"self","action":"guard"}]
				"pressure":
					list = [{"target":"enemy_hp_min","action":ENEMY_ATTACK}]
				_:
					list = actor.lines
	return {"mode":mode,"lines":list,"effects":plan.effects,"chance":int(plan.chance),"extra":extra,"signature":signature,
		"phase_entered":phase_entered,"firmware_warning":warning}

static func _field_attack(effect: Dictionary, tactic: Dictionary) -> void:
	var mode: String = tactic.mode
	var effects: Array = tactic.effects
	effect.status = ""
	if mode == "status" and not effects.is_empty():
		effect.field_effects = [effects[0]]
		effect.field_damage = 0.90
	elif mode == "pressure" and not effects.is_empty():
		effect.field_effects = [effects.back()]
		effect.field_damage = 0.83
	elif mode == "dual":
		effect.field_effects = effects
		effect.field_damage = 0.82
	effect.field_chance = tactic.chance
	if tactic.extra:
		effect.field_damage = float(effect.get("field_damage",1.0))*0.55
		effect.field_chance = roundi(float(effect.field_chance)*0.75)

func _attempt(actor: Dictionary, opening := false) -> Dictionary:
	var event := {"kind":"pass","actor":actor.name,"actor_key":actor.key,"team":actor.team,"round":round_number,
		"target":"","line":0,"action":"","damage":0,"heal":0,"spend":0,"skips":[]}
	if actor.has("crest_key"):
		event.crest_key = actor.crest_key
	if _is_delay_locked(actor):
		event.delay_pass = true
		_round_changed = true
		return event
	var tactic := _enemy_tactic(actor) if not opening else {}
	var options: Array = tactic.get("lines",actor.lines)
	if options.is_empty():
		_add_skip(event, 0, {}, "", "", Locale.text("設定行なし"))
	for index in options.size():
		var line: Dictionary = options[index]
		var effect := _effect(actor,line.action)
		var signature: Dictionary = tactic.get("signature",{})
		if not tactic.is_empty() and effect.get("effect","") == "attack":
			_field_attack(effect,tactic)
			if signature.has("attribute"):
				effect.attribute = signature.attribute
			if not signature.is_empty():
				var is_burst: bool = signature.mode == "burst"
				if is_burst:
					effect.hits = 2
				effect.field_damage = float(signature.get("power",104 if is_burst else 100)) / (200.0 if is_burst else 100.0)
		if opening and effect.get("effect","") != "attack":
			continue
		if not effect.is_empty():
			effect.protocol_turn = not opening
			effect.rush_opening = opening
		if data.has("campaign") and actor.team == "enemy" and line.action == ENEMY_ATTACK and line.target == "enemy" \
				and effect.get("pattern","").is_empty() and int(effect.get("hits",1)) == 1 \
				and effect.get("status","").is_empty() and effect.get("field_effects",[]).is_empty() \
				and not tactic.get("extra",false) and signature.is_empty() and tactic.get("mode","strike") == "strike":
			effect.hate_lottery = true
		var selection := _choose_targets(actor,line.target,effect,line.action)
		if not selection.reason.is_empty():
			_add_skip(event, index + 1, {}, line.target, line.action, selection.reason)
			continue
		var targets: Array = selection.targets
		event.kind = effect.effect
		if event.kind == "attack":
			event.attack_attribute = str(effect.get("attribute",""))
			var badges: Array = effect.get("field_effects",[]).duplicate()
			var status := str(effect.get("status",""))
			if not status.is_empty() and not badges.has(status):
				badges.push_front(status)
			event.attack_effects = badges
		event.target = "、".join(targets.map(func(target): return target.name))
		event.line = index + 1
		event.action = line.action
		if line.action == "field_repair":
			actor.repairs_left -= 1
			event.field_action = Locale.text("修復")
		elif not tactic.is_empty() and not effect.get("field_effects",[]).is_empty():
			event.field_action = Locale.text({"dual":"複合攻撃","pressure":"追い打ち"}.get(tactic.mode,"状態攻撃"))
		if not signature.is_empty():
			event.field_action = Locale.text(signature.name)
			event.firmware = signature.mode
		if tactic.get("phase_entered",false):
			event.firmware_notice = Locale.text("行動パターン変化")
		elif tactic.get("firmware_warning",false):
			event.firmware_notice = Locale.text("固有行動を解析")
		if not tactic.is_empty() and tactic.extra:
			event.follow_up = _action_wave + 1
		if targets.size() > 1:
			_apply_strip(actor,targets,effect,event)
		else:
			var target: Dictionary = targets[0]
			_apply(actor, target, effect, event)
		_record_hate(actor,event)
		if not opening and actor.team == "ally":
			if _has_passive(actor,"glitch_switch"):
				if _switch_bonus(actor,effect):
					_mark_passive(event,"glitch_switch")
				actor.passive_state.previous_action = effect.effect
			if not effect.get("burst_hit",false):
				actor.passive_state.erase("burst_target")
				actor.passive_state.erase("burst_streak")
		if actor.team == "ally":
			var label := _line_label(event.line, line.target, line.action)
			executed[actor.key][label] = executed[actor.key].get(label, 0) + 1
		break
	if not opening and event.kind == "pass":
		actor.passive_state.erase("burst_target")
		actor.passive_state.erase("burst_streak")
	return event

func _has_passive(actor: Dictionary, id: String) -> bool:
	return actor.get("passives",[]).has(id)

func _mark_passive(event: Dictionary, id: String) -> void:
	var names: Array = event.get_or_add("passive_names",[])
	var campaign: Dictionary = data.get("campaign",{})
	for tier in ["level_passives","capstones"]:
		for passive: Dictionary in campaign.get(tier,{}).values():
			if passive.id == id:
				if not names.has(passive.name):
					names.append(passive.name)
				return
	if not names.has(id):
		names.append(id)

func _switch_bonus(actor: Dictionary, effect: Dictionary) -> bool:
	var previous: String = actor.passive_state.get("previous_action","")
	return effect.get("protocol_turn",false) and _has_passive(actor,"glitch_switch") and not previous.is_empty() and previous != effect.effect

func _retry_roll(actor: Dictionary, effect: Dictionary, event: Dictionary) -> bool:
	if not effect.get("protocol_turn",false) or not _has_passive(actor,"glitch_retry") or actor.passive_state.get("retried",false):
		return false
	actor.passive_state.retried = true
	_mark_passive(event,"glitch_retry")
	return true

func _queue_hp_trigger(target: Dictionary, previous_hp: int) -> void:
	if target.team == "ally" and previous_hp > int(target.hp):
		if target.hp == 0:
			protocol_knockouts[DOWN_TRIGGER] = true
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
		if entry.family == DOWN_TRIGGER and entry.target.hp == 0:
			var rescue := _triage_rescue(entry.target)
			if not rescue.is_empty():
				return rescue
		var actor: Dictionary = allies[entry.owner]
		entry.owner += 1
		if actor.hp <= 0 or _is_delay_locked(actor) or _triggered_this_round.has(actor.key):
			continue
		for rule: Dictionary in actor.get("triggers",[]):
			if not _trigger_matches(entry,rule.condition) or rule.action not in trigger_actions_for(data,actor.skills,rule.condition):
				continue
			var target: Dictionary = entry.target
			var effect := _effect(actor,rule.action)
			effect.cost = trigger_cost(data,rule.action)
			effect.trigger_action = true
			if effect.effect == "cleanse":
				effect.status = TRIGGER_STATUSES[entry.family]
			if not _cannot_act(actor,target,"",rule.action,effect).is_empty():
				continue
			var event := {"kind":effect.effect,"source":"trigger","condition":rule.condition,"actor":actor.name,
				"actor_key":actor.key,"team":actor.team,"round":round_number,"target":target.name,
				"line":0,"action":rule.action,"damage":0,"heal":0,"spend":0,"skips":[]}
			_apply(actor,target,effect,event)
			if _has_passive(actor,"sync_chance"):
				_mark_passive(event,"sync_chance")
			_sync_repeat(actor,target,rule.condition,effect,event)
			_record_hate(actor,event)
			_triggered_this_round[actor.key] = true
			triggered[actor.key] += 1
			return event
	return {}

func _triage_rescue(target: Dictionary) -> Dictionary:
	for actor: Dictionary in _living(allies):
		if _is_delay_locked(actor) or not _has_passive(actor,"triage_revive") or actor.passive_state.get("rescue_used",false):
			continue
		actor.passive_state.rescue_used = true
		var amount := maxi(1,roundi(int(target.max_hp)*0.25))
		_restore_life(target,amount)
		metrics[actor.key].healing += amount
		_round_changed = true
		var event := {"kind":"revive","source":"passive","actor":actor.name,"actor_key":actor.key,"team":actor.team,
			"round":round_number,"target":target.name,"line":0,"action":Locale.text("救命介入"),"damage":0,"heal":amount,"spend":0,"skips":[]}
		_mark_passive(event,"triage_revive")
		_record_hate(actor,event)
		return event
	return {}

func _sync_repeat(actor: Dictionary, primary: Dictionary, condition: String, effect: Dictionary, event: Dictionary) -> void:
	if event.failed or effect.effect not in ["heal","cleanse"] or not _has_passive(actor,"sync_copy") \
			or actor.passive_state.get("copy_round",0) == round_number:
		return
	actor.passive_state.copy_round = round_number
	var copy := effect.duplicate()
	copy.cost = 0
	copy.heal_fraction = 0.5
	var target := {}
	for candidate: Dictionary in _living(allies):
		if candidate.seat == primary.seat:
			continue
		if effect.effect == "heal" and int(candidate.hp)*100 >= int(candidate.max_hp)*trigger_threshold(data,condition):
			continue
		if not _cannot_act(actor,candidate,"",event.action,copy).is_empty():
			continue
		if target.is_empty() or int(candidate.hp)*int(target.max_hp) < int(target.hp)*int(candidate.max_hp):
			target = candidate
	if target.is_empty():
		return
	var report := {}
	_apply(actor,target,copy,report,true)
	event.heal += int(report.get("heal",0))
	event.target += "、" + String(target.name)
	_mark_passive(event,"sync_copy")

func _restore_life(target: Dictionary, hp: int) -> void:
	target.statuses.clear()
	target.erase("delay_lock_round")
	target.modifiers.clear()
	target.hate_heat = 0
	target.guard = false
	target.hp = hp

func _line_label(number: int, target: String, action: String) -> String:
	if number == 0:
		return Locale.text("設定行なし")
	return Locale.text("%d行  %s") % [number,_protocol_content(target,action)]

func _protocol_content(target: String, action: String) -> String:
	return "%s / %s" % [target_name(target,data),_gear_names.get(action,action_name(action,data))]

func _add_skip(event: Dictionary, number: int, target: Dictionary, rule: String, action: String, reason: String) -> void:
	event.skips.append({"line":number, "target":target.get("name", target_name(rule,data)), "action":action, "reason":reason})

func _record_pass(actor: String, skips: Array) -> void:
	var reasons: Array[String] = []
	for skip in skips:
		reasons.append(skip.reason if skip.line == 0 else Locale.text("%d行 %s") % [skip.line, skip.reason])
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
	if roll > int(rates.max()) and _retry_roll(actor,effect,event) and int(rates.max()) > 0:
		roll = _rng.randi_range(1,100)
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
		if hit.has("status_spreads"):
			event.get_or_add("status_spreads",[]).append_array(hit.status_spreads)
		if hit.has("delay_locks"):
			event.get_or_add("delay_locks",[]).append_array(hit.delay_locks)
		if hit.has("heal_locks"):
			event.get_or_add("heal_locks",[]).append_array(hit.heal_locks)
		if hit.get("shield_blocked",false):
			event.get_or_add("field_statuses",[]).append({"resisted_status":hit.resisted_status,"shield_blocked":true})
		for effect_result: Dictionary in hit.get("field_statuses",[]):
			if effect_result.get("shield_blocked",false):
				event.get_or_add("field_statuses",[]).append(effect_result)
		if hit.has("attack_impacts"):
			event.get_or_add("attack_impacts",[]).append_array(hit.attack_impacts)
		for name in hit.get("passive_names",[]):
			var names: Array = event.get_or_add("passive_names",[])
			if not names.has(name):
				names.append(name)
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
	if effect.effect in ["support","shield"]:
		base = cyb_effect_chance(data.get("cyb_rules",DEFAULT_CYB_RULES),_stat(actor,"cyb"),"support_base")
	elif effect.effect != "cleanse":
		var key: String = effect.get("rate_key",effect.effect)
		base = int(effect.rate) if effect.has("rate") else int(data.reliability[key])
		if key == "weapon":
			base += mini(_stat(actor,"accuracy"),WEAPON_ACCURACY_BONUS_MAX)
	if effect.effect == "attack":
		base -= _attack_hit_penalty(actor)
	var exposed := _status_total(target,"delay",true) if actor.team != target.team else 0.0
	var bonus := 8 if _switch_bonus(actor,effect) else 0
	if effect.get("trigger_action",false) and _has_passive(actor,"sync_chance"):
		bonus += 10
	var result := clampi(roundi(float(base) - _status_total(actor,"shock") + exposed)+bonus,0,100)
	var level_factor := float(target.get("favored_level_accuracy_factor",1.0))
	if level_factor < 1.0 and effect.get("rate_key","") == "weapon" and _is_favored_player_weapon(actor,target,str(effect.get("attribute",""))):
		return roundi(result*level_factor)
	return result

func _is_favored_player_weapon(actor: Dictionary,target: Dictionary,attribute: String) -> bool:
	return actor.team == "ally" and target.team == "enemy" and not attribute.is_empty() \
		and Modules.multiplier(attribute,str(target.get("armor_attribute","")),data.get("combat_modules",{})) > 1.0

func _status_chance(actor: Dictionary,target: Dictionary,kind: String,maximum := 100,weapon_attribute := "") -> int:
	var base := cyb_effect_chance(data.get("cyb_rules",DEFAULT_CYB_RULES),_stat(actor,"cyb"),"status_base")
	var exposed := _status_total(target,"virus",true) if kind != "virus" else 0.0
	var chance := clampi(roundi(float(base) + exposed),0,maximum)
	if target.team != "enemy":
		return chance
	var factor := AI_STATUS_CHANCE_FACTOR if target.get("named_ai",false) else ENEMY_STATUS_CHANCE_FACTOR
	var resisted := roundi(chance * float(target.get("status_chance_factor",factor)))
	var neutral_factor := float(target.get("neutral_status_chance_factor",1.0))
	if actor.team == "ally" and neutral_factor < 1.0 and not weapon_attribute.is_empty() \
		and is_equal_approx(Modules.multiplier(weapon_attribute,str(target.get("armor_attribute","")),data.get("combat_modules",{})),1.0):
		return roundi(resisted * neutral_factor)
	var level_factor := float(target.get("favored_level_status_factor",1.0))
	if level_factor < 1.0 and _is_favored_player_weapon(actor,target,weapon_attribute):
		return roundi(resisted*level_factor)
	return resisted

func _apply(actor: Dictionary, target: Dictionary, effect: Dictionary, event: Dictionary, hit_confirmed := false) -> void:
	if effect.effect == "heal" and _is_heal_locked(target):
		event.heal = 0
		event.failed = true
		return
	var control: Dictionary = data.get("cyb_rules",DEFAULT_CYB_RULES)
	var cyb := _stat(actor,"cyb")
	var normalized := _cyb_fraction(cyb)
	event.success_percent = _action_chance(actor,target,effect)
	event.failed = not hit_confirmed and not _roll(event.success_percent)
	if event.failed and _retry_roll(actor,effect,event):
		event.failed = not _roll(event.success_percent)
	if effect.effect in ["heal","revive","cleanse","shield"]:
		event.spend = 0 if _free_energy else int(effect.cost)
		maintenance -= event.spend
		_round_changed = _round_changed or event.spend > 0
	if event.failed:
		_retryable_stall = _retryable_stall or event.success_percent > 0
		return
	match effect.effect:
		"attack":
			_attack_damage(actor,target,effect,event,control,normalized)
			var pattern := str(effect.get("pattern",""))
			if actor.team == "ally" and target.team == "enemy" and event.defeated and pattern in ["row","column"]:
				protocol_knockouts["enemy_"+pattern] = true
			var attribute := str(effect.get("attribute",""))
			if actor.team == "enemy" and target.team == "ally" and event.damage > 0 and Modules.ATTRIBUTES.has(attribute):
				protocol_observations[attribute] = true
			var status: String = effect.get("status","")
			if target.hp > 0 and not status.is_empty():
				var chance := _status_chance(actor,target,status,100,attribute if effect.get("rate_key","") == "weapon" else "")
				if event.get("required_ai_disadvantage",false):
					event.resisted_status = Locale.text(Modules.STATUS_NAMES[status])
				elif _roll(chance):
					_apply_status(actor,target,status,int(effect.get("status_bonus",0)),event)
			if target.hp > 0 and effect.has("field_effects"):
				_apply_field_statuses(actor,target,effect,event)
		"support":
			target.modifiers[_modifier_key(effect)] = {"stat":effect.stat,"amount":effect.amount,
				"expires":round_number+int(effect.duration),"attack_hit_penalty":int(effect.get("attack_hit_penalty",0))}
			event.amount = effect.amount
			event.stat = effect.stat
			if effect.stat == "speed":
				_refresh_pending_order()
			_retryable_stall = true
		"shield":
			target.modifiers["shield:"+str(effect.status)] = {"stat":"shield","amount":0,"expires":round_number+1}
			event.shield_status = Locale.text(Modules.STATUS_NAMES[effect.status])
			_retryable_stall = true
		"guard":
			actor.guard = true
			_vault_guard(actor,event)
		"cleanse":
			target.statuses.erase(effect.status)
			if effect.status == "delay":
				target.erase("delay_lock_round")
				_refresh_pending_order()
			event.cleared_status = TRIGGER_STATUS_NAMES[effect.status]
			if effect.get("restore_hp",false) and not _is_heal_locked(target):
				var factor := (1.0 - _status_total(target,"virus")/100.0) * float(effect.get("heal_fraction",1.0))
				var healed := mini(maxi(1,roundi(int(effect.power)*factor)),int(target.max_hp-target.hp))
				target.hp += healed
				event.heal = healed
				if actor.team == "ally":
					metrics[actor.key].healing += healed
			_round_changed = true
		"heal", "revive":
			var factor := 1.0 - _status_total(target,"virus")/100.0 if effect.effect == "heal" else 1.0
			if effect.effect == "heal" and _has_passive(actor,"triage_heal") and int(target.hp)*100 < int(target.max_hp)*30:
				factor *= 1.15
				_mark_passive(event,"triage_heal")
			factor *= float(effect.get("heal_fraction",1.0))
			var healed := mini(maxi(1,roundi(int(effect.power) * (1.0 + normalized * float(control.heal_gain)) * factor)), int(target.max_hp - target.hp))
			event.heal = healed
			if effect.effect == "revive":
				_restore_life(target,healed)
			else:
				target.hp += healed
			_round_changed = true
			if actor.team == "ally":
				metrics[actor.key].healing += healed

func _apply_field_statuses(actor: Dictionary,target: Dictionary,effect: Dictionary,event: Dictionary) -> void:
	var applied: Array[Dictionary] = []
	var seen := {}
	for status: String in effect.field_effects:
		if status == effect.get("status","") or seen.has(status):
			continue
		seen[status] = true
		if not _roll(_status_chance(actor,target,status,int(effect.field_chance))):
			continue
		var detail := {}
		_apply_status(actor,target,status,0,detail)
		if detail.has("status_spreads"):
			event.get_or_add("status_spreads",[]).append_array(detail.status_spreads)
		if detail.has("delay_locks"):
			event.get_or_add("delay_locks",[]).append_array(detail.delay_locks)
		if detail.has("heal_locks"):
			event.get_or_add("heal_locks",[]).append_array(detail.heal_locks)
		if detail.has("status_name") or detail.has("resisted_status"):
			applied.append(detail)
		if detail.has("passive_names"):
			event.get_or_add("passive_names",[]).append_array(detail.passive_names)
	event.field_statuses = applied

func _only_disadvantaged_weapons(actor: Dictionary, target: Dictionary) -> bool:
	var profiles: Dictionary = actor.get("weapon_profiles",{})
	if profiles.is_empty():
		return false
	var armor := str(target.get("armor_attribute",""))
	var affinity_rules: Dictionary = data.get("combat_modules",{})
	for profile: Dictionary in profiles.values():
		if Modules.multiplier(str(profile.get("attribute","")),armor,affinity_rules) >= 1.0:
			return false
	return true

func _best_weapon_affinity(actor: Dictionary, target: Dictionary) -> float:
	var best := 0.0
	var armor := str(target.get("armor_attribute",""))
	var affinity_rules: Dictionary = data.get("combat_modules",{})
	for profile: Dictionary in actor.get("weapon_profiles",{}).values():
		best = maxf(best,Modules.multiplier(str(profile.get("attribute","")),armor,affinity_rules))
	return best

func _attack_damage(actor: Dictionary, target: Dictionary, effect: Dictionary, event: Dictionary,
		control: Dictionary, cyb: float) -> void:
	var state: Dictionary = actor.passive_state
	var target_state: Dictionary = target.passive_state
	var reduction := int(data.guard_reduction) if target.guard else 0
	var armor := _stat(target,"armor")
	var ratio := Modules.multiplier(str(effect.get("attribute","")),str(target.get("armor_attribute","")),data.get("combat_modules",{}))
	var base_ratio := ratio
	var affinity := minf(1.0,ratio+cyb*float(control.disadvantage_relief)) if ratio < 1.0 else ratio
	if ratio < 1.0:
		if _has_passive(actor,"proxy_neutral") and state.get("neutral_round",0) != round_number:
			state.neutral_round = round_number
			ratio = 1.0
			affinity = 1.0
			_mark_passive(event,"proxy_neutral")
		elif _has_passive(actor,"proxy_relief"):
			affinity += (1.0-affinity)*0.20
			_mark_passive(event,"proxy_relief")
	var protection := float(target.get("field_protection",1.0))
	if protection < 1.0 and ratio <= 1.0 and not target.statuses.has("shock") and not target.statuses.has("delay"):
		affinity *= protection
		event.field_protected = true
	event.attack_impacts = [{"team":target.team,"row":target.row,"armored":event.get("field_protected",false)}]
	var disadvantage_factor := float(target.get("disadvantage_damage_factor",1.0))
	var attack_kind := str(effect.get("rate_key",""))
	var untyped_skill := attack_kind == "attack_skill" and str(effect.get("attribute","")).is_empty()
	if actor.team == "ally" and disadvantage_factor < 1.0:
		var poor_weapon := attack_kind == "weapon" and ratio < 1.0
		var untyped_without_counter := untyped_skill and _only_disadvantaged_weapons(actor,target)
		if poor_weapon or untyped_without_counter:
			affinity *= disadvantage_factor
			event.required_ai_disadvantage = true
		else:
			var neutral_factor := float(target.get("neutral_damage_factor",1.0))
			if neutral_factor < 1.0 and ((attack_kind == "weapon" and is_equal_approx(base_ratio,1.0)) \
				or (untyped_skill and is_equal_approx(_best_weapon_affinity(actor,target),1.0))):
				affinity *= neutral_factor
	if actor.team == "enemy" and ratio > 1.0:
		affinity *= float(actor.get("advantage_damage_factor",1.0))
	# 各戦の [有利, 等倍, 状態中の有利への追加] は本体だけが持つ。
	var matchup: Array = target.get("required_ai_matchup",[])
	var neutral_damage := 0.0
	if not matchup.is_empty() and actor.team == "ally" and effect.get("rate_key","") == "weapon" and ratio >= 1.0:
		var pierce := int(matchup[0] if ratio > 1.0 else matchup[1])
		if ratio > 1.0:
			neutral_damage = float(maxi(0,int(effect.power)+_stat(actor,"attack")-maxi(0,armor-int(matchup[1]))-reduction)) \
				* float(target.get("neutral_damage_factor",1.0))
		if ratio > 1.0 and not target.statuses.is_empty():
			pierce += int(matchup[2])
		armor = maxi(0,armor-pierce)
	var raw := maxi(0,int(effect.power)+_stat(actor,"attack")-armor-reduction)
	var matched_damage := raw * affinity
	if actor.team == "ally" and disadvantage_factor < 1.0 and attack_kind == "weapon" and base_ratio > 1.0 and target.statuses.is_empty():
		matched_damage *= float(target.get("favored_unexposed_damage_factor",1.0))
	if actor.team == "ally" and attack_kind == "weapon" and base_ratio > 1.0:
		matched_damage *= float(target.get("favored_level_damage_factor",1.0))
	# 弱点武器の防壁軽減で、同じ武器の等倍ダメージを下回らない。
	var power := maxf(matched_damage,float(neutral_damage))*(1.0+cyb*float(control.damage_gain))*float(effect.get("field_damage",1.0))
	if _has_passive(actor,"rush_full") and (effect.get("protocol_turn",false) or effect.get("rush_opening",false)) and target.hp == target.max_hp:
		power *= 1.25
		_mark_passive(event,"rush_full")
	if actor.team == "ally" and target_state.get("fork_round",0) == round_number and target_state.get("fork_owner","") != actor.key:
		power *= 1.25
		target_state.erase("fork_round")
		_mark_passive(event,"fork_relay")
	if _has_passive(actor,"fork_relay") and state.get("relay_round",0) != round_number:
		state.relay_round = round_number
		target_state.fork_round = round_number
		target_state.fork_owner = actor.key
		_mark_passive(event,"fork_relay")
	if _has_passive(target,"vault_layers"):
		if target_state.get("tank_round",0) == round_number:
			power *= 0.92
			_mark_passive(event,"vault_layers")
		target_state.tank_round = round_number
	if target_state.get("vault_cover",false):
		target_state.erase("vault_cover")
		power *= 0.85
		_mark_passive(event,"vault_cover")
	power *= _formation_damage_factor(actor,target,effect)
	var per_hit := roundi(power)
	var first := per_hit
	var bonus := 0
	if effect.get("protocol_turn",false) and not effect.get("burst_hit",false) \
			and (_has_passive(actor,"burst_repeat") or _has_passive(actor,"burst_extra")):
		var repeats: bool = state.get("burst_target",-1) == target.seat
		if repeats and _has_passive(actor,"burst_repeat"):
			first = roundi(power*1.06)
			_mark_passive(event,"burst_repeat")
		var streak: int = int(state.get("burst_streak",0))+1 if repeats else 1
		var base_damage := first + maxi(0,int(effect.get("hits",1))-1)*per_hit
		if streak >= 3 and _has_passive(actor,"burst_extra"):
			streak = 0
			if target.hp > base_damage:
				bonus = roundi(power*0.5)
				_mark_passive(event,"burst_extra")
		effect.burst_hit = true
		state.burst_target = target.seat
		state.burst_streak = streak
	var hits := int(effect.get("hits",1))
	event.hits = mini(hits,1+ceili(float(maxi(0,int(target.hp)-first))/per_hit)) if per_hit > 0 else hits
	if bonus > 0:
		event.hits += 1
	event.affinity = Locale.text("有利") if ratio > 1.0 else (Locale.text("不利") if ratio < 1.0 else "")
	event.guarded = reduction > 0
	_damage(actor,target,maxi(1,first+per_hit*(hits-1)+bonus),event)

func _formation_damage_factor(actor: Dictionary, target: Dictionary, effect: Dictionary) -> float:
	if not data.has("weapon_families"):
		return 1.0
	if actor.team == "ally" and effect.get("rate_key","") == "weapon" and actor.has("formation_cell"):
		if not Formation.ally_is_front(actor.formation_cell):
			return 1.0 - Formation.ALLY_REAR_WEAPON_PENALTY / 100.0
	if actor.team == "enemy" and target.team == "ally" and target.has("formation_cell") \
			and not Formation.ally_is_front(target.formation_cell) and effect.get("pattern","") in ["","single"]:
		for member: Dictionary in allies:
			if member.hp > 0 and member.has("formation_cell") and Formation.ally_is_front(member.formation_cell):
				return 1.0 - Formation.ALLY_REAR_COVER_REDUCTION / 100.0
	return 1.0

func _vault_guard(actor: Dictionary, event: Dictionary) -> void:
	if not _has_passive(actor,"vault_cover") or actor.passive_state.get("cover_used",false):
		return
	var target := {}
	for ally: Dictionary in _living(allies):
		if ally.seat == actor.seat:
			continue
		if target.is_empty() or int(ally.hp)*int(target.max_hp) < int(target.hp)*int(ally.max_hp):
			target = ally
	if not target.is_empty():
		actor.passive_state.cover_used = true
		target.passive_state.vault_cover = true
		_mark_passive(event,"vault_cover")

func _modifier_key(effect: Dictionary) -> String:
	return str(effect.get("modifier_source",str(effect.stat) + ("+" if int(effect.amount) > 0 else "-")))

func _attack_hit_penalty(actor: Dictionary) -> int:
	var total := int(actor.get("attack_hit_penalty",0))
	for modifier: Dictionary in actor.modifiers.values():
		if int(modifier.expires) > round_number:
			total += int(modifier.get("attack_hit_penalty",0))
	return total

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

func _status_effect_layers(actor: Dictionary, kind: String, key := "amount") -> Array:
	var layers: Array = actor.statuses.get(kind,[])
	if layers.size() <= 2 or kind in ["burn","shock"]:
		return layers
	# 感染と遅延は3層目で固有の制限を得る。数値の補正は強い2層を使い、期限は維持する。
	var effective := layers.duplicate()
	var weakest := 0
	for index in range(1,effective.size()):
		if float(effective[index].get(key,0)) <= float(effective[weakest].get(key,0)):
			weakest = index
	effective.remove_at(weakest)
	return effective

func _status_total(actor: Dictionary, kind: String, secondary := false) -> float:
	var key := "secondary" if secondary else "amount"
	var total := 0.0
	for layer: Dictionary in _status_effect_layers(actor,kind,key):
		total += float(layer.get(key,0))
	var cap := float(_status_rule(kind).get("secondary_maximum" if secondary else "maximum",100))
	return minf(total,cap if secondary else cap * _status_effect_factor(actor,kind))

func _status_effect_factor(target: Dictionary, kind: String) -> float:
	return float(target.get("status_effect_factors",{}).get(kind,1.0))

func _apply_status(actor: Dictionary, target: Dictionary, kind: String, bonus: int, event: Dictionary, can_spread := true) -> void:
	var rule := _status_rule(kind)
	if rule.is_empty() or int(target.hp) <= 0 or target.statuses.get(kind,[]).size() >= Modules.STATUS_MAX_STACKS:
		return
	if target.modifiers.has("shield:"+kind) and int(target.modifiers["shield:"+kind].expires) > round_number:
		event.resisted_status = Locale.text(Modules.STATUS_NAMES[kind])
		event.shield_blocked = true
		return
	var resistant: bool = target.get("resistances",[]).has(kind)
	var factor := Modules.STATUS_RESISTANCE_FACTOR if resistant else 1.0
	var state: Dictionary = target.passive_state
	if target.team == "ally" and not state.get("gate_screened",false) and _living(allies).any(func(unit): return _has_passive(unit,"gate_screen")):
		state.gate_screened = true
		event.resisted_status = Locale.text(Modules.STATUS_NAMES[kind])
		_mark_passive(event,"gate_screen")
		return
	if _has_passive(target,"gate_relief") and not state.get("gate_checked",false):
		state.gate_checked = true
		factor *= 0.5
		resistant = true
		_mark_passive(event,"gate_relief")
	if target.team == "ally":
		var family: String = TRIGGER_STATUSES.find_key(kind)
		_pending_triggers.append({"target":target,"family":family,"owner":0})
	var layers: Array = target.statuses.get_or_add(kind,[])
	layers.append({"turns":Modules.STATUS_TURNS,"amount":(int(rule.amount) + bonus) * factor * _status_effect_factor(target,kind),
		"secondary":int(rule.get("secondary",0)) * factor,"source":{"team":actor.team,"key":actor.key}})
	event.resisted = resistant
	event.status = kind
	event.status_name = Locale.text(Modules.STATUS_NAMES[kind])
	event.status_count = layers.size()
	if actor.team == "enemy" and target.team == "ally":
		protocol_observations[kind] = true
	if kind == "burn":
		_round_changed = true
	elif kind == "delay":
		_refresh_pending_order()
	if layers.size() == Modules.STATUS_MAX_STACKS and kind == "delay":
		target["delay_lock_round"] = round_number
		event.get_or_add("delay_locks",[]).append(target.name)
	elif layers.size() == Modules.STATUS_MAX_STACKS and kind == "virus":
		event.get_or_add("heal_locks",[]).append(target.name)
	if can_spread and layers.size() >= 2:
		_spread_status(actor,target,kind,event,layers.size() == 2)

func _is_delay_locked(actor: Dictionary) -> bool:
	return int(actor.get("delay_lock_round",-1)) == round_number

func _is_heal_locked(actor: Dictionary) -> bool:
	return actor.statuses.get("virus",[]).size() >= Modules.STATUS_MAX_STACKS

func _spread_status(actor: Dictionary, target: Dictionary, kind: String, event: Dictionary, nearest_only: bool) -> void:
	var teammates := _living(allies if target.team == "ally" else enemies).filter(func(unit): return unit.seat != target.seat)
	if nearest_only:
		teammates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			var first := _target_distance(target,a)
			var second := _target_distance(target,b)
			return a.seat < b.seat if first == second else first < second)
		teammates = teammates.slice(0,1)
	for teammate: Dictionary in teammates:
		var splash := {}
		_apply_status(actor,teammate,kind,0,splash,false)
		if splash.has("status") or splash.has("resisted_status"):
			event.get_or_add("status_spreads",[]).append({
				"target":teammate.name,"status":Locale.text(Modules.STATUS_NAMES[kind]),"blocked":splash.has("resisted_status")})
		for clue: String in ["passive_names","delay_locks","heal_locks"]:
			if splash.has(clue):
				event.get_or_add(clue,[]).append_array(splash[clue])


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
	var layers := _status_effect_layers(target,"burn")
	if layers.is_empty():
		return {}
	var event := {"kind":"status","actor":target.name,"actor_key":target.key,"team":target.team,
		"round":round_number,"target":"","line":0,"action":Locale.text(Modules.STATUS_NAMES.burn),"damage":0,"heal":0,"spend":0,"skips":[]}
	if target.has("crest_key"):
		event.crest_key = target.crest_key
	var cap := float(_status_rule("burn").maximum) * _status_effect_factor(target,"burn")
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
	# 撃破した個体の輪郭だけを残し、その戦闘で受けた状態は記録しない。
	if target.team == "enemy" and previous_hp > 0 and damage == previous_hp:
		target.defeated_form = enemy_identity_form(target)
	target.hp -= damage
	_queue_hp_trigger(target,previous_hp)
	event.defeated = target.hp == 0
	_round_changed = _round_changed or damage > 0
	if actor.team == "ally":
		metrics[actor.key].damage += damage
	if target.team == "ally":
		metrics[target.key].taken += damage
