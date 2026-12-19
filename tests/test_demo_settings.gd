extends SceneTree
## 起動、手動セーブ、設定と言語の表示が同じセッションにつながることを確認する。

const Main := preload("res://game/main.gd")
const Scene := preload("res://game/main.tscn")
const Saves := preload("res://game/save_slot.gd")
const Session := preload("res://game/session.gd")
var screen: Main
var failed := 0
var save_path := "user://settings-check-%d-%d.dat" % [OS.get_process_id(),Time.get_ticks_usec()]
var options_path := save_path + ".cfg"

func _initialize() -> void:
	call_deferred("_run")

func _spawn(enable_coach := false) -> void:
	screen = Scene.instantiate()
	screen._coach_enabled = enable_coach
	screen._save_path = save_path
	screen._preferences_path = options_path
	root.add_child(screen)
	current_scene = screen
	await _frames()

func _expect(ok: bool, description: String) -> bool:
	if not ok:
		failed += 1
		push_error(description)
	return ok

func _frames() -> void:
	# 演出の時間経過は REQ-053-S03 で確認し、他の画面テストは完了後を検証する。
	for _phase in range(3):
		if is_instance_valid(screen) and screen._story_transition != null and screen._story_transition.is_valid():
			screen._story_transition.custom_step(3.0)
	for frame in 3:
		await process_frame

func _button(id: String) -> Button:
	return screen.find_child(id,true,false) as Button

func _click(id: String) -> void:
	var button := _button(id)
	if _expect(button != null and not button.disabled,"押せるボタンがある: " + id):
		button.pressed.emit()
	await _frames()

