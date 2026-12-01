extends RefCounted
## 編成、探索、戦闘の精算を1回の走破の状態として管理する。

const Combat := preload("res://game/combat.gd")
const Capacity := preload("res://game/capacity.gd")
const DEFAULT_LINES := [{"target":"low","action":"heal"}, {"target":"enemy","action":Combat.GEAR_PREFIX}, {"target":"self","action":"guard"}]
const HOME_OWNER := "party"

var data: Dictionary
var seed: int
var position := Vector2i.ZERO
var registered_base := Vector2i.ZERO
var maintenance: int
var cycles := 0
var underway := false
var completed := false
var owned_facilities := {}
var connected_facilities := {}
var recruitment_notice := {}
var discovered := {}
var opened := {}
var emptied_chests := {}
var inventory: Array = []
var _shared: Dictionary
var _budgets: Dictionary
var recruited: Array = ["sift"]
var active: Array = ["sift"]
var hp := {}
var protocols := {}
var triggers := {}
var loot: Array = []
var combat: Combat
var summary := {}
var return_alert := {}
var events: Array[String] = []
var notice := ""
var _id := 0
var _boss_battle := false
var _battle_pool := 0
var _finish_pending := false
var _encounter_rng := RandomNumberGenerator.new()
var _loot_rng := RandomNumberGenerator.new()

## 検証済みの調整値と再現用シードから走破を初期化する。
func _init(config: Dictionary, run_seed: int) -> void:
	data = config
	seed = run_seed
	_encounter_rng.seed = seed
	_loot_rng.seed = seed ^ 0x51F7
	_shared = Capacity.initial(data)
	for y in data.map.size():
		var start: int = data.map[y].find("B")
		if start >= 0:
			position = Vector2i(start,y)
			break
	registered_base = position
	owned_facilities[position] = true
	connected_facilities[position] = true
	for item in data.starting_items:
		grant(item.item, item.owner)
	_budgets = Capacity.initial_budget(data,capacity_breakdown())
	maintenance = maintenance_limit()
	_init_character("sift")
	_reveal()
	_log("中継拠点から探索開始。外周の回収兵とは資材を争う。")

## 座標に対応する地図記号を返す。範囲外は壁。
func tile_at(point: Vector2i) -> String:
	if point.y < 0 or point.y >= data.map.size() or point.x < 0 or point.x >= data.map[point.y].length():
		return "#"
	return data.map[point.y][point.x]

## 拠点の名称を返す。
func base_name(point: Vector2i) -> String:
	var site: Dictionary = data.facilities.get(_key(point), {})
	return site.get("name", "未確保")

## 現在地の地域データを返す。point は地図上の座標。
func region_at(point: Vector2i) -> Dictionary:
	var region: Dictionary = data.regions[0]
	for candidate in data.regions:
		if point.x < candidate.min_x:
			break
		region = candidate
	return region

## 総容量に計上している各種別の配分を返す。
func capacity_breakdown() -> Dictionary:
	return Capacity.distribute(data,active,inventory,_shared,connection_capacity())

## 総容量の配分済みの合計を返す。
func used_capacity() -> int:
	return Capacity.total(capacity_breakdown())

## 予備の部品 key を採用した後の配分合計を返す。
func capacity_with_part(key: String) -> int:
	return used_capacity() + int(data.items[key].cost)

## kind への数値配分を返す。
func allocation(kind: String) -> int:
	return int(_shared.get(kind,0))

## 編集用に現在の予算を返す。変更は適用までセッションに反映しない。
func capacity_budget() -> Dictionary:
	return _budgets.duplicate()

## 編集用にエネルギーとストレージへの現在の投入を返す。
func shared_allocation() -> Dictionary:
	return _shared.duplicate()

## 予算と投入の候補を適用できない理由を返す。可能なら空文字。
func capacity_plan_issue(budget: Dictionary, shared: Dictionary) -> String:
	if not can_edit("allocation"):
		return "予算と投入は接続中の拠点で編集する。"
	var limit := int(data.capacity)
	if not Capacity.shared_valid(shared,limit):
		return "エネルギーとストレージの投入は0〜%dの整数にする。" % limit
	var amounts := Capacity.distribute(data,active,inventory,shared,connection_capacity())
	var issue := Capacity.budget_issue(limit,budget,amounts)
	if not issue.is_empty():
		return issue
	var storage := Capacity.storage_limit(data,int(shared.storage))
	return "ストレージを縮小できない。予備 %d 個 / 変更後 %d 枠、現在の空き %d 枠。" % [
		reserve_count(),storage,reserve_free()] if reserve_count() > storage else ""

