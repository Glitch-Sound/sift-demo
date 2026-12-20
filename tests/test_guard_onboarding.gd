extends SceneTree
## 初回だけの高出力警備AIを、取得可能な序盤編成で検証する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const TRIALS := 120

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var setup := Tuning.read_campaign()
	if not setup.get("error","").is_empty():
		push_error(setup.error)
		quit(1)
		return
	var config: Dictionary = setup.data
	var failures := 0
	var guard := [_guard_wins(config,1,false),_guard_wins(config,3,false),_guard_wins(config,4,false),_guard_wins(config,1,true)]
	if guard[0] > TRIALS / 5 or guard[1] >= TRIALS / 2 or guard[2] < TRIALS / 4 or guard[3] < TRIALS / 2:
		push_error("本編の高出力警備AIは初期武器寄りLv4、攻撃調整ありLv1が目安")
		failures += 1
	print(JSON.stringify({"boss":"高出力警備AI","initial_lv1":guard[0],"initial_lv3":guard[1],"initial_lv4":guard[2],"fit_lv1":guard[3]}))
	print("初回警備検証: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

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
