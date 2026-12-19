extends SceneTree

const NearRecruit := preload("res://tests/near_recruit_fixture.gd")
const Expedition := preload("res://tests/expedition_route.gd")
const Crest := preload("res://game/crest.gd")
const Combat := preload("res://game/combat.gd")
const Main := preload("res://game/main.gd")
const ModuleFamilyNavigator := preload("res://game/module_family_navigator.gd")
const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")

var screen: Control
var failed := false
var capture_dir := ""
var display_probe := false
var window_probe := false
var reports: Array[String] = []
var roster_marks := {}
var roster_mark_colors := {}
var initial_mark: Array = []
var enemy_marks := {}
var checked_actions := {}
var captured_trigger := false

func _initialize() -> void:
	call_deferred("_play")

# REQ-010-S01, REQ-043-S01
func _play() -> void:
	if not ResourceLoader.exists("res://game/main.tscn"):
		_expect(false,"起動画面を読み込めない")
		quit(1)
		return
	if not _check_boot_mark():
		quit(1)
		return
	display_probe = OS.get_cmdline_user_args().has("--probe-display")
	window_probe = OS.get_cmdline_user_args().has("--probe-windowed")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
	var entry: String = ProjectSettings.get_setting("application/run/main_scene")
	var scene := load(entry) as PackedScene
	if scene == null:
		_expect(false,"プロジェクトの起動画面を実行できない")
		quit(1)
		return
	screen = scene.instantiate() as Control
	screen.set("_coach_enabled",false)
	screen.set("_campaign_enabled",false)
	root.add_child(screen)
	current_scene = screen
	await _frames()
	await _check_startup_prologue()
	_expect(screen != null and screen.game != null,"初回起動")
	if failed:
		quit(1)
		return
	var game = screen.game
	if OS.get_cmdline_user_args().has("--probe-node-coach"):
		screen._coach_enabled = true
		window_probe = true
		await _click("Facilities")
		await _verify_coach("nodes","coach-nodes")
		print("ノードの案内: " + ("失敗" if failed else "成功"))
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-part-family-navigation"):
		await _click("Loadout")
		await _check_part_family_tabs()
		print("編成の大分類: " + ("失敗" if failed else "成功"))
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-reserve-multi"):
		await _check_storage_switches()
		print("予備品の整理: " + ("失敗" if failed else "成功"))
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-node-network-bar"):
		await _check_node_network_bar()
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-node-disconnect"):
		await _check_remote_node_disconnect()
		print("ノード遠隔解除: " + ("失敗" if failed else "成功"))
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-battle-log-single-line"):
		await _check_pair_battle_log()
		await _check_battle_log_values()
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-compute-intake-result"):
		await _check_compute_hud()
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-compute-shortfall-guide"):
		await _check_compute_shortfall_guide()
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-field-readings"):
		_check_capacity_legend()
		await _check_compute_goal_scale()
		print("探索の資源表示: " + ("失敗" if failed else "成功"))
		quit(int(failed))
		return
	if OS.get_cmdline_user_args().has("--probe-loadout-bar"):
		await _click("Loadout")
		_check_loadout_capacity_bar("storage")
		await _check_weapon_equipment_deltas()
		game.grant("actions","sift")
		for index in 8:
			game.grant("force")
		screen._render()
		await _frames()
		_check_loadout_capacity_bar("storage")
		await _click("LinesTab")
		_check_loadout_capacity_bar("tactical")
		quit(int(failed))
		return
	_expect(game.seed == int(game.data.seed),"既定シードを画面の入口から読む")
	if DisplayServer.get_name() != "headless" and OS.get_name() == "macOS":
		await _wait_for_display(Window.MODE_FULLSCREEN)
	await _check_first_start()
	await _check_restart_without_resources()
	game = screen.game
	await _check_fusion_panel()
	if OS.get_cmdline_user_args().has("--probe-fusion"):
		quit(int(failed))
		return
	# 報酬UIと既定ルートの検証では候補が出る分岐を固定する。
	game.data.module_drops = {"one_percent":0,"two_percent":100}
	if window_probe:
		if not _expect(OS.get_name() == "macOS" and DisplayServer.get_name() != "headless","Mac の独立ウィンドウで起動する"):
			quit(1)
			return
		if root.focus_entered.is_connected(screen._enter_fullscreen):
			root.focus_entered.disconnect(screen._enter_fullscreen)
		# すでに開始されたmacOSの全画面アニメーションと、ウィンドウ復帰を重ねない。
		await create_timer(1.5).timeout
		root.mode = Window.MODE_WINDOWED
		_expect(await _wait_for_display(Window.MODE_WINDOWED),"起動時の表示切替が落ち着いてからウィンドウを操作する")
		await _resize_for_probe(Vector2i(800,540))
		_expect(DisplayServer.window_get_mode(root.get_window_id()) == Window.MODE_WINDOWED,"最小の独立ウィンドウで資源を確認する")
		_check_field_layout()
		await _check_tool_keyboard()
	elif display_probe:
		if not await _probe_start():
			quit(1)
			return
	elif OS.get_name() == "macOS" and DisplayServer.get_name() != "headless":
		_expect(await _wait_for_display(Window.MODE_FULLSCREEN),"ゲーム入力の前に全画面の切替を待つ")
	await _check_touch_scroll()
	if OS.get_cmdline_user_args().has("--probe-touch-scroll"):
		quit(int(failed))
		return
	await _check_exploration_map()
	await _check_map_zoom()
	_check_field_layout()
	if DisplayServer.get_name() == "headless":
		await _check_map_outside()
	_check_resource_gauges()
	_check_capacity_legend()
	if DisplayServer.get_name() == "headless":
		var test_host := VBoxContainer.new()
		screen._capacity_legend(test_host,game.capacity_budget(),game.capacity_breakdown(),[0,0],game.module_usage())
		var rate := test_host.find_child("CapacityRate_maintenance",true,false) as Label
		_expect(rate != null and rate.text == "0 / 0","エネルギー最大量が0でも実数を表示する")
		test_host.free()
	var initial_budget: Dictionary = game.capacity_budget()
	var tuning: Dictionary = game.data
	var start_slots := int(tuning.base_storage + (tuning.initial_budgets.storage-Capacity.total(game.module_usage())) * tuning.storage_per_capacity)
	var start_energy := int(tuning.base_maintenance + tuning.initial_budgets.maintenance * tuning.maintenance_per_capacity)
	var start_used: int = int(tuning.initial_budgets.maintenance)+game.connection_capacity() 		+int(tuning.characters.sift.cost)+int(tuning.characters.sift.skill_cost) 		+Capacity.storage_needed(tuning,game.reserve_count())
	for item in tuning.starting_items:
		if not item.owner.is_empty():
			start_used += int(tuning.items[item.item].cost)
	_expect(initial_budget == tuning.initial_budgets and _label("CapacityReading") == str(int(tuning.capacity)) and game.used_capacity() == start_used
		and game.maintenance_limit() == start_energy and game.reserve_limit() == start_slots
		and _label("CapacityRate_maintenance") == "%d / %d" % [start_energy,start_energy-int(tuning.base_maintenance)],
		"起動時の設備、装備と調整データの初期配分を表示する")
	await _check_compute_hud()
	await _check_compute_shortfall_guide()
	await _capture("01-start")
	await _check_field_protocol("sift",true)
	if window_probe:
		await _check_gear_reference_ui()
	await _click("Loadout")
	_expect(screen.find_child("PartFamilyTabs",true,false) is TabBar,"通常の編成ボタンはモジュールタブから開く")
	initial_mark = _crest_shape("RosterCrest_sift")
	_expect(not initial_mark.is_empty(),"起動時にユニットの紋を作る")
	_expect(screen.find_child("PartyCrestEditor",true,false) == null
		and screen.find_child("PartyNameEditor",true,false) == null,"編成管理にクラスタ名と家紋を置かない")
	_expect(_has_text("ユニット   1 / 3"),"編成管理の人数欄をユニットと表示する")
	print("初期ユニットの紋 %s" % str(initial_mark).sha256_text().left(12))
	if display_probe:
		await _probe_overlay_sizes("LoadoutPanel",["CloseLoadout","PartsTab","Remove_1"],"loadout")
		_expect(_crest_shape("RosterCrest_sift") == initial_mark,"リサイズしても同じユニットの紋を描く")
		await _resize_for_probe(Vector2i(800,540))
		_check_visible_controls(["CloseLoadout","PartsTab","Remove_1"])
		await _capture("display-02-narrow-loadout")
		await _round_trip("CloseLoadout")
		await _send_key(KEY_ESCAPE)
		_expect(screen.find_child("CloseLoadout",true,false) == null,"ウィンドウ往復後も Esc で編成を閉じる")
		await _check_exploration_map()
		await _capture("field-narrow-map")
		await _click("Loadout")
	await _check_unit_formation_editor()
	await _check_part_family_tabs()
	_check_loadout_capacity_bar("storage")
	await _choose_part_family("blade")
	await _check_part_columns()
	await _choose_part_family("drive")
	await _check_first_part_preview()
	await _choose_part_family("blade")
	_check_unit_stat_bars()
	await _check_allocation_ui()
	game = screen.game
	await _click("CloseLoadout")
	_expect(game.move_cost() == int(game.data.move_cost),"初期のまま固定移動費で走破する")
	if display_probe:
		root.mode = Window.MODE_FULLSCREEN
		_expect(await _wait_for_display(Window.MODE_FULLSCREEN),"全画面で探索と最初の戦闘を操作する")
	tuning = NearRecruit.apply(game.data)
	await _tile(2,1)
	await _battle(true)
	await _check_resource_readonly()
	_check_resource_gauges()
	if display_probe:
		root.mode = Window.MODE_WINDOWED
		_expect(await _wait_for_display(Window.MODE_WINDOWED),"狭いウィンドウに戻って探索を続ける")
		_expect(root.size == Vector2i(800,540),"全画面から戻った後に狭いクライアントを維持する")
	_check_tile_mark("Tile_3_1","crate","アーカイブ")
	_check_tile_mark("Tile_1_1","return","帰還先")
	await _tile(3,1)
	await _confirm_first_chest()
	await _click("Return")
	_expect(game.position == Vector2i(1,1) and game.cycles == 1,"中継ノードで第1周期を終える")
	_check_resource_gauges()
	await _capture("deadline-after-return")
	await _click("Loadout")
	await _choose_part_family_for_item(_module_id("force"))
	await _click("Equip_%d" % _module_id("force"))
	await _choose_part_family_for_item(_module_id("actions"))
	await _click("Equip_%d" % _module_id("actions"))
	_check_loadout_capacity_bar("storage")
	await _click("LinesTab")
	_check_loadout_capacity_bar("tactical")
	await _click("PartsTab")
	await _capture("02-loadout")
	await _click("CloseLoadout")
	_expect(game.stats("sift").attack == int(game.data.characters.sift.attack + game.data.items.force.value) and game.stats("sift").triggers == int(game.data.base_trigger_slots + game.data.items.actions.value),"ノードで能力値とトリガー枠を組み替える")

	await _tile(2,1)
	await _battle(false)
	await _tile(3,1)
	_check_tile_mark("Tile_4_1","barrier","障害物")
	await _capture("map-barrier")
	await _click("Tile_4_1")
	_expect(game.opened.has(Vector2i(4,1)) and game.position == Vector2i(3,1),"障害物を選択しエネルギーで開通する")
	await _tile(4,1)
	await _tile(5,1)
	_check_tile_mark("Tile_6_1","site","未確保")
	await _facility_join("pulse",Vector2i(6,1),"BURST","観測ノード","過負荷")
	_check_tile_mark("Tile_1_1","base","接続済み")
	await _click("Active_pulse")
	var expected_recruit := start_used + int(tuning.items.force.cost + tuning.items.actions.cost
		+ tuning.facilities["6,1"].connection_cost + tuning.characters.pulse.cost + tuning.characters.pulse.skill_cost)
	var starting_reserves: int = tuning.starting_items.filter(func(item): return item.owner.is_empty()).size()
	expected_recruit += Capacity.storage_needed(tuning,game.reserve_count())-Capacity.storage_needed(tuning,starting_reserves)
	_expect(game.active.has("pulse") and game.used_capacity() == expected_recruit,"増力芯を残し、2ノードとBURSTに容量を配分する")
	_record_roster_marks()
	if display_probe or window_probe:
		await _capture_partial_capacity()
	await _capture("rings-crew")
	await _click("Member_pulse")
	await _click("LinesTab")
	await _select("Target_0",0)
	await _select("Action_0",game.available_actions("pulse").find("skill:surge"))
	_expect(game.protocols.pulse[0] == {"target":"enemy","action":"skill:surge"},"固有スキルを対象と組み合わせて最優先行に設定する")
	await _click("Member_sift")
	await _click("AddTrigger")
	_expect(_label("TriggerCount") == "トリガー  1 / 1","北経路のアーカイブのモジュールで回復トリガーを設定する")
	await _click("CloseLoadout")
	_check_resource_gauges()
	var held: Array = game.inventory.duplicate(true)
	await _click("Return")
	_expect(game.cycles == 2 and game.position == Vector2i(6,1) and game.inventory == held,"接続した観測ノードへ帰還しても予備品を保持する")
	_check_resource_gauges()
	await _capture("05-maintenance")

	var expedition := Expedition.new(game.seed)
	if not _expect(expedition.reach_ai(true,true),"新しい探索区画を経由して最終AIの手前に到達: " + str(expedition.errors)):
		quit(1)
		return
	game = expedition.game
	game.data.module_drops = {"one_percent":100,"two_percent":0}
	screen.game = game
	screen._render()
	await _frames()
	_expect(expedition.relays == game.data.facilities.size()-1 and expedition.acquisitions.has("coil") and expedition.elite_encounters > 0,
		"新区画のノード、新モジュール、強敵を一度の試走で確認する")
	_expect(game.active.size() == 3 and game.registered_base.x > 16,"3ユニットを稼働し、東のノードを帰還先にする")
	var ai_tile := screen.find_child("Tile_%d_%d" % [Expedition.AI.x,Expedition.AI.y],true,false) as Control
	_expect(ai_tile != null and ai_tile.accessibility_name.contains("旧人類 AI"),"地図で最終AIの現在地を確認できる")
	if not await _check_boss_confirmation():
		quit(1)
		return
	await _battle(true,true)
	_expect(game.completed,"ゲーム画面経由で旧人類 AI を停止する")
	_expect(_label("RunState") == "走破完了","決着表示が探索画面に残る")
	_check_resource_gauges()
	await _capture("08-complete")
	print("既定シード %d / 容量 %d/%d / 帰還 %d / 最終エネルギー %d / 接続 %d" % [game.seed,game.used_capacity(),game.total_capacity(),game.cycles,game.maintenance,game.connected_facilities.size()])
	for line in reports:
		print(line)
	await _check_wipe_details()
	await _check_escape_details()
	await _check_forced_return()
	await _check_storage_switches()
	await _check_field_recruitment()
	await _check_remote_node_disconnect()
	await _check_node_network_bar()
	await _reach_repair_facility()
	if window_probe:
		await _check_facility_map_states()
		await _check_three_member_hud()
	if display_probe:
		await _check_large_chest()
	await _check_depleted_recruitment()
	await _check_enemy_identity()
	await _check_pair_battle_log()
	await _check_battle_log_values()
	await _check_long_battle_log()
	for kind in ["attack","heal","guard","pass"]:
		_expect(checked_actions.has(kind),"行動者の紋を確認した行動: " + kind)
	if display_probe:
		await _check_marker_cues()
		await _check_skip_all_chest()
	if display_probe or window_probe:
		await _check_depleted_battle_rewards()
	await _check_guard_confirmation()
	await _check_coach_marks()
	await _check_new_weapon_tactical()
	await _check_unconnected_recruit_weapon()
	await _check_recruit_weapons_across_connection()
	print("起動画面から走破: " + ("失敗" if failed else "成功"))
	quit(int(failed))

# REQ-010-S03
func _check_boss_confirmation() -> bool:
	var game = screen.game
	var tile_id := "Tile_%d_%d" % [Expedition.AI.x,Expedition.AI.y]
	var before: int = game.maintenance
	var cycles: int = game.cycles
	var unit: String = game.active.pop_back()
	await _tile(Expedition.AI.x,Expedition.AI.y)
	if not _expect(screen.find_child("BossConfirmation",true,false) != null and game.combat == null,
		"最終AIのマスへの移動だけで交戦確認を開く"):
		return false
	_expect(screen.find_child("Interact",true,false) == null,"探索画面の右下に交戦ボタンを置かない")
	var fight := screen.find_child("ConfirmBoss",true,false) as Button
	_expect(fight != null and fight.disabled and _label("BossConfirmationText").contains("3体"),
		"稼働数が2体なら交戦を無効にし、必要数を知らせる")
	await _send_key(KEY_DOWN)
	_expect(game.position == Expedition.AI and game.combat == null and game.maintenance == before - game.move_cost(),
		"確認中は背後の移動を操作できない")
	await _click("DeclineBoss")
	_expect(screen.find_child("BossConfirmation",true,false) == null and game.combat == null and game.cycles == cycles,
		"見送りで探索に戻り、戦闘と帰還は発生しない")
	game.active.append(unit)
	await _click(tile_id)
	_expect(screen.find_child("BossConfirmation",true,false) != null and game.combat == null,
		"同じマスを押すと確認を開き直せる")
	if window_probe or display_probe:
		for dims in [Vector2i(800,540),Vector2i(1200,800)]:
			await _resize_for_probe(dims)
			_check_visible_controls(["BossConfirmation","DeclineBoss","ConfirmBoss"])
			await _capture("boss-confirmation-%dx%d" % [dims.x,dims.y])
	await _send_key(KEY_ESCAPE)
	_expect(screen.find_child("BossConfirmation",true,false) == null and game.combat == null,"Escは交戦を見送る")
	await _send_key(KEY_E)
	_expect(screen.find_child("BossConfirmation",true,false) != null and game.combat == null,"Eで交戦せず確認を開く")
	await _click("ConfirmBoss")
	return _expect(game.combat != null and game.combat.allies.size() == 3,"交戦するを選ぶと3体で戦闘を開始する")

# REQ-046-S01
func _check_boot_mark() -> bool:
	var mark: String = ProjectSettings.get_setting("application/boot_splash/image")
	var icon: String = ProjectSettings.get_setting("application/config/icon")
	return _expect(mark == "res://assets/branding/sift-startup.png" and icon == "res://assets/branding/sift-mark.png" \
		and ProjectSettings.get_setting("application/boot_splash/show_image") == true \
		and ProjectSettings.get_setting("application/boot_splash/bg_color").get_luminance() < 0.05 \
		and ResourceLoader.exists(mark) and Image.load_from_file(mark).get_size() == Vector2i(3840,2160),"起動画面は4K画像にし、アプリのアイコンは小型のマークを保つ")

# REQ-034-S01 / REQ-053-S01
func _check_startup_prologue() -> void:
	await _click("StartNewGame")
	if not _expect(screen.find_child("Prologue",true,false) != null,"起動時にプロローグを表示する"):
		return
	_expect(screen.game == null and screen.find_child("ResourceManager",true,false) == null
		and screen.find_child("Resources",true,false) == null,"プロローグを読むまで探索とリソース管理を表示しない")
	var paragraphs := [
		"西暦20XX年",
		"文明の維持を委ねられたAIは、合理性の果てに人類を不要と判断\n社会基盤は次々と機能を失い、人類の文明は崩壊した",
		"生存者は荒廃した環境に適応するために身体をモジュール化し、旧文明の資源にアクセスするために電脳化した",
		"ある日、廃墟の深部から発せられた奇妙な信号を受信する",
		"生存者たちは限られた資源を取捨選択しながら、その信号の発信源を目指す"
	]
	var shade := screen.find_child("Prologue",true,false) as TextureRect
	_expect(shade != null and shade.texture is GradientTexture2D
		and shade.find_children("*","PanelContainer",true,false).is_empty(),"プロローグも枠なしの物語画面で表示する")
	var title := screen.find_child("PrologueTitle",true,false) as TextureRect
	_expect(_is_sift_logo(title),"プロローグにSIFTのロゴを表示する")
	var visible_names := ["PrologueContinue","PrologueTitle"]
	for i in range(paragraphs.size()):
		var name := "PrologueParagraph%d" % i
		var label := screen.find_child(name,true,false) as Label
		if _expect(label != null,"プロローグの段落を表示する: " + name):
			_expect(label.text.replace("\n","") == paragraphs[i].replace("\n",""),"プロローグの文面を変えない: " + name)
			_expect(label.get_line_count() == label.text.split("\n").size(),"プロローグが意図しない位置で折り返さない: " + name)
		visible_names.append(name)
	_check_visible_controls(visible_names)
	var button := screen.find_child("PrologueContinue",true,false) as Button
	_expect(button != null and button.text == "OK","OKからプロローグを閉じる")
	await _send_key(KEY_RIGHT)
	_expect(screen.game == null,"プロローグは探索入力では終わらない")
	await _capture("00-prologue")
	await _click("PrologueContinue")
	_expect(screen.game != null and screen.find_child("Prologue",true,false) == null
		and screen.find_child("ResourceManager",true,false) == null,"プロローグの後は初期配分画面を挟まず探索へ進む")

# REQ-033-S01, REQ-033-S02, REQ-033-S03, REQ-034-S01
func _check_coach_marks() -> void:
	if window_probe:
		await _resize_for_probe(Vector2i(1200,800))
	screen.set("_coach_enabled",true)
	screen.call("_start")
	await _frames()
	_expect(screen.find_child("ResourceManager",true,false) == null,"起動時にリソース管理を開かない")
	await _verify_coach("map","coach-02-map")
	_expect(root.gui_get_focus_owner() == screen.find_child("CoachDone",true,false),"探索案内にキーボードフォーカスを移す")
	var initial: Vector2i = screen.game.position
	await _send_key(KEY_RIGHT)
	_expect(screen.game.position == initial,"案内中はマップの操作を止める")
	await _click("CoachDone")
	await _verify_coach("compute","coach-03-compute")
	await _send_key(KEY_RIGHT)
	_expect(screen.game.position == initial,"演算資源の案内も閉じるまで探索を始めない")
	await _click("CoachDone")
	await _verify_coach("capacity","coach-09-capacity")
	_check_capacity_notes()
	var graph_coach := screen.find_child("CoachOverlay",true,false) as Control
	var ring := screen.find_child("CapacityGauge",true,false) as Control
	var legend := screen.find_child("CapacityLegend",true,false) as Control
	if graph_coach != null and ring != null and legend != null:
		var highlight: Rect2 = graph_coach.call("highlight_rect")
		_expect(highlight.encloses(ring.get_global_rect()) and highlight.encloses(legend.get_global_rect()),"最後に右上の総容量グラフと凡例を強調する")
	await _send_key(KEY_RIGHT)
	_expect(screen.game.position == initial,"容量グラフの案内が終わるまで探索を始めない")
	await _click("CoachDone")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"3枚目で探索ガイドを終える")
	await _click("Resources")
	await _verify_coach("resources","coach-01-resources")
	await _send_key(KEY_ESCAPE)
	_expect(screen.find_child("CoachOverlay",true,false) != null,"Escで初回案内をスキップできない")
	await _click("CoachDone")
	await _click("CloseResources")
	await _click("Resources")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"手動での再表示では案内しない")
	await _click("CloseResources")
	await _check_editor_coaches()
	await _tile(2,1)
	await _verify_coach("battle","coach-04-battle")
	await create_timer(float(screen.game.data.normal_battle_seconds)+0.1).timeout
	_expect(screen.game.combat != null and screen.game.combat.history.is_empty(),"案内中は自動戦闘を進めない")
	await _click("CoachDone")
	await _verify_coach("retreat","coach-05-retreat")
	var retreat := screen.find_child("RetreatBattle",true,false) as Button
	var overlay := screen.find_child("CoachOverlay",true,false) as Control
	if not _expect(retreat != null and overlay != null,"逃走操作を独立して案内する"):
		return
	var hole: Rect2 = overlay.call("highlight_rect")
	_expect(hole.is_equal_approx(retreat.get_global_rect().grow(7.0)),"2枚目では逃走ボタンだけを強調する")
	await _mouse(retreat.get_global_rect().get_center())
	await _send_key(KEY_ESCAPE)
	screen.call("_process",float(screen.game.data.normal_battle_seconds)+0.1)
	_expect(screen.find_child("CoachOverlay",true,false) == overlay and screen.game.combat != null
		and screen.game.combat.history.is_empty(),"逃走案内を閉じるまでは逃走操作も自動戦闘も止める")
	await _click("CoachDone")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"逃走案内を閉じると交戦に進む")
	await _click("PauseBattle")
	for action in range(60):
		if screen.game.combat == null:
			break
		await _click("StepBattle")
	await _close_protocol_analysis()
	_expect(screen.find_child("CoachOverlay",true,false) == null,"戦闘結果にコーチマークを出さない")
	_expect(screen.find_child("ContinueBattle",true,false) != null,"戦闘結果では次へを直接選べる")
	await _capture("result-without-coach")
	await _click("ContinueBattle")
	_expect(screen.game.start_battle(["scout"],false),"同じ起動で次の戦闘を開始する")
	screen.call("_render")
	await _frames()
	_expect(screen.find_child("CoachOverlay",true,false) == null,"2回目の交戦ではどちらの案内も出さない")
	screen.call("_start")
	await _frames()
	_expect(screen.find_child("CoachOverlay",true,false) == null,"同じ起動内の再開始で確認済み案内を出さない")
	_expect(screen.find_child("Prologue",true,false) == null,"同じ起動内の再開始ではプロローグを表示しない")

# REQ-033-S03
func _check_editor_coaches() -> void:
	await _click("Facilities")
	await _verify_coach("nodes","coach-06-nodes")
	await _click("CoachDone")
	await _click("CloseFacilities")
	await _click("Facilities")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"ノード管理の再表示では案内しない")
	await _click("CloseFacilities")

	await _click("FieldUnit_sift")
	await _verify_coach("tactical","coach-07-tactical")
	_expect(root.gui_get_focus_owner() == screen.find_child("CoachDone",true,false),"直行した場合もフォーカスを案内に置く")
	await _click("CoachDone")
	await _click("CloseLoadout")
	await _click("Loadout")
	await _verify_coach("loadout","coach-08-loadout")
	await _click("CoachDone")
	await _click("LinesTab")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"タブから開き直しても案内を繰り返さない")
	await _click("PartsTab")
	_expect(screen.find_child("CoachOverlay",true,false) == null,"編成の案内も再表示しない")
	await _click("CloseLoadout")

# REQ-033-S01
func _verify_coach(key: String, capture_name: String) -> void:
	await _verify_coach_layout(key,capture_name)
	if window_probe:
		await _resize_for_probe(Vector2i(800,540))
		await _verify_coach_layout(key,capture_name + "-small")
		await _resize_for_probe(Vector2i(1200,800))

func _verify_coach_layout(key: String, capture_name: String) -> void:
	var overlay := screen.find_child("CoachOverlay",true,false) as Control
	if not _expect(overlay != null and str(overlay.get_meta("screen","")) == key,"画面ごとの案内を表示する: " + key):
		return
	var hole: Rect2 = overlay.call("highlight_rect")
	var panel := overlay.get_node("CoachCard") as Control
	var rim := panel.get_theme_stylebox("panel") as StyleBoxFlat
	var highlight: Variant = overlay.get("_outline")
	_expect(highlight is Color and highlight == rim.border_color
		and is_equal_approx(highlight.r,highlight.g) and is_equal_approx(highlight.g,highlight.b)
		and highlight.r < 0.35,"案内カードと注目枠を同じ暗いグレーで描く")
	_expect(hole.has_area() and not hole.intersects(panel.get_global_rect()),"案内カードで注目箇所を隠さない: " + key)
	_check_visible_controls(["CoachText","CoachDone"])
	var copy := overlay.find_child("CoachText",true,false) as Label
	if _expect(copy != null,"案内の本文がある: " + key):
		for paren in ["(",")","（","）"]:
			_expect(not copy.text.contains(paren),"案内にカッコ書きを含めない: " + key)
		var lines := copy.text.split("\n",false)
		if key == "resources":
			_expect(copy.text == "総容量を3用途に配分する\n接続済みノードで中周の境界を動かす\n増えた容量はストレージに入る",
				"リソース管理の案内は指定の3行で句点を付けない")
		elif key == "capacity":
			_expect(copy.text == "総容量のグラフで配分と使用量を確認できる","最後に総容量グラフの読み方を示す")
			_check_visible_controls(["BudgetGuide"])
		elif key == "map":
			_expect(copy.text == "明るい枠で示された隣のマスに進む\n信号の発信源を見つけることが目標",
				"探索の案内は移動方法と信号の発信源を探す目標を2行で示す")
		elif key == "compute":
			_expect(copy.text == "演算資源は敵対勢力やアーカイブから取得可能\nノード維持のため、指定周期内に一定数の確保が必要\n確保できない場合は予備品を失うことになる",
				"演算資源の取得方法、期限、不足時の説明を指定の3行で示す")
		elif key == "battle":
			_expect(copy.text == "戦闘は事前に設定したプロトコルとトリガーに従って自動で進む\n探索中は編成管理からいつでも設定を変えられる","交戦の1枚目は自動進行と調整を示す")
		elif key == "retreat":
			_expect(copy.text == "不利なときは「逃走」を試せる","交戦の2枚目は逃走だけを案内する")
		elif key == "loadout":
			_expect(copy.text == "左でユニットを選ぶ\n稼働の開始と配置変更は探索中いつでもできる\n待機への切替とギアなどの変更は接続済みノードだけ\nスキルモジュールは探索中でも接続・切断できる","稼働開始・待機・装備・例外のスキルと配置の操作条件を区別する")
		elif key == "tactical":
			_expect(copy.text == "分類と条件で対象を選び、行は上から順に判定\nトリガーは稼働中のみ設定でき、条件成立時に即発動\n設定は探索中いつでも変更できる\n行数や設定枠の変更は接続済みノードだけ","設定内容の編集と枠の変更を区別する")
		elif key == "nodes":
			_expect(copy.text == "確保済みノードの現地でネットワーク容量を使い接続\nノード上で他のノードの接続を解除\n帰還先は現在地の接続済みノードに変更できる","未接続で行う現地接続と接続済みで行う操作を区別する")
		_expect(not copy.text.contains("。"),"コーチマークに句点を付けない: " + key)
		_expect(copy.get_line_count() == lines.size(),"案内の文が途中で折り返さない: " + key)
	var buttons := overlay.find_children("*","Button",true,false)
	_expect(buttons.size() == 1 and (buttons.front() as Button).text == "OK","案内のボタンはOKだけにする")
	await _capture(capture_name)

# REQ-017-S01, REQ-017-S09
func _battle(inspect_result: bool, boss := false) -> void:
	var game = screen.game
	if not _expect(game.combat != null,"交戦画面を表示"):
		return
	var resources := screen.find_child("Resources",true,false) as Button
	await _mouse(resources.get_global_rect().get_center())
	_expect(screen.find_child("ResourceManager",true,false) == null and game.combat != null,
		"戦闘中は背後のリソース管理を開かない")
	_check_enemy_marks(game.combat.enemies)
	if reports.is_empty():
		await _check_normal_battle()
	else:
		await _click("PauseBattle")
		if boss:
			await _click("BattleSpeed")
			var speed := screen.find_child("BattleSpeed",true,false) as Button
			_expect(speed != null and speed.text == "標準速度","一時停止中に高速を選べる")
			await _click("BattleSpeed")
	if boss:
		_check_roster_marks("BattleCrest_")
	if boss and display_probe:
		await _probe_overlay_sizes("BattlePanel",["PauseBattle","StepBattle","BattleSpeed","RetreatBattle"],"combat")
		await _resize_for_probe(Vector2i(1280,640))
		_check_visible_controls(["PauseBattle","StepBattle"])
		await _round_trip("PauseBattle")
		await _capture("display-03-wide-combat")
	for index in range(150):
		if game.combat == null:
			break
		await _click("StepBattle")
		_check_latest_actor_crest()
		if boss and game.combat != null and not game.combat.history.is_empty():
			var latest: Dictionary = game.combat.history.back()
			if latest.get("source") == "trigger":
				_expect(_latest_log("Action").contains("トリガー") and _latest_log("Result") == "回復 +%d" % latest.heal,
					"トリガー回復を通常の行番号にせず効果とともに表示する")
				if not captured_trigger:
					await _capture("trigger-battle-1200x800")
					if window_probe:
						await _resize_for_probe(Vector2i(800,540))
						_check_visible_controls(["PauseBattle","StepBattle","BattleSpeed","LatestBattleEvent"])
						_check_battle_log_layout()
						await _capture("trigger-battle-800x540")
						await _resize_for_probe(Vector2i(1200,800))
					captured_trigger = true
		if index == 0 and boss:
			_expect(not _latest_log("Actor").is_empty() and not _latest_log("Target").is_empty()
				and not _latest_log("Action").is_empty() and _latest_log("Result").contains("ダメージ"),"交戦中に行動者、対象、行動と結果を別の列で表示する")
			await _capture("06-battle")
	if not _expect(game.combat == null and not game.summary.is_empty(),"戦闘が決着する"):
		return
	await _close_protocol_analysis()
	var report: Dictionary = game.summary
	_check_growth_rows(report)
	_expect(_label("BattleResult") == ("旧人類 AI 停止" if boss else "勝利"),"短い結果サマリーを表示")
	reports.append("%s / %dラウンド / 撃破 %d / 候補 %d / エネルギー %d + %d / トリガー %s" % [
		Combat.RESULTS[report.result],report.round,report.defeated.size(),game.loot.size(),report.battle_spend,report.after_spend,str(report.triggered)])
	if boss:
		var ranked: Array = report.get("ranked_actions",{}).get("sift",[])
		var label := Combat.trigger_condition_name(game.data) + " → 回復"
		var attacks := ranked.filter(func(row): return row.source == "protocol" and row.content.contains("絶断刀で攻撃"))
		var interrupts := ranked.filter(func(row): return row.source == "trigger" and row.content == label)
		_expect(captured_trigger and report.triggered.sift > 0 and attacks.size() == 1
			and interrupts.size() == 1 and interrupts[0].count == report.triggered.sift,
			"最終AI戦の行動表に実際に発動した条件と回復の回数を表示する")
	var count: int = game.loot.size()
	var inventory_before: int = game.inventory.size()
	_check_reward_list(count)
	_check_result_columns(count)
	_check_report_metrics(report)
	_check_initial_report_metrics()
	if display_probe and (boss or reports.size() == 1):
		await _capture("rewards-battle-%s" % ("boss" if boss else "first"))
	if boss and (display_probe or window_probe):
		await _resize_for_probe(Vector2i(800,540))
		_check_visible_controls(["BattleResult","ReportRound","ExpenseBreakdown","LootCount","ContinueBattle","ClaimAllLoot"])
		_check_result_columns(count)
		_check_initial_report_metrics()
		var rewards := screen.find_child("ReportRewardScroll",true,false) as ScrollContainer
		var last := screen.find_child("LootChoice_%d" % (count-1),true,false) as Button
		_expect(rewards != null and last != null and rewards.get_global_rect().encloses(last.get_global_rect()),
			"最小ウィンドウでも通常量の候補が見切れずに並ぶ")
		_check_initial_action_table()
		_check_battle_supply(report)
		await _capture("rewards-battle-narrow")
		await _resize_for_probe(Vector2i(1200,800))
		_check_visible_controls(["BattleResult","ReportRound","ExpenseBreakdown","LootCount","ContinueBattle","ClaimAllLoot"])
		_check_result_columns(count)
		_check_initial_report_metrics()
		_check_initial_action_table()
		_check_battle_supply(report)
		await _capture("rewards-battle-standard")
	if boss:
		await _click("LootChoice_0")
		_check_item_switch_focus(screen.find_child("LootChoice_0",true,false),"ContinueBattle")
		await _capture_focused_switch("rewards-battle-mixed")
		_expect(_label("LootCount") == "獲得候補 %d 個中 %d 個を取得予定" % [count,count-1],"ボス報酬を一操作で見送りにする")
		_expect(not game.completed,"報酬確定前は走破完了にしない")
	if boss:
		_check_battle_supply(report)
	if inspect_result:
		_expect(screen.find_child("BattleDetails",true,false) == null,"結果に詳細の切替操作がない")
		_expect(_label("ReportRound").contains("%02d ラウンド" % report.round),"結果にラウンド数を表示")
		_expect(_label("ExpenseBreakdown").contains("戦闘中回復 %d   /   戦後回復 %d   /   合計 %d" % [report.battle_spend,report.after_spend,report.total_spend]),"実際のエネルギー消費の内訳を表示")
		_expect(not _has_text("全行動ログ") and screen.find_child("LatestBattleEvent",true,false) == null,"結果詳細に戦闘ログを再掲しない")
		for heading in ["与ダメージ","被ダメージ","回復","行動の集計","種別","内容","回数"]:
			_expect(_has_text(heading),"結果詳細に「%s」を表示" % heading)
		if boss:
			_expect(_has_text("絶断刀で攻撃") and not _has_text("gear:1"),
				"結果のプロトコル集計で攻撃ギアの個体名を読める")
			_check_roster_marks("ReportCrest_")
			if window_probe:
				var list := screen.find_child("ReportScroll",true,false) as ScrollContainer
				var actions := screen.find_child("ReportActionTable_sift",true,false) as GridContainer
				list.ensure_control_visible(actions)
				await _frames()
				_expect(list.get_global_rect().encloses(actions.get_global_rect()),"結果から発動したトリガーの表に到達できる")
				await _capture("trigger-result-1200x800")
			if display_probe:
				await _probe_overlay_sizes("ReportPanel",["BattleResult","ExpenseBreakdown","LootCount","ContinueBattle"],"report")
				await _resize_for_probe(Vector2i(920,840))
				_check_visible_controls(["BattleResult","ExpenseBreakdown","LootCount","ContinueBattle"])
				await _round_trip("ContinueBattle")
				await _check_scroll_end("ReportScroll",false)
				await _capture("display-04-tall-result")
			await _capture("07-result")
	if boss:
		var first := screen.find_child("LootChoice_0",true,false) as Button
		_expect(first != null and first.text.is_empty() and not first.button_pressed,"統計へのスクロールとサイズ変更をまたいで選択を保つ")
	_expect(game.inventory.size() == inventory_before,"結果や一覧の表示だけで所持品を変更しない")
	var free: int = game.reserve_free()
	var take_all := boss and count <= free
	var taken := count if take_all else count - int(boss)
	if not take_all:
		for index in range(int(boss),count-free):
			await _click("LootChoice_%d" % index)
			taken -= 1
	var energy_before_claim: int = game.maintenance
	var cycles_before_claim: int = game.cycles
	await _click("ClaimAllLoot" if take_all else "ContinueBattle")
	if boss:
		if energy_before_claim == 0:
			_expect(game.position == game.registered_base and game.cycles == cycles_before_claim + 1
				and game.return_alert.get("available",-1) == 0
				and screen.find_child("DismissReturn",true,false) != null,
				"最終AIに勝利してエネルギーが0なら、獲得確定後に登録先へ帰還して通知する")
			await _click("DismissReturn")
			_expect(game.completed and game.cycles == cycles_before_claim + 1,
				"帰還通知を確認しても走破完了と経過周期を維持する")
		else:
			_expect(game.position == Expedition.AI and game.cycles == cycles_before_claim and game.return_alert.is_empty(),
				"最終AIに勝利してエネルギーが残れば、交戦地点で走破を完了する")
	var lost := 0
	if game.cycles != cycles_before_claim and game.compute_intake.get("cycle",-1) == game.cycles:
		lost = game.compute_intake.get("lost",[]).size()
	_expect(game.summary.is_empty() and game.loot.is_empty() and game.inventory.size() == inventory_before+taken-lost,
		"ストレージに合わせて戦闘報酬を一度で確定してから周期の取込を精算する")