## 予算と投入を拠点でまとめて変更する。拒否時は現在の状態を維持する。
func apply_capacity_plan(budget: Dictionary, shared: Dictionary) -> bool:
	var issue := capacity_plan_issue(budget,shared)
	if not issue.is_empty():
		return _reject(issue)
	_budgets = budget.duplicate()
	_shared = shared.duplicate()
	maintenance = mini(maintenance,maintenance_limit())
	_log("予算と投入を適用。")
	return true

## エネルギーまたはストレージへの投入を、適用済み予算内で変更する。
func set_allocation(kind: String, amount: int) -> bool:
	if not _shared.has(kind):
		return _reject("エネルギーまたはストレージを指定する。")
	var shared := shared_allocation()
	shared[kind] = amount
	return apply_capacity_plan(_budgets,shared)

## 個体採用がカテゴリ予算に収まらない理由を返す。
func part_budget_issue(key: String) -> String:
	var item: Dictionary = data.items[key]
	return Capacity.category_issue(_budgets,capacity_breakdown(),Capacity.category_for(item.kind),int(item.cost))

## 基礎、数値配分と共有のエネルギーセルを含めた最大エネルギーを返す。
func maintenance_limit() -> int:
	var maximum := int(data.base_maintenance) + allocation("maintenance") * int(data.maintenance_per_capacity)
	for instance in inventory:
		if instance.owner == HOME_OWNER:
			maximum += int(data.items[instance.key].value)
	return maximum

## 予備品の個体数を返す。
func reserve_count() -> int:
	return inventory.filter(func(item): return item.owner.is_empty()).size()

## 最大ストレージを返す。
func reserve_limit() -> int:
	return Capacity.storage_limit(data,allocation("storage"))

## 現在の空き枠を返す。
func reserve_free() -> int:
	return reserve_limit() - reserve_count()

## required 個の追加が収まらない場合の理由を返す。収まる場合は空文字。
func reserve_issue(required: int) -> String:
	return "ストレージが不足。空き %d 枠、必要 %d 枠。" % [reserve_free(),required] if required > reserve_free() else ""

## id で指定した予備品1個を破棄する。採用品は対象外。
func discard_reserve(id: int) -> bool:
	if combat != null or completed or not return_alert.is_empty() or not recruitment_notice.is_empty():
		return _reject("現在は予備品を整理できない。")
	for index in inventory.size():
		var item: Dictionary = inventory[index]
		if item.id == id and item.owner.is_empty():
			inventory.remove_at(index)
			_log("%s #%d を破棄。" % [data.items[item.key].name,id])
			return true
	return _reject("指定した予備品が見つからない。")

## 施設の接続容量を返す。施設がないマスは0。
func facility_cost(point: Vector2i) -> int:
	return int(data.facilities.get(_key(point),{}).get("connection_cost",0))

## 接続中の施設が占める総容量を返す。
func connection_capacity() -> int:
	var used := 0
	for point: Vector2i in connected_facilities:
		used += facility_cost(point)
	return used

## 接続できない理由を返す。操作可能なら空文字。
func connection_issue(point: Vector2i) -> String:
	if not _can_explore() or position != point or not owned_facilities.has(point):
		return "確保済み施設の現地で接続する。"
	if connected_facilities.has(point):
		return "すでに接続中。"
	var free := int(_budgets.facility) - connection_capacity()
	var cost := facility_cost(point)
	if cost > free:
		return "ベース予算の容量が %d 不足。必要 %d / 空き %d。" % [cost-free,cost,free]
	return ""

## 接続中の施設を解除できない理由を返す。操作可能なら空文字。
func disconnection_issue(point: Vector2i) -> String:
	if not _can_explore() or not connected_facilities.has(position):
		return "接続中の拠点で解除する。"
	if not connected_facilities.has(point):
		return "接続中の施設を選ぶ。"
	if connected_facilities.size() <= 1:
		return "最後の1施設は解除できない。"
	if point == registered_base:
		return "帰還先に登録中。別の施設を帰還先に登録する。"
	return ""

