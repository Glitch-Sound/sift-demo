extends SceneTree

const NearRecruit := preload("res://tests/near_recruit_fixture.gd")
const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")

var session_script: Script
var tuning_script: Script
var combat_script: Script
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for path in ["res://game/session.gd", "res://game/tuning.gd", "res://game/combat.gd"]:
		if not ResourceLoader.exists(path):
			_expect(false, "未実装: " + path)
	if failures > 0:
		quit(1)
		return
	session_script = load("res://game/session.gd")
	tuning_script = load("res://game/tuning.gd")
	combat_script = load("res://game/combat.gd")
	_test_site_depletion()
	_test_shared_storage_pool()
	_test_unified_module_budget()
	_test_capacity()
	_test_storage_limited_gear()
	_test_gear_action()
	_test_module_fusion()
	_test_fusion_intake()
	_test_fusion_module_effects()
	_test_allocations()
	_test_energy_from_allocation()
	_test_capacity_budget_transfer()
	_test_budget_boundaries()
	_test_storage()
	_test_resource_rings()
	_test_energy_outer_arc()
	_test_storage_outer_arc()
	_test_capacity_mix()
	_test_capacity_sector_order()
	await _test_long_capacity_readings()
	_test_facility_capacity_ring()
	_test_editing()
	_test_field_recruitment()
	_test_initial_protocols()
	_test_recruit_starting_weapon()
	_test_waiting_weapon_protocols()
	_test_pickup()
	_test_all_loot()
	_test_independent_limits()
	_test_shared_protocol_budget()
	_test_persistence()
	_test_diagonal_visibility()
	_test_return()
	_test_shortage()
	_test_return_after_rewards()
	_test_expansion()
	_test_south_loop()
	_test_encounters()
	_test_module_drops()
	_test_battle_formation()
	_test_hate_opening()
	_test_hate_modules()
	_test_early_patrol()
	_test_guard_rechallenge()
	_test_guard_builds()
	_test_retreat()
	_test_unit_formation()
	_test_facility()
	_test_facility_revisit()
	_test_disconnections()
	_test_network_tradeoff()
	_test_reserve_protection()
	_test_compute_drops()
	_test_compute_intake()
	_test_compute_window()
	_test_compute_wipe()
	_test_tuning()
	_test_targets()
	_test_priorities()
	_test_invalid_actions()
	_test_trigger_crossing()
	_test_ally_response_triggers()
	_test_trigger_cadence()
	_test_ranked_actions()
	_test_trigger_editor()
	_test_recovery()
	_test_recovery_shortfall()
	_test_wipe()
	_test_escape()
	_test_unit_growth()
	_test_level_xp_table()
	_test_no_growth()
	_test_action_miss()
	_test_minimum_damage()
	_test_required_ai_build_balance()
	_test_required_ai_status_matchups()
	_test_untyped_attack_against_named_ai()
	_test_neutral_attack_against_named_ai()
	_test_favored_status_window_against_required_ai()
	_test_optional_ai_balance()
	_test_ai_firmware()
	_test_action_effect()
	_test_protocol_expansion()
	_test_protocol_preview_mode()
	_test_modern_module_combat()
	_test_support_accuracy_tradeoff()
	_test_hunger_cleanse()
	_test_status_stacks()
	_test_enemy_status_chance()
	_test_status_spread()
	_test_relay_without_recruit()
	_test_boss_party_size()
	print("ルール検証: %d 件、失敗 %d 件" % [checks, failures])
	quit(int(failures > 0))

func _expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _data() -> Dictionary:
	return tuning_script.read().data

func _session(quiet := true):
	var data := NearRecruit.apply(_data())
	if quiet:
		for region in data.regions:
			region.chance = 0
	return session_script.new(data, int(data.seed))

# REQ-037-S02
func _test_battle_formation() -> void:
	var config := _data()
	var group := ["runner","scout","drone"]
	var sizes := group.map(func(key): return _configured_enemy_size(config,key))
	var snapshots := []
	for run_seed in [71,71,72]:
		var game = session_script.new(config,run_seed)
		for key in ["pulse","patch"]:
			game.recruited.append(key)
			game.active.append(key)
			game._init_character(key)
		var rolls: Array = [game._encounter_rng.state,game._loot_rng.state,game._compute_drop_rng.state]
		if not game.start_battle(group,false):
			_expect(false,"配置を伴う戦闘を開始する")
			return
		var battle = game.combat
		var friendly: Array = battle.allies.map(func(actor): return actor.get("formation_cell"))
		var hostile: Array = battle.enemies.map(func(actor): return actor.get("formation_cell"))
		_expect(friendly == [Vector2i(1,2),Vector2i(0,0),Vector2i(0,4)],"初期位置を重複しない3段にする")
		_check_formation_footprints(friendly,Vector2i(3,6))
		_check_formation_footprints(hostile,Vector2i(8,6),sizes)
		_expect(battle.enemies.map(func(actor): return actor.get("formation_size")) == sizes,"敵は調整データの面積を占有する")
		_expect(rolls == [game._encounter_rng.state,game._loot_rng.state,game._compute_drop_rng.state],
			"配置で既存の乱数を進めない")
		for index in 5:
			battle.step()
		_expect(hostile == battle.enemies.map(func(actor): return actor.get("formation_cell"))
			and friendly == battle.allies.map(func(actor): return actor.get("formation_cell")),"行動後も最初の配置を保つ")
		snapshots.append([hostile,battle.history.duplicate(true)])
	_expect(snapshots[0][0] == snapshots[1][0] and snapshots[1][0] != snapshots[2][0],"シードで再現し、別シードでは配置が変わる")
	_expect(snapshots[1][1] == snapshots[2][1],"配置が異なっても対象、ダメージや行動順は同じ")

	var previous_area := 0
	for key in ["scout","runner","drone","sentinel","warden","patrol","ai"]:
		var size := _configured_enemy_size(config,key)
		var area := size.x * size.y
		_expect(area >= 4 and area > previous_area,"敵が強くなるほど占有面積が増える: " + key)
		previous_area = area
	var groups := [config.boss_group]
	for post: Dictionary in config.guard_posts.values():
		groups.append([post.enemy])
	for region: Dictionary in config.regions:
		groups.append_array(region.groups)
		if region.has("patrol_group"):
			groups.append(region.patrol_group)
	var tested := {}
	for encounter: Array in groups:
		if tested.has(encounter):
			continue
		tested[encounter] = true
		var sample = session_script.new(config,72)
		if not sample.start_battle(encounter,false):
			_expect(false,"実際の遭遇グループを配置する: " + str(encounter))
			continue
		var actors: Array = sample.combat.enemies
		var expected := encounter.map(func(key): return _configured_enemy_size(config,key))
		_expect(actors.map(func(actor): return actor.key) == encounter
			and actors.map(func(actor): return actor.formation_size) == expected,
			"実際の遭遇グループで同種の複数体も出現順に置く: " + str(encounter))
		_check_formation_footprints(actors.map(func(actor): return actor.formation_cell),Vector2i(8,6),expected)

	var full = session_script.new(config,72)
	var crowd := []
	crowd.resize(13)
	crowd.fill("scout")
	_expect(not full.start_battle(crowd,false),"13体は2×2ずつでは48マスに収まらない")
	crowd.pop_back()
	if not full.start_battle(crowd,false):
		_expect(false,"12体は配置できる")
		return
	var positions: Array = full.combat.enemies.map(func(actor): return actor.get("formation_cell"))
	_check_formation_footprints(positions,Vector2i(8,6))
	_expect(positions.size() == 12,"12体は2×2ずつ盤面を埋める")

func _configured_enemy_size(config: Dictionary, key: String) -> Vector2i:
	var size: Array = config.enemies[key].get("footprint",[2,2])
	return Vector2i(int(size[0]),int(size[1]))

# REQ-038-S02
func _test_unit_formation() -> void:
	var game = _session()
	if not game.has_method("apply_ally_formation") or not game.has_method("ally_formation"):
		_expect(false,"表示用の味方配置を適用できる")
		return
	var original: Dictionary = game.ally_formation()
	_expect(not game.apply_ally_formation({"sift":Vector2i(2,0)}) and game.ally_formation() == original,
		"はみ出しを拒否して設定を保つ")
	_expect(not game.apply_ally_formation({}) and not game.apply_ally_formation({"sift":Vector2i.ZERO,"patch":Vector2i(0,2)}),
		"出撃メンバーに過不足のある設定を拒否する")
	_expect(game.apply_ally_formation({"sift":Vector2i(1,1)}),"端数位置に1体置ける")
	for key in ["pulse","patch"]:
		game.recruited.append(key)
		game._init_character(key)
		game.data.characters[key].cost = 0
		game.data.characters[key].skill_cost = 0
		_budget_fixture(game,{})
		_expect(game.set_active(key,true),"編成に追加する: "+key)
		if key == "pulse":
			_expect(game.ally_formation() == {"sift":Vector2i(1,1),"pulse":Vector2i(0,4)},"空きがある間は既存位置を移動しない")
	if game.active != ["sift","pulse","patch"]:
		_expect(false,"3体の出撃順を保つ")
		return
	var plan: Dictionary = game.ally_formation()
	_check_formation_footprints(plan.values(),Vector2i(3,6))
	_expect(not game.apply_ally_formation({"sift":Vector2i.ZERO,"pulse":Vector2i(1,1),"patch":Vector2i(0,4)})
		and game.ally_formation() == plan,"一部が重なる配置を拒否する")
	_expect(game.set_active("patch",false) and not game.ally_formation().has("patch"),"待機すると枠を空ける")
	_expect(game.set_active("patch",true) and game.ally_formation() == plan,"再出撃では既存位置を維持して空きに置く")
	var edited := {"sift":Vector2i(0,4),"pulse":Vector2i(1,2),"patch":Vector2i(0,0)}
	_expect(game.apply_ally_formation(edited),"出撃順とは異なる配置を適用する")
	var control = _session()
	control.data = game.data
	for key in ["pulse","patch"]:
		control.recruited.append(key)
		control.active.append(key)
		control._init_character(key)
	for session in [game,control]:
		session.start_battle(["runner","scout","drone"],false)
	_expect(not game.apply_ally_formation(plan),"戦闘中の位置編集を拒否する")
	_expect(game.combat.allies.map(func(actor): return actor.row) == [0,1,2]
		and game.combat.allies.map(func(actor): return actor.formation_cell) == [Vector2i(0,4),Vector2i(1,2),Vector2i.ZERO],
		"適用した位置を戦闘に渡し、内部の行番号を変えない")
	for step in 8:
		game.combat.step()
		control.combat.step()
	_expect(game.combat.history == control.combat.history,"異なる味方配置で同じ戦闘ログを得る")

func _check_formation_footprints(origins: Array, dimensions: Vector2i, sizes := []) -> void:
	var taken := {}
	var bounds := Rect2i(Vector2i.ZERO,dimensions)
	var area := 0
	for index in origins.size():
		var origin: Variant = origins[index]
		var footprint: Vector2i = Vector2i(2,2) if sizes.is_empty() else sizes[index]
		area += footprint.x * footprint.y
		if not origin is Vector2i:
			continue
		for y in footprint.y:
			for x in footprint.x:
				var cell: Vector2i = origin + Vector2i(x,y)
				if bounds.has_point(cell):
					taken[cell] = true
	_expect(taken.size() == area,"全ユニットの占有範囲が盤面内に収まり重複しない")

func _budget_fixture(game, requested: Dictionary) -> void:
	var budget: Dictionary = game.budget_minimum()
	if not requested.has("maintenance") and not requested.has("storage"):
		budget.maintenance = game.capacity_budget().maintenance
	for category in requested:
		budget[category] = requested[category]
	var leftover: int = game.total_capacity()-Capacity.total(budget)
	var destination := "maintenance" if requested.has("storage") else "storage"
	budget[destination] += leftover
	_expect(game.apply_capacity_plan(budget),"検査用の予算に振り替え: " + game.notice)

func _set_resource_budget(game, kind: String, target: int) -> bool:
	var budget: Dictionary = game.capacity_budget()
	var donor := "maintenance" if kind == "storage" else "storage"
	budget[donor] += int(budget[kind])-target
	budget[kind] = target
	return game.apply_capacity_plan(budget)

func _open_first_chest(game) -> void:
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)

func _walk_to_observatory(game, enter := true) -> void:
	_open_first_chest(game)
	_skip_loot(game)
	game.clear_tile(Vector2i(4,1))
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)
	if enter:
		game.move(Vector2i.RIGHT)

func _skip_loot(game) -> void:
	if game.loot.is_empty():
		return
	var decisions: Array = []
	decisions.resize(game.loot.size())
	decisions.fill(false)
	game.confirm_loot(decisions)

func _take_all(game) -> void:
	var decisions: Array = []
	decisions.resize(game.loot.size())
	decisions.fill(true)
	game.confirm_loot(decisions)

func _stock_from_first_chest(game) -> void:
	_open_first_chest(game)
	_take_all(game)
	game.return_to_base()

func _id(game, key: String, owner := "") -> int:
	for instance in game.inventory:
		if instance.key == key and instance.owner == owner:
			return instance.id
	return -1

func _settle(game) -> void:
	for tick in range(150):
		if game.combat == null:
			return
		game.step_battle()
	_expect(false, "戦闘が150刻みで終了しなかった")

# REQ-001-S08
func _test_shared_storage_pool() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	_expect(budget == {"maintenance":40,"storage":50,"facility":10},"初期配分はエネルギー40／ストレージ50／ネットワーク10")
	var occupied := Capacity.total(game.module_usage())
	var stock_limit := int(game.data.base_storage)+(int(budget.storage)-occupied)*int(game.data.storage_per_capacity)
	while game.reserve_count() < stock_limit:
		var id: int = game.grant("force")
		if id < 0:
			break
	_expect(game.reserve_count() == stock_limit and game.storage_usage().modules == occupied,
		"満杯では自動モジュール枠を既存採用品の負担まで狭める")
	var original: Array = game.inventory.duplicate(true)
	_expect(game.grant("force") == -1 and game.inventory == original,"予備の追加で共有枠を超えない")
	var draft := budget.duplicate()
	draft.storage -= 1
	draft.maintenance += 1
	_expect(not game.apply_capacity_plan(draft) and game.inventory == original and game.capacity_budget() == budget,
		"採用品と保管の合計を下回る縮小は原子的に拒否する")
	var reserve := _id(game,"force")
	_expect(not game.equip(reserve,"sift") and game.inventory == original,
		"保管から移した後も追加負担を収められない採用は原子的に拒否する")
	for i in int(game.data.items.force.cost):
		_expect(game.discard_reserve(game.inventory.back().id),
			"対象を指定して空きを作る")
	_expect(game.equip(reserve,"sift") and game.capacity_budget() == budget,
		"採用時は予備の占有を解放して共有容量だけを検証する")
	_expect(game.unequip(reserve) and game.discard_reserve(reserve),"解除した個体を保管に戻せる")
	var outfitted = _session()
	var projected := Capacity.total(outfitted.module_usage())
	var extra := floori((float(budget.storage)/2.0 - projected) / int(outfitted.data.items.force.cost))+1
	for i in extra:
		var id: int = outfitted.grant("force")
		_expect(outfitted.equip(id,"sift"),"モジュールは保管側の空きを借りられる")
	var deployed := Capacity.total(outfitted.module_usage())
	_expect(deployed > int(budget.storage)/2 and int(outfitted.storage_usage().modules) == deployed
		and outfitted.capacity_budget() == budget,"採用品を守るために自動枠だけを広げる")


# REQ-001-S07
func _test_unified_module_budget() -> void:
	var game = _session()
	var plan: Dictionary = game.capacity_budget()
	_expect(plan.keys().size() == 3 and plan.storage == game.data.initial_budgets.storage, "総容量を3用途で配分する")
	var id: int = game.grant("scatter")
	var used: int = game.used_capacity()
	var free: int = game.reserve_count()
	var cost := int(game.data.items.scatter.cost)
	_expect(game.unequip(_id(game,"mesh","sift")), "攻撃の試験前にギア枠を空ける")
	var before: Dictionary = game.call("module_usage")
	_expect(game.equip(id,"sift"), "行動モジュールを採用できる")
	var adopted: Dictionary = game.call("module_usage")
	_expect(adopted.unassigned == before.unassigned+cost, "採用直後は未配分に入る")
	var after_equip: int = game.used_capacity()
	_expect(game.set_line("sift",1,"enemy","gear:"+str(id)), "新しい攻撃を登録する")
	var assigned: Dictionary = game.call("module_usage")
	_expect(assigned.unassigned == before.unassigned and game.used_capacity() == after_equip, "登録は容量を二重消費しない")
	_expect(game.unequip(id) and game.reserve_count() == free+1 and game.used_capacity() < used, "外すとストレージ予算へ戻す")

	var revive: int = game.grant("restart_code")
	var memory: int = game.grant("actions")
	_expect(game.equip(revive,"sift") and game.equip(memory,"sift"),"蘇生とトリガーメモリを採用する")
	var revive_cost := int(game.data.items.restart_code.cost)
	var idle: Dictionary = game.module_usage()
	var shared := int(game.used_capacity())
	_expect(game.set_trigger("sift",0,"ally_down","skill:restart") and game.module_usage().triggers == idle.triggers+revive_cost,
		"トリガーだけから参照すると対応する内訳に移る")
	game._collected_protocols.ally_down = true
	_expect(game.set_line("sift",2,"ally_down","skill:restart") and game.module_usage().triggers == idle.triggers
		and game.module_usage().slots == idle.slots+revive_cost and game.used_capacity() == shared,
		"両方から参照してもプロトコルに一度計上する")
	_expect(game.remove_line("sift",2) and game.module_usage().triggers == idle.triggers+revive_cost,
		"プロトコルを外すと残されたトリガー分類へ移る")


# REQ-001-S01
func _test_capacity() -> void:
	var game = _session()
	_stock_from_first_chest(game)
	game.grant("force")
	game.grant("force")
	var initial_cost := Capacity.total(game.module_usage())
	var initial_attack: int = game.stats("sift").attack
	var unit_cost: int = game.data.items.force.cost
	game.data.capacity = game.budget_minimum().facility + initial_cost + 2 * unit_cost + Capacity.storage_needed(game.data,game.reserve_count())
	_budget_fixture(game,{"storage":Capacity.category_total(game.capacity_breakdown(),"modules")+2*unit_cost+Capacity.storage_needed(game.data,game.reserve_count()-2)})
	var first := _id(game, "force")
	_expect(game.equip(first, "sift") and game.equip(_id(game, "force"), "sift"), "同種の2個体を採用できる")
	_expect(game.stats("sift").attack == initial_attack + 2 * int(game.data.items.force.value), "能力値は個体ごとに加算")
	_expect(Capacity.total(game.module_usage()) == initial_cost + 2 * unit_cost and not game.equip(_id(game, "force"), "sift"), "固定容量を超えない")
	_expect(game.unequip(first) and game.stats("sift").attack == initial_attack + int(game.data.items.force.value), "個体単位で着脱する")

# REQ-001-S03
func _test_storage_limited_gear() -> void:
	var game = _session()
	var scatter: int = game.grant("scatter")
	var defense: int = game.grant("mesh")
	var blade_cost := int(game.data.items.cutter.cost)
	var mesh_cost := int(game.data.items.mesh.cost)
	var scatter_cost := int(game.data.items.scatter.cost)
	_expect(game.equip(scatter,"sift") and game.equip(defense,"sift")
		and game.capacity_breakdown().get("gear",0) == blade_cost + 2*mesh_cost + scatter_cost
		and game.stats("sift").gear_attacks.has("gear:%d" % scatter)
		and game.stats("sift").armor == int(game.data.characters.sift.armor + 2*game.data.items.mesh.value),
		"武器と防具の3個目以降も採用でき、効果と個体別の容量が加算される")
	var next: int = game.grant("scatter")
	var plan: Dictionary = game.capacity_budget()
	var former: int = plan.storage
	plan.storage = game.budget_minimum().storage
	plan.maintenance += former-plan.storage
	_expect(game.apply_capacity_plan(plan),"予備品を含めた最小容量にする")
	var snapshot: Array = game.inventory.duplicate(true)
	_expect(not game.equip(next,"sift") and game.inventory == snapshot and game.notice.contains("ストレージ予算"),
		"採用数ではなくストレージ不足を理由に拒否し、採用状態を保持する")

# REQ-013-S03
func _test_gear_action() -> void:
	var game = _session()
	var blade := _id(game,"cutter","sift")
	var gear_action := "gear:%d" % blade
	_expect(game.protocols.sift[0].action == gear_action,"初期攻撃行がギアの個体を参照する")
	if not game.set_line("sift",0,"enemy",gear_action):
		_expect(false,"明示した攻撃ギアの個体を行に設定できる")
		return
	game.equip(game.grant("actions"),"sift")
	game.inventory.reverse()
	game.data.enemies.ai.speed = 6
	game.data.enemies.ai.armor = 3
	game.start_battle(["ai"],false)
	var a: Dictionary = game.step_battle()
	var b: Dictionary = game.step_battle()
	var base_damage := int(game.data.characters.sift.attack - game.data.enemies.ai.armor)
	var blade_damage := base_damage + int(game.data.items.cutter.value)
	_expect(a.get("line") == 1 and a.get("action") == gear_action
		and a.get("damage") == blade_damage and b.get("team") == "enemy","防御ギアが先でも指定ギアで一度攻撃し次の手番に進む")
	game = _session()
	game.set_line("sift",0,"enemy",gear_action)
	game.unequip(blade)
	var scatter: int = game.grant("scatter")
	game.equip(scatter,"sift")
	_expect(game.protocols.sift[0].action == gear_action,"入れ替えても指定した個体IDが変わらない")
	_expect(not game.set_line("sift",1,"enemy",gear_action),"外したギアを新しい行には設定できない")
	game.set_line("sift",1,"enemy","gear:%d" % scatter)
	game.equip(game.grant("actions"),"sift")
	game.data.enemies.ai.speed = 6
	game.data.enemies.ai.armor = 3
	game.start_battle(["ai"],false)
	a = game.step_battle()
	b = game.step_battle()
	var scatter_damage := (base_damage + int(game.data.items.scatter.value)) * int(game.data.items.scatter.weapon.hits)
	_expect(a.get("line") == 2 and a.get("damage") == scatter_damage and b.get("team") == "enemy"
		and a.get("skips",[]).size() == 1 and a.skips[0].reason == "攻撃ギア未採用",
		"外したギアを読み飛ばして後続行を実行する")

