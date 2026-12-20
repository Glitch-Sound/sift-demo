extends SceneTree
## 公開版データから同一条件のAI勝率ヒートマップを測る。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Campaign := preload("res://game/campaign.gd")
const TRIALS := 120
const STATUS_EFFECTS := ["none","burn","shock","virus","delay"]
const OPTIONAL_ATTRIBUTES := {"cut":{"favored":"impact","neutral":"cut","poor":"cyber"},"impact":{"favored":"bullet","neutral":"impact","poor":"cut"},"bullet":{"favored":"cyber","neutral":"bullet","poor":"impact"},"cyber":{"favored":"cut","neutral":"cyber","poor":"bullet"}}
const START_ENERGY := 120
const MEMBERS := ["sift","patch","pulse"]
const FRONTLINE_ARMOR := {1:"reinforced_mesh",2:"armor_cut_hunger_shock",3:"armor_impact_hunger_burn",5:"armor_cut_hunger_shock"}

var heat_levels: Array = []
var heat_activity: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var list_only := args.size() == 1 and args[0] == "--list"
	var endpoints_only := args.size() == 5 and args[4] == "--endpoints"
	if not list_only and ((args.size() != 4 and not endpoints_only) or args[0] not in ["optional","required"] or not args[1].is_valid_int() \
		or args[2] not in ["cap","fixed"] or args[3] not in ["poor","neutral","favored"]):
		push_error("用法: <optional|required> <index|stage> <cap|fixed> <poor|neutral|favored> [--endpoints]")
		quit(2)
		return
	var setup := Tuning.read_campaign()
	if not setup.get("error","").is_empty():
		push_error(setup.error)
		quit(1)
		return
	if list_only:
		_list_sites(setup.data)
		quit(0)
		return
	_heat(setup.data,args)

func _list_sites(config: Dictionary) -> void:
	var rows := []
	var optional_id := 0
	for site: Dictionary in config.campaign.sites:
		if site.kind != "optional" and int(site.stage) <= 0:
			continue
		var optional: bool = site.kind == "optional"
		var block := Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1])))
		rows.append({"kind":"optional" if optional else "required","id":optional_id if optional else int(site.stage),
			"block":block,"name":site.name})
		optional_id += int(optional)
	print(JSON.stringify(rows))

func _optional_outcomes(config: Dictionary, site: Dictionary, affinity: String, status: String) -> Dictionary:
	# 不利側も同等の武器、ステータス強化、回復を使い、初期装備との比較にしない。
	var gear_by_armor := {
		"bullet":[["intruder_7","intruder_2"],["striker_9","striker_4"],"armor_cyber_light","armor_impact_light"],
		"impact":[["projector_7","projector_2"],["blade_9","blade_4"],"armor_cut_light","armor_bullet_light"],
		"cut":[["striker_7","striker_2"],["intruder_9","intruder_4"],"armor_impact_light","armor_cyber_light"],
		"cyber":[["blade_7","blade_2"],["projector_9","projector_4"],"armor_impact_light","armor_cut_light"],
	}
	var armor: String = config.enemies[site.group[0]].armor_attribute
	if not gear_by_armor.has(armor):
		push_error("未対応の任意AIの装甲属性: "+armor)
		return {"wins":-1}
	var gear: Array = gear_by_armor[armor]
	config = config.duplicate(true)
	var weapons: Array = gear[0].duplicate()
	var attribute: String = OPTIONAL_ATTRIBUTES[config.enemies[site.group[0]].armor_attribute][affinity]
	for index in 2:
		var key := "optional_probe_%d" % index
		config.items[key] = config.items[weapons[index]].duplicate(true)
		config.items[key].weapon.attribute = attribute
		config.items[key].effect = "" if index != 0 or status == "none" else status
		weapons[index] = key
	var rounds: Array[int] = []
	var first_hit_ko := 0
	var before_primary_turn := 0
	var clean := 0
	for trial in TRIALS:
		var game := Session.new(config,7419+trial)
		game.inventory.clear()
		for member in ["patch","pulse"]:
			game.recruited.append(member)
			game._init_character(member)
		game.active.assign(MEMBERS)
		game._ally_layout = {"sift":Vector2i(0,2),"patch":Vector2i(1,0),"pulse":Vector2i(0,4)}
		for index in MEMBERS.size():
			var member: String = MEMBERS[index]
			game._levels[member] = heat_levels[index]
			var weapon := game.grant(weapons[0 if index == 0 else 1],member)
			game.protocols[member] = [{"target":"enemy","action":"gear:%d" % weapon}]
			if index == 1:
				game.grant(gear[2],member)
				game.grant("repair_cache",member)
				game.protocols[member].push_front({"target":"low:65","action":"skill:restore"})
			else:
				game.grant("force",member)
				game.grant("focus_lens",member)
			if index == 0:
				game.grant("actions",member)
				game.triggers[member] = [{"condition":"ally_hp_cross_below","action":"heal"}]
			game.hp[member] = int(game.stats(member).hp)
		_configure_tactics(game,site)
		var budget := game.budget_minimum()
		budget.maintenance += game.total_capacity() - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not game.apply_capacity_plan(budget):
			push_error("任意AI検証編成の予算が成立しない")
			return {"wins":-1}
		game.maintenance = mini(START_ENERGY,game.maintenance_limit())
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if not game.start_battle(site.group,false,site):
			push_error("任意AI検証で戦闘を開始できない")
			return {"wins":-1}
		var battle := game.combat
		var primary: Dictionary = battle.enemies[0]
		var seen_hit := false
		var defeat_round := 0
		for _step in 2400:
			if not battle.result.is_empty():
				break
			var before: int = primary.hp
			var event := battle.step()
			if not heat_levels.is_empty():
				_observe(event)
			if primary.hp < before and not seen_hit:
				first_hit_ko += int(primary.hp == 0)
				seen_hit = true
			if before > 0 and primary.hp == 0:
				defeat_round = battle.round_number
		if battle.result == "win":
			rounds.append(defeat_round)
			clean += int(MEMBERS.all(func(member): return int(battle.metrics[member].taken) == 0))
			before_primary_turn += int(primary.enemy_turn == 0)
	rounds.sort()
	return {"wins":rounds.size(),"clean":clean,"first_hit_ko":first_hit_ko,
		"before_primary_turn":before_primary_turn,"median_primary_round":0 if rounds.is_empty() else rounds[rounds.size()/2]}