## 現地の確保済み施設に容量を割いて接続する。
func connect_facility(point: Vector2i) -> bool:
	var issue := connection_issue(point)
	if not issue.is_empty():
		return _reject(issue)
	connected_facilities[point] = true
	_log("%s に接続。容量 +%d。" % [base_name(point),facility_cost(point)])
	return true

## 接続中の拠点で施設の接続を解除し、共有容量を返す。
func disconnect_facility(point: Vector2i) -> bool:
	var issue := disconnection_issue(point)
	if not issue.is_empty():
		return _reject(issue)
	connected_facilities.erase(point)
	_log("%s の接続を解除。空き容量 +%d。" % [base_name(point),facility_cost(point)])
	return true

## point にある未確保施設の定義を返す。対象施設がなければ空の辞書を返す。
func facility_offer(point: Vector2i) -> Dictionary:
	if tile_at(point) != "F" or owned_facilities.has(point):
		return {}
	return data.facilities[_key(point)]

## 調整データで定めた1歩のエネルギー費を返す。
func move_cost() -> int:
	return int(data.move_cost)

## 義体の実効能力、プロトコルとトリガーの枠数、使用できるギア攻撃とスキルを返す。
func stats(character: String) -> Dictionary:
	var definition: Dictionary = data.characters[character]
	var values := {"name":definition.name,"hp":int(definition.hp),"attack":int(definition.attack),
		"armor":int(definition.armor),"speed":int(definition.speed),"gear_attacks":{},
		"slots":int(data.base_slots),"triggers":int(data.base_trigger_slots),"skills":[]}
	if not definition.skill.is_empty():
		values.skills.append(definition.skill)
	for instance in inventory:
		if instance.owner != character:
			continue
		var item: Dictionary = data.items[instance.key]
		match item.kind:
			"gear":
				if item.stat == "power":
					values.gear_attacks[Combat.GEAR_PREFIX + str(instance.id)] = int(item.value)
				else:
					values[item.stat] += int(item.value)
			"skill":
				if not values.skills.has(item.value):
					values.skills.append(item.value)
			_:
				values[item.stat] += int(item.value)
	return values

## 義体の行に設定できる基礎行動、ギア攻撃と採用スキルを返す。
func available_actions(character: String) -> Array:
	var values := stats(character)
	var actions: Array = values.gear_attacks.keys() + Combat.ACTIONS.keys()
	for skill in values.skills:
		actions.append("skill:" + skill)
	return actions

## 採用中のギアの個体数を返す。
func gear_count(character: String) -> int:
	var count := 0
	for instance in inventory:
		if instance.owner == character and data.items[instance.key].kind == "gear":
			count += 1
	return count

## 行動の表記を返す。攻撃ギアは個体名と番号を表示する。
func action_name(action: String) -> String:
	if action.begins_with(Combat.GEAR_PREFIX) and action != Combat.GEAR_PREFIX:
		var id := int(action.trim_prefix(Combat.GEAR_PREFIX))
		for instance in inventory:
			if instance.id == id:
				return "%s #%02dで攻撃" % [data.items[instance.key].name,id]
		return "ギア #%02dで攻撃" % id
	return Combat.action_name(action,data)

## 現在の場所と状態でカテゴリを編集できるか返す。
func can_edit(kind: String) -> bool:
	return (combat == null and summary.is_empty() and loot.is_empty() and not completed
		and return_alert.is_empty() and recruitment_notice.is_empty() and (kind in ["skill","line","trigger"] or connected_facilities.has(position)))

## 部品定義 key から個体を作成して返す。owner が空なら予備品となる。
func grant(key: String, owner := "") -> int:
	if owner.is_empty() and reserve_free() < 1:
		_reject(reserve_issue(1))
		return -1
	_id += 1
	inventory.append({"id":_id,"key":key,"owner":owner})
	return _id

