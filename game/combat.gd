extends RefCounted
## 行動を一刻みずつ実行し、描画と独立した戦闘ログを返す。

const TARGETS := {"enemy":"一番近い敵", "low":"HP 50% 以下の味方", "self":"自身"}
const ACTIONS := {"guard":"防御", "heal":"回復"}
const GEAR_PREFIX := "gear:"
const LOW_HP_TRIGGER := "ally_hp_cross_below"
const TRIGGER_ACTIONS := {LOW_HP_TRIGGER:"heal"}
const ENEMY_ATTACK := "enemy_attack"
const RESULTS := {"win":"勝利", "escape":"敵逃走", "wipe":"全滅", "retreat":"逃走"}
const ACTION_RANK_LIMIT := 5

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
var _pending_target := {}
var _pending_owner := 0
var _triggered_this_round := {}
var _round_changed := false
var _random_stall := false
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

## 生存中の稼働ユニットの平均LUKを反映した逃走成功率を百分率で返す。
func retreat_chance() -> float:
	var living := _living(allies)
	var luck := 0
	for actor in living:
		luck += int(actor.get("luck",0))
	var tuning: Dictionary = data.get("retreat",{})
	return clampf(float(tuning.get("base_percent",75)) + float(luck) / maxi(1,living.size()) * float(tuning.get("luk_percent_per_point",0.5)),0.0,100.0)

## 0以上100未満の抽選値で逃走を判定する。失敗時も戦闘状態は試行記録以外変えない。
func try_retreat(roll: float) -> bool:
	if not can_retreat():
		return false
	_retreat_round = round_number
	var chance := retreat_chance()
	retreat_failed = chance < 100.0 and roll >= chance
	if not retreat_failed:
		result = "retreat"
	return not retreat_failed

## 攻撃ログや被害を加えず、開発者モードの勝利として結果を返せる状態にする。
func skip_as_victory() -> void:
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
		if _cursor >= _order.size():
			_dry_rounds = 0 if _round_changed else _dry_rounds + 1
			if not _round_changed and (not _random_stall or _dry_rounds >= int(data.reliability.dry_round_limit)):
				result = "escape"
				break
			round_number += 1
			_start_round()
		var actor: Dictionary = _order[_cursor]
		_cursor += 1
		if actor.hp <= 0:
			continue
		actor.guard = false
		var event := _attempt(actor)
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
	if target == "low":
		return "HP %d%% 以下の味方" % int(config.low_hp_percent)
	return TARGETS.get(target, target)

## 発動と設定に共通する条件名。condition は条件IDで、省略時は味方HPの閾値。
static func trigger_condition_name(config: Dictionary, condition := LOW_HP_TRIGGER) -> String:
	if condition == LOW_HP_TRIGGER:
		return "味方 HP が %d%% 未満になった瞬間" % int(config.trigger_hp_percent)
	return condition

## ユニットごとの実行上位を返す。同じ回数の内容は、最初に実行した順に並ぶ。
func action_rankings() -> Dictionary:
	var ranked := {}
	for actor in allies:
		ranked[actor.key] = _ranked_actions_for(actor)
	return ranked

func _ranked_actions_for(actor: Dictionary) -> Array:
	var counts := {}
	for event in history:
		if event.team != "ally" or event.actor_key != actor.key or event.kind == "pass":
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

func _start_round() -> void:
	_order = _living(allies) + _living(enemies)
	_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.speed != b.speed:
			return a.speed > b.speed
		if a.team != b.team:
			return a.team == "ally"
		return a.seat < b.seat)
	_cursor = 0
	_round_changed = false
	_random_stall = false
	_triggered_this_round.clear()

func _living(side: Array) -> Array:
	return side.filter(func(actor: Dictionary) -> bool: return int(actor.hp) > 0)

func _resolve_target(actor: Dictionary, rule: String) -> Dictionary:
	match rule:
		"self":
			return actor
		"enemy":
			var opponents := _living(enemies if actor.team == "ally" else allies)
			opponents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_distance := absi(int(actor.row) - int(a.row))
				var b_distance := absi(int(actor.row) - int(b.row))
				return a_distance < b_distance if a_distance != b_distance else a.seat < b.seat)
			return {} if opponents.is_empty() else opponents[0]
		"low":
			var friends := _living(allies if actor.team == "ally" else enemies)
			friends = friends.filter(func(friend: Dictionary) -> bool:
				return int(friend.hp) * 100 <= int(friend.max_hp) * int(data.low_hp_percent))
			friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var left := int(a.hp) * int(b.max_hp)
				var right := int(b.hp) * int(a.max_hp)
				return left < right if left != right else a.seat < b.seat)
			return {} if friends.is_empty() else friends[0]
	return {}

func _effect(actor: Dictionary, action: String) -> Dictionary:
	match action:
		ENEMY_ATTACK:
			return {"effect":"attack","power":actor.attack_power,"cost":0,"rate_key":"enemy"}
		"guard":
			return {"effect":"guard","power":0,"cost":0}
		"heal":
			return {"effect":"heal","power":data.field_heal.power,"cost":data.field_heal.cost}
	if action.begins_with(GEAR_PREFIX) and actor.gear_attacks.has(action):
		return {"effect":"attack","power":actor.gear_attacks[action],"cost":0,"rate_key":"weapon",
			"accuracy_bonus":actor.get("gear_accuracy",{}).get(action,0)}
	if action.begins_with("skill:"):
		var key := action.trim_prefix("skill:")
		if actor.skills.has(key):
			var effect: Dictionary = data.skills[key].duplicate()
			effect.rate_key = "attack_skill" if effect.effect == "attack" else "heal"
			effect.accuracy_bonus = actor.get("skill_accuracy",{}).get(key,0)
			effect.power = int(effect.power) + int(actor.get("skill_power_bonus",{}).get(key,0))
			return effect
	return {}