# REQ-001-S02
func _test_allocations() -> void:
	var game = _session()
	var original: int = game.maintenance_limit()
	var original_slots: int = game.reserve_limit()
	var used: int = game.used_capacity()
	var energy: int = game.capacity_budget().maintenance
	var storage: int = game.capacity_budget().storage
	var unit: int = game.data.maintenance_per_capacity
	_expect(_set_resource_budget(game,"maintenance",energy+2)
		and game.maintenance == original+2*unit and game.maintenance_limit() == original+2*unit,
		"満タンから配分を増やすと残量と新上限がそろう")
	_expect(_set_resource_budget(game,"maintenance",energy) and game.maintenance == original,
		"満タンの縮小は新上限まで切り詰める")
	game.maintenance -= 2
	var before: int = game.maintenance
	var initial: Dictionary = game.data.initial_budgets
	_expect(original == int(game.data.base_maintenance + initial.maintenance * game.data.maintenance_per_capacity)
		and original_slots == int(game.data.base_storage + (initial.storage-Capacity.total(game.module_usage())) * game.data.storage_per_capacity),
		"初期のエネルギーとストレージの上限は調整データの配分に従う")
	_expect(_set_resource_budget(game,"maintenance",energy+1) and game.maintenance_limit() == original+unit
		and game.maintenance == before and game.used_capacity() == used+1,
		"中円のエネルギー予算で上限を増やし、残量は維持する")
	_expect(_set_resource_budget(game,"storage",storage)
		and game.reserve_limit() == original_slots,
		"中円のストレージ予算で保管枠を増やす")
	var depleted: int = game.maintenance
	_expect(_set_resource_budget(game,"maintenance",energy-3)
		and game.maintenance == game.maintenance_limit(),"消費後の縮小は従来どおり切り詰める")
	var clamped: int = game.maintenance
	_expect(clamped <= depleted and _set_resource_budget(game,"maintenance",energy+1)
		and game.maintenance == clamped,"消費後の縮小と再拡張で残量を増やせない")
	game.grant("force")
	var held: Array = game.inventory.duplicate(true)
	var budget: Dictionary = game.capacity_budget()
	_expect(not _set_resource_budget(game,"storage",0) and game.inventory == held and game.capacity_budget() == budget,
		"保管中の予備が収まらない予算を拒否する")
	game.move(Vector2i.RIGHT)
	_expect(game.return_to_base() and game.maintenance == original+unit,
		"帰還で予算を反映した最大まで補充する")
	_expect(game.maintenance == original+unit and _set_resource_budget(game,"maintenance",energy)
		and game.maintenance == original,"上限縮小で残量を切り詰める")
	var totals: Dictionary = game.capacity_breakdown()
	_expect(totals.size() == 8 and totals.facility == game.facility_cost(Vector2i(1,1))
		and totals.maintenance == energy and totals.storage == Capacity.storage_needed(game.data,game.reserve_count()) and totals.stat == int(game.data.characters.sift.cost),
		"エネルギー配分と保管負担を容量の内訳に一度だけ計上する")

# REQ-001-S05
func _test_energy_from_allocation() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	_expect(not budget.has("addon") and not budget.has("modules"),
		"アドオンは配分の用途にしない")
	_expect(not game.data.items.has("maintenance_cell") and not game.data.items.has("capacitor")
		and not game.data.items.values().any(func(item): return item.kind == "maintenance"),
		"現行デモには上限を増やす装備を置かない")


# REQ-001-S04, REQ-025-S01
func _test_capacity_budget_transfer() -> void:
	var data := NearRecruit.apply(_data())
	for region in data.regions:
		region.chance = 0
	data.capacity = 20
	data.base_maintenance = 20
	data.characters.sift.cost = 2
	data.facilities["1,1"].connection_cost = 2
	data.facilities["6,1"].connection_cost = 2
	data.starting_items = [{"item":"cutter","owner":"sift"}]
	data.initial_budgets = {"maintenance":2,"storage":15,"facility":3}
	var game = session_script.new(data,7419)
	var home: Vector2i = game.registered_base
	var observer := Vector2i(6,1)
	var before: Dictionary = game.capacity_budget()
	var incomplete := before.duplicate()
	incomplete.storage -= 1
	_expect(not game.apply_capacity_plan(incomplete) and game.notice.contains("未配分")
		and game.capacity_budget() == before,"総容量を使い切らない変更は保持して拒否")
	var invalid := before.duplicate()
	invalid.storage += 1
	_expect(not game.apply_capacity_plan(invalid) and game.notice.contains("総容量")
		and game.capacity_budget() == before,"総容量を超える親予算を拒否する")
	var underfunded := before.duplicate()
	underfunded.maintenance += int(underfunded.storage)
	underfunded.storage = 0
	_expect(not game.apply_capacity_plan(underfunded) and game.notice.contains("ストレージ予算")
		and game.capacity_budget() == before,"採用済みモジュールの下限を守る")
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	before = game.capacity_budget()
	_expect(not game.apply_capacity_plan(before) and game.capacity_budget() == before,
		"未接続のノードでは予算を適用できない")
	_expect(not game.connect_facility(observer) and game.notice == "ネットワーク予算の容量が 1 不足（必要 2 / 空き 1）",
		"ネットワーク3に投入2の場合は容量2の接続を拒否する")
	game.return_to_base()
	var draft := before.duplicate()
	draft.storage -= 1
	draft.facility += 1
	_expect(game.apply_capacity_plan(draft) and game.capacity_budget() == draft,"コンポーネントの空き1をノードへ振り替える")
	for point in [Vector2i(2,1),Vector2i(3,1),Vector2i(4,1),Vector2i(5,1),observer]:
		game.move(point-game.position)
	_expect(game.connect_facility(observer) and game.register_base(),"振り替え後に現地で接続して登録できる")
	_expect(not game.apply_capacity_plan(before) and game.notice.contains("必要 4")
		and game.capacity_budget() == draft and game.registered_base == observer and game.connected_facilities.has(home),
		"接続費を下回る変更は予算と帰還先を保持して拒否する")

# REQ-001-S04
func _test_budget_boundaries() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	var limits: Dictionary = game.budget_minimum()
	var total := int(game.data.capacity)
	var original := budget.duplicate()
	Capacity.move_boundary(budget,limits,0,0)
	_expect(budget.maintenance == limits.maintenance and budget.maintenance+budget.storage == original.maintenance+original.storage
		and budget.facility == original.facility and Capacity.total(budget) == total,"最初の境界はエネルギーとストレージの間だけを動かす")
	Capacity.move_boundary(budget,limits,0,1)
	_expect(budget.maintenance == 1 and game.capacity_plan_issue(budget).is_empty(),"0の用途に配分を戻せる")
	Capacity.move_boundary(budget,limits,1,total)
	_expect(budget.facility == limits.facility and Capacity.total(budget) == total,"右端で接続済みノードの下限を保つ")


# REQ-003-S04
func _test_storage() -> void:
	var game = _session()
	_budget_fixture(game,{"facility":game.connection_capacity()+game.facility_cost(Vector2i(6,1))})
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.set_active("pulse",true)
	var fitted: int = game.grant("cells")
	game.equip(fitted,"pulse")
	while game.reserve_free() > 0:
		game.grant("cells")
	var held: Array = game.inventory.duplicate(true)
	var crew: Array = game.active.duplicate()
	var allocation: Dictionary = game.capacity_breakdown()
	var points: int = game.capacity_budget().storage
	_expect(not _set_resource_budget(game,"storage",points-1),"満杯での枠縮小を拒否する")
	_expect(game.inventory == held and game.active == crew and game.capacity_breakdown() == allocation
		and game.notice.contains("ストレージ予算"),"保管が超過した操作では状態を変えず残りを示す")
	_expect(not game.discard_reserve(fitted),"採用品を整理で破棄できない")
	game.loot = ["force","force"]
	_expect(not game.confirm_all_loot() and not game.confirm_loot([true,false]) and game.loot.size() == 2
		and game.inventory == held,"満杯の全取得と選択取得で途中まで付与しない")
	_expect(game.confirm_loot([false,false]) and game.inventory == held,"満杯でも全見送りで進める")
	var item: int = int(held.filter(func(part): return part.owner.is_empty())[0].id)
	_expect(game.discard_reserve(item) and game.reserve_free() == 1 and not game.discard_reserve(item),"個体単位で破棄し、同じ個体を2回破棄しない")
	game.loot = ["force","force"]
	_expect(not game.confirm_all_loot() and game.confirm_loot([false,true]) and game.reserve_free() == 0,"空き1枠には選んだ同名の個体だけ入る")
	_expect(game.unequip(fitted) and game.reserve_free() > 0 and game.set_active("pulse",false),
		"装備やユニットの負担を解放するなら満杯でも保管へ戻せる")

# REQ-022-S03
func _test_resource_rings() -> void:
	var game = _session()
	_budget_fixture(game,{"maintenance":2})
	game.equip(_id(game,"slots"),"sift")
	var before := _ring_for(game)
	var radii: Array = CapacityRing.RADIUS_RATIOS
	var stroke: float = CapacityRing.STROKE_RATIO
	_expect(stroke < 0.055 and radii[0] > 0.60 and radii[3] == 0.88
		and radii[1]-radii[0] > stroke and radii[2]-radii[1] > stroke
		and radii[3]-radii[2] > stroke and radii[3]-radii[0] < 0.28,"細い4層の間隔と中央余白を保つ")
	game.move(Vector2i.RIGHT)
	var moved := _ring_for(game)
	var energy_end: float = before[1][0].end
	var other_arcs := func(sector): return sector.start >= energy_end
	_expect(moved[0] == before[0] and moved[1] == before[1]
		and moved[2].filter(other_arcs) == before[2].filter(other_arcs)
		and before[2][0].kind == "remaining" and before[2][0].end == energy_end
		and moved[2][0].kind == "remaining" and moved[2][0].end < energy_end,
		"満タンのエネルギー弧が移動で短くなる")
	game.return_to_base()
	_expect(_ring_for(game) == before,"帰還で残量が補充されて元の弧に戻る")
	_set_resource_budget(game,"storage",game.capacity_budget().storage-1)
	_set_resource_budget(game,"maintenance",3)
	var added := _ring_for(game)
	_expect(added[0] == before[0] and added[1] != before[1] and added[2] != before[2],
		"中円で上限を増やすと中円と外周を更新する")
	game.start_battle(["ai"],false)
	var event: Dictionary = game.step_battle()
	_expect(event.kind == "attack" and _ring_for(game) == added,"通常手番が進んでも外周は変わらない")
	_expect(not game.apply_capacity_plan(game.capacity_budget()),"戦闘中は予算適用を拒否する")

# REQ-022-S03
func _test_energy_outer_arc() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	var cases := [[39,41,39.0/41.0],[41,41,1.0],[0,41,0.0],[5,0,0.0],[-1,41,0.0],[42,41,1.0]]
	var previous := []
	for sample in cases:
		var chart := CapacityRing.new(Capacity.tree(budget,sample.slice(0,2),game.storage_usage(),game.module_usage(),game.connection_capacity()))
		var layers := chart.sectors()
		var end: float = float(budget.maintenance)/game.total_capacity()
		var drawn: Array = layers[2].filter(func(sector): return sector.kind == "remaining")
		var span: float = end * sample[2]
		if span > 0.0:
			_expect(drawn.size() == 1 and drawn[0].start == 0.0 and is_equal_approx(drawn[0].end,span),
				"外周のエネルギー弧を中周予算に収め、凡例の丸めを使わない")
		else:
			_expect(drawn.is_empty(),"残量または最大量0ならエネルギー弧は空白")
		if span < end:
			var blank: Array = layers[2].filter(func(sector): return sector.kind == "empty" and is_equal_approx(sector.end,end))
			_expect(blank.size() == 1 and is_equal_approx(blank[0].start,span),"エネルギー区間の残りを背景にする")
		var other_arcs: Array = layers[2].filter(func(sector): return sector.start >= end)
		if not previous.is_empty():
			_expect(previous == [layers[0],layers[1],other_arcs],"残量だけでは他の区画を変えない")
		previous = [layers[0],layers[1],other_arcs]
		chart.free()

# REQ-022-S03
func _test_storage_outer_arc() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	var first := _ring_for(game)
	while game.reserve_count() < int(game.data.base_storage)+3:
		game.grant("force")
	var updated := _ring_for(game)
	var sector: Array = updated[2].filter(func(part): return part.kind == "stored")
	_expect(first[0] == updated[0] and first[1] == updated[1]
		and sector.size() == 1 and is_equal_approx(sector[0].end-sector[0].start,3.0/game.total_capacity()),
		"保管の外周は基礎枠を除く必要容量を描き、親の予算を変えない")
	_expect(sector[0].hint.begins_with("保管 %d / " % game.reserve_count()),"実数は保管個数を表示する")
	_expect(budget == game.capacity_budget(),"予備品の出し入れでは確定配分を変えない")

# REQ-022-S03
func _test_capacity_mix() -> void:
	var budget := {"maintenance":2,"storage":15,"facility":3}
	var storage := {"modules":9,"stock":1,"count":2,"limit":7}
	var usage := {"slots":5,"triggers":1,"unassigned":2}
	var ring := CapacityRing.new(Capacity.tree(budget,[1,2],storage,usage,2))
	var layers := ring.sectors()
	_expect(_ranges(layers[0]) == [["total",0,20]],"内周は総容量を一周で示す")
	_expect(_ranges(layers[1]) == [["maintenance",0,2],["storage",2,17],["facility",17,20]],"中周は3用途に配分する")
	_expect(_ranges(layers[2]) == [["remaining",0,1],["empty",1,2],["modules",2,11],["stored",11,12],
		["empty",12,17],["connected",17,19],["empty",19,20]],"使用と空きは親の角度内に描く")
	_expect(_ranges(layers[3]) == [["slots",2,7],["triggers",7,8],["unassigned",8,10],["empty",10,11]],
		"モジュールだけをさらに重複なく区分する")
	budget.storage -= 1
	budget.facility += 1
	var shifted := CapacityRing.new(Capacity.tree(budget,[1,2],storage,usage,2))
	var updated := shifted.sectors()
	_expect(layers[0] == updated[0] and layers[1] != updated[1] and layers[2] != updated[2],
		"配分を変えても内周は一周を保つ")
	ring.free()
	shifted.free()

func _ranges(layer: Array) -> Array:
	return layer.map(func(sector): return [sector.kind,roundi(sector.start*20.0),roundi(sector.end*20.0)])

# REQ-022-S03
func _test_capacity_sector_order() -> void:
	var game = _session()
	var layers := _ring_for(game)
	_expect(layers[1].map(func(sector): return sector.kind) == ["maintenance","storage","facility"]
		and layers[1].front().start == 0.0,"12時からエネルギー、ストレージ、ネットワークを描く")

# REQ-022-S03
func _test_long_capacity_readings() -> void:
	var amounts := {}
	for kind in Capacity.KINDS:
		amounts[kind] = 0
	amounts.stat = 2147483646
	amounts.maintenance = 1
	var remaining := 4611686014132420608
	var maximum := remaining + 1
	var chart := CapacityRing.new(Capacity.tree({"maintenance":1,"storage":2147483646,"facility":0},
		[remaining,maximum],{"count":0,"limit":1,"modules":0,"stock":0},{},0))
	root.add_child(chart)
	chart.size = chart.custom_minimum_size
	await process_frame
	await process_frame
	var total := chart.find_child("CapacityReading",true,false) as Label
	var labels := total.get_parent() as Control
	var radius := chart.custom_minimum_size.y * 0.5 * (float(CapacityRing.RADIUS_RATIOS[0])-CapacityRing.STROKE_RATIO*0.5)
	_expect(total.text.replace("\n"," ") == "2147483647"
		and labels.get_child_count() == 2 and labels.get_child(0).name == "CapacityTitle","最大級の桁でも中央に総容量だけを正確に表示する")
	_expect(labels.get_combined_minimum_size().length()*0.5 < radius - 3
		and labels.get_global_rect().get_center().distance_to(chart.get_global_rect().get_center()) <= 1.0,
		"最大級の桁でもリングの内周から離れ、中央に収まる")
	_expect(chart.sectors()[2][0].hint.contains(str(remaining)) and chart.sectors()[2][0].hint.contains(str(maximum)),
		"最大級のエネルギーの整数は外周のホバーで読める")
	chart.free()

# REQ-022-S03
func _test_facility_capacity_ring() -> void:
	var game = _session()
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	var before := _ring_for(game)
	game.connect_facility(game.position)
	var after := _ring_for(game)
	var sector: Array = after[2].filter(func(part): return part.kind == "connected")
	_expect(sector.size() == 1 and is_equal_approx(sector[0].end - sector[0].start,float(game.connection_capacity())/game.total_capacity()),
		"接続容量をネットワークの外周で示す")
	_expect(before[1] == after[1] and before[0] == after[0] and before[2] != after[2],
		"ノード接続で内周と中周の予算は維持する")

func _ring_for(game) -> Array:
	var band := CapacityRing.new(game.resource_tree())
	var layers := band.sectors()
	band.free()
	return layers

# REQ-002-S01
func _test_editing() -> void:
	var game = _session()
	var cell := _id(game, "clock")
	var skill: int = game.grant("patch_kit")
	_expect(game.equip(cell, "sift") and game.unequip(cell), "ノードで能力強化モジュールを編集できる")
	game.move(Vector2i.RIGHT)
	_expect(not game.equip(cell, "sift") and game.equip(skill, "sift"), "探索中はスキルだけ着脱できる")
	_expect(game.set_line("sift", 0, "self", "skill:kit"), "探索中に行を編集できる")
	game.start_battle(["scout"], false)
	_expect(not game.unequip(skill) and not game.set_line("sift", 0, "enemy", "gear:1"), "戦闘中は編成を固定する")

# REQ-002-S02
func _test_field_recruitment() -> void:
	var game = _session()
	_walk_to_observatory(game)
	_expect(game.recruited.has("pulse") and game.active == ["sift"] and not game.set_active("pulse",true),
		"加入通知中は編成せず、本人が選ぶまで待機する")
	game.dismiss_recruitment()
	game.move(Vector2i.LEFT)
	var active: Array = game.active.duplicate()
	var items: Array = game.inventory.duplicate(true)
	var hp: Dictionary = game.hp.duplicate()
	var budget: Dictionary = game.capacity_budget()
	var before: int = game.used_capacity()
	var energy: int = game.maintenance
	var max_party: int = game.data.max_party
	game.data.max_party = active.size()
	_expect(not game.set_active("pulse",true) and game.notice.contains("最大") and game.active == active,
		"空き枠がなければ加入済みユニットも追加しない")
	game.data.max_party = max_party

	var constrained = _session()
	var limited: Dictionary = constrained.capacity_budget()
	var invested := Capacity.category_total(constrained.capacity_breakdown(),"modules")
	var required := invested+Capacity.storage_needed(constrained.data,constrained.reserve_count())
	limited.maintenance += int(limited.storage)-required
	limited.storage = required
	_expect(constrained.apply_capacity_plan(limited),
		"検査用に採用中の分だけストレージ予算を確保する")
	constrained.data.characters.pulse.cost = int(constrained.data.recruit_capacity_bonus) + 1
	_walk_to_observatory(constrained)
	constrained.dismiss_recruitment()
	_expect(not constrained.set_active("pulse",true) and constrained.notice.contains("ストレージ予算")
		and constrained.active == ["sift"],"必要なカテゴリ予算が足りないと編入しない")
	var locked = _session()
	_walk_to_observatory(locked)
	locked.dismiss_recruitment()
	_expect(locked.party_add_issue("pulse").is_empty() and locked.start_battle(["scout"],false)
		and not locked.set_active("pulse",true) and locked.combat.allies.size() == 1,
		"戦闘前に追加可能だったユニットも交戦中は加えられない")

	var recruit: Dictionary = game.data.characters.pulse
	_expect(game.set_active("pulse",true) and game.active == ["sift","pulse"]
		and game.inventory == items and game.hp == hp and game.capacity_budget() == budget
		and game.used_capacity() == before+int(recruit.cost)+int(recruit.skill_cost) and game.maintenance == energy,
		"未接続のノードを離れた後でも、容量を計上して手動で追加できる")
	_expect(not game.set_active("pulse",false) and not game.can_edit("gear") and not game.can_edit("allocation")
		and not game.equip(_id(game,"clock"),"sift"),"探索先での待機やHW変更は拒否する")
	_expect(game.start_battle(["scout"],false) and game.combat.allies.map(func(ally): return ally.key) == ["sift","pulse"]
		and game.combat.allies[1].skills.has("surge"),"次戦で追加ユニットと固有スキルを使える")

# REQ-004-S04
func _test_initial_protocols() -> void:
	var game = _session()
	var blade := _id(game,"cutter","sift")
	_expect(game.protocols.sift == [{"target":"enemy","action":"gear:%d" % blade}]
		and game.triggers.sift.is_empty(),"GLITCHは武器攻撃1行だけで開始する")
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	_expect(game.protocols.pulse == [{"target":"self","action":"guard"}]
		and game.triggers.pulse.is_empty(),"武器のないBURSTは防御1行だけで加入する")
	game.position = Vector2i(1,5)
	game.move(Vector2i.RIGHT)
	var patch_blade := _id(game,"cutter","patch")
	_expect(game.protocols.patch == [{"target":"enemy","action":"gear:%d" % patch_blade}]
		and game.triggers.patch.is_empty(),"TRIAGEは自身の武器攻撃1行だけで加入する")
	_expect(game.dismiss_recruitment() and game.set_line("patch",1,"low","skill:mend"),
		"空き枠には回復プロトコルを追加できる")

# REQ-008-S05, REQ-002-S04
func _test_recruit_starting_weapon() -> void:
	var game = _session()
	var initial_size: int = game.inventory.size()
	var initial_blade: Dictionary = game.inventory[0].duplicate()
	var used: int = game.used_capacity()
	for dir in [Vector2i.DOWN,Vector2i.DOWN,Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT]:
		game.move(dir)
	var node := Vector2i(2,5)
	var weapons: Array = game.inventory.filter(func(item): return item.owner == "patch")
	_expect(not game.connected_facilities.has(node) and game.recruited.has("patch") and not game.active.has("patch"),
		"未接続で加入し、稼働の手動設定は維持する")
	_expect(weapons.size() == 1 and weapons[0].key == "cutter" and game.inventory[0] == initial_blade,
		"加入時に別個体の絶断刀をTRIAGEに採用する")
	if weapons.size() == 1:
		var id: int = weapons[0].id
		var action := "gear:%d" % id
		_expect(game.used_capacity() == used + int(game.data.items.cutter.cost)
			and game.protocols.patch[0] == {"target":"enemy","action":action},"容量を計上し、武器を実際の攻撃行に割り当てる")
		_expect(game.dismiss_recruitment() and game.set_active("patch",true)
			and game.available_actions("patch").has(action) and not game.unequip(id) and not game.equip(1,"patch"),"未接続で装備は変更せず攻撃を使える")
		_expect(game.move(Vector2i.LEFT) and game.move(Vector2i.RIGHT) and game.recruitment_notice.is_empty()
			and game.inventory.size() == initial_size+1,"再訪で武器を重複させない")
		if game.start_battle(["scout"],false):
			game.combat.allies[0].lines = [{"target":"self","action":"guard"}]
			var attack := false
			for tick in 8:
				var event: Dictionary = game.step_battle()
				if event.get("actor_key") == "patch" and event.get("action") == action:
					attack = true
					break
				if game.combat == null:
					break
			_expect(attack,"初期プロトコルの絶断刀で攻撃する")