# REQ-062-S01 / REQ-062-S03 / REQ-062-S04
func _run() -> void:
	await _spawn()
	if _expect(_button("EntryLoad") != null,"起動時にロードを表示する"):
		_expect(_button("EntryLoad").disabled and screen.game == null and screen.find_child("SaveCompatibility",true,false) != null,
			"未保存のロードを無効にし開発中の注意を表示する")
	await _click("StartNewGame")
	await _click("PrologueContinue")
	await _click("CloseBlockIntro")
	if not _expect(screen.game != null,"新規開始で探索へ進む"):
		_finish()
		return
	if OS.get_cmdline_user_args().has("--probe-module-locale"):
		_check_module_catalog_locales()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--probe-node-tab-visibility"):
		await _check_node_block_visibility()
		_finish()
		return
	if OS.get_cmdline_user_args().has("--probe-node-tabs"):
		await _check_node_block_tabs()
		_finish()
		return
	_check_module_catalog_locales()
	await _check_japanese_resource_descriptions()
	await _check_node_block_visibility()
	await _check_node_block_tabs()
	await _check_list_dialogs()
	await _check_backdrop_input()
	# REQ-064-S02
	var settings := _button("DemoSettings")
	var manual := _button("DemoManual")
	_expect(settings != null and manual != null and manual.icon != null
		and _button("DeveloperTools") == null and settings.get_parent() == manual.get_parent()
		and settings.get_index() == manual.get_index()+1
		and settings.get_index() == settings.get_parent().get_child_count()-1,"マニュアル、設定の順に並び管理者アイコンは置かない")
	var game := screen.game
	var before := Saves.signature(game)
	var opened: Array[bool] = []
	screen._manual_opener = func(): opened.append(true)
	await _click("DemoManual")
	_expect(opened.size() == 1 and screen.game == game and before == Saves.signature(game),"ガイドを開いても探索を変えない")
	await _click("DemoSettings")
	await _click("CloseDemoSettings")
	settings = _button("DemoSettings")
	_expect(settings.has_focus() and not settings.get_node("FocusHint").visible and settings.get_tooltip().is_empty(),
		"設定を閉じた直後は操作名を残さず、フォーカスを戻す")
	var motion := InputEventMouseMotion.new()
	motion.position = settings.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion,true)
	await _frames()
	_expect(not settings.get_tooltip().is_empty(),"マウスを合わせ直すと設定の説明を表示できる")
	_button("DemoManual").grab_focus()
	await _frames()
	_expect(_button("DemoManual").get_node("FocusHint").visible,"キーボードで選び直すと操作名を表示する")
	await _click("DemoManual")
	_expect(not _button("DemoManual").get_node("FocusHint").visible,"マニュアルを別ウインドウで開いても操作名を残さない")
	var at := Vector2i(3,1)
	game._arrive(at,"C",false)
	screen._render()
	await _frames()
	_expect(not Saves.can_save(game),"候補の精算前はセーブできない")
	await _check_pending_loot_backdrop()
	await _click("ConfirmLoot")
	await _click("DemoSettings")
	screen._coach_seen = {"map":true,"compute":true,"capacity":true,"loadout":true}
	await _click("DemoSave")
	_expect(Saves.exists(save_path) and screen.find_child("SaveConfirmPanel",true,false) == null
		and screen.find_child("SaveFeedback",true,false) != null,"空の枠には確認なしで保存する")
	var saved_signature := Saves.signature(game)
	var picker := screen.find_child("DemoLanguage",true,false) as OptionButton
	if _expect(picker != null and picker.item_count == 3,"言語を3種類から選べる"):
		picker.item_selected.emit(2)
	await _frames()
	_expect(screen._language_mode == "en" and Saves.signature(game) == saved_signature
		and screen.find_child("DemoSettingsPanel",true,false) != null
		and _button("DemoLoad").text == "Load","英語にしても探索状態と設定画面を保つ")
	_check_compact_english_battle_copy()
	await _check_english_resource_dashboard()
	await _click("DemoSave")
	_expect(screen.find_child("SaveConfirmPanel",true,false) != null,"上書き前に確認する")
	await _cancel_save_on_backdrop()
	await _click("DemoLoad")
	_expect(screen.find_child("SaveConfirmPanel",true,false) == null and screen.game != game
		and screen.game.position == at,"未保存の進行がなければ確認なしでロードする")
	game = screen.game
	game._arrive(Vector2i(2,1),".",false)
	screen._render()
	await _frames()
	await _click("DemoSettings")
	await _click("DemoLoad")
	_expect(screen.find_child("SaveConfirmPanel",true,false) != null,"進行を巻き戻す前に確認する")
	await _click("CancelSaveConfirm")
	_expect(screen.game.position == Vector2i(2,1),"取り消しても未保存の移動を残す")
	await _click("DemoLoad")
	await _click("AcceptSaveConfirm")
	_expect(screen.game.position == at and screen.game.emptied_chests.has(at),"ロードで位置と周期の開封を復元する")
	screen.free()
	await _spawn(true)
	_expect(not _button("EntryLoad").disabled and _button("EntryLoad").text == "Load","次の起動でも保存と英語設定を維持する")
	await _click("EntryLoad")
	_expect(screen.game != null and screen.game.position == at
		and screen.find_child("Prologue",true,false) == null,"起動時のロードはプロローグを飛ばす")
	await _check_restored_guides()
	_finish()

