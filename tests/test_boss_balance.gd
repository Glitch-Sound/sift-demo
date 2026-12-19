extends SceneTree
## 各レベルで満HP・同シードの対策編成と初期武器寄りの編成を比較する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Campaign := preload("res://game/campaign.gd")
const TRIALS := 120
const START_ENERGY := 120
const MEMBERS := ["sift","patch","pulse"]
const FRONTLINE_ARMOR := {1:"reinforced_mesh",2:"armor_cut_hunger_shock",3:"armor_impact_hunger_burn",5:"armor_cut_hunger_shock"}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var setup := Tuning.read_campaign()
	if not setup.get("error","").is_empty():
		push_error(setup.error)
		quit(1)
		return
	var config: Dictionary = setup.data
	if OS.get_cmdline_user_args().has("--endurance-only"):
		quit(int(_check_optional_ai(config) > 0))
		return
	var sites: Array = config.campaign.sites.filter(func(site): return int(site.stage) > 0)
	var failures := 0
	var scan := OS.get_cmdline_user_args().has("--scan")
	for index in sites.size():
		var site: Dictionary = sites[index]
		var levels: Array = ([[5,6,7,8,9,10],[14,15,16,17,18,19,20],[24,25,26,27,28,29,30],[30,31,32,33,34,35,36,37,38],[35,36,37,38,39,40,41,42,43,44,45,46,47,50]] if scan else [[8,9,10],[18,19,20],[28,29,30],[30,32,35,36],[38,40,45,50]])[index]
		var matches := {}
		var mismatches := {}
		for level in levels:
			matches[level] = _wins(config,site,level,true)
			mismatches[level] = _wins(config,site,level,false)
		if index < 3:
			var cap := (index+1)*10
			var stacked := _wins(config,site,cap,false,true)
			print(JSON.stringify({"boss":site.name,"firepower_only":stacked}))
			if int(matches[cap-2]) > TRIALS / 10 or int(matches[cap-1]) > TRIALS / 10 \
					or int(matches[cap]) < TRIALS / 2 or int(mismatches[cap]) > TRIALS / 10 or stacked > TRIALS / 10:
				push_error("第%dブロックは上限かつ対策編成に攻略の勝機を置く" % (index+1))
				failures += 1
		elif index == 3:
			if int(matches[30]) >= TRIALS / 2 or int(matches[32]) < TRIALS / 2 or int(mismatches[36]) < TRIALS / 2:
				push_error("文明維持AIは対策ありLv32付近、なしLv36付近が目安")
				failures += 1
		elif index == 4:
			if int(matches[38]) >= TRIALS / 2 or int(matches[40]) < TRIALS / 2 or int(mismatches[50]) > TRIALS / 5:
				push_error("最終戦は対策ありLv40で勝機があり、初期武器寄りではLv50でも厳しい")
				failures += 1
		print(JSON.stringify({"boss":site.name,"fit":matches,"poor":mismatches}))
	var guard := [_guard_wins(config,1,false),_guard_wins(config,3,false),_guard_wins(config,4,false),_guard_wins(config,1,true)]
	if guard[0] > TRIALS / 5 or guard[1] >= TRIALS / 2 or guard[2] < TRIALS / 4 or guard[3] < TRIALS / 2:
		push_error("本編の高出力警備AIは初期武器寄りLv4、攻撃調整ありLv1が目安")
		failures += 1
	print(JSON.stringify({"boss":"高出力警備AI","initial_lv1":guard[0],"initial_lv3":guard[1],"initial_lv4":guard[2],"fit_lv1":guard[3]}))
	failures += _check_optional_ai(config)
	print("編成別ボス検証: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

# REQ-048-S04
func _check_optional_ai(config: Dictionary) -> int:
	var failures := 0
	var mixed_wins := {}
	for site: Dictionary in config.campaign.sites:
		if site.kind != "optional" or Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1]))) != 1:
			continue
		var results := {}
		_wins(config,site,6,true,false,results)
		print(JSON.stringify({"optional":site.name,"level":6,"outcomes":results}))
		if int(results.median_rounds) < 3 or int(results.wins) < TRIALS / 2 or int(results.clean) > TRIALS / 3 or int(results.before_enemy_turn) > TRIALS / 10:
			push_error("居住ブロックの任意AIはLv6の対策で攻略でき、先制だけでは終わらない: " + str(site.name))
			failures += 1
		var avg_five := _wins(config,site,5,true,false,{},true)
		var avg_six := _wins(config,site,6,true,false,{},true)
		mixed_wins[site.name] = avg_six
		print(JSON.stringify({"optional":site.name,"mixed_avg5":avg_five,"mixed_avg6":avg_six}))
		if avg_five >= TRIALS / 2:
			push_error("居住ブロックでは平均Lv5の対策編成でも任意AIの勝利が多数派にならない: " + str(site.name))
			failures += 1
		if site.name == "住民排除AI":
			var unprepared := {}
			_wins(config,site,6,false,false,unprepared)
			print(JSON.stringify({"optional":site.name,"level":6,"unprepared":unprepared}))
			if int(results.wins) < 2 * TRIALS / 3 or int(unprepared.wins) > 3 * TRIALS / 4:
				push_error("住民排除AIではLv6の対策編成が初期武器寄りより有利になる")
				failures += 1
	var entry := int(mixed_wins.get("生活電力監視AI",0))
	if entry < TRIALS / 2 or mixed_wins.values().any(func(wins): return int(wins) > entry):
		push_error("生活電力監視AIは平均Lv6の対策混成が攻略を始める際の目安となる")
		failures += 1
	return failures

