extends RefCounted
## 既定配置の東ルートを、実際の移動・帰還・戦闘で試走する。

const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
const AI := Vector2i(17,1)
const HOME := Vector2i(1,1)
const PULSE := Vector2i(21,8)
const PATCH := Vector2i(2,5)
const KEEP := ["force","actions","scatter","cells","maintenance_cell","coil","reinforced_mesh","repair_cache","capacitor","phase_lance","flux_core"]

var game: Session
var encounters := 0
var elite_encounters := 0
var encounter_keys := {}
var acquisitions := {}
var relays := 0
var errors: Array[String] = []

func _init(seed: int) -> void:
	game = Session.new(Tuning.read().data,seed)

## リレーを更新しながら、通常のゲーム操作で最終AIへ到達する。
func reach_ai(take_supplies := true, stop_before_ai := false) -> bool:
	if not _walk([Vector2i(2,1),Vector2i(3,1)]) or not _return():
		return false
	_equip("maintenance_cell","party")
	_equip("force","sift")
	_equip("actions","sift")
	game.set_trigger("sift",0,"ally_hp_cross_below","heal")
	var patch_route := [Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5),PATCH]
	var campaign := game.data.has("campaign")
	var patch_branch := [Vector2i(2,6),Vector2i(2,7),Vector2i(2,8),Vector2i(1,8),Vector2i(1,9),Vector2i(1,10),Vector2i(1,11),
		Vector2i(1,12),Vector2i(1,13),Vector2i(2,13),Vector2i(2,14),Vector2i(2,15),Vector2i(2,16)] if campaign else []
	var pulse_branch := [Vector2i(21,9),Vector2i(21,10),Vector2i(21,11),Vector2i(20,11),Vector2i(19,11)] if campaign else []
	var refill_plan := Callable()
	if campaign:
		var extra := (patch_branch.size()+pulse_branch.size())*int(game.data.move_cost)
		var storage_shift := mini(12,game.reserve_free())
		refill_plan = _allocate_expedition.bind(19+extra-storage_shift,1,storage_shift)
	if not _walk(patch_route+patch_branch) or not _checkpoint(refill_plan):
		return false
	var patch_exit := _reverse_branch(PATCH,patch_branch)
	if not campaign:
		_allocate_expedition(19,1)
	game.set_active("patch",true)
	# 新規加入時は攻撃1行。先頭に回復を追加し、対象がいなければ攻撃する。
	if not game.set_line("patch",1,"low","skill:mend") or not game.move_line("patch",1,-1):
		return _fail("PATCHに回復を設定")
	var cache := patch_exit + _east_from(3,5,5)
	if take_supplies:
		cache += [Vector2i(6,5),Vector2i(6,6),Vector2i(7,6),Vector2i(8,6)]
	if not _walk(cache) or not _return():
		return false
	_weapon("scatter","patch",1)
	_equip("cells","sift")
	var east := patch_exit + _east_from(3,11,5) + [Vector2i(11,4),Vector2i(12,4),Vector2i(12,5)]
	var pulse_route := _east_from(13,21,5) + [Vector2i(21,6),Vector2i(21,7),PULSE]
	if not _walk(east) or not _walk(pulse_route+pulse_branch) or not _checkpoint():
		return false
	var pulse_exit := _reverse_branch(PULSE,pulse_branch)
	_allocate_expedition(23,0)
	game.set_active("pulse",true)
	game.set_line("pulse",0,"enemy","skill:surge")
	_equip("force","pulse")
	_equip("reinforced_mesh","pulse")
	_weapon("coil","patch",1)
	var side := pulse_exit + [Vector2i(22,8),Vector2i(23,8),Vector2i(23,9),Vector2i(23,10),Vector2i(24,10),Vector2i(25,10),
		Vector2i(26,10),Vector2i(26,9),Vector2i(26,8)]
	var bottom := pulse_exit + _east_from(22,29,8)
	var right := [Vector2i(29,7),Vector2i(29,6),Vector2i(29,5),Vector2i(29,4),Vector2i(29,3),Vector2i(29,2)]
	var core := [Vector2i(28,2),Vector2i(27,2),Vector2i(27,1),Vector2i(26,1),Vector2i(25,1),Vector2i(24,1),
		Vector2i(24,2),Vector2i(23,2),Vector2i(22,2),Vector2i(21,2),Vector2i(20,2),Vector2i(19,2)]
	if take_supplies:
		if not _walk(side) or not _return():
			return false
		_equip("capacitor","party")
		_equip("repair_cache","patch")
		_allocate_expedition(8,0,14)
		if not _walk(bottom + right + core) or not _return():
			return false
		_equip("flux_core","pulse")
		_weapon("phase_lance","pulse",0)
		game.set_line("pulse",1,"enemy","skill:surge")
		if game.available_actions("patch").has("skill:restore"):
			game.set_line("patch",0,"low","skill:restore")
		# 装備を揃えたうえで不足する経験値は、中枢付近の再探索で補う。
		for _prep in (0 if game.data.has("campaign") else 3):
			if game.stats("pulse").level >= 6:
				break
			if not _walk(bottom + right) or not _return():
				return false
	return _walk(bottom + right + core + [Vector2i(18,2),Vector2i(17,2)]) and (stop_before_ai or _walk([AI]))