# REQ-062-S04
func _check_module_catalog_locales() -> void:
	var locale := preload("res://game/localization.gd")
	var previous := locale.language()
	var pool := VBoxContainer.new()
	var japanese := RegEx.create_from_string("[ぁ-ゟァ-ヿ一-龯]")
	var english_prose := RegEx.create_from_string("[A-Za-z]+(?:[ -]+[A-Za-z]+){2,}")
	var hate_notes := {
		"hate_beacon":["味方1体が通常の単体攻撃で狙われやすくなる · 味方のヘイト上昇","Draws normal single-target attacks more often · Raise ally threat"],
		"hate_beacon_hunger":["味方1体が通常の単体攻撃でさらに狙われやすくなる · 味方のヘイト上昇","Draws normal single-target attacks much more often · Raise ally threat"],
		"hate_veil":["味方1体が通常の単体攻撃で狙われにくくなる · 味方のヘイト低下","Draws normal single-target attacks less often · Lower ally threat"],
		"hate_veil_hunger":["味方1体が通常の単体攻撃でさらに狙われにくくなる · 味方のヘイト低下","Draws normal single-target attacks much less often · Lower ally threat"],
	}
	for lang in ["ja","en"]:
		locale.apply(lang)
		var rows := screen.game.collection_entries("modules",true)
		_expect(rows.size() == screen.game.data.items.size(),"図鑑に全モジュールの翻訳を確認できる: "+lang)
		for row: Dictionary in rows:
			var item: Dictionary = screen.game.data.items[row.key]
			var entry := screen._module_comparison_entry(pool,row,item.has("weapon"),item.has("armor_attribute")).get_parent()
			var note := entry.get_node_or_null("CatalogModuleNote") as Label
			if item.has("support") and note != null:
				_expect(not note.text.ends_with(" · 2ラウンド") and not note.text.ends_with(" · 2 rounds"),
					"干渉器の説明に持続ラウンドの定型句を付けない: %s %s" % [lang,row.key])
			if hate_notes.has(row.key):
				_expect(note != null and note.text == hate_notes[row.key][0 if lang == "ja" else 1],
					"誘導符と隠蔽符は効果を期間の併記なしで指定言語で示す: %s %s" % [lang,row.key])
			for cell: Label in entry.find_children("*","Label",true,false):
				var mismatch: bool = japanese.search(cell.text) != null if lang == "en" else cell == note and english_prose.search(cell.text) != null
				_expect(not mismatch,"モジュール図鑑の行に別言語が混ざらない: %s %s %s" % [lang,row.key,cell.text])
			entry.free()
	pool.free()
	locale.apply(previous)

# REQ-062-S04, REQ-058-S08
func _check_compact_english_battle_copy() -> void:
	var targets := preload("res://game/protocol_targets.gd")
	var combat := preload("res://game/combat.gd")
	var game := screen.game
	var name := game.module_name(game.module_instance(1))
	_expect(name == "Sever Blade" and game.action_name("gear:1") == "Sever Blade"
		and game.action_name("gear:99") == "Gear" and game.action_name("gear:99",true) == "Attack: Gear"
		and game.action_name("support:99") == "Support"
		and game.action_name("gear:1",true) == "Attack: "+name,"英語ログは武器名だけ、戦術設定にはAttackを残す")
	_expect(targets.name_for("low:40",50) == "Ally HP < 40%"
		and combat.trigger_condition_name(game.data,combat.LOW_HP_TRIGGER+":50") == "Ally HP ↓ < 50%",
		"英語の継続条件とトリガーは下降矢印の有無で区別する")
	var locale := preload("res://game/localization.gd")
	_expect((locale.text("%d%% 未満になった瞬間") % 50) == "↓ < 50%"
		and locale.text("HPが指定割合未満") == "HP < Threshold",
		"英語の一覧と選択画面でもHPの比較を記号で表示する")
	_expect((locale.text("1ユニットにつき1ラウンド1回 · エネルギー +%d") % 2) == "1/round per unit · Energy +2"
		and (locale.text("1ラウンドに%d回行動") % 2) == "2 actions/round",
		"英語のラウンド単位はスラッシュで表し、ユニット単位は残す")
	_expect(locale.text("前回と異なる種類の通常行動の成功率＋8ポイント")
		== "+8 pp to success when the normal action type changes"
		and locale.text("自分のトリガー行動の成功率＋10ポイント") == "Own trigger success +10 pp",
		"英語の成功率補正は相対変化の%と区別してppと表記する")

# REQ-033-S01 / REQ-062-S02
func _check_restored_guides() -> void:
	if not _expect(screen._coach_overlay == null and screen._coach_seen.has_all(["map","compute","capacity","loadout"]),
			"ロードで表示済みのガイドを繰り返さない"):
		return
	await _click("Loadout")
	_expect(screen._coach_overlay == null,"確認済みの編成ガイドは開き直しても出さない")
	await _click("LinesTab")
	_expect(screen._coach_overlay != null and screen._coach_overlay.get_meta("screen") == "tactical",
		"未確認のタクティカルだけを案内する")

