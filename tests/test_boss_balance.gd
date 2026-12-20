extends SceneTree
## 同じシードで、必須AIに対するレベル・属性・行動設定の差を比較する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Campaign := preload("res://game/campaign.gd")
const TRIALS := 120
const STATUS_EFFECTS := ["none","burn","shock","virus","delay"]
const OPTIONAL_ATTRIBUTES := {"cut":{"favored":"impact","neutral":"cut","poor":"cyber"},"impact":{"favored":"bullet","neutral":"impact","poor":"cut"},"bullet":{"favored":"cyber","neutral":"bullet","poor":"impact"},"cyber":{"favored":"cut","neutral":"cyber","poor":"bullet"}}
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
	var args := OS.get_cmdline_user_args()
	if args.has("--matrix"):
		_run_matrix(config,args)
		return
	if args.has("--optional-matrix"):
		_run_optional_matrix(config,args)
		return
	if args.has("--endurance-only"):
		quit(int(_check_optional_ai(config) > 0))
		return
	var sites: Array = config.campaign.sites.filter(func(site): return int(site.stage) > 0)
	var failures := 0
	for site: Dictionary in sites:
		if args.has("--stage") and int(site.stage) != int(args[args.find("--stage")+1]):
			continue
		var stage := int(site.stage)
		var cap := stage*10 if stage < 4 else 50
		var lower: int = [7,17,27,32,38][stage-1]
		var early := _measure_required(config,site,lower,"fit")
		var high := _measure_required(config,site,cap,"fit")
		var poor := _measure_required(config,site,cap,"bad_matchup_boosted")
		var boosted := _measure_required(config,site,cap,"fit_boosted")
		var loose := _measure_required(config,site,lower,"same_gear_bad_rules")
		var level_delta := absi(int(high.wins)-int(early.wins))
		var action_delta := int(early.wins)-int(loose.wins)
		var equipment_delta := int(high.wins)-int(poor.wins)
		var base := int(_measure_required(config,site,cap,"fit","favored","none").wins)
		var neutral := int(_measure_required(config,site,cap,"fit","neutral","none").wins)
		var effects: Array = STATUS_EFFECTS.slice(1) if stage in [1,4] else [STATUS_EFFECTS[stage-1]]
		var status_wins := {}
		for effect in effects:
			status_wins[effect] = int(_measure_required(config,site,cap,"fit","favored",effect).wins)
		print(JSON.stringify({"boss":site.name,"lower":lower,"cap":cap,"fit_lower":early,"fit_cap":high,
			"poor_cap":poor.wins,"loose_lower":loose.wins,"boosted_cap":boosted.wins,"favored_no_effect":base,"neutral_no_effect":neutral,"favored_status":status_wins}))
		if early.wins < TRIALS * 0.4 or level_delta > TRIALS * 0.20 or equipment_delta <= level_delta or poor.wins != 0:
			push_error("レベル中心ではなく相性と編成が勝機を作る: " + str(site.name))
			failures += 1
		# 対策・追加効果なしは約8割、状態異常つきは約9割以上、補助を揃えれば全勝。
		if int(high.wins) < 105 or boosted.wins != TRIALS or base < 84 or base > 106 \
			or neutral * 100 < base * 35 or neutral * 100 > base * 65 \
			or status_wins.values().min() < 108 or status_wins.values().min() <= base \
			or status_wins.values().max() - status_wins.values().min() > 9:
			push_error("上限でも属性と状態異常の差があり、補助で詰め切る: " + str(site.name))
			failures += 1
		# 文明維持AIは編成で攻略を学ぶ中継戦。他の必須戦は同じ装備の行動差も比較する。
		if stage != 4 and action_delta <= level_delta:
			push_error("同じ装備でも行動の改善が育成より効く: " + str(site.name))
			failures += 1
	if args.has("--stage"):
		quit(int(failures > 0))
		return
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
	var sites: Array = config.campaign.sites.filter(func(site): return site.kind == "optional")
	for site: Dictionary in sites:
		var block := Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1])))
		var reference := int(config.campaign.optional_ai_balance.reference_levels[block-1])
		var favored := _optional_outcomes(config,site,reference,"favored","none")
		var neutral := _optional_outcomes(config,site,reference,"neutral","none")
		var fit := _optional_outcomes(config,site,reference,"favored","virus")
		var wrong := _optional_outcomes(config,site,reference+2,"poor","burn",true)
		var low := _optional_outcomes(config,site,reference-4,"favored","virus") if block == 1 else {}
		var middle := _optional_outcomes(config,site,reference-2,"favored","virus") if block == 1 else {}
		print(JSON.stringify({"optional":site.name,"reference":reference,"favored":favored,"neutral":neutral.wins,
			"fit":fit,"wrong_boosted":wrong.wins,"middle":middle,"low":low}))
		if favored.wins < 72 or favored.wins > 113 \
			or neutral.wins * 100 < favored.wins * 30 or neutral.wins * 100 > favored.wins * 72 \
			or fit.wins < favored.wins or fit.wins < 105 or wrong.wins > 3:
			push_error("任意AIの属性と状態による差を確認する: " + str(site.name))
			failures += 1
		if fit.first_hit_ko != 0 or fit.before_primary_turn * 10 > fit.wins or fit.median_primary_round < 3:
			push_error("任意AI本体が反撃する機会を残す: " + str(site.name))
			failures += 1
		if block == 1 and (middle.wins < 84 or low.wins < 75 or absi(int(fit.wins)-int(low.wins)) > 30):
			push_error("居住のLv6・4でも対策が育成の差を補う: " + str(site.name))
			failures += 1
	return failures

