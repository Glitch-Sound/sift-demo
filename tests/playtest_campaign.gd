extends SceneTree
## 無調整の4ブロックを、取得、接続、戦闘と帰還の通常ルールで試走する。

const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
const Expedition := preload("res://tests/expedition_route.gd")

class Route extends Expedition:
	const DIRS := [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]
	const MAIN_PATH := [
		[Vector2i(41,2),Vector2i(58,8),Vector2i(68,16),Vector2i(76,29),Vector2i(82,41)],
		[Vector2i(76,58),Vector2i(81,70),Vector2i(59,76)],
		[Vector2i(43,78),Vector2i(35,68)],
		[Vector2i(24,76),Vector2i(17,87)]
	]
	const LEVEL_TARGETS := [16,26,29,40]
	var fights := []
	var deaths := 0
	var wipes := 0
	var claimed := 0
	var archives := 0
	var logs_by_block := [0,0,0,0]
	var collected_compute := 0
	var intake_history := []
	var sites := []
	var field_combat := [{},{},{},{}]
	var preserve := false
	var fit_relay := false

	func _init(config: Dictionary, seed: int) -> void:
		super(seed)
		game = Session.new(config,seed)

	func run() -> bool:
		if not reach_ai(true,true):
			return false
		if game.underway and not _return():
			return false
		_fit_first_relay()
		var first := _site_position(1)
		if not _prepare(first,7) or (fit_relay and not _fit_owned_relay()) or not _take_boss_route(first) or not _fight_site():
			return false
		# 最初の認証後、次の中継地点まで余力がなければ手動で補充する。
		if game.position != game.registered_base and game.maintenance < _path(MAIN_PATH[0][0]).size()*game.move_cost() + 30:
			if not _return():
				return false
		for index in MAIN_PATH.size():
			var route: Array = MAIN_PATH[index]
			for node: Vector2i in route:
				if not _navigate(node) or not _checkpoint():
					return false
				_improve_equipment()
				var energy_target := 144 if index >= 1 else 0
				if game.freight_passage_cost() > 0:
					energy_target = game.freight_passage_cost() + 46
				if game.maintenance_limit() < energy_target:
					if not _fit_energy(energy_target) or not _navigate(_adjacent_floor()) or not _return():
						return false
			var target := _site_position(index+2)
			if not (index == MAIN_PATH.size()-1 and preserve) and not _prepare(target,LEVEL_TARGETS[index]):
				return false
			if not _take_boss_route(target):
				return false
			if index == MAIN_PATH.size()-1 and preserve:
				return game.preserve_system() and game.completed
			if not _fight_site():
				return false
			if index < MAIN_PATH.size()-1 and game.underway and game.maintenance < 90 and not _return():
				return false
		return game.completed

	func _site_position(stage: int) -> Vector2i:
		for site in game.data.campaign.sites:
			if int(site.stage) == stage:
				return Vector2i(int(site.at[0]),int(site.at[1]))
		return Vector2i(-1,-1)

	func _fit_energy(target: int) -> bool:
		var budget := game.capacity_budget()
		var minimum := game.budget_minimum()
		var shortfall := ceili(float(target-game.maintenance_limit())/int(game.data.maintenance_per_capacity))
		for donor in ["skill","tactical","storage","components","facility"]:
			var spare := 4 if donor in ["storage","facility"] else 0
			var extra := mini(shortfall,maxi(0,int(budget[donor])-int(minimum[donor])-spare))
			budget[donor] -= extra
			budget.maintenance += extra
			if donor in ["skill","tactical"]:
				budget.software -= extra
				budget.hardware += extra
			shortfall -= extra
		return (shortfall == 0 and game.apply_capacity_plan(budget)) or _fail("移動に必要なエネルギー容量 %d を配分できない" % target)

	func _fit_first_relay() -> void:
		# 認証戦は前のユニットが集中攻撃を受けるため、防具と貫通用の武器を攻撃役へ回す。
		var budget := game.capacity_budget()
		var add := mini(14,maxi(0,int(budget.skill)-int(game.budget_minimum().skill)))
		if add > 0:
			budget.software -= add
			budget.skill -= add
			budget.hardware += add
			budget.components += add
			game.apply_capacity_plan(budget)
		_remove_redundant_weapon("patch")
		var armor := game.inventory.filter(func(item): return item.owner == "pulse" and item.key == "reinforced_mesh")
		if not armor.is_empty() and game.unequip(int(armor[0].id)):
			_upgrade("sift","armor",-1)
			_equip("mesh","patch")
		for item in game.inventory.duplicate():
			if item.owner == "patch" and item.key == "coil" and game.unequip(item.id):
				break
		_upgrade("sift","power",0)
		_upgrade("patch","power",1)
		if game.available_actions("patch").has("skill:restore"):
			game.set_line("patch",0,"low","skill:restore")

	func _fit_owned_relay() -> bool:
		if game.underway and not _return():
			return false
		# ノードで、実際に拾った衝突武器を攻撃役に、切断対属性の防具を先頭に回す。
		var weapons := game.inventory.filter(func(item): return game.data.items[item.key].get("weapon",{}).get("attribute") == "impact")
		var armor := game.inventory.filter(func(item): return game.data.items[item.key].get("armor_attribute","") == "cut")
		weapons.sort_custom(func(a,b): return int(game.data.items[a.key].value) > int(game.data.items[b.key].value))
		armor.sort_custom(func(a,b): return int(game.data.items[a.key].value) > int(game.data.items[b.key].value))
		var reserve := game.capacity_budget()
		var shift_needed := 2
		for member in ["sift","pulse"]:
			shift_needed += game.inventory.filter(func(item): return item.owner == member).size()
		var storage_shift := maxi(0,shift_needed-game.reserve_free())
		reserve.maintenance -= storage_shift
		reserve.storage += storage_shift
		if storage_shift > 0 and not game.apply_capacity_plan(reserve):
			return _fail("組み替え用の保管枠を確保できない")
		var changing := ["sift","pulse"]
		var adopted := game.inventory.filter(func(item): return item.owner in changing and game.data.items[item.key].get("stat","") not in ["power","armor"]).map(func(item): return [item.id,item.owner])
		for member in changing:
			if not game.set_active(member,false) or not game.set_active(member,true):
				return _fail("先頭の役割を変更できない")
		for item in adopted:
			if not game.equip(item[0],item[1]):
				return _fail("補助モジュールを戻せない")
		for index in mini(2,weapons.size()):
			var item: Dictionary = weapons[index]
			var member: String = ["pulse","sift"][index]
			if item.owner != member:
				if not item.owner.is_empty() and not game.unequip(item.id):
					return _fail("対策武器を取り外せない")
				if not game.equip(item.id,member):
					_remove_redundant_weapon(member)
					var previous := game.inventory.filter(func(row): return row.owner == member and game.data.items[row.key].has("weapon"))
					if previous.is_empty() or not game.unequip(previous[0].id) or not game.equip(item.id,member):
						return _fail("対策武器を採用できない")
			if not game.set_line(member,0,"enemy","gear:%d" % item.id):
				return _fail("対策プロトコルを設定できない")
		if not armor.is_empty() and armor[0].owner != "patch":
			if (not armor[0].owner.is_empty() and not game.unequip(armor[0].id)) or not game.equip(armor[0].id,"patch"):
				return _fail("対策防具を採用できない")
		return true

	func _adjacent_floor() -> Vector2i:
		for direction: Vector2i in DIRS:
			var next := game.position + direction
			if game.tile_at(next) not in ["#","L","D","X"]:
				return next
		return game.position

	func _prepare(target: Vector2i, level: int) -> bool:
		for _trip in 6:
			if game.active.all(func(member): return int(game.stats(member).level) >= level):
				return true
			var options := []
			for site in game.data.campaign.sites:
				var goal := Vector2i(int(site.at[0]),int(site.at[1]))
				if site.kind == "optional" and game.sector_number(goal) == game.sector_number(target) and not game.encounter_site(goal).is_empty():
					var steps := _path(goal).size()
					if steps > 0:
						options.append({"goal":goal,"distance":steps,"cost":_travel_cost(goal)})
			options.sort_custom(func(a,b): return a.distance < b.distance)
			if options.is_empty():
				break
			# 既知の固定戦だけを一度ずつ訪ね、同じ通路での経験値稼ぎはしない。
			var goal: Vector2i = options[0].goal
			if game.maintenance < int(options[0].cost)+28 and game.underway and not _return():
				return false
			if not _navigate(goal) or not _fight_site():
				return false
			_improve_equipment()
		return true

	func _take_boss_route(target: Vector2i) -> bool:
		if game.maintenance < _travel_cost(target)+38 and game.underway:
			if not _return():
				return false
		return _navigate(target)

	func _travel_cost(target: Vector2i) -> int:
		var cost := 0
		var from := game.position
		for point in _path(target):
			cost += game.move_cost_at(from)
			from = point
		return cost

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
		var previous_stage := game.campaign_stage
		var site := game.encounter_site(at)
		var profile := _party_state()
		if not game.interact():
			return _fail("交戦不可 %s %s" % [at,site])
		var old_wipes := wipes
		var resolved := settle()
		sites.append({"kit":game.inventory.filter(func(item): return not item.owner.is_empty()).map(func(item): return [item.owner,item.key]),"name":site.name,"expected_stage":site.stage,"actual_stage":game.campaign_stage,
			"cycle":game.cycles,"before":profile,"after":_party_state(),"battle":fights.back()})
		if not resolved or wipes > old_wipes or game.campaign_stage != maxi(previous_stage,int(site.stage)):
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
		if game.story_notice.has("capacity_bonus"):
			logs_by_block[game.sector_number(at)-1] += 1
			game.dismiss_story()
		var current_battle := game.combat
		var stage_before := game.campaign_stage
		if current_battle != null:
			var is_field := game.encounter_site(at).is_empty() and game.guard_post(at).is_empty()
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
			if is_field:
				_record_field_battle(at,current_battle,game.summary)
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
				var take: bool = remaining > 0 and (key in KEEP or (fit_relay and _relay_pick(key))) and existing < maximum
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

	func _record_field_battle(point: Vector2i, battle: Variant, summary: Dictionary) -> void:
		var block := game.sector_number(point)
		if block < 1 or block > field_combat.size():
			return
		var result: Dictionary = field_combat[block-1]
		for pair in [
			["fights",1],["rounds",battle.round_number],["downs",battle.allies.filter(func(actor): return int(actor.hp) <= 0).size()],
			["wipes",int(battle.result == "wipe")],["recovery_energy",int(summary.get("after_spend",0))],
		]:
			result[pair[0]] = int(result.get(pair[0],0))+int(pair[1])

	func _relay_pick(key: String) -> bool:
		var item: Dictionary = game.data.items[key]
		return item.get("weapon",{}).get("attribute","") == "impact" or item.get("armor_attribute","") == "cut"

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
			"party":_party_state(),"sites":sites,"battles":encounters,"downs":deaths,"wipes":wipes,"archives":archives,"field_logs_by_block":logs_by_block,
			"modules":claimed,"compute":collected_compute,"intakes":intake_history,
			"field_combat_by_block":field_combat,"last_battle":fights.back() if not fights.is_empty() else {},"errors":errors}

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
	var seeds := Array(args).filter(func(arg): return arg not in ["--preserve","--fit-first-relay"])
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
		route.fit_relay = args.has("--fit-first-relay")
		failed = not route.run() or failed
		print(JSON.stringify({"seed":seed,"result":route.metrics()}))
	quit(int(failed))
