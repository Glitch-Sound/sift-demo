extends SceneTree

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Scene := preload("res://game/main.tscn")
const SaveSlot := preload("res://game/save_slot.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(good: bool, reason: String) -> void:
	if not good:
		failures += 1
		push_error(reason)

func _run() -> void:
	_check_observation()
	_check_later_wins()
	_check_basic_and_special()
	await _check_notice()
	if failures == 0:
		print("戦闘ログ解析: 成功")
	quit(1 if failures else 0)

func _battle_game() -> Session:
	var data: Dictionary = Tuning.read_campaign().data
	return Session.new(data,7419)

func _finish(game: Session, result: String) -> void:
	game.combat.result = result
	game._settle_battle()

func _continue(game: Session) -> bool:
	var decisions := []
	decisions.resize(game.loot.size())
	decisions.fill(false)
	return game.confirm_loot(decisions)

# REQ-012-S04, REQ-012-S09
func _check_observation() -> void:
	var game := _battle_game()
	game.data.items.virus_fixture = game.data.items.cutter.duplicate(true)
	game.data.items.virus_fixture.weapon.status = "virus"
	game.grant("virus_fixture")
	_expect(not game.protocol_target_visible("enemy_virus_on"),"感染モジュールの入手で系統を開かない")
	game._protocol_wins = 500
	game._unlock_protocol_on_victory()
	game.start_battle(["scout"],false)
	var battle := game.combat
	var enemy: Dictionary = battle.enemies[0]
	var ally: Dictionary = battle.allies[0]
	battle._apply_status(ally,enemy,"shock",0,{})
	battle._apply(enemy,ally,{"effect":"attack","rate":0,"power":3,"attribute":"impact"},{})
	battle._apply_status(enemy,ally,"virus",0,{})
	battle._apply(enemy,ally,{"effect":"attack","rate":100,"power":20,"attribute":"bullet"},{},true)
	_finish(game,"retreat")
	_expect(game.summary.get("protocol_analysis",[]) == ["bullet","virus"],"敵から実際に受けた貫通と感染だけを最初に解析する")
	_expect(game.protocol_target_visible("enemy_virus_on") and game.protocol_target_visible("enemy_bullet_weak")
		and not game.protocol_target_visible("enemy_shock_on") and not game.protocol_target_visible("enemy_impact_weak"),
		"初回の確定条件だけを取得し、味方の攻撃と不発の属性を解放しない")
	_expect(_continue(game),"解析の報告から通常どおり探索へ戻れる")
	game.start_battle(["scout"],false)
	battle = game.combat
	battle._apply_status(battle.enemies[0],battle.allies[0],"virus",0,{})
	_finish(game,"retreat")
	_expect(game.summary.get("protocol_analysis",[]).is_empty(),"同系統の再観測では通知しない")

# REQ-012-S10
func _check_later_wins() -> void:
	var game := _battle_game()
	game.data.protocol_analysis_drop_percent = 100
	game.start_battle(["scout"],false)
	game.combat._apply_status(game.combat.enemies[0],game.combat.allies[0],"virus",0,{})
	_finish(game,"win")
	_expect(game.summary.get("protocol_analysis",[]) == ["virus"] and game.summary.get("protocol_analysis_drop","").is_empty(),
		"初回の戦闘では確定報酬のみ")
	_expect(_continue(game),"初回の勝利を精算する")
	game.data.protocol_analysis_drop_percent = 0
	game.start_battle(["scout"],false)
	_finish(game,"win")
	_expect(game.summary.get("protocol_analysis_drop","").is_empty(),"解放後も抽選に外れれば追加取得しない")
	_expect(_continue(game),"非当選の勝利を精算する")
	game.data.protocol_analysis_drop_percent = 100
	var path := "user://protocol-analysis-test.dat"
	_expect(SaveSlot.write(game,path) == OK,"取得履歴を保存する")
	var restored := SaveSlot.read(game.data,path)
	DirAccess.remove_absolute(path)
	if restored.error != OK:
		_expect(false,"取得履歴を読み込める")
		return
	game = restored.game
	_expect(game.protocol_target_visible("enemy_virus_on"),"保存後も系統の最初の条件を保持する")
	var drops := {}
	for i in 4:
		game.start_battle(["scout"],false)
		_finish(game,"win")
		var drop: String = game.summary.get("protocol_analysis_drop","")
		if i == 3:
			_expect(drop.is_empty(),"全条件取得後は重複抽選しない")
		else:
			_expect(not drop.is_empty() and not drops.has(drop),"既に解析した系統の次の未取得条件だけを勝利で得る")
			drops[drop] = true
		_expect(_continue(game),"追加取得後の勝利を精算する")
	_expect(game.protocol_target_visible("enemy_virus_off") and game.protocol_target_visible("ally_virus_on")
		and game.protocol_target_visible("ally_virus_off") and not game.protocol_target_visible("enemy_delay_on"),
		"感染の残り3条件だけを取得できる")


# REQ-012-S09
func _check_notice() -> void:
	var screen = Scene.instantiate()
	screen._coach_enabled = false
	root.add_child(screen)
	var game := _battle_game()
	game._read_block_intros[1] = true
	screen._start(game)
	screen._prologue_open = false
	screen._block_intro.clear()
	game.start_battle(["scout"],false)
	game.combat._apply_status(game.combat.enemies[0],game.combat.allies[0],"virus",0,{})
	_finish(game,"win")
	screen._render()
	var report := screen._screen.get_child(-2) as Control
	var notice := screen.find_child("ProtocolAnalysisNotice",true,false) as TextureRect
	var label := screen.find_child("ProtocolAnalysisTitle",true,false) as Label
	var button := screen.find_child("CloseProtocolAnalysis",true,false) as Button
	_expect(notice != null and notice == screen._story_shade and label != null and label.text == "戦闘ログを解析"
		and button != null and button.flat and button.disabled and notice.modulate.a == 0.0
		and (button.get_parent() as HBoxContainer).alignment == BoxContainer.ALIGNMENT_END
		and report.find_child("ReportPanel",true,false) != null and report.get_index() < notice.get_index()
		and not report.can_process(),
		"戦闘結果が先に見え、背面への入力を止めたまま通知を重ねる")
	if notice != null:
		screen._story_transition.custom_step(0.16)
		_expect(notice.modulate.a == 0.0 and button.disabled,"結果だけが先に見える間を置く")
		screen._story_transition.custom_step(2.0)
		_expect(notice.modulate.a > 0.9 and not button.disabled,"既存の帯が結果の上でフェードインする")
		var tap := InputEventScreenTouch.new()
		tap.pressed = false
		notice.gui_input.emit(tap)
		await create_timer(1.0).timeout
		_expect(screen.find_child("ProtocolAnalysisNotice",true,false) == null
			and is_instance_valid(report) and report.get_parent() == screen._screen and report.can_process()
			and report.find_child("ContinueBattle",true,false) != null and not game.summary.is_empty(),
			"背景のタップで通知だけを閉じ、同じ結果画面の操作に戻る")
		screen._render()
		_expect(screen.find_child("ProtocolAnalysisNotice",true,false) == null,"戦闘結果の再描画で初回通知を再表示しない")
	screen.queue_free()


# REQ-012-S04, REQ-012-S11
func _check_basic_and_special() -> void:
	var game := _battle_game()
	game.data.protocol_basic_drop_percent = 0
	game.data.protocol_special_drop_percent = 100
	for i in 2:
		game.start_battle(["scout"],false)
		_finish(game,"win")
		_expect(_continue(game),"勝利を精算する")
	_expect(not game.protocol_target_visible("enemy_any"),"2勝しても抽選が外れれば基本条件は取得しない")
	game.data.protocol_basic_drop_percent = 100
	game.start_battle(["scout"],false)
	_finish(game,"win")
	_expect(game.protocol_target_visible("enemy_any") and not game.protocol_target_visible("ally_any"),
		"勝利で当選すると次の基本条件だけを取得する")
	_expect(_continue(game),"基本条件の取得後に探索へ戻る")
	game.data.items.row_fixture = game.data.items.cutter.duplicate(true)
	game.data.items.row_fixture.weapon.pattern = "row"
	game.grant("row_fixture")
	_expect(not game.protocol_target_visible("enemy_row"),"列攻撃モジュールの入手だけで条件を開かない")
	game.start_battle(["scout","runner"],false)
	var battle := game.combat
	var ally: Dictionary = battle.allies[0]
	var enemy: Dictionary = battle.enemies[0]
	var other: Dictionary = battle.enemies[1]
	battle._apply(ally,enemy,{"effect":"attack","rate":100,"power":200,"pattern":"row"},{},true)
	battle._apply(ally,other,{"effect":"attack","rate":100,"power":1,"pattern":"column"},{},true)
	battle._damage(other,ally,int(ally.hp),{})
	_finish(game,"wipe")
	_expect(game.summary.get("protocol_special",[]) == ["enemy_row","ally_down"] and game.protocol_target_visible("enemy_row")
		and game.protocol_target_visible("ally_down") and not game.protocol_target_visible("enemy_column"),
		"横の撃破と味方戦闘不能のみ解析し、倒せなかった縦は解放しない")