# REQ-002-S04
func _test_waiting_weapon_protocols() -> void:
	var game = _session()
	for dir in [Vector2i.DOWN,Vector2i.DOWN,Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT]:
		game.move(dir)
	var node := Vector2i(2,5)
	var cutter: int = game.inventory.back().id
	var scatter: int = game.grant("scatter","patch")
	var spare: int = game.grant("coil")
	_expect(game.dismiss_recruitment() and not game.active.has("patch") and not game.connected_facilities.has(node),
		"未接続で待機中のTRIAGEのプロトコルを確認する")
	var choices: Array = game.available_actions("patch").filter(func(action): return action.begins_with("gear:"))
	_expect(choices == ["gear:%d" % cutter,"gear:%d" % scatter],"採用済み2本だけが攻撃候補に出る")
	_expect(game.set_line("patch",1,"enemy",choices[0]) and game.set_line("patch",1,"enemy",choices[1]),
		"加入直後は待機のまま採用済みの武器をすべて選べる")
	_expect(not game.set_line("patch",1,"enemy","gear:%d" % spare) and not game.set_line("patch",1,"enemy","gear:1"),
		"予備品とGLITCHの武器は選択できない")
	_expect(game.move_line("patch",1,-1) and game.remove_line("patch",1)
		and game.set_line("patch",game.protocols.patch.size(),"enemy",choices[0]),"待機中も行の順序、削除、追加を設定できる")
	_expect(game.connect_facility(node) and game.set_line("patch",0,"enemy",choices[0])
		and game.move(Vector2i.LEFT) and game.set_line("patch",0,"enemy",choices[1]),
		"接続済みノードでも探索中でも武器候補は変わらない")
	_expect(game.set_active("patch",true) and game.protocols.patch[0].action == choices[1]
		and game.start_battle(["scout"],false) and not game.set_line("patch",0,"enemy",choices[0]),
		"稼働後も設定を保持し、戦闘中は変更できない")

# REQ-003-S01
func _test_pickup() -> void:
	var game = _session()
	var used := Capacity.total(game.module_usage())
	var initial: int = game.inventory.size()
	_open_first_chest(game)
	var wanted: String = game.loot[0]
	var skipped: String = game.loot[1]
	game.loot = [wanted,skipped,wanted,wanted]
	_expect(not game.confirm_loot([true]) and not game.confirm_loot([true,false,"yes",true]), "不正な選択で確定しない")
	_expect(game.inventory.size() == initial and game.loot.size() == 4, "確定前と不正入力では所持品も候補も維持する")
	_expect(game.confirm_loot([true,false,false,true]), "同名でも指定した個体だけ一括取得する")
	var kept: Array = game.inventory.slice(initial)
	_expect(kept.size() == 2 and kept.all(func(item): return item.key == wanted and item.owner.is_empty()) and kept[0].id != kept[1].id, "同じ品の取得は別個体の予備になる")
	_expect(_id(game, skipped) < 0 and Capacity.total(game.module_usage()) == used, "見送りと拾得で採用品は変わらない")
	_expect(not game.confirm_loot([true,false,false,true]) and not game.confirm_loot([]) and game.inventory.size() == initial + 2, "二重確定で追加付与しない")
	game = _session()
	_open_first_chest(game)
	_expect(game.confirm_loot(game.loot.map(func(_item): return false)) and game.loot.is_empty() and game.inventory.size() == initial, "全見送りで所持品を増やさず探索へ戻る")

# REQ-003-S03
func _test_all_loot() -> void:
	var game = _session()
	var before: int = game.inventory.size()
	_open_first_chest(game)
	game.loot = ["force","force","cells"]
	_expect(game.confirm_all_loot() and game.inventory.size() == before + 3 and game.loot.is_empty(),"全取得で全候補を一度だけ保管する")
	var kept: Array = game.inventory.slice(before)
	_expect(kept[0].id != kept[1].id and kept.all(func(item): return item.owner.is_empty()),"同名の全取得は別個体の予備にする")
	_expect(not game.confirm_all_loot() and game.inventory.size() == before + 3,"候補がないとき全取得を繰り返せない")

	game = _session()
	game.data.module_drops = {"one_percent":0,"two_percent":100}
	game.move(Vector2i.RIGHT)
	game.maintenance = 0
	game.cycles = 1
	game.data.enemies.scout.hp = 1
	game.start_battle(["scout","scout"],true)
	_settle(game)
	_expect(not game.completed and game.return_alert.is_empty() and game.loot.size() == 2,"報酬がある間は枯渇帰還とクリアを待つ")
	_expect(game.confirm_all_loot() and game.completed and game.position == Vector2i(1,1) and not game.return_alert.is_empty(),"一括取得後に枯渇帰還してクリアする")
	_expect(not game.confirm_all_loot() and not game.confirm_loot([]) and game.cycles == 2,"取得を重ねても周期を進めない")

# REQ-004-S01
func _test_independent_limits() -> void:
	var game = _session()
	_budget_fixture(game,{})
	_stock_from_first_chest(game)
	var initial: Dictionary = game.stats("sift")
	var memory := _id(game, "slots")
	var cpu := _id(game, "actions")
	game.equip(memory, "sift")
	var with_memory: Dictionary = game.stats("sift")
	_expect(with_memory.slots == initial.slots + int(game.data.items.slots.value) and with_memory.triggers == initial.triggers, "設定枠だけを増やす")
	game.unequip(memory)
	game.equip(cpu, "sift")
	var with_cpu: Dictionary = game.stats("sift")
	_expect(with_cpu.slots == initial.slots and with_cpu.triggers == initial.triggers + int(game.data.items.actions.value), "トリガー設定枠だけを増やす")

# REQ-004-S02
func _test_shared_protocol_budget() -> void:
	var game = _session()
	var budget: Dictionary = game.capacity_budget()
	_expect(not budget.has("modules") and budget.has("storage") and not budget.has("slots") and not budget.has("triggers"),
		"初期配分にはモジュールの共通予算がある")
	var fixed := Capacity.category_total(game.capacity_breakdown(),"modules")
	_budget_fixture(game,{"storage":fixed+int(game.data.items.actions.cost)})
	var memory := _id(game,"slots")
	var core: int = game.grant("actions")
	var initial: Dictionary = game.stats("sift")
	_expect(game.equip(memory,"sift"),"共通予算から先に行メモリを採用する")
	var held: Array = game.inventory.duplicate(true)
	var used: Dictionary = game.capacity_breakdown()
	budget = game.capacity_budget()
	var required := fixed + int(game.data.items.slots.cost + game.data.items.actions.cost)
	_expect(not game.equip(core,"sift") and game.notice.contains("ストレージ予算")
		and game.notice.contains("必要 %d" % required),"2種類の合計で共有上限を超えたら採用を拒否する")
	_expect(game.inventory == held and game.capacity_budget() == budget and game.capacity_breakdown() == used
		and game.stats("sift").triggers == initial.triggers,"拒否しても採用と各上限、投入を保持する")
	_budget_fixture(game,{"storage":required})
	_expect(game.equip(core,"sift")
		and game.stats("sift").slots == initial.slots + int(game.data.items.slots.value)
		and game.stats("sift").triggers == initial.triggers + int(game.data.items.actions.value),
		"十分な共有予算では両方を採用し、プロトコルとトリガーに独立した効果を得る")

# REQ-005-S02
func _test_diagonal_visibility() -> void:
	var game = _session()
	var initial := [Vector2i(0,0),Vector2i(1,0),Vector2i(2,0),Vector2i(0,1),Vector2i(1,1),
		Vector2i(2,1),Vector2i(0,2),Vector2i(1,2),Vector2i(2,2)]
	_expect(game.discovered.size() == initial.size() and initial.all(func(point): return game.discovered.has(point)),
		"開始時は斜めを含む周囲8マスと現在地が見える")
	_expect(game.move(Vector2i.DOWN),"上下左右の移動は従来どおり")
	var visible := initial + [Vector2i(0,3),Vector2i(1,3),Vector2i(2,3)]
	_expect(game.discovered.size() == visible.size() and visible.all(func(point): return game.discovered.has(point)),
		"移動後も斜めを含む周囲が見え、以前の発見範囲は残る")
	var energy: int = game.maintenance
	_expect(not game.move(Vector2i(1,1)) and game.position == Vector2i(1,2) and game.maintenance == energy,
		"斜めの通路が見えても直接進めない")


# REQ-005-S01
func _test_persistence() -> void:
	var game = _session()
	var debris := Vector2i(4, 1)
	var door := Vector2i(4, 4)
	_expect(not game.discovered.has(debris), "遠方は未踏から開始する")
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)
	_skip_loot(game)
	var before: int = game.maintenance
	_expect(game.clear_tile(debris) and game.maintenance == before - int(game.data.debris_cost), "障害物除去費を支払う")
	game.move(Vector2i.RIGHT)
	var discovered: Dictionary = game.discovered.duplicate()
	game.return_to_base()
	_expect(game.discovered == discovered and game.opened.has(debris), "帰還後に地図と開通を保持する")
	for direction in [Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.RIGHT,Vector2i.RIGHT]:
		game.move(direction)
		_skip_loot(game)
	before = game.maintenance
	_expect(game.clear_tile(door) and game.maintenance == before - int(game.data.door_cost), "扉ハック費を支払う")
	game.return_to_base()
	_expect(game.opened.has(door) and game.opened.has(debris), "再探索後も両方の通路が開く")

# REQ-006-S01
func _test_return() -> void:
	var game = _session()
	var boosted := int(game.maintenance) + int(game.data.maintenance_per_capacity)
	_expect(_set_resource_budget(game,"maintenance",int(game.capacity_budget().maintenance)+1),
		"接続済みのノードで数値配分で帰還時の上限を増やす")
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.LEFT)
	game.hp.sift = 1
	game.hp.pulse = 0
	_expect(game.return_to_base() and game.position == Vector2i(1,1) and game.cycles == 1
		and game.maintenance == boosted and game.hp.sift == game.stats("sift").hp
		and game.hp.pulse == game.stats("pulse").hp, "任意帰還するとエネルギーを補充し、待機中の戦闘不能者も全快する")
	game.hp.sift = 1
	game.maintenance = game.move_cost()
	game.move(Vector2i.RIGHT)
	_expect(game.position == Vector2i(1,1) and game.cycles == 2 and game.maintenance == boosted
		and game.hp.sift == game.stats("sift").hp, "枯渇の自動帰還でもエネルギーとHPを全回復する")
	var alert: Dictionary = game.return_alert
	_expect(alert.get("destination") == Vector2i(1,1) and alert.get("reason") == "エネルギーを使い切った", "枯渇と帰還先を通知する")
	_expect(not game.return_to_base() and game.cycles == 2, "再出発前の帰還は周期を増やさない")

# REQ-006-S02
func _test_shortage() -> void:
	var game = _session()
	game.move(Vector2i.RIGHT)
	game.maintenance = int(game.data.move_cost) - 1
	game.cycles = 1
	var before: int = game.maintenance
	_expect(not game.move(Vector2i.RIGHT) and game.position == Vector2i(1,1), "エネルギーが正でも移動分不足なら登録先へ帰る")
	var alert: Dictionary = game.return_alert
	_expect(alert.get("needed") == int(game.data.move_cost) and alert.get("available") == before, "移動の必要額と残りを通知する")
	_expect(game.dismiss_return_alert() and game.cycles == 2 and not game.dismiss_return_alert(), "通知を閉じても周期を二重に進めない")
	game = _session()
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.register_base()
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)
	var door := Vector2i(8,2)
	game.maintenance = int(game.data.door_cost) - 1
	_expect(not game.clear_tile(door) and not game.opened.has(door) and game.position == Vector2i(6,1), "開通分不足なら未開通のまま更新済みの登録先に帰る")
	var notice: Dictionary = game.return_alert
	_expect(notice.get("needed") == int(game.data.door_cost) and notice.get("destination") == Vector2i(6,1),"開通の必要額と更新済みの帰還先を通知する")

# REQ-006-S03
func _test_return_after_rewards() -> void:
	var game = _session()
	game.data.module_drops = {"one_percent":0,"two_percent":100}
	game.move(Vector2i.RIGHT)
	game.maintenance = 0
	game.data.enemies.scout.hp = 1
	game.cycles = 1
	game.start_battle(["scout","scout"],false)
	_settle(game)
	_expect(game.summary.result == "win" and game.loot.size() == 2 and game.position == Vector2i(2,1) and game.return_alert.is_empty(), "枯渇しても勝敗と複数の候補を先に出す")
	var before: int = game.inventory.size()
	_expect(not game.confirm_loot([true]) and game.position == Vector2i(2,1) and game.inventory.size() == before, "全候補の確定まで帰還しない")
	_expect(game.confirm_loot([true,false]) and game.position == Vector2i(1,1) and game.cycles == 2 and not game.return_alert.is_empty(), "取得を確定すると一度だけ帰還する")
	_expect(not game.confirm_loot([]) and game.cycles == 2, "二重確定で周期を進めない")

# REQ-022-S02
func _test_expansion() -> void:
	var game = _session()
	_set_resource_budget(game,"maintenance",int(game.capacity_budget().maintenance)+1)
	game.move(Vector2i.RIGHT)
	game.return_to_base()
	for step in range(4):
		game.move(Vector2i.DOWN)
	for step in range(4):
		game.move(Vector2i.RIGHT)
		game.dismiss_recruitment()
		_skip_loot(game)
	game.move(Vector2i.DOWN)
	for step in range(3):
		game.move(Vector2i.RIGHT)
	_expect(game.position == Vector2i(8,6) and game.loot == game.data.chests["8,6"], "拡張した南の分岐で設定された補給候補を開く")
	game = _session()
	_budget_fixture(game,{"facility":game.connection_capacity()+game.facility_cost(Vector2i(2,5))})
	for step in range(4):
		game.move(Vector2i.DOWN)
	game.move(Vector2i.RIGHT)
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.register_base()
	var limit: int = int(game.capacity_budget().maintenance) + int(game.data.capacity) - game.used_capacity()
	_budget_fixture(game,{"maintenance":limit})
	game.return_to_base()
	for step in range(7):
		game.move(Vector2i.RIGHT)
		_skip_loot(game)
	var gate := Vector2i(10,5)
	_expect(not game.move(Vector2i.RIGHT) and game.clear_tile(gate), "東の補給への道では扉を先に開く")
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.UP)
	_expect(game.position == Vector2i(11,4) and game.loot == game.data.chests["11,4"], "登録した修復ノードから東の補給に届く")
	_skip_loot(game)
	var east_path := [Vector2i(12,4),Vector2i(12,3),Vector2i(13,3),Vector2i(14,3),Vector2i(15,3),
		Vector2i(15,4),Vector2i(15,5),Vector2i(14,5),Vector2i(13,5),Vector2i(12,5),Vector2i(11,5)]
	var before: int = game.maintenance
	_expect(_walk_steps(game,east_path) and game.position == Vector2i(11,5)
		and game.maintenance == before - east_path.size() * game.move_cost(),"東の周回路から扉の先に戻り、歩数分だけエネルギーを使う")

# REQ-022-S02
func _test_south_loop() -> void:
	var game = _session()
	_budget_fixture(game,{"facility":game.connection_capacity()+game.facility_cost(Vector2i(2,5))})
	_walk_steps(game,[Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5),Vector2i(2,5)])
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.register_base()
	game.return_to_base()
	var cache := Vector2i(8,10)
	var branch := [Vector2i(3,5),Vector2i(4,5),Vector2i(5,5),Vector2i(6,5),Vector2i(6,6),
		Vector2i(6,7),Vector2i(6,8),Vector2i(7,8),Vector2i(8,8),Vector2i(8,9)]
	_expect(not game.discovered.has(cache),"南の新しい固定アーカイブは最初は未踏")
	_expect(_walk_steps(game,branch) and game.move(cache - game.position) and game.position == cache,
		"修復ノードから11歩で南の追加アーカイブに到達する")
	_expect(game.loot == game.data.chests["8,10"],"南の固定アーカイブは設定された候補を開く")
	_skip_loot(game)
	game.return_to_base()
	_expect(game.discovered.has(cache) and game.emptied_chests.has(cache),"帰還後も新しいマスの発見と開封を保持する")
	var other_side := branch.slice(0,4)
	other_side.append_array([Vector2i(7,5),Vector2i(8,5),Vector2i(9,5),Vector2i(9,6),
		Vector2i(9,7),Vector2i(9,8),Vector2i(8,8)])
	_expect(_walk_steps(game,other_side) and game.position == Vector2i(8,8),
		"帰還後は既存通路の別の入口から同じ南の周回路へ行ける")

func _walk_steps(game, points: Array) -> bool:
	for point: Vector2i in points:
		if not game.move(point - game.position):
			return false
		_skip_loot(game)
	return true


# REQ-007-S03
func _test_module_drops() -> void:
	for item_case in [[0,0,3,0],[100,0,3,1],[0,100,3,2],[0,100,1,1],[0,100,0,0]]:
		var game = _session()
		game.data.module_drops = {"one_percent":item_case[0],"two_percent":item_case[1]}
		game.data.compute.enemy_drop_percent = 100
		game.data.retreat.base_percent = 100
		game.position = Vector2i(16,5)
		var enemies: Array = []
		enemies.resize(item_case[2]+1)
		enemies.fill("scout")
		if not game.start_battle(enemies,false):
			_expect(false,"報酬検査で敵と交戦する")
			continue
		for index in item_case[2]:
			game.combat.enemies[index].hp = 0
		_expect(game.try_retreat(),"撃破済みの報酬を逃走時に精算する")
		_expect(game.loot.size() == item_case[3] and game.loot.all(func(key): return game.data.regions[2].drops.has(key)),
			"戦闘ごとの抽選で地域の候補を %d 個得る" % item_case[3])
		_expect(game.compute_pending == item_case[2]*int(game.data.compute.enemy_amount),
			"モジュールの個数と独立に撃破ごとの演算資源を得る")

# REQ-007-S01
func _test_encounters() -> void:
	var game = _session(false)
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	for region in game.data.regions:
		region.chance = 1.0
	game.move(Vector2i.RIGHT)
	_expect(game.combat != null, "遭遇の抽選条件を満たすと敵が出る")
	if game.combat == null:
		return
	for enemy in game.combat.enemies:
		enemy.hp = 1
	game.combat.allies[0].speed = 99
	_settle(game)
	_expect(not game.loot.is_empty() and game.data.regions[0].drops.has(game.loot[0]), "撃破報酬は現在の地域の候補から得る")
	_take_all(game)
	game.move(Vector2i.RIGHT)
	_expect(game.loot == game.data.chests["3,1"], "アーカイブは固定の品揃え")

	_take_all(game)
	var held: int = game.inventory.size()
	game.data.regions[0].chance = 0
	_expect(game.move(Vector2i.LEFT) and game.move(Vector2i.RIGHT) and not game.interact() and game.loot.is_empty() and game.inventory.size() == held,
		"アーカイブを再訪しても候補を出さず手動でも開かない")

# REQ-008-S01
func _test_facility() -> void:
	var game = _session()
	var base := Vector2i(1,1)
	var observatory := Vector2i(6,1)
	var connection: int = game.facility_cost(observatory)
	var demand: int = game.connection_capacity() + connection
	_budget_fixture(game,{"facility":demand-1})
	var initial: int = game.used_capacity()
	var original: Dictionary = game.capacity_budget()
	var growth := int(game.data.recruit_capacity_bonus)
	var expected := original.duplicate()
	expected.storage += growth
	_expect(game.connected_facilities.keys() == [base] and game.registered_base == base and game.connection_capacity() == game.facility_cost(base),
		"初期ノードは接続・登録済みで負担を計上する")
	_walk_to_observatory(game)
	_expect(game.owned_facilities.has(observatory) and game.recruited.has("pulse") and game.registered_base == base
		and not game.connected_facilities.has(observatory) and game.used_capacity() == initial,"到着で確保・加入し、接続と容量の使用量と帰還先はそのまま")
	_expect(game.capacity_budget() == expected and game.active == ["sift"] and game.total_capacity() == int(game.data.capacity)+growth
		and game.maintenance_limit() == int(game.data.base_maintenance) + int(original.maintenance)*int(game.data.maintenance_per_capacity),
		"待機加入で総容量を増やし、増えた分だけを配分して最大エネルギーを維持する")
	_expect(not game.connect_facility(observatory) and not game.register_base(),"加入通知中に接続と登録を操作できない")
	game.dismiss_recruitment()
	_expect(not game.register_base() and not game.can_edit("gear") and not game.can_edit("party")
		and game.can_edit("line") and game.can_edit("skill"),"未接続ノードでは登録とHWを制限し、プロトコルとスキルは編集できる")
	var held: Array = game.inventory.duplicate(true)
	var before_hp: Dictionary = game.hp.duplicate()
	_expect(not game.connect_facility(observatory) and game.notice.contains("容量が 1 不足")
		and game.used_capacity() == initial and not game.connected_facilities.has(observatory)
		and game.owned_facilities.has(observatory) and game.recruited.has("pulse") and game.inventory == held,
		"接続容量が不足しても確保と加入と所持品を保持する")
	game.return_to_base()
	_budget_fixture(game,{"facility":demand})
	_walk_steps(game,[Vector2i(2,1),Vector2i(3,1),Vector2i(4,1),Vector2i(5,1),observatory])
	var before_maintenance: int = game.maintenance
	_expect(game.connect_facility(observatory) and game.used_capacity() == initial + connection and game.registered_base == base
		and game.maintenance == before_maintenance and game.hp == before_hp and game.cycles == 1,
		"接続で容量だけを使い、帰還登録、エネルギー、HPと周期に影響しない")
	_expect(not game.connect_facility(observatory) and game.used_capacity() == initial + connection
		and game.set_active("pulse",true) and game.available_actions("pulse").has("skill:surge"),
		"二重接続で容量を重ねず、接続済みのノードで出撃を変更できる")

# REQ-008-S03
func _test_facility_revisit() -> void:
	var game = _session()
	var observer := Vector2i(6,1)
	_walk_to_observatory(game)
	_expect(game.recruitment_notice.get("name") == "観測ノード" and game.recruitment_notice.get("recruit") == "pulse" and not game.register_base(),"初回加入中は登録を操作できない")
	_expect(game.dismiss_recruitment() and game.connect_facility(observer) and not game.interact() and game.register_base() and game.registered_base == observer,
		"通知を閉じ、現地で接続してから明示登録する")
	var budget: Dictionary = game.capacity_budget()
	_expect(game.move(Vector2i.RIGHT) and game.move(Vector2i.LEFT) and game.recruitment_notice.is_empty() and game.recruited.count("pulse") == 1
		and game.capacity_budget() == budget,"確保済みノードでは加入と容量増加を繰り返さない")
	_expect(game.set_active("pulse",true) and game.set_active("pulse",false) and game.capacity_budget() == budget,
		"出撃と待機の切り替えでは総容量を変えない")