## 予備の個体をキャラまたは共通枠に採用する。不可時は理由を通知する。
func equip(id: int, owner: String) -> bool:
	for instance in inventory:
		if instance.id != id:
			continue
		var item: Dictionary = data.items[instance.key]
		if not can_edit(item.kind):
			return _reject("この部品は接続中の拠点で編集する。" if combat == null else "戦闘中は変更できない。")
		if not instance.owner.is_empty():
			return _reject("使用中の個体は取り外してから採用する。")
		if item.kind == "maintenance":
			if owner != HOME_OWNER:
				return _reject("エネルギーセルは共通枠に採用する。")
		elif not active.has(owner):
			return _reject("編成中のキャラを選ぶ。")
		if item.kind == "gear" and gear_count(owner) >= Capacity.GEAR_SLOTS:
			return _reject("ギアの共通枠は%d個まで。先に使用中のギアを外す。" % Capacity.GEAR_SLOTS)
		var issue := part_budget_issue(instance.key)
		if not issue.is_empty():
			return _reject(issue)
		instance.owner = owner
		_log("%s #%d を採用。" % [item.name, id])
		return true
	return _reject("個体が見つからない。")

## 採用中の個体を外して予備に戻す。
func unequip(id: int) -> bool:
	for instance in inventory:
		if instance.id != id or instance.owner.is_empty():
			continue
		var item: Dictionary = data.items[instance.key]
		if not can_edit(item.kind):
			return _reject("この部品は現在取り外せない。")
		var issue := reserve_issue(1)
		if not issue.is_empty():
			return _reject(issue)
		var owner: String = instance.owner
		instance.owner = ""
		if owner == HOME_OWNER:
			maintenance = mini(maintenance,maintenance_limit())
		else:
			_normalize(owner)
		_log("%s #%d を予備へ戻した。" % [item.name,id])
		return true
	return _reject("採用品が見つからない。")

## 仲間を出撃または待機に切り替える。待機にすると所持部品は予備に戻る。
func set_active(character: String, enabled: bool) -> bool:
	if not can_edit("party") or not recruited.has(character) or active.has(character) == enabled:
		return _reject("ここでは編成を変更できない。")
	if enabled:
		if active.size() >= int(data.max_party):
			return _reject("編成人数は最大%d人。" % int(data.max_party))
		var amounts := Capacity.distribute(data,active + [character],inventory,_shared,connection_capacity())
		var issue := Capacity.budget_issue(int(data.capacity),_budgets,amounts)
		if not issue.is_empty():
			return _reject(issue)
		active.append(character)
	else:
		if active.size() == 1:
			return _reject("出撃する義体が1人以上必要。")
		var required := inventory.filter(func(item): return item.owner == character).size()
		var issue := reserve_issue(required)
		if not issue.is_empty():
			return _reject(issue)
		active.erase(character)
		for instance in inventory:
			if instance.owner == character:
				instance.owner = ""
		_normalize(character)
	_log("%s を%s。" % [data.characters[character].name, "編成に追加" if enabled else "待機に変更"])
	return true

## 末尾追加または既存行更新を行う。index は0始まり。
func set_line(character: String, index: int, target: String, action: String) -> bool:
	if not can_edit("line") or not active.has(character):
		return _reject("ここではプロトコルを変更できない。")
	var lines: Array = protocols[character]
	if index < 0 or index > lines.size() or index >= stats(character).slots:
		return _reject("プロトコルの行数上限に達した。")
	var unchanged_action: bool = index < lines.size() and lines[index].action == action
	if not Combat.TARGETS.has(target) or (not unchanged_action and not available_actions(character).has(action)):
		return _reject("対象または行動を設定できない。")
	var line := {"target":target,"action":action}
	if index == lines.size():
		lines.append(line)
	else:
		lines[index] = line
	notice = ""
	return true

## 指定行を削除する。
func remove_line(character: String, index: int) -> bool:
	if not can_edit("line") or not active.has(character) or index < 0 or index >= protocols[character].size():
		return _reject("削除できる行がない。")
	protocols[character].remove_at(index)
	return true

## 指定行を相対位置 direction に移す。
func move_line(character: String, index: int, direction: int) -> bool:
	if not can_edit("line") or not active.has(character):
		return _reject("ここではプロトコルを変更できない。")
	var lines: Array = protocols[character]
	var destination := index + direction
	if index < 0 or index >= lines.size() or destination < 0 or destination >= lines.size():
		return _reject("行を移動できない。")
	var line: Dictionary = lines[index]
	lines.remove_at(index)
	lines.insert(destination,line)
	return true

