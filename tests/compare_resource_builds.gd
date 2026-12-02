extends SceneTree
## 同じ北経路とシードで、接続優先と戦闘優先の配分を比較する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const HOME := Vector2i(1,1)
const OBSERVATORY := Vector2i(6,1)
const NORTH_PATH := [Vector2i(2,1),Vector2i(3,1),Vector2i(4,1),Vector2i(5,1),OBSERVATORY]
const FINAL_PATH := [Vector2i(7,1),Vector2i(8,1),Vector2i(9,1)]

var _game: Session
var _rounds: int
var _boss_rounds: int
var _exploration_spend: int
var _healing_spend: int
var _skipped: int
var _status: String
var _triggers: int

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("seed,配分,結果,接続数,接続容量,総容量,攻撃,最大エネルギー,保管枠,予備,見送り,総ラウンド,最終ラウンド,移動開通エネルギー,回復エネルギー,残エネルギー,帰還周期,トリガー発動")
	var baseline_wins := 0
	for seed: int in [7419,1,42]:
		for profile in ["接続","戦闘"]:
			if _compare(seed,profile) and seed == 7419:
				baseline_wins += 1
	quit(int(baseline_wins != 2))

func _compare(seed: int, profile: String) -> bool:
	_game = Session.new(Tuning.read().data,seed)
	_rounds = 0
	_boss_rounds = 0
	_exploration_spend = 0
	_healing_spend = 0
	_skipped = 0
	_status = ""
	_triggers = 0
	var stop := "初回補給"
	if _walk(NORTH_PATH.slice(0,2)) and _game.return_to_base():
		_equip("force")
		_equip("actions")
		stop = "観測ネットワーク"
		if _walk(NORTH_PATH) and _game.connect_facility(OBSERVATORY) and _game.register_base():
			stop = "編成"
			if _prepare_party(profile) and _game.set_trigger("sift",0,"ally_hp_cross_below","heal") and _game.move_line("sift",1,-1) and _game.return_to_base():
				stop = "最終AI前"
				if _walk(FINAL_PATH) and _game.interact():
					stop = "最終AI"
					_resolve()
	var result := "勝利" if _game.completed else stop + "で終了" + _status
	print("%d,%s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [
		seed,profile,result,_game.connected_facilities.size(),_game.connection_capacity(),_game.used_capacity(),_game.stats("sift").attack,
		_game.maintenance_limit(),_game.reserve_limit(),_game.reserve_count(),_skipped,_rounds,_boss_rounds,
		_exploration_spend,_healing_spend,_game.maintenance,_game.cycles,_triggers])
	return _game.completed

func _prepare_party(profile: String) -> bool:
	if profile == "接続":
		for item: Dictionary in _game.inventory:
			if item.key == "force" and item.owner == "sift":
				if not _game.unequip(item.id):
					return false
				break
	else:
		if not _game.disconnect_facility(HOME):
			return false
		var budget := _game.capacity_budget()
		budget.maintenance = maxi(int(_game.budget_minimum().maintenance),int(budget.maintenance)-3)
		budget.storage = maxi(int(_game.budget_minimum().storage),int(budget.storage)-2)
		budget.facility = _game.connection_capacity()
		budget.components = int(budget.hardware) - int(budget.maintenance) - int(budget.storage) - int(budget.facility)
		if not _game.apply_capacity_plan(budget):
			return false
	return _game.set_active("pulse",true) and _game.set_line("pulse",0,"enemy","skill:surge")

func _walk(points: Array) -> bool:
	for point: Vector2i in points:
		if _game.tile_at(point) == "X" and not _game.opened.has(point):
			if not _game.clear_tile(point):
				_resolve()
				return false
			_exploration_spend += int(_game.data.debris_cost)
		if not _game.move(point-_game.position):
			_resolve()
			return false
		_exploration_spend += _game.move_cost()
		if not _resolve() or _game.position != point:
			return false
	return true

func _equip(key: String) -> void:
	for item: Dictionary in _game.inventory:
		if item.key == key and item.owner.is_empty():
			_game.equip(item.id,"party" if key == "maintenance_cell" else "sift")
			return

func _resolve() -> bool:
	while _game.combat != null:
		_game.step_battle()
	var survived := true
	if not _game.summary.is_empty():
		var report := _game.summary
		_rounds += int(report.round)
		_healing_spend += int(report.total_spend)
		_triggers += int(report.triggered.sift)
		if report.boss:
			_boss_rounds = int(report.round)
		survived = report.result != "wipe"
		if not survived:
			_status = "・全滅"
	if not _game.loot.is_empty() or not _game.summary.is_empty():
		var decisions: Array[bool] = []
		var free := _game.reserve_free()
		for index in _game.loot.size():
			decisions.append(index < free)
		_skipped += decisions.count(false)
		_game.confirm_loot(decisions)
	_game.dismiss_recruitment()
	if not _game.return_alert.is_empty():
		_status = "・エネルギー切れ"
		_game.dismiss_return_alert()
		return false
	return survived