# REQ-006-S05
func _test_site_depletion() -> void:
	var game = _session()
	game.move(Vector2i.RIGHT)
	game.maintenance = game.move_cost()
	var start: int = game.inventory.size()
	var size: int = game.data.chests["3,1"].size()
	_expect(game.move(Vector2i.RIGHT) and game.position == Vector2i(3,1) and game.loot.size() == size and game.inventory.size() == start
		and game.return_alert.is_empty(), "アーカイブに入った時点で付与せず候補を出し、枯渇帰還を待つ")
	if game.loot.size() != size:
		return
	var keep: Array = game.loot.map(func(_item): return false)
	keep[0] = true
	_expect(not game.move(Vector2i.LEFT) and not game.interact() and not game.return_to_base(), "アーカイブ一覧で探索操作を止める")
	_expect(game.confirm_loot(keep) and game.inventory.size() == start + 1 and game.position == Vector2i(1,1)
		and game.return_alert.destination == Vector2i(1,1) and game.cycles == 1, "アーカイブを確定して一度だけ帰還する")
	_expect(not game.confirm_loot([]) and game.dismiss_return_alert() and game.cycles == 1, "二重入力で帰還と付与を繰り返さない")
	game = _session()
	_walk_to_observatory(game,false)
	game.cycles = 1
	game.maintenance = game.move_cost()
	_expect(game.move(Vector2i.RIGHT) and game.position == Vector2i(6,1) and game.return_alert.is_empty()
		and not game.connected_facilities.has(Vector2i(6,1)) and game.recruited.has("pulse"),"0になる歩でもノードを確保し、加入通知を優先する")
	_expect(not game.move(Vector2i.LEFT) and not game.return_to_base() and not game.interact() and not game.can_edit("line"),"通知中は移動、帰還、登録と編成を受け付けない")
	_expect(game.dismiss_recruitment() and game.position == Vector2i(1,1) and game.return_alert.destination == Vector2i(1,1)
		and game.owned_facilities.has(Vector2i(6,1)) and not game.connected_facilities.has(Vector2i(6,1)) and game.cycles == 2,
		"加入通知を閉じると元の登録先に戻り、ノードは未接続で残る")
	_expect(not game.dismiss_recruitment() and game.dismiss_return_alert() and game.cycles == 2,
		"通知の追加操作で周期を進めない")

# REQ-025-S01
func _test_disconnections() -> void:
	var game = _session()
	var base := Vector2i(1,1)
	var observer := Vector2i(6,1)
	var initial: int = game.used_capacity()
	_expect(not game.disconnect_facility(base) and game.notice.contains("最後の接続") and game.used_capacity() == initial,
		"最後の接続の解除を拒否する")
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	_expect(not game.disconnect_facility(base) and game.notice.contains("最後の接続"),"未接続のノード上からも最後の接続は解除できない")
	game.connect_facility(observer)
	game.set_active("pulse",true)
	_expect(not game.disconnect_facility(base) and game.notice.contains("帰還先に登録中")
		and game.registered_base == base and game.connected_facilities.size() == 2,"登録済みの帰還先の解除を拒否する")
	_expect(not game.disconnect_facility(observer) and game.notice.contains("現在地"),"帰還先でなくても現在地のノードは解除できない")
	var secured := Vector2i(2,5)
	game.owned_facilities[secured] = true
	game.position = Vector2i(1,2)
	_expect(not game.disconnect_facility(observer) and game.notice.contains("確保済みのノード上"),"ノード外から解除できない")
	game.position = secured
	_expect(not game.connected_facilities.has(secured)
		and not game.disconnect_facility(base) and game.notice.contains("帰還先に登録中"),"未接続のノード上からも帰還先は解除できない")
	var old_capacity: int = game.used_capacity()
	var old_maintenance: int = game.maintenance
	var old_cycles: int = game.cycles
	var discovered: Dictionary = game.discovered.duplicate()
	var opened: Dictionary = game.opened.duplicate()
	var inventory: Array = game.inventory.duplicate(true)
	_expect(game.disconnect_facility(observer) and game.used_capacity() == old_capacity - game.facility_cost(observer)
		and game.registered_base == base and game.position == secured and game.maintenance == old_maintenance and game.cycles == old_cycles,
		"未接続のノードから他の接続を解除し、容量だけを戻す")
	_expect(game.owned_facilities.has(observer) and game.discovered == discovered and game.opened == opened and game.inventory == inventory
		and game.recruited.has("pulse") and game.active.has("pulse") and game.available_actions("pulse").has("skill:surge"),
		"解除後も確保、地図、通路、装備、出撃と固有スキルを保持する")
	_expect(not game.connect_facility(observer) and game.notice.contains("現地") and not game.connected_facilities.has(observer),
		"離れたノードは遠隔接続できない")
	game.return_to_base()
	_walk_to_observatory(game)
	_expect(game.position == observer and game.recruitment_notice.is_empty() and game.connect_facility(observer)
		and game.used_capacity() == old_capacity,"現地の再接続で元の負担に戻り加入を繰り返さない")
	_expect(game.register_base() and game.disconnect_facility(base) and game.registered_base == observer
		and game.connected_facilities.keys() == [observer],"別のノードを登録すると旧帰還先の解除が可能になる")

# REQ-025-S04, REQ-027-S01
func _test_network_tradeoff() -> void:
	var game = _session()
	var home := Vector2i(1,1)
	var first := Vector2i(2,5)
	var next := Vector2i(6,1)
	var initial: Dictionary = game.capacity_budget()
	_expect(game.total_capacity() == 100 and initial == {"maintenance":40,"storage":50,"facility":10},
		"総容量100を40、50、10に配分して始める")
	_expect(game.maintenance == game.maintenance_limit() and game.reserve_count() <= game.reserve_limit()
		and game.capacity_plan_issue(initial).is_empty(),"新規開始時は装備、接続と予備品が収まり、エネルギーは満量")
	_expect([home,first,next].all(func(p): return game.facility_cost(p) == 4)
		and game.connection_capacity() == 4,"起点も他のノードと同じ容量4を使う")
	_expect(_walk_steps(game,[Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5),first]),
		"初期エネルギーで最初のノードに着く")
	game.dismiss_recruitment()
	_expect(game.connect_facility(first) and game.register_base() and game.return_to_base()
		and game.connected_facilities.has(home) and game.connection_capacity() == 8,
		"予算10で起点と最初のノードを接続し、任意の方を帰還先にできる")
	var connected_plan: Dictionary = game.capacity_budget()
	game.position = next
	game.owned_facilities[next] = true
	_expect(not game.connect_facility(next) and game.notice.contains("容量が 2 不足（必要 4 / 空き 2）")
		and game.registered_base == first and game.connection_capacity() == 8 and game.capacity_budget() == connected_plan,
		"予算10では3つ目を拒否し、必要4と空き2、元の帰還先を示す")
	game.position = first
	var draft := connected_plan.duplicate()
	draft.facility = 11
	draft.storage -= 1
	_expect(game.apply_capacity_plan(draft),"接続済みの現地でネットワークへ振り替える")
	game.position = next
	_expect(not game.connect_facility(next) and game.connection_capacity() == 8,"予算11でも3つ目には足りない")
	game.position = first
	draft.facility = 12
	draft.storage -= 1
	_expect(game.apply_capacity_plan(draft),"出発前に3つ目に必要な予算12を確保できる")
	game.position = next
	_expect(game.connect_facility(next) and game.connection_capacity() == 12 and game.registered_base == first,
		"予算12なら3つ目を接続でき、登録先は維持される")
	_expect(game.register_base() and game.disconnect_facility(first) and game.registered_base == next
		and game.connection_capacity() == 8,"新しい帰還先を登録して、前の通常ノードを解除する")

# REQ-025-S02
func _test_reserve_protection() -> void:
	var game = _session()
	var inventory: Array = game.inventory.duplicate(true)
	for cycle in range(4):
		game.move(Vector2i.RIGHT)
		game.return_to_base()
	_expect(game.cycles == 4 and game.inventory == inventory and game.maintenance == game.maintenance_limit(),
		"周期を繰り返しても予備と採用品を失わずエネルギーを補充する")


# REQ-032-S01
func _test_compute_drops() -> void:
	var config := _data()
	if not _require_compute(config):
		return
	config.compute.enemy_drop_percent = 100
	config.module_drops = {"one_percent":0,"two_percent":0}
	config.compute.chest_drop_percent = 100
	for region in config.regions:
		region.chance = 0
	var game = session_script.new(config,31)
	game.move(Vector2i.RIGHT)
	game.move(Vector2i.RIGHT)
	_expect(game.compute_pending == int(config.compute.chest_amount) and game.compute_held == 0,"アーカイブの演算資源は確定を待つ")
	var starting_reserves: int = game.reserve_count()
	game.compute_held = int(config.compute.max_amount) - 1
	_expect(game.confirm_loot(game.loot.map(func(_item): return false)) and game.compute_held == int(config.compute.max_amount)
		and game.reserve_count() == starting_reserves and game.compute_pending == 0,"モジュールを全見送りにしても別枠で上限まで取得する")
	game.compute_held = 0
	game.start_battle(["scout"],false)
	_settle(game)
	_expect(game.compute_pending == int(config.compute.enemy_amount) and game.loot.is_empty() and game.confirm_loot([])
		and game.compute_held == int(config.compute.enemy_amount),"撃破報酬の演算資源はモジュールと独立して受け取る")

# REQ-032-S03, REQ-032-S04
func _test_compute_intake() -> void:
	var config := NearRecruit.apply(_data())
	if not _require_compute(config):
		return
	var game = session_script.new(config,77)
	var options: Dictionary = config.compute
	var base: int = int(options.initial_goal)
	game.cycles = int(options.intake_cycles) - 1
	game.underway = true
	game.compute_held = base + 5
	var all_items: Array = game.inventory.duplicate(true)
	_expect(game.compute_cycles_left() == 1 and game.return_to_base() and game.compute_held == 0
		and game.compute_cycles_left() == int(options.intake_cycles) and game.inventory == all_items
		and int(game.compute_intake.invested) == base + 5,"期日に全量を投入し、超過も持ち越さない")
	game.cycles = int(options.intake_cycles) * 2 - 1
	game.underway = true
	game.compute_held = base - 1
	var equipped: Array = game.inventory.filter(func(item): return not item.owner.is_empty())
	var reserves: int = game.reserve_count()
	_expect(game.return_to_base() and game.reserve_count() == reserves - 1 and game.compute_held == 0
		and game.inventory.filter(func(item): return not item.owner.is_empty()) == equipped
		and game.connected_facilities.size() == 1,"少量の不足では予備1個だけを失う")

# REQ-032-S02
func _test_compute_window() -> void:
	var config := NearRecruit.apply(_data())
	var options: Dictionary = config.compute
	var base := int(options.initial_goal)
	var period := int(options.intake_cycles)
	var bonus := int(options.facility_increment)
	var observer := Vector2i(6,1)
	for use_periods: int in [1,period-1,period]:
		var game = session_script.new(config,77)
		game.owned_facilities[observer] = true
		for i in period:
			if i == period-use_periods:
				game.position = observer
				_expect(game.connect_facility(observer),"途中で追加ノードを接続できる")
			if i == period-1:
				game.position = game.registered_base
				_expect(game.disconnect_facility(observer),"取込直前にノードを切断できる")
			_expect(game.compute_goal() == base,"接続・切断で今期目標を変更しない")
			game.underway = true
			game.compute_held = base
			_expect(game.return_to_base(),"探索周期を1回進める")
		var next := base + roundi(float(bonus*use_periods)/period)
		_expect(game.compute_intake.goal == base and game.compute_intake.lost.is_empty() and game.compute_goal() == next,
			"旧目標で精算し、切断前の最大接続数から次回目標を設定する")
		for i in period:
			game.underway = true
			game.compute_held = next
			game.return_to_base()
		_expect(game.compute_intake.goal == next and game.compute_goal() == base,"次の期間に前の最大値を持ち越さない")

# REQ-032-S05
func _test_compute_wipe() -> void:
	var config := _data()
	if not _require_compute(config):
		return
	var game = session_script.new(config,81)
	game.cycles = int(config.compute.intake_cycles) - 1
	game.compute_held = int(config.compute.initial_goal)
	game.underway = true
	game.hp.sift = 1
	game.protocols.sift = []
	game.start_battle(["ai"],false)
	_settle(game)
	_expect(game.summary.result == "wipe" and game.compute_held == 0 and game.compute_intake.invested == 0
		and game.cycles == int(config.compute.intake_cycles),"全滅時は取込より先にリストアで手持ちを使い切る")

func _require_compute(config: Dictionary) -> bool:
	_expect(config.has("compute"),"演算資源の調整値を読み込む")
	return config.has("compute")

# REQ-011-S01
func _test_tuning() -> void:
	var config := _data()
	config.capacity += 3
	config.initial_budgets.storage += 3
	var path := OS.get_temp_dir().path_join("sift-test-tuning-%d.json" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	var result: Dictionary = tuning_script.read(path)
	var game = session_script.new(result.data, 371)
	_expect(int(game.data.capacity) == int(config.capacity) and game.seed == 371, "変更したファイルと指定したシードを使う")
	var shipped_progression: Dictionary = config.progression.duplicate(true)
	config.progression = {"level_cap":4,"xp_per_win":2,"xp_first":3,"xp_increment":2,"capacity_per_level":2}
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	result = tuning_script.read(path)
	_expect(result.error.is_empty() and result.data.progression.xp_by_level == [3,5,7],"旧調整ファイルの経験値を同じ一覧に変換する")
	for thresholds in [[3,5],[3,0,7],[3,4.5,7]]:
		config.progression.xp_by_level = thresholds
		file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(config))
		file.close()
		_expect(tuning_script.read(path).error.begins_with("必要経験値"),"欠けた値、ゼロ、小数の必要経験値を拒否する")
	config.progression = shipped_progression
	for scenario in [[0,false],[1.5,false],[int(config.capacity),false],[2,true]]:
		config.facilities["1,1"].connection_cost = scenario[0]
		file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(config))
		file.close()
		var error: String = tuning_script.read(path).error
		_expect(error.is_empty() == scenario[1],"開始時の正の接続費と総容量を検証する: %s" % str(scenario[0]))
	config.erase("initial_budgets")
	config.items.cutter.kind = "weapon"
	config.items.mesh.kind = "armor"
	for enemy: Dictionary in config.enemies.values():
		enemy.weapon = enemy.attack_power
		enemy.erase("attack_power")
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	result = tuning_script.read(path)
	_expect(result.error.is_empty() and result.data.items.cutter.kind == "gear" and result.data.items.mesh.kind == "gear"
		and int(result.data.enemies.ai.attack_power) == 3,
		"旧調整JSONの装備と敵威力を読み込める")
	game = session_script.new(result.data,371)
	var legacy_budget: Dictionary = game.capacity_budget()
	_expect(Capacity.total(legacy_budget) == int(config.capacity)
		and int(legacy_budget.facility) == game.connection_capacity(),"予算のない旧JSONは投入を保ち、残りを割り当てる")
	config.initial_budgets = {"hardware":50,"software":50,"maintenance":1,"components":14,"storage":2,
		"facility":3,"skill":1,"slots":0,"actions":6}
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	result = tuning_script.read(path)
	_expect(result.error.is_empty() and result.data.initial_budgets.storage == int(config.capacity)-4
		and not result.data.initial_budgets.has("slots") and not result.data.initial_budgets.has("actions"),
		"旧予算の合算と全額配分を読込時だけ補う")
	config.initial_budgets.erase("slots")
	config.initial_budgets.erase("actions")
	config.initial_budgets.hardware = config.capacity - 50
	config.initial_budgets.components = config.initial_budgets.hardware - 6
	config.initial_budgets.protocol_actions = 49
	config.items.actions.merge({"name":"並列コア","kind":"actions","stat":"actions"},true)
	config.base_actions = 1
	config.erase("base_trigger_slots")
	config.erase("trigger_hp_percent")
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	result = tuning_script.read(path)
	_expect(result.error.is_empty() and result.data.initial_budgets.storage == int(config.capacity)-4
		and result.data.items.actions.kind == "triggers" and result.data.items.actions.stat == "triggers"
		and result.data.items.actions.cost == config.items.actions.cost and result.data.base_trigger_slots == 0
		and result.data.trigger_hp_percent == 50 and not result.data.has("base_actions"),
		"旧共有予算とモジュールを読み込み、旧設定の複数行動は引き継がない")
	config.starting_items.append({"item":"scatter","owner":"sift"})
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(config))
	file.close()
	_expect(tuning_script.read(path).error.is_empty(),"予算内なら3つ目の初期ギアを読み込める")
	DirAccess.remove_absolute(path)

func _fighter(key: String, hp: int, speed: int, attack: int, armor: int, row := 0, hostile := false) -> Dictionary:
	return {"key":key,"name":key,"hp":hp,"max_hp":hp,"speed":speed,"attack":attack,"armor":armor,"row":row,
		"attack_power":attack,"gear_attacks":{"gear:1":attack},"skills":[],
		"lines":[{"target":"enemy","action":"enemy_attack" if hostile else "gear:1"}]}

# REQ-012-S01
func _test_targets() -> void:
	var mover := _fighter("速い", 20, 9, 5, 0, 2)
	var far := _fighter("遠い", 20, 1, 1, 0, 0, true)
	var near := _fighter("近い", 20, 2, 1, 0, 1, true)
	var combat = combat_script.new(_data(), [mover], [far, near], 10)
	var event: Dictionary = combat.step()
	_expect(event.actor == "速い" and event.target == "近い" and event.damage > 0, "速度順かつ最短距離への射程なし攻撃")

# REQ-013-S01
# REQ-017-S02
func _test_priorities() -> void:
	var medic := _fighter("ユニット", 20, 9, 5, 0)
	medic.hp = 9
	medic.lines = [{"target":"low","action":"heal"}, {"target":"enemy","action":"gear:1"}]
	var enemy := _fighter("敵", 80, 1, 1, 0, 0, true)
	var data := _data()
	var combat = combat_script.new(data, [medic], [enemy], 10)
	var a: Dictionary = combat.step()
	var b: Dictionary = combat.step()
	var c: Dictionary = combat.step()
	_expect([a.actor,b.actor,c.actor] == ["ユニット","敵","ユニット"] and a.line == 1 and c.line == 2
		and c.skips[0].reason == "瀕死の味方なし", "通常手番は1行動で、次の手番に結果を反映して先頭から判定する")
	_expect(combat.get("passed") == {"ユニット":{}}, "後続の攻撃ギアが実行された判定を見送りに数えない")
	_expect(a.spend == int(data.field_heal.cost) and b.spend == 0 and c.spend == 0, "回復だけがエネルギーを消費する")

# REQ-013-S02
# REQ-017-S03
func _test_invalid_actions() -> void:
	var actor := _fighter("ユニット", 20, 9, 5, 0)
	actor.lines = [{"target":"self","action":"gear:1"},{"target":"enemy","action":"guard"},{"target":"self","action":"heal"}]
	var enemy := _fighter("敵", 80, 1, 1, 0, 0, true)
	var combat = combat_script.new(_data(), [actor], [enemy], 0)
	var event: Dictionary = combat.step()
	_expect(event.kind == "pass" and event.skips.map(func(skip): return skip.reason) == ["攻撃は敵のみ","防御は自身のみ","HP満タン"], "不適合な対象と満タンを理由に順番送り")
	_expect(combat.get("passed") == {"ユニット":{"1行 攻撃は敵のみ / 2行 防御は自身のみ / 3行 HP満タン":1}}, "全行の不成立理由を1回の見送りにまとめる")
	actor.hp -= 1
	combat = combat_script.new(_data(), [actor], [enemy], 0)
	event = combat.step()
	_expect(event.skips[2].reason == "エネルギー不足" and combat.step().actor == "敵", "エネルギー不足でも次の戦闘手番へ進む")

	actor.lines = [{"target":"enemy","action":"heal"},{"target":"enemy","action":"gear:1"}]
	actor.gear_attacks.clear()
	combat = combat_script.new(_data(), [actor], [enemy], 10)
	event = combat.step()
	_expect(event.skips.map(func(skip): return skip.reason) == ["回復は味方のみ","攻撃ギア未採用"], "敵の回復と未装備の攻撃ギアは不成立")
	actor.lines = [{"target":"self","action":"guard"}]
	enemy.attack = 8
	combat = combat_script.new(_data(), [actor], [enemy], 10)
	_expect(combat.step().kind == "guard", "自己防御を実行できる")
	var counter: Dictionary = combat.step()
	_expect(counter.damage == int(enemy.attack + enemy.attack_power) - int(_data().guard_reduction), "防御は受けるダメージを減らす")

# REQ-014-S01
func _test_recovery() -> void:
	var game = _session()
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	game.set_line("sift", 0, "self", "heal")
	game.set_line("sift", 1, "enemy", "gear:1")
	game.move(Vector2i.RIGHT)
	game.hp.sift -= 12
	game.data.compute.enemy_drop_percent = 100
	game.maintenance = int(game.data.field_heal.cost) + int(game.data.recovery_cost)
	var before: int = game.maintenance
	game.start_battle(["scout"], false)
	_settle(game)
	var report: Dictionary = game.summary
	_expect(report.battle_spend == int(game.data.field_heal.cost) and report.after_spend == int(game.data.recovery_cost), "戦闘と戦闘後を別集計する")
	_expect(report.total_spend == before and game.maintenance == 0 and game.position == Vector2i(2, 1), "エネルギーが尽きても決着と表示を先に処理する")
	var payout: int = game.data.compute.enemy_amount
	var reserve_before: int = game.reserve_count()
	_expect(game.cycles == 0 and game.return_alert.is_empty() and game.loot.size() == 1
		and game.compute_claimable() == payout and game.compute_held == 0, "枯渇帰還の前に獲得候補と演算資源を提示する")
	_expect(game.confirm_all_loot() and game.position == Vector2i(1, 1) and game.cycles == 1
		and game.maintenance == game.maintenance_limit()
		and game.return_alert.get("reason") == "戦闘後の回復に必要なエネルギーが足りない"
		and game.return_alert.get("available") == 0
		and game.reserve_count() == reserve_before + 1 and game.compute_held == payout, "獲得確定後に戦闘後の回復不足で帰還し、報酬を保持する")
	_expect(not game.confirm_loot([]) and game.dismiss_return_alert() and game.cycles == 1, "報酬の再操作や帰還通知の確認で周期を二重に進めない")
	game = _session()
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.set_active("pulse", true)
	game.hp.pulse = 0
	game.data.enemies.scout.hp = 1
	game.maintenance = int(game.data.recovery_cost)
	game.start_battle(["scout"], false)
	_settle(game)
	_expect(game.hp.pulse == int(game.data.recovery_hp), "エネルギーを払い戦闘不能のユニットを戦後に復旧する")