## トリガーを末尾に追加するか、指定した設定を更新する。
func set_trigger(character: String, index: int, condition: String, action: String) -> bool:
	if not can_edit("trigger") or not active.has(character):
		return _reject("ここではトリガーを変更できない。")
	var rules: Array = triggers[character]
	if index < 0 or index > rules.size() or index >= stats(character).triggers:
		return _reject("トリガーの設定枠が足りない。")
	if condition != Combat.LOW_HP_TRIGGER or action != "heal":
		return _reject("この条件と行動の組は設定できない。")
	for other in rules.size():
		if other != index and rules[other].condition == condition:
			return _reject("同じ条件は義体ごとに1つまで設定できる。")
	var rule := {"condition":condition,"action":action}
	if index == rules.size():
		rules.append(rule)
	else:
		rules[index] = rule
	notice = ""
	return true

## 指定したトリガーを外す。
func remove_trigger(character: String, index: int) -> bool:
	if not can_edit("trigger") or not active.has(character) or index < 0 or index >= triggers[character].size():
		return _reject("削除できるトリガーがない。")
	triggers[character].remove_at(index)
	notice = ""
	return true

## 上下左右へ1歩移動し、宝箱、施設や遭遇の到着処理を行う。
func move(direction: Vector2i) -> bool:
	if not _can_explore():
		return false
	if absi(direction.x) + absi(direction.y) != 1:
		return _reject("上下左右に1マスずつ進める。")
	var next := position + direction
	var tile := tile_at(next)
	if tile == "#":
		return _reject("壁は通れない。")
	if tile in ["X","D"] and not opened.has(next):
		return _reject("隣の障害物・扉を開通させる。")
	var cost := move_cost()
	if not _spend(cost, "移動"):
		return false
	underway = true
	position = next
	_reveal()
	match tile:
		"C":
			if not emptied_chests.has(position):
				emptied_chests[position] = true
				loot = data.chests[_key(position)].duplicate()
				_log("固定宝箱に%d個の部品。" % loot.size())
		"F":
			var site := facility_offer(position)
			if not site.is_empty():
				_secure_facility(site)
		".","R","X","D":
			_roll_encounter()
	_finish_if_empty()
	return true

## 現在地に隣接する障害物または扉を開通する。
func clear_tile(point: Vector2i) -> bool:
	if not _can_explore() or absi(point.x - position.x) + absi(point.y - position.y) != 1:
		return _reject("隣接する障害物・扉を選ぶ。")
	var tile := tile_at(point)
	if tile not in ["X","D"] or opened.has(point):
		return _reject("ここはすでに通行可能。")
	var cost := int(data.debris_cost if tile == "X" else data.door_cost)
	var action := "障害物除去" if tile == "X" else "扉のハック"
	if not _spend(cost, action):
		return false
	underway = true
	opened[point] = true
	discovered[point] = true
	_log("%s。通路が開いた。エネルギー −%d。" % [action,cost])
	_finish_if_empty()
	return true

func _secure_facility(site: Dictionary) -> void:
	owned_facilities[position] = true
	var character: String = site.recruit
	if recruited.has(character):
		_log("%s を確保。" % site.name)
		return
	recruited.append(character)
	_init_character(character)
	recruitment_notice = {"name":site.name,"recruit":character}
	_log("%s を確保。%s が合流。" % [site.name,data.characters[character].name])

## 現在地で帰還先を登録するか、最終 AI との交戦を開始する。
func interact() -> bool:
	if not _can_explore():
		return false
	if connected_facilities.has(position):
		return register_base()
	if tile_at(position) == "A":
		return start_battle(data.boss_group,true)
	return _reject("現在地に調べるものがない。")

## 初回加入の通知を閉じ、エネルギーが尽きている場合は登録先へ帰還する。
func dismiss_recruitment() -> bool:
	if recruitment_notice.is_empty():
		return false
	recruitment_notice.clear()
	_finish_if_empty()
	return true

