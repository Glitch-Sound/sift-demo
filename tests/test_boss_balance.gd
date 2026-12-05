extends SceneTree
## 同じHPと育成段階でモジュール構成だけを変え、実戦の勝利を比較する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const TRIALS := 120
const START_ENERGY := 120
const MEMBERS := ["sift","patch","pulse"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var setup := Tuning.read_campaign()
	if not setup.get("error","").is_empty():
		push_error(setup.error)
		quit(1)
		return
	var config: Dictionary = setup.data
	var sites: Array = config.campaign.sites.filter(func(site): return int(site.stage) > 0)
	var failures := 0
	for index in sites.size():
		var site: Dictionary = sites[index]
		var scan := OS.get_cmdline_user_args().has("--scan")
		var levels: Array = ([[5,6,7,8,9,10],[14,15,16,17,18,19,20],[24,25,26,27,28,29,30],[30,32,34,36,38],[35,37,38,39,40,41,42,43,44,45,46,47,50]] if scan else [[7,10],[17,20],[27,30],[],[39,40,43,44,45,46]])[index]
		var matches := {}
		var mismatches := {}
		for level in levels:
			matches[level] = _wins(config,site,level,true)
			mismatches[level] = _wins(config,site,level,false)
		if index < 3:
			var cap := (index+1)*10
			if int(matches[cap-3]) < 30 or int(mismatches[cap]) > 24:
				push_error("第%dブロックの相性による難易度差で想定を外れた" % (index+1))
				failures += 1
		elif index == 4:
			if int(matches[40]) < 30 or int(mismatches[43]) > 24 or maxi(int(mismatches[45]),int(mismatches[46])) < 30:
				push_error("最終戦のLv40とLv45付近の難易度差で想定を外れた")
				failures += 1
		print(JSON.stringify({"boss":site.name,"fit":matches,"poor":mismatches}))
	print("編成別ボス検証: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

# REQ-051-S02
func _wins(config: Dictionary, site: Dictionary, level: int, matched: bool) -> int:
	var wins := 0
	for trial in TRIALS:
		var game := Session.new(config,7419+trial)
		game.campaign_stage = int(site.stage)-1
		game.position = Vector2i(int(site.at[0]),int(site.at[1]))
		game.inventory.clear()
		for member in ["patch","pulse"]:
			game.recruited.append(member)
			game._init_character(member)
		game.active.assign(MEMBERS)
		for index in MEMBERS.size():
			var member: String = MEMBERS[index]
			game._levels[member] = level
			var weapons := ["coil","cutter","phase_lance"] if int(site.stage) == 1 else ["phase_lance","coil","phase_lance"]
			var weapon := game.grant(weapons[index] if matched else "cutter",member)
			game.grant("reinforced_mesh" if matched else ("clock" if int(site.stage) == 5 and member == "sift" else "mesh"),member)
			if matched and int(site.stage) == 5 and member == "sift":
				game.grant("force",member)
			if matched and index != 1:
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
		game.maintenance = START_ENERGY
		if not game.start_battle(site.group,int(site.stage) == 5,site):
			continue
		var battle := game.combat
		for _step in 2400:
			if not battle.result.is_empty():
				break
			battle.step()
		if battle.result == "win":
			wins += 1
	return wins