func _cannot_act(actor: Dictionary, target: Dictionary, target_rule: String, action: String, effect: Dictionary) -> String:
	if target.is_empty():
		return "瀕死の味方なし" if target_rule == "low" else "対象なし"
	if effect.is_empty():
		if action.begins_with(GEAR_PREFIX):
			return "攻撃ギア未設定" if action == GEAR_PREFIX else "攻撃ギア未採用"
		return "スキル未採用"
	match effect.effect:
		"attack":
			if target.team == actor.team:
				return "攻撃は敵のみ"
		"guard":
			if target != actor:
				return "防御は自身のみ"
		"heal":
			if target.team != actor.team:
				return "回復は味方のみ"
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
		var target := _resolve_target(actor, line.target)
		var effect := _effect(actor, line.action)
		var reason := _cannot_act(actor, target, line.target, line.action, effect)
		if not reason.is_empty():
			_add_skip(event, index + 1, target, line.target, line.action, reason)
			continue
		event.kind = effect.effect
		event.target = target.name
		event.line = index + 1
		event.action = line.action
		var previous_hp: int = target.hp
		_apply(actor, target, effect, event)
		if event.kind == "attack" and not event.failed:
			_queue_trigger(target,previous_hp)
		if actor.team == "ally":
			var label := _line_label(event.line, line.target, line.action)
			executed[actor.key][label] = executed[actor.key].get(label, 0) + 1
		break
	return event

func _queue_trigger(target: Dictionary, previous_hp: int) -> void:
	if target.team == "ally" and target.hp > 0 and _below_trigger_threshold(target,int(target.hp)) and not _below_trigger_threshold(target,previous_hp):
		_pending_target = target
		_pending_owner = 0

func _below_trigger_threshold(target: Dictionary, hp: int) -> bool:
	return hp * 100 < int(target.max_hp) * int(data.trigger_hp_percent)

func _next_trigger() -> Dictionary:
	# 候補順は出撃順。先の回復で条件を満たさなくなった場合は残りを破棄する。
	while not _pending_target.is_empty() and _pending_owner < allies.size():
		if _pending_target.hp <= 0 or not _below_trigger_threshold(_pending_target,int(_pending_target.hp)):
			break
		var actor: Dictionary = allies[_pending_owner]
		_pending_owner += 1
		if actor.hp <= 0 or _triggered_this_round.has(actor.key):
			continue
		var rules: Array = actor.get("triggers",[])
		if not rules.has({"condition":LOW_HP_TRIGGER,"action":"heal"}):
			continue
		var effect := _effect(actor,"heal")
		if not _cannot_act(actor,_pending_target,"","heal",effect).is_empty():
			continue
		var event := {"kind":"heal","source":"trigger","condition":LOW_HP_TRIGGER,"actor":actor.name,
			"actor_key":actor.key,"team":actor.team,"round":round_number,"target":_pending_target.name,
			"line":0,"action":"heal","damage":0,"heal":0,"spend":0,"skips":[]}
		_apply(actor,_pending_target,effect,event)
		_triggered_this_round[actor.key] = true
		triggered[actor.key] += 1
		return event
	_pending_target = {}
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

## 行動または追加軽減の最終成功率。rate と bonus はパーセントポイント。
static func adjusted_percent(rate: int, luck: int, bonus: int, reliability: Dictionary) -> int:
	return clampi(rate + luck * int(reliability.luck_per_point) + bonus,0,100)

func _roll(rate: int) -> bool:
	return rate >= 100 or (rate > 0 and _rng.randi_range(1,100) <= rate)

func _apply(actor: Dictionary, target: Dictionary, effect: Dictionary, event: Dictionary) -> void:
	var reliability: Dictionary = data.reliability
	var rate_key: String = effect.get("rate_key",effect.effect)
	event.success_percent = adjusted_percent(int(reliability[rate_key]),int(actor.get("luck",0)),int(effect.get("accuracy_bonus",0)),reliability)
	event.failed = not _roll(event.success_percent)
	if effect.effect == "heal":
		event.spend = 0 if _free_energy else int(effect.cost)
		maintenance -= event.spend
		_round_changed = _round_changed or event.spend > 0
	if event.failed:
		_random_stall = _random_stall or event.success_percent > 0
		return
	match effect.effect:
		"attack":
			var reduction := int(data.guard_reduction) if target.guard else 0
			var armor_reduction := 0
			var raw := maxi(0,int(effect.power) + int(actor.attack) - int(target.armor) - reduction)
			for proc in target.get("armor_procs",[]):
				if armor_reduction >= raw:
					break
				var rate := adjusted_percent(int(proc.chance),int(target.get("luck",0)),0,reliability)
				if _roll(rate):
					armor_reduction += mini(raw-armor_reduction,int(proc.reduction))
					_random_stall = _random_stall or rate < 100
			event.armor_reduction = armor_reduction
			var damage := mini(int(target.hp),raw-armor_reduction)
			event.damage = damage
			target.hp -= damage
			event.defeated = target.hp == 0
			event.guarded = reduction > 0
			_round_changed = _round_changed or damage > 0
			if actor.team == "ally":
				metrics[actor.key].damage += damage
			if target.team == "ally":
				metrics[target.key].taken += damage
		"guard":
			actor.guard = true
		"heal":
			var healed := mini(int(effect.power), int(target.max_hp - target.hp))
			event.heal = healed
			target.hp += healed
			_round_changed = true
			if actor.team == "ally":
				metrics[actor.key].healing += healed