## 戦闘または宝箱の候補をすべて確定する。候補がなければ何もしない。
func confirm_all_loot() -> bool:
	if loot.is_empty():
		return false
	var decisions: Array[bool] = []
	decisions.resize(loot.size())
	decisions.fill(true)
	return confirm_loot(decisions)

## 候補順の decisions で予備品を確定し、戦闘結果を閉じる。
## 不正な選択や処理済みの候補には何もせず false を返す。
func confirm_loot(decisions: Array) -> bool:
	if (loot.is_empty() and summary.is_empty()) or decisions.size() != loot.size():
		return false
	if decisions.any(func(keep): return not keep is bool):
		return false
	var issue := reserve_issue(decisions.count(true))
	if not issue.is_empty():
		return _reject(issue)
	for index in loot.size():
		var key: String = loot[index]
		var name: String = data.items[key].name
		if decisions[index]:
			var id := grant(key)
			_log("%s #%d を予備に保管。" % [name,id])
		else:
			_log("%s を見送った。" % name)
	loot.clear()
	summary.clear()
	_finish_if_empty()
	return true

## 現在地が接続中なら、帰還先に登録する。
func register_base() -> bool:
	if not _can_explore() or not connected_facilities.has(position):
		return _reject("接続中の拠点で登録する。")
	if registered_base == position:
		return _reject("この拠点は帰還先に登録済み。")
	registered_base = position
	_log("%s を帰還先に登録。" % base_name(position))
	return true

## 自動帰還の通知を閉じ、探索操作を再開する。
func dismiss_return_alert() -> bool:
	if return_alert.is_empty():
		return false
	return_alert = {}
	return true

## 同じ探索周期を閉じ、登録済みの拠点へ帰還する。
func return_to_base() -> bool:
	if not _can_explore() or not underway:
		return _reject("帰還できる探索がない。")
	_return(false)
	return true

## 敵の種別リストを現在地での戦闘に変える。is_boss は走破の決着戦を示す。
func start_battle(group: Array, is_boss: bool) -> bool:
	if not _can_explore() or group.is_empty():
		return false
	var allies: Array = []
	var gear_names := {}
	for index in active.size():
		var character: String = active[index]
		var values := stats(character)
		for action in values.gear_attacks:
			gear_names[action] = action_name(action)
		allies.append({
			"key":character,"name":values.name,"hp":hp[character],"max_hp":values.hp,"row":index,
			"attack":values.attack,"armor":values.armor,"speed":values.speed,"gear_attacks":values.gear_attacks,
			"skills":values.skills,"lines":protocols[character],"triggers":triggers[character],
		})
	var opponents: Array = []
	for index in group.size():
		var key: String = group[index]
		var def: Dictionary = data.enemies[key]
		opponents.append({
			"key":key,"name":"%s %02d" % [def.name,index + 1] if group.count(key) > 1 else def.name,
			"hp":int(def.hp),"max_hp":int(def.hp),"row":index,
			"attack":int(def.attack),"armor":int(def.armor),"speed":int(def.speed),"attack_power":int(def.attack_power),"gear_attacks":{},
			"skills":[],"lines":[{"target":"enemy","action":Combat.ENEMY_ATTACK}],
		})
	_battle_pool = maintenance
	_boss_battle = is_boss
	combat = Combat.new(data,allies,opponents,maintenance,gear_names)
	_log("最終 AI と交戦。" if is_boss else "%sで敵に遭遇。" % region_at(position).name)
	return true

## 戦闘を1刻み進めてログを返す。決着が出た刻みで精算する。
func step_battle() -> Dictionary:
	if combat == null:
		return {}
	var event: Dictionary = combat.step()
	maintenance = combat.maintenance
	if not combat.result.is_empty():
		_settle_battle()
	return event

func _init_character(character: String) -> void:
	var values := stats(character)
	var lines := DEFAULT_LINES.slice(0,int(data.base_slots)).duplicate(true)
	if lines.size() > 1 and not values.gear_attacks.is_empty():
		lines[1].action = values.gear_attacks.keys()[0]
	protocols[character] = lines
	triggers[character] = []
	hp[character] = values.hp