# REQ-051-S02
func _wins(config: Dictionary, site: Dictionary, level: int, matched: bool, stacked := false, optional := {}, mixed_levels := false) -> int:
	var wins := 0
	var clean := 0
	var before_enemy_turn := 0
	var rounds: Array[int] = []
	var opening_optional: bool = site.kind == "optional"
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
			game._levels[member] = level + (1-index if mixed_levels else 0)
			var weapons := ["coil","cutter","phase_lance"] if int(site.stage) == 1 or opening_optional else ["phase_lance","coil","phase_lance"]
			if int(site.stage) == 3:
				weapons[2] = "coil"
			# 生産配分AIには衝撃を合わせ、味方の対電脳防具も見直す。
			if int(site.stage) == 2 and index == 0:
				weapons[0] = "striker_6"
			var weapon := game.grant(weapons[index] if matched else "cutter",member)
			var second := "reinforced_mesh" if matched else ("clock" if int(site.stage) == 5 and member == "sift" else "mesh")
			if matched and index == 2:
				# 命中が重要な後衛だけ照準を補い、前衛は防具を維持する。
				second = "focus_lens" if int(site.stage) == 1 or opening_optional else "focus_core"
			if matched and ((index == 1 and int(site.stage) == 2) or (index == 0 and int(site.stage) == 5)):
				second = "armor_cut_hunger_shock"
			game.grant(second,member)
			if matched and int(site.stage) == 5 and member == "sift":
				game.grant("force",member)
			if stacked and index != 1:
				for _chip in range(3):
					game.grant("force" if int(site.stage) == 1 or opening_optional else "flux_core",member)
			if matched and index != 1 and (index != 0 or int(site.stage) not in [1,5]):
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
		if matched and not opening_optional:
			_fit_frontline(game,int(site.stage))
		# 所持容量を越えた架空の編成やエネルギーを使わない。
		var budget := game.budget_minimum()
		budget.maintenance += game.total_capacity() - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not game.apply_capacity_plan(budget):
			push_error("ボス検証編成の予算が成立しない")
			return -1
		game.maintenance = mini(START_ENERGY,game.maintenance_limit())
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if not game.start_battle(site.group,int(site.stage) == 5,site):
			continue
		var battle := game.combat
		var victory := _victory(battle)
		wins += int(victory)
		if opening_optional and victory:
			rounds.append(battle.round_number)
			clean += int(MEMBERS.all(func(member): return int(battle.metrics[member].taken) == 0))
			before_enemy_turn += int(not battle.history.any(func(event): return event.get("team") == "enemy"))
	if opening_optional:
		rounds.sort()
		optional.merge({"wins":wins,"clean":clean,"before_enemy_turn":before_enemy_turn,"median_rounds":0 if rounds.is_empty() else rounds[rounds.size()/2]},true)
	return wins

## 防御を前衛に寄せ、後衛に武器と最低限の対属性防具を割り当てる。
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
		var veil := game.grant("hate_veil","sift")
		game.grant("clock_hunger","sift")
		game._collected_protocols["ally_armor_min"] = true
		game.protocols.sift.push_front({"target":"ally_armor_min","action":"support:%d" % veil})

# REQ-045-S03 : 本編設定でも初期メンバーと取得可能な初期モジュールを使う。
func _guard_wins(config: Dictionary, level: int, fitted: bool) -> int:
	var wins := 0
	for trial in TRIALS:
		var game := Session.new(config,7419+trial)
		for member in ["pulse","patch"]:
			game.recruited.append(member)
			if member == "patch":
				game.grant("cutter",member)
			game._init_character(member)
			game.active.append(member)
		for member in game.active:
			game._levels[member] = level
			game.hp[member] = int(game.stats(member).hp)
		if fitted:
			game.grant("force","sift")
			game.protocols.pulse = [{"target":"enemy","action":"skill:surge"}]
		game.position = Vector2i(4,3)
		if game.interact():
			wins += int(_victory(game.combat))
	return wins

func _victory(battle: Variant) -> bool:
	for _step in 2400:
		if not battle.result.is_empty():
			break
		battle.step()
	return battle.result == "win"