func _run_optional_matrix(config: Dictionary,args: PackedStringArray) -> void:
	var sites: Array = config.campaign.sites.filter(func(site): return site.kind == "optional")
	var site: Dictionary = sites[int(args[1])]
	var result := _optional_outcomes(config,site,int(args[2]),args[3],args[4],args.has("--boosted"))
	print(JSON.stringify({"optional":site.name,"level":int(args[2]),"affinity":args[3],"effect":args[4],"result":result}))
	quit(0)

func _optional_outcomes(config: Dictionary, site: Dictionary, level: int, affinity: String, status: String, boosted := false) -> Dictionary:
	# 不利側も同等の武器、ステータス強化、回復を使い、初期装備との比較にしない。
	var gear_by_armor := {
		"bullet":[["intruder_7","intruder_2"],["striker_9","striker_4"],"armor_cyber_light","armor_impact_light"],
		"impact":[["projector_7","projector_2"],["blade_9","blade_4"],"armor_cut_light","armor_bullet_light"],
		"cut":[["striker_7","striker_2"],["intruder_9","intruder_4"],"armor_impact_light","armor_cyber_light"],
	}
	var gear: Array = gear_by_armor[config.enemies[site.group[0]].armor_attribute]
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
			game._levels[member] = level
			var weapon := game.grant(weapons[0 if index == 0 else 1],member)
			game.protocols[member] = [{"target":"enemy","action":"gear:%d" % weapon}]
			if index == 1:
				game.grant(gear[3 if affinity == "poor" else 2],member)
				game.grant("repair_cache",member)
				game.protocols[member].push_front({"target":"low:65","action":"skill:restore"})
			else:
				game.grant("force",member)
				game.grant("focus_lens",member)
			if index == 0:
				game.grant("actions",member)
				game.triggers[member] = [{"condition":"ally_hp_cross_below","action":"heal"}]
			if boosted:
				game.grant("cells_hunger",member)
				game.grant("focus_core",member)
			game.hp[member] = int(game.stats(member).hp)
		var budget := game.budget_minimum()
		budget.maintenance += game.total_capacity() - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not game.apply_capacity_plan(budget):
			push_error("任意AI検証編成の予算が成立しない")
			break
		game.maintenance = mini(START_ENERGY,game.maintenance_limit())
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if not game.start_battle(site.group,false,site):
			push_error("任意AI検証で戦闘を開始できない")
			break
		var battle := game.combat
		var primary: Dictionary = battle.enemies[0]
		var seen_hit := false
		var defeat_round := 0
		for _step in 2400:
			if not battle.result.is_empty():
				break
			var before: int = primary.hp
			battle.step()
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