# REQ-003-S02
func _confirm_first_chest() -> void:
	var game = screen.game
	var before: int = game.inventory.size()
	var reserves: int = game.reserve_count()
	var keys: Array = game.data.chests["3,1"]
	_check_reward_list(keys.size())
	_expect(_label("ArchiveTitle") == "アーカイブ","回収ダイアログの見出しもアーカイブを使う")
	for index in keys.size():
		_expect(_label("LootItem_%d" % index) == game.data.items[keys[index]].name,"固定アーカイブの各候補を表示する")
	_expect(_label("LootEffect_0").contains("攻撃") and _label("LootEffect_0").contains("容量"),"候補の効果と容量が読める")
	await _capture("rewards-chest-narrow")
	var switch := screen.find_child("LootChoice_1",true,false) as CheckButton
	_expect(not _label("RewardSpace").contains("全取得は見送り分"),"アーカイブの全取得に通常時の説明を出さない")
	var width := switch.size.x
	var first := screen.find_child("LootChoice_0",true,false) as CheckButton
	first.grab_focus()
	await _send_key(KEY_TAB)
	_check_item_switch_focus(switch,"ConfirmLoot")
	await _send_key(KEY_SPACE)
	_expect(not switch.button_pressed and switch.text.is_empty() and switch.has_focus() and switch.size.x == width,
		"アーカイブのスイッチをキーで切り替え、OFFは空ラベル、幅とフォーカスは維持する")
	_expect(game.inventory.size() == before and _label("LootCount").ends_with("%d 個を取得予定" % (keys.size()-1)),"見送りを切り替えても確定まで所持品を変更しない")
	await _capture_focused_switch("rewards-chest-mixed")
	await _click("LootChoice_1")
	await _click("ConfirmLoot")
	_expect(game.loot.is_empty() and _label("LootCount").is_empty() and game.inventory.size() == before+keys.size(),
		"次へ一度で選んだ候補を取得して探索へ戻る")
	_check_capacity_legend()
	_expect(game.reserve_count() == reserves+keys.size() and _label("CapacityRate_storage") ==
		"%d / %d" % [Capacity.total(game.module_usage())+int(game.storage_usage().stock),game.capacity_budget().storage],
		"取得した予備品を保存し、その保管負担をストレージの使用容量へ反映する")

# REQ-017-S07, REQ-017-S08
func _check_result_columns(count: int) -> void:
	var stats := screen.find_child("ReportScroll",true,false) as ScrollContainer
	var right := screen.find_child("ReportRewards",true,false) as Control
	if not _expect(stats != null and right != null,"結果を実績と獲得候補の2列にする"):
		return
	var left_box := stats.get_global_rect()
	var right_box := right.get_global_rect()
	_expect(left_box.end.x <= right_box.position.x and absf(left_box.position.y-right_box.position.y) <= 1.0,
		"結果の左に実績、右に獲得候補を置く")
	var team := stats.find_child("ReportTeam",true,false)
	var heading := stats.find_child("ReportActionsHeading",true,false)
	_expect(team != null and heading != null and team.get_parent() == heading.get_parent()
		and team.get_index() == 0 and heading.get_index() > team.get_index(),"クラスタ実績を左列の先頭、行動集計を下に置く")
	_expect(team != null and team.get_child(0).get_child(0) is Label and team.get_child(0).get_child(0).text == "実績","戦闘結果の見出しを実績と表示する")
	_check_report_actions(stats,screen.game.summary)
	var ids := ["LootCount","ContinueBattle"]
	if count > 0:
		_expect(not _label("RewardSpace").contains("全取得は見送り分"),"戦闘結果の全取得に通常時の説明を出さない")
		ids.append_array(["RewardStorage","ClaimAllLoot"])
		_expect(right.find_child("LootChoice_0",true,false) != null,"獲得候補は右列に置く")
	for id in ids:
		var control := right.find_child(id,true,false) as Control
		_expect(control != null and right_box.encloses(control.get_global_rect()),"右列で常に表示する: " + id)
	_check_visible_controls(["ReportScroll","ReportRewards","BattleResult","ExpenseBreakdown"] + ids)

# REQ-017-S07, REQ-003-S02
func _check_reward_list(count: int) -> void:
	_expect((screen.find_child("ClaimAllLoot",true,false) != null) == (count > 0),"候補がある結果でだけ全取得を表示する")
	if count == 0:
		_expect(_label("LootCount") == "獲得候補なし","報酬なしを結果で示す")
		return
	_expect(_label("LootCount") == "獲得候補 %d 個中 %d 個を取得予定" % [count,count],"獲得候補はすべて取得予定から始まる")
	for index in count:
		var button := screen.find_child("LootChoice_%d" % index,true,false) as CheckButton
		_expect(button != null and button.button_pressed and button.text == "取得" and not button.accessibility_name.is_empty(),"全候補の取得操作を同じ画面に出す")

# REQ-003-S01, REQ-021-S01
func _check_large_chest() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	game.data.chests["3,1"] = []
	game.data.chests["3,1"].resize(16)
	game.data.chests["3,1"].fill("force")
	await _tile(2,1)
	await _tile(3,1)
	_check_reward_list(16)
	var all := screen.find_child("ClaimAllLoot",true,false) as Button
	var next := screen.find_child("ConfirmLoot",true,false) as Button
	_expect(all.disabled and next.disabled and _label("RewardSpace").contains("ストレージが不足"),"候補が収まらないとき不足理由を表示し全取得と次へを無効にする")
	if display_probe:
		await _resize_for_probe(Vector2i(800,540))
		await _check_scroll_end("LootScroll")
		await _capture("storage-full-candidates")
		await _click("LootChoice_15")
		await _click("RewardStorage")
		await _click("Discard_3")
		_expect(_label("DiscardTarget") == "加速芯 を破棄する","破棄する個体を名前で確認する")
		await _capture("storage-confirmation")
		await _click("CloseStorage")
		_expect(game.reserve_count() == 2,"破棄確認を取消しても所持品を変更しない")
		await _click("Discard_3")
		await _click("ConfirmDiscard")
		await _click("CloseStorage")
		var last := screen.find_child("LootChoice_15",true,false) as Button
		_expect(last.text == "見送り" and game.reserve_count() == 1,"整理後も候補の個別選択を維持する")
		var free: int = game.reserve_free()
		for index in range(free,15):
			await _click("LootChoice_%d" % index)
		await _click("ConfirmLoot")
		_expect(game.reserve_count() == game.reserve_limit() and game.loot.is_empty(),"空きに合う個体だけをまとめて取得する")
		for point in [Vector2i(2,1),Vector2i(1,1),Vector2i(1,2),Vector2i(1,3),Vector2i(2,3),Vector2i(3,3)]:
			await _tile(point.x,point.y)
		for index in game.loot.size():
			await _click("LootChoice_%d" % index)
		await _click("ConfirmLoot")
		_expect(game.loot.is_empty() and game.reserve_free() == 0,"満杯でもすべて見送って探索を続けられる")

# REQ-001-S02, REQ-001-S04, REQ-071-S01
func _check_allocation_ui() -> void:
	var game = screen.game
	var supply: int = game.maintenance
	var limit: int = game.maintenance_limit()
	var slots: int = game.reserve_limit()
	var initial: Dictionary = game.capacity_budget()
	var loadout := screen.find_child("LoadoutPanel",true,false) as Control
	_expect(loadout.find_children("*","Label",true,false).all(func(label): return not label.text.begins_with("総容量")),
		"編成管理から総容量のグラフと数値を外す")
	_expect(screen.find_child("AllocationTab",true,false) == null,"編成管理に予算タブを置かない")
	await _click("CloseLoadout")
	if window_probe:
		await _resize_for_probe(Vector2i(800,540))
	var geometry := _map_geometry()
	await _click("Resources")
	var ring := screen.find_child("BudgetRing",true,false) as Control
	if not _expect(ring != null,"専用画面で予算の編集リングを開く"):
		return
	var used: Dictionary = game.module_usage()
	var connected: int = game.connection_capacity()
	var reserve_count: int = game.reserve_count()
	_check_budget_usage(initial,used,[supply,limit],[reserve_count,slots],connected)
	_check_allocation_flow(initial,[supply,limit],[reserve_count,slots],used,connected,true)
	var center := ring.get_global_rect().get_center()
	var starting := int(initial.maintenance)
	var capacity: int = game.total_capacity()
	var center_radius := minf(ring.size.x,ring.size.y)*0.5*CapacityRing.RADIUS_RATIOS[0]
	var inner := center + Vector2.from_angle(TAU*starting/capacity-PI*0.5)*center_radius
	_push_budget_button(inner,true)
	await _push_budget_motion(inner+Vector2(70,0),true)
	_push_budget_button(inner,false)
	_expect(_budget_value("maintenance") == starting,"内周では配分を変更しない")
	var handle := _budget_point(ring,0,starting)
	_push_budget_button(handle,true)
	await _push_budget_motion(_budget_point(ring,0,starting+8),true)
	_expect(_budget_value("maintenance") == starting+8 and game.capacity_budget() == initial,
		"中周のドラッグは適用前のプレビューにだけ反映する")
	var draft := initial.duplicate()
	draft.storage -= 8
	draft.maintenance += 8
	var expanded_limit := limit+8*int(game.data.maintenance_per_capacity)
	_check_budget_usage(draft,used,[expanded_limit,expanded_limit],[reserve_count,slots],connected)
	_check_allocation_flow(draft,[expanded_limit,expanded_limit],[reserve_count,slots],used,connected)
	var layers: Array = ring.call("sectors")
	_expect(layers[0].size() == 1 and layers[0][0].end == 1.0,"内周の総容量を維持する")
	await _push_budget_motion(handle,true)
	_expect(_budget_value("storage") == int(initial.storage),"ドラッグ中に戻すと開始時の配分に戻る")
	await _push_budget_motion(_budget_point(ring,0,starting/2),true)
	await _push_budget_motion(_budget_point(ring,0,0),true)
	_push_budget_button(center+Vector2(0,ring.size.y),false)
	await _push_budget_motion(_budget_point(ring,0,starting+8),false)
	_expect(_budget_value("maintenance") == game.budget_minimum().maintenance
		and _budget_value("storage")+_budget_value("maintenance") == initial.storage+starting
		and _budget_value("facility") == initial.facility,"リリース後は動かず、隣接2項目の合計と下限を保つ")
	await _drag_budget_value("maintenance",1)
	_expect(_budget_value("maintenance") == 1,"境界をドラッグして0の用途へ容量を戻す")
	await _check_touch_budget(ring,initial)
	for retired in ["hardware","software","skill","tactical","components","addon"]:
		_expect(screen.find_child("Budget_"+retired,true,false) == null,"旧区分の入力を表示しない: "+retired)
	_expect(not ring.get_tooltip(ring.size * 0.5).is_empty(), "リソース管理の予算グラフには説明を残す")
	var bounds := ["ResourceManager","BudgetRing","BudgetDashboard","BudgetLabel_storage","BudgetUsageChart_facility","BudgetMessage","ApplyBudget","CloseResources"]
	_check_visible_controls(bounds)

	if window_probe:
		_expect(root.size == Vector2i(800,540) and root.mode == Window.MODE_WINDOWED,"最小ウィンドウでドラッグと撮影を行う")
		await _capture("resource-manager-800x540")
		await _resize_for_probe(Vector2i(800,1000))
		_check_visible_controls(["ResourceManager","BudgetRing","ApplyBudget","CloseResources"])
		_check_budget_dashboard_layout(screen.find_child("BudgetDashboard",true,false))
		await _check_scroll_end("BudgetScroll",false)
		await _capture("resource-manager-portrait")
		await _resize_for_probe(Vector2i(800,540))
	await _send_key(KEY_ESCAPE)
	_expect(game.capacity_budget() == initial and _map_geometry() == geometry and screen.find_child("ResourceManager",true,false) == null,
		"Escで案を破棄し同じ地図へ戻る")

	game.maintenance -= game.move_cost()
	supply = game.maintenance
	await _click("Resources")
	await _drag_budget_value("maintenance",int(initial.maintenance)+1)
	await _click("CloseResources")
	_expect(game.capacity_budget() == initial,"戻るボタンでも案を破棄する")
	await _click("Resources")
	await _drag_budget_value("maintenance",int(initial.maintenance)+1)
	await _drag_budget_value("storage",int(initial.storage)+1)
	_expect(game.capacity_budget() == initial and game.reserve_limit() == slots
		and _budget_value("maintenance") == int(initial.maintenance)+1 and _budget_value("storage") == int(initial.storage)+1,
		"中円のドラッグで配分案だけを変更する")
	draft = initial.duplicate()
	draft.maintenance += 1
	draft.storage += 1
	draft.facility -= 2
	var draft_energy := [supply,limit+int(game.data.maintenance_per_capacity)]
	_check_budget_usage(draft,used,draft_energy,[reserve_count,slots+int(game.data.storage_per_capacity)],connected)
	var full_network := draft.duplicate()
	full_network.storage += int(draft.facility)-connected
	full_network.facility = connected
	await _drag_budget_value("storage",int(full_network.storage))
	var full_storage_limit := int(game.data.base_storage)+(int(full_network.storage)-Capacity.total(used))*int(game.data.storage_per_capacity)
	_check_budget_usage(full_network,used,draft_energy,[reserve_count,full_storage_limit],connected)
	await _drag_budget_value("storage",int(draft.storage))
	var pending_apply := screen.find_child("ApplyBudget",true,false) as Button
	_expect(_label("BudgetMessage").is_empty() and pending_apply != null and not pending_apply.disabled,
		"適用可能な変更は状態ラベルを出さず適用ボタンを有効にする")
	var pending_ring := screen.find_child("BudgetRing",true,false) as Control
	var pending_outer: Array = pending_ring.call("sectors")[2]
	var pending_share := float(int(initial.maintenance)+1)/int(game.total_capacity())*float(supply)/(limit+int(game.data.maintenance_per_capacity))
	_expect(pending_outer[0].kind == "remaining" and is_equal_approx(float(pending_outer[0].end),pending_share),
		"未適用のエネルギー配分案もリングで確認できる")
	await _click("ApplyBudget")
	_expect(game.maintenance == supply and game.maintenance_limit() == limit + int(game.data.maintenance_per_capacity)
		and game.reserve_limit() == slots + int(game.data.storage_per_capacity),"中円の予算適用で上限を変え、残量を補充しない")
	var draft_ring := screen.find_child("BudgetRing",true,false) as Control
	var outer: Array = draft_ring.call("sectors")[2]
	var energy_share := float(game.capacity_budget().maintenance)/int(game.total_capacity())*float(supply)/int(game.maintenance_limit())
	_expect(outer[0].kind == "remaining" and is_equal_approx(float(outer[0].end),energy_share),
		"外周の残量割合の分母も、新しい上限に変わる")
	await _capture("resource-limits-800x540")
	await _drag_budget_value("storage",0,int(game.budget_minimum().storage))
	_expect(_budget_value("storage") == game.budget_minimum().storage
		and game.reserve_limit() == slots+1,"保管済みの品を失う予算で止まり、実際の保管枠は維持する")
	await _click("CloseResources")
	await _click("Resources")
	var low := 3
	await _drag_budget_value("maintenance",low)
	await _click("ApplyBudget")
	_expect(game.capacity_budget().maintenance == low and game.maintenance == game.maintenance_limit(),
		"中円を縮めると残量を上限まで切り詰める")
	await _click("CloseResources")
	await _click("Loadout")
	await _check_over_capacity_preview()
	var spare_gear: int = game.grant("mesh")
	screen._render()
	await _frames()
	await _choose_part_family("armor_cut")
	var gear_cost := screen.find_child("PartCapacity_%d" % spare_gear,true,false) as Label
	var gear_button := screen.find_child("Equip_%d" % spare_gear,true,false) as Button
	_expect(gear_cost != null and gear_cost.get_theme_color("font_color") != screen.RED
		and gear_button != null and not gear_button.disabled and gear_button.tooltip_text.is_empty(),"3個目でも容量内なら枠不足を案内しない")
	await _click("Equip_%d" % spare_gear)
	_expect(game.module_instance(spare_gear).owner == "sift" and game.module_instance(1).owner == "sift"
		and game.module_instance(2).owner == "sift","編成画面から3個目を追加できる")
	await _capture("loadout-third-gear")
	await _click("Remove_%d" % spare_gear)
	await _click("CloseLoadout")

	await _click("Resources")
	await _drag_budget_value("maintenance",int(initial.maintenance))
	await _drag_budget_value("storage",int(initial.storage))
	await _click("ApplyBudget")
	_expect(game.capacity_budget() == initial and game.maintenance < game.maintenance_limit(),
		"予算を元に戻しても残量は増やさない")
	await _click("CloseResources")
	game.region_at(Vector2i(2,1)).chance = 0
	await _tile(2,1)
	await _click("Resources")
	_expect(_label("DetailValue_remaining") == str(int(game.maintenance)),
		"移動後の右端はセッションのエネルギー残量と一致する")
	await _click("CloseResources")
	await _click("Return")
	_expect(game.maintenance == limit,"帰還で中円の配分に対応する上限まで補充する")
	await _check_overlapping_budget_boundaries()
	screen._start()
	await _frames()
	await _click("Loadout")

# REQ-001-S04
func _check_overlapping_budget_boundaries() -> void:
	var game = screen.game
	var original: Dictionary = game.capacity_budget()
	# The normal starting loadout uses storage. Clear commitments in this fixture to exercise zero width.
	var inventory: Array = game.inventory.duplicate(true)
	var attributes: Dictionary = game.data.characters.sift.duplicate(true)
	game.inventory.clear()
	game.data.characters.sift.cost = 0
	game.data.characters.sift.skill_cost = 0
	await _click("Resources")
	var ring := screen.find_child("BudgetRing",true,false) as Control
	await _drag_budget_value("storage",0)
	var chart := screen.find_child("BudgetUsageChart_storage",true,false) as Control
	_expect((chart.get_node("UsagePercent") as Label).text == "—" and chart.call("segments").is_empty(),
		"共有容量が0ならダッシュと空弧を示す")
	var energy: int = int(original.maintenance)
	_expect((ring.call("boundary_point",0) as Vector2).distance_to(ring.call("boundary_point",1)) >= 18.0,
		"ゼロ幅で重なった2境界を分ける")
	await _drag_budget_value("storage",1)
	_expect(_budget_value("maintenance") == energy,"右境界はネットワークからストレージに移す")
	await _drag_budget_value("storage",0)
	await _drag_budget_value("maintenance",energy-1)
	_expect(_budget_value("storage") == 1 and _budget_value("facility") == int(original.storage)+int(original.facility),
		"左境界はエネルギーからストレージに移す")
	await _click("CloseResources")
	game.inventory = inventory
	game.data.characters.sift = attributes

# REQ-001-S04
func _check_resource_readonly() -> void:
	var game = screen.game
	var initial: Dictionary = game.capacity_budget()
	var position: Vector2i = game.position
	await _click("Resources")
	var ring := screen.find_child("BudgetRing",true,false) as Control
	var energy := screen.find_child("BudgetUsageChart_maintenance",true,false) as Control
	var apply := screen.find_child("ApplyBudget",true,false) as Button
	if not _expect(ring != null and energy != null and apply != null and apply.disabled,
		"接続外では資源の配分を閲覧できる"):
		return
	_expect(_label("BudgetMessage").contains("接続済みのノード"),"閲覧だけになる理由を表示する")
	var start := _budget_point(ring,0,initial.maintenance)
	_push_budget_button(start,true)
	await _push_budget_motion(_budget_point(ring,0,initial.maintenance+8),true)
	_push_budget_button(start,false)
	await _send_key(KEY_RIGHT)
	_expect(_budget_value("maintenance") == int(initial.maintenance) and game.capacity_budget() == initial
		and game.position == position,"閲覧ではリングも背後の地図も変更しない")
	if window_probe:
		await _capture("resource-manager-readonly")
	await _click("CloseResources")

func _budget_value(key: String) -> int:
	var ring := screen.find_child("BudgetRing",true,false) as Control
	for sector in ring.call("sectors")[CapacityRing.Layer.MIDDLE]:
		if sector.kind == key:
			return roundi((float(sector.end)-float(sector.start))*screen.game.total_capacity())
	return 0

func _budget_point(ring: Control, index: int, units: int) -> Vector2:
	var point: Vector2 = ring.call("boundary_point",index)
	var radius := point.distance_to(ring.size*0.5)
	var turn := float(units)/int(screen.game.total_capacity())
	return ring.get_global_rect().get_center()+Vector2.from_angle(TAU*turn-PI*0.5)*radius

func _push_budget_button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event,true)

func _push_budget_motion(point: Vector2, held: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event,true)
	await _frames()

func _drag_budget_value(key: String, amount: int, accepted := -1) -> void:
	var ring := screen.find_child("BudgetRing",true,false) as Control
	var index := Capacity.CATEGORIES.find(key)
	var start := 0
	for category in range(index+1):
		start += _budget_value(Capacity.CATEGORIES[category])
	var present := _budget_value(key)
	var end := start+amount-present
	var handle := _budget_point(ring,index,start)
	_push_budget_button(handle,true)
	await _push_budget_motion(_budget_point(ring,index,(start+end)*0.5),true)
	var final := _budget_point(ring,index,end)
	await _push_budget_motion(final,true)
	_push_budget_button(final,false)
	await _frames()
	var expected := amount if accepted < 0 else accepted
	_expect(_budget_value(key) == expected,"境界ドラッグの配分 %s は %d" % [key,expected])

func _check_touch_budget(ring: Control, initial: Dictionary) -> void:
	var budget_before := _budget_value("maintenance")
	var start := _budget_point(ring,0,budget_before)
	var end := _budget_point(ring,0,budget_before+3)
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.position = start
	touch.pressed = true
	root.push_input(touch,true)
	var drag := InputEventScreenDrag.new()
	drag.index = touch.index
	drag.position = end
	drag.relative = end-start
	root.push_input(drag,true)
	touch = touch.duplicate()
	touch.pressed = false
	touch.position = end
	root.push_input(touch,true)
	await _frames()
	_expect(_budget_value("maintenance") == budget_before+3 and screen.game.capacity_budget() == initial,
		"指のドラッグでも配分案だけを変える")

# REQ-023-S01
func _check_normal_battle() -> void:
	var game = screen.game
	var interval := float(game.data.normal_battle_seconds)
	await _frames()
	var start := screen.find_child("BattleLogStart",true,false) as Label
	var panel := screen.find_child("BattlePanel",true,false) as Control
	var start_x := start.get_global_rect().position.x - panel.get_global_rect().position.x if start != null else -1.0
	_expect(start != null and start.get_parent().get_parent().find_child("BattleActorCrest",true,false) == null,"交戦開始は紋を描かず同じ欄を使う")
	var previous := 0
	var last_ms := Time.get_ticks_msec()
	var deadline := last_ms + 12000
	var measured: Array[int] = []
	var decided := false
	_expect(interval >= 1.0,"通常速度を1秒以上の表示間隔にする")
	while game.combat != null and Time.get_ticks_msec() < deadline:
		await process_frame
		if game.combat != null and not game.combat.result.is_empty():
			decided = true
			screen.set_process(false)
			_expect(_latest_log("Result").contains("ダメージ"),"決着後も最後の行が残る")
		if game.combat == null or game.combat.history.size() == previous:
			continue
		previous = game.combat.history.size()
		var now := Time.get_ticks_msec()
		measured.append(now - last_ms)
		last_ms = now
		_expect(_latest_log("Result").contains("ダメージ"),"自動実行の最新行を末尾に表示する")
		_check_attack_cue(previous - 1)
		_check_latest_actor_crest()
		if previous == 1:
			await _frames()
			var headline := screen.find_child("LatestBattleEvent",true,false) as Control
			panel = screen.find_child("BattlePanel",true,false) as Control
			_expect(headline != null and is_equal_approx(headline.get_global_rect().position.x-panel.get_global_rect().position.x,start_x),
				"交戦開始と実行行の本文位置が戦闘欄の中で一致する")
			_expect(not _has_text("瀕死の味方なし") and not _has_text("不成立"),"読み飛ばした条件は戦闘中に表示しない")
		elif previous == 3:
			await _frames()
			_check_battle_log_layout()
			await _capture("field-latest-action")
		if decided:
			break
	_expect(decided and previous == 3,"最初の交戦を通常速度で最後まで自動進行する")
	if decided:
		# 描画負荷に左右されないよう、決着後の待ちだけフレーム時間を指定する。
		screen._clock = 0.0
		screen._fast = true
		const SAMPLE_STEP := 0.01
		screen._process(Main.BATTLE_RESULT_HOLD_SECONDS - SAMPLE_STEP)
		_expect(game.combat != null and screen.find_child("BattleResult",true,false) == null,
			"決着時に高速へ切り替えても最後のログを読む間を保つ")
		screen._process(SAMPLE_STEP * 2.0)
		_expect(game.combat == null and screen.find_child("BattleResult",true,false) is Label,
			"決着後の保持が終われば次の通常行動を待たずに結果を表示する")
		screen._fast = false
		screen.set_process(true)
		await _frames()
	for elapsed in measured:
		_expect(elapsed >= interval * 1000.0 - 110.0,"通常の行動間隔を確保する: %d ms" % elapsed)
	print("通常速度の表示間隔 %s ms、決着後の保持 %.2f 秒" % [measured,Main.BATTLE_RESULT_HOLD_SECONDS])

# REQ-008-S01, REQ-008-S02, REQ-008-S03, REQ-019-S01
# REQ-029-S01
func _facility_join(key: String, site: Vector2i, name: String, facility: String, skill: String) -> void:
	var game = screen.game
	var before: Vector2i = game.registered_base
	var cost: int = game.facility_cost(site)
	var initial_capacity: int = game.used_capacity()
	var budget: Dictionary = game.capacity_budget()
	var total_before := Capacity.total(budget)
	var gain := int(game.data.recruit_capacity_bonus)
	var starter: String = game.data.characters[key].get("starting_weapon","")
	var used_after := initial_capacity + int(game.data.items[starter].cost if not starter.is_empty() else 0)
	var target := screen.find_child("Tile_%d_%d" % [site.x,site.y],true,false) as Button
	_expect(target != null and target.accessibility_name.contains("加入  %s（%s）" % [name,skill])
		and target.accessibility_name.contains("帰還先 " + game.base_name(before))
		and target.accessibility_name.contains("別途登録")
		and target.accessibility_name.contains("容量 %d" % cost),"移動前に加入、帰還先と接続容量を読み上げ名で確認する")
	_expect(not game.recruited.has(key) and not game.owned_facilities.has(site),"表示だけで加入や確保をしない")
	var original := await _measure_facility_layouts(key,"before-entry")
	await _click("Tile_%d_%d" % [site.x,site.y])
	if key == "pulse":
		# REQ-008-S06
		var wave: Node = screen.find_child("NodeArrivalSonar",true,false)
		_expect(screen.find_child("RecruitmentPanel",true,false) == null and wave != null,
			"輪の間は加入通知を開かない")
		screen._tile(site+Vector2i.LEFT)
		screen._render()
		_expect(game.position == site and screen.find_child("RecruitmentPanel",true,false) == null
			and wave == screen.find_child("NodeArrivalSonar",true,false),
			"連打や地図の再描画で移動や通知の先行を起こさない")
		if is_instance_valid(wave):
			wave.set_process(false)
			wave.set("_elapsed",0.0)
			wave.call("_process",1.86)
			await _frames()
			_expect(is_instance_valid(wave) and screen.find_child("RecruitmentPanel",true,false) == null,
				"従来の演出時間を過ぎても余韻が終わるまでは加入通知を開かない")
	await _finish_arrival()
	_expect(game.registered_base == before and game.recruited.has(key) and game.owned_facilities.has(site)
		and not game.connected_facilities.has(site) and game.used_capacity() == used_after,"到着で加入し、装備分のみ容量を使い、接続と帰還先は変更しない")
	_expect(_label("ConfirmedFacility") == "%sを確保" % facility,"確保したノード名を通知する")
	_expect(_has_text("ユニットが加入"),"加入通知ではユニットと表示する")
	_expect(_label("JoinedMember") == "%s（%s）" % [name,skill],"確保直後にユニットの名前と固有スキルを表示する")
	_expect(_crest_shape("JoinedCrest") == Crest.shape_for(key,Crest.Kind.UNIT),"加入したユニットの紋を表示する")
	_expect(_label("JoinedCapacity") == "総容量 +%d" % gain
		and _label("CapacityReading") == str(total_before+gain) and game.used_capacity() == used_after,
		"加入の増加量と更新された総容量を同時に表示する")
	await _capture("recruit-capacity-" + key)
	var showing := await _measure_facility_layouts(key,"notice")
	_expect(showing == original,"加入通知を開いても同一寸法で枠、グリッド、マスを維持する")
	await _send_key(KEY_LEFT)
	await _send_key(KEY_E)
	await _send_key(KEY_I)
	var notice := screen.find_child("RecruitmentPanel",true,false) as Control
	await _mouse(notice.get_global_rect().position + Vector2(8,8))
	_expect(game.position == site and game.registered_base == before and _label("JoinedMember").contains(name)
		and screen.find_child("CloseLoadout",true,false) == null,"通知内の操作とキーボードで背後を操作できない")
	if key == "pulse":
		await _check_joining_tactical(key)
	else:
		var cycles_before_close: int = game.cycles
		await _mouse(Vector2(4,4))
		_expect(_label("JoinedMember").is_empty() and game.position == site and game.cycles == cycles_before_close,
			"加入通知の外側は閉じるだけで背後を操作しない")
	var closed := await _measure_facility_layouts(key,"closed")
	_expect(closed == original,"通知を閉じても地図の配置とセル寸法を維持する")
	_expect(screen.find_child("Interact",true,false) == null and not game.can_edit("gear"),"未接続ノードでは登録とHW変更を制限する")
	var before_maintenance: int = game.maintenance
	var before_cycles: int = game.cycles
	if window_probe and key == "pulse":
		_check_field_tools()
		await _capture("field-facility-toolbar-800x540")
	await _click("Facilities")
	_expect((screen.find_child("CloseFacilities",true,false) as Button).text == "閉じる","ノード管理を閉じる表記を揃える")
	_expect(_label("FacilityRegistrationHint").is_empty() and screen.find_child("FacilityHeaderGap",true,false) != null
		and _label("FacilityCost_%d_%d" % [site.x,site.y]) == "容量 %d" % cost,
		"ノードの説明は容量だけとし、上に空行分の余白を置く")
	var register_id := "FacilityRegister_%d_%d" % [site.x,site.y]
	var unavailable := screen.find_child(register_id,true,false) as Button
	_expect(unavailable != null and unavailable.disabled,"未接続のノードは登録できない")
	var connect := "FacilityConnect_%d_%d" % [site.x,site.y]
	_check_visible_controls(["FacilityPanel",connect,"CloseFacilities"])
	var panel := screen.find_child("FacilityPanel",true,false) as PanelContainer
	var header := panel.get_child(0).get_children().filter(func(child): return child is Label)
	_expect(header.map(func(label: Label): return label.text) == ["ノード管理"],"ノード管理の上部には件数や容量の集計を置かない")
	if key == "pulse":
		await _capture("ux-facility")
	if window_probe and key == "pulse":
		for dims in [Vector2i(800,540),Vector2i(1200,800)]:
			await _resize_for_probe(dims)
			_check_visible_controls(["FacilityPanel",connect,"CloseFacilities"])
			await _capture("facility-operations-%dx%d" % [dims.x,dims.y])
		await _resize_for_probe(Vector2i(800,540))
	await _click(connect)
	_expect(game.used_capacity() == used_after + cost and game.connected_facilities.has(site) and game.registered_base == before
		and game.maintenance == before_maintenance and game.cycles == before_cycles,"接続を選んだときだけ容量を使う")
	var locked := screen.find_child("FacilityDisconnect_%d_%d" % [before.x,before.y],true,false) as Button
	_expect(locked != null and locked.disabled and locked.tooltip_text.contains("帰還先に登録中"),"ノード管理で登録先の解除が使えない理由を表示する")
	await _click("CloseFacilities")
	await _send_key(KEY_E)
	_expect(screen.find_child("FacilityPanel",true,false) != null and game.registered_base == before,
		"Eはノード管理を開くだけで、帰還先を変えない")
	await _click("CloseFacilities")
	await _tile(site.x,site.y)
	_expect(screen.find_child("FacilityPanel",true,false) != null and game.registered_base == before,
		"現在地のマスでもノード管理を開くだけで、帰還先を変えない")
	var register := screen.find_child(register_id,true,false) as CheckButton
	_expect(register != null and not register.disabled and not register.button_pressed and register.text.is_empty()
		and register.get_parent().get_index() == register.get_parent().get_parent().get_child_count()-1,
		"接続後、そのままノード管理から帰還先に登録できる")
	if register != null:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			_expect(register.get_theme_stylebox(state) is StyleBoxEmpty,
				"帰還先の文字とスイッチを囲む枠や背景を描かない: " + state)
	if key == "pulse":
		await _capture("SIFT-network-registration")
	await _click(register_id)
	register = screen.find_child(register_id,true,false) as CheckButton
	var former := screen.find_child("FacilityRegister_%d_%d" % [before.x,before.y],true,false) as CheckButton
	var return_caption := screen.find_child("FacilityReturnLabel_%d_%d" % [site.x,site.y],true,false) as Label
	_expect(register != null and register.button_pressed and register.disabled and register.text.is_empty()
		and former != null and not former.button_pressed and former.text.is_empty()
		and is_equal_approx(register.global_position.x,former.global_position.x),
		"新しい帰還先だけをオンにし、各行のスイッチ位置を揃える")
	_expect(return_caption != null and return_caption.text == "帰還先"
		and return_caption.global_position.x >= register.get_global_rect().end.x
		and _label("FacilityReturnLabel_%d_%d" % [before.x,before.y]).is_empty(),
		"オンのスイッチの右にだけ帰還先と表示する")
	await _click("CloseFacilities")
	_expect(screen.find_child("Interact",true,false) == null,"登録ボタンを探索画面に置かない")
	_expect(game.registered_base == site and screen.find_child("RegisteredBase",true,false) == null,
		"帰還先を更新し、地図で確認する")
	_check_tile_mark("Tile_%d_%d" % [site.x,site.y],"current","帰還先")
	var registered := await _measure_facility_layouts(key,"registered")
	_expect(registered == original,"帰還先を登録しても地図の配置とセル寸法を維持する")
	await _click("Loadout")
	_expect((screen.find_child("CloseLoadout",true,false) as Button).text == "閉じる","編成管理を閉じる表記を揃える")
	var member := screen.find_child("Member_" + key,true,false) as Button
	_expect(member != null and member.text == name and not _crest_shape("RosterCrest_" + key).is_empty(),"新メンバーが編成画面に名前と紋で並ぶ: " + name)

func _measure_facility_layouts(key: String, phase: String) -> Dictionary:
	var measurements := {}
	if not display_probe and not window_probe:
		await _frames()
		measurements[root.size] = _map_geometry()
		return measurements
	for dims in [Vector2i(1200,800),Vector2i(800,540)]:
		await _resize_for_probe(dims)
		measurements[root.size] = _map_geometry()
		await _capture("arrival-%s-%s-%dx%d" % [key,phase,dims.x,dims.y])
	if display_probe and key == "pulse":
		root.mode = Window.MODE_FULLSCREEN
		_expect(await _wait_for_display(Window.MODE_FULLSCREEN),"加入の段階を全画面で測定できる")
		measurements[root.size] = _map_geometry()
		await _capture("arrival-%s-%s-fullscreen" % [key,phase])
		root.mode = Window.MODE_WINDOWED
		_expect(await _wait_for_display(Window.MODE_WINDOWED),"同じウィンドウ寸法に戻る")
		_expect(root.size == Vector2i(800,540),"加入の測定後に最小サイズへ戻る")
	_check_facility_tile()
	if phase == "notice":
		_check_visible_controls(["JoinedCrest","JoinedMember","DismissRecruitment"])
		_check_join_text("JoinedMember",key)
	print("地図実測 %s / %s / %s" % [key,phase,measurements])
	return measurements