func _measure_required(config: Dictionary, site: Dictionary, affinity: String, status: String) -> Dictionary:
	var stage := int(site.stage)
	var weapons := ["striker_7","cutter","phase_lance"] if stage == 1 else ["striker_7","coil","phase_lance"]
	if stage == 3:
		weapons[2] = "coil"
	elif stage == 4:
		weapons[2] = "striker_7"
	elif stage == 5:
		weapons[0] = "phase_lance"
	if not affinity.is_empty():
		# 同じ威力・命中・容量を使い、属性と攻撃役の武器の追加効果だけを比較する。
		config = config.duplicate(true)
		var by_armor := OPTIONAL_ATTRIBUTES
		var armor: String = config.enemies[site.group[0]].armor_attribute
		if not by_armor.has(armor):
			push_error("未対応の必須AIの装甲属性: "+armor)
			return {"wins":-1}
		for index in MEMBERS.size():
			var key := "comparison_weapon_%d" % index
			config.items[key] = config.items[weapons[index]].duplicate(true)
			config.items[key].weapon.attribute = by_armor[armor][affinity]
			config.items[key].effect = status if index == 0 and status != "none" else ""
			weapons[index] = key
	var wins := 0
	var rounds: Array[int] = []
	for trial in TRIALS:
		var game := Session.new(config,7419+trial)
		game.campaign_stage = maxi(int(site.stage)-1,0)
		game.inventory.clear()
		for member in ["patch","pulse"]:
			game.recruited.append(member)
			game._init_character(member)
		game.active.assign(MEMBERS)
		for index in MEMBERS.size():
			var member: String = MEMBERS[index]
			game._levels[member] = heat_levels[index]
			var weapon := game.grant(weapons[index],member)
			var second := "reinforced_mesh"
			if index == 2:
				# 命中が重要な後衛だけ照準を補い、前衛は防具を維持する。
				second = "focus_lens" if int(site.stage) == 1 else "focus_core"
			if (index == 1 and int(site.stage) == 2) or (index == 0 and int(site.stage) == 5):
				second = "armor_cut_hunger_shock"
			game.grant(second,member)
			if int(site.stage) == 4 and member == "patch":
				game.grant("armor_cyber_heavy",member)
			if int(site.stage) == 5 and member == "sift":
				game.grant("force",member)
			if index != 1 and (index != 0 or int(site.stage) not in [1,5]):
				game.grant("force" if int(site.stage) == 1 else "flux_core",member)
			if member == "patch":
				game.grant("repair_cache","patch")
			if member == "sift":
				game.grant("actions","sift")
				game.triggers.sift = [{"condition":"ally_hp_cross_below","action":"heal"}]
			game.protocols[member] = [{"target":"enemy","action":"gear:%d" % weapon}]
			if member == "patch":
				game.protocols[member].push_front({"target":"low","action":"skill:restore"})
			game.hp[member] = int(game.stats(member).hp)
		_fit_frontline(game,int(site.stage))
		_configure_tactics(game,site)
		var budget := game.budget_minimum()
		budget.maintenance += game.total_capacity() - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not game.apply_capacity_plan(budget):
			push_error("ボス検証編成の予算が成立しない")
			return {"wins":-1,"median_rounds":0}
		game.maintenance = mini(START_ENERGY,game.maintenance_limit())
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if not game.start_battle(site.group,int(site.stage) == 5,site):
			push_error("必須AI検証で戦闘を開始できない")
			return {"wins":-1}
		var battle := game.combat
		for _step in 2400:
			if not battle.result.is_empty():
				break
			_observe(battle.step())
		var victory := battle.result == "win"
		wins += int(victory)
		if victory:
			rounds.append(battle.round_number)
	rounds.sort()
	return {"wins":wins,"median_rounds":rounds[rounds.size()/2] if not rounds.is_empty() else 0}

