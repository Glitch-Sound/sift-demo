extends SceneTree
## 無調整の4ブロックを、取得、接続、戦闘と帰還の通常ルールで試走する。

const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
const Expedition := preload("res://tests/expedition_route.gd")

class Route extends Expedition:
	const DIRS := [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]
	const MAIN_PATH := [
		[Vector2i(20,2),Vector2i(29,5),Vector2i(34,8),Vector2i(38,14),Vector2i(40,20)],
		[Vector2i(38,28),Vector2i(40,35),Vector2i(28,38)],
		[Vector2i(21,39),Vector2i(17,34)],
		[Vector2i(12,38),Vector2i(8,42)]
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
	# 通常速度の戦闘は実行ステップで数え、操作時間のみ下記の同じ前提で見積もる。
	const MOVE_SECONDS := 1.5
	const REWARD_SECONDS := 4.0
	const RETURN_SECONDS := 12.0
	const NODE_SECONDS := 30.0
	const PREP_SECONDS := 45.0
	var battle_seconds := 0.0
	var walk_steps := 0
	var rewards := 0
	var prep_visits := 0
	var level_marks := {"1":0.0}
	var pace_level := 1
	var scouting := {}
	var train_to_cap := false
	var recovery_attempts := []
	var transfers := []
	var freight := {}
	var first_relay_arrival := {}

	func _elapsed_seconds() -> float:
		return battle_seconds + walk_steps*MOVE_SECONDS + rewards*REWARD_SECONDS + game.cycles*RETURN_SECONDS + relays*NODE_SECONDS + prep_visits*PREP_SECONDS

	func _walk(points: Array) -> bool:
		for point: Vector2i in points:
			if game.tile_at(point) in ["X","D"] and not game.opened.has(point):
				if not game.clear_tile(point) or not settle():
					return _fail("開通 %s" % point)
			if not game.move(point-game.position):
				return _fail("移動 %s" % point)
			walk_steps += 1
			scouting[point] = int(scouting.get(point,0))+1
			if not settle() or game.position != point:
				return _fail("到達 %s" % point)
		return true

	func _init(config: Dictionary, seed: int) -> void:
		super(seed)
		game = Session.new(config,seed)

	func run() -> bool:
		if not _reach_compact_opening():
			return false
		if game.underway and not _return():
			return false
		_fit_first_relay()
		var first := _site_position(1)
		if not _take_boss_route(first):
			return false
		first_relay_arrival = {"party":_party_state(),"owned_gear":game.inventory.map(func(item): return item.key),"walk_steps":walk_steps,"battles":encounters}
		if game.underway and not _return():
			return false
		if not _prepare(first,9) or (fit_relay and not _fit_owned_relay()) or not _take_boss_route(first) or not _fight_site():
			return false
		# 最初の認証後、次の中継地点まで余力がなければ手動で補充する。
		if game.position != game.registered_base and game.maintenance < _path(MAIN_PATH[0][0]).size()*game.move_cost() + 30:
			if not _return():
				return false
		for index in MAIN_PATH.size():
			var route: Array = MAIN_PATH[index]
			for node: Vector2i in route:
				var departure := game.registered_base
				if not _prepare_connection(node):
					return false
				var network := int(game.capacity_budget().facility)
				var required := game.connection_capacity()+game.facility_cost(node)
				if not _navigate(node) or not _checkpoint():
					return false
				transfers.append({"from":str(departure),"to":str(node),"needed":required,"budget":network,
					"registered":str(game.registered_base),"connected":game.connection_capacity()})
				_improve_equipment()
				var energy_target := 144 if index >= 1 else 0
				var energy_minimum := 0
				var network_floor := 0
				var passage := game.freight_passage_cost()
				if passage > 0:
					var destination := Vector2i(28,38)
					if not _prepare_connection(destination):
						return false
					network_floor = game.connection_capacity()+game.facility_cost(destination)
					energy_target = passage+46
					energy_minimum = passage+12
				if game.maintenance_limit() < energy_target:
					if not _fit_energy(energy_target,energy_minimum,network_floor) or not _navigate(_adjacent_floor()) or not _return():
						return false
			var target := _site_position(index+2)
			if index == 3 and train_to_cap and not _scout_for_level(50,180):
				return false
			if index == 3 and fit_relay and not preserve and not _fit_final_site():
				return false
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

	func _reach_compact_opening() -> bool:
		if not _navigate(Vector2i(3,1)) or not _return():
			return false
		_equip("force","sift")
		_equip("actions","sift")
		game.set_trigger("sift",0,"ally_hp_cross_below","heal")
		for member: String in ["patch","pulse"]:
			var node := Vector2i(-1,-1)
			for key: String in game.data.facilities:
				if game.data.facilities[key].recruit == member:
					var parts := key.split(",")
					node = Vector2i(int(parts[0]),int(parts[1]))
					break
			if node.x < 0 or not _allocate_expedition(18,game.connection_capacity()+game.facility_cost(node),3):
				return false
			if not _navigate(node) or not _checkpoint() or not game.set_active(member,true):
				return false
			if member == "patch":
				if not game.set_line(member,1,"low","skill:mend") or not game.move_line(member,1,-1):
					return false
				if not _navigate(Vector2i(5,5)) or not _return():
					return false
				_weapon("scatter",member,1)
			else:
				game.set_line(member,0,"enemy","skill:surge")
		return _allocate_expedition(20,game.connection_capacity(),3)

	func _site_position(stage: int) -> Vector2i:
		for site in game.data.campaign.sites:
			if int(site.stage) == stage:
				return Vector2i(int(site.at[0]),int(site.at[1]))
		return Vector2i(-1,-1)

	func _prepare_connection(node: Vector2i) -> bool:
		var budget := game.capacity_budget()
		var need := game.connection_capacity()+game.facility_cost(node)
		if int(budget.facility) >= need:
			return true
		if game.underway and not _return():
			return false
		return _allocate_expedition(0,need)

	func _fit_energy(target: int, minimum_target := 0, network_floor := 0) -> bool:
		var budget := game.capacity_budget()
		var minimum := game.budget_minimum()
		var shortfall := ceili(float(target-game.maintenance_limit())/int(game.data.maintenance_per_capacity))
		for donor in ["storage","facility"]:
			var floor := int(minimum[donor])
			if donor == "storage":
				floor += 2
			elif donor == "facility":
				floor = maxi(floor,network_floor)
			var extra := mini(shortfall,maxi(0,int(budget[donor])-floor))
			budget[donor] -= extra
			budget.maintenance += extra
			shortfall -= extra
		var planned := game.maintenance_limit(budget)
		return ((shortfall == 0 or (minimum_target > 0 and planned >= minimum_target)) and game.apply_capacity_plan(budget)) \
			or _fail("移動に必要なエネルギー容量 %d を配分できない" % target)

	func _fit_first_relay() -> void:
		# 認証戦は前のユニットが集中攻撃を受けるため、防具と貫通用の武器を攻撃役へ回す。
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
		prep_visits += 1
		if game.underway and not _return():
			return false
		# 空いたエネルギー配分を前衛の武器、防具と予備枠に回す。
		var budget := game.capacity_budget()
		var needed := maxi(int(game.budget_minimum().maintenance),_travel_cost(_site_position(1))+22-int(game.data.base_maintenance))
		var spare := maxi(0,int(budget.maintenance)-needed)
		budget.maintenance -= spare
		budget.storage += spare
		if spare > 0:
			if not game.apply_capacity_plan(budget) or not _navigate(_adjacent_floor()) or not _return():
				return _fail("認証戦の準備配分")
		_improve_equipment()
		# 入手済みの衝撃武器を揃えられる範囲で使い、予備の武器が無ければ採用品を温存する。
		for member in ["sift","pulse"]:
			var weapons := game.inventory.filter(func(item): return item.owner.is_empty() \
				and game.data.items[item.key].get("weapon",{}).get("attribute") == "impact")
			weapons.sort_custom(func(a,b): return _weapon_score(a) > _weapon_score(b))
			if not weapons.is_empty() and _put_counter_weapon(member,weapons[0]):
				game.set_line(member,0,"enemy","gear:%d" % weapons[0].id)
		if game.available_actions("patch").has("skill:restore"):
			game.set_line("patch",0,"low","skill:restore")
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
			if fit_relay and int(options[0].cost)*1.5+48 > game.maintenance_limit():
				break
			if game.maintenance < int(options[0].cost)+38 and game.underway and not _return():
				return false
			if game.campaign_stage >= 2 and _travel_cost(goal)*1.5+48 > game.maintenance:
				break
			if not _navigate(goal) or not _fight_site():
				return false
			_improve_equipment()
		return not fit_relay or _scout_for_level(level,20)

	func _scout_for_level(level: int, max_trips: int) -> bool:
		for _trip in max_trips:
			if game.active.all(func(member): return int(game.stats(member).level) >= level):
				return true
			if game.underway and not _return():
				return false
			var training_origin := game.position
			while game.maintenance >= 50:
				var candidates := []
				for direction: Vector2i in DIRS:
					var target := game.position+direction
					if game.tile_at(target) not in [".","A","C"] or game.sector_number(target) != game.sector_number(training_origin):
						continue
					if not game.encounter_site(target).is_empty() or not game.guard_post(target).is_empty():
						continue
					candidates.append(target)
				if candidates.is_empty():
					break
				candidates.sort_custom(func(a,b): return int(scouting.get(a,0)) < int(scouting.get(b,0)))
				var next: Vector2i = candidates[0]
				if not game.move(next-game.position):
					return _fail("調査移動")
				walk_steps += 1
				scouting[next] = int(scouting.get(next,0))+1
				var failure_start := errors.size()
				if not settle():
					if not _can_retry(failure_start):
						return false
					_improve_equipment()
					break
				if game.position == game.registered_base and not game.underway:
					break
				if game.active.all(func(member): return int(game.stats(member).level) >= level):
					break
		return true

	func _fit_final_site() -> bool:
		if game.underway and not _return():
			return false
		prep_visits += 1
		for member in ["pulse","sift"]:
			var values := game.stats(member)
			var current := ""
			for action in values.weapon_profiles:
				if values.weapon_profiles[action].attribute == "cyber":
					current = action
					break
			if not current.is_empty():
				game.set_line(member,0,"enemy",current)
				continue
			var options := game.inventory.filter(func(item): return item.owner.is_empty() and game.data.items[item.key].get("weapon",{}).get("attribute","") == "cyber")
			options.sort_custom(func(a,b): return _weapon_score(a) > _weapon_score(b))
			if options.is_empty():
				continue
			if _put_counter_weapon(member,options[0]):
				game.set_line(member,0,"enemy","gear:%d" % options[0].id)
		return true

	func _put_counter_weapon(member: String, item: Dictionary) -> bool:
		if game.equip(item.id,member):
			return true
		for prior in game.inventory:
			if prior.owner != member or not game.data.items[prior.key].has("weapon"):
				continue
			if game.unequip(prior.id):
				if game.equip(item.id,member):
					return true
				game.equip(prior.id,member)
		return false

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
		for attempt in (3 if fit_relay else 1):
			var passage: Dictionary = game.data.campaign.freight_passage
			var across_freight: bool = game.position == passage.origin and target == passage.destination
			var path := _path(target)
			if path.is_empty() and target != game.position:
				return _fail("経路なし %s" % target)
			var failure_start := errors.size()
			var started := _party_state() if across_freight else {}
			var items: Array = game.inventory.duplicate(true) if across_freight else []
			if _walk(path):
				if across_freight:
					freight = {"before":started,"after":_party_state(),"arrival_cost":game.facility_cost(target),
						"held_items_preserved":items.all(func(item): return game.inventory.has(item))}
				return true
			if attempt >= 2 or not _can_retry(failure_start):
				return false
			_improve_equipment()
		return false

	func _can_retry(failure_start: int) -> bool:
		if not fit_relay or game.position != game.registered_base or game.underway or errors.size() <= failure_start:
			return false
		recovery_attempts.append_array(errors.slice(failure_start))
		errors.resize(failure_start)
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
		for attempt in (2 if fit_relay else 1):
			var failure_start := errors.size()
			if _fight_site_once():
				return true
			if attempt > 0 or not _can_retry(failure_start):
				return false
			_improve_equipment()
			if not _take_boss_route(at):
				return false
		return false

	func _fight_site_once() -> bool:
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
		return {"units":allies,"energy":game.maintenance,"energy_max":game.maintenance_limit(),"budget":game.capacity_budget(),
			"commitments":game.budget_minimum(),"reserves":game.reserve_count(),"compute":game.compute_held,"capacity":game.total_capacity()}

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
			var extreme := current_battle.enemies.any(func(enemy): return enemy.get("field_tier") == "extreme")
			var before := _party_state()
			while game.combat != null:
				if (extreme or (elite and game.active.size() < 3)) and game.try_retreat():
					break
				var seconds := float(game.data.normal_battle_seconds)
				battle_seconds += maxf(seconds,current_battle.opening_seconds) if current_battle.history.is_empty() else seconds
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
			rewards += 1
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
		var level := int(game.stats("sift").level)
		if level > pace_level:
			# 同じ精算で複数レベル上がっても未到達時刻は補間しない。
			for passed in range(pace_level+1,level+1):
				level_marks[str(passed)] = _elapsed_seconds()
			pace_level = level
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
		return item.has("weapon") or item.has("armor_attribute") or item.get("stat","") == "accuracy"

	func _weapon(key: String, owner: String, line: int) -> void:
		if not fit_relay:
			super(key,owner,line)
			return
		var attribute: String = game.data.items[key].get("weapon",{}).get("attribute","")
		var candidates := game.inventory.filter(func(item): return item.owner.is_empty() and game.data.items[item.key].get("weapon",{}).get("attribute","") == attribute)
		candidates.sort_custom(func(a,b): return _weapon_score(a) > _weapon_score(b))
		for item in candidates:
			if game.equip(item.id,owner):
				game.set_line(owner,line,"enemy","gear:%d" % item.id)
				return

	func _weapon_score(item: Dictionary) -> float:
		var def: Dictionary = game.module_values(item)
		return float(def.value)*int(def.weapon.hits)*game.weapon_rate(def)/100.0

	func _add_field_counter(member: String, attribute: String) -> void:
		if not game.protocol_target_visible("weapon_weak"):
			return
		var values := game.stats(member)
		if values.slots < 2:
			return
		var candidates := game.inventory.filter(func(item):
			return game.data.items[item.key].get("weapon",{}).get("attribute","") == attribute and item.owner in ["",member])
		candidates.sort_custom(func(a,b): return _weapon_score(a) > _weapon_score(b))
		for item in candidates:
			if not item.owner.is_empty() or game.equip(item.id,member):
				var lines: Array = game.protocols[member]
				var basic: Dictionary = lines.back() if not lines.is_empty() else {}
				var counter := "gear:%d" % item.id
				if basic.get("action") == counter:
					return
				if not basic.is_empty():
					game.set_line(member,1,basic.target,basic.action)
				game.set_line(member,0,"weapon_weak",counter)
				return

	func _improve_focus() -> void:
		if not fit_relay or not game.can_edit("gear") or game.stats("pulse").gear_attacks.is_empty():
			return
		if int(game.stats("pulse").accuracy) > 0:
			return
		for key in ["focus_core","focus_lens"]:
			if _equip(key,"pulse") > 0:
				return

	func _improve_equipment() -> void:
		if game.active.size() != 3:
			return
		prep_visits += int(game.can_edit("gear"))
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
		if fit_relay and game.campaign_stage >= 1 and game.can_edit("gear"):
			_add_field_counter("sift","bullet")
			_add_field_counter("pulse","cyber")
			_improve_focus()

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
			"modules":claimed,"first_relay_arrival":first_relay_arrival,"compute":collected_compute,"intakes":intake_history,
			"field_combat_by_block":field_combat,"recovery_attempts":recovery_attempts,"transfers":transfers,"freight":freight,"pace":{"steps":walk_steps,"battle_seconds":battle_seconds,"estimated_seconds":_elapsed_seconds(),"levels":level_marks},"last_battle":fights.back() if not fights.is_empty() else {},"errors":errors}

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
	var seeds := Array(args).filter(func(arg): return arg not in ["--preserve","--fit-first-relay","--train-to-cap"])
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
		route.train_to_cap = args.has("--train-to-cap")
		failed = not route.run() or failed
		print(JSON.stringify({"seed":seed,"result":route.metrics()}))
	quit(int(failed))