# REQ-006-S03, REQ-006-S06
func _test_recovery_shortfall() -> void:
	for case: Dictionary in [{"chunks":2,"energy":3},{"chunks":1,"energy":2},{"chunks":1,"energy":3}]:
		var game = _session()
		game.move(Vector2i.RIGHT)
		game.data.recovery_cost = 2
		game.hp.sift -= case.chunks * int(game.data.recovery_hp)
		game.maintenance = case.energy
		game.data.compute.enemy_drop_percent = 100
		game.start_battle(["scout"], false)
		game.combat.skip_as_victory()
		game.step_battle()
		var shortfall: bool = case.chunks == 2
		var maximum: int = game.stats("sift").hp
		var payout: int = game.data.compute.enemy_amount
		_expect(game.hp.sift == maximum - (int(game.data.recovery_hp) if shortfall else 0)
			and game.maintenance == case.energy - 2 and game.summary.after_spend == 2
			and game.position == Vector2i(2,1) and game.cycles == 0 and game.return_alert.is_empty(),
			"戦闘後回復の実績を保持し、結果を閉じる前には帰還しない")
		_expect(game.confirm_loot(game.loot.map(func(_key): return false)) and game.compute_held == payout,
			"戦闘報酬の演算資源を確定し、全滅扱いにしない")
		if shortfall:
			_expect(game.position == Vector2i(1,1) and game.cycles == 1
				and game.hp.sift == maximum and game.maintenance == game.maintenance_limit()
				and game.return_alert.get("reason") == "戦闘後の回復に必要なエネルギーが足りない"
				and game.return_alert.get("available") == 1,
				"残りが正でも全快できなければ帰還してHPを全回復し、回復不足の理由を通知する")
			_expect(game.dismiss_return_alert() and game.start_battle(["scout"],false)
				and game.combat.allies[0].hp == game.combat.allies[0].max_hp, "回復不足で帰還した次の戦闘も満HPで始める")
		elif case.energy == 2:
			_expect(game.position == Vector2i(1,1) and game.cycles == 1 and game.hp.sift == maximum
				and game.return_alert.get("reason") == "エネルギーを使い切った",
				"ちょうど全快した場合は回復不足ではなく使い切りで帰還する")
		else:
			_expect(game.position == Vector2i(2,1) and game.cycles == 0 and game.hp.sift == maximum
				and game.maintenance == 1 and game.return_alert.is_empty(),
				"全快してエネルギーが残れば帰還しない")

# REQ-015-S01
func _test_wipe() -> void:
	var game = _session()
	var boosted := int(game.maintenance) + int(game.data.maintenance_per_capacity)
	_expect(_set_resource_budget(game,"maintenance",int(game.capacity_budget().maintenance)+1),
		"接続済みのノードで数値配分で帰還時の上限を増やす")
	_walk_to_observatory(game)
	game.dismiss_recruitment()
	game.connect_facility(game.position)
	game.register_base()
	game.move(Vector2i.RIGHT)
	var held: Array = game.inventory.duplicate(true)
	game.hp.sift = 1
	game.maintenance = 0
	game.set_line("sift", 0, "self", "guard")
	game.start_battle(["ai"], false)
	_settle(game)
	_expect(game.summary.result == "wipe" and game.position == Vector2i(6, 1) and game.combat == null, "全滅は登録済みのノードに即時帰還し戦闘を解除")
	_expect(game.inventory == held and game.hp.sift == game.stats("sift").hp and game.maintenance == boosted, "全滅でも所持品を保持してHPと増やしたエネルギーの上限まで補充する")
	game.confirm_loot([])
	_expect(game.cycles == 1 and game.return_alert.is_empty(), "全滅と枯渇が重なっても帰還は1回")

# REQ-016-S01
func _test_escape() -> void:
	var game = _session()
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	game.move(Vector2i.RIGHT)
	game.data.enemies.scout.hp = 1
	game.set_line("sift", 0, "enemy", "gear:1")
	game.set_line("sift", 1, "self", "guard")
	game.start_battle(["scout", "runner"], false)
	for enemy: Dictionary in game.combat.enemies:
		enemy.lines = [{"target":"self","action":"guard"}]
	for _step in 20:
		game.step_battle()
		if game.combat == null or game.combat.enemies[0].hp == 0:
			break
	if game.combat != null:
		game.combat.allies[0].lines = [{"target":"self","action":"guard"}]
	_settle(game)
	_expect(game.summary.result == "escape" and game.summary.defeated == ["scout"], "膠着時は逃走、撃破済みの敵だけを記録")
	_expect(game.loot.size() == 1, "部分撃破の物品報酬のみ")
	var picked_before: int = game.inventory.size()
	_expect(game.confirm_loot([true]) and game.summary.is_empty() and game.inventory.size() == picked_before + 1, "逃走時も部分ドロップだけ取得できる")
	var guard := _fighter("防御ユニット", 12, 5, 0, 0)
	guard.lines = [{"target":"self","action":"guard"}]
	var other := _fighter("防御敵", 12, 4, 0, 0)
	other.lines = guard.lines.duplicate(true)
	var combat = combat_script.new(_data(), [guard], [other], 8)
	combat.step()
	combat.step()
	combat.step()
	_expect(combat.result == "escape", "防御だけで終了を先延ばしにしない")

# REQ-013-S04
func _test_trigger_crossing() -> void:
	var data := _data()
	data.trigger_hp_percent = 50
	var target := _fighter("標的",20,3,1,0)
	var healer := _fighter("担当",20,2,1,0,1)
	healer.triggers = [{"condition":"ally_hp_cross_below","action":"heal"}]
	var enemy := _fighter("敵",80,9,1,0,0,true)
	for example in [[12,2,true,false],[11,2,true,true],[9,2,true,false],[11,2,false,false],[2,2,true,false],[11,2,true,false,0],[10,1,true,true]]:
		var energy := int(data.field_heal.cost) + 1 if example[2] else int(data.field_heal.cost)
		target.hp = example[0]
		healer.hp = 20 if example.size() == 4 else example[4]
		enemy.attack_power = int(example[1]) - int(enemy.attack)
		var combat = combat_script.new(data,[target,healer],[enemy],energy)
		var hit: Dictionary = combat.step()
		var follow: Dictionary = combat.step()
		var activated: bool = follow.get("source") == "trigger"
		_expect(hit.kind == "attack" and activated == example[3],"HP境界、残エネルギー、両者の生存で割り込みを判定 %s" % str(example))
		if activated:
			_expect(follow.actor_key == "担当" and follow.target == "標的"
				and follow.heal == mini(int(data.field_heal.power),20-int(target.hp)+int(example[1])) and follow.spend == int(data.field_heal.cost) + 1
				and combat.step().get("actor_key") == "標的","通常手番の前にエネルギーを払って対象を回復する")

# REQ-013-S06
func _test_ally_response_triggers() -> void:
	var data := _data()
	data.field_heal.cost = 2
	data.reliability.heal = 100
	data.skills.sanitize = {"name":"除染","effect":"cleanse","power":1,"cost":2}
	data.skills.restart = {"name":"再起動","effect":"revive","power":7,"cost":3}
	var first := _fighter("味方",20,4,1,0)
	var healer := _fighter("担当",20,3,1,0,1)
	var rival := _fighter("敵",80,9,1,0,0,true)
	rival.attack_power = 3
	rival.cyb = 100
	rival.attack_status = "virus"
	healer.skills = ["sanitize","restart"]
	healer.triggers = [{"condition":"ally_status_virus","action":"skill:sanitize"},{"condition":"ally_down","action":"skill:restart"}]
	var battle = combat_script.new(data,[first,healer],[rival],9)
	var attack: Dictionary = battle.step()
	var response: Dictionary = battle.step()
	_expect(attack.get("status") == "virus" and response.get("kind") == "cleanse"
		and response.get("spend") == 3 and battle.allies[0].statuses.is_empty()
		and response.get("target") == "味方","新規感染を受けた味方だけを即時解除し、エネルギーを割増で払う")
	first.hp = 3
	battle = combat_script.new(data,[first,healer],[rival],4)
	attack = battle.step()
	response = battle.step()
	_expect(attack.get("defeated") == true and response.get("kind") == "revive" and response.get("spend") == 4
		and int(battle.allies[0].hp) == 7,"戦闘不能になった味方だけを次の手番の前に蘇生する")
	healer.skills = []
	battle = combat_script.new(data,[first,healer],[rival],9)
	battle.step()
	_expect(battle.step().get("source") != "trigger" and battle.maintenance == 9,"対応モジュールがなければ割り込まない")
	first.hp = 12
	healer.triggers = [{"condition":"ally_hp_cross_below:40","action":"heal"}]
	rival.attack_power = 4
	battle = combat_script.new(data,[first,healer],[rival],3)
	battle.step()
	response = battle.step()
	_expect(response.get("condition") == "ally_hp_cross_below:40" and response.get("spend") == 3,"設定した40%を割ったときに基本回復を試行する")

# REQ-013-S05
func _test_trigger_cadence() -> void:
	var data := _data()
	data.trigger_hp_percent = 50
	data.field_heal.power = 4
	var first := _fighter("先任",20,4,1,0,0)
	var second := _fighter("次任",20,3,1,0,1)
	for actor in [first,second]:
		actor.triggers = [{"condition":"ally_hp_cross_below","action":"heal"}]
		actor.hp = 11
	var enemies := []
	for index in 3:
		var enemy := _fighter("敵%d" % index,200,9-index,1,0,0,true)
		enemy.attack_power = 1
		enemies.append(enemy)
	var single = combat_script.new(data,[first],enemies,40)
	var single_events := []
	for index in 5:
		single_events.append(single.step())
	_expect(single_events.map(func(event): return event.get("actor_key")) == ["敵0","先任","敵1","敵2","先任"]
		and not single_events.back().has("source"),"同じ条件を同一ラウンド中に再発動しない")
	var combat = combat_script.new(data,[first,second],enemies,40)
	var events: Array = []
	for index in 14:
		events.append(combat.step())
	var r1: Array = events.filter(func(event): return event.get("round") == 1)
	var r2: Array = events.filter(func(event): return event.get("round") == 2)
	_expect(r1.map(func(event): return event.get("actor_key")) == ["敵0","先任","敵1","敵2","次任","先任","次任"]
		and r1.filter(func(event): return event.get("source") == "trigger").map(func(event): return event.actor_key) == ["先任","次任"],
		"先の回復で他候補は不成立。同ラウンドの新しい交差では未発動者だけ割り込み、通常手番は別")
	_expect(r2.filter(func(event): return event.get("source") == "trigger").map(func(event): return event.actor_key) == ["先任"],
		"次ラウンドは新しい境界通過で再度発動できる")
	first.hp = 20
	data.field_heal.power = 1
	var heavy := _fighter("強敵",200,9,8,0,0,true)
	var low_energy = combat_script.new(data,[first,second],[heavy],int(data.field_heal.cost) + 1)
	low_energy.step()
	var first_trigger: Dictionary = low_energy.step()
	var normal: Dictionary = low_energy.step()
	_expect(first_trigger.get("source") == "trigger" and first_trigger.actor_key == "先任" and low_energy.maintenance == 0
		and normal.actor_key == "先任" and not normal.has("source") and low_energy.triggered["次任"] == 0,
		"先任の回復後も閾値未満なら、次の候補は残エネルギーをもう一度確認する")

# REQ-017-S09
func _test_ranked_actions() -> void:
	var data := _data()
	data.trigger_hp_percent = 50
	data.low_hp_percent = 50
	var first := _fighter("先任",20,4,1,0)
	first.lines = [
		{"target":"enemy","action":"gear:1"},
		{"target":"low","action":"heal"},
		{"target":"self","action":"guard"},
		{"target":"self","action":"guard"},
		{"target":"self","action":"heal"},
	]
	var idle := _fighter("次任",20,3,1,0)
	var combat = combat_script.new(data,[first,idle],[_fighter("敵",20,1,1,0,0,true)],40,{"gear:1":"絶断刀で攻撃"})
	if not combat.has_method("action_rankings"):
		_expect(false,"戦闘からユニット別の上位行動を集計する")
		return
	var entries := [
		{"kind":"attack","line":1,"action":"gear:1"},
		{"kind":"heal","source":"trigger","condition":"ally_hp_cross_below","action":"heal"},
		{"kind":"heal","source":"trigger","condition":"別条件","action":"heal"},
		{"kind":"guard","source":"trigger","condition":"ally_hp_cross_below","action":"guard"},
		{"kind":"heal","line":2,"action":"heal"},
		{"kind":"guard","line":3,"action":"guard"},
		{"kind":"guard","line":4,"action":"guard"},
	]
	for event in entries:
		event.merge({"team":"ally","actor_key":"先任"})
		combat.history.append(event)
	var counts := [2,2,3,3,3,2,1]
	for index in entries.size():
		for extra in range(1,counts[index]):
			combat.history.append(entries[index])
	combat.history.append({"kind":"pass","team":"ally","actor_key":"次任"})
	combat.history.append({"kind":"attack","team":"enemy","actor_key":"先任"})
	var original: Array = combat.history.duplicate(true)
	var ranked: Dictionary = combat.action_rankings()
	var top: Array = ranked["先任"]
	_expect(top.map(func(entry): return entry.count) == [3,3,3,2,2],"7件の混在を回数降順で合計5件に絞る")
	_expect(top.map(func(entry): return entry.source) == ["trigger","trigger","protocol","protocol","trigger"],
		"同数は種別をまたいで初出順。5件目の同数でも順序が一定")
	_expect(top.map(func(entry): return entry.content) == [
		"別条件 → 回復",
		"味方 HP が 50% 未満になった瞬間 → 防御",
		"HP 50% 未満の味方 / 回復",
		"最も近い敵 / 絶断刀で攻撃",
		"味方 HP が 50% 未満になった瞬間 → 回復",
	],"条件と行動、通常の設定行、ギア名を区別する。同内容の別行は合算しない")
	_expect(top[2].line == 2 and top[3].line == 1,"表示に行番号を添えず、実行した設定行の識別は保つ")
	_expect(ranked["次任"].is_empty() and combat.history == original and combat.action_rankings() == ranked,
		"実行0件に順位を作らず、見送りと敵の履歴を改変しない")

# REQ-004-S03
func _test_trigger_editor() -> void:
	var game = _session()
	var condition := "ally_hp_cross_below"
	if not game.has_method("set_trigger"):
		_expect(false,"トリガーの設定入口がない")
		return
	_expect(not game.set_trigger("sift",0,condition,"heal"),"枠なしでは設定できない")
	_expect(not game.set_trigger("sift",0,"ally_status_virus","skill:sanitize"),"未採用の状態解除は設定できない")
	var first: int = game.grant("actions")
	var second: int = game.grant("actions")
	_expect(game.equip(first,"sift") and game.equip(second,"sift"),"接続済みのノードでトリガー枠を増やす")
	game.move(Vector2i.RIGHT)
	_expect(not game.unequip(second) and not game.set_trigger("sift",0,condition,"guard")
		and game.set_trigger("sift",0,condition,"heal"),"探索中はモジュールを外せず、対応ペアだけ設定できる")
	_expect(not game.set_trigger("sift",1,condition,"heal") and game.triggers.sift.size() == 1,"同じ条件の二重登録を拒否する")
	_expect(game.set_trigger("sift",0,condition + ":30","heal") and game.triggers.sift[0].condition == condition + ":30"
		and not game.set_trigger("sift",1,condition + ":40","heal"),"有効なしきい値を更新でき、HP条件の二重登録はできない")
	game.start_battle(["scout"],false)
	_expect(not game.remove_trigger("sift",0),"戦闘中は設定を変更できない")
	_settle(game)
	_take_all(game)
	game.return_to_base()
	game.unequip(second)
	_expect(game.triggers.sift.size() == 1 and game.unequip(first) and game.triggers.sift.is_empty(),"枠が減ったときに収まる設定だけ残す")

# REQ-039-S01
func _test_unit_growth() -> void:
	var game = _session()
	var before: Dictionary = game.stats("sift")
	if not before.has("level"):
		_expect(false,"成長前のレベルと経験値が必要")
		return
	game.recruited.append("pulse")
	game._init_character("pulse")
	game.data.progression.xp_by_level = [1,2,3,4,5,6,7]
	game.data.progression.xp_per_win = 1
	game.data.progression.level_cap = 8
	game.data.characters.sift.growth.hp = 3
	game.data.characters.sift.growth.attack = 1.5
	var capacity: int = game.total_capacity()
	game.maintenance = 0
	game.start_battle(["scout"],false)
	game.combat.allies[0].hp = 1
	game.combat.result = "win"
	game._settle_battle()
	var values: Dictionary = game.stats("sift")
	_expect(values.level == 2 and values.hp == before.hp + 3 and game.hp.sift == 4
		and values.attack == before.attack + 1 and game.stats("pulse").level == 1
		and game.total_capacity() == capacity + int(game.data.progression.capacity_per_level)
		and game.summary.level_ups[0].name == "GLITCH","勝利に参加したユニットだけ成長する")
	game.summary.clear()
	game.data.progression.xp_per_win = 20
	game.data.progression.level_cap = 4
	game.start_battle(["scout"],false)
	game.combat.allies[0].hp = 0
	game.combat.result = "win"
	game._settle_battle()
	var capped: Dictionary = game.stats("sift")
	_expect(capped.level == 4 and capped.xp == 0 and capped.attack == before.attack + 4
		and game.hp.sift == 0 and game.summary.capacity_gained == 2 * int(game.data.progression.capacity_per_level),
		"連続レベルアップは成長小数を累積し、戦闘不能者の成長だけでは復帰しない")

# REQ-039-S03
func _test_level_xp_table() -> void:
	var game = _session()
	game.data.progression.level_cap = 3
	game.data.progression.xp_per_win = 5
	game.data.progression.xp_by_level = [3,9]
	_expect(game.stats("sift").xp_next == 3,"Lv1に設定した必要経験値を表示する")
	for victory in 3:
		game.start_battle(["scout"],false)
		game.combat.result = "win"
		game._settle_battle()
		game.summary.clear()
		game.loot.clear()
		var stats: Dictionary = game.stats("sift")
		var expected: Array = [[2,2,9],[2,7,9],[3,0,0]][victory]
		_expect([stats.level,stats.xp,stats.xp_next] == expected,"各レベルの必要量と余剰経験値を反映する")

# REQ-039-S02
func _test_no_growth() -> void:
	var game = _session()
	if not game.stats("sift").has("xp"):
		_expect(false,"経験値を記録する")
		return
	for result in ["escape","wipe","win"]:
		game = _session()
		if result == "win":
			game.data.progression.level_cap = 1
		if not game.start_battle(["scout"],false):
			_expect(false,"戦闘を開始できない: " + result)
			continue
		game.combat.result = result
		game._settle_battle()
		_expect(game.stats("sift").xp == 0 and game.stats("sift").level == 1
			and game.summary.level_ups.is_empty(),"勝利以外または上限に達している場合は成長しない")

# REQ-040-S01
func _test_action_miss() -> void:
	var config := _data()
	if not config.has("reliability"):
		_expect(false,"成功率の調整値が必要")
		return
	config.reliability.weapon = 0
	var ally := _fighter("ally",24,10,4,0)
	ally.lines = [{"target":"enemy","action":"gear:1"},{"target":"self","action":"guard"}]
	ally.gear_attacks = {"gear:1":6}
	ally.cyb = 0
	var enemy := _fighter("enemy",24,3,3,2,0,true)
	var battle = combat_script.new(config,[ally],[enemy],20)
	var event: Dictionary = battle.step()
	_expect(event.kind == "attack" and event.get("failed",false) and event.line == 1 and event.damage == 0
		and event.success_percent == 0 and battle.enemies[0].hp == 24 and not battle.allies[0].guard,
		"失敗は行動を消費しHPは変化しない")
	var rng := RandomNumberGenerator.new()
	var chosen_seed := 0
	for trial in 100:
		rng.seed = trial
		if rng.randi_range(1,100) > 50 and rng.randi_range(1,100) <= 50:
			chosen_seed = trial
			break
	config.reliability.weapon = 50
	ally.cyb = 100
	enemy.lines = [{"target":"self","action":"guard"}]
	for attempt in 2:
		rng.seed = chosen_seed
		battle = combat_script.new(config,[ally],[enemy],20,{},rng)
		var first: Dictionary = battle.step()
		battle.step()
		var second: Dictionary = battle.step()
		_expect(first.get("failed",false) and not second.get("failed",true) and second.round == 2
			and second.damage > 0 and battle.result.is_empty(),
			"単一ラウンドの偶発的な外れで逃走せず、同じシードは同じ結果になる")

# REQ-040-S04
func _test_minimum_damage() -> void:
	var config := _data()
	config.reliability.weapon = 100
	config.reliability.enemy = 100
	for attacker_team in ["ally","enemy"]:
		var ally := _fighter("ally",24,10,1,999)
		var enemy := _fighter("enemy",24,3,1,999,0,true)
		var defender: Dictionary = enemy if attacker_team == "ally" else ally
		defender.speed = 99
		defender.lines = [{"target":"self","action":"guard"}]
		var battle = combat_script.new(config,[ally],[enemy],20)
		_expect(battle.step().kind == "guard","硬い対象が先に防御を選ぶ")
		var event: Dictionary = battle.step()
		var targets: Array = battle.enemies if attacker_team == "ally" else battle.allies
		_expect(event.team == attacker_team and event.kind == "attack" and not event.get("failed",true)
			and event.guarded and event.damage == 1 and targets[0].hp == 23,
			"命中した攻撃は装甲と防御で威力が消えても対象のHPを1減らす: "+attacker_team)

# REQ-051-S12, REQ-051-S13
func _test_required_ai_build_balance() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var game = session_script.new(config,7419)
	game.position = Vector2i(24,2)
	game._levels.sift = 7
	game.hp.sift = 15
	var gear: int = game.grant("intruder_7","sift")
	var site: Dictionary = game.encounter_site(game.position)
	if not game.start_battle(site.group,false,site):
		_expect(false,"必須AIの編成検証で交戦する")
		return
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	_expect(actor.max_hp > game.stats("sift").hp and actor.hp < actor.max_hp,"基準HPでも探索時の負傷を引き継ぐ")
	var effect: Dictionary = battle._effect(actor,"gear:%d" % gear)
	var event: Dictionary = {}
	battle._apply(actor,target,effect,event,true)
	_expect(event.get("affinity","") == "不利" and event.get("resisted_status","") == "延焼"
		and target.statuses.is_empty(),"不利な武器の状態を必須AI本体だけが遮断する")
	var escort: Dictionary = battle.enemies[1]
	battle._apply(actor,escort,effect,{},true)
	_expect(escort.hp < escort.max_hp,"護衛には従来どおりダメージが通る")
	game.maintenance = 0
	battle.maintenance = 0
	battle.result = "retreat"
	game._settle_battle()
	_expect(game.hp.sift == 15,"戦闘でHPが変化せず回復もなければ探索HPを変えない")
	var ordinary = session_script.new(config,7419)
	ordinary._levels.sift = 7
	ordinary.hp.sift = 15
	if ordinary.start_battle(["scout"],false):
		_expect(ordinary.combat.allies[0].hp == 15 and ordinary.combat.allies[0].max_hp == ordinary.stats("sift").hp,
			"通常戦に基準HPやレベル補正を持ち込まない")
	else:
		_expect(false,"通常の検証戦を開始できる")