# REQ-029-S03
func _check_node_block_visibility() -> void:
	var original := screen.game
	var game := Session.new(original.data.duplicate(true),7419)
	game._read_block_intros[1] = true
	screen.game = game
	screen._render()
	await _frames()
	await _click("Facilities")
	_expect(_button("FacilityBlock_1") != null and _button("FacilityBlock_2") == null
		and _button("FacilityBlock_3") == null and _button("FacilityBlock_4") == null,
		"未到達のブロック名を最初のノード管理に表示しない")
	await _click("CloseFacilities")
	game.campaign_stage = 1
	await _click("Facilities")
	_expect(_button("FacilityBlock_2") == null,"ゲートを開いただけでは未到達のブロック名を表示しない")
	await _click("CloseFacilities")
	game.position = Vector2i(24,2)
	game.data.campaign.blocks[1].normal.chance = 0.0
	game.data.campaign.blocks[1].normal.patrol_chance = 0.0
	_expect(game.move(Vector2i.RIGHT) and game.sector_number(game.position) == 2 and game.return_to_base(),
		"次のブロックへ歩いて入り、ノードを確保せず帰還する")
	var path := save_path + ".visited"
	var saved := Saves.write(game,path)
	var restored: Dictionary = Saves.read(game.data,path) if saved == OK else {}
	if _expect(restored.get("game") != null,"帰還後の到達済み状態をロードする"):
		screen.game = restored.game
	DirAccess.remove_absolute(path)
	screen._render()
	await _frames()
	await _click("Facilities")
	_expect(_button("FacilityBlock_1") != null and _button("FacilityBlock_1").button_pressed
		and _button("FacilityBlock_2") != null and _button("FacilityBlock_3") == null and _button("FacilityBlock_4") == null,
		"ロード後は到達済みのブロックを保持し、現在地を選択する")
	if _button("FacilityBlock_2") != null:
		await _click("FacilityBlock_2")
		_expect(screen.find_child("FacilityBlockEmpty",true,false) != null,
			"到達済みならノードを確保していなくても空の案内を確認できる")
	await _click("CloseFacilities")
	screen.game = original
	screen._render()
	await _frames()

# REQ-029-S03
func _check_node_block_tabs() -> void:
	var game := screen.game
	var saved := game.owned_facilities.duplicate()
	var before := game.position
	var home := game.registered_base
	var local := Vector2i(29,5)
	var seen := game._read_block_intros.duplicate()
	var reached := game._furthest_block
	game._furthest_block = 3
	game._read_block_intros[2] = true
	var remote := Vector2i(20,2)
	var home_id := "%d_%d" % [home.x,home.y]
	game.owned_facilities[local] = true
	game.owned_facilities[remote] = true
	game.position = remote
	_expect(game.connect_facility(remote),"別ブロックの試験用ノードを接続する")
	game.position = local
	screen._render()
	await _frames()
	await _click("Facilities")
	if _expect(_button("FacilityBlock_2") != null,"ブロック別のタブを表示する"):
		_expect(_button("FacilityBlock_2").button_pressed and _button("FacilityConnect_29_5") != null
			and _button("FacilityDisconnect_" + home_id) == null,"現在地のブロックだけを最初に表示する")
		var cost := screen.find_child("FacilityCost_29_5",true,false) as Label
		var action := _button("FacilityConnect_29_5")
		var node_name := screen.find_child("FacilityName_29_5",true,false) as Label
		_expect(cost != null and action != null and node_name != null and cost.get_parent() == action.get_parent()
			and cost.get_index() + 1 == action.get_index()
			and is_equal_approx(cost.get_global_rect().get_center().y,action.get_global_rect().get_center().y)
			and absf(node_name.get_global_rect().get_center().y-action.get_global_rect().get_center().y) <= 1.0,
			"容量を接続のすぐ左に置き、名前と同じ行に揃える")
		await _click("FacilityBlock_3")
		_expect(screen.find_child("FacilityBlockEmpty",true,false) != null and _button("FacilityConnect_29_5") == null,
			"確保済みノードがないブロックは空の案内を表示する")
		await _click("FacilityBlock_1")
		_expect(_button("FacilityDisconnect_" + home_id) != null and _button("FacilityConnect_29_5") == null,
			"別ブロックの確保済みノードだけに切り替える")
		await _click("FacilityDisconnect_20_2")
		_expect(_button("FacilityBlock_1").button_pressed and _button("FacilityConnect_20_2") != null
			and not game.connected_facilities.has(remote) and game.registered_base == home,
			"遠隔切断で一覧と容量を更新し、選択中のタブと帰還先は維持する")
	else:
		game.position = local
		game.disconnect_facility(remote)
	game.owned_facilities = saved
	game.position = before
	game._read_block_intros = seen
	game._furthest_block = reached
	await _click("CloseFacilities")