func _map_geometry() -> Array:
	var values: Array = []
	for id in ["MapPanel","MapArea","MapGrid","Tile_0_0"]:
		var control := screen.find_child(id,true,false) as Control
		values.append(control.get_global_rect() if id in ["MapPanel","MapArea"] else control.get_global_rect().size)
	return values

# REQ-022-S01
func _check_facility_tile() -> void:
	var point: Vector2i = screen.game.position
	var current := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	var map := screen.find_child("MapArea",true,false) as Control
	_expect(current != null and map != null and map.get_global_rect().encloses(current.get_global_rect()),
		"ノードの表示を出していても現在地のマスに到達できる")
	if current != null:
		_expect(is_equal_approx(current.size.x,current.size.y),"ノードの表示を出していてもマスが正方形")
		_expect(current.get_global_rect().get_center().distance_to(map.get_global_rect().get_center()) < 1.0,"移動や帰還後も現在地が地図の中央")

# REQ-008-S03
func _check_join_text(identifier: String, key: String) -> void:
	var label := screen.find_child(identifier,true,false) as Label
	if not _expect(label != null,"加入表示が存在する: " + key):
		return
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var natural := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size)
	print("加入ラベル %s / %s / %s / 論理幅 %.1fpx / 一行に必要 %.1fpx / 行 %d" % [key,identifier,root.size,label.size.x,natural.x,label.get_line_count()])
	_expect(label.size.x >= natural.x and label.get_line_count() == 1 and label.get_visible_line_count() == 1,"加入するユニットの名前と固有スキルを一行で表示する: " + key)

# REQ-003-S08, REQ-087-S01, REQ-087-S02
func _check_reserve_categories(weapon: int, variant: int, armor: int) -> void:
	var tabs := screen.find_child("ReserveFamilyTabs",true,false) as TabBar
	_expect(screen.find_child("ReserveFamilyGroup",true,false) is Button,"予備品に大分類ボタンを表示する")
	if not _expect(tabs != null,"編成管理と同じ予備品の分類タブを出す"):
		return
	var navigation := screen.find_child("ReserveFamilyNavigation",true,false) as ModuleFamilyNavigator
	if not _expect(navigation != null and navigation.groups == {"cut":["blade"],"armor":["armor_cut"],
			"support":["drive"],"expansion":["control_memory"]},"予備品がある種類だけを大分類に分ける"):
		return
	var all := ["a","b","c","d"]
	var widths := {"a":50,"b":50,"c":50,"d":50}
	_expect(ModuleFamilyNavigator.fit_tabs(all,widths,"d",150,40) == ["a","d"]
		and ModuleFamilyNavigator.fit_tabs(all,widths,"d",200,40) == all,
		"狭いときは選択中を残してあふれる種類だけ省き、広いときは全部のタブを出す")
	await _select_reserve_category(weapon)
	_expect(navigation.selected_family == "blade" and not tabs.scrolling_enabled,
		"選択した大分類の種類を、横移動なしのタブとして表示する")
	_expect(_label("PartPowerHeading_%d" % weapon) == "攻撃" and _label("PartPowerBase_%d" % weapon) == "5"
		and _label("ReserveSuccess_%d" % weapon) == "成功率 98%","武器の攻撃値と成功率を補正なしで比較する")
	var shared := _label("ReserveProfile_blade")
	var standard := _label("ReserveVariant_%d" % weapon)
	var dual := _label("ReserveVariant_%d" % variant)
	_expect(shared == "属性: 切断・範囲: 単体" and not standard.contains("属性") and not dual.contains("範囲")
		and standard.begins_with("回数: 1") and dual.begins_with("回数: 2"),
		"共通する固定項目は先頭にだけ表示し、個体差のある回数は各行に表示する")
	var attack := screen.find_child("ReserveAttack_%d" % weapon,true,false) as Control
	var success := screen.find_child("ReserveSuccess_%d" % weapon,true,false) as Label
	var overview := screen.find_child("ReserveOverview_%d" % weapon,true,false) as Label
	_expect(attack != null and success != null and overview != null
		and overview.text == "効果 なし  ·  容量 4" and overview.get_line_count() == 1
		and attack.get_parent() == overview.get_parent() and success.get_parent() == overview.get_parent()
		and attack.get_global_rect().position.x < success.get_global_rect().position.x
		and success.get_global_rect().position.x < overview.get_global_rect().position.x,
		"右側の同じ行に攻撃、成功率、効果、容量をこの順で表示する")
	var variant_summary := screen.find_child("ReserveOverview_%d" % variant,true,false) as Control
	var variant_switch := screen.find_child("Discard_%d" % variant,true,false) as Control
	_expect(variant_summary != null and variant_switch != null
		and is_equal_approx(variant_summary.get_global_rect().get_center().y,variant_switch.get_global_rect().get_center().y),
		"個体差の説明が下にあってもスイッチの中心が性能の行と揃う")
	var other := screen.find_child("Discard_%d" % armor,true,false) as Control
	_expect(other == null or not other.is_visible_in_tree(),"別の分類の操作は表示しない")
	await _select_reserve_category(armor)
	_expect(_label("ReservePower_%d" % armor) == "防御 +2"
		and _label("ReserveOverview_%d" % armor).contains("容量 4"),"防具の防御値と容量を表示する")
	await _select_reserve_category(3)

func _select_reserve_category(id: int) -> void:
	var game = screen.game
	var instance: Dictionary = {}
	for item in game.inventory:
		if int(item.id) == id:
			instance = item
			break
	if instance.is_empty():
		return
	var family := Main.Collections.module_family(game.data.items[instance.key],Main.Collections.module_family_names(game.data))
	await _select_nav_family("Reserve",family)

func _select_nav_family(prefix: String, family: String) -> void:
	var nav := screen.find_child(prefix+"FamilyNavigation",true,false) as ModuleFamilyNavigator
	if not _expect(nav != null,"分類ナビゲーションがある: " + prefix):
		return
	var group := nav.category_for_family(family)
	if not _expect(not group.is_empty(),"種類の所属がある: " + family):
		return
	if nav.selected_group != group:
		await _click(prefix+"FamilyGroup")
		_expect(screen.find_child("ProtocolPickerTitle",true,false) == null,"大分類のメニューには見出しを出さない")
		await _choose_navigation_option(group)
		nav = screen.find_child(prefix+"FamilyNavigation",true,false) as ModuleFamilyNavigator
	if nav == null or nav.selected_family == family:
		return
	var tabs := screen.find_child(prefix+"FamilyTabs",true,false) as TabBar
	for index in tabs.tab_count:
		if tabs.get_tab_metadata(index) == family:
			tabs.current_tab = index
			await _frames()
			return
	await _click(prefix+"FamilyOverflow")
	await _choose_navigation_option(family)

func _choose_navigation_option(value: String) -> void:
	var picker := screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
	if not _expect(picker != null,"分類一覧を開く"):
		return
	for option in picker.find_children("*","Button",true,false):
		if option.get_meta("picker_value","") == value:
			await _click(String(option.name))
			return
	_expect(false,"一覧から種類を選べる: " + value)

# REQ-003-S04, REQ-003-S06, REQ-003-S07, REQ-003-S08
func _check_storage_switches() -> void:
	screen._start()
	await _frames()
	if window_probe:
		await _resize_for_probe(Vector2i(800,540))
	var game = screen.game
	game.grant("clock")
	var weapon: int = game.grant("cutter")
	var variant_item: Dictionary = game.data.items.cutter.duplicate(true)
	variant_item.weapon.hits = 2
	game.data.items["reserve_test_dual_cutter"] = variant_item
	var variant: int = game.grant("reserve_test_dual_cutter")
	var armor: int = game.grant("mesh")
	var held: Array = game.inventory.duplicate(true)
	await _click("Loadout")
	await _click("PartsStorage")
	await _check_reserve_categories(weapon,variant,armor)
	var cell := screen.find_child("Discard_3",true,false) as CheckButton
	var memory := screen.find_child("Discard_4",true,false) as CheckButton
	var summary := screen.find_child("ReserveOverview_3",true,false) as Label
	_expect(summary != null and summary.text.contains("容量") and summary.text.contains("速度 +")
		and summary.get_theme_color("font_color") == Main.MUTED,"予備品の効果と容量を灰色で表示する")
	_expect(cell != null and memory != null and not cell.button_pressed and cell.text.is_empty()
		and screen.find_child("Discard_1",true,false) == null,"予備だけをOFFの整理スイッチで表示する")
	await _click("Discard_3")
	_expect(cell.button_pressed and cell.text == "破棄" and not memory.button_pressed and game.inventory == held,
		"破棄をONにしても所持品を変えない")
	_check_item_switch_focus(cell,"ConfirmDiscard")
	await _capture_focused_switch("storage-discard-mixed")
	await _click("Discard_4")
	_expect(cell.button_pressed and memory.button_pressed and _label("DiscardTarget") == "2 個を破棄する"
		and game.inventory == held,"別の個体も選択でき、確定までは所持品が変わらない")
	await _click("Discard_3")
	_expect(not cell.button_pressed and memory.button_pressed and _label("DiscardTarget") == "手順拡張 を破棄する",
		"個別解除は他の候補を維持する")
	await _click("Discard_3")
	await _send_key(KEY_ESCAPE)
	cell = screen.find_child("Discard_3",true,false) as CheckButton
	memory = screen.find_child("Discard_4",true,false) as CheckButton
	_expect(cell != null and not cell.button_pressed and memory != null and not memory.button_pressed
		and memory.text.is_empty() and game.inventory == held,"Escで全部の候補を取り消して所持品を保つ")
	await _click("Discard_3")
	await _click("Discard_4")
	await _click("ConfirmDiscard")
	_expect(game.inventory == held.filter(func(item): return item.id not in [3,4]),
		"明示確定を選ぶと選択した予備だけをすべて破棄する")
	await _click("CloseStorage")
	await _click("CloseLoadout")

# REQ-002-S02
# REQ-028-S02
func _check_field_recruitment() -> void:
	screen._start()
	NearRecruit.apply(screen.game.data)
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	if window_probe:
		await _resize_for_probe(Vector2i(1200,800))
	await _tile(2,1)
	await _tile(3,1)
	await _click("ConfirmLoot")
	await _click("Tile_4_1")
	for x in range(4,7):
		await _tile(x,1)
	await _click("DismissRecruitment")
	await _tile(5,1)
	_expect(game.recruited.has("pulse") and game.active == ["sift"] and game.position == Vector2i(5,1),
		"加入通知を閉じてノードを離れても、手動で加えるまで待機する")
	var max_party: int = game.data.max_party
	game.data.max_party = game.active.size()
	await _click("Loadout")
	var full := screen.find_child("Active_pulse",true,false) as Button
	_expect(full != null and full.disabled and full.tooltip_text.contains("最大"),"満員の編成管理では追加を無効にして理由を示す")
	await _click("CloseLoadout")
	game.data.max_party = max_party
	await _click("Loadout")
	var entry := screen.find_child("Active_pulse",true,false) as CheckButton
	if not _expect(entry != null and not entry.disabled and not entry.button_pressed and _label("SortieLabel_pulse").is_empty(),"探索先の編成管理から加入済みユニットを追加できる"):
		await _click("CloseLoadout")
		return
	_check_roster_comparison()
	await _check_roster_levels()
	# REQ-042-S02
	_check_roster_selection("sift","pulse","GLITCH")
	var crest := screen.find_child("RosterCrest_pulse",true,false) as Control
	await _mouse(crest.get_global_rect().get_center())
	_check_roster_selection("pulse","sift","BURST")
	await _click("Member_sift")
	var chart := screen.find_child("RosterStats_pulse",true,false) as Control
	await _mouse(chart.get_global_rect().get_center())
	_check_roster_selection("pulse","sift","BURST")
	_expect(game.active == ["sift"],"待機ユニットを選んでも稼働は切り替わらない")
	await _capture("roster-selected-waiting-unit")
	await _click("Member_sift")
	_check_roster_selection("sift","pulse","GLITCH")
	_check_visible_controls(["Active_sift","Active_pulse","CloseLoadout"])
	await _capture("field-enlist-1200x800")
	var items: Array = game.inventory.duplicate(true)
	var hp: Dictionary = game.hp.duplicate()
	await _click("Active_pulse")
	var wait := screen.find_child("Active_pulse",true,false) as CheckButton
	await _choose_part_family("blade")
	var cutter := screen.find_child("Remove_1",true,false) as Button
	_expect(game.active == ["sift","pulse"] and game.inventory == items and game.hp == hp
		and screen._member == "sift" and wait != null and wait.button_pressed and wait.disabled and _label("SortieLabel_pulse") == "稼働" and cutter != null and cutter.disabled,
		"現地の追加後も待機と既存ギアの取り外しは無効で、HPと所持品は同じ")
	await _choose_part_family("drive")
	var cell := screen.find_child("PartCapacity_3",true,false) as Label
	_expect(cell != null and cell.get_theme_color("font_color") != screen.RED,"現地制限だけで容量の文字を赤くしない")
	if window_probe:
		await _resize_for_probe(Vector2i(800,540))
		_check_visible_controls(["Active_pulse","CloseLoadout"])
	await _capture("field-enlisted-800x540")
	await _click("CloseLoadout")
	_expect(screen.find_child("FieldUnit_pulse",true,false) is Button,"追加ユニットを探索の一覧に表示する")
	game.region_at(Vector2i(4,1)).chance = 1.0
	await _tile(4,1)
	if not _expect(game.combat != null,"次のマスで検査用の交戦を開始する"):
		return
	await _click("PauseBattle")
	_expect(game.combat.allies.map(func(ally): return ally.key) == ["sift","pulse"]
		and _label("FighterName_ally_1").strip_edges() == "BURST","次戦の味方欄で追加したユニットを確認できる")
	await _capture("field-enlisted-battle-800x540")
	screen._start()
	NearRecruit.apply(screen.game.data)
	await _frames()
	game = screen.game
	for region in game.data.regions:
		region.chance = 0
	await _tile(2,1)
	await _tile(3,1)
	await _click("ConfirmLoot")
	await _click("Tile_4_1")
	await _tile(4,1)
	await _tile(5,1)
	game.maintenance = game.move_cost()
	await _tile(6,1)
	if not _expect(screen.find_child("OpenJoinedLoadout",true,false) != null,"エネルギーを使い切っても加入通知が先に出る"):
		return
	await _click("OpenJoinedLoadout")
	_expect(screen.find_child("DismissReturn",true,false) != null and not screen.get("_editor"),"編成管理より前に自動帰還を案内する")
	await _click("DismissReturn")
	_expect(screen.get("_editor") and screen.get("_member") == "pulse" and screen.get("_tab") == "lines","自動帰還を確認してから加入したユニットのタクティカルを開く")
	await _click("CloseLoadout")

func _reach_repair_facility() -> void:
	screen._start()
	await _frames()
	for point in [Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5)]:
		await _tile(point.x,point.y)
		if screen.game.combat != null:
			await _battle(false)
	await _facility_join("patch",Vector2i(2,5),"TRIAGE","修復ノード","修復パルス")
	await _click("CloseLoadout")

# REQ-029-S02
func _check_node_network_bar() -> void:
	var original = screen.game
	var data: Dictionary = preload("res://game/tuning.gd").read().data
	var fixture := preload("res://game/session.gd").new(data,original.seed)
	var target := Vector2i(2,5)
	var local := Vector2i(21,8)
	var connected_cost := int(data.facilities["2,5"].connection_cost)
	var base_point := fixture.registered_base
	var base_cost := int(data.facilities["%d,%d" % [base_point.x,base_point.y]].connection_cost)
	var limit := base_cost + connected_cost
	var allocation := fixture.capacity_budget()
	allocation.storage += allocation.facility - limit
	allocation.facility = limit
	_expect(fixture.apply_capacity_plan(allocation),"検証用に2個分を割り当てる")
	fixture.owned_facilities[target] = true
	fixture.owned_facilities[local] = true
	fixture.position = target
	screen.game = fixture
	screen._render()
	await _frames()
	await _click("Facilities")
	_expect_node_network_bar(base_cost,limit)
	await _click("FacilityConnect_2_5")
	_expect_node_network_bar(limit,limit)
	await _capture("SIFT-network-used")
	await _click("CloseFacilities")
	fixture.position = local
	screen._render()
	await _frames()
	await _click("Facilities")
	await _click("FacilityDisconnect_2_5")
	_expect_node_network_bar(base_cost,limit)
	await _capture("SIFT-network-free")
	await _click("CloseFacilities")
	screen.game = original
	screen._render()
	await _frames()

func _expect_node_network_bar(used: int, limit: int) -> void:
	var bar := screen.find_child("FacilityNetworkUsage",true,false) as ProgressBar
	if not _expect(bar != null,"ノード管理にネットワークの横棒を表示する"):
		return
	_expect(bar.value == float(used) and bar.max_value == float(limit) and not bar.show_percentage
		and _label("FacilityNetworkReading") == "%d / %d" % [used,limit],"横棒と表示数値が接続容量と配分量を示す")
	var reading := screen.find_child("FacilityNetworkReading",true,false) as Label
	var panel := screen.find_child("FacilityPanel",true,false) as PanelContainer
	var title := panel.get_child(0).get_child(0) as Label
	_expect(title != null and reading != null and
		is_equal_approx(reading.get_global_rect().end.x,title.get_global_rect().end.x)
		and absf(bar.get_global_rect().end.y-title.get_global_rect().end.y) <= 5.0
		and bar.global_position.x >= title.global_position.x + title.get_minimum_size().x,
		"タイトルの下端の高さで横棒を右に揃える")
	_check_visible_controls(["FacilityNetworkUsage","FacilityNetworkReading","CloseFacilities"])

# REQ-025-S01
func _check_remote_node_disconnect() -> void:
	var original = screen.game
	var fixture := preload("res://game/session.gd").new(preload("res://game/tuning.gd").read().data,original.seed)
	var base := fixture.registered_base
	var target := Vector2i(2,5)
	var local := Vector2i(21,8)
	fixture.owned_facilities[target] = true
	fixture.owned_facilities[local] = true
	fixture.position = target
	_expect(fixture.connect_facility(target),"試験用の別ノードを現地で接続する")
	screen.game = fixture
	var target_id := "FacilityDisconnect_2_5"
	var home_id := "FacilityDisconnect_%d_%d" % [base.x,base.y]
	screen._render()
	await _frames()
	await _click("Facilities")
	var blocked := screen.find_child(target_id,true,false) as Button
	_expect(blocked != null and blocked.disabled and blocked.tooltip_text.contains("現在地"),"現在地の解除は無効にする")
	await _click("CloseFacilities")
	fixture.position = Vector2i(1,2)
	screen._render()
	await _frames()
	var menu := screen.find_child("Facilities",true,false) as Button
	_expect(menu != null and menu.disabled,"ノード外でノード管理を開けない")
	fixture.position = local
	screen._render()
	await _frames()
	await _click("Facilities")
	var ready := screen.find_child(target_id,true,false) as Button
	var home := screen.find_child(home_id,true,false) as Button
	_expect(ready != null and not ready.disabled and home != null and home.disabled
		and home.tooltip_text.contains("帰還先に登録中"),"未接続ノード上で他ノードの解除だけを有効にする")
	await _capture("node-remote-disconnect")
	var used := fixture.connection_capacity()
	await _click(target_id)
	_expect(fixture.connection_capacity() == used - fixture.facility_cost(target) and fixture.registered_base == base
		and fixture.position == local and fixture.owned_facilities.has(target)
		and _label("FacilityStatus_2_5") == "未接続","ノード管理を閉じずに解除し、帰還先や確保状態を保つ")
	await _click("FacilityConnect_21_8")
	_expect(fixture.position == local and fixture.connected_facilities.has(local) and fixture.connection_capacity() == used,
		"空いた容量で現在地を接続できる")
	await _click("CloseFacilities")
	screen.game = original
	screen._render()
	await _frames()

# REQ-025-S01, REQ-022-S05
func _check_facility_map_states() -> void:
	screen._start()
	NearRecruit.apply(screen.game.data)
	await _frames()
	var game = screen.game
	# 状態表示を検証する経路では戦闘を無効にする。
	for region in game.data.regions:
		region.chance = 0
	await _tile(2,1)
	await _tile(3,1)
	await _click("ConfirmLoot")
	await _click("Tile_4_1")
	for x in range(4,7):
		await _tile(x,1)
	await _click("DismissRecruitment")
	await _click("Return")
	await _click("Facilities")
	var remote := screen.find_child("FacilityConnect_6_1",true,false) as Button
	_expect(remote != null and remote.disabled and _has_text("現地で接続"),"離れた未接続ノードは現地限定と明示する")
	await _click("CloseFacilities")
	for y in range(2,5):
		await _tile(1,y)
	await _check_maintenance_move()
	for dims in [Vector2i(800,540),Vector2i(1200,800)]:
		await _resize_for_probe(dims)
		_check_field_layout()
		_check_party_hud()
		_check_facility_tile()
		_check_tile_mark("Tile_1_1","return","帰還先")
		_check_tile_mark("Tile_6_1","offline","確保済み・未接続")
		_check_tile_mark("Tile_2_5","site","未確保")
		await _capture("facility-map-%dx%d" % [dims.x,dims.y])
	await _resize_for_probe(Vector2i(800,540))
	await _tile(2,5)
	await _click("DismissRecruitment")
	await _click("Facilities")
	await _click("FacilityConnect_2_5")
	await _click("FacilityRegister_2_5")
	var used: int = game.used_capacity()
	await _click("FacilityDisconnect_1_1")
	_expect(game.used_capacity() == used - game.facility_cost(Vector2i(1,1)) and game.registered_base == Vector2i(2,5)
		and not game.connected_facilities.has(Vector2i(1,1)) and game.owned_facilities.has(Vector2i(1,1)),
		"ノード管理の解除ボタンで旧帰還先の空きを確保する")
	await _capture("facility-disconnected-800x540")
	await _click("CloseFacilities")

# REQ-022-S06
func _check_three_member_hud() -> void:
	var game = screen.game
	await _resize_for_probe(Vector2i(1200,800))
	await _click("Resources")
	var ring := screen.find_child("BudgetRing",true,false) as Control
	var budget: Dictionary = game.capacity_budget()
	var boundary := int(budget.maintenance+budget.storage)
	_push_budget_button(_budget_point(ring,1,boundary),true)
	await _push_budget_motion(_budget_point(ring,1,boundary+2),true)
	_push_budget_button(_budget_point(ring,1,boundary+2),false)
	await _frames()
	_expect(_budget_value("storage") == int(budget.storage)+2 and game.capacity_budget() == budget,
		"標準サイズで中円をドラッグしてプレビューする")
	await _capture("resource-drag-1200x800")
	await _drag_budget_value("storage",int(budget.storage))
	var target: int = int(budget.storage)-2
	await _drag_budget_value("storage",target)
	_check_visible_controls(["ApplyBudget","BudgetLabel_modules","BudgetLabel_storage"])
	await _capture("resource-manager-1200x800")
	await _click("ApplyBudget")
	_expect(game.capacity_budget().storage == target and game.reserve_limit() == int(game.data.base_storage)+(target-Capacity.total(game.module_usage()))*int(game.data.storage_per_capacity),
		"標準サイズでストレージの中円と保管枠が連動する")
	await _click("CloseResources")
	await _click("Loadout")
	await _click("Active_patch")
	await _click("Active_pulse")
	await _click("PartsTab")
	await _choose_part_family_for_item(5)
	await _click("Equip_5")
	await _click("CloseLoadout")
	_expect(game.active == ["sift","patch","pulse"],"加入順と異なる出撃順で3体を編成する")
	_check_party_hud()

	await _tile(3,5)
	# エネルギーがなく負傷が残る交戦を再現する。
	game.maintenance = 0
	game.start_battle(["runner"],false)
	screen._render()
	await _frames()
	var blocked := screen.find_child("FieldUnit_patch",true,false) as Button
	_expect(blocked != null and blocked.disabled,"戦闘中は背後の出撃中のユニットを選べない")
	await _battle(false)
	await _click("DismissReturn")
	_expect(game.active.any(func(key): return game.hp[key] > 0 and game.hp[key] < game.stats(key).hp),
		"勝利してもエネルギーが尽き、負傷を保持した帰還を再現する")
	await _click("Loadout")
	await _click("PartsTab")
	await _choose_part_family_for_item(4)
	await _click("Equip_4")
	await _choose_part_family_for_item(7)
	await _click("Equip_7")
	await _click("CloseLoadout")
	await _tile(3,5)
	_check_tile_mark("Tile_2_5","return","帰還先")
	await _compare_map_densities()
	for dims in [Vector2i(800,540),Vector2i(1200,800),Vector2i(1720,560)]:
		await _resize_for_probe(dims)
		_check_field_layout()
		_check_facility_tile()
		_check_visible_controls(["Tile_2_5","Tile_3_5","Tile_4_5"])
		_check_dense_map()
		await _check_map_outside()
		if dims.x <= 1200:
			await _check_capacity_ring_pixels()
		await _capture("field-party-three-%dx%d" % [dims.x,dims.y])
		if dims == Vector2i(800,540):
			await _check_field_protocol("patch",false,"field-protocol-patch-800x540")
			await _check_trigger_panel(dims)
		elif dims == Vector2i(1200,800):
			await _capture_hardware_panels()
			await _check_trigger_panel(dims)
			await _check_field_protocol("pulse",true,"field-protocol-pulse-1200x800")
	await _resize_for_probe(Vector2i(800,540))
	await _click("Return")
	for dims in [Vector2i(800,540),Vector2i(1200,800)]:
		await _resize_for_probe(dims)
		_check_capacity_legend()
		_expect(game.maintenance == game.maintenance_limit() and _label("CapacityRate_maintenance") == "%d / %d" % [screen.game.maintenance_limit(),screen.game.maintenance_limit()-int(screen.game.data.base_maintenance)],
			"任意帰還後は凡例で満量を表示する")
		await _check_capacity_ring_pixels()
		await _capture("energy-full-%dx%d" % [dims.x,dims.y])
	await _resize_for_probe(Vector2i(800,540))
	await _explore_new_branch()
	await _click("Loadout")
	await _click("Active_patch")
	await _click("CloseLoadout")
	_check_party_hud()
	_expect(screen.find_child("FieldUnit_patch",true,false) == null,"待機にすると探索の一覧から外れる")

# REQ-004-S03
func _check_trigger_panel(dims: Vector2i) -> void:
	var game = screen.game
	await _click("FieldUnit_sift")
	_expect(_label("TriggerCount") == "トリガー  0 / 1","探索からユニットの空きトリガーを開ける")
	await _click("AddTrigger")
	_check_visible_controls(["RemoveTrigger","CloseLoadout"])
	_expect(_label("TriggerCount") == "トリガー  1 / 1" and _has_text("味方 HP が %d%% 未満になった瞬間 → 回復" % game.data.trigger_hp_percent),
		"狭幅と標準で条件、行動、設定数が読める")
	await _capture("trigger-setup-%dx%d" % [dims.x,dims.y])
	await _click("RemoveTrigger")
	_expect(game.triggers.sift.is_empty() and _label("TriggerCount") == "トリガー  0 / 1","探索中に設定を解除できる")
	await _click("CloseLoadout")

# REQ-013-S03
func _check_new_weapon_tactical() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	var id: int = game.grant("scatter")
	if not _expect(id > 0,"採用前の武器を用意する"):
		return
	await _click("Loadout")
	await _choose_part_family("blade")
	await _click("Remove_1")
	await _click("LinesTab")
	var label := "攻撃：穿散銃 - 残華 -"
	var menu := screen.find_child("Action_0",true,false) as Button
	if not _expect(menu != null,"タクティカルに行動の選択欄がある"):
		return
	for index in menu.get_meta("option_labels").size():
		_expect(_option_label(menu,index) != label,"予備の武器は選択肢に出さない")
	await _click("PartsTab")
	await _choose_part_family("scattergun")
	await _click("Equip_%d" % id)
	await _click("LinesTab")
	_expect(_label("AttackSetupHint").contains(label),"採用直後は対象と武器を案内する")
	var option := screen.find_child("Action_0",true,false) as Button
	var choice := -1
	for index in option.get_meta("option_labels").size():
		if _option_label(option,index) == label and not (option.get_meta("option_disabled") == index):
			choice = index
	if _expect(choice >= 0,"採用した武器を攻撃として選べる"):
		await _select("Action_0",choice)
		_expect(game.protocols.sift[0] == {"target":"enemy","action":"gear:%d" % id}
			and _label("AttackSetupHint").is_empty(),"行動欄で選んだ武器がプロトコルに反映される")
		await _capture("new-weapon-tactical")
	await _click("CloseLoadout")

# REQ-008-S05, REQ-002-S04
func _check_unconnected_recruit_weapon() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	for point in [Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5),Vector2i(2,5)]:
		await _tile(point.x,point.y)
	await _click("OpenJoinedLoadout")
	var blade: Array = game.inventory.filter(func(item): return item.key == "cutter" and item.owner == "patch")
	if not _expect(not game.connected_facilities.has(Vector2i(2,5)) and not game.active.has("patch")
			and blade.size() == 1 and game.inventory[0].owner == "sift",
			"ノード未接続かつ待機中でもTRIAGEとGLITCHはそれぞれ絶断刀を採用済み"):
		return
	var option := screen.find_child("Action_0",true,false) as Button
	var choice: int = game.available_actions("patch").find("gear:%d" % int(blade[0].id))
	if not _expect(option != null and choice >= 0 and option.get_meta("option_labels").find(option.text) == choice and not (option.get_meta("option_disabled") == choice)
			and _option_label(option,choice) == "攻撃：絶断刀",
			"初期プロトコルの武器が接続と稼働の前から選択されている"):
		return
	# 将来の装備構成と同じように、ここでは加入済みのユニットに2本目を持たせる。
	var second: int = game.grant("scatter","patch")
	game.grant("coil")
	screen._render()
	await _frames()
	var weapon_names := ["攻撃：絶断刀","攻撃：穿散銃 - 残華 -"]
	var actions := ["gear:%d" % blade[0].id,"gear:%d" % second]
	for index in actions.size():
		option = screen.find_child("Action_0",true,false) as Button
		var names: Array = []
		for candidate in option.get_meta("option_labels").size():
			var label := _option_label(option,candidate)
			if label.begins_with("攻撃：") and not (option.get_meta("option_disabled") == candidate):
				names.append(label)
		_expect(names == weapon_names,"加入直後の武器メニューに本人の採用済み2本だけ表示する")
		await _select("Action_0",game.available_actions("patch").find(actions[index]))
		_expect(game.protocols.patch[0].action == actions[index] and not game.active.has("patch"),
			"未接続の待機状態で選んだ武器を保持する")
	await _capture("patch-protocols-before-activation")
	await _click("Active_patch")
	_expect(game.protocols.patch[0].action == actions[1],"参加時に待機中の設定を維持する")
	await _click("CloseLoadout")

# REQ-028-S04
# REQ-018-S02
func _check_recruit_weapons_across_connection() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	game.grant("cells") # 先に回収した予備品に番号を使うケース。
	for point in [Vector2i(1,2),Vector2i(1,3),Vector2i(1,4),Vector2i(1,5),Vector2i(2,5)]:
		await _tile(point.x,point.y)
	await _click("OpenJoinedLoadout")
	var before: Dictionary = game.protocols.duplicate(true)
	_expect(screen._member == "patch" and _weapon_labels_in_protocol() == ["攻撃：絶断刀"]
		and game.protocols.patch[0].action == "gear:6" and game.inventory[0].owner == "sift","加入直後のTRIAGEは#06を使用し、#01はGLITCHの武器のまま")
	# REQ-018-S02 / REQ-041-S02: 添付と同じ加入直後の装備と表示対象。
	await _click("PartsTab")
	var selected_blade := screen.find_child("PartName_6",true,false) as Label
	var other_blade := screen.find_child("PartName_1",true,false) as Label
	_expect(selected_blade != null and other_blade != null
		and selected_blade.text == "絶断刀" and other_blade.text == "絶断刀"
		and _label("PartOwner_6") == "TRIAGE" and _label("PartOwner_1") == "GLITCH"
		and selected_blade.global_position.y < other_blade.global_position.y
		and screen.find_child("SelectedPartsTitle",true,false) == null
		and screen.find_child("CommonPartsTitle",true,false) == null
		and screen.find_child("OtherPartsTitle",true,false) == null,
		"採用見出しを挟まずTRIAGEの#06を先にし、各行に装着先を表示する")
	var detail_name := screen.find_child("DetailUnitName",true,false) as Label
	var detail_crest := screen.find_child("DetailCrest_patch",true,false) as Control
	var detail_hp := screen.find_child("UnitReadout",true,false) as Control
	_expect(detail_name != null and detail_crest != null and detail_hp != null and detail_name.text == "TRIAGE"
		and detail_crest.get_parent() == detail_name.get_parent() and detail_name.get_parent() == detail_hp.get_parent()
		and detail_crest.get_index()+1 == detail_name.get_index()
		and detail_hp.position.x - detail_name.get_rect().end.x > detail_name.position.x - detail_crest.get_rect().end.x,
		"詳細の家紋と名前を近づけ、レベルの手前により広い余白を置く")
	await _capture("patch-joined-module-ownership")
	await _click("LinesTab")
	await _capture("patch-joined-tactical-name")
	await _click("CloseLoadout")
	await _click("Facilities")
	await _click("FacilityConnect_2_5")
	await _click("CloseFacilities")
	await _click("Loadout")
	await _click("LinesTab")
	_expect(screen._member == "patch" and _weapon_labels_in_protocol() == ["攻撃：絶断刀"]
		and game.protocols == before,"接続の前後で同じユニット、武器候補と設定を維持する")
	await _click("Member_sift")
	await _click("PartsTab")
	_expect(_label("PartOwner_1") == "GLITCH" and _label("PartOwner_6") == "TRIAGE",
		"採用一覧の2本は別々のユニットの所有である")
	var spare: int = game.grant("cutter")
	screen._render()
	await _frames()
	_expect(screen.find_child("Equip_%d" % spare,true,false) != null,"予備品の採用操作は維持する")
	var remove_sift := screen.find_child("Remove_1",true,false) as Button
	var remove_patch := screen.find_child("Remove_6",true,false) as Button
	_expect(remove_sift != null and not remove_sift.disabled and remove_patch != null and remove_patch.disabled
		and screen.find_child("Fuse_1",true,false) != null and screen.find_child("Fuse_6",true,false) == null,
		"GLITCH選択中はTRIAGEの解除と合成を無効にする")
	if remove_patch != null and remove_patch.disabled:
		await _mouse(remove_patch.get_global_rect().get_center())
		_expect(game.module_instance(6).owner == "patch","無効な行を押しても装着先は変わらない")
	await _click("Member_patch")
	remove_sift = screen.find_child("Remove_1",true,false) as Button
	remove_patch = screen.find_child("Remove_6",true,false) as Button
	_expect(remove_sift != null and remove_sift.disabled and remove_patch != null and not remove_patch.disabled
		and screen.find_child("Fuse_1",true,false) == null and screen.find_child("Fuse_6",true,false) != null,
		"TRIAGEに切り替えると操作できる採用品が入れ替わる")
	await _capture("selected-unit-equipment-lock")
	await _click("Member_sift")
	await _click("Remove_1")
	await _click("Member_patch")
	await _click("Active_patch")
	await _click("Equip_1")
	await _click("LinesTab")
	_expect(_weapon_labels_in_protocol() == ["攻撃：絶断刀","攻撃：絶断刀"]
		and game.protocols.patch[0].action == "gear:6","TRIAGEに2本を採用すると同名の武器を個体別に選べる")
	await _select("Action_0",game.available_actions("patch").find("gear:1"))
	await _click("CloseLoadout")
	await _click("Return")
	await _click("Facilities")
	await _click("FacilityDisconnect_2_5")
	await _click("CloseFacilities")
	await _click("Loadout")
	await _click("LinesTab")
	_expect(screen._member == "patch" and _weapon_labels_in_protocol() == ["攻撃：絶断刀","攻撃：絶断刀"]
		and game.protocols.patch[0].action == "gear:1","解除後も同じ2本と選択済みの#01を保持する")
	await _capture("patch-two-cutters-after-disconnect")
	await _click("CloseLoadout")

func _weapon_labels_in_protocol() -> Array[String]:
	var names: Array[String] = []
	var option := screen.find_child("Action_0",true,false) as Button
	if option != null:
		for index in option.get_meta("option_labels").size():
			var label := _option_label(option,index)
			if label.begins_with("攻撃：") and not (option.get_meta("option_disabled") == index):
				names.append(label)
	return names