func _normalize(character: String) -> void:
	var values := stats(character)
	hp[character] = mini(int(hp[character]), int(values.hp))
	var lines: Array = protocols[character]
	var actions := available_actions(character)
	protocols[character] = lines.filter(func(line): return actions.has(line.action) or str(line.action).begins_with(Combat.GEAR_PREFIX)).slice(0,int(values.slots))

	triggers[character] = triggers[character].slice(0,int(values.triggers))

func _key(point: Vector2i) -> String:
	return "%d,%d" % [point.x,point.y]

func _reveal() -> void:
	var radius := int(data.reveal_radius)
	for dy in range(-radius,radius + 1):
		for dx in range(-radius,radius + 1):
			var point := position + Vector2i(dx,dy)
			if absi(dx) + absi(dy) <= radius and point.x >= 0 and point.y >= 0 and point.y < data.map.size() and point.x < data.map[point.y].length():
				discovered[point] = true

func _can_explore() -> bool:
	return (combat == null and summary.is_empty() and loot.is_empty() and return_alert.is_empty()
		and recruitment_notice.is_empty() and not completed and not _finish_pending)

func _reject(reason: String) -> bool:
	notice = reason
	return false

func _log(message: String) -> void:
	notice = ""
	events.append(message)
	if events.size() > 40:
		events.pop_front()

func _spend(cost: int, title: String) -> bool:
	if maintenance < cost:
		_auto_return("%sに必要なエネルギーが足りない。" % title,cost)
		return false
	maintenance -= cost
	notice = ""
	return true

func _roll_encounter() -> void:
	var region := region_at(position)
	if _encounter_rng.randf() < float(region.chance):
		var groups: Array = region.groups
		start_battle(groups[_encounter_rng.randi_range(0,groups.size()-1)],false)

func _auto_return(reason: String, needed := 0) -> void:
	return_alert = {"reason":reason,"destination":registered_base,"needed":needed,"available":maintenance}
	_return(false)

func _return(wipe: bool) -> void:
	position = registered_base
	maintenance = maintenance_limit()
	underway = false
	cycles += 1
	if wipe:
		for character in recruited:
			hp[character] = stats(character).hp
	_log("%s へ帰還。エネルギーを補充。探索 %d 周期終了。" % [base_name(registered_base),cycles])

func _finish_if_empty() -> void:
	if combat != null or not summary.is_empty() or not loot.is_empty() or not recruitment_notice.is_empty():
		return
	if maintenance <= 0 and underway:
		_auto_return("エネルギーを使い切った。")
	if _finish_pending:
		completed = true
		_finish_pending = false
		_log("旧人類 AI を停止。走破完了。")

func _settle_battle() -> void:
	var battle := combat
	var defeated: Array = []
	var after_spend := 0
	combat = null
	for actor in battle.allies:
		hp[actor.key] = actor.hp
	if battle.result == "wipe":
		_return(true)
	else:
		var drops: Array = region_at(position).drops
		for enemy in battle.enemies:
			if int(enemy.hp) == 0:
				defeated.append(enemy.key)
				loot.append(drops[_loot_rng.randi_range(0,drops.size()-1)])
		after_spend = _recover()
	if _boss_battle and battle.result == "win":
		_finish_pending = true
	var battle_spend := _battle_pool - battle.maintenance
	summary = {"result":battle.result,"boss":_boss_battle,"round":battle.round_number,"defeated":defeated,
		"battle_spend":battle_spend,"after_spend":after_spend,
		"starting_maintenance":_battle_pool,
		"total_spend":battle_spend + after_spend,"metrics":battle.metrics,"executed":battle.executed,
		"triggered":battle.triggered,"passed":battle.passed,"ranked_actions":battle.action_rankings(),
		"last_action":{} if battle.history.is_empty() else battle.history.back()}
	_log("戦闘終了 | %s · 撃破 %d · 候補 %d · エネルギー −%d。" % [Combat.RESULTS[battle.result],defeated.size(),loot.size(),summary.total_spend])

func _recover() -> int:
	var cost := int(data.recovery_cost)
	var heal := int(data.recovery_hp)
	var before := maintenance
	for character in active:
		var maximum: int = stats(character).hp
		while hp[character] < maximum and maintenance >= cost:
			hp[character] = mini(maximum,int(hp[character]) + heal)
			maintenance -= cost
	return before - maintenance