# REQ-069-S01 / REQ-069-S02
func _check_list_dialogs() -> void:
	await _click("Facilities")
	var facility := screen.find_child("FacilityPanel",true,false) as PanelContainer
	var scroll := facility.find_children("*","ScrollContainer",true,false)[0] as ScrollContainer
	var rows := scroll.get_child(0) as VBoxContainer
	_expect(absf(scroll.size.y - rows.get_combined_minimum_size().y) < 2.0,
		"ノード1件のときは一覧の下に余分な高さを取らない")
	await _click("CloseFacilities")
	var saved: Dictionary = screen.game.owned_facilities.duplicate()
	var reached := screen.game._furthest_block
	screen.game._furthest_block = 2
	for key: String in screen.game.data.facilities:
		var point := Vector2i(int(key.get_slice(",",0)),int(key.get_slice(",",1)))
		screen.game.owned_facilities[point] = true
	await _click("Facilities")
	await _click("FacilityBlock_2")
	var previous_size := root.size
	var previous_scale := root.content_scale_size
	facility = screen.find_child("FacilityPanel",true,false) as PanelContainer
	scroll = facility.find_children("*","ScrollContainer",true,false)[0] as ScrollContainer
	rows = scroll.get_child(0) as VBoxContainer
	_expect(not scroll.get_v_scroll_bar().visible and absf(scroll.size.y - rows.get_combined_minimum_size().y) < 2.0,
		"最も件数が多いブロックでも通常の画面で全件を表示する")
	root.content_scale_size = Vector2i(844,235)
	root.size = Vector2i(844,235)
	await _frames()
	scroll.scroll_vertical = int(rows.size.y)
	await _frames()
	_expect(_dialog_list_at_end(scroll,_button("CloseFacilities"))
		and _button("FacilityBlock_2").get_global_rect().end.y <= scroll.global_position.y,
		"高さが足りない画面で一覧の末尾までスクロールしてもタブと閉じるボタンを表示する")
	screen.game.owned_facilities = saved
	screen.game._furthest_block = reached
	await _click("CloseFacilities")
	root.content_scale_size = previous_scale
	root.size = previous_size
	await _frames()

	var options: Array[String] = ["1","2"]
	screen._open_protocol_picker("選択",options,options,"",func(_key): pass,null)
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	rows = scroll.get_child(0) as VBoxContainer
	_expect(absf(scroll.size.y - rows.get_combined_minimum_size().y) < 2.0,
		"候補が2件のときは一覧の下に余分な高さを取らない")
	await _click("CloseProtocolPicker")
	for index in range(3,21):
		options.append(str(index))
	screen._open_protocol_picker("選択",options,options,"",func(_key): pass,null)
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	rows = scroll.get_child(0) as VBoxContainer
	scroll.scroll_vertical = int(rows.size.y)
	await _frames()
	_expect(_dialog_list_at_end(scroll,_button("CloseProtocolPicker")),
		"長い候補一覧の末尾までスクロールしても閉じるボタンを表示する")
	await _click("CloseProtocolPicker")