# REQ-051-S14
func _test_required_ai_status_matchups() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var game = session_script.new(config,7419)
	game.position = Vector2i(24,2)
	var weapon: int = game.grant("striker_7","sift")
	var site: Dictionary = game.encounter_site(game.position)
	if not game.start_battle(site.group,false,site):
		_expect(false,"必須AIの状態検証で交戦する")
		return
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	var boss: Dictionary = battle.enemies[0]
	var escort: Dictionary = battle.enemies[1]
	var effect: Dictionary = battle._effect(actor,"gear:%d" % weapon)
	effect.power = 60
	effect.status = ""
	effect.attribute = "impact"
	boss.hp = boss.max_hp
	var clean := {}
	battle._apply(actor,boss,effect,clean,true)
	boss.hp = boss.max_hp
	battle._apply_status(actor,boss,"virus",0,{})
	var exposed := {}
	battle._apply(actor,boss,effect,exposed,true)
	_expect(int(exposed.damage) > int(clean.damage),"感染でも弱点武器が本体の装甲を抜きやすくなる")
	effect.attribute = "cut"
	boss.hp = boss.max_hp
	var neutral_exposed := {}
	battle._apply(actor,boss,effect,neutral_exposed,true)
	boss.hp = boss.max_hp
	boss.statuses.clear()
	var neutral := {}
	battle._apply(actor,boss,effect,neutral,true)
	_expect(neutral_exposed.damage == neutral.damage,"等倍武器に状態による装甲補正は付かない")
	for kind in ["burn","shock"]:
		battle._apply_status(actor,boss,kind,0,{})
		battle._apply_status(actor,escort,kind,0,{})
		_expect(float(boss.statuses[kind][0].amount) < float(escort.statuses[kind][0].amount)
			and escort.statuses[kind][0].amount == config.combat_modules.statuses[kind].amount,
			"延焼と感電の量は必須AI本体だけ抑える: "+kind)


	# 文明維持AIは等倍にも装甲補正がある。低威力では有利と逆転しない。
	var branch = session_script.new(config,7419)
	branch.campaign_stage = 3
	branch.position = Vector2i(12,37)
	var branch_site: Dictionary = branch.encounter_site(branch.position)
	if not branch.start_battle(branch_site.group,false,branch_site):
		_expect(false,"文明維持AIの低威力武器を検証する")
		return
	var special = branch.combat
	var attacker: Dictionary = special.allies[0]
	var primary: Dictionary = special.enemies[0]
	attacker.attack = 20
	var same_weapon := {"effect":"attack","rate_key":"weapon","power":36,"rate":100,"attribute":"cut"}
	var neutral_hit := {}
	special._apply(attacker,primary,same_weapon,neutral_hit,true)
	primary.hp = primary.max_hp
	same_weapon.attribute = "impact"
	var favored_hit := {}
	special._apply(attacker,primary,same_weapon,favored_hit,true)
	_expect(int(neutral_hit.damage) > 1 and favored_hit.damage >= neutral_hit.damage,
		"状態のない本体でも同じ武器の有利属性を等倍属性より弱くしない")


# REQ-051-S15
func _test_untyped_attack_against_named_ai() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var poor_by_armor := {"cut":"cyber","impact":"cut","bullet":"impact","cyber":"bullet"}
	for point in [Vector2i(24,2),Vector2i(2,9)]:
		var game = session_script.new(config,7419)
		game.position = point
		var site: Dictionary = game.encounter_site(point)
		if not game.start_battle(site.group,false,site):
			_expect(false,"相性補正を持つ本体と交戦する")
			continue
		var battle = game.combat
		var actor: Dictionary = battle.allies[0]
		var body: Dictionary = battle.enemies[0]
		var skill := {"effect":"attack","rate_key":"attack_skill","power":90}
		var unarmed := {}
		actor.weapon_profiles.clear()
		battle._apply(actor,body,skill,unarmed,true)
		body.hp = body.max_hp
		var poor := {}
		actor.weapon_profiles = {"gear:1":{"attribute":poor_by_armor[body.armor_attribute]}}
		battle._apply(actor,body,skill,poor,true)
		_expect(poor.get("required_ai_disadvantage",false) and poor.damage >= 1 and poor.damage < unarmed.damage,
			"不利な武器だけの無属性スキルは本体の既存補正を受ける")
		body.hp = body.max_hp
		var mixed := {}
		actor.weapon_profiles["gear:2"] = {"attribute":body.armor_attribute}
		battle._apply(actor,body,skill,mixed,true)
		_expect(mixed.damage == unarmed.damage and not mixed.has("required_ai_disadvantage"),
			"等倍武器も装備していれば無属性スキルへの新補正はない")
		if battle.enemies.size() > 1:
			var escort: Dictionary = battle.enemies[1]
			actor.weapon_profiles.clear()
			var escort_base := {}
			battle._apply(actor,escort,skill,escort_base,true)
			escort.hp = escort.max_hp
			actor.weapon_profiles = {"gear:1":{"attribute":poor_by_armor[escort.armor_attribute]}}
			var escort_poor := {}
			battle._apply(actor,escort,skill,escort_poor,true)
			_expect(escort_poor.damage == escort_base.damage,"護衛は無属性スキルへの補正を持たない")

# REQ-051-S16
func _test_neutral_attack_against_named_ai() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var game = session_script.new(config,7419)
	game.position = Vector2i(24,2)
	var site: Dictionary = game.encounter_site(game.position).duplicate(true)
	site.neutral_damage_factor = 0.5
	site.neutral_status_chance_factor = 0.3
	if not game.start_battle(site.group,false,site):
		_expect(false,"等倍軽減を持つAIと交戦する")
		return
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	var body: Dictionary = battle.enemies[0]
	var untyped := {"effect":"attack","rate_key":"attack_skill","power":140}
	var unarmed := {}
	actor.weapon_profiles.clear()
	battle._apply(actor,body,untyped,unarmed,true)
	body.hp = body.max_hp
	actor.weapon_profiles = {"gear:1":{"attribute":body.armor_attribute}}
	var neutral_skill := {}
	battle._apply(actor,body,untyped,neutral_skill,true)
	_expect(neutral_skill.damage >= 1 and neutral_skill.damage < unarmed.damage,"武器相性が等倍なら無属性スキルも本体の等倍軽減を受ける")
	body.hp = body.max_hp
	var weapon := {"effect":"attack","rate_key":"weapon","power":140,"attribute":body.armor_attribute}
	var neutral_weapon := {}
	battle._apply(actor,body,weapon,neutral_weapon,true)
	body.hp = body.max_hp
	var attributed_skill := {}
	untyped.attribute = body.armor_attribute
	battle._apply(actor,body,untyped,attributed_skill,true)
	_expect(neutral_weapon.damage < attributed_skill.damage,"等倍武器は軽減し、同属性の固有スキルには等倍軽減を追加しない")
	body.hp = body.max_hp
	var favored_by_armor := {"cut":"impact","impact":"bullet","bullet":"cyber","cyber":"cut"}
	actor.weapon_profiles["gear:2"] = {"attribute":favored_by_armor[body.armor_attribute]}
	untyped.erase("attribute")
	var favored_skill := {}
	battle._apply(actor,body,untyped,favored_skill,true)
	_expect(favored_skill.damage == unarmed.damage,"有利武器を持つ編成の無属性スキルは軽減しない")
	var status_base: int = battle._status_chance(actor,body,"burn")
	var neutral_status: int = battle._status_chance(actor,body,"burn",100,body.armor_attribute)
	var favored_status: int = battle._status_chance(actor,body,"burn",100,favored_by_armor[body.armor_attribute])
	_expect(status_base > 0 and neutral_status == roundi(status_base*0.3),"等倍武器の追加効果に個体の発動率補正をかける")
	_expect(favored_status == status_base,"弱点武器の追加効果の発動率は維持する")

# REQ-051-S17, REQ-051-S18
func _test_favored_status_window_against_required_ai() -> void:
	_expect(is_equal_approx(session_script._ai_favored_level_factor(10,10,[0.75,0.5]),1.0),"上限は弱点のレベル補正なし")
	_expect(is_equal_approx(session_script._ai_favored_level_factor(7.5,10,[0.75,0.5]),0.75),"クラスタ平均が中レベルなら中の倍率")
	_expect(is_equal_approx(session_script._ai_favored_level_factor(5,10,[0.75,0.5]),0.5),"クラスタ平均が低レベルなら低の倍率")
	_expect(is_equal_approx(session_script._ai_favored_level_factor(1,10,[0.75,0.5]),0.5),"低レベル以下でもこれ以上は弱めない")
	var config: Dictionary = tuning_script.read_campaign().data
	var game = session_script.new(config,7419)
	game.position = Vector2i(24,2)
	var site: Dictionary = game.encounter_site(game.position).duplicate(true)
	site.status_chance_factor = 0.85
	site.favored_unexposed_damage_factor = 0.65
	site.favored_level_curve = [0.75,0.5]
	site.favored_level_accuracy_curve = [0.85,0.70]
	site.favored_level_status_curve = [0.75,0.55]
	if not game.start_battle(site.group,false,site):
		_expect(false,"弱点と状態異常の調整を持つ必須AIと交戦する")
		return
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	var body: Dictionary = battle.enemies[0]
	var favored_by_armor := {"cut":"impact","impact":"bullet","bullet":"cyber","cyber":"cut"}
	var favored: String = favored_by_armor[body.armor_attribute]
	_expect(is_equal_approx(float(body.favored_level_damage_factor),0.5),"戦闘開始時のクラスタ平均をAI本体に反映")
	_expect(is_equal_approx(float(battle.enemies[1].favored_level_damage_factor),1.0),"護衛に弱点のレベル補正を付けない")
	_expect(is_equal_approx(float(body.favored_level_accuracy_factor),0.7) and is_equal_approx(float(body.favored_level_status_factor),0.55),"指定した本体にだけ命中と付与の補正を渡す")
	_expect(is_equal_approx(float(battle.enemies[1].favored_level_accuracy_factor),1.0) and is_equal_approx(float(battle.enemies[1].favored_level_status_factor),1.0),"護衛に命中や状態付与の補正を付けない")
	body.favored_level_damage_factor = 1.0
	body.favored_level_accuracy_factor = 1.0
	body.favored_level_status_factor = 1.0
	var real_chance: int = battle._status_chance(actor,body,"burn",100,favored)
	body.erase("status_chance_factor")
	var legacy_chance: int = battle._status_chance(actor,body,"burn",100,favored)
	_expect(real_chance > legacy_chance,"本体が持つ状態異常の付与率を反映する")
	var weapon := {"effect":"attack","rate_key":"weapon","power":155,"attribute":favored}
	var closed := {}
	battle._apply(actor,body,weapon,closed,true)
	body.hp = body.max_hp
	body.favored_unexposed_damage_factor = 1.0
	var open_baseline := {}
	battle._apply(actor,body,weapon,open_baseline,true)
	_expect(closed.damage < open_baseline.damage,"有利でも本体に状態異常がなければ先に軽減する")
	body.hp = body.max_hp
	var status_event := {}
	battle._apply_status(actor,body,"burn",0,status_event)
	var with_status_baseline := {}
	battle._apply(actor,body,weapon,with_status_baseline,true)
	body.hp = body.max_hp
	body.favored_unexposed_damage_factor = 0.65
	var with_status := {}
	battle._apply(actor,body,weapon,with_status,true)
	_expect(with_status.damage == with_status_baseline.damage,"状態異常中は弱点武器への追加軽減を解除する")
	body.hp = body.max_hp
	body.statuses.clear()
	body.neutral_damage_factor = 0.5
	body.favored_unexposed_damage_factor = 0.0
	var matching := weapon.duplicate()
	matching.attribute = body.armor_attribute
	var actual_neutral := {}
	battle._apply(actor,body,matching,actual_neutral,true)
	body.hp = body.max_hp
	var lower_bound := {}
	battle._apply(actor,body,weapon,lower_bound,true)
	_expect(lower_bound.damage == actual_neutral.damage,"弱点武器の最低値も実際の等倍軽減を含める")
	body.favored_unexposed_damage_factor = 1.0
	body.hp = body.max_hp
	var high_favored := {}
	battle._apply(actor,body,weapon,high_favored,true)
	var normal_hit: int = battle._action_chance(actor,body,weapon)
	var neutral_hit: int = battle._action_chance(actor,body,matching)
	var before_status: int = battle._status_chance(actor,body,"burn",100,favored)
	var before_neutral_status: int = battle._status_chance(actor,body,"burn",100,body.armor_attribute)
	body.favored_level_accuracy_factor = 0.65
	body.favored_level_status_factor = 0.45
	_expect(battle._action_chance(actor,body,weapon) < normal_hit,"弱点武器の命中補正はレベル差がある場合だけ働く")
	_expect(battle._action_chance(actor,body,matching) == neutral_hit,"等倍武器の命中は変えない")
	_expect(battle._status_chance(actor,body,"burn",100,body.armor_attribute) == before_neutral_status,"等倍の状態付与は弱点のレベル補正を受けない")
	_expect(absi(battle._status_chance(actor,body,"burn",100,favored)-roundi(before_status*0.45)) <= 1,"弱点武器の状態付与率も本体のレベル差設定に従う")
	body.favored_level_accuracy_factor = 1.0
	body.favored_level_status_factor = 1.0
	body.favored_level_damage_factor = 0.55
	body.hp = body.max_hp
	var low_favored := {}
	battle._apply(actor,body,weapon,low_favored,true)
	body.hp = body.max_hp
	var low_neutral := {}
	battle._apply(actor,body,matching,low_neutral,true)
	_expect(low_favored.damage < high_favored.damage and low_favored.damage >= low_neutral.damage,"低レベルの弱点攻撃を抑え、等倍未満にはしない")
	_expect(low_neutral.damage == actual_neutral.damage,"低レベル補正は等倍武器に適用しない")
	if battle.enemies.size() > 1:
		_expect(not battle.enemies[1].has("status_chance_factor") and float(battle.enemies[1].get("favored_unexposed_damage_factor",1.0)) == 1.0,"専用補正を護衛に流用しない")

# REQ-048-S04, REQ-051-S13
func _test_optional_ai_balance() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var session = session_script.new(config,7420)
	session.position = Vector2i(2,9)
	session._levels.sift = 4
	session.hp.sift = 9
	var optional: Dictionary = session.encounter_site(session.position)
	if not session.start_battle(optional.group,false,optional):
		_expect(false,"実際の任意AIと交戦する")
		return
	var battle = session.combat
	var ally: Dictionary = battle.allies[0]
	var ai: Dictionary = battle.enemies[0]
	var knowledge: Dictionary = config.campaign.required_ai_balance
	_expect(ally.max_hp > session.stats("sift").hp and ally.hp < ally.max_hp,"任意AI戦でも探索時の負傷割合を引き継ぐ")
	_expect(ai.required_ai_matchup == optional.matchup and ai.status_effect_factors == knowledge.status_effect_factors
		and ai.status_chance_factor == config.campaign.optional_ai_balance.status_chance_factor,"任意AI本体だけに指定した相性と状態補正を適用する")
	session.maintenance = 0
	battle.maintenance = 0
	battle.result = "retreat"
	session._settle_battle()
	_expect(session.hp.sift == 9,"任意AI戦で減らなかったHPは探索側で変えない")
	var ordinary = session_script.new(config,7420)
	if ordinary.start_battle(["scout"],false):
		var target: Dictionary = ordinary.combat.enemies[0]
		_expect(target.required_ai_matchup.is_empty() and target.status_effect_factors.is_empty() and not target.has("status_chance_factor"),
			"通常の敵は任意AIの補正を持たない")
	else:
		_expect(false,"検証用の通常戦を開始する")

# REQ-081-S01, REQ-081-S02, REQ-081-S03, REQ-081-S04
func _test_ai_firmware() -> void:
	var data := _data()
	data.reliability.weapon = 100
	data.reliability.enemy = 100
	var quick := _fighter("quick",120,99,5,10)
	var named := _fighter("named",100,4,3,2,0,true)
	named.attack_attribute = "cyber"
	named.hp = 55
	named.enemy_turn = 0
	named.tactics = {"moves":["strike"],"extras":[],"effects":[],"chance":0,
		"firmware":{"name":"工程再配分","mode":"burst","attribute":"impact","below":50,"start":2,"every":3}}
	var combat = combat_script.new(data,[quick],[named],20)
	var initiative: Dictionary = combat.step()
	var first: Dictionary = combat.step()
	var second_ally: Dictionary = combat.step()
	var special: Dictionary = combat.step()
	_expect(initiative.team == "ally" and second_ally.team == "ally","速度が高い味方はAIの変化後も先に手番を取る")
	_expect(first.get("firmware_notice","") == "行動パターン変化" and first.get("firmware","").is_empty()
		and special.get("firmware","") == "burst" and special.attack_attribute == "impact" and special.hits == 2,
		"HPのしきい値を割った既存手番で切替を知らせ、その次の通常手番で異属性の連撃を使う")
	_expect(combat.offensive_glyphs(combat.enemies[0]).has("impact"),"異属性の攻撃を戦闘の属性アイコンでも示す")
	combat.enemies[0].hp = 1
	var finish: Dictionary = combat.step()
	_expect(finish.team == "ally" and finish.defeated and combat.step().is_empty() and combat.result == "win",
		"先手で倒せばAIの特殊行動は割り込まない")
	named.tactics.firmware = {"name":"封鎖壁","mode":"shield","start":2,"every":3}
	var optional = combat_script.new(data,[quick],[named],20)
	optional.step()
	var preview: Dictionary = optional.step()
	optional.step()
	var defense: Dictionary = optional.step()
	_expect(preview.get("firmware_notice","") == "固有行動を解析" and defense.kind == "guard"
		and defense.get("field_action","") == "封鎖壁","任意AIは次の固有手番を知らせ、既存の防御処理を使う")
	var loaded: Dictionary = tuning_script.read_campaign()
	_expect(loaded.get("error","").is_empty(),"本編の固有行動データを読み込める")
	if loaded.get("error","").is_empty():
		var cfg: Dictionary = loaded.data.campaign
		var all_sites: Array = cfg.sites + cfg.rematch_index.values() + cfg.exterior_bosses.values()
		_expect(all_sites.size() == 37 and all_sites.all(func(site): return not site.get("firmware",{}).is_empty())
			and cfg.has("guard_firmware"),"本編の必須・任意、再戦、守護AIと最初の警備AIに固有行動がある")
		var game = session_script.new(loaded.data,int(loaded.data.seed))
		var site: Dictionary = cfg.sites.filter(func(row): return int(row.stage) == 2)[0]
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if game.start_battle(site.group,false,site):
			_expect(game.combat.enemies[0].resistances == ["shock"] and game.combat.enemies[1].resistances.is_empty(),"生産配分AIの耐性は主敵だけに適用する")
		var ordinary = session_script.new(loaded.data,int(loaded.data.seed))
		if ordinary.start_battle(["ai"],false):
			_expect(ordinary.combat.enemies[0].resistances.is_empty(),"通常遭遇の同型機に専用戦の耐性を足さない")

# REQ-040-S02 / REQ-040-S03
func _test_action_effect() -> void:
	var config := _data()
	config.cyb_rules = {"status_base":0,"support_base":0,"effect_gain":100,"damage_gain":0.03,"heal_gain":0.06,"disadvantage_relief":0.05}
	var ally := _fighter("ally",100,10,40,0)
	ally.lines = [{"target":"enemy","action":"gear:1"}]
	ally.gear_attacks = {"gear:1":0}
	ally.weapon_profiles = {"gear:1":{"rate":100,"attribute":"cut","status":"virus"}}
	var enemy := _fighter("enemy",100,3,0,0,0,true)
	enemy.armor_attribute = "impact"
	var advantage := float(config.combat_modules.advantage)
	var disadvantage := float(config.combat_modules.disadvantage)
	for ability in [0,100]:
		var cyb_fraction := float(ability) / 100.0
		var damage_bonus := 1.0 + 0.03 * cyb_fraction
		var reduced_penalty := minf(1.0,disadvantage + 0.05 * cyb_fraction)
		ally.cyb = ability
		var battle = combat_script.new(config,[ally],[enemy],20)
		# 最初の抽選値を7に固定し、CYBが高い場合だけ付与されることを確認する。
		battle._rng.seed = 6
		var event: Dictionary = battle.step()
		_expect(event.success_percent == 100 and event.affinity == "不利"
			and event.damage == roundi(40 * reduced_penalty * damage_bonus)
			and event.get("status","") == ("" if ability == 0 else "virus"),
			"切断でもCYBは不利を緩和し、命中は変えずに追加効果の発動率を上げる")
		enemy.armor_attribute = "cyber"
		battle = combat_script.new(config,[ally],[enemy],20)
		event = battle.step()
		_expect(event.affinity == "有利" and event.damage == roundi(40 * advantage * damage_bonus),
			"有利倍率を維持し、CYBの威力補正だけを加える")
		enemy.armor_attribute = "impact"
	for ability in [0,100]:
		ally.cyb = ability
		ally.lines = [{"target":"enemy","action":"support:1"}]
		ally.support_actions = {"support:1":{"stat":"armor","amount":-3,"duration":2}}
		var battle = combat_script.new(config,[ally],[enemy],20)
		var support: Dictionary = battle.step()
		_expect(support.success_percent == ability and support.failed == (ability == 0)
			and int(support.get("amount",0)) == (0 if ability == 0 else -3),
			"補助の成否はCYBで変わるが効果量は変わらない")
		ally.lines = [{"target":"self","action":"heal"}]
		ally.hp = 80
		config.field_heal.power = 20
		var full = combat_script.new(config,[ally],[enemy],20).step()
		_expect(full.heal == 20 and full.spend == config.field_heal.cost,"回復は最大HPを超えない")
		ally.hp = 70
		var heal = combat_script.new(config,[ally],[enemy],20).step()
		_expect(heal.heal == (20 if ability == 0 else 21),"CYBは回復量にだけ小幅に効く")
		ally.hp = 100

# REQ-008-S04
func _test_relay_without_recruit() -> void:
	var game = _session()
	var relay := Vector2i(2,5)
	game.data.facilities["2,5"].recruit = ""
	var before: int = game.total_capacity()
	game.position = relay + Vector2i.LEFT
	var arrived: bool = game.move(Vector2i.RIGHT)
	_expect(arrived and game.owned_facilities.has(relay) and not game.connected_facilities.has(relay)
		and game.recruited == ["sift"] and game.recruitment_notice.is_empty() and game.total_capacity() == before,
		"加入設定のないノードでは確保だけを行う")
	_expect(game.connect_facility(relay) and game.register_base() and game.registered_base == relay,
		"加入のないノードも接続と帰還先登録が可能")

