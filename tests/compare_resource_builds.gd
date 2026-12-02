extends SceneTree
## 東ルートのバランスを複数シードで測る。クリア周期は目安であり試験条件ではない。

const Route := preload("res://tests/expedition_route.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var won := false
	for seed: int in [7419,1,42,73,1337,2026]:
		var passed := _measure(seed,"補給",true,false)
		if seed == 7419:
			won = passed
	_measure(7419,"寄り道短縮",false,false)
	_measure(7419,"同装備・Lv1",true,true)
	quit(int(not won))

func _measure(seed: int, profile: String, take_supplies: bool, untrained: bool) -> bool:
	var route := Route.new(seed)
	var game := route.game
	var reached := route.reach_ai(take_supplies)
	if reached and untrained:
		for unit in game.active:
			game._levels[unit] = 1
			game._experience[unit] = 0
			game.hp[unit] = game.stats(unit).hp
	var levels: Array = game.active.map(func(unit): return game.stats(unit).level)
	var first_attempt := game.cycles if reached else -1
	var intake := game.compute_intake.duplicate()
	var before := game.maintenance
	if reached and game.interact():
		route.settle()
	print("%d / %s / 挑戦%d周期 / 終了%d周期 / Lv%s / 交戦%d / 強敵%d / ノード%d / E%d / %s / 取込%s / %s" % [
		seed,profile,first_attempt,game.cycles,levels,route.encounters,route.elite_encounters,route.relays,before,
		"勝利" if game.completed else "未完",intake,route.errors])
	return game.completed