# REQ-070-S01
func _cancel_save_on_backdrop() -> void:
	var before := FileAccess.get_file_as_bytes(save_path)
	var point := Vector2(8,8)
	_backdrop_mouse(point,true)
	_backdrop_mouse(point,false)
	await _frames()
	_expect(_button("AcceptSaveConfirm") == null and _button("DemoSave") != null
		and FileAccess.get_file_as_bytes(save_path) == before,"背景で上書き確認を取り消し、設定と既存セーブを保つ")
	if _button("AcceptSaveConfirm") != null:
		await _click("CancelSaveConfirm")

# REQ-070-S01 / REQ-070-S02
func _check_backdrop_input() -> void:
	await _click("Loadout")
	var parent := screen.find_child("LoadoutPanel",true,false) as Control
	if not _expect(is_instance_valid(parent),"編成管理を開く"):
		return
	var selected: Array[String] = []
	var values: Array[String] = ["one","two"]
	screen._open_protocol_picker("候補",values,values,"",func(key): selected.append(key),null)
	await _frames()
	var point := Vector2(8,8)
	var panel := screen.find_child("ProtocolPickerTitle",true,false) as Control
	_backdrop_mouse(panel.get_global_rect().get_center(),true)
	_backdrop_mouse(point,false)
	await _frames()
	_expect(_button("CloseProtocolPicker") != null,"内側から外側に離しても候補選択を閉じない")
	_backdrop_mouse(point,true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50,8)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	_backdrop_mouse(point,false)
	await _frames()
	_expect(_button("CloseProtocolPicker") != null,"外側のドラッグも短いクリックと区別する")
	_backdrop_touch(point,0,true)
	_backdrop_touch(point,1,true)
	_backdrop_touch(point,1,false)
	_backdrop_touch(point,0,false)
	await _frames()
	_expect(_button("CloseProtocolPicker") != null,"複数指の操作では閉じない")
	_backdrop_touch(point,0,true)
	_backdrop_mouse(point,true,InputEvent.DEVICE_ID_EMULATION)
	_backdrop_touch(point,0,false)
	_backdrop_mouse(point,false,InputEvent.DEVICE_ID_EMULATION)
	await _frames()
	_expect(is_instance_valid(parent) and _button("CloseLoadout") != null
		and _button("CloseProtocolPicker") == null and selected.is_empty(),"背景のタップは候補選択だけを閉じ、編成を閉じたり選択したりしない")
	if _button("CloseProtocolPicker") != null:
		await _click("CloseProtocolPicker")
	_backdrop_mouse(point,true)
	_backdrop_mouse(point,false)
	await _frames()
	_expect(_button("CloseLoadout") == null and screen.game.position == Vector2i(1,1),"もう一度のクリックで編成を閉じ、地図を動かさない")
	if _button("CloseLoadout") != null:
		await _click("CloseLoadout")

# REQ-070-S03
func _check_pending_loot_backdrop() -> void:
	var before := screen.game.loot.duplicate()
	_backdrop_mouse(Vector2(8,8),true)
	_backdrop_mouse(Vector2(8,8),false)
	await _frames()
	_expect(not before.is_empty() and screen.game.loot == before and _button("ConfirmLoot") != null,
		"背景を押してもアーカイブの未精算を確定しない")