# REQ-010-S02
func _test_boss_party_size() -> void:
	var game = _session()
	var found := false
	for y in game.data.map.size():
		var x: int = game.data.map[y].find("A")
		if x >= 0:
			game.position = Vector2i(x,y)
			found = true
	if not found:
		_expect(false,"調整データに最終AIがいる")
		return
	game._secure_facility(game.data.facilities["6,1"])
	game.dismiss_recruitment()
	game.set_active("pulse",true)
	var before: int = game.maintenance
	var starts: bool = game.interact()
	_expect(game.active.size() == 2 and not starts and game.combat == null and game.maintenance == before
		and game.cycles == 0 and game.notice.contains("3体"),"最終AIは2体の稼働では交戦せず理由を示す")
	if starts:
		return
	game._secure_facility(game.data.facilities["2,5"])
	game.dismiss_recruitment()
	game.set_active("patch",true)
	_expect(game.interact() and game.combat != null and game.combat.allies.size() == 3 and game.cycles == 0,
		"3体ならレベルや周期による制限なしに交戦できる")

# REQ-007-S02
func _test_early_patrol() -> void:
	var config := _data()
	var total := 0
	for seed in range(250):
		var sample = session_script.new(config,seed)
		sample.move(Vector2i.RIGHT)
		if sample.combat == null or sample.combat.enemies[0].key != "patrol":
			continue
		total += 1
		var replay = session_script.new(config,seed)
		replay.move(Vector2i.RIGHT)
		_expect(sample.combat.enemies[0].get("formation_size") == _configured_enemy_size(config,"patrol") and sample.combat.get("opening_seconds") > 0
			and replay.combat.enemies[0].key == "patrol","序盤の強敵は大きく、猶予があり、再現できる")
		_settle(sample)
		_expect(sample.summary.result == "wipe","初期ユニットと初期装備では強敵に勝てない")
	_expect(total >= 8 and total <= 33,"序盤で強敵はまれすぎず、通常遭遇が主となる")

# REQ-044-S01
func _test_retreat() -> void:
	var game = _session()
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	game.data.retreat.base_percent = 100
	game.data.retreat.spd_percent_per_point = 0
	game.compute_held = 42
	game.recruited.append("pulse")
	game._init_character("pulse")
	game.active.append("pulse")
	game.move(Vector2i.RIGHT)
	var point: Vector2i = game.position
	var cost: int = game.energy_cost(int(game.data.recovery_cost))
	var heal: int = game.data.recovery_hp
	var max_hp: int = game.stats("sift").hp
	game.maintenance = 2 * cost + 2
	game.start_battle(["scout","runner"],true)
	game.combat.enemies[0].hp = 0
	game.combat.allies[0].hp = max_hp - 1
	game.combat.allies[1].hp = 0
	game.combat.maintenance -= 2
	var before_inventory: Array = game.inventory.duplicate(true)
	_expect(game.try_retreat() and game.combat == null and game.summary.result == "retreat","成功で戦闘を終了する")
	_expect(game.hp.sift == max_hp and game.hp.pulse == heal and game.maintenance == 0,
		"逃走成功後も戦闘後回復で負傷を治し、倒れた味方をエネルギーの範囲内で復活させる")
	_expect(game.summary.battle_spend == 2 and game.summary.after_spend == 2 * cost
		and game.summary.total_spend == 2 + 2 * cost and game.compute_held == 42 and game.cycles == 0
		and game.inventory == before_inventory and game.position == point and not game.completed,"回復費用だけを追加し、帰還は精算後まで待つ")
	_expect(game.summary.defeated == ["scout"] and game.loot.size() == 1 and game.summary.xp_awards.is_empty(),
		"撃破済みの敵の報酬を残し、勝利経験値は加えない")
	_expect(game.confirm_all_loot() and game.position == game.registered_base and game.cycles == 1
		and game.hp.pulse == game.stats("pulse").hp and game.maintenance == game.maintenance_limit(),
		"逃走後の回復で枯渇すると報酬確定後に一度だけ帰還し、戦闘不能から復活した味方も全快する")
	_test_retreat_failure()

# REQ-044-S02
func _test_retreat_failure() -> void:
	var game = _session()
	game.data.retreat.base_percent = 0
	game.start_battle(["runner"],false)
	var battle: Variant = game.combat
	battle.allies[0].speed = 0
	var energy: int = battle.maintenance
	_expect(battle.retreat_chance() == 0 and not game.try_retreat() and game.combat == battle
		and battle.history.is_empty() and battle.maintenance == energy and battle.retreat_failed and not battle.can_retreat(),
		"失敗は行動やエネルギーを消費せず同ラウンドの再試行を無効にする")
	battle.allies[0].speed = 4
	_expect(is_equal_approx(battle.retreat_chance(),4 * float(game.data.retreat.spd_percent_per_point)),"SPDは逃走率を小幅に補正する")
	battle.round_number += 1
	_expect(battle.can_retreat(),"次のラウンドで再試行できる")


func _guard_fixture(build: String, level := 1, three := true):
	var game = _session()
	for step in 2:
		game.move(Vector2i.RIGHT)
	if not game.confirm_all_loot():
		_expect(false,"最初のアーカイブを取得できる")
		return game
	if three:
		game.position = Vector2i(5,1)
		_expect(game.move(Vector2i.RIGHT) and game.dismiss_recruitment() and game.set_active("pulse",true),
			"観測ノードで加入したユニットを稼働させる")
		game.position = Vector2i(1,5)
		_expect(game.move(Vector2i.RIGHT) and game.dismiss_recruitment() and game.set_active("patch",true),
			"修復ノードで加入したユニットを稼働させる")
	if build == "trigger":
		game.position = Vector2i(4,5)
		_expect(game.move(Vector2i.RIGHT) and game.confirm_all_loot(),"近くのアーカイブで穿散銃 - 残華 -を取得できる")
	if not game.return_to_base():
		_expect(false,"警備機に向かう前に登録先で準備できる")
		return game
	if build == "force_attack":
		_expect(game.equip(_id(game,"force"),"sift")
			and game.set_line("pulse",0,"enemy","skill:surge"),
			"筋力コアの採用と攻撃の優先設定ができる")
	elif build == "trigger":
		_expect(game.equip(_id(game,"actions"),"sift") and game.set_trigger("sift",0,"ally_hp_cross_below","heal")
			and game.equip(_id(game,"scatter"),"pulse")
			and game.set_line("pulse",0,"low","heal")
			and game.set_line("pulse",1,"enemy",game.stats("pulse").gear_attacks.keys()[0])
			and game.set_line("patch",0,"low","skill:mend")
			and game.set_line("patch",1,"enemy","gear:%d" % _id(game,"cutter","patch")),
			"回復トリガーと医療ユニットの回復を設定できる")
	for unit in game.active:
		game._levels[unit] = level
		game.hp[unit] = game.stats(unit).hp
	for direction in [Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.RIGHT,Vector2i.RIGHT]:
		game.move(direction)
		_skip_loot(game)
	return game

# REQ-045-S02
func _test_guard_rechallenge() -> void:
	var lost = _guard_fixture("default",1,false)
	var opened: bool = lost.interact() and lost.combat != null
	_expect(opened,"警備機を調べて通常の戦闘を開始する")
	if opened:
		_settle(lost)
		lost.confirm_loot([])
		for direction in [Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.RIGHT,Vector2i.RIGHT]:
			lost.move(direction)
		_expect(lost.interact() and lost.combat != null,"負けた後に同じ警備機へ再挑戦できる")
	var won = _guard_fixture("force_attack")
	won.data.module_drops = {"one_percent":100,"two_percent":0}
	opened = won.interact() and won.combat != null
	_expect(opened,"別の編成でも警備機に挑める")
	if opened:
		_settle(won)
		_expect(won.summary.result == "win" and won.loot.size() == 1 and won.confirm_all_loot(),
			"警備機を撃破して通常の報酬を受け取る")
		_expect(not won.interact() and won.combat == null and won.move(Vector2i.RIGHT)
			and won.move(Vector2i.LEFT) and not won.interact() and won.combat == null,
			"勝利後は同じマスに戻っても再交戦しない")

# REQ-045-S03
func _test_guard_builds() -> void:
	const DRAWS := 48
	for entry in [["default",1,0,0],["default",2,0,0],["default",3,0,0],["default",4,1,DRAWS - 1],
		["default",5,36,DRAWS],["force_attack",1,36,DRAWS],["trigger",1,36,DRAWS]]:
		var game = _guard_fixture(entry[0],entry[1])
		_expect(game.active == ["sift","pulse","patch"] and game.active.all(func(unit): return game.stats(unit).level == entry[1]),
			"初期状態から加入させた3体を指定レベルで比較する")
		var wins := 0
		var trigger_wins := 0
		game.maintenance = game.maintenance_limit()
		for draw in DRAWS:
			game._combat_rng.seed = 7419000 + draw
			if not game.interact():
				continue
			var fight = game.combat
			for tick in 150:
				fight.step()
				if not fight.result.is_empty():
					break
			if fight.result == "win":
				wins += 1
				trigger_wins += int(int(fight.triggered.sift) > 0)
			game.combat = null
		_expect(wins >= entry[2] and wins <= entry[3],"警備機への3体編成の勝数: %s Lv.%d (%d/%d)" % [entry[0],entry[1],wins,DRAWS])
		if entry[0] == "trigger":
			_expect(trigger_wins > 0,"回復トリガーを実際に発動して勝てる")

# REQ-047-S01
# REQ-047-S02
# REQ-047-S03
func _test_module_fusion() -> void:
	var game = _session()
	if not game.has_method("fuse_module"):
		_expect(false,"接続済みノードの合成操作がある")
		return
	var parent := 1
	var action: String = combat_script.GEAR_PREFIX + "1"
	var protocol: Array = game.protocols["sift"].duplicate(true)
	var cost: Array = game.data.fusion.energy_costs
	var energy: int = game.maintenance
	var before: Dictionary = game.stats("sift")
	var other: int = game.grant("force")
	var adopted: int = game.grant("cutter","patch")
	var material: int = game.grant("cutter")
	var capacity := Capacity.total(game.module_usage())
	var home: Vector2i = game.position
	game.position = Vector2i(3,1)
	_expect(not game.fuse_module(parent,material),"未接続の場所では合成できない")
	game.position = home
	_expect(not game.fuse_module(parent,other) and not game.fuse_module(parent,adopted)
		and not game.fuse_module(parent,parent),"別種、採用中、親自身を素材にできない")
	game.maintenance = int(cost[0])-1
	_expect(not game.fuse_module(parent,material) and game.maintenance == int(cost[0])-1
		and game.cycles == 0 and game.position == home and game.inventory.any(func(i): return i.id == material),
		"エネルギー不足時は素材を失わず自動帰還しない")
	game.maintenance = energy
	_expect(game.fuse_module(parent,material),"同種の予備品を消費して合成できる")
	var after: Dictionary = game.stats("sift")
	var damage_gain: int = int(after.gear_attacks[action])-int(before.gear_attacks[action])
	_expect(damage_gain == int(game.data.fusion.power_step)
		and before.weapon_profiles[action] == after.weapon_profiles[action],"合成は攻撃を強化し、固有情報や命中は変えない")
	_expect(game.maintenance == energy-int(cost[0]) and Capacity.total(game.module_usage()) == capacity
		and not game.inventory.any(func(i): return i.id == material) and game.protocols["sift"] == protocol
		and game.action_name(action,true) == "攻撃：絶断刀 +1","費用と素材を消費し、容量と武器参照を維持する")
	for count in [2,3]:
		_expect(game.fuse_module(parent,game.grant("cutter"))
			and game.action_name(action,true).ends_with("+" + str(count)),"合成の回数を個体名の末尾に出す")
	var extra: int = game.grant("cutter")
	var remaining: int = game.maintenance
	_expect(not game.fuse_module(parent,extra) and remaining == energy-int(cost[0])-int(cost[1])-int(cost[2])
		and game.maintenance == remaining and game.inventory.any(func(i): return i.id == extra),"4回目は費用も素材も消費しない")

# REQ-047-S04
func _test_fusion_intake() -> void:
	var node := Vector2i(2,5)
	var archive := Vector2i(8,10)
	var route := [Vector2i.RIGHT,Vector2i.RIGHT,Vector2i.RIGHT,Vector2i.RIGHT,
		Vector2i.DOWN,Vector2i.DOWN,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.RIGHT,
		Vector2i.DOWN,Vector2i.DOWN]
	var results := []
	for fusions in [0,1,3]:
		var game = _session()
		game.position = node
		game.registered_base = node
		game.owned_facilities[node] = true
		game.connected_facilities = {node:true}
		game.emptied_chests[Vector2i(5,5)] = true
		game.cycles = int(game.data.compute.intake_cycles)-1
		game.compute_held = int(game.data.compute.initial_goal)-int(game.data.compute.chest_amount)
		game.data.compute.chest_drop_percent = 100
		for region in game.data.regions:
			region.patrol_chance = 0.0
		for i in fusions:
			_expect(game.fuse_module(1,game.grant("cutter")),"合成は出発前に最大3回実行できる")
		var energy: int = game.maintenance
		_expect(game.compute_cycles_left() == 1,"合成自体は取込までの残周期を変えない")
		for direction in route:
			if not game.move(direction):
				break
		var reached: bool = game.position == archive
		if reached:
			_expect(game.confirm_all_loot() and game.return_to_base(),"アーカイブを確定して帰還する")
		var invested: int = int(game.compute_intake.get("invested",-1))
		results.append([fusions,energy,reached,invested,game.compute_intake.get("lost",[]).size()])
		if fusions == 3:
			_expect(not reached and game.position == node and not game.return_alert.is_empty()
				and invested < game.compute_goal() and not game.compute_intake.lost.is_empty()
				and game.module_name(game.module_instance(1)).ends_with("+3"),"不足で通常帰還し予備品だけを失う")
		else:
			_expect(reached and invested == game.compute_goal() and game.compute_intake.lost.is_empty(),"合成が少なければ演算資源を回収して取込を達成する")
	print("合成と取込の比較: ",results)

func _test_fusion_module_effects() -> void:
	var game = _session()
	var skill_id: int = game.grant("patch_kit","sift")
	var baseline: int = int(game.data.skills.kit.power)
	_expect(game.fuse_module(skill_id,game.grant("patch_kit")),"確定発動の回復モジュールは回復性能を強化する")
	_expect(game.start_battle(["scout"],false),"強化したモジュールを持って交戦できる")
	var effect: Dictionary = game.combat._effect(game.combat.allies[0],"skill:kit")
	_expect(effect.power == baseline+int(game.data.fusion.power_step),"合成による回復の増分を実際の戦闘に渡す")
	var saturated = _session()
	saturated.data.reliability.weapon = 100
	saturated.data.combat_modules.weapon_rates.blade = 100
	_expect(saturated.fuse_module(1,saturated.grant("cutter"))
		and int(saturated.module_values(saturated.module_instance(1)).value) == int(saturated.data.items.cutter.value)+int(saturated.data.fusion.power_step),"命中100%の武器は効果が出ない強化を抽選しない")

# REQ-059-S01
# REQ-059-S02
# REQ-059-S03
func _test_modern_module_combat() -> void:
	var config := _data()
	# 発動そのものはCYBの試験で検証し、ここでは発動後の挙動を固定する。
	config.cyb_rules.status_base = 100
	config.cyb_rules.support_base = 100
	var ally := _fighter("ally",30,10,4,0)
	ally.lines = [{"target":"enemy","action":"gear:2"},{"target":"enemy","action":"gear:1"}]
	ally.gear_attacks = {"gear:1":4,"gear:2":20}
	ally.weapon_profiles = {
		"gear:1":{"rate":100,"attribute":"cut","reach":3,"hits":2,"status":"burn"},
		"gear:2":{"rate":100,"attribute":"impact","reach":1,"hits":1},
	}
	var enemy := _fighter("enemy",40,3,3,2,2,true)
	enemy.armor_attribute = "cyber"
	enemy.resistances = ["burn"]
	enemy.lines = [{"target":"self","action":"guard"}]
	var battle = combat_script.new(config,[ally],[enemy],20)
	# 敵への付与率に左右されず、付与された場合の範囲、回数と耐性を確認する。
	battle._rng.seed = 6
	var strike: Dictionary = battle.step()
	var advantage := float(config.combat_modules.advantage)
	# 1発ごとに丸め、2発の合計を検証する。
	_expect(strike.line == 2 and strike.damage == 2 * roundi((4 + 4 - 2) * advantage) and strike.get("hits",0) == 2
		and strike.get("status","") == "burn","範囲、回数、属性は固有情報から決まり、延焼は1回だけ付く")
	_expect(strike.get("attack_attribute","") == "cut" and strike.get("attack_effects",[]) == ["burn"],
		"攻撃ログに属性と攻撃の追加効果を保持する")
	var tick: Dictionary = battle.step()
	_expect(tick.kind == "status" and tick.damage == 2 and int(battle.enemies[0].statuses.get("burn",[]).size()) == 1,
		"耐性は有利ダメージを変えず延焼の効果量だけを半減する")
	ally.lines = [{"target":"self","action":"support:3"},{"target":"enemy","action":"gear:1"}]
	ally.support_actions = {"support:3":{"stat":"attack","amount":3,"duration":2}}
	battle = combat_script.new(config,[ally],[enemy],20)
	var boost: Dictionary = battle.step()
	_expect(boost.kind == "support" and boost.get("amount",0) == 3
		and not battle.allies[0].get("modifiers",{}).is_empty(),"サポートは個体の効果量で能力を一時的に変える")
	battle.allies[0].weapon_profiles["gear:1"].status = ""
	battle.step()
	var boosted: Dictionary = battle.step()
	_expect(boosted.round == 2 and boosted.line == 2 and boosted.damage == 2 * roundi((4 + 4 + 3 - 2 - 3) * advantage),"強化中だけATKを上げ、サポートの連打を避ける")
	battle.allies[0].lines[0].action = "guard"
	battle.allies[0].lines[0].target = "enemy"
	battle.step()
	var normal: Dictionary = battle.step()
	_expect(normal.round == 3 and normal.line == 2 and normal.damage == 2 * roundi((4 + 4 - 2 - 3) * advantage),"サポートは所定ラウンドで切れ、元の攻撃に戻る")


# REQ-059-S03
func _test_support_accuracy_tradeoff() -> void:
	var setup: Dictionary = tuning_script.read_campaign()
	var game = session_script.new(setup.data,7419)
	var base_atk: int = game.stats("sift").attack
	game.grant("force","sift")
	_expect(game.stats("sift").attack_hit_penalty == 4 and game.stats("sift").attack == base_atk+2
		and game.data.items.force.cost == 5,"増力芯の命中低下だけを4ptに半減する")
	game.grant("flux_core","sift")
	_expect(game.stats("sift").attack_hit_penalty == 10 and game.stats("sift").attack == base_atk+6
		and game.data.items.flux_core.cost == 7,"増力芯・喰の6ptを重ね、強化量と容量は変えない")
	game.grant("focus_lens","sift")
	var standard: int = game.grant("attack_uplink","sift")
	var hunger: int = game.grant("attack_uplink_hunger","sift")
	_expect(game.start_battle(["scout"],false),"増力モジュールを採用して交戦する")
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	var attack := {"effect":"attack","rate_key":"weapon","rate":90}
	var heal := {"effect":"heal","rate":90}
	_expect(battle._action_chance(actor,target,attack) == 88 and battle._action_chance(actor,actor,heal) == 90,
		"装備の命中補正は90+8-4-6で、回復には適用しない")
	var before: int = battle._stat(actor,"attack")
	for id in [standard,hunger]:
		battle._apply(actor,actor,battle._effect(actor,"support:%d" % id),{},true)
	_expect(battle._stat(actor,"attack") == before+8 and battle._action_chance(actor,target,attack) == 68,
		"増力符の別個体は攻撃量と命中ペナルティを重ねる")
	battle.round_number += 2
	_expect(battle._stat(actor,"attack") == before and battle._action_chance(actor,target,attack) == 88,
		"強化が切れると同時に対応する命中ペナルティも消える")

# REQ-059-S08
func _test_hunger_cleanse() -> void:
	var setup: Dictionary = tuning_script.read_campaign()
	var game = session_script.new(setup.data,7419)
	game.grant("purge_burn_hunger","sift")
	_expect(game.start_battle(["scout"],false),"喰の専用解除を採用して交戦する")
	var battle = game.combat
	var actor: Dictionary = battle.allies[0]
	actor.hp = int(actor.max_hp)-2
	actor.statuses = {"burn":[{"turns":3}],"shock":[{"turns":2}]}
	var effect: Dictionary = battle._effect(actor,"skill:purge_burn_hunger")
	var spot: String = battle.TRIGGER_STATUSES.find_key("burn")
	var other: String = battle.TRIGGER_STATUSES.find_key("shock")
	_expect("skill:purge_burn_hunger" in combat_script.trigger_actions_for(setup.data,actor.skills,spot)
		and "skill:purge_burn_hunger" not in combat_script.trigger_actions_for(setup.data,actor.skills,other),
		"喰でも対応する専用トリガーのまま")
	var event := {}
	battle._apply(actor,actor,effect,event,true)
	_expect(not actor.statuses.has("burn") and actor.statuses.has("shock")
		and int(actor.hp) == int(actor.max_hp) and int(event.heal) == 2,"対応状態だけ解除し、上限を超えずHPを回復する")

# REQ-059-S04 / REQ-059-S05
func _test_status_stacks() -> void:
	var data := _data()
	data.field_heal.power = 10
	var ally := _fighter("ally",100,20,3,0)
	var enemy := _fighter("enemy",100,10,3,0,0,true)
	ally.lines = [{"target":"self","action":"guard"}]
	enemy.lines = [{"target":"self","action":"guard"}]
	enemy.resistances = ["burn"]
	var battle = combat_script.new(data,[ally],[enemy],100)
	var a: Dictionary = battle.allies[0]
	var b: Dictionary = battle.enemies[0]
	battle._apply_status(a,b,"burn",0,{})
	var damages := []
	for round_index in 6:
		battle.step()
		if round_index == 1:
			battle._apply_status(a,b,"burn",0,{})
		damages.append(battle.step().get("damage",0))
		battle.step()
	_expect(damages == [5,10,10,10,10,5] and b.statuses.is_empty(),"延焼は加算され、付与ごとに耐性に関係なく5手番で切れる")
	battle = combat_script.new(data,[ally],[enemy],100)
	a = battle.allies[0]
	b = battle.enemies[0]
	battle._apply_status(b,a,"shock",0,{})
	battle._apply_status(b,a,"shock",0,{})
	battle._apply_status(a,b,"delay",0,{})
	var event := {}
	battle._apply(a,b,{"effect":"attack","rate":80,"power":1},event,true)
	_expect(event.get("success_percent") == 34 and battle._stat(b,"speed") == 7 and a.statuses.has("shock"),
		"感電の成功率低下は重なり、遅延はSPDと相手からの成功率に影響する")
	battle._apply_status(b,a,"virus",0,{})
	battle._apply_status(b,a,"virus",0,{})
	a.hp = 40
	event = {}
	battle._apply(a,a,battle._effect(a,"heal"),event,true)
	_expect(event.get("heal") == 2 and a.hp == 42,"感染の重複で戦闘中の被回復量が低下する")
	_expect(battle.has_method("_status_chance"),"感染の付与率補正を計算できる")
	if battle.has_method("_status_chance"):
		_expect(battle._status_chance(b,a,"burn") == 98 and battle._status_chance(b,a,"virus") == 78,
			"感染はほかの状態の付与率だけを上げる")
	a.hp = 0
	event = {}
	battle._apply(b,a,{"effect":"revive","rate":100,"power":10,"cost":0},event,true)
	_expect(event.get("heal") == 10 and a.statuses.is_empty(),"感染は蘇生を妨げず、蘇生後には残らない")

