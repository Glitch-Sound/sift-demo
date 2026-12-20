extends SceneTree
## 4ブロック版の画面が起動し、表示範囲の地図と進行通知を操作できることを確認する。

const Sonar := preload("res://game/node_arrival_sonar.gd")
const ModuleWords := preload("res://game/combat_modules.gd")
const TestLocale := preload("res://game/localization.gd")
const Crest := preload("res://game/crest.gd")
const TestSaveSlot := preload("res://game/save_slot.gd")
const Session := preload("res://game/session.gd")
const Main := preload("res://game/main.gd")
const Scene := preload("res://game/main.tscn")
var screen: Main
var failures := 0
var capture_dir := ""

func _initialize() -> void:
	call_deferred("_run")

# REQ-048-S01
func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	screen = Scene.instantiate()
	root.add_child(screen)
	current_scene = screen
	await _frames()
	await _read_startup_story()
	if not _expect(screen.game != null and screen.game.data.has("campaign"),"通常起動で4ブロック版を読み込む: "+screen._startup_error):
		quit(1)
		return
	_check_dark_surfaces()
	_check_map_background()
	if OS.get_cmdline_user_args().has("--probe-dark-surfaces"):
		print("背景の色調: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	_check_shock_bolt()
	_check_impact_symbol()
	if OS.get_cmdline_user_args().has("--probe-shock-bolt"):
		print("枝分かれする感電: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	_check_intrusion_forms()
	if OS.get_cmdline_user_args().has("--probe-ai-intrusion"):
		print("侵食個体: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-ai-retry-readout"):
		await _check_ai_retry_readout()
		await _check_guard_retry_after_escape()
		print("専用AIの再戦解析: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-affinity-diagram"):
		await _check_affinity_diagram()
		print("属性の相性図: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-tactical-weapon-profiles"):
		await _check_tactical_weapon_profiles()
		print("武器概要の右揃え: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-module-node-guide"):
		await _check_module_node_guide()
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-max-zoom-compact"):
		await _check_max_zoom_compact()
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-ally-info-alignment"):
		await _check_ally_info_alignment()
		print("味方情報の縦位置: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-battle-allies-coach"):
		await _check_battle_allies_coach()
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-catalog-forms"):
		await _check_catalog_forms()
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-hate-alignment"):
		screen._paused = true
		screen.game.start_battle(["scout"],false)
		await _check_hate_alignment(screen)
		print("ヘイトの桁: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-damaged-archive"):
		await _check_locked_archive()
		print("破損表示: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-identity-glyphs"):
		_check_crest_families()
		await _check_enemy_identity_glyphs()
		print("識別記号: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-ai-board-glyphs"):
		await _check_ai_board_glyphs()
		await _check_machine_board_rotation()
		await _check_final_ai_layers()
		await _check_capstone_glyph()
		await _check_guard_limit_glyph()
		print("AIの盤面記号: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-progression-unlocks"):
		await _check_progression_unlock_notice()
		print("必須AIの解放通知: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-node-arrival-coach"):
		await _check_node_arrival_coach()
		print("最初の追加ノード案内: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-opening-signal"):
		await _check_opening_signal()
		quit(int(failures > 0))
		return
	if OS.get_cmdline_user_args().has("--probe-ai-signal"):
		await _check_signal_pulse()
		print("AIの弱い信号: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	var game := screen.game
	_check_failed_support_log()
	_check_status_shield_log()
	if OS.get_cmdline_user_args().has("--probe-status-shield"):
		print("状態シールド表示: " + ("成功" if failures == 0 else "失敗"))
		quit(int(failures > 0))
		return
	_check_module_prefix_alignment()
	_expect(screen._map_grid.get_child_count() < 2500,"表示範囲外まで1万マスを描画しない")
	_check_center(game.position)
	await _check_map_coach_rebuild()
	await _check_node_arrival_coach()
	await _check_recruit_coach_order()
	await _check_node_arrival()
	await _check_story_fade()
	await _check_battle_entry()
	await _check_battle_allies_coach()
	await _check_battle_result_tap()
	await _check_enemy_exit()
	await _check_offensive_badges()
	await _check_ally_info_alignment()
	await _check_live_status_badges()
	await _check_enemy_identity_glyphs()
	await _check_ai_board_glyphs()
	await _check_machine_board_rotation()
	await _check_final_ai_layers()
	await _check_capstone_glyph()
	await _check_guard_limit_glyph()
	await _check_ai_retry_readout()
	await _check_guard_retry_after_escape()
	await _check_affinity_diagram()
	await _check_developer_controls()
	await _check_map_pan_and_zoom()
	await _check_max_zoom_compact()
	await _capture("block-1")
	await _check_field_log_ui()
	await _check_collection_menu()
	await _check_collection_preview()
	await _check_protocol_options()
	await _check_ally_trigger_options()
	_check_crest_families()
	await _check_unit_catalog()
	await _check_catalog_forms()
	await _check_collection_history()
	await _check_module_catalog()
	await _check_module_node_guide()
	await _check_tactical_weapon_profiles()
	await _check_admin_key_marker()
	var gate: Dictionary = game.data.campaign.gates[0]
	var point := Vector2i(int(gate.at[0]),int(gate.at[1]))
	game.position = point-Vector2i.RIGHT
	game.discovered[game.position] = true
	game.discovered[point] = true
	screen._render()
	await _frames()
	screen._interact()
	await _frames()
	var decline := screen.find_child("DeclineBoss",true,false) as Button
	# REQ-048-S06
	_expect(not _text_present("このAIを倒すと次のブロックへ進める"),"居住認証AIの交戦前に進行を予告しない")
	if _expect(decline != null and _text_present("居住認証AI"),"境界にいる必須AIの交戦確認を開く"):
		await _capture("block-guard")
		decline.pressed.emit()
		await _frames()
	var before := game.maintenance
	var locked := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if _expect(locked != null and locked.accessibility_name.contains("未開通"),"ゲートは地図で未開通と判別できる"):
		locked.pressed.emit()
		await _frames()
		_expect(game.position != point and game.maintenance == before,"未開通ゲートの確認はエネルギーを消費しない")
	game.campaign_stage = 1
	game.data.campaign.blocks[1].normal.chance = 0.0
	screen._render()
	await _frames()
	var open := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if _expect(open != null and not open.disabled,"可視範囲の端以外にも移動できる"):
		open.pressed.emit()
		await _frames()
		_expect(game.position == point and game.sector_number(game.position) == 2,"ゲートを通ってブロック2へ移動する")
		_check_center(point)
	await _read_block_intro("生産ブロック")
	await _capture("block-2")
	game.position = Vector2i(24,2)
	screen._render()
	await _frames()
	_expect(screen.find_child("CloseBlockIntro",true,false) == null,"居住ブロックに戻っても導入を繰り返さない")
	game.campaign_stage = 2
	game.position = Vector2i(38,24)
	game.data.campaign.blocks[2].normal.chance = 0.0
	game.discovered[Vector2i(38,25)] = true
	screen._render()
	await _frames()
	screen._tile(Vector2i(38,25))
	await _frames()
	await _read_block_intro("配給ブロック")
	await _check_freight_advice()
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "probe")[0]
	game.campaign_stage = 3
	game.position = Vector2i(int(site.at[0]),int(site.at[1]))
	screen._render()
	await _frames()
	await _read_block_intro("中枢ブロック")
	screen._interact()
	await _frames()
	_expect(screen.find_child("BossConfirmation",true,false) != null and _text_present(site.name),"初戦のボス名を確認画面に表示する")
	await _capture("civilization-ai-entry")
	screen._close_encounter_confirmation()
	_check_story()
	await _frames()
	await _capture("limiter-release")
	var done := screen.find_child("CloseCampaignNotice",true,false) as Button
	_expect_story_layer("CampaignNotice")
	var question := screen.find_child("BlockQuestion",true,false) as Label
	_expect(question != null and question.get_line_count() == question.text.split("\n").size(),"問いが意図しない場所で折り返さない")
	if _expect(done != null and _text_present("旧ブロックに強化個体") and _text_present(String(game.data.campaign.blocks[3].question)), "解除と再探索の案内に中枢ブロックの問いを添える"):
		done.pressed.emit()
		await _frames()
		_expect(game.story_notice.is_empty(),"確認後は探索へ戻る")
	await _check_progression_unlock_notice()
	await _check_unlock_controls()
	await _check_rematch_screen()
	await _check_ai_defeat_presentation()
	game.campaign_stage = 4
	await _check_inheritance_marker()
	await _check_inheritance_choices()
	await _check_field_armor_screen()
	await _check_signal_pulse()
	await _check_opening_signal()
	await _check_tactical_warning()
	print("4ブロック画面: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

# REQ-051-S07
func _check_field_armor_screen() -> void:
	var original := screen.game
	var seen := screen._coach_seen.duplicate()
	var pause := screen._paused
	screen.game = Session.new(original.data,7419)
	screen.game.position = Vector2i(7,1)
	screen.game.start_battle(["drone"],false)
	screen._coach_seen.merge({"battle_allies":true,"battle":true,"retreat":true},true)
	screen._paused = true
	screen._render()
	await _frames()
	var badges := screen.find_child("FighterIcons_enemy_0",true,false) as Control
	var impact := badges.get_node_or_null("impact") as TextureRect if badges != null else null
	var armor := screen.find_child("FighterOffense_enemy_0",true,false).get_node_or_null("armor") as TextureRect
	_expect(impact != null and armor != null and impact.texture != null and armor.texture != null
		and impact.tooltip_text.ends_with("衝撃") and armor.tooltip_text == "装甲","通常敵の名前の段に装甲、HPの段に対属性を表示する")
	for _action in 4:
		if screen.game.combat == null or _text_present("装甲軽減"):
			break
		screen._step_battle()
		await _frames()
	_expect(_text_present("装甲軽減"),"有利でない攻撃を軽減したことをログに表示する")
	await _capture("field-armor")
	screen.game = original
	screen._coach_seen = seen
	screen._paused = pause
	screen._render()
	await _frames()

# REQ-040-S03
func _check_failed_support_log() -> void:
	var container := VBoxContainer.new()
	screen.add_child(container)
	screen._battle_event(container,{"kind":"support","action":"support:1","failed":true,"actor":"GLITCH",
		"actor_key":"sift","team":"ally","target":"GLITCH","spend":0},false,80.0)
	var result := container.find_child("LogResultTitle",true,false) as Label
	_expect(result != null and result.text == "失敗" and container.find_child("LogResultValue",true,false) == null,
		"サポートの不発も効果量のない失敗として表示する")
	container.queue_free()

# REQ-082-S02
func _check_status_shield_log() -> void:
	var container := VBoxContainer.new()
	screen.add_child(container)
	screen._battle_event(container,{"kind":"attack","action":"敵の攻撃","actor":"敵",
		"actor_key":"guard","team":"enemy","target":"GLITCH","damage":5,"spend":0,
		"resisted_status":"延焼","shield_blocked":true},false,80.0)
	var amount := container.find_child("LogResultValue",true,false) as Label
	var extra := container.find_child("LogExtra",true,false) as Label
	_expect(amount != null and amount.text == "5" and extra != null and extra.text.contains("遮断") and extra.text.contains("延焼"),
		"遮断されたのは状態だけで、戦闘ログの攻撃ダメージはそのまま")
	container.queue_free()

# REQ-012-S04 / REQ-012-S05 / REQ-012-S06 / REQ-012-S07
func _check_protocol_options() -> void:
	var test := VBoxContainer.new()
	screen.add_child(test)
	var game := screen.game
	var member := screen._member
	screen._member = "sift"
	var original: Array = game.protocols.sift.duplicate(true)
	var actions := game.available_actions("sift")
	screen._protocol_row(test,0,{"target":"low","action":"heal"},1,actions,actions)
	var category := test.find_child("TargetCategory_0",true,false) as Button
	var target := test.find_child("Target_0",true,false) as Button
	var threshold := test.find_child("Threshold_0",true,false) as Button
	if not _expect(category != null and target != null and threshold != null,"分類、条件とHP割合を分ける"):
		screen._member = member
		test.queue_free()
		return
	category.pressed.emit()
	await _frames()
	var scroll := screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	var initial_groups := scroll.get_child(0).get_children().map(func(item: Button): return item.get_meta("picker_value"))
	_expect(initial_groups == ["enemy_placement","ally_target","ally_parameters"],"開始時は取得済みの敵の分類、味方の分類の順に表示する")
	(screen.find_child("CloseProtocolPicker",true,false) as Button).pressed.emit()
	target.pressed.emit()
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	_expect(scroll.get_child(0).get_child_count() == 1,"HPの分類にほかの分類の条件を混ぜない")
	(screen.find_child("CloseProtocolPicker",true,false) as Button).pressed.emit()
	threshold.pressed.emit()
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	var ratios := scroll.get_child(0).get_children().map(func(item: Button): return item.text)
	_expect(ratios == ["10%","20%","30%","40%","50%","60%","70%","80%","90%","100%"] and game.protocols.sift == original,
		"味方のHP割合を10%刻みで表示し、開閉だけでは設定しない")
	(screen.find_child("CloseProtocolPicker",true,false) as Button).pressed.emit()
	test.queue_free()
	await _frames()

	game.developer.show_collections = true
	var preview := VBoxContainer.new()
	screen.add_child(preview)
	screen._protocol_row(preview,0,{"target":"enemy_row","action":"gear:1"},1,actions,actions)
	(preview.find_child("Target_0",true,false) as Button).pressed.emit()
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	var row_item := scroll.get_child(0).find_child("PickerChoice_4",true,false) as Button
	_expect(row_item != null and not row_item.disabled and row_item.text == "横に並んだ敵","管理者は未取得の列攻撃も選べる")
	(screen.find_child("CloseProtocolPicker",true,false) as Button).pressed.emit()
	(preview.find_child("TargetCategory_0",true,false) as Button).pressed.emit()
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	var all_groups := scroll.get_child(0).get_children().map(func(item: Button): return item.get_meta("picker_value"))
	_expect(all_groups == ["enemy_placement","enemy_target","enemy_parameters","enemy_traits","enemy_states",
		"ally_target","ally_parameters","ally_traits","ally_states"],"全件表示でも敵の分類を先にまとめ、続けて味方の分類を表示する")
	for option: Button in scroll.get_child(0).get_children():
		if option.get_meta("picker_value") == "enemy_parameters":
			option.pressed.emit()
			break
	await _frames()
	scroll = screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	if _expect(scroll != null and scroll.get_child(0).get_child_count() == 10,"選んだ敵のパラメータ10件だけを出す"):
		var point := scroll.get_global_rect().get_center()
		_picker_touch_event(point,true)
		var drag := InputEventScreenDrag.new()
		drag.position = point-Vector2(0,600)
		root.push_input(drag,true)
		_picker_touch_event(drag.position,false)
		await _frames()
		_expect(scroll.scroll_vertical > 0 and game.protocols.sift == original,"指で移動し、ドラッグでは選択しない")
		var last := scroll.get_child(0).get_child(9) as Button
		var final_point := last.get_global_rect().get_center()
		if _expect(scroll.get_global_rect().has_point(final_point),"スクロールで最後の条件まで見える"):
			_picker_touch_event(final_point,true)
			_picker_touch_event(final_point,false)
			await _frames()
			_expect(game.protocols.sift[0].target == "enemy_cyb_min","スクロール後にタップした候補だけを確定する")
	game.protocols.sift = original
	screen._member = member
	game.developer.show_collections = false
	preview.queue_free()
	screen._render()
	await _frames()

# REQ-004-S03
func _check_ally_trigger_options() -> void:
	var game := screen.game
	var original: Array = game.triggers.sift.duplicate(true)
	var original_inventory: Array = game.inventory.duplicate(true)
	var original_modules: Dictionary = game._collected_modules.duplicate()
	var original_protocols: Dictionary = game._collected_protocols.duplicate()
	var original_triggers: Dictionary = game._collected_triggers.duplicate()
	var editor := screen._editor
	var member := screen._member
	var tab := screen._tab
	game.grant("actions","sift")
	game.grant("actions","sift")
	for id: String in ["purge_burn","purge_shock","purge_virus","purge_delay"]:
		game.grant(id,"sift")
	game.grant("restart_code","sift")
	game.triggers.sift.clear()
	screen._member = "sift"
	screen._tab = "lines"
	screen._editor = true
	screen._render()
	await _frames()
	var add := screen.find_child("AddTrigger",true,false) as Button
	if _expect(add != null and not add.disabled,"稼働中のユニットでトリガーを追加できる"):
		add.pressed.emit()
		await _frames()
		var scroll := screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
		if _expect(scroll != null,"味方トリガーの候補をゲーム内一覧に表示する"):
			var rows := scroll.get_child(0).get_children()
			_expect(rows.map(func(button: Button): return button.get_meta("picker_value")) == [
				"ally_hp_cross_below","ally_status_burn","ally_status_shock","ally_status_virus","ally_status_delay","ally_down"],
				"採用したモジュールに対応する味方の条件だけを並べる")
			await _capture("ally-trigger-options")
			(rows[3] as Button).pressed.emit()
			await _frames()
			_expect(game.triggers.sift == [{"condition":"ally_status_virus","action":"skill:purge_virus"}],"感染を選ぶと対応する解除行動を設定する")
	game.inventory = original_inventory
	game._collected_modules = original_modules
	game._collected_protocols = original_protocols
	game._collected_triggers = original_triggers
	game.triggers.sift = original
	screen._editor = editor
	screen._member = member
	screen._tab = tab
	screen._render()
	await _frames()

func _picker_touch_event(point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = pressed
	root.push_input(touch,true)

# REQ-090-S01
func _check_dark_surfaces() -> void:
	var theme_sample := screen._game_theme()
	var normal := theme_sample.get_stylebox("normal","Button") as StyleBoxFlat
	var pressed := theme_sample.get_stylebox("pressed","Button") as StyleBoxFlat
	var popup := theme_sample.get_stylebox("panel","PopupMenu") as StyleBoxFlat
	_expect(pressed.bg_color == Color("#010203") and normal.bg_color == Color("#060606")
		and popup.bg_color == Color("#030405"),"背景と操作面を黒に寄せ、表示の階層は保つ")
	_expect(theme_sample.get_color("font_color","Button") == Color("#e9f2f0")
		and theme_sample.get_color("font_disabled_color","Button") == Color("#839ba7")
		and popup.border_color == Color("#4b4b4b"),"本文・非活性文字や枠線の色は維持する")
	var modal := screen._overlay(200,0)
	var surface := (modal.get_parent() as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	_expect(surface.bg_color == Color("#030405") and surface.border_color == Color("#4b4b4b"),
		"ダイアログの内側を一段黒くし、枠線は維持する")
	modal.get_parent().get_parent().get_parent().free()
	var markers := preload("res://game/map_markers.gd")
	for key: String in ["unknown","trail","wall"]:
		var expected: Color = {"unknown":Color("#040609"),"trail":Color("#0b1217"),"wall":Color("#1d2329")}[key]
		_expect(markers.STYLE[key].fill == expected,"通常の地形背景だけ暗くする: " + key)
	_expect(markers.STYLE.current.fill == Color("#d9ef9e") and markers.STYLE.ai.ink == Color("#ff9b91")
		and markers.STYLE.wall.ink == Color("#a6b2b9"),"現在地、AI、壁の図柄の色は維持する")

# REQ-091-S01
func _check_map_background() -> void:
	var map_panel := screen.find_child("MapPanel",true,false) as PanelContainer
	if _expect(map_panel != null,"探索マップの背景がある"):
		var surface := map_panel.get_theme_stylebox("panel") as StyleBoxFlat
		_expect(surface.bg_color == Color("#020304") and surface.border_color == Color("#313943"),
			"マップの地色を暗くし、外枠は同じ色とする")
	var tiles := Control.new()
	screen._draw_cell(tiles,Vector2i(49,49))
	var unknown := tiles.get_child(0) as Button
	var tile_style := unknown.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(unknown.accessibility_name == "未踏" and tile_style.bg_color == Color("#020407"),
		"未踏マスの塗りだけを暗くする")
	screen._draw_cell(tiles,screen.game.position)
	var current := tiles.get_child(1) as Button
	tile_style = current.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(tile_style.bg_color == Color("#d9ef9e"),"現在地の配色は維持する")
	tiles.free()

# REQ-092-S01
func _check_shock_bolt() -> void:
	const Fx := preload("res://game/battle_status_fx.gd")
	var front := Fx.new({"shock":[{"turns":5},{"turns":5}]},0,true,false)
	var back := Fx.new({"shock":[{"turns":5}]},0,true,true)
	_expect(front.active_statuses == ["shock"] and back.active_statuses.is_empty(),
		"感電は重複しても紋の前面に一つだけ描く")
	var root_point := Vector2(3,4)
	var end_point := Vector2(43,4)
	var bolt := front._electric_path(root_point,end_point,89.0,21,8.0)
	_expect(bolt.size() == 21 and bolt[0].is_equal_approx(root_point)
		and bolt[-1].is_equal_approx(end_point), "雷は中心寄りの起点から外側まで伸びる")
	var turns := 0
	for i in range(1,bolt.size()-1):
		if (bolt[i].y-bolt[i-1].y)*(bolt[i+1].y-bolt[i].y) < 0.0:
			turns += 1
	_expect(turns >= 3,"直線や滑らかな円弧ではなく、複数回折れる稲妻を描く")
	var branch := front._electric_path(bolt[9],bolt[9]+Vector2(4,15),118.5,12,4.0)
	_expect(branch[0].is_equal_approx(bolt[9]) and not branch[-1].is_equal_approx(bolt[-1]),
		"枝は幹の中ほどから分かれる")
	front.free()
	back.free()

# REQ-093-S01
func _check_impact_symbol() -> void:
	const Glyphs := preload("res://game/battle_glyph.gd")
	var row := HBoxContainer.new()
	var basic := Glyphs.add(row,"impact","衝撃")
	var framed := Glyphs.add(row,"impact","衝撃",true)
	var shock := Glyphs.add(row,"shock","感電")
	_expect(Glyphs.PATHS.impact == "M12 7l4 5-4 5-4-5zM5 7l-2 5 2 5m14-10 2 5-2 5",
		"衝撃の図柄はひし形の芯と左右の衝撃波を描く")
	_expect(basic.texture != null and framed.texture != null and basic.texture != shock.texture
		and basic.accessibility_name == "衝撃" and basic.self_modulate == Color("#acb6be")
		and shock.self_modulate == Color("#d8c57a"),"小さい衝撃の図柄・枠あり図柄と、感電の色を区別する")
	row.free()

# REQ-094-S01
func _check_intrusion_forms() -> void:
	const Field := preload("res://game/field_encounters.gd")
	const Battle := preload("res://game/combat.gd")
	var config := screen.game.data
	var old := Session.new(config,7419)
	var new := Session.new(config,7419)
	old.position = Vector2i(28,2)
	new.position = old.position
	var group: Array = ["scout","drone"]
	if not _expect(old.sector_number(old.position) == 2 and old.start_battle(group,false)
		and new.start_battle(group,false,{},false,1),"ブロック2で同じ編成の通常体と侵食体を作る"):
		return
	for field: String in ["max_hp","attack","armor","speed","cyb"]:
		_expect(new.combat.enemies[1][field] > old.combat.enemies[1][field],"侵食個体の基礎値が上がる: " + field)
		_expect(new.combat.enemies[0][field] == old.combat.enemies[0][field],"ほかの敵の基礎値は同じ: " + field)
	var old_form := Battle.enemy_identity_form(old.combat.enemies[1])
	var new_form := Battle.enemy_identity_form(new.combat.enemies[1])
	_expect(new_form.get("intrusion",false),"侵食の形状を持つ")
	new_form.erase("intrusion")
	_expect(new_form == old_form,"元の属性、状態異常、攻撃回数や特性を変えない")
	for scenarios in [[Vector2i(4,3),false,{}],[Vector2i(28,2),true,{}]]:
		var protected := Session.new(config,7419)
		protected.position = scenarios[0]
		if _expect(protected.start_battle(group,scenarios[1],scenarios[2],false,1),"対象外の戦闘を構築する"):
			_expect(not protected.combat.enemies[1].get("intrusion",false),"ブロック1とボスは強化しない")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7419
	var populations := []
	for block in [1,2,3,4]:
		var hits := 0
		for index in 1000:
			var chosen := Field.intrusion_index(block,2,rng)
			if chosen in [0,1]:
				hits += 1
		populations.append(hits)
	_expect(populations[0] == 0 and populations[1] in range(75,135) and populations[2] in range(115,190)
		and populations[3] in range(150,245),"侵食はブロック2以降で徐々に増える")
	var portrait := Crest.new("drone",Crest.Kind.ENEMY,Color.WHITE,64)
	var canonical := portrait.polygons.duplicate(true)
	portrait.apply_enemy_form(Battle.enemy_identity_form(new.combat.enemies[1]))
	_expect(portrait.intrusion_visual and portrait.polygons == canonical,"図鑑の基本図柄は変えずに背面を重ねる")
	portrait.enable_machine_rotation()
	_expect(portrait.has_machine_motion(),"侵食された機械も部品が回る")
	portrait.free()
	var key := "enemy_drone"
	var saved := TestSaveSlot._restore_defeated_forms({key:[old_form,Battle.enemy_identity_form(new.combat.enemies[1])]}, {key:true})
	_expect(saved.has(key) and saved[key].size() == 2 and saved[key][1].get("intrusion",false),
		"セーブの通常体と侵食体を別の撃破パターンとして復元する")
	print("侵食個体の1000戦換算: ",populations)

# REQ-048-S05
func _check_ai_retry_readout() -> void:
	var original := screen.game
	var fixture := Session.new(original.data,7419)
	var old_mode := TestLocale.language()
	TestLocale.apply("ja")
	fixture.campaign_stage = 1
	fixture._read_block_intros[2] = true
	for unit in ["patch","prism"]:
		fixture.recruited.append(unit)
		fixture._init_character(unit)
		fixture.active.append(unit)
	var site := Vector2i(38,24)
	fixture.position = site
	screen.game = fixture
	screen._encounter_confirm_open = true
	screen._render()
	await _frames()
	_expect(screen.find_child("BossConfirmation",true,false) != null
		and screen.find_child("AiRetryReadout",true,false) == null,"初戦は解析を表示しない")
	var decline := screen.find_child("DeclineBoss",true,false) as Button
	if decline != null:
		decline.pressed.emit()
	screen._encounter_confirm_open = true
	screen._render()
	await _frames()
	_expect(screen.find_child("BossConfirmation",true,false) != null
		and screen.find_child("AiRetryReadout",true,false) == null,"見送っただけでは解析しない")
	if _expect(fixture.interact(),"交戦を開始して履歴を作る"):
		fixture.combat.result = "retreat"
		fixture._settle_battle()
		fixture.confirm_loot([])
		fixture.position = site
		var path := "user://sift-test-ai-retry-readout.dat"
		var saved := TestSaveSlot.write(fixture,path)
		var loaded := TestSaveSlot.read(fixture.data,path)
		DirAccess.remove_absolute(path)
		if _expect(saved == OK and loaded.game != null,"交戦履歴を保存できる"):
			screen.game = loaded.game
		screen._encounter_confirm_open = true
		screen._render()
		await _frames()
		# REQ-048-S06
		_expect(not _text_present("このAIを倒すと次のブロックへ進める"),"生産配分AIの再戦前も進行を予告しない")
		var hint := screen.find_child("AiRetryReadout",true,false) as Label
		_expect(hint != null and hint.text == "GLITCH解析　弱点：衝撃・耐性：電脳 / 感電"
			and hint.get_line_count() == 1,"BURSTなしの再戦で本体の属性と個別状態耐性を1行に出す")
		TestLocale.apply("en")
		screen._render()
		await _frames()
		_expect(not _text_present("Defeat this AI to reach the next block"),"英語の再戦前も進行を予告しない")
		hint = screen.find_child("AiRetryReadout",true,false) as Label
		_expect(hint != null and hint.text == "GLITCH analysis  |  Weakness: Impact · Resistance: Cyber / Shock"
			and hint.get_line_count() == 1,"英語でも再戦解析の1行を翻訳する")
		screen.game.position = Vector2i(2,9)
		screen._render()
		await _frames()
		_expect(screen.find_child("AiRetryReadout",true,false) == null,"別地点のAIには交戦履歴を流用しない")
		screen.game.campaign_stage = 4
		screen.game.position = site
		screen._render()
		await _frames()
		_expect(screen.game.encounter_site(site).get("kind") == "rematch"
			and screen.find_child("AiRetryReadout",true,false) == null,"同地点の強化個体にも初戦の解析は出さない")
	TestLocale.apply(old_mode)
	screen.game = original
	screen._encounter_confirm_open = false
	screen._render()
	await _frames()

# REQ-089-S01
func _check_guard_retry_after_escape() -> void:
	var original := screen.game
	var fixture := Session.new(original.data.duplicate(true),7419)
	var old_mode := TestLocale.language()
	var was_paused := screen._paused
	TestLocale.apply("ja")
	fixture.data["retreat"] = {"base_percent":100,"spd_percent_per_point":0}
	fixture._read_block_intros[1] = true
	var site := Vector2i(4,3)
	fixture.position = site
	screen.game = fixture
	screen._paused = true
	screen._interact()
	await _frames()
	var hint := screen.find_child("AiRetryReadout",true,false) as Label
	var start := screen.find_child("ConfirmGuard",true,false) as Button
	if _expect(start != null and hint == null,"高出力警備AIも最初は解析なし"):
		start.pressed.emit()
		screen._clear_battle_entry()
		screen._render()
		await _frames()
		var retreat := screen.find_child("RetreatBattle",true,false) as Button
		if _expect(retreat != null and not retreat.disabled,"戦闘画面の逃走ボタンを押せる"):
			retreat.pressed.emit()
			_expect(fixture.combat == null and fixture.summary.get("result") == "retreat","逃走を成功させて結果を表示する")
			await _frames()
			var confirm := screen.find_child("ContinueBattle",true,false) as Button
			if _expect(confirm != null,"逃走結果を閉じられる"):
				confirm.pressed.emit()
			screen._interact()
			await _frames()
			hint = screen.find_child("AiRetryReadout",true,false) as Label
			_expect(hint != null and hint.text.begins_with("GLITCH解析　弱点：")
				and hint.get_line_count() == 1,"高出力警備AIへの再挑戦で解析が出る")
			var path := "user://sift-test-guard-retreat.dat"
			var saved := TestSaveSlot.write(fixture,path)
			var loaded := TestSaveSlot.read(fixture.data,path)
			DirAccess.remove_absolute(path)
			if _expect(saved == OK and loaded.game != null,"警備AIの逃走後の履歴をセーブする"):
				screen.game = loaded.game
				screen._interact()
				await _frames()
				_expect(screen.find_child("AiRetryReadout",true,false) != null,"ロード後の再挑戦でも解析が出る")
				screen.game.campaign_stage = 4
				screen._interact()
				await _frames()
				_expect(screen.game.encounter_site(site).get("kind") == "rematch"
					and screen.find_child("AiRetryReadout",true,false) == null,"同じ座標のリミット解除個体には履歴を流用しない")
	TestLocale.apply(old_mode)
	screen.game = original
	screen._paused = was_paused
	screen._encounter_confirm_open = false
	screen._render()
	await _frames()

# REQ-086-S01
func _check_affinity_diagram() -> void:
	var original := screen.game
	var tab := screen._tab
	var selected := screen._member
	var editing := screen._editor
	var paused := screen._paused
	var coach := screen._coach_enabled
	screen._coach_enabled = false
	var fixture := Session.new(original.data,7420)
	fixture._read_block_intros[1] = true
	screen.game = fixture
	screen._member = "sift"
	screen._editor = true
	for editor_tab in ["parts","lines"]:
		screen._tab = editor_tab
		screen._render()
		await _frames()
		await _check_affinity_slot("LoadoutUsage",["PartsTab","LinesTab","OpenUnitFormation","CloseLoadout"],"LinesTab")
	screen._editor = false
	screen._paused = true
	fixture.start_battle(["scout"],false)
	screen._render()
	await _frames()
	await _check_affinity_slot("BattleGlyphLegend",["BattleSpeed","RetreatBattle","BattleFormation","BattleLogScroll","PauseBattle"],"BattleRoundTitle")
	screen._paused = paused
	screen._coach_enabled = coach
	screen._tab = tab
	screen.game = original
	screen._member = selected
	screen._editor = editing
	screen._render()
	await _frames()

func _check_affinity_slot(action_name: String, fixed: Array, left_name: String) -> void:
	var diagram := screen.find_child("AttributeAffinityDiagram",true,false) as Control
	if not _expect(diagram != null and diagram.is_visible_in_tree(),"空き領域に属性の相性図を出す: " + action_name):
		return
	var slot := diagram.get_parent() as Control
	_expect(diagram.find_children("*","Label",true,false).is_empty(),"相性図は表示ラベルを付けずアイコンと矢印だけにする")
	var controls: Array[Control] = []
	for identifier: String in fixed + [action_name]:
		var item := screen.find_child(identifier,true,false) as Control
		if item != null:
			controls.append(item)
	var rectangles := {}
	var bounds := diagram.get_global_rect()
	var left := screen.find_child(left_name,true,false) as Control
	var right := screen.find_child(action_name,true,false) as Control
	if _expect(left != null and right != null,"図の左右に既存の見出しがある"):
		var left_edge := left.get_global_rect().end.x
		if left is Label:
			left_edge = left.global_position.x + left.get_theme_font("font").get_string_size(left.text,HORIZONTAL_ALIGNMENT_LEFT,-1,left.get_theme_font_size("font_size")).x
		_expect(bounds.position.x >= left_edge and bounds.end.x <= right.global_position.x
			and is_equal_approx(bounds.get_center().y,right.get_global_rect().get_center().y),"既存見出しの間に相性図を表示する")
	_expect(slot.get_global_rect().grow(0.1).encloses(bounds) and diagram.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"図は空き領域の内側にあり、入力を遮らない")
	for item in controls:
		rectangles[item] = item.get_global_rect()
		_expect(not bounds.intersects(rectangles[item]),"既存要素に重ならない: " + String(item.name))
	var arrows := []
	for key in ["cut","cyber","bullet","impact"]:
		var icon := diagram.find_child(key,true,false) as TextureRect
		_expect(icon != null and icon.texture != null,"既存の属性図柄を表示する: " + key)
		arrows.append([key,diagram.call("advantage_against",key)])
	_expect(arrows == [["cut","cyber"],["cyber","bullet"],["bullet","impact"],["impact","cut"]],
		"各矢印は有利な相手を向き、最後の属性から先頭に戻る")
	var removed := diagram
	removed.get_parent().remove_child(removed)
	await _frames()
	for item in controls:
		_expect(rectangles[item].is_equal_approx(item.get_global_rect()),"図の有無で既存要素を動かさない: " + String(item.name))
	removed.queue_free()

# REQ-048-S02
func _check_story() -> void:
	var game := screen.game
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "probe")[0]
	game._pending_site = site
	game._commit_campaign_site()
	screen._render()

func _check_center(point: Vector2i) -> void:
	var focus := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(focus != null and focus.get_global_rect().get_center().distance_to(screen._map_area.get_global_rect().get_center()) <= 1.5,
		"画面に描いた地図は常に現在地を中心にする")

func _expect(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition

func _text_present(text: String) -> bool:
	return screen.find_children("*","Label",true,false).any(func(node): return node.text.contains(text))

func _capture(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(capture_dir.path_join(name+".png")) == OK,"確認画面を保存できる")

func _frames() -> void:
	# 演出の時間経過は REQ-053-S03 で確認し、他の画面テストは完了後を検証する。
	for _phase in range(3):
		if is_instance_valid(screen) and screen._story_transition != null and screen._story_transition.is_valid():
			screen._story_transition.custom_step(3.0)
	for _frame in range(3):
		await process_frame

# REQ-022-S04, REQ-022-S10
func _check_inheritance_marker() -> void:
	var game := screen.game
	var site: Dictionary = game.data.campaign.sites.filter(func(s): return s.kind == "final")[0]
	var point := Vector2i(site.at[0],site.at[1])
	game.position = point + Vector2i.RIGHT
	game._reveal()
	game.discovered.erase(point)
	screen._render()
	await _frames()
	_expect(screen.find_child("Legend_barrier",true,false) == null and screen.find_child("Legend_door",true,false) == null,
		"4ブロック版の凡例に扉と障害物を表示しない")
	var legend := screen.find_child("Legend_ai",true,false) as Control
	_expect(legend != null and legend.get_child(0) is Panel and legend.get_child(1) is Label
		and legend.get_child(1).text == "AI" and not _text_present("ボス") and not _text_present("継承システム"),
		"AIは図柄の右に表示し、継承システムは凡例に入れない")
	var logs := screen.find_child("Legend_field_log",true,false) as Control
	var ai_icon := legend.get_child(0) as Control
	var ai_label := legend.get_child(1) as Control
	_expect(legend.global_position.x-logs.get_global_rect().end.x >= 8.0
		and is_equal_approx(ai_label.global_position.x-ai_icon.get_global_rect().end.x,5.0),
		"余裕のある画面では凡例項目の間を広げ、図柄とラベルの距離を保つ")
	for pair: Array in [["field_log","site"],["ai","offline"],["admin_key","base"]]:
		var upper_icon := screen.find_child("Legend_"+pair[0],true,false).get_child(0) as Control
		var lower_icon := screen.find_child("Legend_"+pair[1],true,false).get_child(0) as Control
		_expect(is_equal_approx(upper_icon.global_position.x,lower_icon.global_position.x),
			"上段の図柄と下段のノードの図柄を揃える: " + pair[0])
	var heading := screen.find_child("NodeLegendHeading",true,false) as Label
	var home := screen.find_child("Legend_return",true,false).get_child(1) as Label
	_expect(heading.global_position.x-home.get_global_rect().end.x >= 40.0,
		"帰還先とノード見出しの間に余白を置く")
	var hidden := screen.find_child("InheritanceMapMarker",true,false) as Control
	_expect(hidden == null or not hidden.is_visible_in_tree(),"未踏の発信元を表示しない")
	game.discovered[point] = true
	game.campaign_stage = 3
	screen._render()
	await _frames()
	hidden = screen.find_child("InheritanceMapMarker",true,false) as Control
	_expect(hidden == null or not hidden.is_visible_in_tree(),"管理者キー取得前は発信元の図柄を表示しない")
	game.campaign_stage = 4
	screen._render()
	await _frames()
	var marker := screen.find_child("InheritanceMapMarker",true,false) as Control
	var cell := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if not _expect(marker != null and marker.is_visible_in_tree() and cell != null and not cell.disabled,
			"発見後は発信元の専用図柄と従来の移動先を表示する"):
		return
	var pitch := float(screen._map_edge + screen.TILE_GAP) * screen._map_grid.scale.x
	_expect(marker.mouse_filter == Control.MOUSE_FILTER_IGNORE and cell.find_child("Symbol",true,false) == null
		and marker.size.is_equal_approx(Vector2.ONE * pitch * 2.0)
		and marker.get_global_rect().get_center().is_equal_approx(cell.get_global_rect().get_center()),
		"発信元の図柄を2×2マス相当にし、同じマスを中心に描画して入力を遮らない")
	await _capture("inheritance-map")
	var start := marker.position
	screen._pan_map(Vector2(20,0))
	await _frames()
	_expect(marker.position.is_equal_approx(start + Vector2(20,0)),"専用の図柄をスクロールに追従させる")
	screen._zoom_map(0.22)
	await create_timer(0.30,true,false,true).timeout
	screen._zoom_map(0.80)
	await _frames()
	_expect(not screen._map_grid.visible and marker.is_visible_in_tree() and marker.size.x < pitch * 2.0,
		"縮小時も専用の図柄を地図に重ねる")
	screen._map_zoom = 1.0
	screen._recenter_map()
	await _frames()
	cell = screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if not _expect(cell != null,"詳細表示へ戻した後も継承システムのマスを選べる"):
		return
	var area := screen._map_area.get_global_rect()
	var hit := cell.get_global_rect().get_center()
	screen._tap_map_cell(hit,hit,area)
	await _frames()
	_expect(game.position == point and screen.find_child("InheritanceChoice",true,false) != null,
		"専用図柄を重ねても元の1マスを選ぶと継承システムを開く")
	screen._close_encounter_confirmation()
	await _frames()

# REQ-049-S01
func _check_inheritance_choices() -> void:
	var game := screen.game
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "final")[0]
	game.position = Vector2i(int(site.at[0]),int(site.at[1]))
	screen._render()
	await _frames()
	screen._interact()
	await _frames()
	var keep := screen.find_child("PreserveSystem",true,false) as Button
	var fight := screen.find_child("FightSystem",true,false) as Button
	var back := screen.find_child("BackInheritance",true,false) as Button
	if not _expect(keep != null and fight != null and back != null and _text_present("引き継ぎ信号")
			and _text_present("起動準備が始まっている") and _text_present("補助電力は続く") and _text_present("新しい文明") and fight.text == "壊す",
			"信号の正体と両方の代償を確認できる"):
		return
	_expect(fight.disabled and not keep.disabled and back.has_focus(),"戦闘条件が足りなくても維持を選べ、戻るに初期フォーカスを置く")
	for member in ["patch","pulse"]:
		game.recruited.append(member)
		game._init_character(member)
		game.active.append(member)
	screen._render()
	await _frames()
	fight = screen.find_child("FightSystem",true,false) as Button
	back = screen.find_child("BackInheritance",true,false) as Button
	_expect(fight != null and not fight.disabled,"3体稼働中はどちらの結末も選べる")
	var intro := screen.find_child("InheritanceIntro",true,false) as Label
	var options := screen.find_child("InheritanceOptions",true,false) as MarginContainer
	if _expect(intro != null and options != null,"説明と選択肢は別の段落にする"):
		var first := options.get_child(0).get_child(0) as Label
		_expect(first.global_position.y >= intro.get_global_rect().end.y + 18 and first.global_position.x == intro.global_position.x + 32,"選択肢は1行空けて字下げする")
		var last := options.get_child(0).get_child(1) as Label
		_expect(back.global_position.y >= last.get_global_rect().end.y + 24,"選択肢の説明とボタンの間を1行空ける")
	await _capture("inheritance-choice")
	back.pressed.emit()
	await _frames()
	_expect(not game.completed and game.combat == null,"戻るだけでは結末を決めない")
	screen._interact()
	await _frames()
	keep = screen.find_child("PreserveSystem",true,false) as Button
	keep.pressed.emit()
	await _frames()
	_expect(game.completed and game.ending == "preserved" and _text_present("走破完了：継承"),"維持を選んだ結果を画面に表示する")
	await _capture("inheritance-preserved")

# REQ-050-S06
func _check_locked_archive() -> void:
	var game := screen.game
	var language := TestLocale.language()
	game.position = Vector2i(5,15)
	game.discovered[game.position] = true
	game.campaign_stage = 2
	for lang in ["ja","en"]:
		TestLocale.apply(lang)
		screen._interact()
		await _frames()
		var window := screen.find_child("ArchiveRestore",true,false) as PanelContainer
		var restore := screen.find_child("RestoreArchive",true,false) as Button
		var title := "破損アーカイブ" if lang == "ja" else "Damaged Archive"
		if _expect(window != null and restore != null and restore.disabled,"未解放の復元ボタンは無効にする: " + lang):
			var labels := window.get_child(0).get_children().filter(func(child): return child is Label)
			_expect(labels.map(func(label: Label): return label.text) == [title,"0x??  ▒▒�▒  #?/#"],
				"解放時期に触れず、破損文字だけを表示する: " + lang)
		screen._close_archive_restore()
		await _frames()
	TestLocale.apply(language)

# REQ-050-S01
func _check_progression_unlock_notice() -> void:
	var original := screen.game
	var language := TestLocale.language()
	var expected := {
		"ja":["ノード間の転送を解放","モジュール合成を解放","アーカイブ復元を解放"],
		"en":["Node Transfer Unlocked","Module Fusion Unlocked","Archive Restoration Unlocked"],
	}
	var coordinate := RegEx.create_from_string("[0-9]+,[0-9]+")
	for lang: String in expected:
		TestLocale.apply(lang)
		var fixture := preload("res://game/session.gd").new(original.data,7419)
		fixture._read_block_intros[1] = true
		screen.game = fixture
		for stage in range(1,4):
			fixture._pending_site = {"stage":stage}
			fixture._commit_campaign_site()
			screen._render()
			await _frames()
			var question := screen.find_child("BlockQuestion",true,false) as Label
			var gate := screen.find_child("CampaignProgressDetail",true,false) as Label
			var analysis := screen.find_child("CampaignUnlockAnalysis",true,false) as Label
			var unlock := screen.find_child("CampaignUnlockDetail",true,false) as Label
			var done := screen.find_child("CloseCampaignNotice",true,false) as Button
			if _expect(question != null and gate != null and unlock != null and done != null,
				"問い、通路、独立した解放行、確認を同じ通知に出す: %s %d" % [lang,stage]):
				var text: String = expected[lang][stage-1]
				_expect(unlock.text == text and not gate.text.contains(text) and coordinate.search(gate.text) == null
					and gate.get_global_rect().end.y <= unlock.get_global_rect().position.y
					and unlock.get_global_rect().end.y <= done.get_global_rect().position.y,
					"座標を表示せず、解放を確認操作の直前に一度だけ置く: %s %d" % [lang,stage])
				if stage == 1:
					var copy := "GLITCHがプロトコル解析" if lang == "ja" else "GLITCH analyzed the protocol"
					_expect(analysis != null and analysis.text == copy
						and gate.get_global_rect().end.y <= analysis.get_global_rect().position.y
						and analysis.get_global_rect().end.y <= unlock.get_global_rect().position.y,
						"居住の通知では通路の案内と転送解放の間に解析の行を示す: " + lang)
					if lang == "ja":
						_expect(question.text == "便利な仕組みを自分たちで直せなくなったとき\n誰が暮らしを守るのか"
							and gate.text == "生産ブロックへの通路が開いた","居住の問いを変えず、通路名の後に座標を出さない")
				else:
					_expect(analysis == null,"他のブロックでは解析の行を追加しない")
			fixture.dismiss_story()
	TestLocale.apply(language)
	screen.game = original
	screen._render()
	await _frames()

# REQ-050-S01 / REQ-050-S02 / REQ-050-S04
func _check_unlock_controls() -> void:
	var game := screen.game
	await _check_locked_archive()
	game.campaign_stage = 3
	screen._interact()
	await _frames()
	var restore := screen.find_child("RestoreArchive",true,false) as Button
	_expect(restore != null and not restore.disabled and _text_present("エネルギー 8"),"解放済みなら消費を表示する")
	await _capture("archive-restore")
	screen._close_archive_restore()
	var home := game.registered_base
	var other := Vector2i(20,2)
	game.position = home
	game.owned_facilities[other] = true
	game.connected_facilities[other] = true
	game.owned_facilities[Vector2i(2,13)] = true
	game.campaign_stage = 0
	screen._open_facilities()
	await _frames()
	_expect(screen.find_child("FastTravel_20_2",true,false) == null,"居住認証AIの撃破前は転送ボタンを表示しない")
	screen._close_facilities()
	game.campaign_stage = 1
	screen._open_facilities()
	await _frames()
	var status_home := screen.find_child("FacilityStatus_1_1",true,false) as Label
	var status_other := screen.find_child("FacilityStatus_20_2",true,false) as Label
	var status_offline := screen.find_child("FacilityStatus_2_13",true,false) as Label
	if _expect(status_home != null and status_other != null and status_offline != null,"ノード名とは別に接続状態を表示する"):
		_expect(status_home.text == "接続済み" and status_other.text == "接続済み" and status_offline.text == "未接続"
			and is_equal_approx(status_home.global_position.x,status_other.global_position.x)
			and is_equal_approx(status_home.global_position.x,status_offline.global_position.x),"名称、現在地と転送ボタンの差にかかわらず接続状態の左端を揃える")
		var title := screen.find_child("FacilityName_1_1",true,false) as Label
		var labels := screen.find_children("FacilityName_*","Label",true,false)
		if _expect(title != null and labels.size() == 3,"ノード名を独立した列に並べる"):
			var widest := 0.0
			for item: Label in labels:
				var font := item.get_theme_font("font")
				widest = maxf(widest,font.get_string_size(item.text,HORIZONTAL_ALIGNMENT_LEFT,-1,item.get_theme_font_size("font_size")).x)
			var gap := status_home.global_position.x-title.global_position.x-widest
			_expect(gap >= 6 and gap <= 10,"最長のノード名のすぐ隣に接続状態を揃える")
	var travel := screen.find_child("FastTravel_20_2",true,false) as Button
	if _expect(travel != null and not travel.disabled,"生産配分AIの撃破前でも、居住認証AI撃破後に転送ボタンを表示する"):
		await _capture("fast-travel")
		travel.pressed.emit()
		await _frames()
		_expect(game.position == other and not screen._facilities_open,"転送で行き先の地図へ戻る")
	game.campaign_stage = 4
	for unit in game.data.characters:
		if unit == "sift":
			continue
		game.recruited.append(unit)
		game._init_character(unit)
	screen._open_editor()
	await _frames()
	var last := screen.find_child("Active_null",true,false) as Button
	var roster := screen.find_child("RosterScroll",true,false) as ScrollContainer
	if _expect(last != null and roster != null and roster.is_ancestor_of(last),"9体の編成欄をスクロール内に置く"):
		roster.ensure_control_visible(last)
		await _frames()
		_expect(roster.get_global_rect().intersects(last.get_global_rect()) and screen.find_child("OpenUnitFormation",true,false).visible,"最後のユニットにスクロールしても配置ボタンは残る")
	await _capture("expanded-roster")
	screen._close_editor()
	game.position = Vector2i(18,-7)
	game.discovered[game.position] = true
	screen._render()
	await _frames()
	_check_center(game.position)
	screen._interact()
	await _frames()
	_expect(_text_present("選別実験庫の守護AI") and _text_present("GLITCH / 手動復旧"),"隠し区画の勝利で解放するスキルを事前に示す")
	await _capture("hidden-capstone")
	screen._close_encounter_confirmation()
	for unit in game.recruited:
		if unit != "sift":
			game.hp.erase(unit)
	game.recruited = ["sift"]

# REQ-051-S03
func _check_rematch_screen() -> void:
	var game := screen.game
	game.campaign_stage = 4
	var point := Vector2i(4,3)
	game.position = point
	game._reveal()
	screen._render()
	await _frames()
	screen._interact()
	await _frames()
	_expect(_text_present("高出力警備AI") and not _text_present("高出力警備AI・リミッター解除"),"強化警備機の再戦をマップの現地から確認できる")
	await _capture("guard-rematch")
	screen._close_encounter_confirmation()

# REQ-053-S04
func _check_ai_defeat_presentation() -> void:
	var game := screen.game
	game.story_notice = {"ai_defeat":true,"title":"選別実験庫の守護AI 停止","detail":"選別に疑問を呈した記録だけが、異常値として除外された\n残った記録では、全員が選別に同意していた","receipt":{"title":"最終パッシブ解放","detail":"GLITCH　手動復旧"}}
	screen._render()
	await _frames()
	_expect_story_layer("CampaignNotice")
	var done := screen.find_child("CloseCampaignNotice",true,false) as Button
	if _expect(done != null and done.has_focus() and screen.find_child("AiDefeatTitle",true,false) != null
		and screen.find_child("AiDefeatDetail",true,false) != null and _text_present("最終パッシブ解放")
		and _text_present("手動復旧"), "AI撃破後文と報酬を枠なしの帯で確認できる"):
		done.pressed.emit()
		await _frames()
		_expect(game.story_notice.is_empty(),"AI撃破通知の確認で探索に戻る")
	game.story_notice.clear()

# REQ-052-S01, REQ-072-S01
func _read_block_intro(title: String) -> void:
	var done := screen.find_child("CloseBlockIntro",true,false) as Button
	if not _expect(done != null and _text_present(title),"初入場の導入を表示する: " + title):
		return
	_expect_story_layer("BlockIntro")
	_expect(not screen._map_area.can_process() and done.has_focus(),"導入中は背景の探索を止める")
	await _capture("intro-" + title)
	done.pressed.emit()
	await _frames()
	_expect(screen.find_child("CloseBlockIntro",true,false) == null,"導入を閉じて探索を始める")
	_expect(screen.find_child("MapBlockName",true,false) == null and screen.find_child("RunState",true,false) == null,
		"導入文は従来どおり表示し、通常探索にブロックと待機状態の行は置かない")
	if screen.find_child("FreightPassage",true,false) == null:
		var area := screen._map_area
		var map := area.get_parent() as Control
		_expect(absf(area.get_global_rect().position.y-map.get_global_rect().position.y) <= 1.0,
			"通常のマップ表示を内側の上端から使う")

# REQ-052-S01
func _read_startup_story() -> void:
	var start := screen.find_child("StartNewGame",true,false) as Button
	if not _expect(start != null and screen.game == null,"起動メニューから新規開始できる"):
		return
	start.pressed.emit()
	await _frames()
	var prologue := screen.find_child("PrologueContinue",true,false) as Button
	if not _expect(prologue != null and screen.game == null,"起動時はプロローグだけを表示する"):
		return
	prologue.pressed.emit()
	await _frames()
	if _expect(screen.find_child("BlockIntro",true,false) != null
			and screen.find_child("ResourceManager",true,false) == null
			and screen.find_child("CoachOverlay",true,false) == null,"プロローグ後は設定やガイドより先に居住ブロックを紹介する"):
		await _read_block_intro("居住ブロック")
		var coach := screen.find_child("CoachOverlay",true,false) as Control
		_expect(screen.find_child("ResourceManager",true,false) == null and coach != null and coach.get_meta("screen","") == "map",
			"導入の後はリソース管理を挟まず最初の探索ガイドを表示する")
		await _capture("startup-to-map")


# REQ-053-S01
func _expect_story_layer(name: String) -> void:
	var shade := screen.find_child(name,true,false) as TextureRect
	if not _expect(shade != null and shade.texture is GradientTexture2D
		and shade.find_children("*","PanelContainer",true,false).is_empty(),"物語は枠なしのグラデーションで表示する: " + name):
		return
	var band := (shade.texture as GradientTexture2D).gradient
	var body := shade.get_child(0).get_child(0) as Control
	var top := body.position.y / shade.size.y
	var bottom := body.get_rect().end.y / shade.size.y
	var middle := band.sample((top + bottom) / 2.0)

	var edge_top := band.sample(0.0)
	var edge_bottom := band.sample(1.0)
	_expect(middle.r < 0.03 and middle.a >= 0.9 and middle.a < 1.0
		and middle.is_equal_approx(band.sample(top - minf(top*0.1,20.0/shade.size.y)))
		and middle.is_equal_approx(band.sample(bottom + minf((1.0-bottom)*0.1,20.0/shade.size.y)))
		and edge_top.a > 0.0 and edge_top.a < middle.a and edge_top.is_equal_approx(edge_bottom)
		and band.colors.size() == 4 and band.offsets[0] < band.offsets[1] and band.offsets[2] < band.offsets[3],
		"文章の上下に濃い余白を確保し、外側に向かって透ける: " + name)

# REQ-067-S03
func _check_live_status_badges() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game.start_battle(["guard","runner"],false)
	var combat := fixture.game.combat
	var ally: Dictionary = combat.allies[0]
	var foe: Dictionary = combat.enemies[0]
	ally.statuses.virus = [{"turns":2}]
	foe.resistances = ["burn"]
	foe.statuses.burn = [{"turns":1},{"turns":2},{"turns":2}]
	foe.statuses.shock = [{"turns":2},{"turns":0}]
	fixture._render()
	await _frames()
	var badges := fixture.find_child("FighterActiveStatuses_enemy_0",true,false) as Control
	var hp := fixture.find_child("FighterHpMax_enemy_0",true,false) as Control
	var offense := fixture.find_child("FighterOffense_enemy_0",true,false) as Control
	var resistance := fixture.find_child("Resistance_burn",true,false)
	var ally_badges := fixture.find_child("FighterActiveStatuses_ally_0",true,false)
	if _expect(badges != null and ally_badges != null and resistance != null,"両陣営の状態を耐性と別の欄に表示する"):
		var burn := badges.get_node_or_null("Active_burn") as PanelContainer
		_expect(burn != null and (burn.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a == 1.0
			and badges.get_global_rect().end.y <= hp.get_global_rect().position.y
			and is_equal_approx(badges.get_global_rect().end.x,hp.get_global_rect().end.x)
			and offense.get_global_rect().end.x < badges.get_global_rect().position.x,
			"状態は塗りつぶしバッジを攻撃アイコンから離し、HPの真上に右揃えで表示する")
		_expect(_active_status_number(fixture,"enemy_0","burn") == "3"
			and _active_status_number(fixture,"enemy_0","shock") == "1"
			and _active_status_number(fixture,"ally_0","virus") == "1",
			"複数状態を分け、有効な重なりだけを通常の数字で表示する")
	combat._expire_status_turn(foe)
	fixture._render()
	await _frames()
	_expect(_active_status_number(fixture,"enemy_0","burn") == "2","期限切れで延焼の重なりが3から2へ変わる")
	ally.statuses.erase("virus")
	combat._expire_status_turn(foe)
	fixture._render()
	await _frames()
	_expect(fixture.find_child("FighterActiveStatuses_enemy_0",true,false) == null
		and fixture.find_child("FighterActiveStatuses_ally_0",true,false) == null,
		"解除または期限切れでバッジを消す")
	foe.statuses.delay = [{"turns":2}]
	foe.hp = 0
	fixture._render()
	await _frames()
	_expect(fixture.find_child("FighterActiveStatuses_enemy_0",true,false) == null,"戦闘不能のユニットには付着バッジを表示しない")
	fixture.queue_free()

# REQ-024-S05
# REQ-024-S06
func _check_enemy_identity_glyphs() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game.start_battle(["runner"],false)
	var foe: Dictionary = fixture.game.combat.enemies[0]
	foe.attack_attribute = "cut"
	foe.attack_status = ""
	foe.tactics = {}
	foe.field_protection = 1.0
	foe.armor_attribute = ""
	foe.resistances = []
	fixture._render()
	await _frames()
	var plain := fixture.find_child("EnemyCrest_0",true,false) as Crest
	if not _expect(plain != null,"敵名の横に攻撃手段を反映した記号を置く"):
		fixture.queue_free()
		return
	var base: Array = plain.polygons.duplicate()
	_expect(plain.accents.keys() == ["cut"],"最初は所持する切断だけ形に出る")
	foe.tactics = {"actions":2,"firmware":{"mode":"burst","attribute":"impact"},"moves":["dual"],"effects":["burn","virus"],"chance":100}
	foe.field_protection = 0.8
	foe.armor_attribute = "bullet"
	foe.resistances = ["shock"]
	foe.statuses = {"delay":[{"turns":2}]}
	fixture._render()
	await _frames()
	var info := fixture.find_child("EnemyCrest_0",true,false) as Crest
	var board := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
	var accents: Dictionary = info.accents.duplicate(true)
	var received := fixture.find_child("FighterActiveStatuses_enemy_0",true,false)
	_expect(info.polygons == base and board.polygons == base and board.accents == accents
		and accents.size() == 7 and accents.has_all(["actions","cut","impact","burn","virus","resist_bullet","resist_shock"]),
		"多彩な攻撃手段だけ記号の形を増やし、盤面と敵名で同じ輪郭を使う")
	_expect(accents.get("burn",{}).get("ink") == Color("#d9dfe4")
		and accents.get("burn",{}).get("polygons") != accents.get("virus",{}).get("polygons")
		and received != null,"所持する異常は白い幾何形状にし、受けた遅延は既存バッジで示す")
	_expect(accents.cut.polygons[0][0].y < 0.0 and accents.burn.polygons[0][0].x > 0.0
		and accents.resist_shock.polygons[0][0].y > 0.0 and accents.actions.polygons.size() == 2
		and accents.actions.polygons[0][0].x < 0.0,"上が攻撃、右が付与、下が防御、左が行動回数になる")
	foe.statuses.clear()
	fixture._render()
	await _frames()
	info = fixture.find_child("EnemyCrest_0",true,false) as Crest
	_expect(info.accents == accents and fixture.find_child("FighterActiveStatuses_enemy_0",true,false) == null,
		"解除しても所持する攻撃手段を示す輪郭は変わらない")
	await _capture("enemy-repertoire-battle")
	fixture.queue_free()

# REQ-024-S07, REQ-024-S12
func _check_ai_board_glyphs() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game.position = Vector2i(24,2)
	var site: Dictionary = fixture.game.data.campaign.site_index["24,2"]
	if not _expect(fixture.game.start_battle(["ai","runner"],true,site),"盤面でAIと一般の敵を並べる"):
		fixture.queue_free()
		return
	fixture.game.combat.enemies[0].statuses.delay = [{"turns":2}]
	fixture._render()
	await _frames()
	var board := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
	var heading := fixture.find_child("EnemyCrest_0",true,false) as Crest
	var ordinary := fixture.find_child("FormationCrest_enemy_1",true,false) as Crest
	if _expect(board != null and heading != null and ordinary != null and "ai_board_detail" in board,
		"AIの盤面専用記号を描く"):
		var detail: Dictionary = board.get("ai_board_detail")
		var frame := board.get_parent().get_parent() as Control
		_expect(not detail.is_empty() and frame.get_global_rect().encloses(board.get_global_rect())
			and detail.get("role","") == "required" and detail.get("role_traces",[]).size() == 3
			and detail.get("aux_traces",[]).size() > 2
			and board.size.x >= minf(frame.size.x,frame.size.y)*0.80,"複雑な図形を大きくしても占有枠の内側に収める")
		_expect(board.polygons == heading.polygons and heading.get("ai_board_detail").is_empty()
			and ordinary.get("ai_board_detail").is_empty(),"AI以外の盤面と名前横は基本記号を維持する")
		var flow := board.get_node_or_null("CircuitPulse") as Control
		_expect(flow != null and frame.get_global_rect().encloses(flow.get_global_rect())
			and not heading.has_node("CircuitPulse") and not ordinary.has_node("CircuitPulse"),"生存する通常AIだけが枠内に流れる回路を持つ")
		if flow != null:
			await _check_circuit_flow(flow,board)
		_expect(board.accents.has("delay") and heading.accents.has("delay"),"遅延の形はAIの盤面と名前横に残る")
	fixture.queue_free()

# REQ-024-S12
func _check_circuit_flow(flow: Control, core: Crest) -> void:
	var original_shape := core.polygons.duplicate()
	var rect := core.get_global_rect()
	var a: Array = flow.call("segments_at",1.31)
	var b: Array = flow.call("segments_at",2.03)
	_expect(not a.is_empty() and not b.is_empty() and a != b,"光の細い尾と先端だけが時刻に応じて進む")
	for segment: Dictionary in a + b:
		var on_trace := false
		for route: PackedVector2Array in flow.get("paths"):
			for i in range(1,route.size()):
				var p := Geometry2D.get_closest_point_to_segment(segment.from,route[i-1],route[i])
				var q := Geometry2D.get_closest_point_to_segment(segment.to,route[i-1],route[i])
				if p.distance_to(segment.from) < 0.01 and q.distance_to(segment.to) < 0.01:
					on_trace = true
		_expect(on_trace and Rect2(Vector2.ZERO,flow.size).has_point(segment.from)
			and Rect2(Vector2.ZERO,flow.size).has_point(segment.to),"光は折れ線の角を飛ばず、背景からはみ出さない")
	await _frames()
	_expect(core.polygons == original_shape and core.get_global_rect().is_equal_approx(rect),"中央の記号は回転や移動をしない")

# REQ-024-S08
func _check_machine_board_rotation() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	if not _expect(fixture.game.start_battle(["drone","runner"],false),"一般の機械と生存者を並べる"):
		fixture.queue_free()
		return
	fixture._render()
	await _frames()
	var drone := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
	var survivor := fixture.find_child("FormationCrest_enemy_1",true,false) as Crest
	var heading := fixture.find_child("EnemyCrest_0",true,false) as Crest
	if _expect(drone != null and survivor != null and heading != null,"戦闘盤面に機械と生存者の記号がある"):
		_expect(drone.has_machine_motion() and not survivor.has_machine_motion() and not heading.has_machine_motion()
			and drone.ai_board_detail.is_empty() and drone.polygons == heading.polygons,
			"機械の盤面だけ動き、背景や基本形のデータは変えない")
		var old := drone.machine_polygon_at(2,0.55)
		_expect(old != drone.machine_polygon_at(2,0.0) and drone.machine_polygon_at(0,0.55) == drone.polygons[0]
			and drone.machine_polygon_at(1,0.55) == drone.polygons[1],"監視ドローンは中央の小片だけ動き、大きな板は固定する")
		fixture._render()
		await _frames()
		var next := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
		_expect(next != null and next.machine_polygon_at(2,0.55) == old,"再描画の前後で同一時刻の位相を維持する")
	_check_machine_part_axes()
	fixture.queue_free()

# REQ-024-S08
func _check_machine_part_axes() -> void:
	var icon := Crest.new("drone",Crest.Kind.ENEMY,Color.WHITE,64)
	icon.polygons = [
		_motion_rect(Vector2(-0.72,-0.78),Vector2(0.33,1.56)),
		_motion_rect(Vector2(-0.13,-0.62),Vector2(0.13,0.40)),
		_motion_rect(Vector2(0.31,-0.64),Vector2(0.43,0.14)),
		_motion_rect(Vector2(0.40,0.29),Vector2(0.17,0.17)),
	]
	icon.enable_machine_rotation()
	var tall := icon.machine_polygon_at(1,0.55)
	var wide := icon.machine_polygon_at(2,0.55)
	var square := icon.machine_polygon_at(3,0.55)
	_expect(icon.machine_polygon_at(0,0.55) == icon.polygons[0],"大きい部品は固定する")
	_expect(not is_equal_approx(tall[0].x,tall[1].x) and not is_equal_approx(tall[0].y,tall[1].y)
		and is_equal_approx(tall[0].distance_to(tall[1]),0.13),"縦長部品は長さを保って画面内で回る")
	_expect(is_equal_approx(wide[0].x,0.31) and not is_equal_approx(wide[0].y,-0.64),
		"横長部品は横軸を保って奥行き方向に回る")
	var offset: Vector2 = square[0]-icon.polygons[3][0]
	_expect((is_zero_approx(offset.x) != is_zero_approx(offset.y))
		and square[2].is_equal_approx(icon.polygons[3][2]+offset),"正方形に近い部品は空きへ平行移動する")
	var cycle := Crest.MACHINE_PERIOD
	_expect(icon.machine_polygon_at(3,cycle*0.25) != icon.machine_polygon_at(3,cycle*0.75)
		and icon.machine_polygon_at(3,cycle) == icon.machine_polygon_at(3,0.0),
		"小片は往復して同じ位置に戻る")
	icon.free()

func _motion_rect(at: Vector2, extent: Vector2) -> PackedVector2Array:
	return PackedVector2Array([at,at+Vector2(extent.x,0),at+extent,at+Vector2(0,extent.y)])

# REQ-024-S09, REQ-024-S12
func _check_final_ai_layers() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game.position = Vector2i(2,47)
	var site: Dictionary = fixture.game.data.campaign.site_index["2,47"]
	if _expect(fixture.game.start_battle(site.group,true,site),"継承システムの戦闘を起動する"):
		fixture._render()
		await _frames()
		var board := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
		var heading := fixture.find_child("EnemyCrest_0",true,false) as Crest
		_expect(board != null and heading != null and board.ai_board_detail.has("inner")
			and board.ai_board_detail.inner.get("traces",[]).size() >= 4
			and not heading.ai_board_detail.has("inner") and board.polygons == heading.polygons,
			"継承システムだけ複数の内層を盤面に重ね、小記号はそのまま")
		var lattice := fixture.find_child("InheritanceBoardLattice",true,false) as Control
		var grid := fixture.find_child("EnemyFormationGrid",true,false) as GridContainer
		var enemies: Array = fixture.game.combat.enemies
		_expect(lattice != null and grid != null and lattice.get_global_rect().is_equal_approx(grid.get_global_rect())
			and lattice.get_index() > grid.get_index() and lattice.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and enemies.size() == 2 and enemies[0].formation_size == Vector2i(5,5)
			and enemies[1].key == "warden","最終AIの背景は敵の全マスを覆い、5×5の占有と護衛は維持する")
		var flow := lattice.get_node_or_null("CircuitPulse") as Control if lattice != null else null
		_expect(flow != null and flow.get_global_rect().is_equal_approx(grid.get_global_rect())
			and not board.has_node("CircuitPulse"),"継承システムの光だけは護衛を含む敵側の全盤面を流れる")
		_expect(fixture.game.combat._best_strip(enemies,"row").size() == 2
			and fixture.game.combat._best_strip(enemies,"column").is_empty(),"横一列は両者を含め、縦一列には同時に含めない")
		enemies[0].hp = 0
		fixture._render()
		await _frames()
		_expect(fixture.find_child("InheritanceBoardLattice",true,false) == null
			and fixture.find_child("FormationCrest_enemy_1",true,false) != null and enemies[1].hp > 0
			and fixture.game.combat.result.is_empty(),"最終AIが倒れると背景回路だけは消え、生存中の護衛との戦闘は続く")
	fixture.queue_free()

# REQ-024-S11, REQ-024-S12
func _check_guard_limit_glyph() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game.position = Vector2i(4,3)
	var rematch: Dictionary = fixture.game.data.campaign.rematch_index["4,3"]
	if not _expect(fixture.game.start_battle(["guard"],false,{},true),"通常の高出力警備AIと交戦する"):
		fixture.queue_free()
		return
	fixture._render()
	await _frames()
	var normal := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
	_expect(normal != null and not normal.ai_board_detail.has("inner")
		and fixture.find_child("GuardLimitLattice",true,false) == null,"通常の警備AIには解除演出を出さない")
	fixture.game.combat = null
	if not _expect(fixture.game.start_battle(rematch.group,false,rematch),"高出力警備AIの再戦を起動する"):
		fixture.queue_free()
		return
	fixture._render()
	await _frames()
	_expect(fixture.game.combat.enemies[0].name == "高出力警備AI","再戦でも敵の表示名にはリミッター解除を付けない")
	var board := fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
	var heading := fixture.find_child("EnemyCrest_0",true,false) as Crest
	var lattice := fixture.find_child("GuardLimitLattice",true,false) as Control
	var escort := fixture.find_child("FormationCrest_enemy_1",true,false) as Crest
	if _expect(board != null and heading != null and lattice != null and escort != null,"解除個体にだけ多層の専用背景を描く"):
		var frame := board.get_parent().get_parent() as Control
		var escort_frame := escort.get_parent().get_parent() as Control
		_expect(lattice.get_parent() == frame and lattice.clip_contents
			and frame.get_global_rect().is_equal_approx(lattice.get_global_rect())
			and not lattice.get_global_rect().intersects(escort_frame.get_global_rect())
			and fixture.find_child("InheritanceBoardLattice",true,false) == null,"背景回路は占有枠に一致し護衛と盤面には出ない")
		_expect(board.ai_board_detail.has("inner") and board.polygons == heading.polygons
			and board.ai_board_detail.get("role","") == "optional"
			and board.ai_board_detail.get("role_traces",[]).size() == 2
			and heading.ai_board_detail.is_empty() and not escort.ai_board_detail.has("inner"),"多層の内装は解除個体の盤面だけに描く")
		var flow := lattice.get_node_or_null("CircuitPulse") as Control
		_expect(flow != null and frame.get_global_rect().is_equal_approx(flow.get_global_rect())
			and not escort.has_node("CircuitPulse"),"解除個体の光は護衛には流れず、本人の占有枠に収まる")
	fixture.game.combat.enemies[0].hp = 0
	fixture._render()
	await _frames()
	_expect(fixture.find_child("GuardLimitLattice",true,false) == null
		and fixture.find_child("FormationCrest_enemy_1",true,false) != null,"解除個体が倒れた後は護衛だけ表示する")
	fixture.game.combat = null
	fixture.game.position = Vector2i(24,2)
	rematch = fixture.game.data.campaign.rematch_index["24,2"]
	if _expect(fixture.game.start_battle(rematch.group,false,rematch),"必須AIの再戦を起動する"):
		fixture._render()
		await _frames()
		board = fixture.find_child("FormationCrest_enemy_0",true,false) as Crest
		lattice = fixture.find_child("GuardLimitLattice",true,false) as Control
		_expect(board != null and lattice != null and board.ai_board_detail.has("inner")
			and board.ai_board_detail.get("role","") == "required"
			and board.ai_board_detail.get("role_traces",[]).size() == 3,"解除後の必須AIも本人の枠内に閉じた回路を持つ")
	fixture.queue_free()


# REQ-024-S10
func _check_capstone_glyph() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture._paused = true
	fixture.game._levels.sift = 20
	fixture.game.start_battle(["runner"],false)
	fixture._render()
	await _frames()
	var before := fixture.find_child("FormationCrest_ally_0",true,false) as Crest
	if not _expect(before != null and "capstone_detail" in before,"味方の取得状態で盤面記号の追加層を決める"):
		fixture.queue_free()
		return
	var base := before.polygons.duplicate()
	var original_size := before.size
	_expect(before.get("capstone_detail").is_empty(),"レベルスキルのみでは元の記号を描く")
	fixture.game.unlocked_capstones.sift = true
	fixture._render()
	await _frames()
	var after := fixture.find_child("FormationCrest_ally_0",true,false) as Crest
	var small := fixture.find_child("BattleCrest_sift",true,false) as Crest
	var frame := after.get_parent().get_parent() as Control
	_expect(after.polygons == base and after.size.x > original_size.x
		and after.get("capstone_detail").get("traces",[]).size() >= 3
		and after.get("capstone_detail").get("ink") == Color("#b4b9c1")
		and after.get("capstone_detail").get("opacity",1.0) < 1.0
		and frame.get_global_rect().encloses(after.get_global_rect())
		and small.polygons == base and small.get("capstone_detail").is_empty(),"取得済みの盤面だけ多層で、名前横と占有枠はそのまま")
	# REQ-024-S10: 外装とは別に継承システムと同じ内層を持ち、色の差ではなく明度で区別する。
	var battle_layers: Dictionary = after.get("capstone_detail")
	var seen_plates := []
	var seen_traces := []
	var seen_frames := []
	for key: String in fixture.game.data.characters:
		var icon := Crest.new(key,Crest.Kind.UNIT,Crest.unit_color(key),65)
		icon.enable_capstone_form(key)
		_expect(icon.capstone_detail.plates not in seen_plates and icon.capstone_detail.traces not in seen_traces
			and icon.capstone_detail.frame not in seen_frames
			and icon.capstone_detail.opacity == battle_layers.opacity
			and icon.polygons == Crest.shape_for(key,Crest.Kind.UNIT),"背景の外装と回路はユニットごとに異なり、基本形と透過は維持する: "+key)
		seen_plates.append(icon.capstone_detail.plates)
		seen_traces.append(icon.capstone_detail.traces)
		seen_frames.append(icon.capstone_detail.frame)
		icon.free()
	var inherited: Dictionary = battle_layers.get("inner",{})
	var light: Color = inherited.get("ink", Color.BLACK)
	_expect(inherited.get("plates",[]).size() == 4 and inherited.get("traces",[]).size() == 8
		and light.s < 0.09 and light.v > Color("#b4b9c1").v
		and inherited.get("opacity",1.0) < 1.0,"味方の継承記号は独立した明るい半透明グレーの内層を持つ")
	fixture.game.combat = null
	fixture._open_collection("units")
	await _frames()
	var trace := fixture.find_child("CollectionItem_unit_sift",true,false) as Button
	trace.pressed.emit()
	await _frames()
	var portrait := fixture.find_child("UnitCatalogCrest",true,false) as Crest
	_expect(portrait != null and portrait.polygons == base and portrait.get("capstone_detail") == battle_layers,"取得済みなら図鑑詳細も同じ基本記号と継承の層を描く")
	fixture.game.unlocked_capstones.erase("sift")
	trace.pressed.emit()
	await _frames()
	portrait = fixture.find_child("UnitCatalogCrest",true,false) as Crest
	_expect(portrait != null and portrait.get("capstone_detail").is_empty(),"未取得の図鑑詳細に層は出さない")
	fixture.queue_free()

func _active_status_number(fixture: Main, suffix: String, key: String) -> String:
	var badges := fixture.find_child("FighterActiveStatuses_"+suffix,true,false)
	var badge := badges.find_child("Active_"+key,true,false) if badges != null else null
	var label := badge.find_child("StatusStacks",true,false) as Label if badge != null else null
	return label.text if label != null else ""


# REQ-037-S05
func _check_ally_info_alignment() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._start()
	fixture._block_intro.clear()
	fixture.game.take_block_intro()
	fixture._paused = true
	fixture.game.recruited.append("patch")
	fixture.game._init_character("patch")
	fixture.game.active.append("patch")
	fixture.game._ally_layout = {"sift":Vector2i(1,4),"patch":Vector2i(0,1)}
	if not _expect(fixture.game.start_battle(["scout"],false),"上下に空きがある配置で戦闘を始める"):
		fixture.queue_free()
		return
	fixture.game.combat.allies[1].hp = 0
	fixture._render()
	await _frames()
	for index in 2:
		var bar := fixture.find_child("FighterBar_ally_%d" % index,true,false) as ProgressBar
		var crest := fixture.find_child("FormationCrest_ally_%d" % index,true,false) as Control
		if _expect(bar != null and crest != null,"戦闘不能も含め、味方の情報と配置を保持する"):
			var info := (bar.get_parent() as Control).get_global_rect()
			var footprint := (crest.get_parent().get_parent() as Control).get_global_rect()
			_expect(absf(info.get_center().y - footprint.get_center().y) <= 1.0 and
				info.position.y >= footprint.position.y and info.end.y <= footprint.end.y,
				"編成順でなく空きのある占有枠と同じ高さに味方情報を置く: %d" % index)
	var enemy := fixture.find_child("FighterBar_enemy_0",true,false) as ProgressBar
	_expect(enemy != null and enemy.get_parent().get_parent() is VBoxContainer,"敵情報は従来の一覧を維持する")
	await _capture("battle-ally-info-alignment")
	fixture.queue_free()


# REQ-033-S04
# REQ-067-S01, REQ-067-S02, REQ-037-S01
# REQ-084-S03
func _check_offensive_badges() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture.game.take_block_intro()
	fixture._paused = true
	fixture.game.start_battle(["scout","runner"],false)
	var battle := fixture.game.combat
	var ally: Dictionary = battle.allies[0]
	ally.gear_attacks = {"gear:01":1,"gear:02":1,"gear:03":1}
	ally.weapon_profiles = {"gear:01":{"attribute":"cut","status":"burn"},
		"gear:02":{"attribute":"cyber","status":"delay"},"gear:03":{"attribute":"cut","status":"burn"}}
	var foe: Dictionary = battle.enemies[0]
	foe.attack_attribute = "impact"
	foe.attack_status = "virus"
	foe.tactics = {"moves":["strike","status"],"extras":["pressure"],"actions":2,"effects":["burn","shock"],"chance":38}
	foe.armor_attribute = "bullet"
	foe.resistances = ["virus"]
	foe.statuses.delay = [{"turns":2,"amount":5,"source":ally}]
	fixture._render()
	await _frames()
	for suffix: String in ["ally_0","enemy_0"]:
		var offense := fixture.find_child("FighterOffense_" + suffix,true,false) as Control
		var label := fixture.find_child("FighterName_" + suffix,true,false) as Label
		if not _expect(offense != null and label != null,"攻撃アイコンを両陣営の名前横に置く: "+suffix):
			continue
		var expected := ["cut","cyber","burn","delay"] if suffix == "ally_0" else ["impact","burn","shock","actions_2"]
		var keys := offense.get_children().map(func(child): return str(child.name))
		var text_width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		var gap := offense.global_position.x-label.global_position.x-text_width
		_expect(gap >= 0.0 and gap <= 9.0,"名前の実際の文字幅のすぐ後ろに攻撃アイコンを置く: "+suffix)
		_expect(keys == expected and label.get_global_rect().end.x <= offense.global_position.x
			and absf(label.get_global_rect().get_center().y-offense.get_global_rect().get_center().y) <= 1.0,
			"未使用の攻撃を含め実際に使える属性と付与効果だけを並べる")
		for badge in offense.get_children():
			_expect(not badge.tooltip_text.is_empty(),"攻撃アイコンの意味を確認できる")
	var hate := fixture.find_child("FighterHate_ally_0",true,false) as Label
	var ally_name := fixture.find_child("FighterName_ally_0",true,false) as Label
	_expect(hate != null and ally_name != null and hate.text == "100%" and not hate.tooltip_text.is_empty()
		and hate.global_position.y >= ally_name.get_global_rect().end.y
		and fixture.find_child("FighterHate_enemy_0",true,false) == null,"ヘイトを味方名の下だけに出す")
	await _check_hate_alignment(fixture)
	var defense := fixture.find_child("FighterIcons_enemy_0",true,false) as Control
	_expect(defense != null and defense.get_node_or_null("bullet") != null
		and defense.get_node_or_null("Resistance_virus") != null and defense.get_child_count() == 2,
		"HP側には対属性と効果耐性だけを表示する")
	var offense := fixture.find_child("FighterOffense_enemy_0",true,false) as Control
	var hp := fixture.find_child("FighterHpMax_enemy_0",true,false) as Label
	var bar := fixture.find_child("FighterBar_enemy_0",true,false) as ProgressBar
	if _expect(offense != null and defense != null and hp != null and bar != null,"戦闘情報には攻撃、耐性とHP、バーの3段がある"):
		_expect(is_equal_approx(offense.global_position.x,defense.global_position.x)
			and offense.get_global_rect().end.y <= defense.global_position.y
			and defense.get_global_rect().end.y <= bar.global_position.y
			and is_equal_approx(hp.get_global_rect().end.x,bar.get_global_rect().end.x),
			"攻撃と耐性の開始位置を揃え、HPは2段目の右端、バーは3段目に置く")
		for i in mini(offense.get_child_count(),defense.get_child_count()):
			var attack_slot := offense.get_child(i) as Control
			var resist_slot := defense.get_child(i) as Control
			_expect(is_equal_approx(attack_slot.get_global_rect().get_center().x,resist_slot.get_global_rect().get_center().x),
				"攻撃と耐性のアイコン中心が各列で揃う: %d" % i)
	foe.hp = 0
	fixture._render()
	await _frames()
	var down_row := fixture.find_child("FighterIcons_enemy_0",true,false)
	_expect(down_row != null and down_row.get_node_or_null("down") == null
		and fixture.find_child("Legend_down",true,false) == null
		and (fixture.find_child("FighterHpCurrent_enemy_0",true,false) as Label).text == "0",
		"戦闘不能はHP0で示し、情報欄と凡例にアイコンを出さない")
	var legend := fixture.find_child("BattleGlyphLegend",true,false)
	var columns := [["Legend_cut","Legend_burn"],["Legend_cyber","Legend_shock"],
		["Legend_bullet","Legend_virus"],["Legend_impact","Legend_delay"],
		["LegendResistance","Legend_actions_2"],["Legend_armor","Legend_actions_3"]]
	for pair: Array in columns:
		var top := legend.find_child(pair[0],true,false).get_child(0) as Control
		var bottom := legend.find_child(pair[1],true,false).get_child(0) as Control
		_expect(is_equal_approx(top.global_position.x,bottom.global_position.x)
			and is_equal_approx(top.get_global_rect().get_center().x,bottom.get_global_rect().get_center().x),
			"凡例の上下で各列のアイコン起点を揃える: " + str(pair[0]))
	fixture.queue_free()
	await _frames()


# REQ-066-S01
func _check_enemy_exit() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture.game.take_block_intro()
	fixture._paused = true
	fixture.game.recruited.append("pulse")
	fixture.game._init_character("pulse")
	fixture.game.active.append("pulse")
	for fast: bool in [false,true]:
		fixture.game.combat = null
		fixture._fast = fast
		fixture.game.start_battle(["scout","runner"],false)
		var battle := fixture.game.combat
		var enemy: Dictionary = battle.enemies[0]
		var ally: Dictionary = battle.allies[0]
		enemy.hp = 1
		enemy.speed = 999
		enemy.statuses.burn = [{"turns":3,"amount":10,"source":ally}]
		ally.hp = 0
		battle._start_round()
		fixture._render()
		fixture._step_battle()
		var effect := fixture.find_child("EnemyDissolve_0",true,false)
		_expect(enemy.hp == 0,"延焼で敵のHPが0になる")
		_expect((effect != null) == not fast,
			"延焼で倒れた敵には通常速度だけ消滅演出を出す")
		var down := fixture.find_child("FormationCrest_ally_0",true,false) as Control
		_expect(down != null and is_equal_approx(down.modulate.a,0.32)
			and fixture.find_child("FormationCrest_enemy_1",true,false) != null,
			"戦闘不能の味方と生存している敵の表示は維持する")
		if not fast:
			var redraw_after := Time.get_ticks_msec() + ceili(Main.ENEMY_DISSOLVE_SECONDS * 1000.0)
			await create_timer(Main.ENEMY_DISSOLVE_SECONDS + 0.09).timeout
			_expect(fixture.find_child("EnemyDissolve_0",true,false) == null,"再描画しなくても消滅を完了する")
			# 再描画はタイマーの進行時間ではなく単調時計で終了を判定する。
			while Time.get_ticks_msec() < redraw_after:
				await process_frame
		fixture._render()
		_expect(fixture.find_child("FormationCrest_enemy_0",true,false) == null,
			"敵の紋を盤面に薄く残さない")
	fixture.queue_free()
	await _frames()


# REQ-065-S01
func _check_battle_entry() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._start()
	fixture._prologue_open = false
	fixture._block_intro.clear()
	fixture.game.take_block_intro()
	fixture._render()
	await _frames()
	fixture._act(func(): return false)
	_expect(fixture.find_child("BattleEntryFade",true,false) == null,"交戦がなければ暗転しない")
	fixture._act(fixture.game.start_battle.bind(["scout"],false))
	var cover := fixture.find_child("BattleEntryFade",true,false) as ColorRect
	if _expect(cover != null and cover.mouse_filter == Control.MOUSE_FILTER_STOP
			and fixture.find_child("BattlePanel",true,false) == null,
			"戦闘へ切り替える前に探索を暗転して入力を遮る"):
		var battle := fixture.game.combat
		fixture._process(Main.BATTLE_ENTRY_DARK_AT)
		_expect(cover.color.a > 0.98 and fixture.find_child("BattlePanel",true,false) != null,
			"暗転中に戦闘画面へ切り替える")
		fixture._process(Main.BATTLE_ENTRY_SECONDS)
		_expect(battle.history.is_empty(),"暗転中は戦闘行動を実行しない")
		_expect(fixture.find_child("BattleEntryFade",true,false) == null,"暗転後は覆いを取り除く")
	fixture.queue_free()
	await _frames()

# REQ-023-S01, REQ-070-S03
func _check_battle_result_tap() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	fixture._metrics_enabled = false
	fixture.set_process(false)
	for touch in [true,false]:
		fixture._start()
		fixture._block_intro.clear()
		fixture.game.take_block_intro()
		fixture.game.start_battle(["scout"],false)
		fixture._render()
		var point := Vector2(330,280)
		_battle_result_pointer(fixture,point,true,touch)
		_battle_result_pointer(fixture,point,false,touch)
		_expect(fixture.game.combat != null and fixture.game.combat.result.is_empty(),"交戦中のタップでは戦闘を進めない")
		_battle_result_pointer(fixture,point,true,touch)
		fixture.game.combat.enemies[0].hp = 0
		fixture.game.combat.result = "win"
		fixture._render()
		_battle_result_pointer(fixture,point,false,touch)
		_expect(fixture.game.combat != null,"決着の前から押し続けた指では結果へ進まない")
		_battle_result_pointer(fixture,point,true,touch)
		var motion: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
		motion.position = point+Vector2(0,60)
		fixture._input(motion)
		_battle_result_pointer(fixture,point,false,touch)
		_expect(fixture.game.combat != null,"ドラッグは結果へ進むタップとして扱わない")
		if touch:
			_battle_result_pointer(fixture,point,true,true)
			_battle_result_pointer(fixture,point+Vector2(30,0),true,true,1)
			_battle_result_pointer(fixture,point+Vector2(30,0),false,true,1)
			_battle_result_pointer(fixture,point,false,true)
			_expect(fixture.game.combat != null,"2本指の操作は結果へ進むタップとして扱わない")
		_battle_result_pointer(fixture,point,true,touch)
		_battle_result_pointer(fixture,point,false,touch)
		_expect(fixture.game.combat == null and fixture.game.summary.get("result","") == "win",
			"決着後のタップかクリックでタイマーを待たず戦闘結果へ進む")
	fixture.queue_free()
	await _frames()

func _battle_result_pointer(fixture: Main, point: Vector2, pressed: bool, touch: bool, index := 0) -> void:
	if touch:
		var event := InputEventScreenTouch.new()
		event.index = index
		event.position = point
		event.pressed = pressed
		fixture._input(event)
	else:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		fixture._input(event)


# REQ-053-S03
func _check_story_fade() -> void:
	var fixture := Scene.instantiate() as Main
	root.add_child(fixture)
	fixture._coach_enabled = false
	(fixture.find_child("StartNewGame",true,false) as Button).pressed.emit()
	var enter: Tween = fixture.get("_story_transition")
	var cover := fixture.find_child("StoryBlackout",true,false) as ColorRect
	if not _expect(cover != null and enter != null,"起動メニューを黒で覆ってからプロローグへ進む"):
		fixture.queue_free()
		return
	enter.pause()
	enter.custom_step(Main.STORY_FADE_OUT_SECONDS)
	_expect(cover.color == Color.BLACK and fixture.find_child("Prologue",true,false) == null,
		"起動メニューは切替直前まで残し、全面を真っ黒にする")
	enter.custom_step(Main.STORY_BLACK_HOLD_SECONDS+0.02)
	var next := fixture.find_child("PrologueContinue",true,false) as Button
	var appear: Tween = fixture.get("_story_transition")
	if _expect(next != null and appear != null and cover.color == Color.BLACK,
			"完全な暗転の裏でプロローグを用意する"):
		appear.pause()
		appear.custom_step(Main.STORY_FADE_IN_SECONDS*0.5)
		_expect(cover.color.a > 0.0 and cover.color.a < 1.0,"暗転からプロローグが徐々に現れる")
		appear.custom_step(Main.STORY_FADE_IN_SECONDS)
		next.pressed.emit()
		var leave: Tween = fixture.get("_story_transition")
		var blackout := fixture.find_child("StoryBlackout",true,false) as ColorRect
		leave.pause()
		next.pressed.emit()
		_expect(fixture.get("_story_transition") == leave,"確認を連打しても閉じる処理は一度だけ")
		leave.custom_step(Main.STORY_FADE_OUT_SECONDS)
		_expect(fixture.game == null and blackout.color == Color.BLACK,
			"探索や導入を見せずにプロローグを完全に暗転する")
		leave.custom_step(Main.STORY_BLACK_HOLD_SECONDS+0.02)
		_expect(fixture.game != null and fixture.find_child("BlockIntro",true,false) != null
			and blackout.color == Color.BLACK,"暗転を保ったままブロック導入へ切り替える")
	var intro := fixture.find_child("BlockIntro",true,false) as TextureRect
	if intro != null:
		fixture._story_transition.custom_step(Main.STORY_FADE_IN_SECONDS+0.02)
		var close := fixture.find_child("CloseBlockIntro",true,false) as Button
		close.pressed.emit()
		var dismiss := fixture._story_transition
		dismiss.pause()
		dismiss.custom_step(Main.STORY_FADE_OUT_SECONDS*0.5)
		close.pressed.emit()
		_expect(fixture.find_child("StoryBlackout",true,false) == null
			and intro.modulate.a > 0.0 and intro.modulate.a < 1.0
			and fixture._story_transition == dismiss,
			"最初の導入を閉じるときは暗転せず、メッセージだけを消す")
		dismiss.custom_step(3.0)
		_expect(fixture.find_child("BlockIntro",true,false) == null
			and fixture.find_child("StoryBlackout",true,false) == null,"暗転を挟まず探索へ戻る")
		fixture._block_intro = {"title":"次の区画","detail":"導入文"}
		fixture._render()
		var later := fixture.find_child("BlockIntro",true,false) as TextureRect
		var reveal := fixture._story_transition
		_expect(later != null and is_zero_approx(later.modulate.a)
			and fixture.find_child("StoryBlackout",true,false) == null,"以降の導入は暗転なしで開く")
		reveal.pause()
		reveal.custom_step(Main.STORY_FADE_IN_SECONDS*0.5)
		_expect(later.modulate.a > 0.0 and later.modulate.a < 1.0,
			"以降の導入のフェードに探索画面を巻き込まない")
	fixture.queue_free()
	await _frames()


# REQ-008-S06
func _check_node_arrival() -> void:
	var game := screen.game
	var previous := game.position
	var energy := game.maintenance
	var discovered := game.discovered.duplicate()
	var site := Vector2i(5,13)
	var approach := site + Vector2i.LEFT
	for step: Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
		if game.tile_at(site + step) == ".":
			approach = site + step
			break
	var chance: float = game.data.campaign.blocks[0].normal.chance
	game.data.campaign.blocks[0].normal.chance = 0.0
	game.position = approach
	game._reveal()
	screen._render()
	await _frames()
	var count := game.connected_facilities.size()
	screen._tile(site)
	await _frames()
	var effect := screen.find_child("NodeArrivalSonar",true,false) as Control
	_expect(game.position == site and game.owned_facilities.has(site) and game.connected_facilities.size() == count,
		"初回到達の確保は接続を伴わない")
	_expect(effect != null and effect.get_parent() == screen._screen and effect.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"初回到達だけ画面全体に入力を遮らない輪を表示する")
	if effect != null:
		effect.set_process(false)
		effect.call("_process", 0.48)
		await _frames()
		var rim := effect.get_child(0) as ColorRect
		var material := rim.material as ShaderMaterial
		var radii: Variant = material.get_shader_parameter("wave_radii")
		var powers: Variant = material.get_shader_parameter("wave_powers")
		_expect(radii is Vector2 and powers is Vector2 and radii.x > radii.y and radii.y > 0.0
			and powers.x > 0.0 and powers.y > 0.0,"先行する輪と遅れて広がる輪を同時に描く")
		var expected_origin := screen._map_area.global_position - screen._screen.global_position \
			+ screen._map_local(Vector2(site),float(screen._map_edge+Main.TILE_GAP)*screen._map_grid.scale.x)
		var origin: Vector2 = material.get_shader_parameter("origin")
		_expect(origin.distance_to(expected_origin) < 1.0 and effect.size.is_equal_approx(screen._screen.size),
			"広いレイヤーでも到達したマスに輪の中心を合わせる")
		var near_side := minf(minf(origin.x,effect.size.x-origin.x),minf(origin.y,effect.size.y-origin.y))
		effect.set("_elapsed",Sonar.SECONDS*0.75)
		effect.queue_redraw()
		await _frames()
		var outward_radii: Vector2 = material.get_shader_parameter("wave_radii")
		var outward_powers: Vector2 = material.get_shader_parameter("wave_powers")
		_expect(outward_radii.x > near_side and outward_radii.y > near_side and outward_powers.y > 0.01
			and outward_powers.x > 0.01 and outward_powers.x < powers.x,
			"二つの輪は透過しながら近い画面端を横切る")
		effect.set("_elapsed",Sonar.SECONDS*0.97)
		effect.queue_redraw()
		await _frames()
		var far_side := Vector2(maxf(origin.x,effect.size.x-origin.x),maxf(origin.y,effect.size.y-origin.y)).length()
		var final_radii: Vector2 = material.get_shader_parameter("wave_radii")
		var final_powers: Vector2 = material.get_shader_parameter("wave_powers")
		_expect(final_radii.y > far_side and final_powers.x < 0.015 and final_powers.y < 0.015,
			"最後には遠い角の外まで進みほぼ透明になる")
		if _expect(effect.has_method("_spark_sample"),"粒の明滅と移動は粒ごとに決まる"):
			var first: Vector4 = effect.call("_spark_sample",Vector2.ZERO,Vector3(50,0.8,0.15),0.0)
			var delayed: Vector4 = effect.call("_spark_sample",Vector2.ZERO,Vector3(50,0.8,0.15),1.0)
			var early: Vector4 = effect.call("_spark_sample",Vector2.ZERO,Vector3(50,0.8,0.5),0.0)
			var later: Vector4 = effect.call("_spark_sample",Vector2.ZERO,Vector3(50,0.8,0.5),1.0)
			_expect(first.z > delayed.z and early.z > 0.0 and later.z > 0.0
				and not is_equal_approx(early.w,later.w)
				and Vector2(first.x,first.y).distance_to(Vector2(early.x,early.y)) > 1.0,
				"粒は異なる時刻に光り、大きさと軌道も変化する")
		effect.set("_elapsed",0.0)
		effect.call("_process",1.86)
		await _frames()
		if _expect(is_instance_valid(effect),"輪は従来の終了時刻を過ぎても残る"):
			var tail_start: Vector2 = material.get_shader_parameter("wave_powers")
			effect.call("_process",0.35)
			await _frames()
			var tail_later: Vector2 = material.get_shader_parameter("wave_powers")
			_expect(tail_start.y > tail_later.y and tail_later.y > 0.01,
				"遅い輪も後半にかけて光が段階的に弱まる")
			effect.call("_process",Sonar.SECONDS)
		await _frames()
		_expect(not is_instance_valid(effect),"輪の演出後に描画を破棄する")
	screen._tile(approach)
	screen._tile(site)
	await _frames()
	_expect(game.position == site and screen.find_child("NodeArrivalSonar",true,false) == null,"再訪時は輪を表示しない")
	game.position = previous
	game.maintenance = energy
	game.discovered = discovered
	game.owned_facilities.erase(site)
	game.data.campaign.blocks[0].normal.chance = chance
	screen._render()
	await _frames()


# REQ-033-S03, REQ-033-S05, REQ-022-S08
func _check_node_arrival_coach() -> void:
	var original := screen.game
	var seen := screen._coach_seen.duplicate()
	var was_enabled := screen._coach_enabled
	var previous_language := TestLocale.language()
	TestLocale.apply("ja")
	screen._coach_seen = {"map":true,"compute":true,"capacity":true}
	screen._coach_enabled = true
	screen._start()
	await _frames()
	if screen.find_child("BlockIntro",true,false) != null:
		await _read_block_intro("居住ブロック")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"開始ノードには到達案内を出さない")
	var game := screen.game
	game.data.campaign.blocks[0].normal.chance = 0.0
	var site := Vector2i(-1,-1)
	for key: String in game.data.facilities:
		if game.data.facilities[key].recruit == "patch":
			site = Vector2i(int(key.get_slice(",",0)),int(key.get_slice(",",1)))
			break
	var approach := site + Vector2i.LEFT
	for step: Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
		if game.tile_at(site+step) == ".":
			approach = site+step
			break
	game.position = approach
	game._reveal()
	screen._render()
	await _frames()
	screen._tile(site)
	await _frames()
	var wave := screen.find_child("NodeArrivalSonar",true,false)
	_expect(wave != null and screen.find_child("CoachOverlay",true,false) == null
		and screen.find_child("RecruitmentPanel",true,false) == null,
		"最初の追加ノード到達時は輪を最初に表示する")
	if wave != null:
		wave.call("_process",Sonar.SECONDS)
	await _frames()
	var dismiss := screen.find_child("DismissRecruitment",true,false) as Button
	if _expect(dismiss != null and screen.find_child("CoachOverlay",true,false) == null,
		"到達演出後も加入通知を先に表示する"):
		dismiss.pressed.emit()
		await _frames()
	var overlay := screen.find_child("CoachOverlay",true,false) as Control
	var menu := screen.find_child("Facilities",true,false) as Button
	if _expect(overlay != null and menu != null and overlay.get_meta("screen","") == "node_arrival",
		"加入通知の後で最初の追加ノード案内を表示する"):
		var rect := menu.get_global_rect().grow(7.0)
		var panel := overlay.get_node("CoachCard") as Control
		var message := overlay.find_child("CoachText",true,false) as Label
		var done := overlay.find_child("CoachDone",true,false) as Button
		_expect(rect.is_equal_approx(overlay.call("highlight_rect")) and not rect.intersects(panel.get_global_rect())
			and message.text == "確保したノードでは、左のネットワークから接続できる\n接続済みの現地ノードを帰還先に設定できる"
			and message.get_line_count() == 2 and root.gui_get_focus_owner() == done,
			"初回到達は接続と帰還先だけを2行で案内する")
		await _capture("first-node-network-guide")
		done.pressed.emit()
		await _frames()
		var hint := menu.get_node("FocusHint") as Control
		_expect(menu.has_focus() and not hint.visible and menu.get_tooltip().is_empty(),
			"到達案内の後は操作位置だけを左メニューに戻し、操作名を残さない")
		var motion := InputEventMouseMotion.new()
		motion.position = menu.get_global_rect().get_center()
		motion.global_position = motion.position
		root.push_input(motion,true)
		await _frames()
		_expect(menu.get_tooltip() == "ノード管理","案内後にマウスで選び直すと操作名を確認できる")
		motion.position = Vector2(8,8)
		motion.global_position = motion.position
		root.push_input(motion,true)
		menu.release_focus()
		menu.grab_focus()
		await _frames()
		_expect(hint.visible,"案内後にキーボードで選び直すと操作名を確認できる")
		var save_path := "user://test-node-guide-%d.dat" % OS.get_process_id()
		var saved := TestSaveSlot.write(game,save_path,screen._coach_seen)
		var restored := TestSaveSlot.read(game.data,save_path) if saved == OK else {}
		_expect(restored.get("coach_seen",{}).get("node_arrival",false),
			"確認済みの到達案内をセーブから復元できる")
		DirAccess.remove_absolute(save_path)
		menu.pressed.emit()
		await _frames()
		var detail := screen.find_child("CoachOverlay",true,false) as Control
		var detail_text := detail.find_child("CoachText",true,false) as Label if detail != null else null
		_expect(detail != null and detail.get_meta("screen","") == "nodes" and detail_text != null
			and detail_text.text.ends_with("居住認証AI撃破後は接続済みノード間を「転送」できる"),
			"ノード管理の個別案内にも転送の解放条件を表示する")
		var detail_done := screen.find_child("CoachDone",true,false) as Button
		if detail_done != null:
			detail_done.pressed.emit()
			await _frames()
		screen._close_facilities()
		await _frames()
	screen._tile(approach)
	screen._tile(site)
	await _frames()
	_expect(game.position == site and screen.find_child("CoachOverlay",true,false) == null,
		"ノードに再訪しても案内を表示しない")
	var second := Vector2i(5,13)
	var second_approach := second + Vector2i.LEFT
	for step: Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
		if game.tile_at(second+step) == ".":
			second_approach = second+step
			break
	game.position = second_approach
	game._reveal()
	screen._render()
	await _frames()
	screen._tile(second)
	await _frames()
	var second_wave := screen.find_child("NodeArrivalSonar",true,false)
	if second_wave != null:
		second_wave.call("_process",Sonar.SECONDS)
		await _frames()
	_expect(game.owned_facilities.has(second) and screen.find_child("CoachOverlay",true,false) == null,
		"別のノードを確保しても到達案内は繰り返さない")
	screen._coach_seen = {"map":true,"compute":true,"capacity":true}
	screen._start()
	await _frames()
	if screen.find_child("BlockIntro",true,false) != null:
		await _read_block_intro("居住ブロック")
	var short_trip := screen.game
	short_trip.data.campaign.blocks[0].normal.chance = 0.0
	short_trip.position = second_approach
	short_trip._reveal()
	short_trip.maintenance = short_trip.move_cost()
	screen._render()
	await _frames()
	screen._tile(second)
	await _frames()
	var returned := screen.find_child("DismissReturn",true,false) as Button
	if _expect(returned != null and short_trip.owned_facilities.has(second)
		and short_trip.position == short_trip.registered_base and screen.find_child("CoachOverlay",true,false) == null,
		"新規確保と自動帰還が同時なら帰還通知を優先する"):
		returned.pressed.emit()
		await _frames()
		var return_coach := screen.find_child("CoachOverlay",true,false) as Control
		_expect(return_coach != null and return_coach.get_meta("screen","") == "node_arrival",
			"帰還通知の後でも確保とネットワークの案内を出す")
	screen._coach_seen = seen
	screen._coach_enabled = was_enabled
	TestLocale.apply(previous_language)
	screen._start(original)
	await _frames()


func _check_recruit_coach_order() -> void:
	var game := screen.game
	var previous := game.position
	var patch := Vector2i(-1,-1)
	for key: String in game.data.facilities:
		if game.data.facilities[key].recruit == "patch":
			patch = Vector2i(int(key.get_slice(",",0)),int(key.get_slice(",",1)))
			break
	game.developer.warp = true
	game.developer.reveal_map = true
	var moved := game.developer_warp(patch)
	game.developer.warp = false
	game.developer.reveal_map = false
	if not _expect(moved,"実マップのTRIAGE加入ノードに移動する"):
		return
	screen._coach_enabled = true
	screen._render()
	await _frames()
	var open := screen.find_child("OpenJoinedLoadout",true,false) as Button
	if not _expect(open != null,"TRIAGE加入通知から編成管理へ進める"):
		return
	open.pressed.emit()
	await _frames()
	var overlay := screen.find_child("CoachOverlay",true,false) as Control
	var toggle := screen.find_child("Active_patch",true,false) as CheckButton
	var done := screen.find_child("CoachDone",true,false) as Button
	if _expect(overlay != null and overlay.get_meta("screen") == "loadout" and toggle != null
			and overlay.call("highlight_rect").is_equal_approx(toggle.get_global_rect().grow(7.0))
			and _text_present("左のスイッチをオンにすると新ユニットが稼働する"),
			"加入直後はタクティカルより先にTRIAGEの稼働トグルを案内する"):
		_expect(not toggle.button_pressed and root.gui_get_focus_owner() == done,"稼働を変えずOKにフォーカスする")
		await _capture("recruit-activation-guide")
	if done != null:
		done.pressed.emit()
		await _frames()
	overlay = screen.find_child("CoachOverlay",true,false) as Control
	done = screen.find_child("CoachDone",true,false) as Button
	_expect(overlay != null and overlay.get_meta("screen") == "tactical","稼働の案内を確認した後にタクティカルを案内する")
	if done != null:
		done.pressed.emit()
		await _frames()
	_expect(not game.active.has("patch") and screen._member == "patch","案内を終えてもTRIAGEは待機中で選択を保つ")
	screen._close_editor()
	screen._open_editor()
	await _frames()
	_expect(screen.find_child("CoachOverlay",true,false) == null,"再表示では確認済みの編成案内を出さない")
	(screen.find_child("LinesTab",true,false) as Button).pressed.emit()
	await _frames()
	_expect(screen.find_child("CoachOverlay",true,false) == null,"再表示では確認済みのタクティカル案内を出さない")
	screen._close_editor()
	game.position = previous
	screen._render()
	await _frames()

# REQ-053-S02
func _check_map_coach_rebuild() -> void:
	screen._coach_enabled = true
	if screen.find_child("CoachOverlay",true,false) == null:
		screen._show_coach()
	await _frames()
	var overlay := screen.find_child("CoachOverlay",true,false) as Control
	if not _expect(overlay != null,"最初のマス案内を開く"):
		screen._coach_enabled = false
		return
	var old := screen._map_grid.get_node("Tile_1_1").get_instance_id()
	screen._map_origin = Vector2i(-12,-12)
	screen._fill_campaign_map()
	await _frames()
	var current := screen._map_grid.get_node("Tile_1_1") as Button
	var adjacent := screen._map_grid.get_node("Tile_2_1") as Button
	var raw := current.get_global_rect().merge(adjacent.get_global_rect()).grow(7.0)
	var expected := raw.intersection(overlay.get_global_rect())
	var actual: Rect2 = overlay.call("highlight_rect")
	var card := overlay.get_node("CoachCard") as Control
	_expect(current.get_instance_id() != old and actual.is_equal_approx(expected) and not actual.intersects(card.get_global_rect()),
		"マスの作り直し後に現在地と隣のマスへ注目枠が追従する")
	await _capture("map-coach")
	screen._coach_enabled = false
	screen._finish_coach()
	await _frames()


func _open_developer_from_gauge(touch := false) -> void:
	var gauge := screen.find_child("CapacityGauge",true,false) as Control
	var press: InputEvent
	if touch:
		press = InputEventScreenTouch.new()
	else:
		press = InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
	press.position = gauge.get_global_rect().get_center()
	press.pressed = true
	root.push_input(press,true)
	screen._update_developer_hold(Main.DEVELOPER_HOLD_SECONDS)
	press.pressed = false
	root.push_input(press,true)
	await _frames()

# REQ-054-S01, REQ-054-S02
func _check_developer_controls() -> void:
	var gauge := screen.find_child("CapacityGauge",true,false) as Control
	if not _expect(gauge != null and screen.find_child("DeveloperTools",true,false) == null,"総容量グラフを表示し管理者アイコンは置かない"):
		return
	var point := gauge.get_global_rect().get_center()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.pressed = true
	root.push_input(mouse,true)
	screen._update_developer_hold(Main.DEVELOPER_HOLD_SECONDS*0.5)
	mouse.pressed = false
	root.push_input(mouse,true)
	screen._update_developer_hold(Main.DEVELOPER_HOLD_SECONDS)
	_expect(not screen._developer_open,"短いクリックでは開かない")
	var finger := InputEventScreenTouch.new()
	finger.position = point
	finger.pressed = true
	root.push_input(finger,true)
	var drag := InputEventScreenDrag.new()
	drag.position = point+Vector2(20,0)
	root.push_input(drag,true)
	screen._update_developer_hold(Main.DEVELOPER_HOLD_SECONDS)
	_expect(not screen._developer_open,"指を動かすと長押しを取り消す")
	finger.pressed = false
	root.push_input(finger,true)
	await _open_developer_from_gauge(true)
	var keys := ["reveal_map","warp","skip_battle","free_energy","protect_reserves","show_collections"]
	for key in keys:
		var toggle := screen.find_child("DeveloperToggle_" + key,true,false) as CheckButton
		_expect(toggle != null and not toggle.button_pressed,"個別トグルはすべて初期オフ: " + key)
	var reveal := screen.find_child("DeveloperToggle_reveal_map",true,false) as CheckButton
	var close := screen.find_child("CloseDeveloperTools",true,false) as Button
	if not _expect(reveal != null and close != null,"開発者モードを開閉できる"):
		return
	_check_developer_toggle_proportions(reveal)
	reveal.button_pressed = true
	await _capture("developer-tools")
	close.pressed.emit()
	await _frames()
	_expect(screen.find_child("OpenOverview",true,false) == null and screen.find_child("OverviewPanel",true,false) == null,
		"未踏表示を有効にしても専用の全体図は出さない")
	_expect(screen.game.map_visible(Vector2i(30,20)) and not screen.game.discovered.has(Vector2i(30,20)),
		"通常の探索地図で未踏を一時表示し、探索済みにはしない")
	await _open_developer_from_gauge()
	reveal = screen.find_child("DeveloperToggle_reveal_map",true,false) as CheckButton
	_expect(reveal.button_pressed,"開き直してもプレイ中の設定を保つ")
	var warp := screen.find_child("DeveloperToggle_warp",true,false) as CheckButton
	_expect(not warp.button_pressed,"全体表示と任意移動は独立している")
	warp.button_pressed = true
	(screen.find_child("CloseDeveloperTools",true,false) as Button).pressed.emit()
	await _frames()
	var home := screen.game.position
	var destination := home+Vector2i(0,2)
	var energy := screen.game.maintenance
	var target := screen.find_child("Tile_%d_%d" % [destination.x,destination.y],true,false) as Button
	_expect(screen.find_child("OpenOverview",true,false) == null,"任意移動を有効にしても全体図ボタンは出さない")
	if _expect(target != null and not target.disabled,"通常の地図で離れたマスを指定できる"):
		target.pressed.emit()
		await _frames()
		_expect(screen.game.position == destination and screen.game.maintenance == energy,
			"通常の地図から任意移動してもエネルギーは使わない")
	screen.game.developer.reveal_map = false
	screen.game.developer.warp = false
	screen.game.position = home
	screen._render()
	await _frames()


# REQ-054-S01
func _check_developer_toggle_proportions(toggle: CheckButton) -> void:
	var previous := screen._screen.size
	screen._screen.size = Vector2(1200,800)
	var landscape := toggle.get_theme_icon("unchecked").get_size()
	var landscape_font := toggle.get_theme_font_size("font_size")
	screen._screen.size = Vector2(1200,2200)
	var portrait := toggle.get_theme_icon("unchecked").get_size()
	var portrait_font := toggle.get_theme_font_size("font_size")
	_expect(portrait.y > landscape.y and absf(portrait.y/portrait_font-landscape.y/landscape_font) < 0.1
		and toggle.get_theme_icon("checked").get_size() == portrait,
		"縦画面では文字に合わせてトグルのオンとオフを同じ比率で拡大する")
	screen._screen.size = Vector2(1200,800)
	_expect(toggle.get_theme_icon("unchecked").get_size() == landscape,"横画面に戻しても元のトグル寸法を維持する")
	screen._screen.size = previous


# REQ-055-S01, REQ-055-S02
func _check_map_pan_and_zoom() -> void:
	var game := screen.game
	var area := screen.find_child("MapArea",true,false) as Control
	var start := area.get_global_rect().get_center()
	var center_before := (screen.find_child("Tile_1_1",true,false) as Button).get_global_rect().get_center()
	var unchanged := [game.position,game.maintenance,game.cycles,game.discovered.duplicate()]
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = start
	root.push_input(down,true)
	var delta := Vector2(-112,-80)
	var motion := InputEventMouseMotion.new()
	motion.position = start+delta
	motion.relative = delta
	root.push_input(motion,true)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	up.position = motion.position
	root.push_input(up,true)
	await _frames()
	var current := screen.find_child("Tile_1_1",true,false) as Button
	if not _expect(current != null and current.get_global_rect().get_center().distance_to(center_before+delta) < 1.6,
		"マウスドラッグで地図だけを連続に動かす"):
		return
	_expect(unchanged == [game.position,game.maintenance,game.cycles,game.discovered],"ドラッグで移動や調査をしない")
	var recenter := screen.find_child("MapRecenter",true,false) as Button
	if not _expect(recenter != null and recenter.visible,"地図をずらしたときに現在地へ戻せる"):
		return
	recenter.pressed.emit()
	_check_center(game.position)
	var finger := InputEventScreenTouch.new()
	finger.index = 0
	finger.position = start
	finger.pressed = true
	root.push_input(finger,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = start+delta
	drag.relative = delta
	root.push_input(drag,true)
	finger = finger.duplicate() as InputEventScreenTouch
	finger.position = drag.position
	finger.pressed = false
	root.push_input(finger,true)
	await _frames()
	current = screen.find_child("Tile_1_1",true,false) as Button
	_expect(recenter.visible and current.get_global_rect().get_center().distance_to(center_before+delta) < 1.6
		and unchanged == [game.position,game.maintenance,game.cycles,game.discovered],"1本指ドラッグも地図だけを動かす")
	var detent_waited := false
	for i in 18:
		screen._zoom_map(0.8)
		if not detent_waited and screen._map_zoom <= screen.MAP_COMPACT_DETENT:
			detent_waited = true
			# Wait on the same monotonic clock as the zoom detent.
			while Time.get_ticks_msec() <= screen._map_compact_pause_until:
				await process_frame
	var compact := screen.find_child("CompactMap",true,false) as TextureRect
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	_expect(is_equal_approx(grid.scale.x,screen.MAP_ZOOM_MIN) and compact != null and compact.visible and compact.texture != null and not grid.visible,
		"低倍率でも地図全体を軽量に描画する")
	var zoom := grid.scale.x
	recenter.pressed.emit()
	_expect(is_equal_approx(grid.scale.x,zoom),"現在地へ戻しても倍率を変えない")
	for i in 18:
		screen._zoom_map(1.25)
	screen._map_zoom = 1.0
	screen._place_map()
	await _frames()
	_check_center(game.position)

# REQ-022-S09
func _check_max_zoom_compact() -> void:
	var original := screen._map_zoom
	screen._map_zoom = (1.0+screen.MAP_ZOOM_MIN)*0.5
	screen._place_map()
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	var compact := screen.find_child("CompactMap",true,false) as TextureRect
	_expect(grid.visible and not compact.visible,"中間の広域倍率では記号を使う")
	screen._map_zoom = screen.MAP_ZOOM_MIN+0.01
	screen._place_map()
	_expect(grid.visible and not compact.visible,"最大広域の直前まで記号を使う")
	await _capture("map-before-widest")
	screen._map_zoom = screen.MAP_ZOOM_MIN
	screen._place_map()
	_expect(compact.visible and not grid.visible,"最大広域でだけ簡易表示に切り替える")
	await _capture("map-at-widest")
	screen._zoom_map(1.04)
	_expect(grid.visible and not compact.visible,"最大広域から1回拡大すると記号が戻る")
	screen._zoom_map(0.94)
	_expect(compact.visible and not grid.visible,"停止位置より下で再度縮小しても最大広域へ進む")
	screen._map_zoom = original
	screen._place_map()
	await _frames()

# REQ-056-S02
func _check_freight_advice() -> void:
	var game := screen.game
	_expect(screen.find_child("FreightPassage",true,false) == null,"対象外では搬送路の案内を出さない")
	var home := game.registered_base
	var departure := Vector2i(40,35)
	game.position = departure
	game.owned_facilities[game.position] = true
	game.connected_facilities[game.position] = true
	game.register_base()
	screen._render()
	await _frames()
	var advice := screen.find_child("FreightPassage",true,false) as Label
	if _expect(advice != null,"出発前の探索画面に片道目安を出す"):
		_expect(advice.text.contains("西向搬送ノード") and advice.text.contains("片道") and advice.text.contains(str(game.freight_passage_cost())),
			"到着先と片道の移動費を案内する")
	await _capture("freight-field")
	screen._open_resources()
	await _frames()
	_expect(screen.find_child("FreightPassageBudget",true,false) != null and _text_present("帰還して補充"),"リソース管理でも目安と補給手順を確認できる")
	await _capture("freight-resources")
	screen._close_resources()
	game.registered_base = home
	game.connected_facilities.erase(departure)
	game.owned_facilities.erase(departure)
	await _frames()

# REQ-057-S03
func _check_field_log_ui() -> void:
	var game := screen.game
	var logs: Dictionary = game.data.campaign.get("field_logs",{})
	if not _expect(not logs.is_empty(),"探索ログの表示を検証できる"):
		return
	var key: String = logs.keys()[0]
	var xy := key.split(",")
	var point := Vector2i(int(xy[0]),int(xy[1]))
	var before := game.position
	var chance: float = game.data.campaign.blocks[0].normal.chance
	game.data.campaign.blocks[0].normal.chance = 0.0
	var prior_discovery := game.discovered.duplicate()
	game.position = point+Vector2i.RIGHT
	game.discovered.erase(point)
	screen._render()
	await _frames()
	var cell_name := "Tile_%d_%d" % [point.x,point.y]
	var cell := screen.find_child(cell_name,true,false) as Button
	_expect(cell != null and cell.accessibility_name.begins_with("未踏"),"発見前はログの図柄を出さない")
	game.discovered[point] = true
	screen._render()
	await _frames()
	cell = screen.find_child(cell_name,true,false) as Button
	var legend := screen.find_child("Legend_field_log",true,false) as Control
	var map_symbol := cell.get_node_or_null("Symbol") as Control if cell != null else null
	var legend_symbol := legend.get_child(0).get_node_or_null("Symbol") as Control if legend != null else null
	_expect(cell != null and cell.accessibility_name.begins_with("探索ログ") and cell.text.is_empty()
		and map_symbol != null and legend_symbol != null and map_symbol.size.x == 22 and legend_symbol.size.x == 21,
		"探索ログは地図と凡例に共通の、つぶれない正方形の図柄を表示する")
	await _capture("field-log-map")
	if cell != null:
		cell.pressed.emit()
		await _frames()
	if _expect(game.position == point and not game.story_notice.is_empty()
			and screen.find_child("ReadFieldLog",true,false) == null,"最初の移動だけでログが開く"):
		var gain := "+%d" % int(game.data.campaign.field_log_capacity)
		_expect(_text_present(logs[key].title) and _text_present(logs[key].body) and _text_present("総容量  "+gain),
			"探索ログの題名、本文、総容量の増加を表示する")
		var layer := screen.find_child("CampaignNotice",true,false) as TextureRect
		var close := screen.find_child("CloseCampaignNotice",true,false) as Button
		_expect(layer != null and layer.texture is GradientTexture2D and close != null and close.flat,
			"探索ログは通常ダイアログではなく物語の暗幕と枠なしのOKを使う")
		await _capture("field-log-message")
		(screen.find_child("CloseCampaignNotice",true,false) as Button).pressed.emit()
		await _frames()
		_expect(screen.find_child("ReadFieldLog",true,false) == null,"読了したログには読むボタンが残らない")
		game.position = point+Vector2i.RIGHT
		screen._render()
		await _frames()
		cell = screen.find_child(cell_name,true,false) as Button
		_expect(cell != null and cell.get_node_or_null("Symbol") == null,"読了したログの図柄は消える")
	game.position = before
	game.data.campaign.blocks[0].normal.chance = chance
	game.discovered = prior_discovery
	screen._render()
	await _frames()

# REQ-050-S05
func _check_admin_key_marker() -> void:
	var game := screen.game
	var legend := screen.find_child("Legend_admin_key",true,false) as Control
	_expect(legend != null and legend.get_child(0).get_node_or_null("Symbol") is Control
		and legend.get_child(1).text == "管理者キー","地図の凡例に鍵の図柄と管理者キーを表示する")
	var point := Vector2i(15,0)
	var before := game.position
	var discovery := game.discovered.duplicate()
	game.position = point+Vector2i.DOWN
	game.discovered.erase(point)
	screen._render()
	await _frames()
	var cell := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(cell != null and cell.get_node_or_null("Symbol") == null,"未踏の入口には鍵を出さない")
	game.discovered[point] = true
	screen._render()
	await _frames()
	cell = screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(cell != null and cell.accessibility_name == "管理者キーが必要" and cell.get_node_or_null("Symbol") is Control
		and cell.text.is_empty(),"未開通の管理者入口は×ではなく鍵の図柄を表示する")
	await _capture("admin-key-map")
	var zoom := screen._map_zoom
	screen._map_zoom = 0.25
	screen._place_map()
	await _frames()
	var compact := screen.find_child("CompactMap",true,false) as TextureRect
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	_expect(compact != null and compact.visible and not grid.visible and compact.draw.get_connections().is_empty(),
		"縮小時に鍵の別描画を残さない")
	if compact != null and compact.texture != null:
		var pixels := compact.texture.get_image()
		_expect(pixels.get_pixelv(point-screen._map_bounds().position).is_equal_approx(Color("#b09871")),
			"鍵が必要なマスは縮小時に同じマス内の色だけで区別する")
	await _capture("admin-key-compact")
	screen._map_zoom = zoom
	screen._place_map()
	await _frames()
	cell = screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(cell != null and cell.get_node_or_null("Symbol") is Control,"拡大し直すと鍵の図柄が戻る")
	var stage := game.campaign_stage
	game.campaign_stage = 4
	screen._render()
	await _frames()
	cell = screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(cell != null and cell.accessibility_name.begins_with("管理者ゲート / 開通済み") and cell.get_node_or_null("Symbol") == null,
		"鍵を得たあとの入口に鍵マークを残さない")
	var portal: Dictionary = game.data.campaign.exterior.filter(func(row): return bool(row.get("transfer",false)))[0]
	var entry := Vector2i(int(portal.door[0]),int(portal.door[1]))
	var arrival := Vector2i(int(portal.route[0][0]),int(portal.route[0][1]))
	for direction: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		if game.tile_at(entry+direction) != "#":
			game.position = entry+direction
			break
	game.discovered[entry] = true
	screen._render()
	await _frames()
	var entrance_cell := screen.find_child("Tile_%d_%d" % [entry.x,entry.y],true,false) as Button
	if _expect(entrance_cell != null and not entrance_cell.disabled,"開通済みの内部入口を選べる"):
		entrance_cell.pressed.emit()
		await _frames()
		var back := screen.find_child("AdminTransfer",true,false) as Button
		if _expect(game.position == arrival and back != null and back.text == "本編へ戻る","隠し区画の着地点で帰りの操作を表示する"):
			back.pressed.emit()
			await _frames()
			_expect(game.position == entry,"帰りの操作で元の入口へ戻る")
	game.campaign_stage = stage
	game.position = before
	game.discovered = discovery
	screen._render()
	await _frames()


# REQ-058-S01
func _check_collection_menu() -> void:
	var game := screen.game
	var previous := game.position
	game.position = Vector2i(2,1)
	var position := game.position
	var power := game.maintenance
	var menu := screen.find_child("CollectionTools",true,false) as Control
	var line := screen.find_child("CollectionDivider",true,false) as Control
	var manual := screen.find_child("DemoManual",true,false) as Button
	if not _expect(menu != null and line != null and manual != null,"収集メニューと区切りを表示する"):
		return
	_expect(is_equal_approx(line.size.x,menu.size.x*0.7)
		and line.get_global_rect().end.y <= menu.global_position.y
		and menu.get_global_rect().end.y <= manual.global_position.y,"区切りは70%で収集とマニュアルを上下に並べる")
	for category in ["modules","protocols","triggers","logs","units"]:
		var entry := screen.find_child("CollectionTool_" + category,true,false) as Button
		if not _expect(entry != null and not entry.disabled and entry.icon != null,"対応する収集アイコンに到達できる"):
			continue
		var expected_title: String = {"modules":"モジュール","protocols":"プロトコル","triggers":"トリガー","logs":"探索ログ","units":"ユニット"}[category]
		var expected_hint := expected_title + "一覧"
		var focus_hint := entry.get_node("FocusHint").get_child(0) as Label
		_expect(entry.get_tooltip() == expected_hint and entry.accessibility_name == expected_hint
			and focus_hint.text == expected_hint,"収集アイコンのヒントに一覧名を表示する")
		entry.pressed.emit()
		await _frames()
		var title := screen.find_child("CollectionTitle",true,false) as Label
		var close := screen.find_child("CloseCollection",true,false) as Button
		_expect(title != null and title.text == expected_title and close != null
			and not screen._map_area.can_process(),"アイコンで該当一覧を表示して探索操作を止める")
		if category == "modules":
			var classifications := screen.find_child("CollectionClassification",true,false) as PanelContainer
			var comparison := screen.find_child("ModuleComparisonPane",true,false) as PanelContainer
			_expect(classifications != null and comparison != null and classifications.size.x >= 160
				and comparison.size.x > 510 and comparison.global_position.x > classifications.global_position.x
				and screen.find_child("CollectionDetail",true,false) == null,
				"分類と比較部分の2ペインにし、比較側に列の幅を取る")
		else:
			var list := screen.find_child("CollectionList",true,false) as PanelContainer
			var secondary := "CollectionClassification" if category in ["protocols","triggers"] else "CollectionDetail"
			var detail := screen.find_child(secondary,true,false) as PanelContainer
			_expect(list != null and detail != null and list.size.x > 220 and detail.size.x > 220,
				"一覧と内容の両方に文言が読める幅を確保する")
		if category == "triggers":
			var missing := screen.find_child("CollectionItem_ally_hp_cross_below",true,false) as PanelContainer
			_expect(missing != null and not missing.get_meta("collected"),"まだ使っていないトリガーは未収集")
		if close != null:
			close.pressed.emit()
		await _frames()
	_expect(not game.connected_facilities.has(position) and game.position == position and game.maintenance == power,
		"ノード外でも一覧の往復は位置とエネルギーを変えない")
	game.position = previous
	screen._render()
	await _frames()

# REQ-058-S02
func _check_collection_history() -> void:
	var game := screen.game
	var old_lines: Array = game.protocols["sift"].duplicate(true)
	var item := game.grant("force")
	if not _expect(item > 0 and game.discard_reserve(item),"収集済みの予備品を破棄する"):
		return
	_expect(game.set_line("sift",0,"self","guard") and game.remove_line("sift",0),"設定した行動を外す")
	game.protocols["sift"] = old_lines
	var memory := game.grant("actions","sift")
	var configured := game.set_trigger("sift",0,"ally_hp_cross_below","heal")
	_expect(memory > 0 and configured and game.remove_trigger("sift",0),"設定したトリガーを外す")
	game.inventory = game.inventory.filter(func(value): return value.id != memory)
	for category in ["modules","protocols","triggers","logs"]:
		var entry := screen.find_child("CollectionTool_" + category,true,false) as Button
		if not _expect(entry != null,"取得履歴の一覧を開ける"):
			return
		entry.pressed.emit()
		await _frames()
		match category:
			"modules":
				var started := screen.find_child("CollectionItem_cutter",true,false) as VBoxContainer
				var missing := screen.find_child("CollectionItem_blade_2",true,false) as VBoxContainer
				_expect(started != null and started.get_meta("collected") and missing != null
					and not missing.get_meta("collected") and missing.find_child("CatalogAttack",true,false) == null,
					"取得済みは初期値を見られ、未取得は名前だけを表示する")
			"protocols":
				await _check_condition_catalog()
			"triggers":
				var trigger := screen.find_child("CollectionItem_ally_hp_cross_below",true,false) as PanelContainer
				var category_button := screen.find_child("ConditionCategory_ally_hp",true,false) as Button
				_expect(trigger != null and trigger.get_meta("collected") and category_button != null
					and trigger.get_child(0).text == "%d%% 未満になった瞬間" % int(game.data.trigger_hp_percent),
					"外したトリガーの条件を残し、回復などの行動は並べない")
			"logs":
				var first := screen.find_child("CollectionItem_0",true,false) as Button
				var unread := screen.find_child("CollectionItem_1",true,false) as Button
				if _expect(first != null and not first.disabled and unread != null and unread.disabled
						and unread.text.begins_with("未取得"),"読了したログだけ題名を出して選べる"):
					var capacity := game.total_capacity()
					first.pressed.emit()
					await _frames()
					var logs: Dictionary = game.data.campaign.field_logs
					_expect(_text_present(logs[logs.keys()[0]].body) and game.total_capacity() == capacity,"ログ本文は再表示しても容量を増やさない")
					await _capture("collection-logs")
		var close := screen.find_child("CloseCollection",true,false) as Button
		if close != null:
			close.pressed.emit()
		await _frames()


# REQ-058-S08
func _check_module_prefix_alignment() -> void:
	var language := TestLocale.language()
	TestLocale.apply("ja")
	var start: Dictionary = screen.game.module_instance(1)
	_expect(screen._aligned_module_instance(start) == "絶断刀"
		and screen._aligned_battle_module_action({"action":"gear:1"}) == "絶断刀　で攻撃",
		"編成と戦闘から個体番号を除き、行動の開始位置を保つ")
	var three := ModuleWords.align_module_name("吸震層 - 紫紋 -","吸震層 - 紫紋 -")
	var four := ModuleWords.align_module_name("対貫装甲 - 残華 -","対貫装甲 - 残華 -")
	_expect(three.find("-") == four.find("-") and four == "対貫装甲 - 残華 -",
		"3字名と4字名の系列を同じ位置から始める")
	TestLocale.apply("en")
	_expect(ModuleWords.align_module_name("Shimon Shockplate","吸震層 - 紫紋 -") == "Shimon Shockplate",
		"英語には和文用の余白を加えない")
	TestLocale.apply(language)


# REQ-095-S01
func _check_tactical_weapon_profiles() -> void:
	var current := screen.game
	var previous := TestLocale.language()
	var coach := screen._coach_enabled
	var tab := screen._tab
	var fixture := Session.new(current.data,171)
	var spare := fixture.grant("cutter","sift")
	var sword := fixture.module_instance(spare)
	sword.fusion_count = 1
	sword.fusion_effect = "burn"
	screen.game = fixture
	screen._coach_enabled = false
	screen._member = "sift"
	screen._editor = true
	screen._tab = "lines"
	for lang in ["ja","en"]:
		TestLocale.apply(lang)
		screen._render()
		await _frames()
		var open := screen.find_child("Action_0",true,false) as Button
		if not _expect(open != null,"タクティカルから行動候補を開ける"):
			break
		open.pressed.emit()
		await _frames()
		var picker := screen.find_child("ProtocolPicker",true,false)
		var selected: Button
		var original: Button
		var guard: Button
		if picker != null:
			for choice in picker.find_children("PickerChoice_*","Button",true,false):
				var key := String(choice.get_meta("picker_value",""))
				if key == "gear:" + str(spare):
					selected = choice
				elif key == "gear:1":
					original = choice
				elif key == "guard":
					guard = choice
		var profile := selected.get_node_or_null("WeaponChoiceCopy/WeaponChoiceProfile") as Label if selected != null else null
		var plain := original.get_node_or_null("WeaponChoiceCopy/WeaponChoiceProfile") as Label if original != null else null
		var title := selected.get_node_or_null("WeaponChoiceCopy/WeaponChoiceName") as Label if selected != null else null
		_expect(profile != null and title != null and title.get_global_rect().end.x < profile.global_position.x
			and is_equal_approx(title.get_global_rect().get_center().y,profile.get_global_rect().get_center().y)
			and plain != null and is_equal_approx(plain.get_global_rect().end.x,profile.get_global_rect().end.x)
			and profile.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
			"武器名と同じ行に概要を置き、右端を揃える: "+lang)
		_expect(profile != null and profile.text == ("切断 · 延焼" if lang == "ja" else "Cut · Burn")
			and profile.get_theme_color("font_color") == screen.MUTED
			and plain != null and plain.text == ("切断 · なし" if lang == "ja" else "Cut · None")
			and guard != null and guard.get_node_or_null("WeaponChoiceCopy") == null,
			"武器だけに灰色の属性と実際の追加効果を出す: "+lang)
		if selected != null:
			selected.pressed.emit()
			await _frames()
			_expect(fixture.protocols.sift[0].action == "gear:" + str(spare),
				"補足のある行を選ぶと既存のプロトコルに反映する")
		else:
			screen._close_protocol_picker(false)
	TestLocale.apply(previous)
	screen.game = current
	screen._coach_enabled = coach
	screen._tab = tab
	screen._editor = false
	screen._render()
	await _frames()

# REQ-002-S05
func _check_module_node_guide() -> void:
	var current := screen.game
	var previous := TestLocale.language()
	var coach := screen._coach_enabled
	var fixture := Session.new(current.data,171)
	var spare := fixture.grant(fixture.module_instance(1).key)
	screen.game = fixture
	screen._coach_enabled = false
	screen._member = "sift"
	screen._parts_family = str(fixture.data.items[fixture.module_instance(1).key].catalog_family)
	screen._tab = "parts"
	screen._editor = true
	fixture.position = fixture.registered_base + Vector2i.RIGHT
	for lang in ["ja","en"]:
		TestLocale.apply(lang)
		screen._render()
		await _frames()
		var signature := TestSaveSlot.signature(fixture)
		for test in [["Remove_1","切断","Disconnect"],["Equip_%d" % spare,"接続","Connect"]]:
			var button := screen.find_child(test[0],true,false) as Button
			if not _expect(button != null and button.disabled and button.text == (test[1] if lang == "ja" else test[2]),
					"ノード外で灰色の接続・切断を表示する: %s %s" % [lang,test[0]]):
				continue
			var guide_button := button.get_node_or_null("PartNodeHelp") as Button
			if not _expect(guide_button != null and not guide_button.disabled,"無効操作の上で案内だけを選べる"):
				continue
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.position = guide_button.get_global_rect().get_center()
			tap.global_position = tap.position
			tap.pressed = true
			root.push_input(tap,true)
			tap = tap.duplicate()
			tap.pressed = false
			root.push_input(tap,true)
			await _frames()
			var panel := screen.find_child("PartNodeGuidePanel",true,false) as Control
			if _expect(panel != null and TestSaveSlot.signature(fixture) == signature,"案内を開いても装備と所持品は変わらない"):
				var label := panel.find_child("PartNodeGuideText",true,false) as Label
				_expect(label != null and label.text.contains("接続済みのノード上" if lang == "ja" else "stand on a connected node"),
					"接続済みノードの現地が必要だと案内する")
				await _capture("module-node-guide-"+lang)
				var escape := InputEventKey.new()
				escape.pressed = true
				escape.keycode = KEY_ESCAPE
				root.push_input(escape,true)
				await _frames()
				_expect(screen.find_child("PartNodeGuidePanel",true,false) == null and screen._editor
					and root.gui_get_focus_owner() == guide_button,"案内を閉じて同じ行に戻る")
	fixture.position = fixture.registered_base
	screen._render()
	await _frames()
	var available := screen.find_child("Equip_%d" % spare,true,false) as Button
	_expect(available != null and not available.disabled and available.get_node_or_null("PartNodeHelp") == null,
		"接続済みノードでは説明を挟まず接続できる")
	TestLocale.apply(previous)
	screen.game = current
	screen._coach_enabled = coach
	screen._editor = false
	screen._render()
	await _frames()

# REQ-058-S03
func _check_module_catalog() -> void:
	var game := screen.game
	var weapon := game.module_instance(1)
	weapon["fusion_gains"] = {"value":9}
	weapon["fusion_count"] = 1
	(screen.find_child("CollectionTool_modules",true,false) as Button).pressed.emit()
	await _frames()
	var blade := screen.find_child("ModuleCategory_blade",true,false) as Button
	var drive := screen.find_child("ModuleCategory_drive",true,false) as Button
	var list := screen.find_child("ModuleComparisonRows",true,false) as VBoxContainer
	if _expect(blade != null and drive != null and list != null,"分類を選ぶだけで比較表を表示する"):
		var fixed := screen.find_child("ModuleFamilyProfile",true,false) as RichTextLabel
		var intro := screen.find_child("ModuleFamilyIntro",true,false) as Label
		var cutter := list.get_node_or_null("CollectionItem_cutter") as VBoxContainer
		var locked := list.get_node_or_null("CollectionItem_blade_2") as VBoxContainer
		var base: Dictionary = game.data.items.cutter
		_expect(blade.text == "絶断刀" and blade.button_pressed and list.get_child_count() == 16
			and intro != null and not intro.text.is_empty() and fixed != null
			and fixed.get_parsed_text() == "属性: 切断・範囲: 単体・回数: %d" % base.weapon.hits,
			"分類の説明と共通値の下に同系統だけを並べる")
		if _expect(cutter != null and locked != null,"名前とパラメータを同じ行に並べる"):
			var attack := cutter.find_child("CatalogAttack",true,false) as Label
			var rate := cutter.find_child("CatalogSuccess",true,false) as Label
			var effect := cutter.find_child("CatalogEffect",true,false) as Label
			var cost := cutter.find_child("CatalogCost",true,false) as Label
			var note := cutter.find_child("CatalogModuleNote",true,false) as Label
			_expect(attack != null and attack.text == "%+d" % base.value and rate != null
				and rate.text == "%d%%" % game.data.combat_modules.weapon_rates.blade and effect.text == "なし" and cost.text == str(base.cost)
				and note != null and note.text == "敵1体を斬る" and note.get_theme_font_size("font_size") < attack.get_theme_font_size("font_size"),
				"個体の合成値は使わず、固有の補足は小さく分けて表示する")
			_expect(note != null and note.get_parent() == cutter
				and is_equal_approx(note.size.x,cutter.size.x) and note.global_position.y >= attack.get_global_rect().end.y
				and note.autowrap_mode == TextServer.AUTOWRAP_OFF and note.get_line_count() == 1,
				"補足はパラメータの下で一覧の全幅を使い1行で表示する")
			_expect(not locked.get_meta("collected") and locked.find_child("CatalogAttack",true,false) == null
				and locked.find_child("CatalogSuccess",true,false) == null and locked.find_child("CatalogModuleNote",true,false) == null,"未取得は個別の値と補足を出さない")
		_expect(fixed.bbcode_enabled and fixed.text.contains("属性: [color=#ccd3d2]切断[/color]")
			and fixed.get_theme_color("default_color").get_luminance() < Color("#ccd3d2").get_luminance(),
			"パラメータ名より値を少し明るく表示する")
		await _capture("module-catalog")
		drive.pressed.emit()
		await _frames()
		var force := list.get_node_or_null("CollectionItem_force") as VBoxContainer
		var unrecovered := list.get_node_or_null("CollectionItem_flux_core") as VBoxContainer
		_expect(force != null and force.get_meta("collected") and unrecovered != null and not unrecovered.get_meta("collected")
			and list.get_node_or_null("CollectionItem_cutter") == null and not fixed.is_visible_in_tree(),
			"分類を切り替えても破棄済みの取得履歴を保持し、前の分類の行や共通値を残さない")
	weapon.erase("fusion_gains")
	weapon.erase("fusion_count")
	var preview_before: bool = game.developer.show_collections
	var catalog_before := game.collection_entries("modules")
	game.developer.show_collections = true
	screen._render()
	await _frames()
	var category := screen.find_child("ModuleCategory_wide_node",true,false) as Button
	if category != null:
		category.pressed.emit()
		await _frames()
	var shown := screen.find_child("ModuleComparisonRows",true,false) as VBoxContainer
	if _expect(shown != null and shown.get_child_count() == 16,"全件表示で15点の武器を並べる"):
		var profile := screen.find_child("ModuleFamilyProfile",true,false) as RichTextLabel
		_expect(profile.get_parsed_text() == "属性: 電脳・範囲: 横一列・回数: 1",
			"属性と範囲、回数だけを共通情報に出し、射程は表示しない")
		var more := shown.get_node("CollectionItem_wide_node_9") as VBoxContainer
		var last := shown.get_node("CollectionItem_wide_node_10") as VBoxContainer
		var left := more.find_child("CatalogAttack",true,false) as Label
		var right := last.find_child("CatalogAttack",true,false) as Label
		_expect(more.get_meta("collected") and last.get_meta("collected") and left.text == "%+d" % game.data.items.wide_node_9.value
			and is_equal_approx(left.global_position.x,right.global_position.x)
			and not is_equal_approx(left.global_position.y,right.global_position.y),"取得済みと全件表示の行では攻撃の列を揃える")
		var success_a := more.find_child("CatalogSuccess",true,false) as Label
		var success_b := last.find_child("CatalogSuccess",true,false) as Label
		var effect := more.find_child("CatalogEffect",true,false) as Label
		_expect(success_a != null and success_b != null
			and success_a.text == "%d%%" % game.data.items.wide_node_9.weapon.rate
			and success_b.text == "%d%%" % game.data.items.wide_node_10.weapon.rate
			and success_a.text != success_b.text
			and left.position.x < success_a.position.x and success_a.position.x < effect.position.x
			and is_equal_approx(success_a.global_position.x,success_b.global_position.x),
			"個別の成功率を攻撃と効果の間に揃えて表示する")
		(screen.find_child("ModuleCategory_scattergun",true,false) as Button).pressed.emit()
		await _frames()
		_expect(profile.get_parsed_text().begins_with("属性: 貫通・範囲: 横一列"),"投射器の属性は貫通と表示する")
		await _capture("piercing-attribute")
	await _check_armor_support_catalog()
	await _check_module_catalog_row_layout()
	game.developer.show_collections = preview_before
	_expect(game.collection_entries("modules") == catalog_before,"全件表示を切り替えても収集履歴は変わらない")
	(screen.find_child("CloseCollection",true,false) as Button).pressed.emit()
	await _frames()


# REQ-059-S06
# REQ-059-S07
# REQ-059-S08
func _check_armor_support_catalog() -> void:
	var armor := screen.find_child("ModuleCategory_armor_cut",true,false) as Button
	if not _expect(armor != null,"防具を対属性別の系統で開ける"):
		return
	armor.pressed.emit()
	await _frames()
	var profile := screen.find_child("ModuleFamilyProfile",true,false) as RichTextLabel
	var list := screen.find_child("ModuleComparisonRows",true,false) as VBoxContainer
	var row := list.get_node("CollectionItem_armor_cut_shock")
	_expect(list.get_child_count() == 11 and profile.get_parsed_text() == "対属性: 切断"
		and row.find_child("CatalogDefense",true,false).text == "+2" and row.find_child("CatalogEffect",true,false).text == "感電"
		and row.find_child("CatalogCost",true,false).text == "4",
		"無銘・4系列の標準と喰の対属性、防御、耐性を比較できる")
	await _capture("catalog-armor")
	(screen.find_child("ModuleCategory_interference",true,false) as Button).pressed.emit()
	await _frames()
	row = list.get_node("CollectionItem_spd_uplink")
	_expect(row.find_child("CatalogModuleNote",true,false).text == "味方1体のSPDを一時的に上げる · 味方のSPD上昇"
		and row.find_child("CatalogEffect",true,false).text == "効果量 +7","SPD補助の対象と量を確認できる")
	(screen.find_child("ModuleCategory_cleanse",true,false) as Button).pressed.emit()
	await _frames()
	row = list.get_node("CollectionItem_purge_virus")
	var hunger := list.get_node("CollectionItem_purge_virus_hunger")
	_expect(list.get_child_count() == 9 and hunger.get_index() == row.get_index()+1
		and row.find_child("CatalogEffect",true,false).text == "感染解除 · エネルギー 2"
		and hunger.find_child("CatalogEffect",true,false).text == "感染解除 · エネルギー 2 · 回復 4",
		"専用解除は標準と喰を続け、実際のトリガー消費と喰の回復量を表示する")
	await _capture("catalog-cleanse")
	(screen.find_child("ModuleCategory_interference",true,false) as Button).pressed.emit()
	await _frames()
	row = list.get_node("CollectionItem_focus_core")
	_expect(list.get_child_count() == 19 and screen.find_child("ModuleCategory_stabilizer",true,false) == null
		and screen.find_child("ModuleCategory_amplifier",true,false) == null and list.has_node("CollectionItem_defense_disruptor")
		and row.find_child("CatalogEffect",true,false).text == "武器成功率 +15pt"
		and row.find_child("CatalogCost",true,false).text == "9",
		"干渉器で強化、照準補正と弱体の性能をまとめて比較できる")
	_check_hate_catalog(list)
	await _capture("catalog-stabilizer")

# REQ-084-S02
func _check_hate_catalog(list: Control) -> void:
	var base_count := list.get_child_count()
	for prefix in ["hate_beacon","hate_veil"]:
		var standard := list.get_node_or_null("CollectionItem_"+prefix)
		var hunger := list.get_node_or_null("CollectionItem_"+prefix+"_hunger")
		if not _expect(standard != null and hunger != null,"ヘイト制御の標準と喰を表示する"):
			continue
		base_count -= 2
		var description: String = standard.find_child("CatalogModuleNote",true,false).text
		var effect: String = standard.find_child("CatalogEffect",true,false).text
		var stronger: String = hunger.find_child("CatalogEffect",true,false).text
		var lowers: bool = prefix == "hate_veil"
		var sign_text := "-" if lowers else "+"
		_expect(hunger.get_index() == standard.get_index()+1 and standard.find_child("CatalogCost",true,false).text == "4"
			and hunger.find_child("CatalogCost",true,false).text == "6","喰は対応する標準の直後に高い容量で並ぶ")
		_expect(description.contains("味方のヘイト低下" if lowers else "味方のヘイト上昇")
			and effect.contains(sign_text) and stronger.contains(sign_text)
			and absi(int(stronger.get_slice(sign_text,1))) > absi(int(effect.get_slice(sign_text,1))),
			"ヘイトの方向と喰の強化量を図鑑で比較できる")
	_expect(base_count == 15,"既存15件の干渉器を維持する")


# REQ-058-S03
func _check_module_catalog_row_layout() -> void:
	var previous := screen._screen.size
	var normal_font := screen.theme.default_font
	screen.theme.default_font = Main.WEB_FONT
	var list := screen.find_child("ModuleComparisonRows",true,false) as VBoxContainer
	var categories := screen.find_children("ModuleCategory_*","Button",true,false)
	var profile := screen.find_child("ModuleFamilyProfile",true,false) as RichTextLabel
	for size: Vector2 in [Vector2(1200,2597),Vector2(1200,2664),Vector2(1200,800)]:
		screen._screen.size = size
		await _frames()
		for category: Button in categories:
			category.pressed.emit()
			await _frames()
			if profile.visible:
				_expect(profile.get_line_count() == 1 and profile.get_content_width() <= profile.size.x,
					"共通パラメータを横幅内の1行に収める: " + category.text)
			var header: HBoxContainer = list.get_child(0)
			var viewport := screen._collection_scroller(list).get_global_rect()
			for row: Control in list.get_children():
				for label: Label in row.find_children("Catalog*","Label",true,false):
					var font := label.get_theme_font("font")
					var natural := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
					var inside := label.get_global_rect().position.x >= viewport.position.x and label.get_global_rect().end.x <= viewport.end.x
					_expect(label.get_line_count() == 1 and natural <= label.size.x + 1.0 and inside,
						"%s %s %s: 文字を欠かさず1行に収める (%.1f / %.1f)" % [size,category.text,label.text,natural,label.size.x])
					if row != header and label.name != "CatalogModuleNote":
						var heading := header.find_child(str(label.name)+"Heading",true,false) as Label
						if heading != null:
							_expect(is_equal_approx(heading.get_global_rect().end.x,label.get_global_rect().end.x),
								"%s %s: 見出しと値の右端を揃える" % [size,category.text])
	screen._screen.size = previous
	screen.theme.default_font = normal_font
	await _frames()


# REQ-058-S04
func _check_condition_catalog() -> void:
	var enemy := screen.find_child("ConditionCategory_enemy_placement",true,false) as Button
	var nearest := screen.find_child("CollectionItem_enemy",true,false) as PanelContainer
	var own := screen.find_child("ConditionCategory_ally_target",true,false) as Button
	if not _expect(enemy != null and nearest != null and own != null,"プロトコルに分類と条件の列を出す"):
		return
	var mode := screen.find_child("CollectionItem_self",true,false) as PanelContainer
	var ally := screen.find_child("CollectionItem_low",true,false) as PanelContainer
	_expect(enemy.text == "敵：配置" and nearest.get_child(0).text == "最も近い" and nearest.get_meta("collected")
		and nearest.is_visible_in_tree() and not mode.is_visible_in_tree()
		and ally.get_meta("collected") and screen.find_child("CollectionItem_enemy_row",true,false) == null and screen.find_child("CollectionDetail",true,false) == null,
		"敵の距離と条件だけを表示する")
	own.pressed.emit()
	await _frames()
	_expect(not nearest.is_visible_in_tree() and mode.is_visible_in_tree() and mode.get_meta("collected"),
		"分類を切り替え、設定を外した条件も履歴に残す")
	await _capture("protocol-conditions")


# REQ-058-S05
# REQ-058-S06
# REQ-024-S03
# REQ-024-S04
func _check_crest_families() -> void:
	var shapes := {}
	for key: String in screen.game.data.characters:
		_expect_distinct_crest(shapes,key,Crest.Kind.UNIT)
	for key: String in screen.game.data.enemies:
		var definition: Dictionary = screen.game.data.enemies[key]
		if definition.has("catalog_parent"):
			var holder := Control.new()
			var mark := screen._crest(holder,key,Crest.Kind.ENEMY,"SharedCrest",34)
			_expect(mark.polygons == Crest.shape_for(definition.catalog_parent,Crest.Kind.ENEMY),"同型の性能違いは基本記号を共有する: "+key)
			holder.free()
		else:
			_expect_distinct_crest(shapes,key,Crest.Kind.ENEMY)
	var definitions: Array[Dictionary] = screen.game.collection_entries("units",true)
	for row: Dictionary in definitions:
		if str(row.key).begins_with("site_") or str(row.key).begins_with("rematch_"):
			_expect(row.crest == row.key,"名前付きAIの基本記号は図鑑の交戦IDで決まる: "+row.key)
			_expect_distinct_crest(shapes,row.key,Crest.Kind.ENEMY)
	var game := Session.new(screen.game.data,int(screen.game.data.seed))
	game.position = Vector2i(24,2)
	var site: Dictionary = game.data.campaign.site_index["24,2"]
	if _expect(game.start_battle(site.group,true,site),"交戦ごとの試験用の戦闘を開始する"):
		var foe: Dictionary = game.combat.enemies[0]
		var event: Dictionary = game.combat._attempt(foe)
		_expect(foe.get("crest_key") == "site_24_2" and event.get("crest_key") == "site_24_2" and event.actor_key == "ai",
			"戦闘と履歴は敵種IDを変えず図鑑と共通の交戦記号を使う")
	var glitch := Crest.shape_for("sift",Crest.Kind.UNIT)
	_expect(glitch.size() == 3 and glitch[0].size() == 6 and glitch[2].size() == 4
		and Geometry2D.is_point_in_polygon(Vector2(-0.12,-0.12),glitch[2])
		and not Geometry2D.is_point_in_polygon(Vector2(0,0.10),glitch[2]),"GLITCHはずれた角と中央からずらした四角で描く")
	for key: String in screen.game.data.characters:
		var color := Crest.unit_color(key)
		var bordeaux := color.r-color.g > 0.26 and color.b-color.g > 0.05 and color.r < 0.75
		_expect(bordeaux == (key == "sift"),"既存の味方配色を保つ: "+key)

func _expect_distinct_crest(seen: Dictionary, key: String, kind: int) -> void:
	var shape := Crest.shape_for(key,kind)
	var silhouette := _crest_silhouette(shape)
	_expect(not shape.is_empty() and not seen.has(silhouette),"色なしでも基本記号は重複しない: "+key+" / "+str(seen.get(silhouette,"")))
	seen[silhouette] = key
	_expect(shape.all(func(part: PackedVector2Array) -> bool:
		return not Geometry2D.triangulate_polygon(part).is_empty() and Array(part).all(func(point: Vector2) -> bool:
			return absf(point.x) <= 1.0 and absf(point.y) <= 1.0)),"記号の全ての面がグリッド内で描ける: "+key)

func _crest_silhouette(shape: Array) -> PackedByteArray:
	var pixels := PackedByteArray()
	# 頂点の順序や、同じ形の別の分割方法では区別しない。
	for y in range(-12,13):
		for x in range(-12,13):
			var sample := Vector2(x,y)/12.0
			pixels.append(int(shape.any(func(polygon): return Geometry2D.is_point_in_polygon(sample,polygon))))
	return pixels

func _check_unit_catalog() -> void:
	var game := screen.game
	var rows := game.collection_entries("units")
	var get_row := func(key: String) -> Dictionary:
		return game.collection_entries("units").reduce(func(found: Dictionary,row: Dictionary) -> Dictionary: return row if row.key == key else found,{})
	if not _expect(not rows.is_empty(),"探索でユニット図鑑を閲覧できる"):
		return
	_expect(get_row.call("unit_sift").get("collected",false) and get_row.call("enemy_scout").get("title","") != "回収屋",
		"開始ユニットは初期収集し、敵の名称は撃破まで伏せる")
	var preview_units := game.collection_entries("units",true)
	var survivors := preview_units.filter(func(row: Dictionary) -> bool: return row.family == "faction")
	_expect(survivors.size() == 20 and Main.Collections.UNIT_FAMILIES.faction == "生存者"
		and survivors.all(func(row: Dictionary): return row.intro.contains("AI") and not row.title.ends_with("兵")),
		"敵対する人間は生存者として表示し、AIとの過去を紹介する")
	_expect(survivors.all(func(row: Dictionary): return row.intro.split("\n",false).size() == 2),
		"生存者の紹介は背景と皮肉を二文、改行して表示する")
	var survivor_stories := {}
	for row: Dictionary in survivors:
		survivor_stories[row.intro] = true
	_expect(survivor_stories.size() == 20,"20人すべて異なる紹介を持つ")
	for unit: Dictionary in preview_units.filter(func(row: Dictionary) -> bool: return row.family == "unit"):
		var base: Dictionary = game.data.characters[unit.crest]
		_expect(unit.level == 1 and Main.UNIT_STAT_AXES.all(func(axis: Array) -> bool: return unit.stats[axis[1]] == base[axis[1]]),"育成前のLv1の定義値を全員分表示する: " + unit.crest)
	var original_level: int = int(game._levels.sift)
	game._levels.sift = 9
	_expect(get_row.call("unit_sift").get("stats",{}).get("hp") == int(game.data.characters.sift.hp),"図鑑の初期能力は現在の育成と装備を含めない")
	game._levels.sift = original_level
	var ui_entry := screen.find_child("CollectionTool_units",true,false) as Button
	ui_entry.pressed.emit()
	await _frames()
	var trace := screen.find_child("CollectionItem_unit_sift",true,false) as Button
	if _expect(trace != null and not trace.disabled,"開始ユニットの情報を開ける"):
		trace.pressed.emit()
		await _frames()
		_expect(screen.find_child("UnitCatalogCrest",true,false) != null
			and _text_present("初期ステータス") and _text_present("固有スキル")
			and not _text_present("バランス") and _text_present("旧文明のAI技師"),"タイプ名は出さず人間としての紹介を表示する")
		_expect(_text_present("逐次検証") and _text_present("手動復旧") and _text_present("Lv.20　未習得"),"REQ-060-S01: 図鑑にスキルの効果と習得条件が並ぶ")
		var name_label := screen.find_child("CatalogSkillName_glitch_switch",true,false) as Label
		var detail_label := screen.find_child("CatalogSkillDetail_glitch_switch",true,false) as Label
		_expect(name_label != null and name_label.has_theme_font_override("font")
			and name_label.get_theme_font("font").get("variation_opentype").get(2003265652,0.0) == 700.0
			and detail_label != null and not detail_label.has_theme_font_override("font"),"固有スキル名だけを太字にする")
		var intro := screen.find_child("UnitCatalogIntro",true,false) as Label
		var inset := screen.find_child("UnitCatalogScrollInset",true,false) as MarginContainer
		_expect(intro != null and not intro.text.contains("\n") and intro.text.contains("難を逃れた")
			and not intro.text.ends_with("。"),"紹介は手動の改行を入れず、元の文面で表示する")
		_expect(inset != null and inset.get_theme_constant("margin_right") >= 8 and inset.get_theme_constant("margin_top") > 0,
			"スクロールする内容に縦と横の余白を設ける")
		var stats := screen.find_child("UnitStats",true,false) as VBoxContainer
		if _expect(stats != null and stats.get_child_count() == 5,"図鑑には5能力の棒グラフを縦に並べる"):
			for axis: Array in Main.UNIT_STAT_AXES:
				var bar := stats.get_node_or_null(String(axis[0])+"/Bar") as ProgressBar
				var initial := int(game.data.characters.sift[axis[1]])
				var fill := bar.get_theme_stylebox("fill") as StyleBoxFlat if bar != null else null
				_expect(bar != null and bar.value == initial and bar.max_value == 100 and fill != null and fill.bg_color == axis[2],
					"編成と同じ色の棒に加入時の値を表示する")
		await _capture("unit-catalog")
		var resize_handlers: int = screen._screen.resized.get_connections().size()
		trace.pressed.emit()
		await _frames()
		_expect(screen._screen.resized.get_connections().size() == resize_handlers,"紹介を選び直しても消えた詳細のリサイズ処理を残さない")
	(screen.find_child("CloseCollection",true,false) as Button).pressed.emit()
	await _frames()
	var saved_skill_name: String = game.data.campaign.capstones.sift.name
	game.data.campaign.capstones.sift.name = "長い名前の" + saved_skill_name
	screen._editor = true
	screen._member = "sift"
	screen._render()
	await _frames()
	var roster_skill := screen.find_child("LoadoutSkillName_glitch_switch",true,false) as Label
	_expect(roster_skill != null and roster_skill.text == "逐次検証" and roster_skill.has_theme_font_override("font"),
		"編成管理でもパッシブ名を説明と分けて太字にする")
	var paired_skill := screen.find_child("LoadoutSkillName_glitch_retry",true,false) as Label
	if roster_skill != null and paired_skill != null:
		var first := roster_skill.get_parent()
		var second := paired_skill.get_parent()
		var level_description := first.get_child(1) as Label
		var key_description := second.get_child(1) as Label
		var unavailable := Color("#727981")
		_expect(first.get_child_count() == 2 and second.get_child_count() == 2
			and roster_skill.get_index() == 0 and paired_skill.get_index() == 0,
			"編成ではスキル名の左に解放条件を置かない")
		_expect(level_description != null and key_description != null
			and is_equal_approx(level_description.global_position.x,key_description.global_position.x),
			"名前の長さが違っても編成管理の説明の左端を揃える")
		_expect(roster_skill.get_theme_color("font_color") == unavailable
			and paired_skill.get_theme_color("font_color") == unavailable
			and level_description.get_theme_color("font_color") == unavailable
			and key_description.get_theme_color("font_color") == unavailable,
			"未解放のスキル名と説明を暗く表示する")
		var saved_level: int = game._levels.sift
		game._levels.sift = 20
		screen._render()
		await _frames()
		var learned := screen.find_child("LoadoutSkillName_glitch_switch",true,false) as Label
		var locked := screen.find_child("LoadoutSkillName_glitch_retry",true,false) as Label
		_expect(learned != null and locked != null and learned.get_theme_color("font_color") != unavailable
			and locked.get_theme_color("font_color") == unavailable,"解放済みのスキルだけ通常の明るさにする")
		game._levels.sift = saved_level
	game.data.campaign.capstones.sift.name = saved_skill_name
	screen._close_editor()
	await _frames()
	var fixture = preload("res://game/session.gd").new(game.data,int(game.seed))
	fixture.developer.skip_battle = true
	fixture.start_battle(["scout"],false)
	var seen := func(session, key: String) -> bool:
		return session.collection_entries("units").any(func(row: Dictionary) -> bool: return row.key == key and row.collected)
	_expect(not seen.call(fixture,"enemy_scout"),"戦闘スキップでは実際の撃破に数えない")
	fixture = preload("res://game/session.gd").new(game.data,int(game.seed))
	_expect(fixture.start_battle(["scout","drone"],false),"敵の挙動を確認できる戦闘を開始する")
	fixture.combat.enemies[0].hp = 0
	fixture.combat.result = "retreat"
	fixture._settle_battle()
	_expect(seen.call(fixture,"enemy_scout") and not seen.call(fixture,"enemy_drone"),"撃破した敵だけを登録し、逃走した敵は未登録")
	var site: Dictionary = game.data.campaign.site_index["2,9"]
	fixture = preload("res://game/session.gd").new(game.data,int(game.seed))
	fixture.position = Vector2i(2,9)
	_expect(fixture.start_battle(site.group,false,site),"名前付きAIとの戦闘を開始する")
	fixture.combat.enemies[0].hp = 0
	fixture.combat.result = "win"
	fixture._settle_battle()
	_expect(seen.call(fixture,"site_2_9") and not seen.call(fixture,"enemy_sentinel") and not seen.call(fixture,"site_8_8"),
		"名前付きAIの撃破で同じ基本データの別個体を開放しない")
	fixture.summary.clear()
	fixture.loot.clear()
	screen.game = fixture
	screen._collection_open = "units"
	screen._render()
	await _frames()
	var category := screen.find_child("UnitCategory_ai",true,false) as Button
	category.button_pressed = true
	category.pressed.emit()
	await _frames()
	var named := screen.find_child("CollectionItem_site_2_9",true,false) as Button
	named.button_pressed = true
	named.pressed.emit()
	await _frames()
	_check_enemy_catalog_intro("生活電力監視AI",site.intro)
	await _capture("unit-catalog-ai")
	# 人間の敵と性能違いを共有する機械の紹介でも余分な欄を出さない。
	fixture._collected_enemies["enemy_scout"] = true
	fixture._collected_enemies["enemy_drone"] = true
	screen._render()
	await _frames()
	for group: Array in [["faction","scout"],["machine","drone"]]:
		var tab := screen.find_child("UnitCategory_"+group[0],true,false) as Button
		tab.button_pressed = true
		tab.pressed.emit()
		await _frames()
		var entry := screen.find_child("CollectionItem_enemy_"+group[1],true,false) as Button
		entry.button_pressed = true
		entry.pressed.emit()
		await _frames()
		var definition: Dictionary = fixture.data.enemies[group[1]]
		_check_enemy_catalog_intro(definition.name,definition.intro)

	screen.game = game
	screen._collection_open = ""
	screen._render()
	await _frames()


# REQ-033-S07
func _check_battle_allies_coach() -> void:
	var game := screen.game
	var enabled := screen._coach_enabled
	var seen := screen._coach_seen
	var paused := screen._paused
	screen._coach_enabled = true
	screen._paused = false
	for prior in [{},{"battle":true,"retreat":true}]:
		var fixture := Session.new(game.data,712)
		screen.game = fixture
		screen._coach_seen = prior.duplicate()
		_expect(fixture.start_battle(["scout"],false),"本編の戦闘に入る")
		screen._render()
		await _frames()
		var overlay := screen.find_child("CoachOverlay",true,false) as Control
		var allies := screen.find_child("BattleAllies",true,false) as Control
		if _expect(overlay != null and overlay.get_meta("screen","") == "battle_allies","未確認の味方欄の案内から表示する"):
			var copy := overlay.find_child("CoachText",true,false) as Label
			_expect(overlay.call("highlight_rect").is_equal_approx(allies.get_global_rect().grow(7.0))
				and not overlay.call("highlight_rect").intersects(overlay.get_node("CoachCard").get_global_rect()),
				"左上の味方欄を強調し、案内カードでは隠さない")
			_expect(copy.text == "HPが0になると戦闘不能\nアイコンで効果と状態異常を確認\n名前の下のヘイトは通常の単体攻撃で狙われる確率\n攻撃や回復などで割合が変わる"
				and copy.get_line_count() == 4,"HP、アイコン、狙われる確率と行動での変化を案内する")
			screen._process(float(fixture.data.normal_battle_seconds)+0.1)
			_expect(fixture.combat.history.is_empty(),"味方欄の案内中は自動戦闘を進めない")
			await _capture("coach-battle-allies")
			screen._finish_coach()
			if prior.is_empty():
				var next := screen.find_child("CoachOverlay",true,false) as Control
				_expect(next != null and next.get_meta("screen","") == "battle","次に従来の自動戦闘の案内を表示する")
				screen._finish_coach()
				next = screen.find_child("CoachOverlay",true,false) as Control
				_expect(next != null and next.get_meta("screen","") == "retreat","最後に従来の逃走の案内を表示する")
				screen._finish_coach()
			_expect(screen.find_child("CoachOverlay",true,false) == null,"確認済みの案内は表示しない")
			screen._render()
			await _frames()
			_expect(screen.find_child("CoachOverlay",true,false) == null,"味方欄の案内を再表示しない")
	screen.game = game
	screen._coach_enabled = enabled
	screen._coach_seen = seen
	screen._paused = paused
	screen._render()
	await _frames()

# REQ-085-S01, REQ-085-S02
func _check_catalog_forms() -> void:
	var game := screen.game
	var fixture := Session.new(game.data,8742)
	fixture._collected_enemies = {"enemy_drone":true,"site_2_9":true,"site_2_47":true,"site_28_26":true}
	var records: Variant = fixture.get("_defeated_forms")
	if _expect(records is Dictionary,"撃破時の姿を図鑑に渡せる"):
		records["enemy_drone"] = [{"offense":["cut","virus"],"defense":["impact"],"active":["shock"],"armored":true,
			"actions":2,"firmware":false,"limit":false}]
	screen.game = fixture
	screen._collection_open = "units"
	screen._render()
	await _frames()
	for sample: Array in [["machine","enemy_drone"],["ai","site_2_9"],["ai","site_2_47"],["ai","site_28_26"]]:
		var tab := screen.find_child("UnitCategory_"+sample[0],true,false) as Button
		tab.button_pressed = true
		tab.pressed.emit()
		await _frames()
		var entry := screen.find_child("CollectionItem_"+sample[1],true,false) as Button
		entry.button_pressed = true
		entry.pressed.emit()
		await _frames()
		var mark := screen.find_child("UnitCatalogCrest",true,false) as Crest
		_expect(mark != null and mark.custom_minimum_size.x > 76 and (mark.ai_board_detail.is_empty() and mark.has_machine_motion() if sample[0] == "machine"
			else not mark.ai_board_detail.is_empty()),"図鑑は動く機械の部品とAIの背景を拡大する: "+sample[1])
		if sample[1] == "site_28_26":
			_expect(mark != null and mark.accents.has("virus") and mark.accents.has("shock") and not mark.accents.has("delay"),
				"配給ブロックの敵は所属ブロックの攻撃手段を図鑑の基本形に描く")
		var label := screen.find_child("CatalogDefeatedTitle",true,false) as Label
		_expect(label == null if sample[0] == "ai" else label != null and label.text == "撃破パターン","撃破パターンの見出しに件数を表示しない")
		var variant := screen.find_child("CatalogDefeatedCrest_0",true,false) as Crest
		_expect((variant != null and variant.has_machine_motion() and variant.accents.has("cut") and variant.accents.has("virus") and not variant.accents.has("shock")
			and screen.find_child("CatalogOffense_0",true,false) == null
			and screen.find_child("CatalogDefense_0",true,false) == null) if sample[0] == "machine" and records is Dictionary
			else variant == null,"撃破した姿だけに戦闘の輪郭と攻防の図形がある: "+sample[1])
		await _capture("catalog-forms-"+sample[1])
	screen.game = game
	screen._collection_open = ""
	screen._render()
	await _frames()

# REQ-058-S06
func _check_enemy_catalog_intro(unit_name: String, copy: String) -> void:
	var intro := screen.find_child("UnitCatalogIntro",true,false) as Label
	if not _expect(intro != null,"紹介を表示する: " + unit_name):
		return
	var detail := intro.get_parent()
	_expect(intro.text == copy and _text_present(unit_name)
		and screen.find_child("UnitCatalogCrest",true,false) != null
		and detail.get_child_count() == 2,
		"図柄、名前、紹介だけを表示し、属性と特性は出さない: " + unit_name)

# REQ-054-S06 / REQ-054-S07
func _check_collection_preview() -> void:
	var game := screen.game
	var before := {}
	var categories := ["units","modules","protocols","triggers","logs"]
	for category in categories:
		before[category] = game.collection_entries(category)
	await _open_developer_from_gauge()
	var toggle := screen.find_child("DeveloperToggle_show_collections",true,false) as CheckButton
	if not _expect(toggle != null and not toggle.button_pressed,"図鑑の全表示は初期オフで個別に変更できる"):
		(screen.find_child("CloseDeveloperTools",true,false) as Button).pressed.emit()
		await _frames()
		return
	toggle.button_pressed = true
	await _capture("collection-preview-setting")
	(screen.find_child("CloseDeveloperTools",true,false) as Button).pressed.emit()
	await _frames()
	for category in categories:
		var known: Array = before[category]
		var missing: Array = known.filter(func(row: Dictionary) -> bool: return not row.collected)
		if not _expect(not missing.is_empty(),"未取得の確認対象がある: "+category):
			continue
		(screen.find_child("CollectionTool_"+category,true,false) as Button).pressed.emit()
		await _frames()
		var key := str(missing[0].key).validate_node_name()
		var sample := screen.find_child("CollectionItem_"+key,true,false) as Control
		var count := screen.find_child("CollectionCount",true,false) as Label
		if category == "units" and sample is Button:
			(sample as Button).pressed.emit()
			await _frames()
			var final_chart := screen.find_child("FinalUnitStats",true,false) as VBoxContainer
			var cap := int(game.data.campaign.blocks.back().level_cap)
			if _expect(final_chart != null and _text_present("最終ステータス  Lv.%d" % cap)
				and screen.find_child("UnitStats",true,false) != null,"未加入でも初期と最終の両方を表示する"):
				var preview: Array = game.collection_entries("units",true)
				var unit: Dictionary = preview.filter(func(row: Dictionary): return row.key == missing[0].key)[0]
				var definition: Dictionary = game.data.characters[unit.crest]
				for axis: Array in Main.UNIT_STAT_AXES:
					var key_stat: String = axis[1]
					var late: Dictionary = definition.get("late_growth",{})
					var split := int(late.get("after_level",cap))
					var earned := float(definition.growth[key_stat]) * (split-1)
					if late.has("rates"):
						earned += float(late.rates[key_stat]) * (cap-split)
					var expect_value := mini(100,int(definition[key_stat]) + floori(earned))
					var bar := final_chart.get_node(String(axis[0])+"/Bar") as ProgressBar
					_expect(bar.max_value == 100 and bar.value == expect_value,
						"最終レベルの成長だけを同じ尺度で表示する: " + key_stat)
		var original := known.size()-missing.size()
		_expect(sample != null and (not (sample as Button).disabled if sample is Button else sample.get_meta("collected",false))
			and count != null and count.text == "%d / %d" % [original,known.size()],
			"未取得を一時表示しても実収集数を変えない: "+category)
		(screen.find_child("CloseCollection",true,false) as Button).pressed.emit()
		await _frames()
		_expect(game.collection_entries(category) == known,"図鑑の取得状況を変えない: "+category)
	await _open_developer_from_gauge()
	(screen.find_child("DeveloperToggle_show_collections",true,false) as CheckButton).button_pressed = false
	(screen.find_child("CloseDeveloperTools",true,false) as Button).pressed.emit()
	await _frames()
	(screen.find_child("CollectionTool_units",true,false) as Button).pressed.emit()
	await _frames()
	var trace := screen.find_child("CollectionItem_unit_sift",true,false) as Button
	trace.pressed.emit()
	await _frames()
	_expect(screen.find_child("UnitStats",true,false) != null and screen.find_child("FinalUnitStats",true,false) == null,
		"全表示がオフなら味方の初期能力だけを表示する")
	var missing_unit := screen.find_child("CollectionItem_enemy_scout",true,false) as Button
	_expect(missing_unit != null and missing_unit.disabled and missing_unit.text.begins_with("未撃破"),"オフに戻すと未取得の表示に戻る")
	(screen.find_child("CloseCollection",true,false) as Button).pressed.emit()
	await _frames()

# REQ-075-S04
func _check_opening_signal() -> void:
	var game := screen.game
	var seen := screen._coach_seen
	var enabled := screen._coach_enabled
	screen._coach_enabled = true
	screen._coach_seen = {}
	screen._start()
	var fresh := screen.game
	fresh.take_block_intro()
	screen._block_intro.clear()
	screen._render()
	await _frames()
	for key in ["map","compute","capacity"]:
		var guide := screen.find_child("CoachOverlay",true,false) as Control
		_expect(guide != null and guide.get_meta("screen","") == key and screen._signal_route.is_empty()
			and not fresh._signal_pending,"ガイドの確認中は受信を始めない: "+key)
		screen._finish_coach()
		await _frames()
	var here: Vector2i = fresh.position
	var route: Array[Vector2i] = fresh.signal_route()
	_expect(screen._signal_route.size() > 1 and screen._signal_route.front() == here
		and screen._signal_echo_routes.is_empty() and fresh._signal_steps == 0,
		"総容量ガイドの直後、移動せずに青い本信号だけを受信する")
	screen._update_map_signal(2.1)
	var echoes: Array[Array] = fresh.nearby_ai_signal_routes(route.back())
	_expect(screen._signal_route.is_empty() and screen._signal_echo_routes == echoes and not echoes.is_empty()
		and echoes.all(func(path: Array): return path.front() == here),
		"青い本信号の後に同じブロックの任意AIから赤い信号を受信する")
	screen._update_map_signal(1.0)
	_expect(screen._signal_echo_routes.is_empty() and fresh._signal_steps == 0,"赤い信号が消え、初回の受信は歩数を進めない")
	screen._start()
	screen.game.take_block_intro()
	screen._block_intro.clear()
	screen._render()
	await _frames()
	_expect(screen._signal_route.is_empty() and not screen.game._signal_pending,"確認済みの再開始で初回受信を繰り返さない")
	screen._coach_seen = {"map":true,"compute":true}
	fresh._read_block_intros[1] = true
	screen._start(fresh)
	await _frames()
	var guide := screen.find_child("CoachOverlay",true,false) as Control
	_expect(guide != null and guide.get_meta("screen","") == "capacity","古いセーブでも未確認の総容量ガイドは見られる")
	screen._finish_coach()
	await _frames()
	_expect(screen._signal_route.is_empty() and not fresh._signal_pending,"ロードした走破には初回受信を追加しない")
	screen.game = game
	screen._coach_seen = seen
	screen._coach_enabled = enabled
	screen._render()
	await _frames()

# REQ-075-S02
func _check_signal_pulse() -> void:
	screen._coach_enabled = false
	var config := screen.game.data.duplicate(true)
	for region: Dictionary in config.regions:
		region.chance = 0
	var session := Session.new(config,7457)
	session._read_block_intros[1] = true
	screen._start(session)
	await _frames()
	var route := screen.game.signal_route()
	if _expect(route.size() > 1,"信号の経路がある"):
		var position: Vector2i = route[1]
		screen.game._signal_steps = Session.SIGNAL_WALK_INTERVAL-1
		screen._tile(position)
		await _frames()
		var overlay := screen._signal_overlay
		_expect(overlay != null and screen._signal_route.size() > 1 and screen._signal_route[0] == position
			and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE and screen._map_area.clip_contents,
			"探索地図だけに、移動を妨げない信号の線を重ねる")
		if overlay != null and not overlay.route.is_empty():
			var received := overlay.arrival_points()
			var frame := Rect2(Vector2.ZERO,screen._map_area.size)
			_expect(received.front() == route.back() and received.back() == position
				and not frame.has_point(overlay.project_point.call(received.front()))
				and frame.has_point(overlay.project_point.call(received.back())),
				"画面外の本当の発信源から現在地までの経路を保持する")
			var contiguous := true
			for index in range(1,received.size()):
				contiguous = contiguous and received[index].distance_squared_to(received[index-1]) == 1
			_expect(contiguous,"表示範囲の外から入るときも隣接マスに沿って受信する")
		var echoes := session.nearby_ai_signal_routes(route.back())
		_expect(echoes.size() > 1 and overlay != null and overlay.echo_routes.is_empty(),"本信号の最中には赤い信号が重ならない")
		screen._update_map_signal(2.0)
		if _expect(overlay != null and screen._signal_route.is_empty() and overlay.echo_routes.size() == echoes.size(),
				"本信号が消えてから到達可能なAI全員の赤い信号を重ねる"):
			for index in echoes.size():
				var visible: Array = overlay.echo_routes[index]
				_expect(visible.size() > 1 and visible.front() == position and visible == echoes[index]
					and not session.encounter_site(visible.back()).is_empty(),
					"赤い信号は実際のAIマスから現在地までの最短経路を保持する")
		screen._update_map_signal(1.0)
		_expect(screen._signal_route.is_empty() and overlay.echo_routes.is_empty(),"弱い信号が消え、次の歩数まで再表示されない")
		session._signal_steps = Session.SIGNAL_WALK_INTERVAL-1
		screen._tile(route.front())
		await _frames()
		var new_receiver: Vector2i = position
		for direction in Session.SIGNAL_DIRECTIONS:
			var candidate: Vector2i = route.front()+direction
			if candidate != position and session.tile_at(candidate) == ".":
				new_receiver = candidate
				break
		screen._tile(new_receiver)
		await _frames()
		_expect(session.position == new_receiver and not screen._signal_route.is_empty()
			and screen._signal_echo_routes.is_empty(),"青い信号が続く間に1マス進む")
		var expected := session.nearby_ai_signal_routes(route.back())
		screen._update_map_signal(2.0)
		var follow := screen._signal_overlay
		_expect(screen._signal_route.is_empty() and expected.size() > 1
			and screen._signal_echo_routes == expected and follow.echo_routes == expected
			and expected.all(func(path: Array): return path.front() == new_receiver),
			"青い信号中に移動しても、赤い信号を移動後の現在地で受信する")
		screen._update_map_signal(1.0)
		_expect(follow.echo_routes.is_empty(),"移動後の赤い信号も一度受信したら消える")
	_check_red_signal_branch_geometry()
	await _check_primary_signal_origin()

# REQ-075-S02
func _check_primary_signal_origin() -> void:
	var session := Session.new(screen.game.data,7457)
	session.campaign_stage = 4
	for block in range(1,5):
		session._read_block_intros[block] = true
	var source := Vector2i(2,47)
	var archive := Vector2i(32,1)
	session.discovered[archive] = true
	var fixtures := [{"receiver":Vector2i(24,2),"zoom":0.25}, {"receiver":Vector2i(22,11),"zoom":1.21}]
	for fixture: Dictionary in fixtures:
		var receiver: Vector2i = fixture.receiver
		session.position = receiver
		screen._start(session)
		screen._map_zoom = float(fixture.zoom)
		screen._place_map()
		await _frames()
		session._signal_pending = true
		screen._update_map_signal(0.15)
		var overlay := screen._signal_overlay
		var full_path := overlay.arrival_points()
		if not _expect(full_path.size() > 1,"継承システムの受信を表示する"):
			continue
		_expect(session.tile_at(archive) == "P" and archive in full_path
			and full_path.front() == source and full_path.back() == receiver,
			"途中の破損アーカイブを通っても、青い光の始点は継承システム")
		if receiver == Vector2i(22,11):
			screen._pan_map(Vector2(-130,0))
		else:
			screen._zoom_map(1.3)
		var frame := Rect2(Vector2.ZERO,screen._map_area.size)
		_expect(frame.has_point(overlay.project_point.call(archive)) and overlay.arrival_points() == full_path
			and overlay.arrival_points().front() == source,
			"受信中にパンやズームで破損アーカイブが見えても、途中のマスを始点にしない")

# REQ-075-S03
func _check_red_signal_branch_geometry() -> void:
	var overlay := preload("res://game/map_signal.gd").new()
	overlay.project_point = func(point: Vector2i) -> Vector2: return Vector2(point)*10.0
	var common: Array[Vector2i] = []
	for x in range(1,9):
		common.append(Vector2i(x,4))
	var upper := common.duplicate()
	upper.append_array([Vector2i(8,3),Vector2i(8,2),Vector2i(9,2)])
	var lower := common.duplicate()
	lower.append_array([Vector2i(8,5),Vector2i(8,6)])
	overlay.echo_routes.assign([upper,lower])
	var early := overlay.echo_samples(0.04)
	_expect(early.size() > 0 and early.values().all(func(part): return part.start in [upper.back(),lower.back()])
		and early.has(Vector3i(9,2,0)) and early.has(Vector3i(8,6,0)),
		"画面内では枝の途中ではなく、各AIマスから実際に描き始める")
	var samples := overlay.echo_samples(0.63)
	_expect(samples.size() == 12*6 and samples.has(Vector3i(9,2,0)) and samples.has(Vector3i(8,6,0))
		and samples[Vector3i(2,4,0)].finish == Vector2i(1,4),
		"各AIから現在地まで全12区間をつなぎ、合流部分は一度だけ描く")
	var frame := Rect2(0,0,55,100)
	_expect(overlay.echo_samples(0.04,frame).is_empty(),
		"AIが画面外なら途中のマスから新たに発信せず、信号が画面内へ届くまで待つ")
	var clipped := overlay.echo_samples(0.63,frame)
	_expect(clipped.size() == 5*6 and clipped.has(Vector3i(6,4,0)) and not clipped.has(Vector3i(7,4,0))
		and overlay.echo_routes[0].back() == upper.back() and overlay.echo_routes[1].back() == lower.back(),
		"本来の起点と経路を保ち、描画時だけ表示範囲外を省く")
	overlay.free()

# REQ-012-S12
func _check_tactical_warning() -> void:
	screen._coach_enabled = false
	var game := Session.new(screen.game.data,7419)
	game._read_block_intros[1] = true
	screen._start(game)
	game.recruited.append("patch")
	game._init_character("patch")
	screen._open_editor()
	await _frames()
	var gear: int = int(str(game.protocols.sift[0].action).trim_prefix(preload("res://game/combat.gd").GEAR_PREFIX))
	var original: Array = game.protocols.sift.duplicate(true)
	if not _expect(gear > 0 and game.unequip(gear),"設定済みの武器を外せる"):
		return
	screen._render()
	await _frames()
	var red := Color("#e86d69")
	var tab := screen.find_child("LinesTab",true,false) as Button
	_expect((tab.get_theme_stylebox("normal") as StyleBoxFlat).border_color == red
		and (tab.get_theme_stylebox("focus") as StyleBoxFlat).border_color == red,
		"ギアを外して使用不可になるとタクティカルだけに赤枠が出る")
	_expect((screen.find_child("PartsTab",true,false).get_theme_stylebox("normal") as StyleBoxFlat).border_color != red,
		"モジュールには警告枠を出さない")
	screen._select_member("patch")
	screen._switch_tab("lines")
	await _frames()
	tab = screen.find_child("LinesTab",true,false) as Button
	_expect((tab.get_theme_stylebox("pressed") as StyleBoxFlat).border_color == red
		and tab.tooltip_text.contains("GLITCH") and not tab.tooltip_text.contains("TRIAGE"),
		"別ユニットを選んでも該当するユニットだけを知らせる")
	_expect(game.protocols.sift == original,"警告の表示だけでは行を変更しない")
	_expect(game.equip(gear,"sift"),"同じ武器を戻せる")
	screen._render()
	await _frames()
	tab = screen.find_child("LinesTab",true,false) as Button
	_expect((tab.get_theme_stylebox("normal") as StyleBoxFlat).border_color != red and tab.tooltip_text.is_empty(),
		"使えない行動がなくなったら枠と補助情報を戻す")

# REQ-084-S03
func _check_hate_alignment(fixture: Main) -> void:
	var container := HBoxContainer.new()
	fixture.add_child(container)
	var actors := []
	for index in 3:
		var key: String = ["sift","patch","pulse"][index]
		actors.append({"key":key,"name":key,"team":"ally","row":index,"hp":10,"max_hp":10,
			"statuses":{},"modifiers":{},"skills":[]})
	fixture._fighters(container,actors,15.0,true,{"sift":5,"patch":95,"pulse":100})
	await _frames()
	var end_x := 0.0
	for index in 3:
		var label := container.find_child("FighterHate_ally_"+str(index),true,false) as Label
		if not _expect(label != null,"桁を揃えるヘイト表示を取得する"):
			continue
		_expect(label.text == ["5%","95%","100%"][index] and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
			"1桁、2桁と3桁のヘイトを右揃えで表示する")
		var edge := label.get_global_rect().end.x
		if index == 0:
			end_x = edge
		_expect(absf(edge-end_x) < 0.5,"百分率記号の右端はすべて同じ位置")
	container.queue_free()