func _backdrop_touch(point: Vector2,index: int,pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = index
	event.pressed = pressed
	root.push_input(event,true)

func _backdrop_mouse(point: Vector2,pressed: bool,device := 0) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.device = device
	root.push_input(event,true)

func _dialog_list_at_end(scroll: ScrollContainer, close: Button) -> bool:
	var bar := scroll.get_v_scroll_bar()
	return (scroll.scroll_vertical > 0 and absf(scroll.scroll_vertical - (bar.max_value - bar.page)) < 2.0
		and close.get_global_rect().position.y >= scroll.get_global_rect().end.y)

func _finish() -> void:
	for path in [save_path,options_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("デモ設定: %s" % ("成功" if failed == 0 else "失敗"))
	quit(int(failed != 0))

# REQ-030-S04
func _check_japanese_resource_descriptions() -> void:
	await _click("Resources")
	var dashboard := screen.find_child("BudgetDashboard",true,false)
	if _expect(dashboard != null,"日本語のリソース管理を開く"):
		var descriptions := {"maintenance":"移動と回復","facility":"ノードの接続",
			"storage":"モジュールと予備品","modules":"装備と戦闘設定"}
		for key in descriptions:
			var label := dashboard.find_child("BudgetDescription_"+key,true,false) as Label
			_expect(label != null and label.text == descriptions[key] and label.get_line_count() == 1,
				"日本語の用途説明を1行で読める: "+key)
		var legend := dashboard.find_child("BudgetStorageLegend",true,false)
		if _expect(legend != null,"ストレージの凡例を表示する"):
			var titles := legend.get_children().map(func(entry): return (entry.get_child(1) as Label).text)
			_expect(titles == ["モジュール","保管"],"ストレージの凡例には使用中の2分類だけを表示する")
	await _click("CloseResources")

# REQ-030-S04
func _check_english_resource_dashboard() -> void:
	await _click("CloseDemoSettings")
	var node_heading := screen.find_child("NodeLegendHeading",true,false) as Label
	_expect(node_heading != null and node_heading.text == "Node:","英語の地図凡例の見出しだけにコロンを付ける")
	await _click("Resources")
	var dashboard := screen.find_child("BudgetDashboard",true,false) as Control
	if _expect(dashboard != null,"設定で英語に切り替えて用途別チャートを開く"):
		var titles := {"maintenance":"Energy","modules":"Modules","storage":"Storage","facility":"Network"}
		var descriptions := {"maintenance":"Travel and recovery","modules":"Gear and combat settings",
			"storage":"Modules and spare items","facility":"Node connections"}
		for key in titles:
			var label := dashboard.find_child("BudgetLabel_"+key,true,false) as Label
			_expect(label != null and label.text == titles[key],"用途名を英語で読める: "+key)
			var description := dashboard.find_child("BudgetDescription_"+key,true,false) as Label
			_expect(description != null and description.text == descriptions[key] and (description.get_line_count() == 1 if key == "storage" else description.get_line_count() in [1,2]),
				"用途説明を英語で2行以内に読める: "+key)
		var legend := dashboard.find_child("BudgetModuleLegend",true,false)
		if _expect(legend != null,"英語でもモジュールの凡例を表示する"):
			var captions: Array[String] = []
			for entry in legend.get_children():
				captions.append((entry.get_child(1) as Label).text)
			_expect(captions == ["Protocols","Triggers","Unassigned"],
				"未配分を含む3項目の名称を英語で読める")
		var storage_legend := dashboard.find_child("BudgetStorageLegend",true,false)
		if _expect(storage_legend != null,"英語でもストレージの凡例を表示する"):
			var captions: Array[String] = []
			for entry in storage_legend.get_children():
				captions.append((entry.get_child(1) as Label).text)
			_expect(captions == ["Modules","Stored"],"ストレージの2項目の名前を英語で読める")
		_expect(dashboard.find_children("*","Label",true,false).size() == 22,
			"用途説明と凡例だけを表示し、保管件数は出さない")
		var game := screen.game
		var limit := game.maintenance_limit()
		var graph := dashboard.find_child("BudgetUsageChart_maintenance",true,false) as Control
		var percent := graph.get_node_or_null("UsagePercent") as Label if graph != null else null
		_expect(percent != null and percent.text == "%d%%" % roundi(100.0*game.maintenance/limit),
			"英語でもエネルギーの残量割合を円の中央に表示する")
	await _click("CloseResources")
	await _click("DemoSettings")
