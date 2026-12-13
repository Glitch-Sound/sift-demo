extends SceneTree
## コントローラーのイベントで起動、地図、ダイアログと結果を操作する回帰検査。

const Scene := preload("res://game/main.tscn")
const Capacity := preload("res://game/capacity.gd")
var screen
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(value: bool, title: String) -> bool:
	if not value:
		failures += 1
		push_error(title)
	return value

func _send_button(index: int, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = index as JoyButton
	event.pressed = down
	root.push_input(event,true)

func _frames() -> void:
	for phase in 3:
		if is_instance_valid(screen) and screen._story_transition != null and screen._story_transition.is_valid():
			screen._story_transition.custom_step(3.0)
	for frame in 3:
		await process_frame

func _press(index: int) -> void:
	_send_button(index,true)
	_send_button(index,false)
	await _frames()

func _axis(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	root.push_input(event,true)
	await _frames()

func _control(id: String) -> Control:
	return screen.find_child(id,true,false) as Control

func _focus() -> String:
	var active := root.gui_get_focus_owner()
	return "" if active == null else String(active.name)

func _finish() -> void:
	print("コントローラー: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

# REQ-073-S01
func _start_and_explore() -> bool:
	for press in 3:
		await _press(JOY_BUTTON_A)
	if not _expect(screen.game != null and not screen._prologue_open and screen._block_intro.is_empty(),
			"決定でタイトルから冒頭を進める"):
		return false
	var before: float = screen._map_zoom
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	var lower: float = screen._map_zoom
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	_expect(lower < before and screen._map_zoom > lower,"左右のショルダーで地図倍率を変える")
	return true

# REQ-073-S02 / REQ-073-S03
func _menus_and_budget() -> void:
	var at: Vector2i = screen.game.position
	await _press(JOY_BUTTON_B)
	_expect(_focus() == "Resources","キャンセルでメニューの先頭を選ぶ")
	await _press(JOY_BUTTON_DPAD_DOWN)
	_expect(_focus() == "Loadout" and screen.game.position == at,"メニューの方向入力は地図を動かさない")
	await _press(JOY_BUTTON_DPAD_UP)
	await _press(JOY_BUTTON_A)
	if not _expect(_control("PadBudgetBoundary0") != null and _focus() == "PadBudgetBoundary0","決定で配分の最初の境界を選べる"):
		return
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_expect(_focus() == "PadBudgetBoundary1","右で隣の境界を選ぶ")
	screen._render()
	await _frames()
	_expect(_focus() == "PadBudgetBoundary1","再描画後も同じ境界を選択する")
	await _press(JOY_BUTTON_DPAD_LEFT)
	var before: Dictionary = screen.game.capacity_budget()
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_expect(screen._draft_budget.maintenance == before.maintenance+1 and screen.game.capacity_budget() == before,
		"方向で下書きだけを1ずつ更新する")
	await _press(JOY_BUTTON_B)
	_expect(screen._draft_budget == before and _control("ApplyBudget").disabled,"編集中のキャンセルは変更を取り消す")
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	_expect(screen._draft_budget.maintenance == before.maintenance+1,"決定で下書きを残す")
	await _press(JOY_BUTTON_DPAD_DOWN)
	_expect(_focus() == "ApplyBudget","下で適用を選ぶ")
	await _press(JOY_BUTTON_A)
	_expect(screen.game.capacity_budget().maintenance == before.maintenance+1,"適用でゲーム状態を更新する")
	await _press(JOY_BUTTON_DPAD_UP)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	_expect(_focus() == "Resources" and screen.game.position == at
		and screen.game.capacity_budget().maintenance == before.maintenance+1,"閉じると未適用の変更を捨て元のメニューへ戻る")

# REQ-073-S04
func _edit_and_settle() -> void:
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	if not _expect(_control("LinesTab") != null,"コントローラーで編成管理を開く"):
		return
	# 候補の親子関係を検証するため、候補選択の開始地点だけをテストで指定する。
	_control("LinesTab").grab_focus()
	await _press(JOY_BUTTON_A)
	if not _expect(_control("AddLine") != null or _control("OpenUnitFormation") != null,"タクティカルを決定で開く"):
		return
	var options: Array[String] = ["one","two"]
	var chosen: Array[String] = []
	screen._open_protocol_picker("候補",options,options,"one",func(key): chosen.append(key),_control("LinesTab"))
	await _frames()
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	_expect(chosen == ["two"] and _control("ProtocolPicker") == null,"候補は方向と決定で選択できる")
	screen._open_protocol_picker("候補",options,options,"one",func(key): chosen.append(key),_control("LinesTab"))
	await _frames()
	await _press(JOY_BUTTON_B)
	_expect(chosen == ["two"] and _control("LoadoutPanel") != null,"取消は選択せず親ダイアログへ戻る")
	await _press(JOY_BUTTON_B)
	await _press(JOY_BUTTON_B)
	screen.game.data.regions[0].chance = 0.0
	var at: Vector2i = screen.game.position
	await _axis(0.9)
	var moved: Vector2i = screen.game.position
	_expect(moved == at+Vector2i.RIGHT,"左スティックで隣接マスに移動する")
	await _axis(0.95)
	_expect(screen.game.position == moved,"倒したスティックで移動を重複させない")
	await _axis(0.0)
	await _press(JOY_BUTTON_DPAD_LEFT)
	_expect(screen.game.position == at,"十字キーでも移動する")

# REQ-073-S04, REQ-012-S09
func _settle_battle() -> void:
	var game = screen.game
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	game._protocol_battles = 5
	game.data.protocol_analysis_drop_percent = 100
	if not _expect(game.start_battle(["scout"],false),"通常戦闘の検証状態を用意する"):
		return
	for index in 100:
		if not game.combat.result.is_empty():
			break
		game.step_battle(false)
	_expect(not game.combat.result.is_empty(),"決着後のコントローラー入力を検証する")
	screen._render()
	await _frames()
	await _press(JOY_BUTTON_A)
	_expect(_control("ProtocolAnalysisNotice") != null and _focus() == "CloseProtocolAnalysis"
		and _control("ReportPanel") != null,"結果の上に出る初回解析の決定操作にフォーカスする")
	await _press(JOY_BUTTON_A)
	if not _expect(_control("ReportPanel") != null and _control("ContinueBattle") != null,"決定で解析通知だけを閉じて結果の操作に戻る"):
		return
	await _press(JOY_BUTTON_B)
	_expect(_control("ReportPanel") != null and not game.summary.is_empty(),"取消だけでは戦闘結果を確定しない")
	var choice := _control("LootChoice_0") as CheckButton
	if _expect(choice != null,"報酬の候補を表示する"):
		choice.grab_focus()
		var was_selected := choice.button_pressed
		await _press(JOY_BUTTON_A)
		_expect(choice.button_pressed != was_selected and screen._loot_selection[0] != was_selected,"決定で報酬候補の選択を切り替える")
	_control("ContinueBattle").grab_focus()
	await _press(JOY_BUTTON_A)
	_expect(game.summary.is_empty() and game.combat == null,"決定で報酬を精算し戦闘を終了する")

func _run() -> void:
	screen = Scene.instantiate()
	screen._coach_enabled = false
	screen._preferences_path = "user://controller-test-%d.cfg" % OS.get_process_id()
	root.add_child(screen)
	current_scene = screen
	await _frames()
	if await _start_and_explore():
		await _menus_and_budget()
		await _edit_and_settle()
		await _settle_battle()
	_finish()