# REQ-083-S01
func _test_enemy_status_chance() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	config.cyb_rules.status_base = 78
	var rolls := {}
	var sample := RandomNumberGenerator.new()
	for picked in range(2000):
		sample.seed = picked
		rolls.get_or_add(sample.randi_range(1,100),picked)
	var cases := [
		{"site":{},"guard":false,"boss":false,"limit":39},
		{"site":{"kind":"relay","name":"必須AI"},"guard":false,"boss":false,"limit":20},
		{"site":{"kind":"optional","name":"任意AI"},"guard":false,"boss":false,"limit":20},
		{"site":{},"guard":true,"boss":false,"limit":20},
	]
	for setup: Dictionary in cases:
		var game = session_script.new(config,int(config.seed))
		if not _expect_battle_start(game,setup):
			continue
		var battle = game.combat
		var ally: Dictionary = battle.allies[0]
		var primary: Dictionary = battle.enemies[0]
		var escort: Dictionary = battle.enemies[1]
		ally.cyb = 0
		primary.cyb = 0
		for pair: Array in [[ally,primary,setup.limit],[ally,escort,39],[primary,ally,78]]:
			var attacker: Dictionary = pair[0]
			var defender: Dictionary = pair[1]
			var threshold: int = pair[2]
			for roll in [threshold,threshold+1]:
				defender.statuses.clear()
				defender.hp = 200
				battle._rng.seed = rolls[roll]
				var result := {}
				battle._apply(attacker,defender,{"effect":"attack","rate":100,"power":1,"status":"burn"},result,true)
				_expect(result.damage > 0 and result.success_percent == 100 and defender.statuses.has("burn") == (roll == threshold),
					"命中を下げず、対象の付与率%dと抽選%dの境界でのみ延焼を付ける" % [threshold,roll])
		var secondary_limit := 20 if setup.limit == 39 else 10
		for roll in [secondary_limit,secondary_limit+1]:
			primary.statuses.clear()
			primary.hp = 200
			battle._rng.seed = rolls[roll]
			battle._apply(ally,primary,{"effect":"attack","rate":100,"power":1,"field_effects":["shock"],"field_chance":40},{},true)
			_expect(primary.statuses.has("shock") == (roll == secondary_limit),
				"追加状態は固有の付与率上限を先に適用する: %d / %d" % [secondary_limit,roll])
		primary.statuses.clear()
		escort.statuses.clear()
		battle._apply_status(ally,escort,"burn",0,{})
		battle._apply_status(ally,escort,"burn",0,{})
		_expect(primary.statuses.get("burn",[]).size() == 1,"波及は新しい付与率で再抽選しない")

func _expect_battle_start(game,setup: Dictionary) -> bool:
	var started: bool = game.start_battle(["ai","runner"],setup.boss,setup.site,setup.guard)
	_expect(started,"付与率の検証用の戦闘を開始する")
	return started

# REQ-059-S09
func _test_status_spread() -> void:
	var config := _data()
	for inbound in [false,true]:
		var allies := [_fighter("a0",100,20,3,0),_fighter("a2",100,20,3,0,2),_fighter("a1",100,20,3,0,1)]
		var enemies := [_fighter("e0",100,10,3,0,0,true),_fighter("e2",100,10,3,0,2,true),_fighter("e1",100,10,3,0,1,true)]
		var battle = combat_script.new(config,allies,enemies,100)
		var actor: Dictionary = battle.enemies[1] if inbound else battle.allies[1]
		var team: Array = battle.allies if inbound else battle.enemies
		var target: Dictionary = team[0]
		var near: Dictionary = team[2]
		var far: Dictionary = team[1]
		battle._apply_status(actor,near,"burn",0,{},false)
		var initial := {}
		battle._apply_status(actor,target,"burn",0,initial)
		_expect(not initial.has("status_spreads"),"1層目の付与では波及しない")
		var second := {}
		battle._apply_status(actor,target,"burn",0,second)
		_expect(target.statuses.burn.size() == 2 and near.statuses.burn.size() == 2
			and not far.statuses.has("burn") and second.get("status_spreads",[]) == [{"target":near.name,"status":"延焼","blocked":false}],
			"両陣営の2層目は配列順ではなく近い生存者1体へ1層だけ波及し、受け手が2層になっても連鎖しない")
		var event := {"damage":7}
		battle._apply_status(actor,target,"burn",0,event)
		_expect(target.hp == 100 and near.hp == 100 and far.hp == 100 and event.damage == 7
			and target.statuses.burn.size() == 3 and near.statuses.burn.size() == 3 and far.statuses.burn.size() == 1
			and event.status_spreads == [{"target":far.name,"status":"延焼","blocked":false},
				{"target":near.name,"status":"延焼","blocked":false}],
			"両陣営とも3層目は別の生存者全員に各1層だけ付け、連鎖も即時ダメージも起こさない")
		_expect(battle._tick_damage(target).damage == 30,"延焼3層では手番開始時に最大HPの30%を消耗する")
		event = {}
		battle._apply_status(actor,target,"burn",0,event)
		_expect(event.is_empty() and target.statuses.burn.size() == 3,"4層目で付与を更新・再波及しない")
		target.statuses.burn[0].turns = 1
		battle._expire_status_turn(target)
		_expect(target.statuses.burn.size() == 2 and int(target.statuses.burn[0].turns) == 4,
			"3層目も個別に期限を持つ")
		near.resistances = ["virus"]
		battle._apply_status(actor,target,"virus",0,{})
		battle._apply_status(actor,target,"virus",0,{})
		event = {}
		battle._apply_status(actor,target,"virus",0,event)
		_expect(battle._status_total(target,"virus") == 80.0 and battle._status_total(target,"virus",true) == 20.0
			and near.statuses.virus.size() == 2 and float(near.statuses.virus[0].amount) == 20.0
			and far.statuses.virus.size() == 1 and float(far.statuses.virus[0].amount) == 40.0
			and event.heal_locks == [target.name] and event.status_spreads.size() == 2 and not event.status_spreads[0].blocked,
			"感染3層は波及と同時に回復を禁止する。通常耐性は波及の効果量を半減する")
		var heal := {"effect":"heal","cost":1,"power":20,"rate":100}
		target.hp = 50
		_expect(battle._cannot_act(target,target,"self","heal",heal) == "感染で回復不可",
			"主行動やトリガーの回復対象から感染3層を除外する")
		event = {}
		battle._apply(target,target,heal,event,true)
		_expect(target.hp == 50 and event.heal == 0,"回復処理で直接解決してもHPを1以上回復しない")
		battle._apply(target,target,{"effect":"cleanse","status":"burn","cost":0,"power":10,"rate":100,"restore_hp":true},{},true)
		_expect(target.hp == 50 and not target.statuses.has("burn"),"感染3層でも別の状態は解除できるが回復しない")
		battle._apply(target,target,{"effect":"cleanse","status":"virus","cost":0,"power":10,"rate":100,"restore_hp":true},{},true)
		_expect(target.hp == 60 and not target.statuses.has("virus"),"感染を解除する回復付きモジュールは解除後に回復する")
		near.modifiers["shield:shock"] = {"stat":"","expires":battle.round_number+1}
		battle._apply_status(actor,target,"shock",0,{})
		var shielded := {}
		battle._apply_status(actor,target,"shock",0,shielded)
		_expect(shielded.get("status_spreads",[]) == [{"target":near.name,"status":"感電","blocked":true}] and not far.statuses.has("shock"),
			"近いユニットが2層目の波及を遮断しても、ほかの対象へ回さない")
		event = {}
		battle._apply_status(actor,target,"shock",0,event)
		_expect(battle._status_total(target,"shock") == 84.0 and not near.statuses.has("shock") and far.statuses.shock.size() == 1
			and not event.status_spreads[0].blocked and event.status_spreads[1].blocked,
			"感電3層で成功率を84ポイント下げ、対応シールドは波及を阻止する")
		battle._apply_status(actor,near,"delay",0,{},false)
		battle._apply_status(actor,target,"delay",0,{})
		battle._apply_status(actor,target,"delay",0,{})
		event = {}
		battle._apply_status(actor,target,"delay",0,event)
		_expect(battle._status_total(target,"delay") == 70.0 and event.delay_locks == [target.name,near.name]
			and near.statuses.delay.size() == 3 and far.statuses.delay.size() == 1 and event.status_spreads.size() == 2,
			"波及先が遅延3層に達したら行動不能になるが、ほかの波及先の層を余分に増やさない")
		var remaining: int = battle.maintenance
		var can_act: Dictionary = battle._attempt(target)
		_expect(can_act.kind == "pass" and can_act.delay_pass and battle.maintenance == remaining,
			"遅延3層が通常行動をエネルギー消費なしでスキップする")
		if inbound:
			target.triggers = [{"condition":"ally_hp_cross_below","action":"heal"}]
			target.hp = 30
			battle._queue_hp_trigger(target,100)
			_expect(battle._next_trigger().is_empty(),"遅延3層で即時トリガーも発動しない")
		battle._apply(target,target,{"effect":"cleanse","status":"delay","cost":0,"rate":100},{},true)
		_expect(not battle._is_delay_locked(target) and battle._is_delay_locked(near), "遅延の解除はそのユニットの行動不能だけ解除する")
		battle.round_number += 1
		battle._start_round()
		_expect(not battle._attempt(near).get("delay_pass",false),"3層が期限内でも行動不能は次ラウンドに持ち越さない")
		near.hp = 0
		target.statuses.erase("shock")
		battle._apply_status(actor,target,"shock",0,{})
		battle._apply_status(actor,target,"shock",0,{})
		event = {}
		battle._apply_status(actor,target,"shock",0,event)
		_expect(far.statuses.shock.size() == 3 and event.status_spreads.size() == 1 and event.status_spreads[0].target == far.name,
			"戦闘不能者を除いた生存ユニットだけに波及する")

		near.hp = 100
		target.statuses.erase("burn")
		near.statuses.erase("burn")
		far.statuses.erase("burn")
		far.row = near.row
		battle._apply_status(actor,target,"burn",0,{})
		event = {}
		battle._apply_status(actor,target,"burn",0,event)
		_expect(event.get("status_spreads",[]) == [{"target":far.name,"status":"延焼","blocked":false}],
			"同距離の波及先は陣営内の固定順で一意に決める")

# REQ-012-S02 / REQ-012-S03 / REQ-012-S04 / REQ-012-S06
func _test_protocol_expansion() -> void:
	var config := _data()
	var game = session_script.new(config,7419)
	var initial: Array = game.collection_entries("protocols").filter(func(row): return row.collected)
	_expect(initial.size() == 3 and game.collection_entries("protocols").size() > 40,"最初は3条件、図鑑には全条件がある")
	var ally := _fighter("ally",100,10,40,0)
	ally.lines = [{"target":"enemy_hp_min","action":"gear:1"}]
	ally.gear_attacks = {"gear:1":1}
	ally.weapon_profiles = {"gear:1":{"rate":100,"reach":1}}
	var close := _fighter("near",70,1,0,0,0,true)
	var far := _fighter("far",10,1,0,0,2,true)
	var battle = combat_script.new(config,[ally],[close,far],20)
	var strike: Dictionary = battle.step()
	_expect(strike.target == "near" and strike.damage > 0,"射程外を除いた後で残りHP最小を選ぶ")

	ally.lines = [{"target":"low","action":"heal"},{"target":"self","action":"guard"}]
	ally.hp = 50
	battle = combat_script.new(config,[ally],[close],20)
	_expect(battle.step().kind == "guard","初期のHP条件はちょうど50%では成立しない")
	ally.lines[0].target = "low:60"
	_expect(combat_script.new(config,[ally],[close],20).step().kind == "heal","従来のしきい値も引き続き使える")
	ally.lines[0].target = "low:30"
	ally.hp = 30
	_expect(combat_script.new(config,[ally],[close],20).step().kind == "guard","HPが指定した30%と同じなら回復しない")
	ally.hp = 29
	_expect(combat_script.new(config,[ally],[close],20).step().kind == "heal","HPが指定した30%を下回ると回復する")
	ally.hp = 100
	ally.lines = [{"target":"enemy_virus_on","action":"gear:1"}]
	ally.weapon_profiles["gear:1"] = {"rate":100,"reach":3}
	battle = combat_script.new(config,[ally],[close,far],20)
	battle.enemies[1].statuses.virus = [{"turns":2,"amount":20}]
	_expect(battle.step().target == "far","感染の有無で対象を選ぶ")
	ally.lines[0].target = "weapon_weak"
	ally.weapon_profiles["gear:1"].attribute = "cut"
	close.armor_attribute = "cut"
	far.armor_attribute = "cyber"
	_expect(combat_script.new(config,[ally],[close,far],20).step().target == "far","選択武器に弱い対象は属性から選ぶ")
	for pair: Array in [["row",Vector2i(2,0),Vector2i(0,2)],["column",Vector2i(0,2),Vector2i(2,0)]]:
		ally.lines[0].target = "enemy_"+pair[0]
		ally.weapon_profiles["gear:1"].pattern = pair[0]
		close.formation_cell = Vector2i.ZERO
		far.formation_cell = pair[1]
		var third := _fighter("separate",90,1,0,0,0,true)
		third.formation_cell = pair[2]
		battle = combat_script.new(config,[ally],[close,far,third],20)
		strike = battle.step()
		_expect(int(strike.get("target_count",0)) == 2 and int(battle.enemies[0].hp) < 70
			and int(battle.enemies[1].hp) == 0 and int(battle.enemies[2].hp) == 90,"列の重なりを数え、1個体ごとに1回解決する")
	config.skills.wake = {"name":"再起動","effect":"revive","power":11,"cost":3}
	var down := _fighter("down",20,1,0,0)
	down.hp = 0
	ally.skills = ["wake"]
	ally.lines = [{"target":"ally_down","action":"skill:wake"}]
	battle = combat_script.new(config,[ally,down],[close],20)
	strike = battle.step()
	_expect(strike.kind == "revive" and strike.target == "down" and battle.allies[1].hp == 11 and battle.maintenance == 17,
		"戦闘不能の味方にだけ蘇生し、エネルギーを使う")
	var starter = _session()
	_expect(not starter.set_line("sift",0,"enemy_any","gear:1"),"未取得条件は設定できない")
	starter.data.protocol_basic_drop_percent = 100
	starter._protocol_battles = 5
	starter.start_battle(["scout"],false)
	starter.combat.enemies[0].hp = 0
	starter.step_battle()
	var decisions: Array = []
	decisions.resize(starter.loot.size())
	decisions.fill(false)
	_expect(starter.confirm_loot(decisions),"報酬のない勝利も精算する")
	_expect(starter.set_line("sift",0,"enemy_any","gear:1"),"勝利の抽選に当たると最初の追加条件が使える")
	starter.data.items.row_fixture = starter.data.items.cutter.duplicate(true)
	starter.data.items.row_fixture.weapon.pattern = "row"
	var row_id: int = starter.grant("row_fixture")
	_expect(row_id > 0 and not starter.protocol_target_visible("enemy_row"),
		"対応品を手に入れただけでは列の条件は開かない")
	starter._collected_protocols.enemy_row = true
	_expect(starter.protocol_action_for("sift","enemy_row","gear:1").is_empty(),
		"列の条件が解放済みでも対応品を未採用なら設定できない")
	starter.grant("row_fixture","sift")
	var row_action: String = starter.protocol_action_for("sift","enemy_row","gear:1")
	_expect(not row_action.is_empty() and starter.set_line("sift",0,"enemy_row",row_action)
		and not starter.set_line("sift",0,"enemy_column",row_action),"採用した列の向きに合う条件だけ使える")


# REQ-012-S05
func _test_protocol_preview_mode() -> void:
	var game = _session()
	var before: Array = game.collection_entries("protocols")
	game.developer.show_collections = true
	_expect(game.set_line("sift",0,"enemy_row","gear:1")
		and game.set_line("sift",0,"enemy_column","gear:1")
		and game.set_line("sift",0,"ally_down","gear:1")
		and game.collection_entries("protocols") == before,"管理者は未取得の列攻撃や蘇生を設定でき、取得数を変えない")
	game.start_battle(["scout"],false)
	_expect(game.combat.step().kind == "pass","対応モジュールは管理者でも必要")
	game.combat = null
	_expect(game.set_line("sift",0,"enemy_far","gear:1"),"管理者は未取得の通常条件も設定できる")
	game.developer.show_collections = false
	game.start_battle(["scout"],false)
	_expect(game.combat.step().kind == "pass" and game.protocols.sift[0].target == "enemy_far",
		"全件表示を止めると未取得の行を飛ばすが試験設定は残す")

# REQ-084-S01
func _test_hate_opening() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	var front := _fighter("front",100,3,4,2)
	front.formation_cell = Vector2i(1,2)
	var rear := _fighter("rear",100,2,4,2,1)
	rear.formation_cell = Vector2i(0,0)
	var support := _fighter("support",100,5,4,2,2)
	support.formation_cell = Vector2i(0,4)
	var foe := _fighter("ai",100,1,4,1,0,true)
	foe.named_ai = true
	foe.enemy_turn = 0
	foe.formation_cell = Vector2i(6,2)
	var setup = combat_script.new(config,[front,rear,support],[foe],20)
	if not setup.has_method("hate_percentages"):
		_expect(false,"開幕時に前衛と後衛のヘイトを配分する")
		return
	var shares: Dictionary = setup.hate_percentages()
	_expect(shares.front > shares.rear and absi(shares.rear-shares.support) <= 1 and shares.front+shares.rear+shares.support == 100,
		"前衛に開幕優先度、同じ状態の後衛は均等で合計100%")
	var front_picks := 0
	for seed in 240:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var battle = combat_script.new(config,[front,rear,support],[foe],20,{},rng)
		front_picks += int(battle._attempt(battle.enemies[0]).target == "front")
		battle.allies[0].hp = 90
		battle.allies[1].hp = 1
		battle.allies[2].hp = 100
		battle.enemies[0].tactics = {"moves":["pressure"],"effects":[],"chance":0}
		_expect(battle._attempt(battle.enemies[0]).target == "rear","AIの追い打ちは既存の低HP優先")
		battle.allies[0].hp = 0
		battle.allies[1].hp = 60
		_expect(battle.hate_percentages().front == 0,"戦闘不能で抽選から外れる")
	var sample := roundi(float(front_picks)*100.0/240.0)
	_expect(absi(sample-int(shares.front)) <= 10 and sample < 100,"専用AIの通常単体攻撃も表示確率で抽選する")
	var firmware = combat_script.new(config,[front,rear,support],[foe],20)
	firmware.enemies[0].tactics = {"moves":["strike"],"effects":[],"chance":0,
		"firmware":{"start":1,"every":1,"mode":"burst","name":"固有の多段"}}
	var old_rng: int = firmware._hate_rng.state
	_expect(firmware._attempt(firmware.enemies[0]).firmware == "burst" and firmware._hate_rng.state == old_rng,
		"固有行動は通常の対象条件を再利用してもヘイト抽選しない")


# REQ-084-S02
func _test_hate_modules() -> void:
	var config: Dictionary = tuning_script.read_campaign().data
	if not config.items.has("hate_beacon") or not config.items.has("hate_veil"):
		_expect(false,"誘導と隠蔽の符を用意する")
		return
	var front := _fighter("front",100,3,4,2)
	front.formation_cell = Vector2i(1,2)
	var rear := _fighter("rear",100,5,4,2,1)
	rear.formation_cell = Vector2i(0,0)
	var battle = combat_script.new(config,[front,rear],[_fighter("foe",100,1,4,1,0,true)],20)
	var a: Dictionary = battle.allies[0]
	var b: Dictionary = battle.allies[1]
	var before: Dictionary = battle.hate_percentages()
	battle._record_hate(b,{"kind":"attack","damage":6})
	var fired: Dictionary = battle.hate_percentages()
	battle._record_hate(b,{"kind":"heal","heal":6})
	_expect(fired.rear > before.rear and battle.hate_percentages().rear > fired.rear,"後衛で攻撃や回復をすればヘイトが上がる")
	var healing: Dictionary = battle.hate_percentages()
	battle._record_hate(b,{"kind":"attack","damage":0,"failed":true})
	_expect(healing == battle.hate_percentages(),"攻撃が外れたらヘイトを増やさない")
	var beacon: Dictionary = config.items.hate_beacon.support.duplicate()
	beacon.merge({"effect":"support","amount":config.items.hate_beacon.amount},true)
	_expect(battle._cannot_act(b,a,"ally","support:9",beacon).is_empty(),"誘導符は生存中の味方が対象")
	battle._apply(b,a,beacon,{},true)
	_expect(battle.hate_percentages().front > healing.front,"誘導符で前衛へヘイトを寄せる")
	var veil: Dictionary = config.items.hate_veil.support.duplicate()
	veil.merge({"effect":"support","amount":config.items.hate_veil.amount},true)
	_expect(battle._cannot_act(b,b,"self","support:10",veil).is_empty(),"隠蔽符は自分を含む生存中の味方が対象")
	var revealed: Dictionary = battle.hate_percentages()
	battle._apply(b,b,veil,{},true)
	_expect(battle.hate_percentages().rear < revealed.rear,"隠蔽符で後衛のヘイトを下げる")
	battle.round_number += int(veil.duration)
	battle._start_round()
	_expect(b.modifiers.is_empty() and a.modifiers.is_empty(),"符のヘイト補正は期限で解除する")
	# 速い支援役は、同じラウンドの敵の通常攻撃より先に符を使える。
	config.cyb_rules.support_base = 100
	rear.support_actions = {"support:10":{"stat":"hate","amount":config.items.hate_veil.amount,"duration":2}}
	rear.lines = [{"target":"self","action":"support:10"}]
	var ordered = combat_script.new(config,[front,rear],[_fighter("foe",100,4,4,1,0,true)],20)
	var opening: Dictionary = ordered.hate_percentages()
	var cover: Dictionary = ordered.step()
	var strike: Dictionary = ordered.step()
	_expect(cover.kind == "support" and cover.actor_key == "rear" and not cover.failed and strike.actor_key == "foe"
		and ordered.hate_percentages().rear < opening.rear,"SPDの高い支援役の補正を、初撃の抽選より先に反映する")