# REQ-013-S03
func _check_gear_reference_ui() -> void:
	await _click("Loadout")
	await _click("Remove_1")
	await _click("LinesTab")
	var attack := screen.find_child("Action_0",true,false) as Button
	if _expect(attack != null and attack.get_meta("option_labels").find(attack.text) >= 0,"外したギアも行に残す"):
		_expect(_option_label(attack,attack.get_meta("option_labels").find(attack.text)) == "攻撃：絶断刀（使用不可）"
			and (attack.get_meta("option_disabled") == attack.get_meta("option_labels").find(attack.text)),"別のギアに置き換えず使用不可を示す")
	_check_visible_controls(["Action_0","CloseLoadout"])
	await _capture("gear-unavailable-800x540")
	await _click("PartsTab")
	await _click("Equip_1")
	await _click("LinesTab")
	attack = screen.find_child("Action_0",true,false) as Button
	if _expect(attack != null and attack.get_meta("option_labels").find(attack.text) >= 0,"同じ個体を再採用すると行を使える"):
		_expect(_option_label(attack,attack.get_meta("option_labels").find(attack.text)) == "攻撃：絶断刀"
			and not (attack.get_meta("option_disabled") == attack.get_meta("option_labels").find(attack.text)),"選んだ個体での攻撃が復帰する")
	await _click("PartsTab")
	await _click("CloseLoadout")

# REQ-022-S03, REQ-001-S03, REQ-013-S03
func _capture_hardware_panels() -> void:
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(8,8)
	motion.global_position = motion.position
	root.push_input(motion,true)
	await _frames()
	var game = screen.game
	var energy_budget: int = game.data.initial_budgets.maintenance
	var expected_limit := int(game.data.base_maintenance + energy_budget * game.data.maintenance_per_capacity)
	var expected_remaining := expected_limit - int(game.data.move_cost)
	var expected_used: int = Capacity.total(game.module_usage()) + game.connection_capacity() + energy_budget + int(game.storage_usage().stock)
	_expect(game.position == Vector2i(3,5) and game.maintenance == expected_remaining and game.used_capacity() == expected_used,
		"3体の探索を想定の位置、エネルギーと総容量で表示する")
	for member: String in game.active:
		var row := screen.find_child("FieldUnit_" + member,true,false) as Button
		_expect(row != null and not row.is_hovered() and not row.has_focus(),"ユニットの強調を外して撮影する")
	var graph := screen.find_child("CapacityGauge",true,false) as Control
	var layers: Array = graph.call("sectors")
	var inner: Array = layers[0]
	var outside: Array = layers[2]
	var unused := 0.0
	for sector in outside+layers[3]:
		if sector.kind == "empty":
			unused += float(sector.end) - float(sector.start)
	var middle: Array = layers[1]
	var expected_total := int(game.data.capacity) + 2 * int(game.data.recruit_capacity_bonus)
	var expected_gap := float(expected_total-expected_used+energy_budget)/expected_total
	expected_gap -= float(energy_budget)/expected_total*float(expected_remaining)/expected_limit
	_expect(_label("CapacityReading") == str(expected_total) and game.used_capacity() == expected_used and inner.size() == 1
		and inner[0].end == 1.0 and middle.map(func(sector): return sector.kind) == Capacity.CATEGORIES
		and is_equal_approx(unused,expected_gap),"加入後も全層と使用・空きの内訳を保つ")
	_check_capacity_legend()
	_expect(game.maintenance == expected_remaining and game.maintenance_limit() == expected_limit
		and _label("CapacityRate_maintenance") == "%d / %d" % [expected_remaining,expected_limit-int(game.data.base_maintenance)],
		"3体の探索で現在と最大のエネルギーを凡例に示す")
	await _capture("energy-field-1200x800")
	await _click("Loadout")
	await _click("Member_sift")
	await _click("PartsTab")
	await _choose_part_family("armor_cut")
	_expect(_label("PartPower_2").begins_with("防御 +2"),"採用中の防具の効果を表示する")
	_check_visible_controls(["UnitStats","Remove_2","CloseLoadout"])
	await _choose_part_family("blade")
	_expect(_part_reading("PartPower_1").begins_with("攻撃 5 +"),"採用中の武器の基礎攻撃と装着者のATKを表示する")
	_check_visible_controls(["UnitStats","Remove_1","CloseLoadout"])
	await _capture("hardware-gear-1200x800")
	await _click("LinesTab")
	var attack := screen.find_child("Action_0",true,false) as Button
	_expect(attack != null and _option_label(attack,attack.get_meta("option_labels").find(attack.text)) == "攻撃：絶断刀"
		and game.stats("sift").slots == 4 and game.stats("sift").triggers == 1,
		"攻撃の個体名と2種類の上限を同時に表示する")
	_check_visible_controls(["UnitStats","Action_0","CloseLoadout"])
	await _capture("hardware-protocol-1200x800")
	await _click("PartsTab")
	await _click("CloseLoadout")

# REQ-022-S01
func _compare_map_densities() -> void:
	var map: Array = screen.game.data.map
	for dims in [Vector2i(15,10),Vector2i(16,11),Vector2i(17,12)]:
		var sample: Array = map.slice(0,dims.y)
		for y in sample.size():
			sample[y] = sample[y].left(dims.x)
		screen.game.data.map = sample
		screen._render()
		await _frames()
		var area := screen.find_child("MapArea",true,false) as Control
		var grid := screen.find_child("MapGrid",true,false) as GridContainer
		var scale := root.get_stretch_transform().get_scale().x
		var tile := grid.get_child(0) as Control
		var current := grid.get_child(screen.game.position.y*grid.columns+screen.game.position.x) as Control
		_expect(current.get_global_rect().get_center().distance_to(area.get_global_rect().get_center()) < 1.0,"候補グリッドでも現在地を中央に固定: %s" % dims)
		print("最小で候補 %s / セル %.1f px / 地図 %.1f × %.1f px" % [
			dims,tile.size.x * scale,grid.size.x * scale,grid.size.y * scale])
	screen.game.data.map = map
	screen._render()
	await _frames()

# REQ-022-S02
func _explore_new_branch() -> void:
	var game = screen.game
	var before: int = game.maintenance
	var steps := [Vector2i(3,5),Vector2i(4,5),Vector2i(5,5),Vector2i(6,5),Vector2i(6,6),
		Vector2i(6,7),Vector2i(6,8),Vector2i(7,8),Vector2i(8,8),Vector2i(8,9)]
	for point: Vector2i in steps:
		await _tile(point.x,point.y)
		if point == Vector2i(5,5):
			for index in game.loot.size():
				await _click("LootChoice_%d" % index)
			await _click("ConfirmLoot")
	_check_tile_mark("Tile_8_10","crate","アーカイブ")
	_check_visible_controls(["Tile_8_9","Tile_8_10","MapLegend","CapacityGauge","Loadout","Return"])
	await _capture("south-cache-approach-800x540")
	await _tile(8,10)
	_expect(game.maintenance == before - (steps.size() + 1) * game.move_cost(),"追加区画も歩数分のエネルギーで探索する")
	var candidates: Array = game.data.chests["8,10"]
	_expect(game.loot == candidates,"南の固定アーカイブは設定された候補を開く")
	_check_reward_list(candidates.size())
	_check_visible_controls(["LootChoice_0","ConfirmLoot"])
	await _capture("south-cache-loot-800x540")
	var inventory_before: int = game.inventory.size()
	for index in range(1,candidates.size()):
		await _click("LootChoice_%d" % index)
	await _click("ConfirmLoot")
	_expect(game.inventory.size() == inventory_before+1 and game.inventory.back().key == candidates[0],
		"選んだモジュールだけを南のアーカイブから取得する")
	await _click("Return")
	_expect(game.position == Vector2i(2,5) and game.discovered.has(Vector2i(8,10))
		and game.emptied_chests.has(Vector2i(8,10)),"帰還後も新しいマスの発見と開封を保持する")

# REQ-022-S01
func _check_dense_map() -> void:
	var area := screen.find_child("MapArea",true,false) as Control
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	var tile := screen.find_child("Tile_2_5",true,false) as Control
	var icon := tile.find_child("Symbol",true,false) as TextureRect
	var scale := root.get_stretch_transform().get_scale().x
	var edge := 42.0 if root.size == Vector2i(1720,560) else 33.0
	_expect(is_equal_approx(tile.size.x,edge),"左欄が縮んでも既存のセル寸法を保つ")
	_expect(area.get_global_rect().grow(1).encloses(tile.get_global_rect())
		and area.clip_contents,
		"現在地に近いマスを表示し、外側を地図の枠で切り取る")
	_expect(is_equal_approx(tile.size.x,tile.size.y) and tile.size.x < 52.0
		and tile.size.x * scale >= 21.0,"前のマスより小さく、実寸21px以上の正方形")
	_expect(icon != null and icon.size.x >= tile.size.x * 0.5
		and icon.size.x < 24.0 and icon.size.x * scale >= 13.0,"小さな記号でマスを広く使う")
	var party := screen.find_child("FieldTools",true,false) as Control
	var resources := screen.find_child("ResourcePanel",true,false) as Control
	print("密度 %dx%d / セル %.1f px / 記号 %.1f px / 左 %.1f px / 右 %.1f px" % [
		grid.columns,grid.get_child_count() / grid.columns,tile.size.x * scale,icon.size.x * scale,
		party.size.x * scale,resources.size.x * scale])

# REQ-022-S01
func _check_map_outside() -> void:
	if not _expect(screen.has_method("_map_outside_cells"),"地図の周りに範囲外セルを描く"):
		return
	var area := screen.find_child("MapArea",true,false) as Control
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	var pitch := (grid.get_child(0) as Control).size.x + 2.0
	var core := Rect2(grid.global_position - area.global_position,grid.size)
	var cells: Array = screen.call("_map_outside_cells",area,grid)
	var first := core.position.posmod(pitch)
	var lattice := ((area.size-first+Vector2.ONE*2.0)/pitch).floor()
	var bounds := Rect2(Vector2.ZERO,area.size)
	var inside := 0
	for cell: Control in grid.get_children():
		var rect := cell.get_global_rect()
		rect.position -= area.global_position
		if bounds.encloses(rect):
			inside += 1
	_expect(cells.size() == int(lattice.x*lattice.y)-inside and not cells.is_empty(),
		"地図の外に収まる全ての範囲外セルを描く")
	var seen := {}
	for cell: Rect2 in cells:
		var step := (cell.position-core.position)/pitch
		_expect(step.is_equal_approx(step.round()) and cell.size == Vector2.ONE*(pitch-2.0)
			and Rect2(Vector2.ZERO,area.size).encloses(cell) and not cell.intersects(core) and not seen.has(cell.position),
			"範囲外も同じ正方形で、地図に揃い表示領域内にある")
		seen[cell.position] = true
	if cells.is_empty():
		return
	var game = screen.game
	var before := [game.position,game.maintenance,game.discovered.duplicate(),_map_geometry()]
	await _mouse(area.global_position + cells[0].get_center())
	_expect(before == [game.position,game.maintenance,game.discovered,_map_geometry()],
		"範囲外の中央をクリックしても位置、エネルギー、発見と地図の表示が変わらない")
	print("範囲外 %s / %dマス" % [root.size,cells.size()])

# REQ-006-S04
func _check_forced_return() -> void:
	await _click("ContinueBattle")
	var game = screen.game
	var cycles: int = game.cycles
	game.maintenance = game.move_cost()
	await _tile(3,1)
	_check_capacity_legend()
	_expect(_label("CapacityRate_maintenance") == "0 / %d" % (game.maintenance_limit()-int(game.data.base_maintenance)),"アーカイブの確定を待っている間は枯渇した残量を示す")
	_expect(_label("LootCount").contains("取得予定") and game.maintenance == 0 and game.return_alert.is_empty() and game.cycles == cycles,
		"エネルギー0の歩でもアーカイブを開け、帰還通知を一覧のあとにする")
	await _click("LootChoice_0")
	var before: int = game.inventory.size()
	var count: int = game.loot.size()
	await _capture("all-loot-depleted-chest")
	await _click("ClaimAllLoot")
	_expect(game.position == Vector2i(1,1) and game.cycles == cycles+1 and game.inventory.size() == before + count,"アーカイブの全取得で見送り分も保管し、一度帰還する")
	_expect(_label("ForcedReturnReason").contains("使い切った") and _label("ForcedReturnDestination").contains("中継ノード 01"),"ダイアログに資材と登録先の理由を表示する")
	await _capture("field-forced-return")
	await _click("DismissReturn")
	_check_capacity_legend()
	_expect(_label("CapacityRate_maintenance") == "%d / %d" % [screen.game.maintenance_limit(),screen.game.maintenance_limit()-int(screen.game.data.base_maintenance)],"枯渇での帰還後は凡例が満量に戻る")
	_expect(_label("ForcedReturnReason").is_empty() and game.cycles == cycles+1,"通知を確認した後に周期は増えない")
	game.maintenance = game.move_cost() - 1
	await _click("Tile_2_1")
	_expect(_label("ForcedReturnReason").contains("足りない") and _label("ForcedReturnBudget") == "必要 %d   ·   残り %d" % [game.move_cost(),game.move_cost()-1],"残りが正で不足した場合の必要額と残額を示す")
	_expect(game.position == Vector2i(1,1) and game.cycles == cycles+2,"エネルギー不足の操作でも登録先へ自動帰還する")
	await _capture("field-forced-shortage")
	await _click("DismissReturn")
	_check_capacity_legend()
	_expect(_label("CapacityRate_maintenance") == "%d / %d" % [screen.game.maintenance_limit(),screen.game.maintenance_limit()-int(screen.game.data.base_maintenance)],"不足での帰還後は凡例が満量に戻る")

# REQ-022-S01
func _check_exploration_map() -> void:
	await _frames()
	_check_visible_controls(["Tile_1_1","Tile_2_1","CapacityReading","Loadout","Return"])
	var area := screen.find_child("MapArea",true,false) as Control
	_expect(area != null,"地図の表示範囲を確認できる")
	var grid := screen.find_child("MapGrid",true,false) as GridContainer
	var map: Array = screen.game.data.map
	_expect(grid != null and grid.columns == map[0].length() and grid.get_child_count() == grid.columns * map.size(),
		"拡張区画を含めて設定どおりのマスを表示する")
	for key in ["Tile_1_1","Tile_2_1","Tile_1_2"]:
		var cell := screen.find_child(key,true,false) as Control
		if cell != null:
			_expect(absf(cell.size.x - cell.size.y) < 0.1,"正方形のセル " + key)
			if area != null:
				_expect(area.get_global_rect().encloses(cell.get_global_rect()),"地図内で現在地と隣を操作できる " + key)
	_check_tile_mark("Tile_1_0","wall","壁")
	_check_tile_mark("Tile_1_1","current","現在地")
	_check_tile_mark("Tile_2_1","trail","通路")
	_check_map_legend()
	_check_tile_mark("Tile_4_1","unknown","未踏")
	_check_party_hud()