# REQ-051-S02
func _measure_required(config: Dictionary, site: Dictionary, level: int, variant: String, affinity := "", status := "") -> Dictionary:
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
		var by_armor := {"cut":{"favored":"impact","neutral":"cut","poor":"cyber"},
			"bullet":{"favored":"cyber","neutral":"bullet","poor":"impact"}}
		var armor: String = config.enemies[site.group[0]].armor_attribute
		for index in MEMBERS.size():
			var key := "comparison_weapon_%d" % index
			config.items[key] = config.items[weapons[index]].duplicate(true)
			config.items[key].weapon.attribute = by_armor[armor][affinity]
			config.items[key].effect = status if index == (2 if stage == 4 else 0) and status != "none" else ""
			weapons[index] = key
	elif variant == "bad_matchup_boosted":
		weapons.fill("striker_7" if stage == 5 else "intruder_7")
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
			game._levels[member] = level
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
		if variant == "same_gear_bad_rules":
			game.triggers.sift.clear()
			game.protocols.patch.reverse()
		if variant == "fit_boosted":
			for member: String in MEMBERS:
				if int(site.stage) == 4:
					game.grant("armor_cyber_heavy",member)
					game.grant("cells_hunger",member)
				elif member != "patch":
					game.grant("flux_core",member)
					game.grant("focus_core",member)
					game.grant("focus_core",member)
				else:
					game.grant("cells_hunger",member)
					game.grant("clock_hunger",member)
				game.grant("cells_hunger",member)
				game.hp[member] = int(game.stats(member).hp)
		if variant == "bad_matchup_boosted":
			var defense := "armor_bullet_heavy" if int(site.stage) < 3 else ("armor_cyber_heavy" if int(site.stage) == 3 else "armor_impact_heavy" if int(site.stage) == 4 else "armor_cyber_heavy")
			for inst: Dictionary in game.inventory.duplicate():
				if game.module_values(inst).get("stat","") == "armor":
					game.inventory.erase(inst)
			for member: String in MEMBERS:
				game.grant(defense,member)
				game.grant("flux_core",member)
				game.grant("focus_core",member)
				game.grant("cells_hunger",member)
				game.hp[member] = int(game.stats(member).hp)
		# 所持容量を越えた架空の編成やエネルギーを使わない。
		var budget := game.budget_minimum()
		budget.maintenance += game.total_capacity() - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not game.apply_capacity_plan(budget):
			push_error("ボス検証編成の予算が成立しない")
			return {"wins":-1,"median_rounds":0}
		game.maintenance = mini(START_ENERGY,game.maintenance_limit())
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		if not game.start_battle(site.group,int(site.stage) == 5,site):
			continue
		var battle := game.combat
		var victory := _victory(battle)
		wins += int(victory)
		if victory:
			rounds.append(battle.round_number)
	rounds.sort()
	return {"wins":wins,"median_rounds":rounds[rounds.size()/2] if not rounds.is_empty() else 0}

# REQ-051-S14
func _run_matrix(config: Dictionary, args: PackedStringArray) -> void:
	var stage := int(args[1]) if args.size() >= 2 else 1
	var level := int(args[2]) if args.size() >= 3 else mini(stage*10,50)
	var affinity := args[3] if args.size() >= 4 else "favored"
	var status := args[4] if args.size() >= 5 else "none"
	var variant := args[5] if args.size() >= 6 else "fit"
	var site: Dictionary = config.campaign.sites.filter(func(entry): return int(entry.stage) == stage).front()
	var result := _measure_required(config,site,level,variant,affinity,status)
	print(JSON.stringify({"boss":site.name,"stage":stage,"level":level,"affinity":affinity,"status":status,"build":variant,"result":result}))
	quit(int(result.wins < 0))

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
