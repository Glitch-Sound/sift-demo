extends SceneTree
## 無調整の4ブロックを、取得、接続、戦闘と帰還の通常ルールで試走する。

const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
const Expedition := preload("res://tests/expedition_route.gd")

class Route extends Expedition:
	const DIRS := [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]
	const MAIN_PATH := [
		[Vector2i(41,2),Vector2i(58,8),Vector2i(68,16),Vector2i(76,24)],
		[Vector2i(76,29),Vector2i(82,39),Vector2i(76,58),Vector2i(81,70),Vector2i(65,76),Vector2i(60,76)],
		[Vector2i(43,76),Vector2i(35,68),Vector2i(24,74)],
		[Vector2i(24,76),Vector2i(17,84),Vector2i(8,90)]
	]
	const LEVEL_TARGETS := [11,14,17,18]
	var fights := []
	var deaths := 0
	var wipes := 0
	var claimed := 0
	var archives := 0
	var collected_compute := 0
	var intake_history := []
	var sites := []
	var preserve := false

	func _init(config: Dictionary, seed: int) -> void:
		super(seed)
		game = Session.new(config,seed)

	func run() -> bool:
		if not reach_ai(true) or not _fight_site():
			return false
		# 最初の認証後、次の中継地点まで余力がなければ手動で補充する。
		if game.position != game.registered_base and game.maintenance < _path(MAIN_PATH[0][0]).size()*game.move_cost() + 30:
			if not _return():
				return false
		for index in MAIN_PATH.size():
			var route: Array = MAIN_PATH[index]
			for node: Vector2i in route.slice(0,-1):
				if not _navigate(node) or not _checkpoint():
					return false
				_improve_equipment()
				if index >= 1 and game.maintenance_limit() < 144:
					_allocate_expedition(144 - game.maintenance_limit(),0)
					if not _navigate(_adjacent_floor()) or not _return():
						return false
			if not _prepare(route.back(),LEVEL_TARGETS[index]) or not _navigate(route.back()):
				return false
			if index == MAIN_PATH.size()-1 and preserve:
				return game.preserve_system() and game.completed
			if not _fight_site():
				return false
		return game.completed

	func _adjacent_floor() -> Vector2i:
		for direction: Vector2i in DIRS:
			var next := game.position + direction
			if game.tile_at(next) not in ["#","L","D","X"]:
				return next
		return game.position

	func _prepare(target: Vector2i, level: int) -> bool:
		var nearby := _path(target)
		if nearby.is_empty():
			return _fail("準備の経路なし %s" % target)
		for _trip in 12:
			var low := false
			for member: String in game.active:
				low = low or int(game.stats(member).level) < level
			if not low:
				return true
			if not _navigate(nearby[mini(nearby.size()-1,9)]) or not _return():
				return false
			_improve_equipment()
		return _fail("Lv%dまで準備できない" % level)

	func _navigate(target: Vector2i) -> bool:
		var path := _path(target)
		if path.is_empty() and target != game.position:
			return _fail("経路なし %s" % target)
		for point: Vector2i in path:
			if not _walk([point]):
				return false
		return true

	func _path(target: Vector2i) -> Array[Vector2i]:
		var pending: Array[Vector2i] = [game.position]
		var previous := {game.position:game.position}
		var index := 0
		while index < pending.size() and not previous.has(target):
			var origin := pending[index]
			index += 1
			for direction: Vector2i in DIRS:
				var next := origin + direction
				if not previous.has(next) and game.tile_at(next) not in ["#","L"]:
					previous[next] = origin
					pending.append(next)
		var out: Array[Vector2i] = []
		if previous.has(target):
			while target != game.position:
				out.append(target)
				target = previous[target]
			out.reverse()
		return out

	func _fight_site() -> bool:
		var at := game.position
		var site := game.encounter_site(at)
		var profile := _party_state()
		if not game.interact():
			return _fail("交戦不可 %s %s" % [at,site])
		var old_wipes := wipes
		var resolved := settle()
		sites.append({"kit":game.inventory.filter(func(item): return not item.owner.is_empty()).map(func(item): return [item.owner,item.key]),"name":site.name,"expected_stage":site.stage,"actual_stage":game.campaign_stage,
			"cycle":game.cycles,"before":profile,"after":_party_state(),"battle":fights.back()})
		if not resolved or wipes > old_wipes or game.campaign_stage != int(site.stage):
			return _fail("認証未達 %s" % site.name)
		return true

	func _party_state() -> Dictionary:
		var allies := {}
		for unit: String in game.active:
			var stats := game.stats(unit)
			allies[unit] = [stats.level,game.hp[unit],stats.hp]
		return {"units":allies,"energy":game.maintenance,"energy_max":game.maintenance_limit(),
			"compute":game.compute_held,"capacity":game.total_capacity()}

	func settle() -> bool:
		var at := game.position
		var current_battle := game.combat
		var stage_before := game.campaign_stage
		if current_battle != null:
			encounters += 1
			var elite := current_battle.opening_seconds > 0.0
			var before := _party_state()
			while game.combat != null:
				if elite and game.active.size() < 3 and game.try_retreat():
					break
				game.step_battle()
			var result: String = game.summary.get("result","")
			wipes += int(result == "wipe")
			for actor: Dictionary in current_battle.allies:
				deaths += int(actor.hp <= 0)
			fights.append({"position":str(at),"result":result,"enemies":current_battle.enemies.map(func(actor): return actor.key),
				"before":before,"after":_party_state(),"rounds":current_battle.round_number,"remaining_enemies":current_battle.enemies.map(func(actor): return [actor.hp,actor.max_hp]),"spend":game.summary.get("total_spend",0)})
		if not game.loot.is_empty() or not game.summary.is_empty() or game.compute_pending > 0:
			archives += int(current_battle == null and not game.loot.is_empty())
			var remaining := game.reserve_free()
			var acquired: Dictionary = {}
			var decisions: Array[bool] = []
			for key in game.loot:
				var maximum := 3 if key in ["force","cells","flux_core","reinforced_mesh","coil","phase_lance","actions"] else 1
				var existing := game.inventory.filter(func(instance): return instance.key == key).size() + int(acquired.get(key,0))
				var take: bool = remaining > 0 and key in KEEP and existing < maximum
				decisions.append(take)
				if take:
					acquired[key] = int(acquired.get(key,0)) + 1
					acquisitions[key] = true
					claimed += 1
					remaining -= 1
			collected_compute += game.compute_claimable()
			if not game.confirm_loot(decisions):
				return _fail("獲得を確定できない")
		game.dismiss_recruitment()
		game.dismiss_story()
		if not game.compute_intake.is_empty() and (intake_history.is_empty() or intake_history.back().cycle != game.compute_intake.cycle):
			intake_history.append(game.compute_intake.duplicate(true))
		if not game.return_alert.is_empty():
			var reason: String = game.return_alert.reason
			game.dismiss_return_alert()
			if game.campaign_stage > stage_before:
				return true
			return _fail("%s %s" % [at,reason])
		return current_battle == null or fights.back().result != "wipe" or _fail("全滅 %s" % at)

	func _improve_equipment() -> void:
		if game.active.size() != 3:
			return
		_equip("capacitor","party")
		_equip("repair_cache","patch")
		for member: String in ["patch","sift","pulse"]:
			_remove_redundant_weapon(member)
			_upgrade(member,"armor",-1)
			_equip("flux_core",member)
			_equip("force",member)
			_equip("cells",member)
		_upgrade("sift","power",0)
		_upgrade("patch","power",1)
		_upgrade("pulse","power",0)
		if game.available_actions("patch").has("skill:restore"):
			game.set_line("patch",0,"low","skill:restore")

	func _remove_redundant_weapon(member: String) -> void:
		var weapons: Array = game.inventory.filter(func(item): return item.owner == member and game.data.items[item.key].kind == "gear" and game.data.items[item.key].stat == "power")
		while weapons.size() > 1:
			weapons.sort_custom(func(a,b): return int(game.data.items[a.key].value) > int(game.data.items[b.key].value))
			var discarded: Dictionary = weapons.pop_back()
			if game.unequip(discarded.id):
				game.set_line(member,1 if member == "patch" else 0,"enemy","gear:%d" % weapons[0].id)

	func _upgrade(member: String, stat: String, line: int) -> void:
		var current := {}
		var candidate := {}
		for item in game.inventory:
			var def: Dictionary = game.data.items[item.key]
			if def.kind != "gear" or def.stat != stat:
				continue
			if item.owner == member and current.is_empty():
				current = item
			elif item.owner.is_empty() and int(def.value) > int(game.data.items.get(candidate.get("key",""),{}).get("value",0)):
				candidate = item
		if candidate.is_empty() or (not current.is_empty() and int(game.data.items[candidate.key].value) <= int(game.data.items[current.key].value)):
			return
		if not current.is_empty() and not game.unequip(current.id):
			return
		if game.equip(candidate.id,member):
			if line >= 0:
				game.set_line(member,line,"enemy","gear:%d" % candidate.id)
		elif not current.is_empty():
			game.equip(current.id,member)

	func metrics() -> Dictionary:
		return {"cleared":game.completed,"ending":game.ending,"stage":game.campaign_stage,"position":str(game.position),"cycles":game.cycles,
			"party":_party_state(),"sites":sites,"battles":encounters,"downs":deaths,"wipes":wipes,"archives":archives,
			"modules":claimed,"compute":collected_compute,"intakes":intake_history,
			"last_battle":fights.back() if not fights.is_empty() else {},"errors":errors}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var loaded := Tuning.read_campaign()
	if not loaded.has("data"):
		push_error(loaded.get("error","4ブロックを読み込めない"))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var preserve := args.has("--preserve")
	var seeds := Array(args).filter(func(arg): return arg != "--preserve")
	if seeds.is_empty():
		seeds.append(str(int(loaded.data.seed)))
	var failed := false
	for configured_seed in seeds:
		if not configured_seed.is_valid_int():
			push_error("シードは整数で指定する")
			quit(1)
			return
		var seed := int(configured_seed)
		var route := Route.new(loaded.data.duplicate(true),seed)
		route.preserve = preserve
		failed = not route.run() or failed
		print(JSON.stringify({"seed":seed,"result":route.metrics()}))
	quit(int(failed))