func _fit_frontline(game: Session, stage: int) -> void:
	game._ally_layout = {"sift":Vector2i(0,2),"patch":Vector2i(1,0),"pulse":Vector2i(0,4)}
	if FRONTLINE_ARMOR.has(stage):
		game.grant(FRONTLINE_ARMOR[stage],"patch")
	game.grant("cells_hunger","patch")
	game.hp.patch = int(game.stats("patch").hp)
	game.grant("armor_impact_light" if stage in [1,3,5] else "armor_cut_shock","pulse")
	if stage == 1:
		game.grant("clock_hunger","patch")
		game.protocols.patch[0].target = "low:70"
	elif stage == 4:
		# 支援役が後衛の低DEFユニットを隠蔽し、残りの手番で攻撃する。
		game.grant("clock_hunger","patch")
		game.protocols.patch[0].target = "low:80"

func _configure_tactics(game: Session, site: Dictionary) -> void:
	var tank_weapon: String = game.protocols.sift.back().action
	var weapon: String = game.protocols.pulse.back().action
	var patch_weapon: String = game.protocols.patch.back().action
	game._ally_layout = {"sift":Vector2i(1,2),"patch":Vector2i(0,0),"pulse":Vector2i(0,4)}
	for item: Dictionary in game.inventory:
		if item.owner == "patch" and (game.module_values(item).get("stat","") == "armor" or item.key == "cells_hunger"):
			item.owner = "sift"
		elif item.owner == "sift" and item.key == "actions":
			item.owner = "patch"
	game._collected_protocols["weapon_weak"] = true
	game.protocols.sift = [{"target":"enemy","action":tank_weapon}]
	game.protocols.pulse = [
		{"target":"weapon_weak","action":weapon},
		{"target":"enemy","action":"skill:surge"},
	]
	assert(game.stats("pulse").skills.has("surge"),"BURSTの固有スキル")
	assert(game.stats("patch").skills.has("mend") and game.stats("patch").skills.has("restore"),"TRIAGEの回復スキル")
	game.protocols.patch = [
		{"target":"low:60","action":"skill:restore"},
		{"target":"low:60","action":"skill:mend"},
		{"target":"enemy","action":patch_weapon},
	]
	game.triggers.sift.clear()
	game.triggers.patch = [{"condition":"ally_hp_cross_below:50","action":"heal"}]
	if site.kind == "final":
		for member: String in MEMBERS:
			game.unlocked_capstones[member] = true
	for i in MEMBERS.size():
		var member: String = MEMBERS[i]
		game.hp[member] = int(game.stats(member).hp)
		assert(game.protocols[member].size() <= game.stats(member).slots)
		assert(game.triggers[member].size() <= game.stats(member).triggers)
		assert(not game.level_passive(member).is_empty() if int(heat_levels[i]) >= 20 else game.level_passive(member).is_empty())

func _observe(event: Dictionary) -> void:
	if event.get("team") != "ally":
		return
	var action := str(event.get("action",""))
	if action == "skill:surge":
		heat_activity.surge += 1
	if event.get("kind") == "heal":
		heat_activity.heal += 1
	if event.get("source") == "trigger":
		heat_activity.triggers += 1

func _heat(config: Dictionary, args: PackedStringArray) -> void:
	var optional := args[0] == "optional"
	var id := int(args[1])
	var sites: Array = config.campaign.sites.filter(func(site): return site.kind == "optional" if optional else int(site.stage) == id)
	if sites.is_empty() or (optional and (id < 0 or id >= sites.size())):
		push_error("指定されたAIは存在しない")
		quit(1)
		return
	var site: Dictionary = sites[id] if optional else sites.front()
	var block := Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1])))
	var cap := 10 if args[2] == "fixed" else int(config.campaign.blocks[block-1].level_cap)
	var levels := [[cap-5,cap-5,cap-5],[cap-3,cap-3,cap-2],[cap-2,cap-2,cap-3],[cap,cap,cap]]
	if args.size() == 5:
		levels = [levels.front(),levels.back()]
	var affinity: String = args[3]
	var output := {}
	var activity := {}
	for status: String in STATUS_EFFECTS:
		var wins := []
		heat_activity = {"heal":0,"triggers":0,"surge":0}
		for party: Array in levels:
			heat_levels = party
			var result := _optional_outcomes(config,site,affinity,status) if optional else _measure_required(config,site,affinity,status)
			if result.wins < 0 or result.wins > TRIALS:
				quit(1)
				return
			wins.append(result.wins)
		output[status] = wins
		activity[status] = heat_activity.duplicate()
	print(JSON.stringify({"kind":args[0],"id":id,"block":block,"cap":cap,"name":site.name,"builds":output,"activity":activity}))
	quit(0)