## 報酬まで精算し、全滅や自動帰還がなければ真を返す。
func settle() -> bool:
	var old_pos := game.position
	if game.combat != null:
		encounters += 1
		for actor in game.combat.enemies:
			encounter_keys[actor.key] = true
			if actor.key in ["sentinel","warden","patrol"] and game.position != AI:
				elite_encounters += 1
		while game.combat != null:
			if game.combat.opening_seconds > 0.0 and game.active.size() < 3 and game.try_retreat():
				break
			game.step_battle()
	if game.summary.get("result") == "wipe":
		return _fail("全滅 %s" % old_pos)
	if not game.loot.is_empty() or not game.summary.is_empty():
		var remaining := game.reserve_free()
		var decisions: Array[bool] = []
		var kept := {}
		for key in game.loot:
			var take: bool = remaining > 0 and key in KEEP and not kept.has(key) and _is_useful(key)
			decisions.append(take)
			if take:
				kept[key] = true
				acquisitions[key] = true
				remaining -= 1
		if not game.confirm_loot(decisions):
			return _fail("獲得を確定できない")
	game.dismiss_recruitment()
	if not game.return_alert.is_empty():
		var reason: String = game.return_alert.reason
		game.dismiss_return_alert()
		return _fail("%s %s" % [old_pos,reason])
	return true

func _reverse_branch(junction: Vector2i, branch: Array) -> Array:
	if branch.is_empty():
		return []
	var reverse := [junction] + branch.slice(0,-1)
	reverse.reverse()
	return reverse

func _east_from(first: int,last: int,y: int) -> Array:
	var points := []
	for x in range(first,last+1):
		points.append(Vector2i(x,y))
	return points

func _walk(points: Array) -> bool:
	for point: Vector2i in points:
		if game.tile_at(point) in ["X","D"] and not game.opened.has(point):
			if not game.clear_tile(point) or not settle():
				return _fail("開通 %s" % point)
		if not game.move(point - game.position) or not settle() or game.position != point:
			return _fail("到達 %s" % point)
	return true

func _return() -> bool:
	if not game.return_to_base():
		return _fail("帰還できない")
	return true

func _checkpoint(before_refill := Callable()) -> bool:
	var old := game.registered_base
	if not game.connect_facility(game.position) or not game.register_base():
		return _fail("ノード接続")
	if not game.disconnect_facility(old):
		return _fail("以前のノードを解除")
	relays += 1
	if before_refill.is_valid():
		before_refill.call()
	return _return()

func _allocate_expedition(energy: int, network: int, storage := 0) -> void:
	var amount := energy + network
	var budget := game.capacity_budget()
	budget.software -= amount
	budget.skill -= amount
	budget.hardware += amount
	budget.maintenance += energy + storage
	budget.storage -= storage
	budget.facility += network
	game.apply_capacity_plan(budget)

func _equip(key: String, owner: String) -> int:
	for item in game.inventory:
		if item.key == key and item.owner.is_empty() and game.equip(item.id,owner):
			return item.id
	return -1

func _weapon(key: String, owner: String, line: int) -> void:
	var id := _equip(key,owner)
	if id > 0:
		game.set_line(owner,line,"enemy","gear:%d" % id)

func _is_useful(key: String) -> bool:
	return game.inventory.filter(func(item): return item.key == key).size() < (2 if key in ["force","cells"] else 1)

func _fail(message: String) -> bool:
	errors.append("%s: %s / %s / 周期%d / EN%d" % [message,game.position,game.notice,game.cycles,game.maintenance])
	return false