# REQ-022-S09
func _check_map_zoom() -> void:
	var area := screen.find_child("MapArea",true,false) as Control
	var center := area.get_global_rect().get_center()
	var game = screen.game
	var origin := Vector2i(game.position)
	var tile := screen.find_child("Tile_%d_%d" % [origin.x,origin.y],true,false) as Button
	var neighbor := screen.find_child("Tile_2_1",true,false) as Button
	var inspected := screen.find_child("MapGrid",true,false) as GridContainer
	var initial := tile.get_global_rect().size.x
	var state := [game.position,game.maintenance,game.discovered.duplicate()]
	_expect(tile.get_global_rect().get_center().distance_to(center) < 1.0,"現在地は初期状態から地図の中央")
	_map_wheel(center,MOUSE_BUTTON_WHEEL_UP)
	_expect(tile.get_global_rect().size.x > initial and neighbor.get_global_rect().size.x > initial
		and tile.get_global_rect().get_center().distance_to(center) < 1.0,"ホイールで現在地を中心に地図のマスを拡大")
	var scale_before := inspected.scale.x
	_map_wheel(Vector2.ZERO,MOUSE_BUTTON_WHEEL_UP)
	_expect(is_equal_approx(inspected.scale.x,scale_before),"地図外のホイールで倍率は変わらない")
	screen._render()
	await _frames()
	inspected = screen.find_child("MapGrid",true,false) as GridContainer
	tile = screen.find_child("Tile_%d_%d" % [origin.x,origin.y],true,false) as Button
	neighbor = screen.find_child("Tile_2_1",true,false) as Button
	_expect(is_equal_approx(inspected.scale.x,scale_before),"画面を再描画しても倍率を維持する")
	_map_wheel(center,MOUSE_BUTTON_WHEEL_DOWN)
	_expect(absf(tile.get_global_rect().size.x-initial) < 0.1,"逆のホイール操作で地図を縮小")
	var first := neighbor.get_global_rect().get_center()
	var second := first - Vector2(0,38)
	_map_touch(0,first,true)
	_map_touch(1,second,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = second - Vector2(0,19)
	root.push_input(drag,true)
	_expect(tile.get_global_rect().size.x > initial and tile.get_global_rect().get_center().distance_to(center) < 1.0,"ピンチアウトで中央を保って拡大")
	drag = InputEventScreenDrag.new()
	drag.index = 1
	drag.position = second
	root.push_input(drag,true)
	_expect(absf(tile.get_global_rect().size.x-initial) < 0.1,"ピンチインで地図を縮小")
	_map_touch(1,second,false)
	_map_touch(0,first,false)
	_expect([game.position,game.maintenance,game.discovered] == state,"指を離しても移動や探索の消費は発生しない")
	_map_touch(0,first,true)
	_map_touch(1,second,true)
	_map_touch(0,first,false)
	_map_touch(1,second,false)
	_expect([game.position,game.maintenance,game.discovered] == state,"最初の指を先に離した場合も移動しない")
	area = screen.find_child("MapArea",true,false) as Control
	var outside := Vector2(area.global_position.x-2.0,first.y)
	_map_touch(0,outside,true)
	_map_touch(1,first,true)
	drag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = outside - Vector2(5,0)
	root.push_input(drag,true)
	_map_touch(1,first,false)
	_map_touch(0,drag.position,false)
	if not _expect([game.position,game.maintenance,game.discovered] == state,
			"地図外に先に置いた指があるとき、地図内の指を離しても移動しない"):
		return
	var wheel_limit := ceili(log(screen.MAP_ZOOM_MAX)/log(pow(screen.MAP_ZOOM_STEP,screen.MAP_ZOOM_SENSITIVITY)))
	for i in wheel_limit:
		_map_wheel(center,MOUSE_BUTTON_WHEEL_UP)
	area = screen.find_child("MapArea",true,false) as Control
	_expect(area.get_global_rect().grow(0.1).encloses(neighbor.get_global_rect())
		and tile.get_global_rect().get_center().distance_to(center) < 1.0,"拡大上限でも隣接セルが地図に収まる")
	screen._map_zoom = screen.MAP_COMPACT_DETENT * 1.02
	screen._place_map()
	_map_wheel(center,MOUSE_BUTTON_WHEEL_DOWN)
	_expect(inspected.visible and is_equal_approx(inspected.scale.x,screen.MAP_COMPACT_DETENT),
		"ホイールは簡易表示の直前で止まる")
	_map_wheel(center,MOUSE_BUTTON_WHEEL_DOWN)
	_expect(inspected.visible,"すぐ続けた縮小では簡易表示に変えない")
	_map_wheel(center,MOUSE_BUTTON_WHEEL_UP)
	_expect(inspected.visible and inspected.scale.x > screen.MAP_COMPACT_DETENT,"停止中も拡大はすぐ反映する")
	var pinch_left := center - Vector2(35,0)
	var pinch_right := center + Vector2(35,0)
	_map_touch(0,pinch_left,true)
	_map_touch(1,pinch_right,true)
	var inward := InputEventScreenDrag.new()
	inward.index = 1
	inward.position = center + Vector2(10,0)
	root.push_input(inward,true)
	_expect(inspected.visible and is_equal_approx(inspected.scale.x,screen.MAP_COMPACT_DETENT),
		"ピンチでも簡易表示の手前で止まる")
	await create_timer(0.30,true,false,true).timeout
	_expect(inspected.visible,"待つだけでは簡易表示に変えない")
	inward = inward.duplicate() as InputEventScreenDrag
	inward.position = center
	root.push_input(inward,true)
	_expect(not inspected.visible and is_equal_approx(inspected.scale.x,screen.MAP_ZOOM_MIN),"間をおいて最も広域まで縮小すると簡易表示へ切り替わる")
	_map_touch(1,inward.position,false)
	_map_touch(0,pinch_left,false)
	# 以後の既存テストは初期倍率で続ける。
	screen._map_zoom = 1.0
	screen._place_map()
	_map_touch(0,center,true)
	_map_touch(0,center,false)
	await _frames()
	_expect(screen.find_child("FacilityPanel",true,false) != null,"ピンチの直後も1本指タップで現在地を調べられる")
	if screen.find_child("CloseFacilities",true,false) != null:
		await _click("CloseFacilities")

	area = screen.find_child("MapArea",true,false) as Control
	center = area.get_global_rect().get_center()
	# 暗転から戻る前のリリースも追跡し、別の指IDを既存の指と誤認しない。
	_map_touch(7,center,true)
	screen._fade_story_to_black(screen._render)
	_map_touch(7,center,false)
	await _frames()
	area = screen.find_child("MapArea",true,false) as Control
	center = area.get_global_rect().get_center()
	_map_touch(8,center,true)
	_map_touch(8,center,false)
	await _frames()
	_expect(screen.find_child("FacilityPanel",true,false) != null,"暗転をまたいで指を離したあとも次の単独タップが通る")
	if screen.find_child("CloseFacilities",true,false) != null:
		await _click("CloseFacilities")
	area = screen.find_child("MapArea",true,false) as Control
	center = area.get_global_rect().get_center()
	_map_touch(9,center,true)
	screen.get_window().focus_exited.emit()
	_map_touch(10,center,true)
	_map_touch(10,center,false)
	await _frames()
	_expect(screen.find_child("FacilityPanel",true,false) != null,"フォーカスを失ったときの指が次のタップを妨げない")
	if screen.find_child("CloseFacilities",true,false) != null:
		await _click("CloseFacilities")


# REQ-021-S02
func _check_touch_scroll() -> void:
	screen._screen.get_child(1).process_mode = Node.PROCESS_MODE_DISABLED
	var panel: VBoxContainer = screen._overlay(370,265,true)
	var rows: VBoxContainer = screen._scroll(panel)
	var scroll := rows.get_parent() as ScrollContainer
	var selections: Array[int] = []
	for index in 20:
		screen._button(rows,"項目 %d" % index,func(): selections.append(index))
	await _frames()
	var point := (rows.get_child(2) as Button).get_global_rect().get_center()
	var finish := point-Vector2(0,92)
	_list_emulated_mouse(point,true)
	_map_touch(0,point,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finish
	drag.relative = finish-point
	root.push_input(drag,true)
	_list_emulated_mouse(finish,false)
	_map_touch(0,finish,false)
	await _frames()
	_expect(scroll.scroll_vertical > 0 and selections.is_empty(),"一覧を指でドラッグしても選択しない")
	scroll.scroll_vertical = 0
	await _frames()
	_map_touch(0,point,true)
	_list_emulated_mouse(point,true)
	_map_touch(0,point,false)
	_list_emulated_mouse(point,false)
	await _frames()
	_expect(selections == [2],"一覧の指タップは一度だけ選択する")
	await _mouse(point)
	_expect(selections == [2,2],"PCのマウスクリックでも同じ行を選択できる")
	_map_wheel(point,MOUSE_BUTTON_WHEEL_DOWN)
	await _frames()
	_expect(scroll.scroll_vertical > 0,"PCのマウスホイールでも同じ一覧が動く")
	scroll.scroll_vertical = 0
	await _frames()
	_map_touch(0,point,true)
	_map_touch(1,point+Vector2(10,0),true)
	_map_touch(1,point+Vector2(10,0),false)
	_map_touch(0,point,false)
	_map_touch(0,point,true)
	_map_touch(0,Vector2(2,2),false)
	await _frames()
	_expect(selections == [2,2],"指2本や一覧の外で離す操作は選択しない")
	_map_touch(0,point,true)
	var blocker: VBoxContainer = screen._overlay(270,0,true)
	_map_touch(0,point,false)
	await _frames()
	_map_touch(0,point,true)
	_map_touch(0,point,false)
	await _frames()
	_expect(selections == [2,2] and scroll.scroll_vertical == 0 and blocker.is_visible_in_tree(),
		"確認画面が手前にある間は背後の一覧を操作しない")
	screen._render()
	await _frames()

func _list_emulated_mouse(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event,true)

func _map_wheel(point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = point
	event.global_position = point
	root.push_input(event,true)

func _map_touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event,true)

# REQ-022-S04
func _check_map_legend() -> void:
	var legend := screen.find_child("MapLegend",true,false) as Control
	if not _expect(legend != null,"地図の下に図柄とラベルの凡例がある"):
		return
	var area := screen.find_child("MapArea",true,false) as Control
	_expect(legend.get_global_rect().position.y >= area.get_global_rect().end.y - 1.0,"凡例は地図の下に置く")
	var seen := {}
	for kind in ["current","wall","barrier","door","crate","site","base","offline","return","ai"]:
		var badge := screen.find_child("Legend_" + kind,true,false) as Control
		var icon := badge.find_child("Symbol",true,false) as TextureRect if badge != null else null
		if _expect(icon != null and icon.texture != null,"マップ用 SVG を表示する: " + kind):
			_expect(not seen.has(icon.texture),"意味が違う記号を別の図柄で示す")
			seen[icon.texture] = true
			_expect(legend.get_global_rect().encloses(badge.get_global_rect()),"凡例の図柄と名前が収まる: " + kind)
	_check_visible_controls(["MapLegend","Loadout","Return"])
	for kind in ["unknown","trail"]:
		_expect(screen.find_child("Legend_" + kind,true,false) != null,"未踏と通路の見本がある")
	_expect(_legend_uses_svg("base","link-2"),"接続済みのノードに鎖を使う")
	_expect(_legend_uses_svg("return","log-in"),"帰還先に入口への矢印を使う")
	_expect(_legend_uses_svg("offline","unlink-2"),"未接続のノードに切れた鎖を使う")
	_expect(_legend_uses_svg("site","radar"),"未確保のノードにレーダーを使う")
	var captions := {"current":"現在地","return":"帰還先","site":"未確保","offline":"未接続","base":"接続済み"}
	for kind in captions:
		var badge := screen.find_child("Legend_" + kind,true,false) as Control
		var caption := badge.get_child(1) as Label
		_expect(caption != null and caption.text == captions[kind],
			"凡例は帰還先と接続状態の呼び方を区別する")

# REQ-022-S03
func _check_resource_gauges() -> void:
	var game = screen.game
	var graph := screen.find_child("CapacityGauge",true,false) as Control
	if _expect(graph != null and graph.has_method("sectors"),"総容量は3層のグラフを使う"):
		var center_point := graph.size * 0.5
		_expect(graph.get_tooltip(center_point).is_empty(), "探索の容量リングは中央のホバー説明を出さない")
		var hover_radius := minf(graph.size.x,graph.size.y) * 0.5
		var sector_layers: Array = graph.call("sectors")
		for index in sector_layers.size():
			for sector in sector_layers[index]:
				var angle := (float(sector.start) + float(sector.end)) * 0.5 * TAU - PI * 0.5
				var point := center_point + Vector2.from_angle(angle) * hover_radius * float(CapacityRing.RADIUS_RATIOS[index])
				_expect(graph.get_tooltip(point).is_empty(), "探索の容量リングは各区画のホバー説明を出さない")
		var title := graph.find_child("CapacityTitle",true,false) as Label
		var total := graph.find_child("CapacityReading",true,false) as Label
		if _expect(title != null and total != null,"中央に総容量の見出しと値を表示する"):
			_expect(total.get_parent().get_children() == [title,total] and title.text == "リソース総量"
				and total.text == str(game.total_capacity()),
				"中央の文字は総容量の見出しと値の2つ")
			_expect(title.get_global_rect().end.y <= total.get_global_rect().position.y
				and total.get_theme_font_size("font_size") > title.get_theme_font_size("font_size"),
				"見出しの下に大きな値を表示する")
			var ring := graph.get_global_rect()
			var labels := (total.get_parent() as Control).get_global_rect()
			var center := ring.get_center()
			var corner := (labels.position-center).abs().max((labels.end-center).abs())
			var inner := minf(ring.size.x,ring.size.y)*0.5*(float(CapacityRing.RADIUS_RATIOS[0])-CapacityRing.STROKE_RATIO*0.5)
			_expect(corner.length() < inner - 2 and labels.get_center().distance_to(center) <= 1.0,
				"中央のラベルをリングの中心に揃える")
		var layers: Array = graph.call("sectors")
		var stock := Capacity.storage_needed(game.data,game.reserve_count())
		var occupied: Array = layers[2].filter(func(sector): return sector.kind == "stored")
		_expect(occupied.is_empty() if stock == 0 else occupied.size() == 1
			and is_equal_approx(occupied[0].end-occupied[0].start,float(stock)/game.total_capacity()),
			"ストレージ外周は基礎保管枠を引いた占有分に対応する")
		var ratio: float = float(game.connection_capacity()) / game.total_capacity()
		var connected: Array = layers[2].filter(func(sector): return sector.kind == "connected")
		_expect(connected.size() == 1 and is_equal_approx(connected[0].end-connected[0].start,ratio),
			"接続容量をネットワークの扇に反映する")
		_expect(layers.size() == 4 and _label("CapacityReading") == str(game.total_capacity()),"4層と中央の総容量を表示する")
		if int(game.capacity_budget().maintenance) > 0:
			_expect(layers[1][0].kind == "maintenance" and layers[2][0].kind == ("remaining" if game.maintenance > 0 else "empty")
				and layers[1][0].start == 0.0 and layers[2][0].start == 0.0
				and layers[1][1].kind == "storage"
				and layers[3].any(func(sector): return sector.kind == "unassigned"),
				"12時からエネルギー、ストレージが並び、常時負担は最外周の未配分に出る")


# REQ-022-S03
func _check_maintenance_move() -> void:
	var game = screen.game
	var graph := screen.find_child("CapacityGauge",true,false) as Control
	var before: Array = graph.call("sectors")
	var map := _map_geometry()
	var capacity: Dictionary = game.capacity_breakdown()
	var capacity_reading := _label("CapacityReading")
	var remaining: int = game.maintenance
	var previous_rate := _label("CapacityRate_maintenance")
	await _tile(1,5)
	_check_resource_gauges()
	_check_capacity_legend()
	_expect(previous_rate != _label("CapacityRate_maintenance"),"消費に合わせて凡例のエネルギーを更新する")
	graph = screen.find_child("CapacityGauge",true,false) as Control
	var after: Array = graph.call("sectors")
	_expect(_map_geometry() == map and game.capacity_breakdown() == capacity and _label("CapacityReading") == capacity_reading,
		"1歩のエネルギー消費で総容量の配分と地図の寸法が変わらない")
	_expect(game.maintenance == remaining-game.move_cost() and before[0] == after[0] and before[1] == after[1],
		"エネルギーだけを消費して内周と中周を維持する")
	var energy_end: float = before[1][0].end
	var other_arcs := func(sector): return sector.start >= energy_end
	_expect(after[2].filter(other_arcs) == before[2].filter(other_arcs)
		and before[2][0].kind == "maintenance" and after[2][0].kind == "maintenance"
		and after[2][0].end < before[2][0].end,"エネルギーを消費すると残量の弧だけが短くなる")

func _module_id(key: String, owner := "") -> int:
	for item in screen.game.inventory:
		if item.key == key and item.owner == owner:
			return item.id
	return -1

# REQ-022-S03
func _capture_partial_capacity() -> void:
	var game = screen.game
	var before: int = game.used_capacity()
	await _choose_part_family_for_item(_module_id("actions","sift"))
	await _click("Remove_%d" % _module_id("actions","sift"))
	await _click("CloseLoadout")
	await _resize_for_probe(Vector2i(800,540))
	_expect(game.used_capacity() == before - int(game.data.items.actions.cost) and game.capacity_breakdown().triggers == 0
		and game.capacity_breakdown().skill == 1,"トリガーモジュールを外した分だけ投入が減り両分類を保つ")
	_check_resource_gauges()
	_check_field_layout()
	var graph := screen.find_child("CapacityGauge",true,false) as Control
	var layers: Array = graph.call("sectors")
	var inner: Array = layers[0]
	if _expect(inner.size() == 1,"内周に総容量を表示する"):
		_expect(inner[0].end == 1.0,"採用品を外しても総容量の内周は一周")
	await _capture("capacity-mixed-800x540")
	if window_probe:
		await _resize_for_probe(Vector2i(1200,800))
		_check_field_layout()
		_check_resource_gauges()
		await _capture("capacity-mixed-1200x800")
		await _resize_for_probe(Vector2i(800,540))
	await _click("Loadout")
	await _choose_part_family_for_item(_module_id("actions"))
	await _click("Equip_%d" % _module_id("actions"))

# REQ-024-S01
func _record_roster_marks() -> void:
	for key in ["sift","pulse"]:
		roster_marks[key] = _crest_shape("RosterCrest_" + key)
		roster_mark_colors[key] = _crest_ink("RosterCrest_" + key)
	_expect(roster_mark_colors.sift.a > 0.0 and roster_mark_colors.pulse.a > 0.0
		and roster_mark_colors.sift != roster_mark_colors.pulse,"並んでいるユニットの紋を色でも区別する")
	_expect(not roster_marks.sift.is_empty() and not roster_marks.pulse.is_empty() and roster_marks.sift != roster_marks.pulse,"並んでいるユニットの紋を形で区別する")
	var patch := Crest.shape_for("patch",Crest.Kind.UNIT)
	_expect(patch != roster_marks.sift and patch != roster_marks.pulse,"修復ユニットを含む既定の3体を区別する")

func _check_roster_marks(prefix: String) -> void:
	for key in roster_marks:
		_expect(not roster_marks[key].is_empty() and roster_marks[key] == _crest_shape(prefix + key)
			and roster_mark_colors[key] == _crest_ink(prefix + key),"別の画面でもユニット %s の紋の形と色が一致する" % key)

# REQ-024-S02
func _crest_shape(identifier: String) -> Array:
	var mark := screen.find_child(identifier,true,false) as Control
	if mark == null:
		return []
	var polygons: Variant = mark.get("polygons")
	return polygons if polygons is Array else []

func _crest_ink(identifier: String) -> Color:
	var mark := screen.find_child(identifier,true,false) as Crest
	return mark.get("_ink") if mark != null else Color.TRANSPARENT

# REQ-017-S08
func _check_growth_rows(report: Dictionary) -> void:
	var table := screen.find_child("ReportGrowthGrid",true,false) as GridContainer
	if not _expect(table != null and table.columns == 4,"経験値と戦闘後レベルを同じ表に表示する"):
		return
	var columns := []
	for key in report.metrics:
		var names := ["ReportGrowthName_" + key,"ReportExperience_" + key,"ReportLevel_" + key,"ReportLevelChange_" + key]
		var cells := names.map(func(id): return table.get_node_or_null(id))
		if not _expect(cells.all(func(cell): return cell is Label),"全参加ユニットに成長の一行を表示する: " + key):
			continue
		var name_color: Color = cells[0].get_theme_color("font_color")
		_expect(name_color == (screen.find_child("ReportUnit_" + key,true,false) as Label).get_theme_color("font_color")
			and cells[1].get_theme_color("font_color") == screen.MUTED,"結果の名前だけに家紋由来の色を使い、経験値は変更しない")
		var expected_xp := int(report.xp_awards.get(key,{}).get("xp",0))
		var leveled: bool = report.level_ups.any(func(entry): return entry.key == key)
		_expect(cells[0].text == report.metrics[key].name and cells[1].text == "EXP +%d" % expected_xp
			and cells[2].text == "Lv.%d" % screen.game.stats(key).level and cells[3].text == ("↑" if leveled else ""),
			"名前、経験値、戦闘後レベルとレベルアップが一致する: " + key)
		var x := cells.map(func(cell): return roundi(cell.global_position.x))
		if columns.is_empty():
			columns = x
		else:
			_expect(x == columns,"ユニットの名前が違っても経験値とレベルの列を揃える")
	_expect(screen.find_child("ReportTeam",true,false).find_children("ReportLevel_*","Label",true,false).is_empty(),
		"レベルは実績表には重複表示しない")

# REQ-017-S08
func _check_report_metrics(report: Dictionary) -> void:
	var ring := screen.find_child("ReportTeamRing",true,false) as Control
	if not _expect(ring != null and ring.has_method("metric_span"),"クラスタ実績を指標とユニットの2層で表示する"):
		return
	var headings := {"damage":"与ダメージ","taken":"被ダメージ","healing":"回復"}
	var colors := []
	for key in report.metrics:
		var color: Color = ring.call("member_color",key)
		_expect(screen.find_child("ReportSwatch_" + key,true,false) == null,"ユニット名の横に色見本の四角は置かない")
		_expect(color == _crest_ink("ReportCrest_" + key) and not colors.has(color),
			"ユニットの色はグラフと家紋で一致する: " + key)
		colors.append(color)
		_expect(_label("ReportUnit_" + key) == report.metrics[key].name
			and _crest_shape("ReportCrest_" + key) == Crest.shape_for(key,Crest.Kind.UNIT),"ユニットの名前と家紋を凡例に表示する: " + key)
	var metric_colors := []
	var category := 0
	for field in headings:
		var span: Vector2 = ring.call("metric_span",field)
		_expect(span.is_equal_approx(Vector2(float(category)/3.0,float(category+1)/3.0)),
			"内円は与ダメージ、被ダメージ、回復を時計回りの3等分: " + field)
		category += 1
		var swatch := screen.find_child("ReportMetricSwatch_" + field,true,false) as ColorRect
		_expect(swatch != null and swatch.color == ring.call("metric_color",field) and not metric_colors.has(swatch.color)
			and _label("ReportMetricHeading_" + field) == headings[field],"内円の指標色と見出しの色見本を照合する: " + field)
		if swatch != null:
			metric_colors.append(swatch.color)
		var total := 0
		for actor in report.metrics.values():
			total += int(actor[field])
		_expect(_label("ReportTotal_" + field) == str(total),"指標単独の実数合計を表示する: " + field)
		var segments: Array = ring.call("sectors",field)
		var index := 0
		var cumulative := 0
		for key in report.metrics:
			var value := int(report.metrics[key][field])
			var share := "%d%%" % roundi(100.0*value/total) if total > 0 else "—"
			_expect(_label("ReportShare_%s_%s" % [key,field]) == share,
				"同じ指標のクラスタ合計で割合を表示する: %s %s" % [key,field])
			if value == 0:
				continue
			if not _expect(index < segments.size(),"正の実績にはリング区画がある: %s %s" % [key,field]):
				break
			var segment: Dictionary = segments[index]
			_expect(segment.member == key and is_equal_approx(segment.start,lerpf(span.x,span.y,float(cumulative)/total))
				and is_equal_approx(segment.end,lerpf(span.x,span.y,float(cumulative+value)/total)),
				"外円は親区画の中を指標別の割合で分ける: %s %s" % [key,field])
			cumulative += value
			index += 1
		_expect(index == segments.size() and cumulative == total,"0のユニットには区画なし、合計0なら外円が空: " + field)

# REQ-017-S08
func _check_initial_report_metrics() -> void:
	var scroll := screen.find_child("ReportScroll",true,false) as ScrollContainer
	var team := screen.find_child("ReportTeam",true,false) as Control
	if not _expect(scroll != null and team != null,"左列の先頭にクラスタ実績がある"):
		return
	var viewport := scroll.get_global_rect()
	_expect(viewport.encloses(team.get_global_rect()),"初期表示にリング、合計とユニット別割合が収まる")
	var ids := ["ReportTeamRing"]
	for field in ["damage","taken","healing"]:
		ids.append_array(["ReportTotal_" + field,"ReportMetricSwatch_" + field,"ReportMetricHeading_" + field])
	for key in screen.game.summary.metrics:
		ids.append("ReportUnit_" + key)
		for field in ["damage","taken","healing"]:
			ids.append("ReportShare_%s_%s" % [key,field])
	for id in ids:
		var control := team.find_child(id,true,false) as Control
		_expect(control != null and viewport.encloses(control.get_global_rect()),"左列の初期表示に収まる: " + id)

# REQ-017-S09
func _check_report_actions(scroll: ScrollContainer, report: Dictionary) -> void:
	if not _expect(report.has("ranked_actions"),"結果にユニット別の上位行動がある"):
		return
	for key in report.metrics:
		var identity := scroll.find_child("ActionIdentity_" + key,true,false) as Control
		_expect(identity != null and _label("ActionUnit_" + key) == report.metrics[key].name
			and _crest_shape("ActionReportCrest_" + key) == Crest.shape_for(key,Crest.Kind.UNIT),
			"ユニットの名前と家紋の下に集計を置く: " + key)
		var rows: Array = report.ranked_actions[key]
		var table := scroll.find_child("ReportActionTable_" + key,true,false) as GridContainer
		if rows.is_empty():
			_expect(table == null and _label("ReportNoActions_" + key) == "実行なし","実行0件を短く表示する: " + key)
			continue
		if not _expect(table != null and table.columns == 3 and table.get_child_count() == 3*(1+rows.size()),
			"実行件数に合わせてユニットごとに3列表を表示する: " + key):
			continue
		var expected := ["種別","内容","回数"]
		for entry in rows:
			expected.append_array(["トリガー" if entry.source == "trigger" else "プロトコル",entry.content,"%d 回" % entry.count])
		var viewport := scroll.get_global_rect()
		for index in expected.size():
			var cell := table.get_child(index) as Control
			var visible_text: String = cell.get_parsed_text() if cell is RichTextLabel else cell.text
			_expect(visible_text == expected[index],"上位行動の種別、設定内容、回数を表示する")
			if cell != null:
				var rect := cell.get_global_rect()
				_expect(rect.position.x >= viewport.position.x and rect.end.x <= viewport.end.x+0.1,
					"最小を含む画面で全3列を横切れなく表示する")

# REQ-017-S07, REQ-017-S09
func _check_initial_action_table() -> void:
	var scroll := screen.find_child("ReportScroll",true,false) as ScrollContainer
	var table := screen.find_child("ReportActionTable_sift",true,false) as GridContainer
	_expect(scroll != null and table != null and scroll.get_global_rect().encloses(table.get_global_rect()),
		"最終AI戦でトリガーを含む表と獲得候補を初期表示で同時に読める")

# REQ-017-S06
func _check_battle_supply(report: Dictionary) -> void:
	var expense := screen.find_child("ExpenseBreakdown",true,false) as Label
	var outcome := screen.find_child("BattleResult",true,false) as Label
	_expect(screen.find_child("BattleSupplyBar",true,false) == null,"戦闘結果上部のエネルギー横棒を外す")
	if not _expect(expense != null and outcome != null,"要約とエネルギー内訳を表示する"):
		return
	var banner := outcome.get_parent() as HBoxContainer
	_expect(expense.get_parent() == banner.get_parent() and expense.get_index() == banner.get_index()+1,
		"エネルギー数値行を要約の直下に置く")
	var expected := "エネルギー   戦闘中回復 %d   /   戦後回復 %d   /   合計 %d   ·   残り %d" % [
		report.battle_spend,report.after_spend,report.total_spend,report.starting_maintenance-report.total_spend]
	_expect(expense.text == expected,"エネルギーの消費3項目と残りの実数を表示する")

func _check_tile_mark(identifier: String, kind: String, meaning: String) -> void:
	var cell := screen.find_child(identifier,true,false) as Button
	var legend := screen.find_child("Legend_" + kind,true,false) as Control
	if not _expect(cell != null and legend != null and cell.get_tooltip().is_empty() and cell.accessibility_name.contains(meaning),"地図で識別できる " + meaning):
		return
	var icon := cell.find_child("Symbol",true,false) as TextureRect
	var sample := legend.find_child("Symbol",true,false) as TextureRect
	if kind in ["unknown","trail"]:
		_expect(icon == null and cell.text == ("·" if kind == "trail" else ""),"未踏と通路の記号を区別する")
	else:
		_expect(icon != null and sample != null and icon.texture == sample.texture and minf(icon.size.x,icon.size.y) >= 20.0,
			"マスと凡例が同じ SVG を使う: " + meaning)

# REQ-018-S01
func _check_part_columns() -> void:
	var table := screen.find_child("PartsTable",true,false) as Control
	if _expect(table != null,"モジュールをひとつの一覧にまとめる"):
		var content := table.get_parent() as Control
		var title := table.get_node("ReservePartsTitle") as Label
		var first := screen.find_child("PartName_1",true,false) as Label
		var action := screen.find_child("Remove_1",true,false) as Button
		_expect(is_equal_approx(title.global_position.x,content.global_position.x)
			and is_equal_approx(first.global_position.x,content.global_position.x)
			and is_equal_approx(action.get_global_rect().end.x,content.get_global_rect().end.x),
			"見出しとモジュール名を左に、操作ボタンを右に揃える")
	var tuning: Dictionary = screen.game.data
	var blade: Dictionary = tuning.items.cutter
	var armor: Dictionary = tuning.items.mesh
	var attack := screen.find_child("PartPower_1",true,false) as HBoxContainer
	var success := screen.find_child("PartSuccess_1",true,false) as Label
	var effect := screen.find_child("PartEffect_1",true,false) as Label
	var capacity := screen.find_child("PartCapacity_1",true,false) as Label
	_expect(screen.find_child("PartKind_1",true,false) == null and attack != null and success != null
		and effect != null and capacity != null and _part_reading("PartPower_1") == "攻撃 %d +%d" % [int(blade.value),int(screen.game.stats("sift").attack)]
		and success.text == "成功率 %d%%" % int(blade.weapon.get("rate",tuning.reliability.weapon))
		and effect.text == "効果 なし" and _label("PartOwner_1") == "GLITCH",
		"武器種別を繰り返さず、攻撃、個体の基礎成功率、効果、装着先を表示する")
	if attack != null and success != null and effect != null and capacity != null:
		_expect(attack.get_index()+1 == success.get_index() and success.get_index()+1 == effect.get_index()
			and effect.get_index()+1 == capacity.get_index(), "武器の成功率を攻撃と効果の間に並べる")
	await _choose_part_family("armor_cut")
	_expect(screen.find_child("PartKind_2",true,false) == null and screen.find_child("PartSuccess_2",true,false) == null
		and _label("PartPower_2") == "防御 +%d" % armor.value and _label("PartEffect_2") == "耐性 延焼",
		"防具には防御と耐性だけを出し、武器用の成功率を出さない")
	await _choose_part_family("drive")
	_expect(screen.find_child("PartKind_3",true,false) == null and _label("PartOwner_3").is_empty(),"予備品の装着先は空欄にする")


# REQ-018-S03
func _check_weapon_equipment_deltas() -> void:
	var game = screen.game
	var stored: Array = game.inventory.duplicate(true)
	var weapon: int = game.grant("cutter")
	game.data.items.test_blade = game.data.items.cutter.duplicate(true)
	game.data.items.test_blade.value = 14
	var double_digit: int = game.grant("test_blade")
	var boost: int = game.grant("force","sift")
	await _choose_part_family("blade")
	screen._render()
	await _frames()
	var base_rate: int = game.weapon_rate(game.data.items.cutter)
	var atk: int = game.stats("sift").attack
	var equipped := screen.find_child("PartSuccess_1",true,false) as RichTextLabel
	_expect(equipped != null and equipped.text.contains("[color=")
		and equipped.get_parsed_text() == "成功率 %d%% −4pt" % base_rate
		and _part_reading("PartPower_1") == "攻撃 5 +%d" % atk
		and _part_reading("PartPower_%d" % weapon) == "攻撃 5"
		and _part_reading("PartSuccess_%d" % weapon) == "成功率 %d%%" % base_rate,
		"採用中のATKと命中の減少だけを色付きで併記し、予備品は基礎値だけ")
	var units := screen.find_child("PartPowerBase_1",true,false) as Label
	var tens := screen.find_child("PartPowerBase_%d" % double_digit,true,false) as Label
	_expect(units != null and tens != null and units.text == "5" and tens.text == "14"
		and units.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT and tens.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
		and is_equal_approx(units.get_global_rect().end.x,tens.get_global_rect().end.x),"採用品と予備品で基礎攻撃力の一の位を揃える")
	_expect(screen.find_child("LoadoutStatsSummary",true,false) == null,"タブとストレージの間には概要を置かない")
	var hunger: int = game.grant("flux_core","sift")
	screen._render()
	await _frames()
	_expect(_part_reading("PartSuccess_1") == "成功率 %d%% −10pt" % base_rate,"標準と喰の命中補正を加算する")
	game.module_instance(boost).owner = ""
	screen._render()
	await _frames()
	_expect(_part_reading("PartSuccess_1") == "成功率 %d%% −6pt" % base_rate,"喰の命中補正は6ポイント")
	game.module_instance(hunger).owner = ""
	game.data.items.cutter.weapon.rate = 90
	game.data.items.test_aim = {"name":"テスト照準","catalog_family":"stabilizer","kind":"gear","cost":5,"stat":"accuracy","value":15}
	game.grant("test_aim","sift")
	screen._render()
	await _frames()
	_expect(_part_reading("PartSuccess_1") == "成功率 90% +10pt","100%で止まる実際の補正量を示す")
	game.data.items.cutter.weapon.erase("rate")
	game.inventory = stored
	game.data.items.erase("test_aim")
	game.data.items.erase("test_blade")
	screen._render()
	await _frames()

# REQ-018-S04
func _check_loadout_capacity_bar(selected: String) -> void:
	var parts := screen.find_child("PartsTab",true,false) as Button
	var tactical := screen.find_child("LinesTab",true,false) as Button
	var reading := screen.find_child("LoadoutUsage",true,false) as Control
	var bar := screen.find_child("LoadoutStorageBar",true,false) as Control
	var title := screen.find_child("LoadoutStorageTitle",true,false) as Label
	var numbers := screen.find_child("LoadoutStorageReading",true,false) as Label
	if not _expect(parts != null and tactical != null and reading != null and bar != null and numbers != null, "編成の切替行にバーと使用量 / 総量を表示する"):
		return
	_expect(parts.get_parent() == reading.get_parent() and tactical.get_parent() == reading.get_parent()
		and is_equal_approx(reading.get_global_rect().end.x,(parts.get_parent() as Control).get_global_rect().end.x)
		and tactical.get_global_rect().end.x <= reading.global_position.x
		and bar.get_global_rect().end.x < numbers.global_position.x,
		"切替ボタンと重ならず、容量表示を右端に揃える")
	_check_loadout_switch_colors(parts,tactical,selected == "storage")
	_expect(title != null and title.text == "ストレージ" and title.get_global_rect().end.x < bar.global_position.x,
		"ストレージのラベルをバーの左に1つ表示する")
	_expect(reading.find_children("*","Label",true,false).size() == 2
		and bar.find_children("*","Label",true,false).is_empty()
		and bar.find_children("*","ProgressBar",true,false).is_empty()
		and screen.find_child("LoadoutUsage_modules",true,false) == null
		and screen.find_child("LoadoutUsage_storage",true,false) == null,
		"用途名を並べず、名称1つ、バー1本、合計数値を表示する")
	var amounts: Dictionary = screen.game.module_usage()
	amounts["stored"] = int(screen.game.storage_usage().stock)
	var total := int(screen.game.capacity_budget().storage)
	var used := Capacity.total(amounts)
	_expect(numbers.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
		and is_equal_approx(numbers.global_position.x-bar.get_global_rect().end.x,12.0),
		"バーと使用量の実際の余白を約半分にする")
	_expect(numbers.text == "%d / %d" % [used,total],"使用量は空きを除く容量で、総量はストレージの配分量")
	amounts["empty"] = maxi(0,total-used)
	var colors: Dictionary = CapacityRing.PALETTES[CapacityRing.Layer.MODULES].merged({
		"stored":CapacityRing.PALETTES[CapacityRing.Layer.OUTER].stored,
		"empty":preload("res://game/resource_allocation_flow.gd").FREE_BAND,
	})
	var offset := 0
	var expected_dividers := []
	for kind: String in Capacity.MODULE_USES + ["stored","empty"]:
		var segment := bar.get_node_or_null("LoadoutStorage_"+kind) as ColorRect
		var amount := int(amounts[kind])
		var measure := float(maxi(1,total))
		_expect((segment == null if amount == 0 else segment != null and segment.color == colors[kind]
			and is_equal_approx(segment.anchor_left,float(offset)/measure)
			and is_equal_approx(segment.anchor_right,float(offset+amount)/measure)),
			"ストレージで共通の容量比と色を使う: "+kind)
		if amount > 0 and offset > 0:
			expected_dividers.append(float(offset)/measure)
		offset += amount
	var dividers := bar.find_children("LoadoutStorageDivider_*","ColorRect",false,false)
	if _expect(dividers.size() == expected_dividers.size(),"区間の縦線は0幅を除いた境目だけに出す"):
		for index in dividers.size():
			var divider := dividers[index] as ColorRect
			_expect(is_equal_approx(divider.anchor_left,expected_dividers[index])
				and is_equal_approx(divider.offset_right-divider.offset_left,1.0), "使用区間の境目に1pxの縦線を出す")

# REQ-036-S01
func _check_loadout_switch_colors(parts: Button, tactical: Button, is_storage: bool) -> void:
	var chosen := parts if is_storage else tactical
	var other := tactical if is_storage else parts
	for state in ["normal","hover","pressed"]:
		var selected_style := chosen.get_theme_stylebox(state) as StyleBoxFlat
		var other_style := other.get_theme_stylebox(state) as StyleBoxFlat
		_expect(selected_style != null and other_style != null
			and selected_style.bg_color.get_luminance() > other_style.bg_color.get_luminance()
			and selected_style.border_width_bottom == other_style.border_width_bottom
			and selected_style.border_color == other_style.border_color,
			"選択中の切替ボタンは下線ではなく背景で区別する: " + str(chosen.name))
	_expect(chosen.get_theme_color("font_color") == other.get_theme_color("font_color"),
		"切替ボタンの文字は同じ色にする")


# REQ-018-S03, REQ-087-S01
func _check_part_family_tabs() -> void:
	var tabs := screen.find_child("PartFamilyTabs",true,false) as TabBar
	var main_tab := screen.find_child("PartsTab",true,false) as Button
	_expect(main_tab != null and main_tab.text == "モジュール","編成管理のタブ名はモジュール")
	var nav := screen.find_child("PartFamilyNavigation",true,false) as ModuleFamilyNavigator
	if not _expect(tabs != null and nav != null,"手持ちの大分類と種類タブを切り替える"):
		return
	_expect(tabs.current_tab == 0 and tabs.get_tab_metadata(0) == "blade","初回は先頭の分類を選ぶ")
	_expect(nav.groups == {"cut":["blade"],"armor":["armor_cut"],"support":["drive"],
		"expansion":["control_memory"]} and tabs.tab_count == 1 and not tabs.scrolling_enabled,
		"所持中の大分類だけを表示し、現在の大分類内の種類だけをタブに出す")
	var common := screen.find_child("PartFamilyProfile",true,false) as Label
	var features := screen.find_child("PartFamilyIntro",true,false) as Label
	_expect(features != null and not features.text.is_empty() and common != null and common.text.contains("回数: 1"),
		"分類タブの直下に特徴と共通の攻撃範囲・回数を示す")
	_expect(screen.find_child("Remove_1",true,false) != null and screen.find_child("PartName_2",true,false) == null,
		"分類に合う採用品だけを表示し、解除操作を維持する")
	await _choose_part_family("drive")
	_expect(screen.find_child("Equip_3",true,false) != null and screen.find_child("PartName_1",true,false) == null,
		"別分類に切り替えると該当する予備品だけを表示する")
	await _click("LinesTab")
	await _click("PartsTab")
	_expect(screen._parts_family == "drive","タクティカルから戻っても有効な分類を保つ")

func _choose_part_family_for_item(id: int) -> void:
	var instance: Dictionary = screen.game.module_instance(id)
	await _choose_part_family(screen.game.data.items[instance.key].catalog_family)

func _choose_part_family(family: String) -> void:
	await _select_nav_family("Part",family)

# REQ-042-S02
func _check_roster_selection(selected: String, other: String, unit_name: String) -> void:
	var row := screen.find_child("RosterEntry_" + selected,true,false) as Control
	var mark := screen.find_child("RosterSelection_" + selected,true,false) as Line2D
	_expect(row != null and mark != null and mark.get_parent() == row and mark.get_point_count() == 2
		and mark.get_point_position(0).x == mark.get_point_position(1).x
		and mark.get_point_position(0).x <= 0.0 and mark.get_point_position(1).y > row.size.y / 2.0
		and screen.find_child("RosterSelection_" + other,true,false) == null
		and _label("DetailUnitName") == unit_name,
		"左端の目印は選択中の1行だけにあり、詳細と同じユニットを示す: " + unit_name)

# REQ-042-S01
func _check_roster_comparison() -> void:
	var detail := screen.find_child("UnitStats",true,false) as HBoxContainer
	var first_entry := screen.find_child("RosterEntry_sift",true,false) as VBoxContainer
	var second_entry := screen.find_child("RosterEntry_pulse",true,false) as VBoxContainer
	var divider := screen.find_child("RosterDivider_pulse",true,false) as HSeparator
	var placement := screen.find_child("OpenUnitFormation",true,false) as Button
	_expect(first_entry != null and second_entry != null and divider != null
		and first_entry.get_parent() == divider.get_parent() and second_entry.get_parent() == divider.get_parent()
		and placement != null and placement.get_parent() == first_entry.get_parent() and placement.get_index() == 0
		and divider.get_index() == first_entry.get_index()+1 and second_entry.get_index() == divider.get_index()+1
		and not is_instance_valid(screen.find_child("RosterDivider_sift",true,false)),
		"配置ボタンを一覧より上に置き、隣り合うユニットだけを線で区切る")
	for unit in ["sift","pulse"]:
		var card_chart := screen.find_child("RosterStats_" + unit,true,false) as HBoxContainer
		if not _expect(card_chart != null and card_chart.get_child_count() == 5,"左のカードには能力の縦棒を5本出す: " + unit):
			return
		_expect(_label("SortieLabel_" + unit) == ("稼働" if unit == "sift" else ""),"オンのトグルの横にだけ稼働を表示する")
		var expected: Dictionary = screen.game.stats(unit)
		var keys := ["hp","attack","armor","speed","cyb"]
		for index in keys.size():
			var bar := card_chart.get_child(index) as ProgressBar
			var reference := detail.get_child(index).get_node("Bar") as ProgressBar
			_expect(bar != null and not bar.show_percentage and bar.fill_mode == ProgressBar.FILL_BOTTOM_TO_TOP
				and bar.get_theme_stylebox("background") is StyleBoxEmpty and reference.get_theme_stylebox("background") is StyleBoxEmpty
				and bar.max_value == reference.max_value and bar.value == minf(expected[keys[index]],reference.max_value)
				and bar.get_theme_stylebox("fill").bg_color == reference.get_theme_stylebox("fill").bg_color,
				"一覧と詳細は能力ごとに同じ色と尺度を使い、一覧では数値を出さない")

# REQ-042-S03
func _check_roster_levels() -> void:
	var previous: int = screen.game._levels["pulse"]
	screen.game._levels["pulse"] = 12
	await _click("CloseLoadout")
	await _click("Loadout")
	var active_level := screen.find_child("RosterLevel_sift",true,false) as Label
	var waiting_level := screen.find_child("RosterLevel_pulse",true,false) as Label
	var waiting_name := screen.find_child("Member_pulse",true,false) as Button
	if _expect(active_level != null and waiting_level != null and waiting_name != null,"稼働と待機の両方のレベルを表示する"):
		_expect(active_level.text == "Lv.%d" % screen.game._levels["sift"] and waiting_level.text == "Lv.12",
			"レベルは選択や稼働によらず各ユニットの現在値を示す")
		_expect(waiting_level.get_parent() == waiting_name.get_parent()
			and waiting_level.position.x >= waiting_name.get_rect().end.x
			and is_equal_approx(waiting_level.get_global_rect().end.x,active_level.get_global_rect().end.x),
			"レベルを名前と同じ段の右端に揃える")
	await _capture("roster-levels")
	screen.game._levels["pulse"] = previous
	await _click("CloseLoadout")
	await _click("Loadout")

# REQ-041-S01
func _check_unit_stat_bars() -> void:
	var chart := screen.find_child("UnitStats",true,false) as HBoxContainer
	var config: Dictionary = screen.game.data
	var start: Dictionary = config.characters.sift
	var expected := {"VIT":int(start.hp),"ATK":int(start.attack),"DEF":int(start.armor)+int(config.items.mesh.value),
		"SPD":int(start.speed),"CYB":int(start.cyb)}
	_expect(screen.find_child("GearProtocolLimits",true,false) == null,"ギア枠などの集計行を表示しない")
	if not _expect(chart != null and chart.get_child_count() == 5,"5能力を棒で表示する"):
		return
	var readout := screen.find_child("UnitReadout",true,false) as Label
	var roster_name := screen.find_child("Member_sift",true,false) as Button
	var expected_readout := "Lv.1   HP %d/%d   ·   EXP 0 / %d" % [start.hp,start.hp,config.progression.xp_by_level[0]]
	_expect(readout != null and readout.get_parent() == chart.get_parent() and readout.text == expected_readout
		and roster_name != null and roster_name.text == start.name,
		"左ペインの名前は維持し、詳細のレベル・HP・経験値と能力を同じ行に置く")
	var titles: Array[String] = []
	for stat in chart.get_children():
		var name_label: Label = stat.get_node("Readout/Title")
		var value_label: Label = stat.get_node("Readout/Value")
		var bar: ProgressBar = stat.get_node("Bar")
		var code := name_label.text
		titles.append(code)
		if not _expect(expected.has(code),"チャートには5能力だけを出す"):
			return
		_expect(value_label.text == str(expected[code]) and bar.value == minf(expected[code],bar.max_value)
			and bar.max_value == 100 and not bar.show_percentage,"実数と棒の両方に能力を反映する: " + code)
	_expect(titles == ["VIT","ATK","DEF","SPD","CYB"],"左からVIT、ATK、DEF、SPD、CYBの順に並べる")

# REQ-018-S01
func _check_first_part_preview() -> void:
	var cost := screen.find_child("PartCapacity_3",true,false) as Label
	var button := screen.find_child("Equip_3",true,false) as Button
	var price := int(screen.game.data.items.clock.cost)
	_expect(cost != null and cost.text == "容量 %d" % price and not _has_text("採用後")
		and cost.get_theme_color("font_color") != screen.RED and button != null and not button.disabled,
		"採用できる予備品は容量だけを通常色で表示する")
	await _capture("part-capacity-available")

# REQ-018-S01, REQ-001-S06
func _check_over_capacity_preview() -> void:
	var game = screen.game
	var held: Array = game.inventory.duplicate(true)
	var old_price: int = int(game.data.items.clock.cost)
	var price: int = int(game.capacity_budget().storage)+1
	game.data.items.clock.cost = price
	await _choose_part_family("drive")
	screen._render()
	await _frames()
	_expect(_label("PartFamilyIntro").contains("性能を補う"),"駆動系の分類説明を確認する")
	var cost := screen.find_child("PartCapacity_3",true,false) as Label
	var button := screen.find_child("Equip_3",true,false) as Button
	_expect(cost != null and cost.text == "容量 %d" % price and cost.get_theme_color("font_color") == screen.RED
		and button != null and button.tooltip_text.contains("ストレージ予算") and not _has_text("採用後"),
		"容量不足なら容量だけ赤く、理由は採用ボタンで確認できる")
	await _click("Equip_3")
	_expect(game.inventory == held and game.notice.contains("ストレージ予算"),"容量超過の品は状態を変えず採用を拒否する")
	await _capture("04-capacity-limit")
	game.data.items.clock.cost = old_price
	if display_probe:
		await _check_scroll_end("PartsScroll")

# REQ-017-S04
func _check_wipe_details() -> void:
	screen._start()
	await _frames()
	await _click("Loadout")
	_expect(not initial_mark.is_empty() and _crest_shape("RosterCrest_sift") == initial_mark,"ゲームを最初から始めてもユニットの紋が一致する")
	await _click("LinesTab")
	await _select("Target_0",2)
	await _select("Action_0",0)
	await _click("AddLine")
	await _select("Action_1",2)
	await _click("CloseLoadout")
	await _tile(2,1)
	var game = screen.game
	if not _expect(game.combat != null,"検証用の交戦を開始する"):
		return
	await _click("PauseBattle")
	for tick in range(60):
		if game.combat == null:
			break
		await _click("StepBattle")
		_check_latest_actor_crest()
	await _close_protocol_analysis()
	if not _expect(_label("BattleResult") == "全滅", "全滅の短い要約"):
		return
	_check_reward_list(0)
	_check_result_columns(0)
	_check_report_metrics(game.summary)
	_check_initial_report_metrics()
	if window_probe:
		for dims in [Vector2i(800,540),Vector2i(1200,800)]:
			await _resize_for_probe(dims)
			_check_result_columns(0)
			_check_initial_report_metrics()
			await _capture("no-reward-%dx%d" % [dims.x,dims.y])
	var cause := _label("OutcomeDetails")
	_expect(cause.contains("味方が全滅したため帰還") and _label("LastHit").contains("回収屋 → GLITCH"), "敗因、最後の被弾と帰還を詳細に表示する")
	var enemy: Dictionary = game.data.enemies.scout
	var damage := int(enemy.attack + enemy.attack_power - game.data.characters.sift.armor - game.data.items.mesh.value)
	var initial_hp := int(game.data.characters.sift.hp)
	var expected_passes := ceili(float(initial_hp) / damage)
	var reasons: Dictionary = game.summary.passed.sift
	var reason := "1行 攻撃は敵のみ / 2行 回復は味方のみ"
	var passes := int(reasons.get(reason,0))
	_expect(reasons.size() == 1 and passes == expected_passes,
		"見送り理由は1種類で、防具の防御を反映した被弾回数と一致する")
	_expect(_label("ReportNoActions_sift") == "実行なし" and not _has_text(reason),
		"見送りと理由を行動ランキングには入れない")
	_expect(_crest_shape("LastAttackerCrest") == enemy_marks.get("scout",[]),"全滅結果でも同じ敵種の紋を使う")
	await _capture("09-wipe-details")

# REQ-017-S05
func _check_escape_details() -> void:
	await _click("ContinueBattle")
	_check_capacity_legend()
	_expect(_label("CapacityRate_maintenance") == "%d / %d" % [screen.game.maintenance_limit(),screen.game.maintenance_limit()-int(screen.game.data.base_maintenance)],"全滅結果を閉じた後は凡例が満量を示す")
	screen._start()
	await _frames()
	await _click("Loadout")
	var chosen := screen.find_child("Member_sift",true,false) as Button
	var name_style := chosen.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(chosen.get_theme_color("font_color") == (screen.find_child("DetailUnitName",true,false) as Label).get_theme_color("font_color") and name_style.bg_color.a == 0.0
		and name_style.get_border_width(SIDE_LEFT) == 0,"編成の一覧と詳細で名前の色を揃え、名前には枠を付けない")
	await _click("LinesTab")
	_check_loadout_capacity_bar("tactical")
	await _select("Target_0",2)
	await _select("Action_0",screen.game.available_actions("sift").find("guard"))
	await _click("CloseLoadout")
	await _tile(2,1)
	if not _expect(screen.game.combat != null,"防御だけの交戦を開始する"):
		return
	await _click("PauseBattle")
	# 命中は最低1ダメージになるので、膠着は双方の防御で再現する。
	for enemy: Dictionary in screen.game.combat.enemies:
		enemy.lines = [{"target":"self","action":"guard"}]
	for tick in range(3):
		await _click("StepBattle")
		_check_latest_actor_crest()
		if screen.game.combat != null and screen.game.combat.history.back().kind == "pass":
			_expect(_latest_log("Result") == "行動なし" and _latest_log("Extra") == "順番送り"
				and not _has_text("設定行なし"),"順番送りは実際の結果だけを表示する")
	await _close_protocol_analysis()
	if not _expect(_label("BattleResult") == "敵逃走","膠着した交戦の短い要約"):
		return
	_expect(_label("OutcomeDetails") == "HPとエネルギーが変わらず敵が逃走し、撃破済みの敵だけが報酬の対象", "膠着による決着を詳細で確認する")

# REQ-024-S03
func _check_enemy_marks(actors: Array) -> void:
	for index in actors.size():
		var key: String = actors[index].key
		var shape := _crest_shape("EnemyCrest_%d" % index)
		_expect(not shape.is_empty() and shape != initial_mark,"敵の名前横に敵用の紋がある: " + key)
		if enemy_marks.has(key):
			_expect(shape == enemy_marks[key],"同じ敵種で紋が一致する: " + key)
		else:
			_expect(not enemy_marks.values().has(shape),"既定の敵種ごとに紋が異なる: " + key)
			enemy_marks[key] = shape
		_expect(_label("FighterName_enemy_%d" % index).begins_with(actors[index].name),"既存の敵名と同種の番号が読める")
		var suffix := "enemy_%d" % index
		_expect(_label("FighterHp_"+suffix) == "HP" and _label("FighterHpCurrent_"+suffix) == str(actors[index].hp)
			and _label("FighterHpMax_"+suffix) == str(actors[index].max_hp),"HP のラベルと数値を別々に表示する")
		if index > 0:
			for prefix: String in ["FighterHp_","FighterHpCurrent_","FighterHpDivider_","FighterHpMax_"]:
				var current := screen.find_child(prefix+suffix,true,false) as Control
				var first := screen.find_child(prefix+"enemy_0",true,false) as Control
				_expect(current != null and first != null and is_equal_approx(current.get_global_rect().position.x,first.get_global_rect().position.x),"HP の各項目を同じ位置に揃える: "+prefix)
	var battle_panel := screen.find_child("BattlePanel",true,false) as Control
	if battle_panel != null:
		_expect(battle_panel.find_child("PartyCrestBattle",true,false) == null,"戦闘にはクラスタの紋を置かない")
		for label in battle_panel.find_children("*","Label",true,false):
			_expect(label.text not in ["味方","敵"],"戦闘画面に味方や敵の陣営見出しを置かない")

# REQ-038-S01
func _check_unit_formation_editor() -> void:
	if not _expect(screen.find_child("OpenUnitFormation",true,false) is Button,"編成管理からユニット配置を開ける"):
		return
	var original = screen.game
	var config: Dictionary = original.data.duplicate(true)
	screen.game = original.get_script().new(config,original.seed)
	for key in ["pulse","patch"]:
		screen.game.recruited.append(key)
		screen.game.active.append(key)
		screen.game._init_character(key)
	screen._render()
	await _frames()
	await _click("OpenUnitFormation")
	_expect(_label("FormationHint") == "ユニットを選んで配置を変更","配置の案内ではユニットと呼ぶ")
	var board := screen.find_child("UnitFormationGrid",true,false) as GridContainer
	_expect(board != null and board.columns == 3 and board.get_child_count() == 18,"編集画面も横3×縦6")
	_expect(screen.find_child("CloseLoadout",true,false) == null,"編成管理と配置を同時に操作しない")
	var trace := screen.find_child("EditFormationCrest_sift",true,false) as Control
	if not _expect(trace != null,"出撃ユニットの家紋を表示する"):
		return
	await _mouse(trace.get_global_rect().get_center())
	_expect(_label("FormationHint") == "光るマスへ移動／別のユニットと入れ替え","選択後もユニットと呼ぶ")
	_expect(screen.find_child("FormationTarget_0_2",true,false) != null and screen.find_child("FormationTarget_2_2",true,false) == null,
		"選択後に枠が収まる置き先だけを示す")
	await _click("FormationTile_0_2")
	await _click("CloseUnitFormation")
	_expect(screen.game.ally_formation().sift == Vector2i(1,2),"閉じるとドラフトを破棄する")
	await _click("OpenUnitFormation")
	await _click("FormationTile_1_3")
	await _click("FormationTile_0_2")
	await _click("FormationTile_1_3")
	await _click("FormationTile_1_1")
	await _click("ApplyUnitFormation")
	_expect(screen.find_child("OpenUnitFormation",true,false) != null
		and screen.game.ally_formation() == {"sift":Vector2i(0,0),"pulse":Vector2i(0,2),"patch":Vector2i(0,4)},
		"空きへの移動と別の家紋との入れ替えを適用し、編成管理へ戻る")
	await _click("OpenUnitFormation")
	await _send_key(KEY_ESCAPE)
	_expect(screen.find_child("OpenUnitFormation",true,false) != null,"Esc でも配置だけを閉じる")
	await _click("CloseLoadout")
	_expect(screen.game.start_battle(["scout","patrol"],false),"確定した配置で次の戦闘を始める")
	screen._paused = true
	screen._render()
	await _frames()
	_expect(screen.game.combat.allies.map(func(actor): return [actor.key,actor.row,actor.formation_cell]) ==
		[["sift",0,Vector2i.ZERO],["pulse",1,Vector2i(0,2)],["patch",2,Vector2i(0,4)]],"3体を入れ替えても同じ出撃順で配置を戦闘に引き継ぐ")
	_check_battle_formation()
	await _check_retreat_button()
	screen._paused = false
	screen._editor = true
	screen.game = original
	screen._render()
	await _frames()

# REQ-044-S02
func _check_retreat_button() -> void:
	var battle: Combat = screen.game.combat
	var retreat := screen.find_child("RetreatBattle",true,false) as Button
	if not _expect(retreat != null and retreat.text == "逃走" and retreat.theme_type_variation == &"DangerAction","戦闘中に赤系の逃走操作を出す"):
		return
	battle.data.retreat.base_percent = 0
	battle.data.retreat.spd_percent_per_point = 0
	await _click("RetreatBattle")
	retreat = screen.find_child("RetreatBattle",true,false) as Button
	_expect(retreat != null and retreat.disabled and _label("RetreatFeedback").contains("逃走失敗"),"失敗を表示し、このラウンドの操作を無効にする")
	battle.round_number += 1
	battle.data.retreat.base_percent = 100
	screen._render()
	await _frames()
	await _click("RetreatBattle")
	await _close_protocol_analysis()
	_expect(_label("BattleResult") == "逃走","逃走ボタンから結果画面まで進める")
	await _click("ContinueBattle")
	_expect(screen.game.combat == null and screen.game.summary.is_empty(),"現在地の探索に戻る")

# REQ-037-S01
func _check_battle_formation() -> void:
	var panes := screen.find_child("BattleFormation",true,false) as HBoxContainer
	if not _expect(panes != null,"戦闘に4ペインの上段を置く"):
		return
	_expect(panes.get_children().map(func(pane): return str(pane.name))
		== ["BattleAllies","BattleAllyFormation","BattleEnemyFormation","BattleEnemies"],"情報と配置を指定順に置く")
	_expect(panes.get_child(0).size.x >= 295.0 and panes.get_child(3).size.x >= 295.0,"左右の情報欄に幅を取る")
	var legend := screen.find_child("BattleGlyphLegend",true,false) as Control
	_expect(legend != null and legend.get_global_rect().end.y <= panes.global_position.y
		and legend.global_position.x > panes.global_position.x
		and legend.find_child("LegendResistance",true,false) != null
		and legend.find_child("LegendResistance",true,false).get_children().map(func(child): return str(child.name) if child is TextureRect else child.text) == ["frame","対属性・効果"]
		and legend.find_child("Legend_burn",true,false) != null
		and legend.find_child("Legend_armor",true,false) != null
		and legend.find_child("Legend_extreme",true,false) == null and legend.find_child("Legend_down",true,false) == null,"戦闘の凡例は上段右寄りに置き、対属性と効果を読める")
	var scroll := screen.find_child("BattleLogScroll",true,false) as Control
	_expect(scroll != null and panes.get_global_rect().end.y <= scroll.global_position.y,"戦闘ログは4ペインの下に置く")
	for side: String in ["ally","enemy"]:
		var ally := side == "ally"
		var board := screen.find_child("AllyFormationGrid" if ally else "EnemyFormationGrid",true,false) as GridContainer
		var columns := 3 if ally else 8
		var layers := 6
		if not _expect(board != null and board.columns == columns and board.get_child_count() == columns * layers,"陣営ごとの配置マスを表示する"):
			continue
		_expect(board.find_children("*","Label",true,false).is_empty(),"配置グリッドは名前やHPを表示しない")
		for tile in board.get_children():
			_expect(is_equal_approx(tile.size.x,tile.size.y),"配置の各マスは正方形")
		var first_cell := board.get_child(0) as Control
		_expect(first_cell.size.x >= 30.0,"戦闘の配置マスを大きく表示する")
		var actors: Array = screen.game.combat.allies if ally else screen.game.combat.enemies
		for actor: Dictionary in actors:
			var cell: Vector2i = actor.formation_cell
			var size: Array = [2,2] if ally else screen.game.data.enemies[actor.key].get("footprint",[2,2])
			var expected := Vector2i(int(size[0]),int(size[1]))
			var mark := board.get_parent().find_child("FormationCrest_%s_%d" % [side,actor.row],true,false) as Control
			var corner := board.get_child(cell.y * columns + cell.x) as Control
			var opposite := board.get_child((cell.y + expected.y - 1) * columns + cell.x + expected.x - 1) as Control
			if mark != null:
				var footprint := Rect2(corner.global_position,opposite.get_global_rect().end - corner.global_position)
				var emblem_frame := mark.get_parent().get_parent() as Control
				_expect(emblem_frame.get_global_rect().is_equal_approx(footprint)
					and mark.get_global_rect().get_center().distance_to(footprint.get_center()) <= 1.0,"種別ごとの枠の中央に紋を1つ置く")
			var kind := Crest.Kind.UNIT if ally else Crest.Kind.ENEMY
			_expect(mark != null and mark.get("polygons") == Crest.shape_for(_expected_identity_key(actor.key,kind,actor),kind),"各マスで該当ユニットの家紋だけを表示する")
	var ally_grid := screen.find_child("AllyFormationGrid",true,false) as GridContainer
	var enemy_grid := screen.find_child("EnemyFormationGrid",true,false) as GridContainer
	if ally_grid != null and enemy_grid != null:
		_expect(is_equal_approx(ally_grid.size.y,enemy_grid.size.y)
			and is_equal_approx(ally_grid.global_position.y,enemy_grid.global_position.y),"味方と敵の盤面の上下端を揃える")
		var fine_pitch: float = enemy_grid.get_child(1).position.x - enemy_grid.get_child(0).position.x
		var ally_pitch: float = ally_grid.get_child(1).position.x - ally_grid.get_child(0).position.x
		_expect(is_equal_approx(ally_pitch,fine_pitch),"両陣営のマスの間隔を揃える")
	var panel := screen.find_child("BattlePanel",true,false) as Control
	if panel != null and scroll != null:
		var proportion := scroll.size.y / panel.size.y
		var log_card := scroll.get_parent().get_parent() as Control
		var gap := log_card.global_position.y - panes.get_global_rect().end.y
		_expect(gap >= 0 and gap <= 8.0,"上段とログ枠の間に大きな空白を作らない")
		_expect(proportion >= 0.39 and proportion <= 0.55,"盤面を広げつつログに読みやすい高さを残す")
		_expect(panel.get_global_rect().encloses(panes.get_global_rect()),"広げた配置と情報欄が戦闘ダイアログに収まる")
	_expect(panes.find_children("*","Label",true,false).all(func(label): return label.text not in ["前衛","後衛"]),
		"配置欄に前衛と後衛のラベルを置かない")

func _check_enemy_identity() -> void:
	var data: Dictionary = screen.game.data.duplicate(true)
	data.enemies.scout.name = "別名の回収屋"
	data.enemies.runner.hp = 9
	var session: Script = screen.game.get_script()
	screen.game = session.new(data,int(data.seed) + 1)
	screen.game.start_battle(["runner","scout","scout"],false)
	screen.game.combat.allies[0].guard = true
	screen.game.combat.enemies[0].guard = true
	var icon_actor: Dictionary = screen.game.combat.enemies[0]
	var saved_actor := icon_actor.duplicate(true)
	icon_actor.armor_attribute = "cut"
	icon_actor.attack_attribute = "cut"
	icon_actor.resistances = ["burn","shock"]
	icon_actor.field_protection = 0.75
	icon_actor.field_tier = "extreme"
	icon_actor.tactics = {"actions":3}
	icon_actor.statuses = {"burn":[{"turns":3},{"turns":2}],"shock":[{"turns":3}],"virus":[{"turns":3}],"delay":[{"turns":3}]}
	screen._paused = true
	screen._render()
	await _frames()
	_check_enemy_marks(screen.game.combat.enemies)
	_check_battle_formation()
	_check_fighter_icons()
	await _check_formation_status_effects(icon_actor)
	await _check_attack_visuals()
	_expect(_label("FighterName_ally_0") == "GLITCH" and _label("FighterName_enemy_0") == "追跡屋",
		"味方と敵が防御中でも情報欄はユニット名だけを表示する")
	if display_probe:
		for dims in [Vector2i(1200,800),Vector2i(800,540)]:
			await _resize_for_probe(dims)
			_check_enemy_marks(screen.game.combat.enemies)
			_check_battle_formation()
			_check_visible_controls(["FighterHp_enemy_0","FighterHp_enemy_1","FighterHp_enemy_2","StepBattle","BattleSpeed"])
			await _capture("enemy-crests-%dx%d" % [dims.x,dims.y])
		if not saved_actor.has("resistances"):
			icon_actor.erase("resistances")
		icon_actor.merge(saved_actor,true)
		screen._render()
		await _frames()
		for index in range(4):
			await _click("StepBattle")
		_check_battle_log_layout()
		var events: Array = screen.game.combat.history
		var numbered := events.filter(func(event): return event.team == "enemy" and event.actor_key == "scout")
		_expect(numbered.size() == 2 and numbered[0].actor != numbered[1].actor,"同種の敵は番号の異なる行に同じ紋を使う")
		await _capture("logs-numbered-enemies")

# REQ-037-S01
func _check_formation_status_effects(actor: Dictionary) -> void:
	var id := "FormationStatus_enemy_0"
	var fx := screen.find_child(id,true,false) as Control
	var crest := screen.find_child("FormationCrest_enemy_0",true,false) as Control
	if not _expect(fx != null and crest != null,"状態にかかったユニットの盤面に演出を表示する"):
		return
	var back_id := "FormationStatusBack_enemy_0"
	var back := screen.find_child(back_id,true,false) as Control
	_expect(back != null and back.get_index() < crest.get_parent().get_index() and crest.get_parent().get_index() < fx.get_index(),
		"炎と輪は背面、火の粉と放電と泡は前面に置く")
	_expect(fx.get("active_statuses") == ["burn","shock","virus"]
		and back != null and back.get("active_statuses") == ["burn","delay"],"前後の対象を分け、状態の重ねがけで演出を増やさない")
	_expect(fx.get_global_rect().is_equal_approx(crest.get_parent().get_parent().get_global_rect())
		and fx.mouse_filter == Control.MOUSE_FILTER_IGNORE,"家紋の枠内に入力を妨げない演出を置く")
	_expect(screen.find_child("FormationStatus_enemy_1",true,false) == null,"状態がないユニットには演出を出さない")
	var statuses: Dictionary = actor.statuses
	actor.statuses = {}
	screen._render()
	await _frames()
	_expect(screen.find_child(id,true,false) == null and screen.find_child(back_id,true,false) == null,"状態の解除で演出を消す")
	actor.statuses = statuses
	var hp: int = actor.hp
	actor.hp = 0
	screen._render()
	await _frames()
	_expect(screen.find_child(id,true,false) == null and screen.find_child(back_id,true,false) == null,"戦闘不能で演出を消す")
	actor.hp = hp
	screen._render()
	await _frames()

# REQ-017-S01
func _check_attack_visuals() -> void:
	var event := {"kind":"attack","attack_attribute":"cut","attack_impacts":[{"team":"enemy","row":0,"armored":true}]}
	if not _expect(screen.has_method("_queue_battle_attack_effects"),"標準速度の命中を演出へ渡す"):
		return
	screen._fast = false
	screen.call("_queue_battle_attack_effects",[event])
	screen._render()
	await _frames()
	var fx := screen.find_child("BattleAttackFx_enemy_0",true,false) as Control
	_expect(fx != null and fx.get("attribute") == "cut" and fx.get("armored"),"命中した枠で攻撃属性と装甲軽減を表示する")
	_expect(screen.find_child("BattleAttackFx_enemy_1",true,false) == null,"別のユニットには命中演出を出さない")
	screen._fast = true
	screen.call("_queue_battle_attack_effects",[event])
	screen._render()
	await _frames()
	_expect(screen.find_child("BattleAttackFx_enemy_0",true,false) == null,"高速時は命中演出を生成しない")
	screen._fast = false
	screen.call("_queue_battle_attack_effects",[{"kind":"attack","attack_attribute":"cut","failed":true,"attack_impacts":[]}])
	screen._render()
	await _frames()
	_expect(screen.find_child("BattleAttackFx_enemy_0",true,false) == null,"外れた攻撃に命中演出を出さない")
	for attribute in ["cut","bullet","cyber","impact"]:
		screen.call("_queue_battle_attack_effects",[{"kind":"attack","attack_attribute":attribute,
			"attack_impacts":[{"team":"enemy","row":0,"armored":false}]}])
		screen._render()
		var colored := screen.find_child("BattleAttackFx_enemy_0",true,false) as Control
		_expect(colored != null and colored.get("attribute") == attribute and not colored.get("armored")
			and colored.clip_contents and colored.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"属性別の命中演出を対象の紋の内側だけで描く: " + attribute)

# REQ-037-S01
func _check_fighter_icons() -> void:
	var badges := screen.find_child("FighterIcons_enemy_0",true,false) as Control
	var hp := screen.find_child("FighterHp_enemy_0",true,false) as Label
	_expect(screen.find_child("FighterAttribute_enemy_0",true,false) == null,"対属性の文章が1行を占めない")
	if not _expect(badges != null and hp != null,"対属性と効果耐性はHPと同じ行に表示する"):
		return
	var keys := badges.get_children().map(func(icon): return str(icon.name))
	_expect(keys == ["cut","Resistance_burn","Resistance_shock"],"HPの横には対属性と効果耐性の図柄だけを並べる")
	for icon: Control in badges.get_children():
		_expect(icon is TextureRect and icon.texture != null and not icon.tooltip_text.is_empty()
			and icon.get_global_rect().end.x <= hp.global_position.x
			and absf(icon.get_global_rect().get_center().y-hp.get_global_rect().get_center().y) <= 1.0,
			"図柄はHP左横に揃え名称を確認できる: " + str(icon.name))
	var shield := badges.get_node_or_null("Resistance_burn") as TextureRect
	var attack := screen.find_child("FighterOffense_enemy_0",true,false) as Control
	var attack_cut := attack.get_node_or_null("cut") as TextureRect if attack != null else null
	_expect(shield != null and shield.tooltip_text == "耐性 延焼"
		and attack_cut != null and (badges.get_node("cut") as TextureRect).texture != attack_cut.texture,
		"耐性を角丸の枠で囲み、同じ属性の攻撃と区別する")
	_expect(attack != null and attack.get_node_or_null("actions_3") != null and attack.get_node_or_null("armor") != null,
		"行動回数と装甲は名前の段で確認できる")


# REQ-003-S03, REQ-006-S06
func _check_depleted_battle_rewards() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	game.data.module_drops = {"one_percent":0,"two_percent":100}
	for region in game.data.regions:
		region.chance = 0
	await _tile(2,1)
	game.maintenance = 0
	game.hp.sift -= 1
	game.cycles = 1
	game.data.enemies.scout.hp = 1
	game.start_battle(["scout","scout"],false)
	screen._paused = true
	screen._render()
	await _frames()
	await _resize_for_probe(Vector2i(800,540))
	for index in range(8):
		if game.combat == null:
			break
		await _click("StepBattle")
	_expect(game.loot.size() == 2 and game.return_alert.is_empty(),"戦闘後に枯渇しても候補とサマリーを先に出す")
	await _close_protocol_analysis()
	await _click("LootChoice_0")
	var before: int = game.inventory.size()
	await _capture("depleted-result")
	var long_actions: Array = []
	for index in range(5):
		long_actions.append({"source":"protocol","count":5-index,
			"content":"%d行  最も近い敵 / %s" % [index+1,"表示検証用の長い行動名と装備の詳細。".repeat(11)]})
	game.summary.ranked_actions.sift = long_actions
	screen._render()
	await _frames()
	for dims in [Vector2i(800,540),Vector2i(1200,800)]:
		await _resize_for_probe(dims)
		var rewards := screen.find_child("ReportRewardScroll",true,false) as ScrollContainer
		var stats := screen.find_child("ReportScroll",true,false) as ScrollContainer
		var initial_scroll := rewards.scroll_vertical
		stats.scroll_vertical = 0
		await _frames()
		var wheel := InputEventMouseButton.new()
		wheel.position = stats.get_global_rect().get_center()
		wheel.global_position = wheel.position
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		for pressed in [true,false]:
			wheel.pressed = pressed
			root.push_input(wheel,true)
		await _frames()
		_expect(stats.scroll_vertical > 0,"左列のマウスホイールで実績と行動集計が動く")
		await _check_scroll_end("ReportScroll")
		_check_result_columns(2)
		var choice := screen.find_child("LootChoice_0",true,false) as Button
		_expect(rewards.scroll_vertical == initial_scroll and choice.text.is_empty() and not choice.button_pressed,"左の集計をスクロールしても右の選択と位置を保つ")
		await _capture("scrolled-result-%dx%d" % [dims.x,dims.y])
	await _click("ClaimAllLoot")
	_expect(game.inventory.size() == before + 2 and game.position == Vector2i(1,1) and game.cycles == 2
		and _label("ForcedReturnReason") == "戦闘後の回復に必要なエネルギーが足りない","戦闘の全取得後に回復不足を通知して一度だけ帰還する")
	await _capture("depleted-result-return")
	await _click("DismissReturn")
	_expect(game.cycles == 2,"帰還通知の確認で周期を繰り返し進めない")

# REQ-003-S01
func _check_skip_all_chest() -> void:
	var game = screen.game
	await _tile(2,1)
	await _tile(3,1)
	var before: int = game.inventory.size()
	for index in game.loot.size():
		await _click("LootChoice_%d" % index)
	_expect(_label("LootCount").contains("中 0 個を取得予定"),"アーカイブの全見送りを画面で確認できる")
	await _click("ConfirmLoot")
	_expect(game.loot.is_empty() and game.inventory.size() == before and game.position == Vector2i(3,1),"次へで全候補を見送り、探索に戻る")

# REQ-006-S05
func _check_depleted_recruitment() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	for y in range(2,6):
		await _tile(1,y)
	game.maintenance = game.move_cost()
	await _tile(2,5)
	_expect(game.maintenance == 0 and _label("JoinedMember").contains("TRIAGE") and game.return_alert.is_empty() and game.cycles == 0,
		"エネルギー0の歩でも加入通知を先に読む")
	await _capture("arrival-depleted-recruitment")
	await _click("DismissRecruitment")
	_expect(_label("JoinedMember").is_empty() and _label("ForcedReturnReason").contains("使い切った")
		and game.position == Vector2i(1,1) and game.cycles == 1,"加入通知を閉じて帰還と枯渇通知が一度出る")
	await _capture("arrival-depleted-return")
	await _click("DismissReturn")
	_expect(game.cycles == 1 and game.recruited.count("patch") == 1,"通知を閉じても加入と帰還を繰り返さない")

# REQ-023-S02
func _check_pair_battle_log() -> void:
	var data: Dictionary = screen.game.data.duplicate(true)
	var session: Script = screen.game.get_script()
	var game = session.new(data,int(data.seed))
	screen.game = game
	game.start_battle(["guard","runner"],false)
	screen._paused = true
	var history: Array = game.combat.history
	var pair := "高出力警備AI、追跡屋"
	var event := {"kind":"attack","actor":game.combat.allies[0].name,"actor_key":"sift","team":"ally",
		"target":"追跡屋","action":"guard","field_action":"穿散銃 - 残華 -で攻撃","damage":29,"spend":0,
		"attack_attribute":"bullet","attack_effects":["burn"]}
	history.append(event)
	screen._render()
	await _frames()
	var scroll := screen.find_child("BattleLogScroll",true,false) as ScrollContainer
	var rows := scroll.get_node("BattleLogRows") as VBoxContainer
	var old_action := rows.get_child(0).find_child("LogAction",true,false) as RichTextLabel
	_expect(old_action != null and old_action.get_parsed_text() == "穿散銃 - 残華 -で攻撃"
		and old_action.get_theme_color("default_color") == Main.TEXT
		and old_action.text == "穿散銃 - 残華 -[color=#899198]で攻撃[/color]",
		"モジュール名は通常色のまま、攻撃の後置語と一緒に読む")
	if old_action == null:
		return
	var old_x := old_action.global_position.x
	var combined := event.duplicate()
	combined.target = pair
	combined.damage = 50
	history.append(combined)
	var crowded := combined.duplicate()
	crowded.target = "高出力警備AI、追跡屋、生活電力監視AI、住民排除AI"
	crowded.field_action = "電脳干渉砲 - 蝕痕・喰 - ＋強化で攻撃"
	crowded.attack_effects = ["burn","shock","virus","delay"]
	crowded.affinity = "有利"
	crowded.resisted_status = "感電"
	crowded.field_statuses = [{"resisted_status":"遅延"},{"status_name":"延焼","status_count":5}]
	crowded.field_protected = true
	crowded.defeated_count = 3
	crowded.hits = 9
	crowded.follow_up = 3
	crowded.passive_names = ["長い補足を発生させる固有スキル","高出力妨害信号"]
	history.append(crowded)
	screen._render()
	await _frames()
	_expect(scroll == screen.find_child("BattleLogScroll",true,false)
		and is_equal_approx(old_x,old_action.global_position.x),"二体を攻撃した行を追加しても既存の列をずらさない")
	var original := root.size
	for dims: Vector2i in [Vector2i(1200,800),Vector2i(800,540)]:
		await _resize_for_probe(dims)
		var target := rows.get_child(1).find_child("LogTarget",true,false) as Label
		var action := rows.get_child(1).find_child("LogAction",true,false) as RichTextLabel
		var outcome := rows.get_child(1).find_child("LogResult",true,false) as Control
		_expect(target.text == pair and target.get_line_count() == 1 and target.size.x >= target.get_theme_font("font").get_string_size(pair,HORIZONTAL_ALIGNMENT_LEFT,-1,target.get_theme_font_size("font_size")).x,
			"高出力警備AIと追跡屋を省略せず対象欄の1行に並べる: " + str(dims))
		_expect(target.get_global_rect().end.x < action.global_position.x
			and is_equal_approx(old_action.global_position.x,action.global_position.x)
			and outcome.get_global_rect().end.x <= scroll.get_global_rect().end.x,
			"対象欄を広げても行動と結果の列が揃い、狭幅でも隠れない: " + str(dims))
		var full := rows.get_child(2) as Control
		var crowded_target := full.find_child("LogTarget",true,false) as Label
		var crowded_action := full.find_child("LogAction",true,false) as RichTextLabel
		var crowded_extra := full.find_child("LogExtra",true,false) as Label
		var crowded_value := full.find_child("LogResultValue",true,false) as Label
		var crowded_icons := full.find_child("LogAttackGlyphs",true,false) as Control
		_expect(crowded_target.get_line_count() == 1 and crowded_action.get_line_count() == 1 and crowded_extra.get_line_count() == 1,
			"多対象、長い行動名と補足は同時に出ても1行: " + str(dims))
		_expect(crowded_value.text == "50" and crowded_icons.get_child_count() == 5
			and crowded_icons.get_global_rect().end.x <= crowded_value.global_position.x
			and crowded_extra.get_global_rect().end.x <= scroll.get_global_rect().end.x,
			"狭幅でも全記号と数値を残し、補足まで画面内に置く: " + str(dims))
		_expect(crowded_target.tooltip_text == crowded.target
			and crowded_target.accessibility_name == crowded.target
			and crowded_action.accessibility_name == crowded.field_action
			and crowded_action.get_content_width() <= crowded_action.size.x
			and crowded_extra.accessibility_name.contains("高出力妨害信号"),
			"省略前の対象、行動と補足を保持し、行動名は割当幅からはみ出さない: " + str(dims))
		await _capture("battle-log-pair-%dx%d" % [dims.x,dims.y])
	await _resize_for_probe(original)

# REQ-023-S05
func _check_battle_log_values() -> void:
	var data: Dictionary = screen.game.data.duplicate(true)
	var session: Script = screen.game.get_script()
	var game = session.new(data,int(data.seed))
	screen.game = game
	game.start_battle(["guard","runner"],false)
	screen._paused = true
	var history: Array = game.combat.history
	var values := [
		[{"kind":"attack","damage":57,"target":"高出力警備AI、追跡屋"},"ダメージ","Damage","57"],
		[{"kind":"attack","damage":9},"ダメージ","Damage","9"],
		[{"kind":"status","damage":1240},"ダメージ","Damage","1240"],
		[{"kind":"heal","heal":9,"spend":3},"回復","Heal","+9"],
		[{"kind":"revive","heal":57},"蘇生","Revive","+57"],
		[{"kind":"support","stat":"attack","amount":-2},"ATK","ATK","-2"],
		[{"kind":"guard"},"防御態勢","Guarding",""],
		[{"kind":"attack","damage":57,"failed":true},"失敗","Failed",""]
	]
	var base := {"actor":game.combat.allies[0].name,"actor_key":"sift","team":"ally",
		"target":"追跡屋","action":"guard","field_action":"穿散銃 - 残華 -で攻撃","spend":0}
	for test: Array in values:
		var event := base.duplicate()
		event.merge(test[0],true)
		history.append(event)
	var locale := preload("res://game/localization.gd")
	var previous_language := locale.language()
	var original := root.size
	for language: String in ["ja","en"]:
		locale.apply(language)
		screen._logged_battle = null
		screen._render()
		await _frames()
		var rows := screen.find_child("BattleLogRows",true,false) as VBoxContainer
		for dims: Vector2i in [Vector2i(1200,800),Vector2i(800,540)]:
			await _resize_for_probe(dims)
			var result_end := 0.0
			var result_start := 0.0
			var extra_start := 0.0
			for index: int in values.size():
				var row := rows.get_child(index)
				var title := row.find_child("LogResultTitle",true,false) as Label
				var number := row.find_child("LogResultValue",true,false) as Label
				var extra := row.find_child("LogExtra",true,false) as Label
				var expected: Array = values[index]
				var at := language+" "+str(dims)+" "+str(index)
				if not _expect(title != null,"結果項目と数値を別々に配置する: "+at):
					continue
				_expect(title.text == expected[1 if language == "ja" else 2] and title.get_line_count() == 1,"結果項目を省略しない: "+at)
				if index == 0:
					result_start = title.global_position.x
					extra_start = extra.global_position.x
				_expect(is_equal_approx(result_start,title.global_position.x)
					and is_equal_approx(extra_start,extra.global_position.x),"結果項目と補足の左端を維持する: "+at)
				if String(expected[3]).is_empty():
					_expect(number == null,"数値のない行に数値を出さない: "+at)
				elif _expect(number != null,"結果欄に数値を出す: "+at):
					if index == 0:
						result_end = number.get_global_rect().end.x
					_expect(number.text == expected[3] and number.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
						and is_equal_approx(number.get_global_rect().end.x,result_end)
						and title.get_global_rect().end.x < number.global_position.x
						and number.get_global_rect().end.x < extra.global_position.x,"数値と符号を保って一の位を揃える: "+at)
	locale.apply(previous_language)
	await _resize_for_probe(original)

# REQ-023-S02
func _check_long_battle_log() -> void:
	var data: Dictionary = screen.game.data.duplicate(true)
	data.characters.sift.hp = 500
	data.enemies.scout.hp = 500
	data.enemies.drone.hp = 500
	data.enemies.scout.name = "長い表示名を持つ回収屋・前線の回収と資材輸送を担当する試験用のユニット・狭い画面で戦闘ログの折り返しを確認するための長い名前"
	var session: Script = screen.game.get_script()
	var game = session.new(data,int(data.seed))
	screen.game = game
	game.start_battle(["scout","drone"],false)
	screen._paused = true
	screen._render()
	await _frames()
	if display_probe:
		await _resize_for_probe(Vector2i(800,540))
	var scroll := screen.find_child("BattleLogScroll",true,false) as ScrollContainer
	for index in 20:
		await _click("StepBattle")
	_check_battle_log_layout()
	_expect(screen.find_child("BattleLogScroll",true,false) == scroll,"戦闘中に同じログ領域に追加する")
	var bottom := floori(scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)
	print("戦闘ログ / 最下段 %d / スクロール位置 %d" % [bottom,scroll.scroll_vertical])
	_expect(bottom > 0 and scroll.scroll_vertical >= bottom - 1,"長いログは最新が見える最下段まで追う")
	var wrapped := false
	var rows := screen.find_child("BattleLogRows",true,false)
	for row in rows.get_children():
		for label in row.find_children("*","Label",true,false):
			if label is Label and label.get_line_count() > 1:
				wrapped = true
	_expect(wrapped or not display_probe,"狭幅で長い本文または子情報が折り返す")
	await _capture("battle-log-long")
	scroll.scroll_vertical = 0
	await _frames()
	await _click("StepBattle")
	_expect(scroll.scroll_vertical == 0,"過去を読んでいるときは先頭を保つ")
	_check_battle_log_layout(false)

# REQ-017-S01
func _check_battle_log_layout(latest_visible := true) -> void:
	var rows := screen.find_child("BattleLogRows",true,false) as VBoxContainer
	if not _expect(rows != null and rows.get_child_count() >= 2,"時系列のログ行がある"):
		return
	var events: Array = screen.game.combat.history
	_expect(rows.get_child_count() == events.size(),"古い行を含めてすべて並べる")
	var positions := {}
	var keys := ["Actor","Target","Action","Result","Extra"]
	for index in rows.get_child_count():
		var row := rows.get_child(index) as HBoxContainer
		var marker := row.get_node("BattleEventMarker") as ColorRect
		var event: Dictionary = events[index]
		var columns := row.get_node("BattleEventBody").get_child(0)
		_expect(columns.get_children().map(func(cell): return str(cell.name)) == ["LogActor","LogArrow","LogTarget","LogActionSlot","LogResult","LogExtra"],
			"ラウンド番号を表示せず行動ログで矢印を名前の間に置く")
		_expect((marker.color.a > 0.0) == (index == rows.get_child_count() - 1),"最新にだけ左罫線を表示する")
		_check_actor_crest(row,event)
		var arrow := row.find_child("LogArrow",true,false) as Label
		_expect(arrow != null and arrow.text == ("→" if not event.target.is_empty() else ""),
			"対象がある行でだけ矢印を表示する")
		var target := row.find_child("LogTarget",true,false) as Label
		var action := row.find_child("LogAction",true,false) as RichTextLabel
		var result := row.find_child("LogResult",true,false) as Control
		var action_gap := action.get_global_rect().position.x - target.get_global_rect().end.x
		var action_slot := row.find_child("LogActionSlot",true,false) as Control
		var result_gap := result.get_global_rect().position.x - action_slot.get_global_rect().end.x
		_expect(result_gap > 0 and action_gap > result_gap,"行動の左は通常の列間より余白を広く取る")
		var glyphs := row.find_child("LogAttackGlyphs",true,false) as Control
		var expected_glyphs: Array = []
		if event.kind == "attack":
			if not event.get("attack_attribute","").is_empty():
				expected_glyphs.append(event.attack_attribute)
			expected_glyphs.append_array(event.get("attack_effects",[]))
		_expect(glyphs != null and glyphs.get_children().map(func(icon): return str(icon.name)) == expected_glyphs
			and (expected_glyphs.is_empty() or (glyphs.visible and glyphs.global_position.x >= action.get_global_rect().end.x)),
			"攻撃名の隣に属性と効果だけを置く")
		if not expected_glyphs.is_empty():
			var first_line_center := action.get_global_rect().position.y + action.get_theme_font("normal_font").get_height(Main.LOG_FONT_SIZE) / 2.0
			for icon: Control in glyphs.get_children():
				_expect(absf(icon.get_global_rect().get_center().y - first_line_center) <= 1.0,
					"攻撃アイコンは名前の1行目と縦位置を揃える")
		for key: String in keys:
			var label := row.find_child("LogResultTitle" if key == "Result" else "Log"+key,true,false) as Control
			if not _expect(label != null,"行動ログに列がある: "+key):
				continue
			var x := label.get_global_rect().position.x
			if index == 0:
				positions[key] = x
			elif positions.has(key):
				_expect(is_equal_approx(x,positions[key]),"ログの各列は行で横ずれしない: "+key)
			if key in ["Actor","Target"] and label.text == screen.game.data.enemies.drone.name:
				var width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
				_expect(label.size.x >= width and label.get_line_count() == 1,"監視ドローンの名前は1行で収まる")
			if key == "Actor":
				_expect(label.text == event.actor,"行動者を時系列で表示する")
			elif key == "Target":
				_expect(label.text == event.target,"実際の対象を別の列に表示する")
			elif key == "Action":
				_expect(not label.get_parsed_text().contains("1行") and not label.get_parsed_text().contains("2行"),"実行した行の番号は表示しない")
			elif key == "Result" and event.get("failed",false):
				_expect(label.text == "失敗","抽選で失敗した行動を戦闘ログに示す")
			elif key == "Extra":
				var expected := ""
				if event.kind == "attack":
					if event.get("defeated",false):
						expected = "撃破"
					elif event.get("guarded",false):
						expected = "防御で軽減"
				elif event.kind == "pass":
					expected = "順番送り"
				elif event.kind == "heal" and event.spend > 0:
					expected = "エネルギー −%d" % event.spend
				if event.get("failed",false):
					expected = "エネルギー −%d" % event.spend if event.spend > 0 else ""
				elif event.kind == "attack":
					var extras: Array[String] = []
					if not expected.is_empty():
						extras.append(expected)
					if int(event.get("hits",1)) > 1:
						extras.append("%d HIT" % event.hits)
					if not str(event.get("affinity","")).is_empty():
						extras.append(event.affinity)
					if event.has("resisted_status"):
						extras.append("%sを防いだ" % event.resisted_status)
					elif event.has("status_name"):
						extras.append(event.status_name + ("軽減" if event.get("resisted",false) else ""))
					expected = " · ".join(extras)
				elif event.kind == "status" and event.get("defeated",false):
					expected = "撃破"
				_expect(label.text == expected,"補足欄には不成立の理由でなく実際の結果を表示する")
	if latest_visible:
		var scroll := rows.get_parent() as ScrollContainer
		var last := rows.get_child(-1) as Control
		_expect(scroll.get_global_rect().encloses(last.get_global_rect()),"最新行とその子情報がスクロール領域内にある")

func _latest_log(column: String) -> String:
	var rows := screen.find_child("BattleLogRows",true,false) as VBoxContainer
	if rows == null or rows.get_child_count() == 0:
		return ""
	var row := rows.get_child(-1)
	if column == "Result":
		var title := row.find_child("LogResultTitle",true,false) as Label
		var value := row.find_child("LogResultValue",true,false) as Label
		if title == null:
			return ""
		return title.text if value == null else title.text+" "+value.text
	var label := row.find_child("Log"+column,true,false)
	return label.get_parsed_text() if label is RichTextLabel else (label.text if label is Label else "")

# REQ-023-S04
func _readable_crest_color(color: Color, key: String) -> bool:
	var crest := Crest.unit_color(key)
	return absf(color.h - crest.h) < 0.02 and color.get_luminance() >= crest.get_luminance() \
		and (color.srgb_to_linear().get_luminance()+0.05)/(screen.ROSTER_SELECTED_BG.srgb_to_linear().get_luminance()+0.05) >= 4.5

func _check_latest_actor_crest() -> void:

	var combat = screen.game.combat
	if combat == null or combat.history.is_empty():
		return
	var rows := screen.find_child("BattleLogRows",true,false) as VBoxContainer
	if _expect(rows != null and rows.get_child_count() == combat.history.size(),"行動と紋の履歴が対応する"):
		_check_actor_crest(rows.get_child(-1),combat.history.back())

func _expected_identity_key(actor_key: String, kind: int, state: Dictionary) -> String:
	if kind == Crest.Kind.UNIT:
		return actor_key
	if state.has("crest_key"):
		return state.crest_key
	return screen.game.data.enemies[actor_key].get("catalog_parent",actor_key)

func _check_actor_crest(row: Control, event: Dictionary) -> void:
	var slot := row.get_node("BattleCrestSlot") as Control
	var mark := slot.get_node_or_null("BattleActorCrest") as Control
	var kind := Crest.Kind.ENEMY if event.team == "enemy" else Crest.Kind.UNIT
	_expect(mark != null and mark.get("polygons") == Crest.shape_for(_expected_identity_key(event.actor_key,kind,event),kind),"行動ログの紋が行動者と一致する: " + event.actor)
	_expect(mark != null and slot.size.x == mark.custom_minimum_size.x,"家紋の欄を全行で固定する")
	var actor_name := row.find_child("LogActor",true,false) as Label
	if actor_name != null:
		var color := actor_name.get_theme_color("font_color")
		_expect(color == screen.ENEMY_WHITE if kind == Crest.Kind.ENEMY else _readable_crest_color(color,event.actor_key),
			"戦闘ログの行動者名は家紋と同じ色系統を使う")
	checked_actions[event.kind] = true

# REQ-022-S05, REQ-023-S03
func _check_marker_cues() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	for y in range(2,6):
		await _tile(1,y)
	await _tile(2,5)
	await _click("DismissRecruitment")
	await _click("Facilities")
	await _click("FacilityConnect_2_5")
	await _click("FacilityRegister_2_5")
	await _click("CloseFacilities")
	await _tile(3,5)
	_check_tile_mark("Tile_1_1","base","接続済み")
	_check_tile_mark("Tile_2_5","return","帰還先")
	_expect(_legend_uses_svg("base","link-2"),"接続済みのノードに鎖を使う")
	_expect(_legend_uses_svg("return","log-in"),"帰還先に入口への矢印を使う")
	await _capture_marker_sizes("markers-map")

	game.start_battle(["scout"],false)
	screen._paused = true
	screen._render()
	await _frames()
	for index in 3:
		await _click("StepBattle")
		_check_attack_cue(index)
		if index > 0:
			_check_battle_log_layout()
		await _capture_marker_sizes("markers-battle-%d" % (index+1))

# REQ-023-S03
func _check_attack_cue(index: int) -> void:
	var rows := screen.find_child("BattleLogRows",true,false) as VBoxContainer
	if not _expect(rows != null and rows.get_child_count() == index + 1,"攻撃3段階を時系列で表示する"):
		return
	var event: Dictionary = screen.game.combat.history[index]
	var team := "enemy" if index == 1 else "ally"
	_expect(event.team == team and event.kind == "attack","味方、敵、味方の順に攻撃する")
	var cue := rows.get_child(-1).get_node("BattleEventMarker") as ColorRect
	var expected := Color("#d9dfe4") if team == "enemy" else Color("#a5a5a5")
	_expect(cue.color == expected,"最新攻撃の罫線は敵が白系、味方が共通のグレー")
	if team == "enemy":
		var hp := screen.find_child("FighterHp_enemy_0",true,false) as Label
		var ink := hp.get_theme_color("font_color")
		var lightest := maxf(ink.r,maxf(ink.g,ink.b))
		var darkest := minf(ink.r,minf(ink.g,ink.b))
		_expect(darkest >= 0.8 and lightest - darkest <= 0.06
			and ink == cue.color and ink == _crest_ink("EnemyCrest_0") and ink == _crest_ink("FormationCrest_enemy_0"),
			"敵の HP と紋と罫線を同じ白系で揃える")

func _legend_uses_svg(kind: String, asset: String) -> bool:
	var badge := screen.find_child("Legend_" + kind,true,false) as Control
	var picture := badge.find_child("Symbol",true,false) as TextureRect if badge != null else null
	if picture == null or picture.texture == null:
		return false
	var source := FileAccess.get_file_as_string("res://assets/lucide/%s.svg" % asset)
	var image := Image.new()
	return image.load_svg_from_string(source.replace("currentColor","#ffffff"),2.0) == OK and image.get_data() == picture.texture.get_image().get_data()

func _capture_marker_sizes(tag: String) -> void:
	if display_probe:
		for dims in [Vector2i(1200,800),Vector2i(800,540)]:
			await _resize_for_probe(dims)
			await _capture("%s-%dx%d" % [tag,dims.x,dims.y])



# REQ-031-S01
func _check_compute_goal_scale() -> void:
	var game = screen.game
	var saved: int = game.compute_held
	var goal: int = game.compute_goal()
	for example: Array in [[100,0,0.0],[100,50,0.25],[100,100,0.5],[100,125,0.625],[100,200,1.0],[100,225,1.0],[160,160,0.5],[160,320,1.0],[999,0,0.0]]:
		var amount := int(example[1])
		game._compute_window.goal = int(example[0])
		game.compute_held = amount
		screen._render()
		await _frames()
		var circle := screen.find_child("ComputeCircle",true,false) as Control
		var readings := screen.find_child("ComputeReadings",true,false) as Control
		var panel_content := readings.get_parent() as Control
		_expect(absf(readings.get_global_rect().end.y-panel_content.get_global_rect().end.y) <= 1.0,
			"演算資源を右ペイン最下部に揃える")
		_expect(circle != null and is_equal_approx(float(circle.get("_progress")),example[2])
			and _label("ComputeAmount") == "%d / %d" % [amount,example[0]],
			"演算資源は目標で半周、2倍で一周とし、数値の分母は目標のまま: %d" % amount)
		var radius := (minf(circle.size.x,circle.size.y)-4.5)*0.5-0.5
		var tick: PackedVector2Array = circle.call("goal_tick",radius)
		var bottom := circle.size.y*0.5+radius
		_expect(tick.size() == 2 and is_equal_approx(tick[0].x,circle.size.x*0.5)
			and is_equal_approx(tick[1].x,tick[0].x) and tick[0].y < bottom and tick[1].y > bottom
			and tick[1].y < circle.size.y,"現在量に関係なく半周位置をまたぐ目標の目盛りを表示する")
		var center := circle.get_node_or_null("ComputeGoalCenter") as Label
		_expect(center != null and center.text == str(example[0])
			and center.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
			and center.vertical_alignment == VERTICAL_ALIGNMENT_CENTER
			and center.get_global_rect().get_center().distance_to(circle.get_global_rect().get_center()) < 1.0,
			"円の中心は現在の回収目標だけを示す: %d" % example[0])
	game._compute_window.goal = goal
	game.compute_held = saved
	screen._render()
	await _frames()

# REQ-033-S06
func _check_compute_shortfall_guide() -> void:
	var game = screen.game
	var prior := [game.cycles,game.compute_held,screen._coach_enabled,screen._coach_seen.duplicate()]
	var period := int(game.data.compute.intake_cycles)
	var goal: int = game.compute_goal()
	screen._coach_enabled = true
	for key in ["map","compute","capacity"]:
		screen._coach_seen[key] = true
	for sample: Array in [[period-2,0,false],[period-1,goal,false],[period-1,goal-1,true],[period-1,0,false],[2*period-1,goal-1,true]]:
		game.cycles = int(sample[0])
		game.compute_held = int(sample[1])
		screen.call("_render")
		await _frames()
		_expect(_label("ComputeDeadline") == "残周期 %d" % (period-game.cycles%period),"残周期の表示は変えない")
		if sample[2]:
			await _verify_coach_layout("compute_shortfall","coach-compute-shortfall")
			_expect(_label("CoachText") == "演算資源の取込まで残り1周期\n未達で帰還すると、不足量に応じて予備モジュールを失うことがある\n使用中のモジュールは失わない","期限、喪失の条件と使用中の保護を案内する")
			if screen.find_child("CoachDone",true,false) != null:
				await _click("CoachDone")
		else:
			_expect(screen.find_child("CoachOverlay",true,false) == null,"不足案内は最終周期の未達時に1回だけ: %s" % str(sample))
	game.cycles = prior[0]
	game.compute_held = prior[1]
	screen._coach_enabled = prior[2]
	screen._coach_seen = prior[3]
	screen.call("_render")
	await _frames()

# REQ-031-S01
func _check_compute_hud() -> void:
	var chart := screen.find_child("ComputeCircle",true,false) as Control
	if not _expect(chart != null,"凡例の下に演算資源の全円ゲージを表示する"):
		return
	var legend := screen.find_child("CapacityLegend",true,false) as Control
	var block := screen.find_child("ComputeReadings",true,false) as Control
	var ribbon := block.get_parent()
	var numbers := screen.find_child("ComputeNumbers",true,false) as Control
	_check_compute_alignment()
	_expect(chart.get_global_rect().position.y-legend.get_global_rect().end.y >= 16.0,
		"凡例と円の間に余白を確保する")
	_expect(not ribbon.get_children().any(func(control): return control is HSeparator)
		and not block.get_children().any(func(control): return control is HSeparator),"演算資源の上に罫線を置かない")
	var labels := ["ComputeTitle","ComputeAmount","ComputeDeadline"]
	var next_position := numbers.get_global_rect().position.y
	for id in labels:
		var label := screen.find_child(id,true,false) as Label
		if not _expect(label != null,"演算資源の表示行: " + id):
			continue
		var rect := label.get_global_rect()
		_expect(rect.position.x > chart.get_global_rect().end.x and rect.position.y >= next_position
			and rect.end.y <= numbers.get_global_rect().end.y,"3行を円の右に上から並べる: " + id)
		next_position = rect.end.y
	_expect(_label("ComputeTitle") == "演算資源"
		and _label("ComputeAmount") == "0 / %d" % int(screen.game.data.compute.initial_goal)
		and _label("ComputeDeadline") == "残周期 %d" % int(screen.game.data.compute.intake_cycles),
		"タイトル、保有と目標の数値、残周期を正確に表示する")
	_check_visible_controls(["ComputeCircle"] + labels)
	await _capture("compute-01-start")
	await _check_compute_goal_scale()
	if window_probe:
		await _resize_for_probe(Vector2i(1200,800))
	var game = screen.game
	game.compute_held = 75
	game.cycles = 2
	var observer := Vector2i(2,5)
	game.owned_facilities[observer] = true
	game.connected_facilities[observer] = true
	game.discovered[observer] = true
	screen.call("_render")
	await _frames()
	_expect(_label("ComputeAmount") == "75 / %d" % int(game.data.compute.initial_goal)
		and _label("ComputeDeadline") == "残周期 %d" % (int(game.data.compute.intake_cycles)-2),
		"保有と帰還数を表示し、接続数が変わっても今期目標は固定する")
	_check_visible_controls(["ComputeCircle"] + labels)
	if DisplayServer.get_name() != "headless":
		await _check_compute_progress_pixels()
	_check_compute_alignment()
	await _capture("compute-02-progress")
	if window_probe:
		await _resize_for_probe(Vector2i(1720,560))
		_check_compute_alignment(true)
		await _resize_for_probe(Vector2i(800,540))
		_check_compute_alignment()
		await _check_compute_progress_pixels()
		await _capture("compute-03-progress-small")
	game.compute_intake = {"cycle":game.cycles,"invested":75,"goal":150,"lost":["絶断刀 - 残華 -","増力芯 - 喰 -"]}
	screen.call("_render")
	await _frames()
	_check_visible_controls(["ComputeCircle"] + labels)
	_expect(screen.find_child("ComputeIntakeResult",true,false) == null,"チャートの下に取込結果を表示しない")
	# REQ-032-S06
	_check_visible_controls(["ComputeIntakeStory","ComputeIntakeTitle"])
	_expect(_label("ComputeIntakeTitle") == "演算資源回収中…" and screen.find_child("ComputeIntakeReport",true,false) == null,
		"取込の直後は回収中の演出を表示する")
	var main := preload("res://game/main.gd")
	await create_timer(1.0+main.STORY_FADE_IN_SECONDS).timeout
	_check_visible_controls(["ComputeIntakeComplete","ComputeIntakeMissed","ComputeIntakeReport","ComputeIntakeLostModules","CloseComputeIntake"])
	var intake_report := screen.find_child("ComputeIntakeReport",true,false) as Label
	var missed := screen.find_child("ComputeIntakeMissed",true,false) as Label
	var complete := screen.find_child("ComputeIntakeComplete",true,false) as Label
	_expect(complete != null and missed != null and complete.get_line_count() == 1
		and complete.get_global_rect().end.x < missed.global_position.x,"回収完了の右に未達を一行で表示する")
	_expect(missed != null and missed.text == "- 未達 -" and missed.get_theme_color("font_color") == main.RED,
		"未達ラベルだけを赤系で表示する")
	_expect(intake_report != null and intake_report.text == "取込 75 (不足 75) / 目標 150 / 次の目標 %d" % int(game.data.compute.initial_goal)
		and intake_report.get_line_count() == 1,
		"取込と不足・目標・次の目標を同じ行に並べて表示する")
	var lost_modules := screen.find_child("ComputeIntakeLostModules",true,false) as RichTextLabel
	_expect(lost_modules != null and lost_modules.get_parsed_text() == "不足分は 絶断刀 - 残華 -・増力芯 - 喰 - で代替"
		and lost_modules.get_theme_color("default_color") == main.MUTED
		and lost_modules.text == "不足分は [color=#%s]絶断刀 - 残華 -[/color]・[color=#%s]増力芯 - 喰 -[/color] で代替" % [main.RED.to_html(false),main.RED.to_html(false)],
		"説明と中点を灰色にし、失ったモジュール名を未達と同じ赤で表示する")
	await _capture("compute-intake-shortfall")
	await _click("CloseComputeIntake")
	_expect(screen.find_child("ComputeIntakeStory",true,false) == null,
		"確認後は同じ取込の演出を繰り返さない")
	_expect(screen.find_child("ComputeIntakeResult",true,false) == null,"確認後もチャートの下に取込結果を表示しない")
	var committed_cycle := int(game.cycles)
	for sample: Array in [[75,true],[150,false]]:
		game.cycles += 1
		game.compute_intake = {"cycle":game.cycles,"invested":sample[0],"goal":150,"lost":[]}
		screen.call("_render")
		await _frames()
		await create_timer(1.0+main.STORY_FADE_IN_SECONDS).timeout
		_check_visible_controls(["ComputeIntakeComplete","ComputeIntakeReport","CloseComputeIntake"])
		_expect((screen.find_child("ComputeIntakeMissed",true,false) != null) == sample[1],
			"予備モジュールの有無に関係なく達成と未達を区別する")
		_expect(screen.find_child("ComputeIntakeLostModules",true,false) == null,"損失がなければ代替行を出さない")
		if not sample[1]:
			_expect(_label("ComputeIntakeReport") == "取込 150  /  目標 150  /  次の目標 %d" % int(game.data.compute.initial_goal),
				"達成時の結果文を変えない")
		await _click("CloseComputeIntake")
	screen._seen_compute_intake_cycle = committed_cycle
	game.compute_intake.clear()
	game.compute_held = 0
	game.cycles = 0
	game.connected_facilities.erase(observer)
	game.owned_facilities.erase(observer)
	game.discovered.erase(observer)
	screen.call("_render")
	if window_probe:
		await _resize_for_probe(Vector2i(800,540))
	await _frames()

# REQ-031-S01
func _check_compute_alignment(expect_full := false) -> void:
	var gauge := screen.find_child("CapacityGauge",true,false) as Control
	var chart := screen.find_child("ComputeCircle",true,false) as Control
	var numbers := screen.find_child("ComputeNumbers",true,false) as Control
	var block := screen.find_child("ComputeReadings",true,false) as Control
	var chart_bounds := chart.get_global_rect()
	var numbers_bounds := numbers.get_global_rect()
	var gap := numbers_bounds.position.x-chart_bounds.end.x
	var former_numbers := Rect2(Vector2(chart_bounds.end.x+24.0,numbers_bounds.position.y),numbers_bounds.size)
	var combined := chart_bounds.merge(numbers_bounds)
	var old_combined := chart_bounds.merge(former_numbers)
	var expected_diameter := minf(numbers.size.y,block.size.x-numbers.size.x-24.0)
	_expect(absf(old_combined.get_center().x-gauge.get_global_rect().get_center().x) <= 0.5,
		"演算資源の円と文字を合わせた中心を総容量と揃える")
	var spare := maxf(0.0,block.get_global_rect().end.x-former_numbers.end.x)
	_expect(absf(gap-(24.0+minf(10.0,spare))) <= 0.5,"円は維持し、文字のみ収まる範囲で右へ移す")
	_expect(is_equal_approx(chart.size.x,chart.size.y) and absf(chart.size.x-expected_diameter) < 1.1
		and block.get_global_rect().grow(0.5).encloses(combined),
		"円は3行の高さを基準に、ブロックが収まらない場合だけ縮める")
	if expect_full:
		_expect(is_equal_approx(chart.size.y,numbers.size.y),"横幅に余裕があれば3行と同じ高さの円を保つ")

# REQ-031-S01
func _check_compute_progress_pixels() -> void:
	var chart := screen.find_child("ComputeCircle",true,false) as Control
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var transform := root.get_stretch_transform() * chart.get_global_transform()
	var center := chart.size * 0.5
	var radius := center.x - 2.5
	var angle := TAU * (18.75 / float(screen.game.compute_goal())) - PI * 0.5
	var filled := frame.get_pixelv(Vector2i(transform * (center + Vector2.from_angle(angle)*radius)))
	var empty_angle := TAU*0.875-PI*0.5
	var empty := frame.get_pixelv(Vector2i(transform * (center + Vector2.from_angle(empty_angle)*radius)))
	_expect(filled.r > 0.7 and filled.r > filled.g+0.25 and filled.r > filled.b+0.25
		and filled.get_luminance() > empty.get_luminance()+0.1,"保有分を赤系で描き暗い空き部分と区別する")


# REQ-027-S01, REQ-030-S01, REQ-030-S03, REQ-030-S04, REQ-036-S01
func _check_first_start() -> void:
	var before: Dictionary = screen.game.capacity_budget()
	_expect(screen.find_child("ResourceManager",true,false) == null,"初回起動ではリソース管理を開かない")
	await _click("Resources")
	if not _expect(screen.find_child("ResourceManager",true,false) != null,"左メニューから初期配分を確認できる"):
		return
	_expect(screen.find_child("BudgetApplyHint",true,false) == null
		and screen.find_child("AllocationStorage",true,false) == null,"確定の説明文と予備品整理ボタンを置かない")
	var manager := screen.find_child("ResourceManager",true,false) as Control
	_expect(manager.find_children("*","SpinBox",true,false).is_empty()
		and manager.find_children("*","LineEdit",true,false).is_empty(),"配分はドラッグだけで変更する")
	_expect(manager.find_child("BudgetDashboard",true,false) != null,"4用途のチャートを表示する")
	var untouched_apply := screen.find_child("ApplyBudget",true,false) as Button
	var exit_button := screen.find_child("CloseResources",true,false) as Button
	_expect(exit_button != null and untouched_apply.get_parent() == exit_button.get_parent()
		and untouched_apply.position.x < exit_button.position.x and exit_button.text == "閉じる",
		"適用の右隣に閉じるを置く")
	_check_button_role(untouched_apply,"PrimaryAction")
	_check_button_role(exit_button,"")
	_expect(_label("BudgetMessage").is_empty() and untouched_apply != null and untouched_apply.disabled,
		"未変更の配分は状態ラベルを出さず適用ボタンを無効にする")
	_check_visible_controls(["ResourceManager","CloseResources","BudgetRing","ApplyBudget","BudgetDashboard"])
	_expect(_label("BudgetLabel_facility") == "ネットワーク","容量種別の表記はネットワークのままにする")
	for key: String in Capacity.CATEGORIES:
		_expect(_label("BudgetLabel_"+key) == Capacity.LABELS[key],"用途名を表示する: "+key)
	var energy := manager.find_child("BudgetUsageChart_maintenance",true,false)
	_expect(energy != null and (energy.get_node("UsagePercent") as Label).text == "100%",
		"新規開始時のエネルギーを100%で表示する")
	await _capture("ux-first-resources")
	if screen.find_child("CloseResources",true,false) != null:
		await _click("CloseResources")
	_expect(screen.game.capacity_budget() == before and screen.find_child("ResourceManager",true,false) == null,"配分を変えずに探索へ戻る")
	_check_closed_resource_hint()
	await _capture("resources-close-clean")

# REQ-022-S08
func _check_closed_resource_hint() -> void:
	var button := screen.find_child("Resources",true,false) as Button
	var hint := button.get_node("FocusHint") as Control
	_expect(button.has_focus() and not hint.visible,
		"ダイアログを閉じた直後はフォーカスを戻してもリソース管理の名前を出さない")

# REQ-027-S02
func _check_restart_without_resources() -> void:
	screen.call("_start")
	await _frames()
	_expect(screen.find_child("ResourceManager",true,false) == null,"再開始でもリソース管理を自動表示しない")
	_expect(screen.game.capacity_budget() == screen.game.data.initial_budgets,"再開始後は既定の配分で探索する")

func _check_capacity_notes() -> void:
	var terms := {"maintenance":["移動","回復"],"modules":["装備","スキル","設定枠"],
		"storage":["予備品"],"facility":["ノード","接続"]}
	for key: String in Capacity.CATEGORIES:
		var description := _label("BudgetGuide_"+key)
		_expect(not description.is_empty() and not description.contains("。"),"探索の案内に用途の短い説明がある: "+key)
		for term: String in terms[key]:
			_expect(description.contains(term),"探索の案内で用途を説明する: "+key+" / "+term)
		_check_visible_controls(["BudgetGuide_"+key])

# REQ-028-S01, REQ-030-S02
func _check_joining_tactical(key: String) -> void:
	if not _expect(screen.find_child("OpenJoinedLoadout",true,false) != null,"加入から編成管理へ進める"):
		await _click("DismissRecruitment")
		return
	await _capture("ux-join-notice")
	await _click("OpenJoinedLoadout")
	_expect(screen.get("_member") == key and screen.get("_tab") == "lines" and not screen.game.active.has(key),"手動編成のまま、加入したユニットのタクティカルを開く")
	_expect(_label("TacticalApplyHint").is_empty() and not _has_text("プロトコルは自分の手番に"),
		"タクティカルの定型説明を表示しない")
	_expect(screen.find_child("Action_0",true,false) is Button and screen.find_child("TriggerCount",true,false) == null,
		"加入後の待機中もプロトコルを表示し、トリガーの設定は解放しない")
	var saved_lines: Array = screen.game.protocols[key].duplicate(true)
	var saved_events: Array[String] = screen.game.events.duplicate()
	await _click("Active_" + key)
	_expect(not _has_text("即応拡張を接続済みのノードで採用"),
		"トリガー枠がなくても採用方法の定型説明を表示しない")
	var skill: String = screen.game.data.characters[key].skill
	var label := "攻撃行が未設定なら「最も近い敵 → %s」を設定する" % screen.game.data.skills[skill].name
	_expect(_label("AttackSetupHint") == label,"使える攻撃がない場合に固有攻撃を案内する")
	await _capture("ux-tactical-attack")
	var choices := screen.find_child("Action_0",true,false) as Button
	var selection := -1
	for i in choices.get_meta("option_labels").size():
		if _option_label(choices,i) == screen.game.data.skills[skill].name:
			selection = i
			break
	if _expect(selection >= 0,"行動メニューで固有攻撃を選べる"):
		await _select("Target_0",0)
		await _select("Action_0",selection)
		_expect(screen.game.protocols[key][0].action == "skill:" + skill
			and screen.find_child("AttackSetupHint",true,false) == null,"設定は即時に反映され、案内が消える")
	# 既存の走破検査では手動編成前の状態を使う。
	screen.game.active.erase(key)
	screen.game.protocols[key] = saved_lines
	screen.game.events = saved_events
	await _click("CloseLoadout")

# REQ-020-S01
func _probe_start() -> bool:
	if not _expect(OS.get_name() == "macOS" and DisplayServer.get_name() != "headless","Mac の独立ウィンドウで起動する"):
		return false
	var fullscreen := await _wait_for_display(Window.MODE_FULLSCREEN)
	if not _expect(fullscreen,"Macの起動時の全画面を維持する"):
		return false
	print("全画面クライアント %s / 画面 %s" % [root.size,DisplayServer.screen_get_size(root.current_screen)])
	_expect(DisplayServer.window_get_min_size(root.get_window_id()) == Vector2i(800,540),"実ウィンドウの最小寸法を設定する")
	_check_viewport_fit()
	_check_visible_controls(["MapArea","Loadout","Tile_2_1"])
	await _check_exploration_map()
	_check_resource_gauges()
	_check_field_layout()
	await _capture("display-00-fullscreen")
	root.mode = Window.MODE_WINDOWED
	_expect(await _wait_for_display(Window.MODE_WINDOWED),"探索からウィンドウ表示へ切り替える")
	var same_map := screen.find_child("MapArea",true,false)
	for dims in [Vector2i(1720,560),Vector2i(800,1150),Vector2i(800,540),Vector2i(1200,800)]:
		await _resize_for_probe(dims)
		await _check_exploration_map()
		_check_resource_gauges()
		_expect(screen.find_child("MapArea",true,false) == same_map,"途中でリサイズしても探索画面を組み直さない")
		_check_field_layout()
		await _capture("resize-map-%dx%d" % [dims.x,dims.y])
	_check_visible_controls(["MapArea","Loadout","Tile_2_1"])
	await _capture("display-01-standard")
	return not failed

# REQ-021-S01
# REQ-022-S03
func _check_field_layout() -> void:
	var resource := screen.find_child("ResourcePanel",true,false) as Control
	var map_panel := screen.find_child("MapPanel",true,false) as Control
	if not _expect(resource != null and map_panel != null,"探索の構造を測定する"):
		return
	var left := screen.find_child("FieldTools",true,false) as Control
	_expect(resource.get_global_rect().position.x >= map_panel.get_global_rect().end.x - 1.0,"常に資源欄を地図の右に置く")
	_expect(left != null and left.get_global_rect().end.x <= map_panel.get_global_rect().position.x,
		"縦操作メニューを地図の左に置く")
	_expect(left != null and is_equal_approx(left.size.x,50.0),"左の縦メニューは論理幅50px")
	var base_width := clampf(250.0+(screen.size.x-1200.0)*0.15,250.0,320.0)
	var row := screen.find_child("ComputeRow",true,false) as Control
	var numbers := screen.find_child("ComputeNumbers",true,false) as Control
	if row != null and numbers != null:
		var expected_width := maxf(base_width,maxf(ceilf(numbers.get_combined_minimum_size().x)+24.0+40.0,
			(resource.find_child("CapacityLegend",true,false) as Control).get_combined_minimum_size().x)+20)
		_expect(absf(resource.size.x-expected_width) <= 1.0,
			"右の資源欄は円と数値が収まる幅を確保する (実測 %.3f、期待 %.3f)" % [resource.size.x,expected_width])
	var resource_style := resource.get_theme_stylebox("panel") as StyleBoxFlat
	var map_style := map_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(resource_style != null and resource_style.border_width_left == 0 and resource_style.border_width_top == 0
		and resource_style.border_width_right == 0 and resource_style.border_width_bottom == 0
		and not resource_style.draw_center and resource_style.content_margin_left == 10
		and resource_style.content_margin_top == 10 and resource_style.content_margin_right == 10
		and resource_style.content_margin_bottom == 10,"右の資源欄は外枠と背景を描かず余白を保つ")
	_expect(map_style != null and map_style.get_border_width_min() == 1,"中央地図の枠を保つ")
	_check_field_tools()
	_expect(screen.find_child("RegisteredBase",true,false) == null,"帰還先の常設情報は地図で示す")
	_check_visible_controls(["FieldTools","Loadout","Return","CapacityGauge","CapacityLegend","CapacityReading","MapLegend"])
	_expect(screen.find_child("ResourceHelp",true,false) == null and screen.find_child("ToggleDisplayMode",true,false) == null,
		"探索には予算と全画面のボタンを置かない")
	_check_capacity_legend()
	_check_map_legend_rows()
	_check_party_hud()

# REQ-022-S08
func _check_field_tools() -> void:
	var tools := screen.find_child("FieldTools",true,false) as VBoxContainer
	if not _expect(tools != null,"地図の左に縦のアイコンメニューを表示する"):
		return
	var game = screen.game
	var expected := ["Resources","Loadout","Facilities","Return"]
	_expect(tools.get_children().map(func(button): return str(button.name)) == expected,
		"リソース、編成、ノード、帰還を常に同じ順に表示する")
	var names := {"Resources":"リソース管理","Loadout":"編成管理","Facilities":"ノード管理","Return":"帰還"}
	var icons := {}
	for key in expected:
		var button := tools.get_node_or_null(key) as Button
		if not _expect(button != null,"メニュー内の操作を確認する: " + key):
			continue
		_expect(button.text.is_empty() and button.icon != null and not icons.has(button.icon)
			and button.tooltip_text.begins_with(names[key]) and button.accessibility_name == names[key],
			"図柄を区別でき、ホバーとアクセシビリティに名前がある: " + key)
		icons[button.icon] = true
		_expect(screen.find_children(key,"Button",true,false).size() == 1,"同じ操作を重複表示しない: " + key)
	var facility := tools.get_node_or_null("Facilities") as Button
	_expect(facility != null and facility.icon != null and facility.icon.resource_path == "res://assets/lucide/network.svg",
		"ノード管理は地図ピンではなく接続を表す図柄を使う")
	_expect(facility != null and facility.disabled == (game.completed or not game.owned_facilities.has(game.position)),
		"ノード管理を確保済みノードの現地でのみ有効にする")
	var return_button := tools.get_node_or_null("Return") as Button
	_expect(return_button != null and return_button.disabled == (not game.underway or game.completed),"帰還の有効条件を保つ")
	if facility != null and facility.disabled:
		_expect(facility.tooltip_text.contains("確保済み") or facility.tooltip_text.contains("完了"),"ノード管理の無効理由を示す")
	if return_button != null and return_button.disabled:
		_expect(return_button.tooltip_text.contains("出発") or return_button.tooltip_text.contains("完了"),"帰還の無効理由を示す")
	_expect(screen.find_child("Restart",true,false) == null,"探索下部に常設の再開始ボタンを置かない")
	_check_visible_controls(expected)


# REQ-022-S08
func _check_tool_keyboard() -> void:
	var entry := screen.find_child("Resources",true,false) as Button
	var motion := InputEventMouseMotion.new()
	motion.position = entry.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion,true)
	await _frames()
	_expect(root.gui_get_hovered_control() == entry and entry.get_tooltip() == "リソース管理",
		"マウスをアイコンへ合わせると既存のヒントに操作名が渡る")
	motion.position = Vector2(8,8)
	motion.global_position = motion.position
	root.push_input(motion,true)
	var member := screen.find_child("FieldUnit_sift",true,false) as Button
	member.grab_focus()
	await _send_key(KEY_TAB)
	_expect(root.gui_get_focus_owner() == entry,"Tabでユニットの次に左のリソース管理アイコンへ移る")
	var hint := entry.get_node_or_null("FocusHint") as Control
	_expect(hint != null and hint.visible and _has_text("リソース管理"),"キーボードフォーカスで操作名が表示される")
	_check_visible_controls(["FocusHint"])
	await _capture("field-tool-keyboard-800x540")
	await _send_key(KEY_ENTER)
	_expect(screen.find_child("CloseResources",true,false) != null,"左のアイコンをEnterで開ける")
	await _send_key(KEY_ESCAPE)
	_expect(screen.find_child("CloseResources",true,false) == null,"Escで探索へ戻る")
	_check_closed_resource_hint()
	member = screen.find_child("FieldUnit_sift",true,false) as Button
	member.grab_focus()
	await _send_key(KEY_TAB)
	entry = screen.find_child("Resources",true,false) as Button
	hint = entry.get_node("FocusHint") as Control
	_expect(entry.has_focus() and hint.visible,"Tabで選び直せば操作名を表示する")
	var site := screen.find_child("Facilities",true,false) as Button
	site.grab_focus()
	await _send_key(KEY_ENTER)
	_expect(screen.find_child("CloseFacilities",true,false) != null,"ノード管理のアイコンをEnterで開ける")
	await _send_key(KEY_ESCAPE)

# REQ-022-S04
func _check_map_legend_rows() -> void:
	var legend := screen.find_child("MapLegend",true,false) as Control
	if not _expect(legend != null and legend.get_child_count() == 2,"地図の凡例を明示的に2段に分ける"):
		return
	var expected := [
		["unknown","trail","wall","barrier","door","crate","ai"],
		["current","return","NodeSpacer","network"],
	]
	var bounds := legend.get_global_rect()
	var previous_bottom := bounds.position.y
	for index in expected.size():
		var row := legend.get_child(index) as Control
		var items := row.get_children()
		if not _expect(items.map(func(item): return str(item.name).trim_prefix("Legend_")) == expected[index],"凡例の分類と順序が揃う"):
			continue
		var first := (items.front() as Control).get_global_rect()
		_expect(first.position.x == bounds.position.x and first.position.y >= previous_bottom,
			"両段の開始位置を揃え、上下が重ならない")
		previous_bottom = first.end.y
		var right := bounds.position.x
		for item: Control in items:
			var rect := item.get_global_rect()
			_expect(bounds.encloses(rect) and absf(rect.get_center().y - first.get_center().y) <= 1.0
				and rect.position.x >= right,"同じ段に全項目が見切れず並ぶ: " + str(item.name))
			right = rect.end.x
	var network := legend.find_child("Legend_network",true,false) as Control
	if _expect(network != null,"ノードの状態を1つにまとめる"):
		var heading := network.get_node_or_null("NodeLegendHeading") as Label
		_expect(heading != null and heading.text == "ノード："
			and network.get_children().map(func(item): return str(item.name)) == ["NodeLegendHeading","Legend_site","Legend_offline","Legend_base"],
			"ノードの見出しを分け、未確保、未接続、接続済みをこの順で並べる")
		var lower := ["current","return","site","offline","base"]
		var upper_columns := [0,1,4,5,6]
		for index in lower.size():
			var terrain := legend.get_child(0)
			var upper := (terrain.get_child(upper_columns[index]).get_child(0) as Control).get_global_rect()
			var bottom := (legend.find_child("Legend_"+lower[index],true,false).get_child(0) as Control).get_global_rect()
			_expect(absf(upper.position.x-bottom.position.x) <= 1.0 and upper.end.y <= bottom.position.y,
				"対応列の図柄を縦に揃える: " + lower[index])

func _is_sift_logo(logo: TextureRect) -> bool:
	if logo == null or not logo.texture is DPITexture or logo.accessibility_name != "SIFT" \
		or logo.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		return false
	var texture := logo.texture as DPITexture
	var source := load("res://assets/branding/sift-sunburst.svg") as DPITexture
	return source != null and texture.get_source() == source.get_source() \
		and is_equal_approx(texture.base_scale*source.get_height(),logo.custom_minimum_size.y)

# REQ-022-S06
func _check_party_hud() -> void:
	var game = screen.game
	var roster := screen.find_child("FieldRoster",true,false) as Control
	if not _expect(roster != null and roster.get_child_count() > 0,"探索に出撃一覧がある"):
		return
	_expect(roster.get_children().map(func(member): return str(member.name).trim_prefix("FieldUnit_")) == game.active,
		"探索の一覧には出撃中のユニットを出撃順に並べる")
	var header := screen.find_child("FieldHeader",true,false) as HBoxContainer
	var title := screen.find_child("FieldTitle",true,false) as TextureRect
	if not _expect(header != null and title != null,
		"SIFTとユニットを一行のヘッダーに置く"):
		return
	var cluster_group := header.get_node_or_null("ClusterRosterHeader") as HBoxContainer
	var cluster := header.find_child("ChooseCluster",true,false) as Button
	_expect(header.get_child_count() == 2 and header.get_child(0) == title and _is_sift_logo(title)
		and cluster_group != null and cluster_group.get_child_count() == 2
		and cluster != null and cluster_group.get_child(0) == cluster and cluster_group.get_child(1) == roster,
		"タイトル、クラスタ、ユニットをこの順に置く")
	var header_bounds := header.get_global_rect()
	_expect(header_bounds.size.y <= 36.0,"ヘッダーは1行の高さに保つ")
	_check_visible_controls(["FieldHeader","FieldTitle","FieldRoster"])
	_expect(title.get_global_rect().end.x < roster.global_position.x,"グループは左から並べて余白だけで分ける")
	var previous_right := roster.global_position.x
	for key: String in game.active:
		var button := roster.get_node_or_null("FieldUnit_" + key) as Button
		if not _expect(button != null and button.focus_mode == Control.FOCUS_ALL,"ユニットの行をキーボードで選べる"):
			continue
		for state in ["normal","disabled"]:
			var frame := button.get_theme_stylebox(state) as StyleBoxFlat
			_expect(frame != null and not frame.draw_center
				and frame.border_width_left == 0 and frame.border_width_right == 0
				and frame.border_width_top == 0 and frame.border_width_bottom == 0,"通常時と無効時の枠と背景は描かない")
		for state in ["focus","hover"]:
			var highlight := button.get_theme_stylebox(state) as StyleBoxFlat
			_expect(highlight != null and highlight.get_border_width_min() > 0
				and highlight.border_color.get_luminance() > 0.45,"ホバーとフォーカスの輪郭は明瞭")
		if key == "sift":
			_expect(button.text == "GLITCH" and button.text != title.accessibility_name,"初期ユニットの表示名はGLITCHとし、ゲームのタイトルと区別する")
		_expect(button.text == game.stats(key).name and button.get_child_count() == 1
			and _crest_shape("FieldCrest_" + key) == Crest.shape_for(key,Crest.Kind.UNIT),
			"出撃中のユニットの家紋と名前だけを表示する: " + key)
		_check_visible_controls(["FieldUnit_" + key,"FieldCrest_" + key])
		var crest := button.get_child(0) as Control
		_expect(crest != null and absf(crest.get_global_rect().get_center().y-button.get_global_rect().get_center().y) <= 1.0,
			"家紋はクリック領域の中央の高さに揃う")
		var frame := button.get_theme_stylebox("normal")
		var start := button.global_position.x + frame.get_margin(SIDE_LEFT)
		var font := button.get_theme_font("font")
		var name_width := font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
		_expect(crest != null and button.global_position.x >= previous_right
			and start > crest.get_global_rect().end.x
			and absf(button.get_global_rect().get_center().y-header_bounds.get_center().y) <= 1.0,
			"家紋と名前を重ねず、ユニットを左から同じ高さに並べる")
		previous_right = button.get_global_rect().end.x
		_expect(start + name_width <= button.get_global_rect().end.x-frame.get_margin(SIDE_RIGHT),
			"ユニットの名前全体がボタンの中に収まる: " + key)

# REQ-022-S07
func _check_field_protocol(key: String, keyboard: bool, tag := "") -> void:
	var identifier := "FieldUnit_" + key
	var button := screen.find_child(identifier,true,false) as Button
	if not _expect(button != null and not button.disabled,"探索のユニットを選べる: " + key):
		return
	_expect(button.get_tooltip().is_empty() and button.accessibility_name.contains(button.text),
		"出撃ユニット名のホバー説明を出さず、アクセシビリティ名は保つ")
	var game = screen.game
	var before := [game.position,game.maintenance,screen._member,screen._tab]
	var original: Array = game.protocols[key].duplicate(true)
	_expect(game.set_line(key,1,"low","heal"),"実行順を検証するため回復行を追加する")
	var previous: Dictionary = game.protocols.duplicate(true)
	if keyboard:
		button.grab_focus()
		await _send_key(KEY_ENTER)
	else:
		await _click(identifier)
	if not _expect(screen._member == key and screen._tab == "lines"
		and screen.find_child("Target_0",true,false) is Button,"指定したユニットのプロトコルを直接開く: " + key):
		return
	_expect((screen.find_child(identifier,true,false) as Button).disabled,"編成ダイアログの背後から再選択できない")
	_check_visible_controls(["DetailCrest_" + key,"Target_0","CloseLoadout"])
	if not tag.is_empty():
		await _capture(tag)
	await _click("LineDown_0")
	var expected: Dictionary = previous.duplicate(true)
	var first: Dictionary = expected[key].pop_front()
	expected[key].insert(1,first)
	_expect(game.protocols == expected,"選んだユニットの実行順だけを変更できる")
	await _click("LineUp_1")
	_expect(game.protocols == previous,"選んだユニットの実行順を元に戻せる")
	game.protocols[key] = original
	_expect(screen.find_child("AllocationTab",true,false) == null,"ユニットショートカットにも予算タブを表示しない")
	if keyboard:
		await _send_key(KEY_ESCAPE)
	else:
		await _click("CloseLoadout")
	button = screen.find_child(identifier,true,false) as Button
	_expect(screen.find_child("CloseLoadout",true,false) == null and button != null and button.has_focus()
		and before == [game.position,game.maintenance,screen._member,screen._tab],
		"閉じると探索位置、入口のフォーカスと編成の状態を維持する")

# REQ-022-S03
func _check_capacity_ring_pixels() -> void:
	var graph := screen.find_child("CapacityGauge",true,false) as Control
	var layers: Array = graph.call("sectors")
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var transform := root.get_stretch_transform() * graph.get_global_transform()
	var radius := minf(graph.size.x,graph.size.y) * 0.5
	var center := graph.size * 0.5
	var radii := [0.742,0.811,0.88]
	var levels := []
	var blanks := 0
	for layer in range(3):
		var lightness: Array[float] = []
		for sector in layers[layer]:
			var angle := TAU * (float(sector.start) + float(sector.end)) * 0.5 - PI * 0.5
			var direction := Vector2.from_angle(angle)
			var pixel := frame.get_pixelv(Vector2i(transform * (center + direction * radius * radii[layer])))
			var background := frame.get_pixelv(Vector2i(transform * (center + direction * radius * 0.94)))
			if sector.kind == "empty":
				blanks += 1
				_expect(pixel == background,"未投入区間は外周より外と同じ背景色")
			else:
				_expect(pixel.get_luminance() > background.get_luminance() + 0.12,"投入と予算の弧を暗い背景から識別する")
				lightness.append(pixel.get_luminance())
		levels.append([lightness.min(),lightness.max()])
	_expect(blanks > 0 and levels[0][1] < levels[1][0] and levels[1][1] < levels[2][1],
		"描画した弧を内周、中周、外周の順で明るくする")
	var energy: Dictionary = layers[1][0]
	var game = screen.game
	var ratio := float(game.maintenance) / int(game.maintenance_limit())
	var arc: Dictionary = layers[2][0]
	var portion := (float(arc.end) - float(arc.start)) / (float(energy.end) - float(energy.start)) if arc.kind == "remaining" else 0.0
	_expect(arc.start == energy.start and is_equal_approx(portion,ratio) and (arc.kind == "empty") == (ratio == 0.0),
		"外周エネルギーが残量の割合で中周区間を埋める")
	var sample := (ratio+1.0)*0.5 if ratio < 1.0 else 0.9
	var tail_angle := TAU * lerpf(energy.start,energy.end,sample) - PI * 0.5
	var tail := Vector2.from_angle(tail_angle)
	var tail_point := center + tail * radius * 0.88
	var tail_pixel := frame.get_pixelv(Vector2i(transform * tail_point))
	var panel_pixel := frame.get_pixelv(Vector2i(transform * (center + tail * radius * 0.94)))
	_expect((tail_pixel != panel_pixel) == (ratio == 1.0),"消費済み区間は背景、満タンなら終端まで着色")
	_expect(graph.get_tooltip(tail_point).is_empty(),"探索の外周エネルギーもホバーで説明を出さない")
	print("容量リング実画素 %s / 残量率 %.6f / 各周の輝度範囲 %s / 背景と照合した区間 %d" % [root.size,portion,levels,blanks])

# REQ-068-S01, REQ-068-S02, REQ-068-S03
func _check_allocation_flow(budget: Dictionary, energy: Array, storage: Array, modules: Dictionary, connected: int, check_edges := false) -> void:
	var flow := screen.find_child("BudgetAllocationFlow",true,false) as Control
	if not _expect(flow != null,"最長4段の配分図を表示する"):
		return
	var rect := flow.get_global_rect()
	var dashboard := screen.find_child("BudgetDashboard",true,false) as Control
	var description := dashboard.find_child("BudgetDescription_maintenance",true,false) as Label
	var body_line := description.get_theme_font("font").get_height(description.get_theme_font_size("font_size"))
	var usage_rect := dashboard.get_global_rect()
	_expect(flow.mouse_filter == Control.MOUSE_FILTER_IGNORE and flow.focus_mode == Control.FOCUS_NONE
		and rect.size.x < usage_rect.size.x and absf(usage_rect.position.y-rect.end.y-2.0*body_line) <= 1.0,
		"配分図は入力を受け付けず、小円まで本文2行分空ける")
	if screen.size.x >= screen.size.y:
		_expect(rect.size.x >= 0.98*usage_rect.size.x,"横画面の配分図は左右の余白を詰めて右ペイン全体に広げる")
	_expect(flow.get_children().all(func(label): return not label.visible or rect.grow(1.0).encloses(label.get_global_rect())),
		"ラベルをサンキー図の領域に収める")
	var total_label := flow.get_node("AllocationTotal") as Label
	var total_title := flow.get_node("AllocationCaption") as Label
	_expect(total_label.text == str(Capacity.total(budget)) and total_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
		and absf(total_title.get_global_rect().end.x-total_label.get_global_rect().end.x) <= 1.0,
		"左列の右端に総容量の実数を揃える")
	for key: String in Capacity.CATEGORIES:
		_expect((flow.get_node("AllocationValue_"+key) as Label).text == str(int(budget[key])),"中列の値が配分案と一致する: "+key)
	var actual := modules.merged({"remaining":energy[0],"spent":int(energy[1])-int(energy[0]),"stored":storage[0],"connected":connected,"modules":Capacity.total(modules)})
	for key: String in actual:
		_expect((flow.get_node("DetailValue_"+key) as Label).text == str(int(actual[key])),"内訳の値は整数の実数: "+key)
	var stock := Capacity.storage_needed(screen.game.data,int(storage[0]))
	var used := Capacity.total(modules)
	var module_share := clampi(floori(int(budget.storage)*0.5),used,int(budget.storage)-stock)
	var energy_span := float(budget.maintenance)*int(energy[0])/maxi(1,int(energy[1]))
	var free_titles := flow.get_children().filter(func(label): return label.text == "空き")
	_expect(free_titles.size() == 1 and flow.has_node("DetailName_shared_free"),"空きのラベルは第4列の1か所だけ")
	_check_allocation_routes(flow,{
		"total":budget,
		"maintenance":{"remaining":energy_span,"spent":float(budget.maintenance)-energy_span},
		"storage":{"modules":module_share,"stored":stock,"shared_free":int(budget.storage)-module_share-stock},
		"facility":{"connected":connected,"shared_free":int(budget.facility)-connected},
		"modules":modules.merged({"shared_free":module_share-used}),
	})
	if check_edges:
		var sample: Control = flow.get_script().new()
		sample.hide()
		flow.add_child(sample)
		sample.size = rect.size
		sample.call("set_allocation",Capacity.tree({"maintenance":40,"storage":50,"facility":10},
			[39,51],{"modules":25,"stock":1,"count":2,"limit":40},{"slots":4,"triggers":0,"unassigned":7},4))
		var empty_bands: Array = sample.call("bands").filter(func(band): return band.empty)
		var empty_sources: Array = empty_bands.map(func(band): return band.from)
		empty_sources.sort()
		var target: Vector2 = empty_bands[0].finish if not empty_bands.is_empty() else Vector2.ZERO
		var common := sample.get_node("DetailName_shared_free") as Label
		var inner := sample.get_node("DetailName_modules") as Label
		_expect(empty_sources == ["facility","modules","storage"]
			and empty_bands.all(func(band): return band.to == "shared_free" and is_equal_approx(band.finish.x,target.x))
			and common.position.x > inner.position.x,
			"消費を除く3枝の空きは第4列の同じ出口に集約する")
		var spent_band: Array = sample.call("bands").filter(func(band): return band.to == "spent")
		_expect((sample.get_node("DetailName_spent") as Label).text == "消費"
			and (sample.get_node("DetailValue_spent") as Label).text == "12"
			and spent_band.size() == 1 and spent_band[0].from == "maintenance" and not spent_band[0].empty,
			"エネルギーの消費量を第3列へ分離し、空きには流さない")
		sample.call("set_allocation",Capacity.tree({"maintenance":0,"storage":100,"facility":0},
			[0,0],{"modules":100,"stock":0,"count":1,"limit":1},{"unassigned":100},0))
		_check_allocation_routes(sample,{"total":{"storage":100},"storage":{"modules":100},"modules":{"unassigned":100}})
		_expect((sample.get_node("DetailValue_remaining") as Label).text == "0"
			and (sample.get_node("DetailValue_shared_free") as Label).text.is_empty(),"0を実数表示し、空きの異単位を合計しない")
		sample.free()

# REQ-068-S02, REQ-068-S03
func _check_allocation_routes(flow: Control, wanted: Dictionary) -> void:
	var observed := {}
	for band: Dictionary in flow.call("bands"):
		_expect(float(band.units) > 0 and float(band.thickness) > 0 and band.finish.x > band.start.x,
			"正の容量だけが右に進む帯になる: %s / %s" % [band.from,band.to])
		_expect(band.empty == (band.to == "shared_free"),"空きは単一の終点に向かう")
		if not observed.has(band.from):
			observed[band.from] = {}
		observed[band.from][band.to] = band.units
	var remaining_categories: Array = observed.keys()
	for parent in wanted:
		var actual: Dictionary = observed.get(parent,{})
		var expected: Dictionary = wanted[parent]
		var positive := expected.keys().filter(func(kind): return float(expected[kind]) > 0.0)
		_expect(actual.size() == positive.size() and positive.all(func(kind):
			return actual.has(kind) and is_equal_approx(float(actual[kind]),float(expected[kind]))),
			"重複なく親の容量を分ける: "+parent)
		remaining_categories.erase(parent)
	_expect(remaining_categories.is_empty(),"モジュール以外の末端に帯を追加しない")

# REQ-030-S04
func _check_budget_usage(budget: Dictionary, modules: Dictionary, energy: Array, storage: Array, connected: int) -> void:
	var dashboard := screen.find_child("BudgetDashboard",true,false) as Control
	if not _expect(dashboard != null,"4用途のダッシュボードを表示する"):
		return
	var scroll := screen.find_child("BudgetScroll",true,false) as ScrollContainer
	if screen.size.x >= screen.size.y:
		_expect(scroll.get_global_rect().encloses(dashboard.get_global_rect()),"横画面では全チャートを初期表示で読める")
		var vertical_bar := scroll.get_v_scroll_bar()
		_expect(not vertical_bar.visible and vertical_bar.max_value <= vertical_bar.page+0.5,
			"横画面ではスクロールバーを隠すだけでなく、全チャートが高さに収まる")
	var stock := Capacity.storage_needed(screen.game.data,int(storage[0]))
	var used := Capacity.total(modules)
	var module_share := clampi(floori(int(budget.storage)*0.5),used,int(budget.storage)-stock)
	var expected := {
		"maintenance": energy,
		"modules": [used,module_share],
		"storage": [used+stock,budget.storage],
		"facility": [connected,budget.facility],
	}
	for key in expected:
		var target: Array = expected[key]
		var graph := dashboard.find_child("BudgetUsageChart_"+key,true,false) as Control
		if key != "modules":
			_expect(_budget_value(key) == int(budget[key]),"中周が配分案を示す: "+key)
		if not _expect(graph != null,"用途別のチャートがある: "+key):
			continue
		var ratio := float(target[0])/float(target[1]) if int(target[1]) > 0 else 0.0
		var arcs: Array = graph.call("segments")
		_expect((arcs.is_empty() if ratio == 0.0 else not arcs.is_empty() and is_equal_approx(float(arcs.back().end),ratio)),
			"外周と同じ分母で使用割合を描く: "+key)
		var label := graph.get_node_or_null("UsagePercent") as Label
		var reading := "%d%%" % roundi(ratio*100.0) if int(target[1]) > 0 else "—"
		_expect(label != null and label.text == reading
			and label.get_global_rect().get_center().is_equal_approx(graph.get_global_rect().get_center()),
			"割合の整数%を円内中央に表示する: "+key)
		if label != null and ratio == 1.0:
			_expect(label.text == "100%" and label.get_combined_minimum_size().length() < graph.size.x * 0.84,
				"満量の100%が円弧の内側に収まる: "+key)
		if key == "modules":
			var kinds := Capacity.MODULE_USES.filter(func(kind): return int(modules[kind]) > 0)
			_expect(arcs.map(func(arc): return arc.kind) == kinds,"モジュールでは使用中の分類だけ弧を描く")
			for arc in arcs:
				_expect(is_equal_approx(float(arc.end)-float(arc.start),float(modules[arc.kind])/module_share),
					"各分類の弧が配分案に占める割合を表す: "+arc.kind)
	_check_module_dashboard_legend(dashboard,modules)
	var storage_legend := dashboard.find_child("BudgetStorageLegend",true,false) as VBoxContainer
	if _expect(storage_legend != null and storage_legend.get_child_count() == 2,"ストレージに2行の凡例を表示する"):
		var description := dashboard.find_child("BudgetDescription_storage",true,false) as Label
		var rect := storage_legend.get_global_rect()
		_expect(absf(rect.position.x-description.global_position.x) <= 1.0
			and rect.position.y > description.get_global_rect().end.y,
			"ストレージの凡例は用途説明の左端と揃えて説明の下に置く")
		var values := {"modules":used,"stored":stock}
		for index in 2:
			var key: String = values.keys()[index]
			var row := storage_legend.get_child(index)
			var value := row.get_node("BudgetStorageValue_"+key) as Label
			var swatch := row.get_node("Swatch") as ColorRect
			_expect(value != null and value.text == str(values[key]) and value.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
				and swatch.color == CapacityRing.PALETTES[CapacityRing.Layer.OUTER][key],
				"使用容量を円と同色で右揃えにする: "+key)
	_check_budget_dashboard_layout(dashboard)

# REQ-030-S03, REQ-030-S04
func _check_module_dashboard_legend(dashboard: Control, modules: Dictionary) -> void:
	var legend := dashboard.find_child("BudgetModuleLegend",true,false) as VBoxContainer
	if not _expect(legend != null,"モジュールの容量を1項目ずつ縦に表示する"):
		return
	var description := dashboard.find_child("BudgetDescription_modules",true,false) as Label
	var legend_rect := legend.get_global_rect()
	var description_rect := description.get_global_rect()
	var inset_rect := (legend.get_parent() as Control).get_global_rect()
	var row_gap := legend.get_theme_constant("separation")
	_expect(absf(legend_rect.position.x-description_rect.position.x) <= 1.0
		and legend_rect.position.y-description_rect.end.y > row_gap
		and dashboard.get_global_rect().encloses(legend_rect),
		"凡例を用途説明の左端に揃える")
	_expect(legend_rect.position.y-inset_rect.position.y > row_gap
		and inset_rect.end.y-legend_rect.end.y > row_gap,
		"凡例の上下に行間より広い余白を置く")
	var keys := ["slots","triggers","unassigned"]
	var order: Array[String] = []
	var value_columns: Array[Rect2] = []
	for entry in legend.get_children():
		order.append(str(entry.name).trim_prefix("CapacityKey_"))
	_expect(order == keys,"プロトコル、トリガー、未配分の3行を並べる")
	for key in keys:
		var value := legend.find_child("BudgetModuleValue_"+key,true,false) as Label
		if not _expect(value != null and value.text == str(int(modules[key])),"配分案の容量を実数で表示する: "+key):
			continue
		var column := value.get_global_rect()
		_expect(value.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT and column.size.x > 20.0
			and (value_columns.is_empty() or (is_equal_approx(column.size.x,value_columns[0].size.x)
			and is_equal_approx(column.end.x,value_columns[0].end.x) and column.position.y >= value_columns[-1].end.y)),
			"各数値は十分な幅を持つ同じ列で右揃えにする: "+key)
		value_columns.append(column)
		var swatch := value.get_parent().get_node_or_null("Swatch") as ColorRect
		_expect(swatch != null and swatch.color == CapacityRing.PALETTES[CapacityRing.Layer.MODULES][key],
			"凡例の色が弧の色と一致する: "+key)

# REQ-030-S03, REQ-030-S04
func _check_budget_dashboard_layout(dashboard: Control) -> void:
	_expect(dashboard.find_children("*","PanelContainer",true,false).is_empty()
		and dashboard.find_children("*","Separator",true,false).is_empty(),"ダッシュボードには背景、枠、罫線を置かない")
	var graph := func(key: String) -> Rect2:
		return (dashboard.find_child("BudgetUsageChart_"+key,true,false) as Control).get_global_rect()
	var energy: Rect2 = graph.call("maintenance")
	var network: Rect2 = graph.call("facility")
	var storage: Rect2 = graph.call("storage")
	var modules: Rect2 = graph.call("modules")
	var storage_description := dashboard.find_child("BudgetDescription_storage",true,false) as Label
	_expect(storage_description.text == "モジュールと予備品" and storage_description.get_line_count() == 1
		and storage_description.get_parent().get_child_count() == 2,
		"ストレージの説明は1行のみで、保管件数は併記しない")
	for area in [energy,network,storage,modules]:
		_expect(dashboard.get_global_rect().encloses(area) and area.size == energy.size,
			"すべての小円が等径でダッシュボードに収まる")
	if screen.size.x < screen.size.y:
		_expect(energy.end.y < network.position.y and network.end.y < storage.position.y and storage.end.y < modules.position.y,
			"縦ではエネルギー、ネットワーク、ストレージ、モジュールを順に積む")
	else:
		_expect(energy.position.x == network.position.x and energy.end.y < network.position.y,
			"横ではエネルギーとネットワークを左列に縦置きする")
		_expect(energy.end.x < storage.position.x and storage.end.x < modules.position.x
			and energy.position.y == storage.position.y and storage.position.y == modules.position.y,
			"横ではストレージが中央、モジュールが右で、3列は上揃え")
		var budget_ring := screen.find_child("BudgetRing",true,false) as Control
		var detail := screen.find_child("BudgetScroll",true,false) as ScrollContainer
		_expect(detail.get_global_rect().position.x-budget_ring.get_global_rect().end.x <= 12.0,
			"サンバーストと右ペインの間隔を詰める")

# REQ-022-S03
func _check_capacity_legend() -> void:
	var legend := screen.find_child("CapacityLegend",true,false) as Control
	if not _expect(legend != null,"総容量の凡例が見える"):
		return
	var gauge := screen.find_child("CapacityGauge",true,false) as Control
	_expect(gauge != null and absf(legend.get_global_rect().get_center().x-gauge.get_global_rect().get_center().x) < 1.0
		and legend.size.x < gauge.size.x,"3行の数値を詰めてサンバーストの中心に揃える")
	var game = screen.game
	var budget: Dictionary = game.capacity_budget()
	var modules: Dictionary = game.module_usage()
	var expected := {
		"maintenance":"%d / %d" % [game.maintenance,game.maintenance_limit()-int(game.data.base_maintenance)],
		"storage":"%d / %d" % [Capacity.total(modules)+int(game.storage_usage().stock),budget.storage],
		"facility":"%d / %d" % [game.connection_capacity(),budget.facility],
	}
	for key in expected:
		var entry := legend.find_child("CapacityKey_" + key,true,false) as Control
		if not _expect(entry != null,"実際の使用と親予算を示す: " + key):
			continue
		var layer := CapacityRing.Layer.MIDDLE
		_expect(entry.get_node("Swatch").color == CapacityRing.PALETTES[layer][key]
			and _label("CapacityRate_"+key) == expected[key],"弧と同じ色の凡例で実数を表示: " + key)
	var extra := legend.find_child("CapacityBase_maintenance",true,false) as Label
	var energy := legend.find_child("CapacityRate_maintenance",true,false) as Label
	_expect(extra != null and extra.text == "+ %d" % int(game.data.base_maintenance)
		and extra.get_theme_color("font_color") != energy.get_theme_color("font_color"),
		"エネルギーの基礎値を別色で示す")
	_expect(legend.find_children("*","Label",true,false).size() == expected.size()*2+1
		and legend.get_child_count() == 3,"探索の凡例をエネルギー、ストレージ、ネットワークの3行だけにする")

func _probe_overlay_sizes(panel_name: String, controls: Array, tag: String) -> void:
	var original := screen.find_child(controls[0],true,false)
	var dims_to_check := [Vector2i(1720,560),Vector2i(800,1150),Vector2i(800,540)]
	for dims in dims_to_check:
		await _resize_for_probe(dims)
		_expect(screen.find_child(controls[0],true,false) == original,"リサイズで開いている画面を保つ: " + tag)
		_check_visible_controls(controls)
		var panel := screen.find_child(panel_name,true,false) as Control
		if not _expect(panel != null and screen.get_global_rect().encloses(panel.get_global_rect()),"表示パネルがクライアント領域内に収まる: " + tag):
			continue
		var actual_size := panel.size * root.get_stretch_transform().get_scale()
		if dims.x > dims.y * 2:
			_expect(actual_size.x >= dims.x * 0.70,"横長で内容幅がクライアントの70%以上になる: " + tag)
		print("内容幅 %s / %s / %.1fx%.1f" % [tag,dims,actual_size.x,actual_size.y])
		await _capture("resize-%s-%dx%d" % [tag,dims.x,dims.y])

# REQ-020-S02
func _round_trip(control_name: String) -> void:
	var original := screen.find_child(control_name,true,false)
	var session: RefCounted = screen.game
	for mode in [Window.MODE_FULLSCREEN,Window.MODE_WINDOWED]:
		root.mode = mode
		_expect(await _wait_for_display(mode),"画面 %s から表示切替が完了し、Mac のフォーカスが戻る" % control_name)
		_expect(screen.find_child(control_name,true,false) == original and screen.game == session,"表示中の画面とセッションを保持する")
		_check_viewport_fit()
		_check_visible_controls([control_name])

func _wait_for_display(mode: Window.Mode) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	var stable_since := 0
	var last_size := Vector2i.ZERO
	while Time.get_ticks_msec() < deadline:
		var desktop := DisplayServer.screen_get_size(root.current_screen)
		var size_matches := (root.size == desktop) == (mode == Window.MODE_FULLSCREEN)
		var mode_matches := DisplayServer.window_get_mode(root.get_window_id()) == int(mode)
		if mode_matches and size_matches and root.has_focus() and root.size == last_size:
			if stable_since == 0:
				stable_since = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - stable_since >= 900:
				return true
		else:
			stable_since = 0
		last_size = root.size
		await process_frame
	print("表示切替の待機終了 / モード %s / 実寸 %s / フォーカス %s" % [root.mode,root.size,root.has_focus()])
	return false

func _send_key(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event,true)
	await _frames()

# REQ-021-S01
func _resize_for_probe(requested: Vector2i) -> void:
	var previous := root.size
	for ratio in [0.33,0.66,1.0]:
		root.size = Vector2i(Vector2(previous).lerp(Vector2(requested),ratio).round())
		await _frames()
		_check_viewport_fit()
	var desktop := DisplayServer.screen_get_usable_rect(root.current_screen)
	root.position = desktop.position + Vector2i((desktop.size - requested) / 2.0)
	var deadline := Time.get_ticks_msec() + 2000
	while root.size != requested and Time.get_ticks_msec() < deadline:
		await process_frame
	await _frames()
	_expect(root.size == requested,"ウィンドウの実クライアントが %s になる (観測 %s)" % [requested,root.size])
	_check_viewport_fit()
	print("ウィンドウ実寸 %s / 論理領域 %s" % [root.size,screen.size])

func _check_viewport_fit() -> void:
	var stretch := root.get_stretch_transform().get_scale()
	_expect(absf(stretch.x - stretch.y) < 0.002,"表示を均等に拡縮する")
	_expect((screen.size * stretch - Vector2(root.size)).abs().length() < 3.0,"ゲームの表示がクライアントの幅と高さを使う")

func _check_visible_controls(identifiers: Array) -> void:
	for identifier in identifiers:
		var component := screen.find_child(identifier,true,false) as Control
		_expect(component != null and screen.get_global_rect().encloses(component.get_global_rect()),"表示領域内: " + identifier)

func _check_scroll_end(identifier: String, requires_scroll := true) -> void:
	var scroll := screen.find_child(identifier,true,false) as ScrollContainer
	if not _expect(scroll != null,"スクロール領域 " + identifier):
		return
	var bar := scroll.get_v_scroll_bar()
	var bottom := floori(bar.max_value - bar.page)
	scroll.scroll_vertical = bottom
	await _frames()
	_expect((bottom > 0 or not requires_scroll) and absf(float(scroll.scroll_vertical) - bottom) <= 1.0,"スクロール領域の末尾に到達する: " + identifier)
	var content := scroll.get_child(0) as Container
	if content != null and content.get_child_count() > 0:
		var last := content.get_child(-1) as Control
		_expect(last.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1.0,"一覧の最後の内容を表示できる: " + identifier)

func _tile(x: int, y: int) -> void:
	await _click("Tile_%d_%d" % [x,y])
	_expect(screen.game.position == Vector2i(x,y),"探索位置 %d,%d" % [x,y])
	_check_facility_tile()
	await _finish_arrival()

func _finish_arrival() -> void:
	var wave := screen.find_child("NodeArrivalSonar",true,false)
	if wave != null and bool(screen.get("_node_arrival_holds_notice")):
		wave.call("_process",float(wave.SECONDS))
		await _frames()

# REQ-012-S09
func _close_protocol_analysis() -> void:
	if screen.find_child("CloseProtocolAnalysis",true,false) == null:
		return
	if (screen.find_child("CloseProtocolAnalysis",true,false) as Button).disabled:
		await create_timer(Main.PROTOCOL_REPORT_LEAD+0.09).timeout
	await _click("CloseProtocolAnalysis")
	await create_timer(Main.STORY_FADE_OUT_SECONDS+0.12).timeout
	_expect(screen.find_child("CloseProtocolAnalysis",true,false) == null
		and screen.find_child("ReportPanel",true,false) != null,"初回解析を閉じて戦闘結果の操作に戻る")

func _click(identifier: String) -> void:
	if identifier.begins_with("Discard_"):
		await _select_reserve_category(identifier.trim_prefix("Discard_").to_int())
	var control = screen.find_child(identifier,true,false)
	if not _expect(control is Button and not control.disabled,"操作できるボタン " + identifier):
		return
	_check_dialog_footer(identifier,control)
	match identifier:
		"PrologueContinue","CoachDone","DismissReturn","DismissRecruitment","ContinueBattle","ConfirmLoot","ConfirmBoss":
			_check_button_role(control,"PrimaryAction")
		"CloseFacilities","CloseResources","CloseLoadout","CloseStorage","ClaimAllLoot","OpenJoinedLoadout","DeclineBoss":
			_check_button_role(control,"")
		"ConfirmDiscard":
			_check_button_role(control,"DangerAction")
	var ancestor: Node = control.get_parent()
	while ancestor != null and not ancestor is ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor is ScrollContainer:
		ancestor.ensure_control_visible(control)
		await _frames()
	await _mouse(control.get_global_rect().get_center())

# REQ-036-S01
func _check_button_role(button: Button, role: String) -> void:
	if not _expect(button != null,"配色を確認できるボタンがある"):
		return
	var style := button.get_theme_stylebox("normal") as StyleBoxFlat
	var base := screen.theme.get_stylebox("normal","Button") as StyleBoxFlat
	_expect(str(button.theme_type_variation) == role,"役割別の共通配色を使う: "+str(button.name))
	if role == "SelectedAction":
		_expect(style.bg_color == base.bg_color and style.border_color != base.border_color,"選択は塗らず枠で区別する")
	elif role in ["PrimaryAction","DangerAction"]:
		_expect(style.bg_color != base.bg_color,"確定と破棄は通常操作と塗り分ける")
		if role == "PrimaryAction":
			var ink: Color = style.bg_color
			_expect(is_equal_approx(ink.r,ink.g) and is_equal_approx(ink.g,ink.b)
				and ink.r > base.bg_color.r and ink.r < 0.17,"主操作の背景は通常操作より少し明るい暗めのグレー")
	_expect(button.get_theme_stylebox("disabled") == screen.theme.get_stylebox("disabled","Button"),
		"無効状態は通常配色を共有する")

# REQ-035-S01
func _check_dialog_footer(identifier: String, control: Control) -> void:
	if identifier not in ["CloseResources","ApplyBudget","CloseLoadout","CloseFacilities","OpenJoinedLoadout",
			"DismissRecruitment","DismissReturn","CloseStorage","ConfirmDiscard","ConfirmLoot","ContinueBattle","ClaimAllLoot","DeclineBoss","ConfirmBoss"]:
		return
	var dialog := control.get_parent()
	while dialog != null and not dialog is PanelContainer:
		dialog = dialog.get_parent()
	if not _expect(dialog != null and control.get_parent() is HBoxContainer,"ダイアログ操作は下端の行に置く: "+identifier):
		return
	var bounds: Rect2 = dialog.get_global_rect()
	var rect := control.get_global_rect()
	_expect(bounds.end.y-rect.end.y <= 28.0 and bounds.end.x-rect.end.x <= 245.0
		and bounds.encloses(rect),"ダイアログ操作は右下に収まる: "+identifier)

func _option_label(field: Button, index: int) -> String:
	return str(field.get_meta("option_labels")[index])

func _select(identifier: String, index: int) -> void:
	if identifier.begins_with("Target_"):
		await _click(identifier.replace("Target_","TargetCategory_"))
		var family: String = ["enemy_placement","ally_parameters","ally_target"][index]
		var groups := screen.find_child("ProtocolPickerScroll",true,false) as ScrollContainer
		if not _expect(groups != null,"分類の一覧を開く"):
			return
		for item: Button in groups.get_child(0).get_children():
			if item.get_meta("picker_value") == family:
				await _mouse(item.get_global_rect().get_center())
				break
		index = 0
	else:
		await _click(identifier)
	await _click("PickerChoice_%d" % index)

func _mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		root.push_input(event,true)
	await _frames()

func _frames() -> void:
	# 演出の時間経過は REQ-053-S03 で確認し、他の画面テストは完了後を検証する。
	for _phase in range(3):
		if is_instance_valid(screen) and screen._story_transition != null and screen._story_transition.is_valid():
			screen._story_transition.custom_step(3.0)
	await process_frame
	if is_instance_valid(screen) and screen.find_child("BattleEntryFade",true,false) != null:
		# 走破テストは演出の時間を待たず、暗転自体の順序は REQ-065-S01 で検証する。
		screen.call("_advance_battle_entry",preload("res://game/main.gd").BATTLE_ENTRY_SECONDS)
	await process_frame

func _part_reading(identifier: String) -> String:
	var reading := screen.find_child(identifier,true,false)
	if reading is HBoxContainer and identifier.begins_with("PartPower_"):
		var id := identifier.trim_prefix("PartPower_")
		return _part_reading("PartPowerHeading_"+id)+" "+_part_reading("PartPowerBase_"+id)+_part_reading("PartPowerDelta_"+id)
	if reading is RichTextLabel:
		return reading.get_parsed_text()
	return reading.text if reading is Label else ""

func _label(identifier: String) -> String:
	var label := screen.find_child(identifier,true,false) as Label
	return "" if label == null else label.text

func _has_text(needle: String) -> bool:
	for node in screen.find_children("*","Label",true,false):
		if node.text.contains(needle):
			return true
	for node in screen.find_children("*","RichTextLabel",true,false):
		if node.get_parsed_text().contains(needle):
			return true
	return false

func _expect(condition: bool, message: String) -> bool:
	if not condition:
		failed = true
		push_error(message)
	return condition

# REQ-003-S05
func _check_item_switch_focus(choice: CheckButton, footer_id: String) -> void:
	_expect(choice.has_focus(),"個体選択のスイッチにフォーカスする: " + footer_id)
	_expect(choice.get_theme_stylebox("focus") is StyleBoxEmpty,
		"個体選択のスイッチにはフォーカス枠がない: " + footer_id)
	for state in ["normal","pressed","hover","hover_pressed"]:
		var style := choice.get_theme_stylebox(state) as StyleBoxFlat
		_expect(style != null and style.get_border_width_min() == 0 and style.border_color.a == 0.0,
			"個体選択のスイッチには状態別の外枠がない: " + state)
	var footer := screen.find_child(footer_id,true,false) as Button
	_expect(footer != null and not footer.get_theme_stylebox("focus") is StyleBoxEmpty,
		"通常ボタンのフォーカス枠を維持する: " + footer_id)

func _capture_focused_switch(id: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2.ONE
	motion.global_position = Vector2.ONE
	root.push_input(motion,true)
	await _frames()
	await _capture(id)

func _capture(id: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var file := capture_dir.path_join(id + ".png")
	var status: int = root.get_texture().get_image().save_png(file)
	_expect(status == OK,"画面を保存する: " + file)


# REQ-045-S01
func _check_guard_confirmation() -> void:
	screen._start()
	await _frames()
	var game = screen.game
	for region in game.data.regions:
		region.chance = 0
	for point in [Vector2i(1,2),Vector2i(1,3),Vector2i(2,3),Vector2i(3,3)]:
		await _tile(point.x,point.y)
	await _click("ConfirmLoot")
	await _tile(4,3)
	if not _expect(screen.find_child("GuardConfirmation",true,false) != null and game.combat == null
			and _has_text("正面からの削り合いは不利"),"警備機の特徴と交戦確認を先に表示する"):
		return
	await _capture("early-guard-confirm")
	await _click("DeclineGuard")
	_expect(game.position == Vector2i(4,3) and game.combat == null
		and screen.find_child("GuardConfirmation",true,false) == null,"警備機を見送って探索を続けられる")
	await _tile(4,3)
	_expect(screen.find_child("GuardConfirmation",true,false) != null and game.combat == null,
		"現在地を選ぶと警備機の確認を開き直せる")
	await _click("ConfirmGuard")
	_expect(game.combat != null and game.combat.enemies.size() == 1
		and game.combat.enemies[0].key == "guard", "交戦するを選んだ時だけ警備機戦を開始する")

# REQ-047-S05
func _check_fusion_panel() -> void:
	var original = screen.game
	var original_highlight: Dictionary = screen._fusion_highlight.duplicate()
	var original_tab: String = screen._tab
	var original_family: String = screen._parts_family
	var data: Dictionary = original.data.duplicate(true)
	# 同じタブ内に長い効果を持つ比較対象も置く。
	data.items.repair_cache.catalog_family = "blade"
	data.items.cutter.weapon.rate = 67
	var fixture = preload("res://game/session.gd").new(data,original.seed)
	var upgraded: int = fixture.grant("cutter")
	fixture.fuse_module(upgraded,fixture.grant("cutter"))
	var material: int = fixture.grant("cutter")
	var same_rank: int = fixture.grant("cutter")
	var healing: int = fixture.grant("repair_cache")
	fixture.maintenance = fixture.maintenance_limit()
	fixture.compute_held = 63
	fixture.cycles = int(fixture.data.compute.intake_cycles)-3
	var energy_before: int = fixture.maintenance
	var expected_energy: int = energy_before-int(fixture.data.fusion.energy_costs[0])
	screen.game = fixture
	screen._tab = "parts"
	screen._parts_family = "blade"
	screen._open_editor()
	await _frames()
	var eligible := screen.find_child("Fuse_1",true,false) as Button
	if _expect(eligible != null and screen.find_child("Fuse_2",true,false) == null
		and screen.find_child("OpenFusion",true,false) == null,"合成可能な個体の行だけにボタンを表示する"):
		var remove := screen.find_child("Remove_1",true,false) as Button
		var reserve_fuse := screen.find_child("Fuse_%d" % material,true,false) as Button
		var rate_a := screen.find_child("PartSuccess_1",true,false) as Label
		var rate_b := screen.find_child("PartSuccess_%d" % material,true,false) as Label
		_expect(rate_a != null and rate_b != null and rate_a.text == "成功率 67%" and rate_b.text == rate_a.text
			and is_equal_approx(rate_a.global_position.x,rate_b.global_position.x),"採用済みと予備の武器を個別設定の成功率で比較し、列を揃える")
		var adopt := screen.find_child("Equip_%d" % material,true,false) as Button
		var effect_a := screen.find_child("PartEffect_1",true,false) as Control
		var effect_b := screen.find_child("PartEffect_%d" % material,true,false) as Control
		_expect(eligible.get_index()+1 == remove.get_index() and eligible.get_parent() == remove.get_parent()
			and reserve_fuse.get_index()+1 == adopt.get_index() and reserve_fuse.get_parent() == adopt.get_parent()
			and is_equal_approx(eligible.global_position.x,reserve_fuse.global_position.x)
			and is_equal_approx(effect_a.global_position.x,effect_b.global_position.x),"合成は外すと採用の左隣に揃える")
		var long_effect := screen.find_child("PartEffect_%d" % healing,true,false) as Label
		_expect(long_effect != null and long_effect.get_line_count() == 1 and is_equal_approx(long_effect.size.x,effect_a.size.x),
			"長いモジュール効果も他の行と同じ幅内で1行に収める")
		await _capture("fusion-actions")
		await _click("Fuse_1")
		_expect(_label("FusionEnergyReading") == "%d → %d" % [energy_before,expected_energy]
			and _label("FusionComputeReading") == "63 / %d (残周期3)" % fixture.compute_goal()
			and _has_text("絶断刀 とエネルギー "),"確認にエネルギーと演算資源を2行で表示する")
		var warning := screen.find_child("FusionComputeWarning",true,false) as Label
		var energy := screen.find_child("FusionEnergyReading",true,false) as Label
		var compute := screen.find_child("FusionComputeReading",true,false) as Label
		var heading := screen.find_child("FusionEnergyReadingHeading",true,false) as Label
		var next_heading := screen.find_child("FusionComputeReadingHeading",true,false) as Label
		_expect(warning != null and heading != null and next_heading != null and energy != null and compute != null
			and heading.global_position.y-warning.get_global_rect().end.y >= warning.size.y
			and heading.global_position.x-warning.global_position.x >= 32
			and is_equal_approx(next_heading.global_position.x,heading.global_position.x)
			and is_equal_approx(compute.global_position.x,energy.global_position.x)
			and absf(energy.global_position.x-heading.get_global_rect().end.x-16.0) <= 2.0,
			"説明の下に1行分の余白を取り、字下げした項目名の近くに数値を揃える")
		await _capture("fusion-before")
		await _click("CloseFusion")
		_expect(fixture.maintenance == energy_before and not fixture.module_instance(material).is_empty(),"戻るだけでは消費しない")
		await _click("Fuse_1")
		await _click("ConfirmFusion")
		var effect := screen.find_child("PartPowerBase_1",true,false) as RichTextLabel
		var delta := screen.find_child("PartPowerDelta_1",true,false) as RichTextLabel
		_expect(screen.find_child("FusionPanel",true,false) == null and _label("PartName_1") == "絶断刀　 +1"
			and effect != null and effect.text.count("[color=") == 1 and effect.get_parsed_text().is_valid_int()
			and delta != null and delta.text.count("[color=") == 1 and delta.get_parsed_text().strip_edges().begins_with("+")
			and effect.get_line_count() == 1 and effect.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and _part_reading("PartPowerHeading_1") == "攻撃"
			and fixture.module_instance(material).is_empty() and not fixture.module_instance(upgraded).is_empty()
			and not fixture.module_instance(same_rank).is_empty(),"一覧に戻り、変更された数値だけを強調し、最も強化の少ない最小IDの予備品を消費する")
		await _capture("fusion-loadout")
		fixture.maintenance = 0
		screen._render()
		_expect(screen.find_child("Fuse_1",true,false) == null,"同種予備品があってもエネルギー不足では合成を出さない")
	screen._close_editor()
	screen.game = original
	screen._fusion_highlight = original_highlight
	screen._tab = original_tab
	screen._parts_family = original_family
	screen._render()
	await _frames()
	print("合成画面: " + ("失敗" if failed else "成功"))
