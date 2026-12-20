extends Control
## 地図、編成、全自動戦闘を単一の操作画面に表示する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const SaveSlot := preload("res://game/save_slot.gd")
const DemoLocale := preload("res://game/localization.gd")
const LANGUAGE_MODES := ["system","ja","en"]
const SETTINGS_ICON := preload("res://assets/branding/settings-gear.svg")
const MANUAL_ICON := preload("res://assets/branding/manual-book.svg")
const MANUAL_URL := "https://glitch-sound.github.io/sift-demo/manual/?from=game"
const Targets := preload("res://game/protocol_targets.gd")
const Combat := preload("res://game/combat.gd")
const Formation := preload("res://game/battle_formation.gd")
const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")
const CoachOverlay := preload("res://game/coach_overlay.gd")
const DialogBackdrop := preload("res://game/dialog_backdrop.gd")
const ControllerInput := preload("res://game/controller_input.gd")
const ComputeCircle := preload("res://game/compute_circle.gd")
const BudgetRing := preload("res://game/budget_ring.gd")
const ResourceAllocationFlow := preload("res://game/resource_allocation_flow.gd")
const ResourceUsageRing := preload("res://game/resource_usage_ring.gd")
const BattleReportRing := preload("res://game/battle_report_ring.gd")
const Crest := preload("res://game/crest.gd")
const InheritanceBoardLattice := preload("res://game/inheritance_board_lattice.gd")
const BattleGlyph := preload("res://game/battle_glyph.gd")
const ModuleFamilyNavigator := preload("res://game/module_family_navigator.gd")
const AttributeAffinityDiagram := preload("res://game/attribute_affinity_diagram.gd")
const BattleAttackFx := preload("res://game/battle_attack_fx.gd")
const BattleEnemyDissolve := preload("res://game/battle_enemy_dissolve.gdshader")
const BattleStatusFx := preload("res://game/battle_status_fx.gd")
const NodeArrivalSonar := preload("res://game/node_arrival_sonar.gd")
const MapMarkers := preload("res://game/map_markers.gd")
const Lucide := preload("res://game/lucide.gd")
const Collections := preload("res://game/collection_catalog.gd")
enum ButtonRole { STANDARD, PRIMARY, SELECTED, DANGER }

const WEB_FONT := preload("res://assets/fonts/JapaneseFallback.tres")
const SIFT_LOGO := preload("res://assets/branding/sift-sunburst.svg")
const FIELD_LOGO_HEIGHT := 28.0
const DEVELOPER_TOGGLE_FONTS := Vector2i(15,42)
const PORTRAIT_TOGGLE := &"PortraitToggle"
const COLLECTION_TOOLS := {
	"modules":["モジュール","package","分類を選び、取得済みのモジュールの基礎値を比較する"],
	"protocols":["プロトコル","list-ordered","取得した対象条件を確認"],
	"triggers":["トリガー","zap","編成管理で設定した発動条件を記録"],
	"logs":["探索ログ","file-text","読了した探索ログを見返せる"],
	"units":["ユニット","radar","加入した味方と撃破した敵の情報を確認"],
}
const MODULE_FAMILY_NOTES := {
	"blade":"一太刀で単体を狙う切断武器",
	"dual_blade":"二枚の刃で同じ敵を連続攻撃する",
	"rotor_blade":"回転する刃で単体を連続攻撃する",
	"pole_blade":"長柄の刃で横一列を薙ぐ",
	"striker":"打撃を一点に集中させる",
	"pummel":"同じ敵に打撃を繰り返す",
	"stake":"杭の衝撃が縦一列に届く",
	"resonator":"振動を横一列に広げる",
	"projector":"狙いを絞り、単体を貫く",
	"scattergun":"散弾で横一列を攻撃する",
	"repeater":"連射で単体に弾を集中させる",
	"piercer":"縦一列の敵を貫く",
	"intruder":"単体の制御系に干渉する",
	"echo_driver":"同じ敵の制御系に繰り返し干渉する",
	"serial_node":"縦一列の敵の制御系に干渉する",
	"wide_node":"横一列の敵の制御系にまとめて干渉する",
	"armor_cut":"電脳攻撃に強く、衝撃攻撃に弱い繊維装甲",
	"armor_impact":"切断攻撃に強く、貫通攻撃に弱い緩衝装甲",
	"armor_bullet":"衝撃攻撃に強く、電脳攻撃に弱い積層装甲",
	"armor_cyber":"貫通攻撃に強く、切断攻撃に弱い遮断装甲",
	"armor":"被ダメージを抑え、特定の属性や状態に備える",
	"drive":"駆動系を調整し、ユニットの性能を補う",
	"reinforcement":"ユニットが耐えられるダメージを増やす",
	"control_memory":"プロトコルやトリガーの設定枠を増やす",
	"repair_code":"味方の回復・再起動に使う",
	"cleanse":"対応する状態が付いた味方をトリガーで解除する",
	"interference":"味方の攻撃や能力を補い、敵の能力を下げる",
}
const MODULE_PROFILE_VALUE := Color("#ccd3d2")
const MODULE_PORTRAIT_HEADING_FONT := 21
const MODULE_PORTRAIT_VALUE_FONT := 24
const COLLECTION_DIVIDER_MARGIN := 8
const COLLECTION_DIVIDER := Color("#353535")
const DEVELOPER_OPTIONS := {
	"reveal_map":["未踏マスを表示","探索済みにせず未踏の地形を表示"],
	"warp":["任意移動","探索マップで表示済みのマスへ移動"],
	"skip_battle":["戦闘スキップ","演出を省略し、報酬と進行は通常どおり確認"],
	"free_energy":["エネルギー消費なし","移動・回復・合成・復元の消費を免除"],
	"protect_reserves":["演算資源の不足ペナルティなし","取込と残周期は維持し、予備品の喪失を免除"],
	"show_collections":["収集図鑑をすべて表示","取得の記録を変えず、編成でも全条件を選べる"],
}
const STORY_SHADE := Color(0.008,0.009,0.012,0.94)
const STORY_EDGE_ALPHA := 0.68
const STORY_FADE_IN_SECONDS := 0.95
const PROTOCOL_REPORT_LEAD := 0.38
const STORY_FADE_OUT_SECONDS := 0.85
const STORY_BLACK_HOLD_SECONDS := 0.20
const PROLOGUE_BACKDROP := Color("#16191d")
const PROLOGUE_LOGO_HEIGHT := 48.0
const PORTRAIT_LOGO_HEIGHT := 78.0
const INK := Color("#010203")
const PANEL := Color("#040608")
const MAP_BACKDROP := Color("#020304")
const MAP_FOG_FILL := Color("#020407")
const ROSTER_SELECTED_BG := Color("#1a1a1a")
const ROSTER_SELECTED_MARK := Color("#979797")
const ROSTER_TAP_SLOP := 12.0
const LIFT := Color("#080b0f")
const DIALOG_FILL := Color("#030405")
const EDGE := Color("#313943")
const DIALOG_EDGE := Color("#4b4b4b")
const BUTTON_FILL := Color("#060606")
const BUTTON_EDGE := Color("#292929")
const BUTTON_FOCUS := Color("#5e5e5e")
const TEXT := Color("#e9f2f0")
const MUTED := Color("#abbfc9")
const FAINT := Color("#839ba7")
const ACCENT := Color("#a5a5a5")
const LIME := Color("#d9ef9e")
const AMBER := Color("#ffc782")
const RED := Color("#ff9b91")
const TACTICAL_WARNING_BORDER := Color("#e86d69")
const ENEMY_WHITE := Color("#d9dfe4")
const BUTTON_ROLES := {
	ButtonRole.PRIMARY: &"PrimaryAction",
	ButtonRole.SELECTED: &"SelectedAction",
	ButtonRole.DANGER: &"DangerAction",
}
const BATTLE_CELL_EDGE := 34
const BATTLE_CELL_GAP := 3
const BATTLE_FORMATION_CREST_EDGE := 43
const BATTLE_INFO_WIDTH := 300
const EDIT_FORMATION_EDGE := 44
const EDIT_FORMATION_CREST_EDGE := 48
const BATTLE_INFO_FONT := 14
const BATTLE_INFO_CREST_EDGE := 22
const BATTLE_INFO_ICON_GAP := 3
const BATTLE_STAGE_WEIGHT := 0.84
const ENEMY_DISSOLVE_SECONDS := 0.46
const BATTLE_RESULT_HOLD_SECONDS := 0.6
const BATTLE_RESULT_NO_POINTER := -2
const BATTLE_ENTRY_DARK_AT := 0.06
const BATTLE_ENTRY_REVEAL_AT := 0.10
const BATTLE_ENTRY_SECONDS := 0.18
const LOG_CREST_EDGE := 22
const LOG_FONT_SIZE := 15
const LOG_MIN_FONT_SIZE := 12
const MODULE_ATTACK_SUFFIX := "で攻撃"
const MODULE_ATTACK_SUFFIX_INK := Color("#899198")
const LOG_RESULT_WIDTH := 104.0
# 棒は全ユニットで同じ能力上限を使う。
const UNIT_STAT_AXES := [
	["VIT","hp",Color("#7c8389")],
	["ATK","attack",Color("#a15358")],
	["DEF","armor",Color("#548369")],
	["SPD","speed",Color("#4f77a1")],
	["CYB","cyb",Color("#9a8146")],
]
const PART_COLUMN_GAP := 14
const PART_PARAMETER_COLUMNS := ["Power","Success","Effect","Capacity"]
const PART_ACTION_WIDTH := 68.0
const PART_FUSION_WIDTH := 52.0
const LOG_COLUMN_GAP := 16
const LOG_ACTION_INSET := 8
const LOG_ACTION_WIDTH := 258.0
# 極端に長い名前のために、最小幅で他の列が押し出されるのを防ぐ。
const LOG_NAME_MAX_WIDTH := 150.0
const LOG_TARGET_MAX_WIDTH := 200.0
const Modules := preload("res://game/combat_modules.gd")
const KIND := Capacity.LABELS
const BUDGET_GUIDE := {
	"maintenance":"移動と回復に使う",
	"storage":"モジュールと予備品で共有する",
	"facility":"ノードを接続する容量",
}
const BUDGET_DESCRIPTIONS := {
	"maintenance":"移動と回復",
	"modules":"装備と戦闘設定",
	"storage":"モジュールと予備品",
	"facility":"ノードの接続",
}
const STAT := {"hp":"HP","attack":"攻撃","armor":"装甲","speed":"速度","cyb":"CYB","power":"威力",
	"maintenance":"最大量","slots":"行数","triggers":"設定枠"}
const DIRECTIONS := {KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN,KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,
	KEY_W:Vector2i.UP,KEY_S:Vector2i.DOWN,KEY_A:Vector2i.LEFT,KEY_D:Vector2i.RIGHT}

const PAGE_MARGIN := Vector2i(28,18)
const OVERLAY_VERTICAL_INSET := 56.0
const MIN_WINDOW_SIZE := Vector2i(800,540)
const TILE_GAP := 2
const MAP_ZOOM_STEP := 1.1025
const MAP_ZOOM_SENSITIVITY := 0.5
const MAP_ZOOM_MIN := 0.25
const MAP_COMPACT_DETENT := 0.275
const MAP_COMPACT_PAUSE_MS := 200
const MAP_CACHE_PADDING := Vector2i(4,4)
const MAP_ZOOM_MAX := 2.5
const MAP_TAP_SLOP := 12.0
const MAP_DENSITY_COLUMNS := 17
const MIN_TILE_EDGE := 30
const MAX_TILE_EDGE := 42
const TILE_SYMBOL_EDGE := 22
const FIELD_SIDEBAR_WIDTH := 250.0
const FIELD_SIDEBAR_MAX_WIDTH := 320.0
const FIELD_TOOLS_WIDTH := 50.0
const DEVELOPER_HOLD_SECONDS := 0.65
const DEVELOPER_HOLD_SLOP := 10.0
const DEVELOPER_MOUSE_POINTER := -1
const DEVELOPER_NO_POINTER := -2
const SILENT_TOOL_FOCUS := &"silent_tool_focus"
const FIELD_FOOTER_HEIGHT := 38.0
const COMPUTE_LABEL_GAP := 24.0
const COMPUTE_LABEL_NUDGE := 10.0
const COMPUTE_MIN_DIAMETER := 40.0
# | は縦長画面でのみ使う改行位置。
const PROLOGUE_PARAGRAPHS := [
	"西暦20XX年",
	"文明の維持を委ねられたAIは、|合理性の果てに人類を不要と判断\n社会基盤は次々と機能を失い、|人類の文明は崩壊した",
	"生存者は荒廃した環境に適応するために|身体をモジュール化し、\n旧文明の資源にアクセスするために電脳化した",
	"ある日、廃墟の深部から発せられた|奇妙な信号を受信する",
	"生存者たちは限られた資源を取捨選択しながら、|その信号の発信源を目指す",
]
const MAP_TERRAIN_LEGEND := ["unknown","trail","wall","crate","field_log","ai","admin_key"]
const LEGACY_TERRAIN_LEGEND := ["unknown","trail","wall","barrier","door","crate","ai"]
const MAP_LEGEND_BASE_GAP := 6
const MAP_LEGEND_MAX_GAP := 10

var _bold_font_cache: FontVariation
var game: Session
var _screen: Control
const MapSignal := preload("res://game/map_signal.gd")
var _signal_overlay: MapSignal
var _signal_route: Array[Vector2i] = []
var _signal_age := 0.0
var _signal_cycle := -1
var _signal_echo_pending := false
var _opening_signal_armed := false
var _signal_echo_routes: Array[Array] = []
var _signal_source := Vector2i.ZERO
var _signal_receiver := Vector2i.ZERO
var _map_area: Control
var _node_arrival: NodeArrivalSonar
var _node_arrival_holds_notice := false
var _node_arrival_coach_pending := false
var _map_grid: GridContainer
var _map_compact: TextureRect
var _map_cursor: Control
var _inheritance_marker: Control
var _inheritance_point := Vector2i(-1,-1)
var _map_recenter: Button
var _map_camera := Vector2.ZERO
var _map_camera_owner := Vector2i(-999,-999)
var _map_camera_cycle := -1
var _map_mouse_down := false
var _map_mouse_start := Vector2.ZERO
var _map_mouse_previous := Vector2.ZERO
var _map_mouse_dragging := false
var _map_origin := Vector2i.ZERO
var _map_rows := 0
var _map_edge := MIN_TILE_EDGE
var _map_zoom := 1.0
var _map_compact_pause_until := 0
var _active_touches: Dictionary[int,bool] = {}
var _map_touches: Dictionary[int,Vector2] = {}
var _map_emulated_press := false
var _map_touch_start := Vector2.ZERO
var _map_touch_is_tap := false
var _map_touch_dragging := false
var _map_touch_multi := false
var _editor := false
var _part_node_guide: Control
var _formation_open := false
var _fusion_open := false
var _fusion_parent := -1
var _fusion_material := -1
var _fusion_highlight := {}
var _formation_draft := {}
var _formation_selected := ""
var _facilities_open := false
var _facility_block := 1
var _encounter_confirm_open := false
var _archive_restore_open := false
var _seen_compute_intake_cycle := 0
var _seen_compute_shortfall_cycle := -1
var _developer_open := false
var _capacity_gauge: Control
var _developer_pointer := DEVELOPER_NO_POINTER
var _developer_press_origin := Vector2.ZERO
var _developer_hold_elapsed := 0.0
var _collection_open := ""
var _block_intro := {}
var _roster_scroll := 0
var _resources_open := false
var _campaign_enabled := true
var _coach_enabled := true
var _coach_seen := {}
var _coach_overlay: CoachOverlay
var _coach_modes := {}
var _joined_member_after_return := ""
var _organize := false
var _discard_ids: Array[int] = []
var _reserve_family := ""
var _reserve_family_memory := {}
var _member := "sift"
var _tab := "parts"
var _editor_return: Dictionary[String,String] = {}
var _loot_selection: Array[bool] = []
var _paused := false
var _fast := false
var _clock := 0.0
var _logged_battle: Combat
var _battle_log: ScrollContainer
var _battle_lines: VBoxContainer
var _battle_log_offset := -1 # -1 は末尾に追従する。
var _logo_textures := {}
var _startup_error := ""
var _entry_open := true
var _prologue_open := false
var _story_shade: TextureRect
var _story_transition: Tween
var _story_cover: ColorRect
var _story_handoff := false
var _story_fading_out := false
var _settings_open := false
var _settings_result := ""
var _save_prompt := ""
var _save_signature := ""
var _save_path := SaveSlot.PATH
var _preferences_path := "user://sift-settings.cfg"
var _language_mode := "system"
var _manual_opener: Callable = _launch_manual
var _metrics := preload("res://game/demo_metrics.gd").new()
var _metrics_enabled := true
var _editor_scroll := 0
var _parts_family := ""
var _parts_family_memory := {}
var _protocol_picker: Control
var _protocol_picker_scroll: ScrollContainer
var _protocol_picker_rows: VBoxContainer
var _protocol_picker_opener: Button
var _dialog_backdrop := DialogBackdrop.new()
var _controller := ControllerInput.new()
var _controller_active := false
var _controller_menu := false
var _controller_boundary := -1
var _controller_last_boundary := 0
var _controller_budget_before: Dictionary = {}
var _controller_preview := Callable()
var _list_touch_scroll := preload("res://game/list_touch_scroll.gd").new()
var _draft_budget := {}
var _drag_budget := {}

func _ready() -> void:
	_metrics.setup_web()
	_read_preferences()
	theme = _game_theme()
	_configure_window()
	_render()

func _configure_window() -> void:
	var window := get_window()
	window.focus_exited.connect(_cancel_pointer_input)
	window.focus_exited.connect(_controller.reset)
	Input.joy_connection_changed.connect(func(_device,_connected): _controller.reset())
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if DisplayServer.get_name() == "headless" or window.is_embedded():
		return
	window.min_size = MIN_WINDOW_SIZE
	if OS.get_name() == "macOS":
		if window.has_focus():
			_enter_fullscreen.call_deferred()
		else:
			window.focus_entered.connect(_enter_fullscreen,CONNECT_ONE_SHOT)

func _enter_fullscreen() -> void:
	get_window().mode = Window.MODE_FULLSCREEN

func _process(delta: float) -> void:
	if is_instance_valid(_battle_entry_cover):
		_advance_battle_entry(delta)
		return
	_update_developer_hold(delta)
	_update_map_signal(delta)
	if is_instance_valid(_coach_overlay):
		return
	if game == null or game.combat == null or _paused:
		_clock = 0.0
		return
	_clock += delta
	var interval := float(game.data.fast_battle_seconds if _fast else game.data.normal_battle_seconds)
	if not game.combat.result.is_empty():
		interval = BATTLE_RESULT_HOLD_SECONDS
	elif game.combat.history.is_empty():
		interval = maxf(interval,game.combat.opening_seconds)
	if _clock >= interval:
		_step_battle()

func _update_map_signal(delta: float) -> void:
	if game == null or not is_instance_valid(_signal_overlay):
		_signal_echo_pending = false
		_signal_echo_routes.clear()
		return
	var field := _screen.get_node_or_null("FieldPage")
	if not is_instance_valid(field):
		return
	if field.process_mode == Node.PROCESS_MODE_DISABLED or is_instance_valid(_coach_overlay) \
			or is_instance_valid(_node_arrival) or is_instance_valid(_story_cover) or game.completed:
		_signal_echo_pending = false
		if not _signal_echo_routes.is_empty() or not _signal_route.is_empty():
			_signal_echo_routes.clear()
			_signal_route.clear()
			_signal_overlay.queue_redraw()
		return
	if not _signal_route.is_empty() and _signal_cycle != game.cycles:
		_signal_route.clear()
		_signal_overlay.queue_redraw()
	# 青い信号のあとに出す赤い信号は、その時点の現在地へ向け直す。
	if game.cycles != _signal_cycle:
		_signal_echo_pending = false
	if game.position != _signal_receiver or game.cycles != _signal_cycle:
		if not _signal_echo_routes.is_empty():
			_signal_echo_routes.clear()
			_signal_overlay.queue_redraw()
	var next := game.take_signal_route()
	if not next.is_empty():
		_signal_echo_routes.clear()
		# 発信元は固定し、画面外の線だけ描画時に隠す。
		_signal_route.assign(next)
		_signal_age = 0.0
		_signal_cycle = game.cycles
		_signal_source = next.back()
		_signal_receiver = game.position
		_signal_echo_pending = true
	if _signal_route.is_empty() and _signal_echo_routes.is_empty():
		return
	_signal_age += delta
	if not _signal_route.is_empty() and _signal_age >= MapSignal.DURATION:
		_signal_route.clear()
		if _signal_echo_pending:
			_signal_echo_pending = false
			_signal_receiver = game.position
			_signal_echo_routes.assign(game.nearby_ai_signal_routes(_signal_source))
			_signal_age = 0.0
	elif not _signal_echo_routes.is_empty() and _signal_age >= MapSignal.WEAK_DURATION:
		_signal_echo_routes.clear()
	_signal_overlay.age = _signal_age
	_signal_overlay.queue_redraw()

func _cancel_pointer_input() -> void:
	_cancel_developer_hold()
	_active_touches.clear()
	_map_touches.clear()
	_map_mouse_down = false
	_map_emulated_press = false
	_battle_result_pointer = BATTLE_RESULT_NO_POINTER
	_battle_result_emulated_left = false
	_list_touch_scroll.cancel()
	_dialog_backdrop.cancel()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_controller_event(event)
		return
	if _controller_active and (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_finish_controller_boundary(false)
		_controller_active = false
		_controller_menu = false
		_show_controller_budget()
	# 暗転や一覧に入力を渡す前に追跡し、途中で離した指を残さない。
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_active_touches[event.index] = true
		else:
			_active_touches.erase(event.index)
	if _node_arrival_holds_notice or is_instance_valid(_battle_entry_cover) or is_instance_valid(_story_cover) or _story_fading_out:
		get_viewport().set_input_as_handled()
		return
	if _handle_dialog_backdrop(event) or _handle_battle_result_tap(event) or _handle_protocol_picker(event) \
			or _handle_module_tabs_touch(event) or _handle_list_touch(event):
		get_viewport().set_input_as_handled()
		return
	var map_handled := _handle_map_input(event)
	if _handle_developer_hold(event) or map_handled:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo or game == null:
		return
	if is_instance_valid(_part_node_guide):
		if event.keycode == KEY_ESCAPE:
			var dismiss: Callable = _part_node_guide.get_meta(DialogBackdrop.DISMISS)
			dismiss.call()
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_coach_overlay) or is_instance_valid(_protocol_picker):
		return
	if _settings_open:
		if event.keycode == KEY_ESCAPE:
			if _save_prompt.is_empty():
				_close_settings()
			else:
				_close_save_prompt()
			get_viewport().set_input_as_handled()
		return
	if not _block_intro.is_empty() or _compute_intake_pending():
		return
	if not _collection_open.is_empty():
		if event.keycode == KEY_ESCAPE:
			_close_collection()
			get_viewport().set_input_as_handled()
		return
	if _developer_open:
		if event.keycode == KEY_ESCAPE:
			_close_developer_layer()
			get_viewport().set_input_as_handled()
		return
	if _archive_restore_open:
		if event.keycode == KEY_ESCAPE:
			_close_archive_restore()
			get_viewport().set_input_as_handled()
		return
	if _encounter_confirm_open:
		if event.keycode == KEY_ESCAPE:
			_close_encounter_confirmation()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and _organize:
		_close_storage_step()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and _resources_open:
		_close_resources()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and _fusion_open:
		_close_fusion()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and _formation_open:
		_close_unit_formation()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and (_editor or _facilities_open):
		_facilities_open = false
		_close_editor()
		get_viewport().set_input_as_handled()
		return
	if _editor or _organize or _facilities_open or _resources_open or game.completed or not game.story_notice.is_empty() or game.combat != null or not game.loot.is_empty() or not game.summary.is_empty() or not game.return_alert.is_empty() or not game.recruitment_notice.is_empty():
		return
	if DIRECTIONS.has(event.keycode):
		_tile(game.position + DIRECTIONS[event.keycode])
	elif event.keycode == KEY_E:
		_interact()
	elif event.keycode == KEY_I:
		_open_editor()
	else:
		return
	get_viewport().set_input_as_handled()

func _controller_event(event: InputEvent) -> void:
	var action: Variant = _controller.decode(event)
	get_viewport().set_input_as_handled()
	if action == null or _node_arrival_holds_notice or is_instance_valid(_battle_entry_cover) \
			or is_instance_valid(_story_cover) or _story_fading_out:
		return
	_controller_active = true
	_show_controller_budget()
	var scope := _controller_scope()
	if action is Vector2i:
		var direction: Vector2i = action
		if _controller_boundary >= 0:
			if direction.x != 0 and game.can_edit("allocation") and _controller_preview.is_valid():
				var index := _controller_boundary
				Capacity.move_boundary(_draft_budget,game.budget_minimum(),index,Capacity.boundary_offset(_draft_budget,index)+direction.x)
				_controller_preview.call()
		elif scope != null:
			_controller_move(scope,direction)
		elif game != null and not game.completed:
			_tile(game.position+direction)
		return
	var command: StringName = action
	if _controller_boundary >= 0:
		if command in [&"cancel",&"confirm"]:
			_finish_controller_boundary(command == &"confirm")
	elif command == &"cancel":
		_controller_back()
	elif scope == null:
		if game == null or game.completed:
			return
		if command == &"confirm":
			_interact()
		elif is_instance_valid(_map_grid) and command in [&"zoom_out",&"zoom_in"]:
			_zoom_map_input(MAP_ZOOM_STEP if command == &"zoom_in" else 1.0/MAP_ZOOM_STEP)
	elif command == &"confirm":
		if game != null and game.combat != null and not game.combat.result.is_empty() and not is_instance_valid(_coach_overlay):
			_step_battle()
		else:
			_controller_confirm(scope)

func _controller_scope() -> Control:
	if not is_instance_valid(_screen):
		return null
	var layer := _screen.get_child(-1) as Control
	if is_instance_valid(_coach_overlay):
		return _coach_overlay
	if _entry_open or _prologue_open or game == null:
		return _screen
	if layer == _node_arrival and not _node_arrival_holds_notice:
		layer = _screen.get_child(-2) as Control
	return layer if layer != null and (layer.name != &"FieldPage" or _controller_menu) else null

func _controller_back() -> void:
	if not is_instance_valid(_screen):
		return
	var layer := _screen.get_child(-1) as Control
	if layer == _node_arrival and not _node_arrival_holds_notice:
		layer = _screen.get_child(-2) as Control
	if is_instance_valid(_coach_overlay):
		_finish_coach()
		return
	if layer == null:
		return
	if layer.has_meta(DialogBackdrop.DISMISS):
		var dismiss: Callable = layer.get_meta(DialogBackdrop.DISMISS)
		dismiss.call()
	elif layer.name == &"FieldPage" and game != null:
		_controller_menu = not _controller_menu
		if _controller_menu:
			var first := layer.find_child("Resources",true,false) as BaseButton
			if first != null and not first.disabled:
				_controller_focus(first)
			else:
				var next := _controller_default(layer)
				if next != null:
					_controller_focus(next)
		else:
			var active := get_viewport().gui_get_focus_owner()
			if active != null:
				active.release_focus()

func _controller_choices(scope: Control) -> Array[BaseButton]:
	var result: Array[BaseButton] = []
	for node in scope.find_children("*","BaseButton",true,false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and button.can_process() and not button.disabled and button.focus_mode != Control.FOCUS_NONE:
			result.append(button)
	return result

func _controller_default(scope: Control) -> BaseButton:
	var choices := _controller_choices(scope)
	var focus := get_viewport().gui_get_focus_owner() as BaseButton
	if focus in choices:
		return focus
	for id in [&"StartNewGame",&"PadBudgetBoundary0",&"Resources",&"BattleSpeed"]:
		for choice in choices:
			if choice.name == id:
				return choice
	return choices[0] if not choices.is_empty() else null

func _controller_focus(button: BaseButton) -> void:
	if button is CheckButton and not button.has_meta(&"pad_focus_style"):
		var former := button.get_theme_stylebox("focus")
		button.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,ACCENT,4,2))
		button.set_meta(&"pad_focus_style",true)
		button.focus_exited.connect(func():
			button.add_theme_stylebox_override("focus",former)
			button.remove_meta(&"pad_focus_style"),CONNECT_ONE_SHOT)
	button.grab_focus()
	if button.has_meta(SILENT_TOOL_FOCUS):
		button.remove_meta(SILENT_TOOL_FOCUS)
		var hint := button.get_node_or_null("FocusHint") as Control
		if hint != null:
			hint.show()
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible.call_deferred(button)
		parent = parent.get_parent()

func _controller_move(scope: Control, direction: Vector2i) -> void:
	var current := _controller_default(scope)
	if current == null:
		return
	if not current.has_focus():
		_controller_focus(current)
		return
	if current.has_meta(&"pad_boundary") and direction.y > 0:
		var apply := scope.find_child("ApplyBudget",true,false) as Button
		_controller_focus(apply if not apply.disabled else scope.find_child("CloseResources",true,false) as Button)
		return
	if current.name in [&"ApplyBudget",&"CloseResources"] and direction.y < 0:
		var boundary := scope.find_child("PadBudgetBoundary%d" % _controller_last_boundary,true,false) as Button
		if boundary != null and boundary.is_visible_in_tree():
			_controller_focus(boundary)
			return
	var origin := current.get_global_rect().get_center()
	var heading := Vector2(direction)
	var best: BaseButton
	var best_score := INF
	for candidate in _controller_choices(scope):
		if candidate == current:
			continue
		var offset := candidate.get_global_rect().get_center()-origin
		var along := offset.dot(heading)
		if along < 1.0:
			continue
		var score := along + absf(offset.cross(heading))*2.5
		if score < best_score:
			best = candidate
			best_score = score
	if best != null:
		_controller_focus(best)

func _controller_confirm(scope: Control) -> void:
	var current := _controller_default(scope)
	if current == null:
		return
	_controller_focus(current)
	if current is OptionButton:
		# 通常の候補一覧を使い、Webのポップアップに入力を奪われないようにする。
		var option := current as OptionButton
		var keys: Array[String] = []
		var names: Array[String] = []
		var unavailable: Array[String] = []
		for index in option.item_count:
			keys.append(str(index))
			names.append(option.get_item_text(index))
			if option.is_item_disabled(index):
				unavailable.append(str(index))
		_open_protocol_picker(_settings_text("言語","Language"),keys,names,str(option.selected),func(key):
			option.select(int(key))
			option.item_selected.emit(int(key)),option,unavailable)
		return
	if current.toggle_mode:
		current.button_pressed = not current.button_pressed
	current.pressed.emit()

func _restore_controller_focus(remembered: StringName, frame: Control) -> void:
	if not is_instance_valid(frame) or frame != _screen or not _controller_active:
		return
	var scope := _controller_scope()
	if scope == null:
		return
	for choice in _controller_choices(scope):
		if choice.name == remembered:
			_controller_focus(choice)
			return
	var next := _controller_default(scope)
	if next != null:
		_controller_focus(next)

func _show_controller_budget() -> void:
	if not is_instance_valid(_screen):
		return
	var row := _screen.find_child("PadBudgetControls",true,false) as Control
	if row != null:
		row.visible = _controller_active

func _begin_controller_boundary(index: int) -> void:
	if not game.can_edit("allocation"):
		return
	_controller_boundary = index
	_controller_last_boundary = index
	_controller_budget_before = _draft_budget.duplicate()
	_refresh_controller_budget_hint()

func _finish_controller_boundary(keep: bool) -> void:
	if _controller_boundary < 0:
		return
	if not keep:
		_draft_budget = _controller_budget_before
		if _controller_preview.is_valid():
			_controller_preview.call()
	_controller_boundary = -1
	_controller_budget_before = {}
	_refresh_controller_budget_hint()

func _refresh_controller_budget_hint() -> void:
	var hint := _screen.find_child("PadBudgetHint",true,false) as Label
	if hint != null:
		hint.text = _settings_text("← → 調整   × 決定   ○ 取消","← → Adjust   × Confirm   ○ Undo") if _controller_boundary >= 0 else _settings_text("境界を選んで ×","Select a boundary · ×")


func _start(restored: Session = null) -> void:
	_opening_signal_armed = restored == null and _campaign_enabled and not _coach_seen.has("capacity")
	_signal_route.clear()
	_signal_echo_pending = false
	_signal_echo_routes.clear()
	_clear_node_arrival()
	_node_arrival_coach_pending = false
	_clear_battle_entry()
	_entry_open = false
	_settings_open = false
	_settings_result = ""
	_save_prompt = ""
	_map_zoom = 1.0
	_map_compact_pause_until = 0
	_map_camera_owner = Vector2i(-999,-999)
	_prologue_open = false
	var loaded := Tuning.read_campaign() if _campaign_enabled else Tuning.read()
	_startup_error = loaded.get("error", "")
	_editor = false
	_fusion_open = false
	_fusion_highlight.clear()
	_formation_open = false
	_formation_draft.clear()
	_formation_selected = ""
	_facilities_open = false
	_encounter_confirm_open = false
	_archive_restore_open = false
	_seen_compute_intake_cycle = 0 if restored == null else restored.cycles
	_seen_compute_shortfall_cycle = -1
	_developer_open = false
	_collection_open = ""
	_block_intro.clear()
	_roster_scroll = 0
	_resources_open = false
	_joined_member_after_return = ""
	_organize = false
	_discard_ids.clear()
	_loot_selection.clear()
	_paused = false
	_fast = false
	_member = "sift"
	_tab = "parts"
	_editor_return.clear()
	_draft_budget.clear()
	_drag_budget.clear()
	_editor_scroll = 0
	_parts_family = ""
	_parts_family_memory.clear()
	_reserve_family = ""
	_reserve_family_memory.clear()
	if _startup_error.is_empty():
		var config: Dictionary = loaded.data
		var chosen_seed := int(config.seed)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--seed=") and arg.trim_prefix("--seed=").is_valid_int():
				chosen_seed = arg.trim_prefix("--seed=").to_int()
		game = restored if restored != null else Session.new(config,chosen_seed)
		_save_signature = SaveSlot.signature(game)
		if game.data.has("campaign"):
			_metrics.start(game.campaign_stage,_metrics_enabled)
	else:
		game = null
		_save_signature = ""
	_render()


func _act(action: Callable) -> void:
	var was_in_battle := game != null and game.combat != null
	action.call()
	_render_after_field_action(was_in_battle)

func _render_after_field_action(was_in_battle: bool) -> void:
	if was_in_battle or game == null or game.combat == null:
		_render()
		return
	_cancel_developer_hold()
	_clock = 0.0
	_battle_entry_elapsed = 0.0
	_battle_entry_shown = false
	_battle_entry_cover = ColorRect.new()
	_battle_entry_cover.name = "BattleEntryFade"
	_battle_entry_cover.color = Color(0.005,0.009,0.013,0.0)
	_battle_entry_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_battle_entry_cover)
	_battle_entry_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _advance_battle_entry(delta: float) -> void:
	_battle_entry_elapsed += delta
	var t := _battle_entry_elapsed
	var opacity := smoothstep(0.0,BATTLE_ENTRY_DARK_AT,t)*(1.0-smoothstep(BATTLE_ENTRY_REVEAL_AT,BATTLE_ENTRY_SECONDS,t))
	_battle_entry_cover.color.a = opacity
	if not _battle_entry_shown and t >= BATTLE_ENTRY_DARK_AT:
		_battle_entry_shown = true
		_render()
	if t >= BATTLE_ENTRY_SECONDS:
		_clear_battle_entry()

func _clear_battle_entry() -> void:
	if is_instance_valid(_battle_entry_cover):
		remove_child(_battle_entry_cover)
		_battle_entry_cover.queue_free()
	_battle_entry_cover = null

func _tile(point: Vector2i) -> void:
	if _node_arrival_holds_notice:
		return
	if game.map_visible(point) and game.tile_at(point) in ["X","D"] and not game.opened.has(point):
		_act(game.clear_tile.bind(point))
	elif point == game.position:
		_interact()
	elif abs(point.x-game.position.x)+abs(point.y-game.position.y) > 1 and game.developer.warp:
		_warp_to(point)
	else:
		var was_in_battle := game.combat != null
		var fresh_node := not game.facility_offer(point).is_empty()
		var moved := game.move(point - game.position)
		var arrived := moved and game.position == point
		var acquired := moved and fresh_node and game.owned_facilities.has(point)
		if acquired and _coach_enabled and not _coach_seen.has("node_arrival"):
			_node_arrival_coach_pending = true
		if arrived and _can_confirm_encounter():
			_encounter_confirm_open = true
		if arrived:
			_clear_node_arrival()
			if acquired:
				_begin_node_arrival(point)
		_render_after_field_action(was_in_battle)

func _begin_node_arrival(point: Vector2i) -> void:
	if not is_instance_valid(_map_area):
		return
	var explored: Array[Vector2i] = []
	var bounds := _map_bounds()
	for y in range(-8,9):
		for x in range(-8,9):
			var offset := Vector2i(x,y)
			if bounds.has_point(point+offset) and game.map_visible(point+offset):
				explored.append(offset)
	var geometry := func() -> Vector3:
		var edge := _map_edge*_map_grid.scale.x
		var cell := _map_local(Vector2(point),float(_map_edge+TILE_GAP)*_map_grid.scale.x)
		var center := _map_area.global_position - _screen.global_position + cell
		return Vector3(center.x,center.y,edge)
	var map_frame := func() -> Rect2:
		return Rect2(_map_area.global_position - _screen.global_position,_map_area.size)
	_node_arrival = NodeArrivalSonar.new(geometry,map_frame,explored,float(TILE_GAP)/_map_edge)
	_node_arrival.name = "NodeArrivalSonar"
	_node_arrival.finished.connect(_finish_node_arrival,CONNECT_ONE_SHOT)
	_node_arrival_holds_notice = _node_arrival_coach_pending or not game.recruitment_notice.is_empty() or not game.return_alert.is_empty()

func _finish_node_arrival() -> void:
	var show_notice := _node_arrival_holds_notice
	_clear_node_arrival()
	if show_notice:
		_render()

func _clear_node_arrival() -> void:
	if is_instance_valid(_node_arrival):
		if _node_arrival.get_parent() != null:
			_node_arrival.get_parent().remove_child(_node_arrival)
		_node_arrival.queue_free()
	_node_arrival = null
	_node_arrival_holds_notice = false


func _can_open_editor() -> bool:
	return _block_intro.is_empty() and not (_editor or _organize or _facilities_open or _resources_open or _encounter_confirm_open or _archive_restore_open or _developer_open or not _collection_open.is_empty()) and game.can_edit("line")

func _open_editor(shortcut := "") -> void:
	if not _can_open_editor():
		return
	if not shortcut.is_empty():
		if not game.active.has(shortcut):
			return
		_editor_return = {"member":_member,"tab":_tab,"source":shortcut}
		_member = shortcut
		_tab = "lines"
	elif not game.recruited.has(_member):
		_member = game.active[0]
	_editor = true
	_editor_scroll = 0
	_render()
	if not shortcut.is_empty() and not is_instance_valid(_coach_overlay):
		_screen.find_child("LinesTab",true,false).grab_focus()

func _close_editor() -> void:
	_editor = false
	var source: String = _editor_return.get("source","")
	if not source.is_empty():
		_member = _editor_return.get("member",_member)
		_tab = _editor_return.tab
		_editor_return.clear()
	_render()
	if not source.is_empty():
		var entry := _screen.find_child("FieldUnit_" + source,true,false) as Button
		if entry == null:
			_restore_field_tool_focus("Loadout")
		elif not entry.disabled:
			entry.grab_focus()

var _battle_attack_effects := {}
var _enemy_dissolves := {}
var _enemy_dissolve_battle: Combat
var _battle_entry_cover: ColorRect
var _battle_entry_elapsed := 0.0
var _battle_entry_shown := false
var _battle_result_pointer := BATTLE_RESULT_NO_POINTER
var _battle_result_press_at := Vector2.ZERO
var _battle_result_emulated_left := false

func _handle_battle_result_tap(event: InputEvent) -> bool:
	var waiting := game != null and game.combat != null and not game.combat.result.is_empty() \
		and not is_instance_valid(_coach_overlay)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			# タッチと同じ押下から結果側のボタンを誤って押さないようにする。
			if event.pressed:
				_battle_result_emulated_left = waiting
				return waiting
			var handled := _battle_result_emulated_left
			_battle_result_emulated_left = false
			return handled
		if waiting:
			return _battle_result_tap_edge(-1,event.position,event.pressed,false)
	if not waiting:
		return false
	if event is InputEventScreenTouch:
		return _battle_result_tap_edge(event.index,event.position,event.pressed,event.canceled)
	if (event is InputEventScreenDrag and _battle_result_pointer == event.index) \
			or (event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _battle_result_pointer == -1):
		if event.position.distance_to(_battle_result_press_at) > MAP_TAP_SLOP:
			_battle_result_pointer = BATTLE_RESULT_NO_POINTER
	return false

func _battle_result_tap_edge(pointer: int, position: Vector2, pressed: bool, canceled: bool) -> bool:
	if pressed and not canceled:
		var solo := _active_touches.size() == (0 if pointer < 0 else 1)
		_battle_result_pointer = pointer if solo and _battle_result_pointer == BATTLE_RESULT_NO_POINTER else BATTLE_RESULT_NO_POINTER
		_battle_result_press_at = position
		return false
	if _battle_result_pointer != pointer:
		return false
	_battle_result_pointer = BATTLE_RESULT_NO_POINTER
	if canceled or not _active_touches.is_empty() or position.distance_to(_battle_result_press_at) > MAP_TAP_SLOP:
		return false
	_list_touch_scroll.cancel()
	_step_battle()
	return true

func _step_battle() -> void:
	_clock = 0.0
	var battle := game.combat
	var before := battle.history.size() if battle != null else 0
	var living_enemy_rows: Array[int] = []
	if battle != null and not _fast:
		for enemy: Dictionary in battle.enemies:
			if int(enemy.hp) > 0:
				living_enemy_rows.append(int(enemy.row))
	var settle := _paused or (battle != null and not battle.result.is_empty())
	game.step_battle(settle)
	if battle != null and game.combat == battle:
		_queue_battle_attack_effects(battle.history.slice(before))
		_record_enemy_dissolves(battle,living_enemy_rows)
	else:
		_battle_attack_effects.clear()
	_render()

func _record_enemy_dissolves(battle: Combat, living_rows: Array[int]) -> void:
	if _enemy_dissolve_battle != battle:
		_enemy_dissolves.clear()
		_enemy_dissolve_battle = battle
	var now := Time.get_ticks_msec()
	for enemy: Dictionary in battle.enemies:
		if int(enemy.hp) <= 0 and int(enemy.row) in living_rows:
			_enemy_dissolves[int(enemy.row)] = now

func _queue_battle_attack_effects(events: Array) -> void:
	_battle_attack_effects.clear()
	if _fast:
		return
	for event: Dictionary in events:
		if event.get("kind","") != "attack" or event.get("failed",false):
			continue
		var attribute: String = event.get("attack_attribute","")
		for hit: Dictionary in event.get("attack_impacts",[]):
			if hit.armored or Modules.ATTRIBUTES.has(attribute):
				_battle_attack_effects["%s_%d" % [hit.team,hit.row]] = [attribute,hit.armored]

func _render() -> void:
	var former := get_viewport().gui_get_focus_owner() if _controller_active else null
	var remembered: StringName = former.name if former != null else &""
	_controller_preview = Callable()
	_render_screen()
	if _controller_active:
		_restore_controller_focus.call_deferred(remembered,_screen)
	if _story_handoff:
		_reveal_story_screen()

func _render_screen() -> void:
	_battle_result_pointer = BATTLE_RESULT_NO_POINTER
	if _story_transition != null and _story_transition.is_valid():
		_story_transition.kill()
	_story_transition = null
	if not _story_handoff:
		_clear_story_cover()
	_story_shade = null
	_story_fading_out = false
	if game == null or game.combat != _enemy_dissolve_battle or _fast:
		_enemy_dissolves.clear()
		_enemy_dissolve_battle = null
	_cancel_developer_hold()
	_capacity_gauge = null
	if game != null and game.data.has("campaign"):
		_metrics.observe(game.campaign_stage,game.completed and not game.ending.is_empty(),_metrics_enabled,game._metrics_assisted)
	_close_protocol_picker(false)
	_save_battle_log_position()
	if is_instance_valid(_node_arrival) and _node_arrival.get_parent() != null:
		_node_arrival.get_parent().remove_child(_node_arrival)
	_map_area = null
	_signal_overlay = null
	_map_grid = null
	_map_compact = null
	_map_cursor = null
	_inheritance_marker = null
	_map_recenter = null
	_map_mouse_down = false
	_map_origin = Vector2i.ZERO
	_map_rows = 0
	_map_touches.clear()
	_coach_overlay = null
	_part_node_guide = null
	_coach_modes.clear()
	if is_instance_valid(_screen):
		remove_child(_screen)
		_screen.queue_free()
	_screen = Control.new()
	add_child(_screen)
	move_child(_screen,0)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = PROLOGUE_BACKDROP if _prologue_open else INK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _entry_open:
		_show_entry()
		return
	if _prologue_open:
		_show_prologue()
		return
	if game != null and _block_intro.is_empty() and _can_open_editor():
		_block_intro = game.take_block_intro()
	var page := _inset(_screen,PAGE_MARGIN.x,PAGE_MARGIN.y)
	page.name = "FieldPage"
	if game != null and (game.combat != null or not game.summary.is_empty() or not game.loot.is_empty()
			or not game.return_alert.is_empty() or not game.recruitment_notice.is_empty() or not game.story_notice.is_empty()
			or _node_arrival_holds_notice or _compute_intake_pending() or _editor or _organize or _facilities_open or _resources_open or _encounter_confirm_open or _archive_restore_open or _developer_open or _settings_open or not _collection_open.is_empty() or not _block_intro.is_empty()):
		page.process_mode = Node.PROCESS_MODE_DISABLED
	var layout := _column(page, 13)
	if game == null:
		_label(layout, "SIFT", 46, TEXT)
		_label(layout, DemoLocale.text("調整ファイルを確認する"), 24, AMBER)
		_wrap(layout, _startup_error, 17, TEXT)
		_button(layout, DemoLocale.text("再読み込み"), _start, "Retry", ButtonRole.PRIMARY)
		return
	_field_header(layout)
	_field(layout)
	_exploration_actions(layout)
	if is_instance_valid(_node_arrival):
		_screen.add_child(_node_arrival)
		_node_arrival.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _node_arrival_holds_notice:
		return
	if _organize:
		_storage()
	elif game.combat != null:
		_battle()
	elif not game.summary.is_empty():
		var observations: Array = game.summary.get("protocol_analysis",[])
		var knockouts: Array = game.summary.get("protocol_special",[])
		var report_layer := _summary()
		if not observations.is_empty() or not knockouts.is_empty():
			_show_protocol_analysis(report_layer,observations,knockouts)
	elif not game.loot.is_empty():
		_pickup()
	elif not game.recruitment_notice.is_empty():
		_recruitment()
	elif not game.return_alert.is_empty():
		_forced_return()
	elif _compute_intake_pending():
		_show_compute_intake()
	elif not game.story_notice.is_empty():
		_campaign_notice()
	elif not _block_intro.is_empty():
		_show_block_intro()
	elif not _collection_open.is_empty():
		_collection_panel()
	elif _settings_open:
		if _save_prompt.is_empty():
			_settings_panel()
		else:
			_save_confirmation()
	elif _developer_open:
		_developer_panel()
	elif _archive_restore_open:
		_archive_restore()
	elif _encounter_confirm_open:
		_encounter_confirmation()
	elif _resources_open:
		_resource_panel()
	elif _facilities_open:
		_facility_panel()
	elif _fusion_open:
		_module_fusion()
	elif _formation_open:
		_unit_formation()
	elif _editor:
		_loadout()

	_show_coach()

func _compute_intake_pending() -> bool:
	return game != null and int(game.compute_intake.get("cycle",0)) > _seen_compute_intake_cycle

func _show_compute_intake() -> void:
	var result := game.compute_intake
	var body := _story_layer("ComputeIntakeStory",640.0)
	var title := _story_copy(body,DemoLocale.text("演算資源回収中…"),28,46,TEXT)
	title.name = "ComputeIntakeTitle"
	var pause := body.create_tween()
	# 回収中の文言は、完全に表示されてからも同じ時間だけ表示する。
	pause.tween_interval(STORY_FADE_IN_SECONDS+0.75)
	pause.tween_callback(func():
		title.hide()
		var shortage := maxi(0,int(result.goal)-int(result.invested))
		var heading: Control = _row(body,12) if shortage > 0 else body
		_story_copy(heading,DemoLocale.text("演算資源回収完了"),28,46,TEXT,shortage > 0).name = "ComputeIntakeComplete"
		var report := DemoLocale.text("取込 %d  /  目標 %d  /  次の目標 %d") % [result.invested,result.goal,game.compute_goal()]
		if shortage > 0:
			_story_copy(heading,DemoLocale.text("- 未達 -"),28,46,RED,true).name = "ComputeIntakeMissed"
			report = DemoLocale.text("取込 %d (不足 %d) / 目標 %d / 次の目標 %d") % [result.invested,shortage,result.goal,game.compute_goal()]
		var tint := AMBER if shortage > 0 and not result.get("waived",false) else Color("a6a6a6")
		_story_copy(body,report,19,32,tint,true).name = "ComputeIntakeReport"
		if shortage > 0 and not result.lost.is_empty():
			_show_compute_intake_lost_modules(body,result.lost)
		_story_continue(body,func():
			_seen_compute_intake_cycle = int(result.cycle)
			_render(),"CloseComputeIntake").grab_focus())

func _show_compute_intake_lost_modules(body: Control, lost: Array) -> void:
	var names := PackedStringArray()
	for name: String in lost:
		var display := DemoLocale.display(name).replace("[","[lb]")
		names.append("[color=#%s]%s[/color]" % [RED.to_html(false),display])
	var label := RichTextLabel.new()
	label.name = "ComputeIntakeLostModules"
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("normal_font",get_theme_default_font())
	label.add_theme_color_override("default_color",MUTED)
	label.text = DemoLocale.text("不足分は %s で代替") % "・".join(names)
	body.add_child(label)
	_fit_orientation_control(label,0,0,19,32)

func _story_layer(identifier: String, width: float, over_report := false) -> VBoxContainer:
	var shade := TextureRect.new()
	shade.name = identifier
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var core := Color(STORY_SHADE,0.90) if over_report else STORY_SHADE
	var edge := Color(STORY_SHADE,0.20 if over_report else STORY_EDGE_ALPHA)
	var band := Gradient.new()
	band.colors = PackedColorArray([edge,core,core,edge])
	band.offsets = PackedFloat32Array([0.0,0.25,0.75,1.0])
	var curtain := GradientTexture2D.new()
	curtain.width = 1
	curtain.height = 256
	curtain.fill_to = Vector2(0,1)
	curtain.gradient = band
	shade.texture = curtain
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := _column(center,18)
	var resize := func():
		var portrait := shade.size.x < shade.size.y
		body.custom_minimum_size.x = minf(1080.0 if portrait else width,maxf(0.0,shade.size.x-80.0))
	shade.resized.connect(resize)
	resize.call()
	# 実際の行数と余白に合わせ、ウィンドウ変更後も文章を濃い帯の中に収める。
	var fit_band := func():
		var height := shade.size.y
		if height <= 0.0:
			return
		var scale := 1.8 if shade.size.x < height else 1.0
		var top := clampf(body.position.y,0.0,height)
		var bottom := clampf(body.get_rect().end.y,top,height)
		var before := minf(46.0*scale,top*0.45)
		var after := minf(46.0*scale,(height-bottom)*0.45)
		var fade_top := minf(84.0*scale,(top-before)*0.75)
		var fade_bottom := minf(84.0*scale,(height-bottom-after)*0.75)
		band.offsets = PackedFloat32Array([
			(top-before-fade_top)/height,(top-before)/height,
			(bottom+after)/height,(bottom+after+fade_bottom)/height])
	body.item_rect_changed.connect(fit_band)
	shade.resized.connect(fit_band)
	fit_band.call()
	_story_shade = shade
	if not _story_handoff or over_report:
		shade.modulate.a = 0.0
		if not over_report:
			_story_transition = shade.create_tween()
			_fade_in_story_layer(shade)
	return body

func _fade_in_story_layer(shade: Control) -> void:
	_story_transition.tween_property(shade,"modulate:a",1.0,STORY_FADE_IN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _story_copy(parent: Control, value: String, desktop_size: int, portrait_size: int, color: Color, single_line := false) -> Label:
	var label := _label(parent,value,desktop_size,color) if single_line else _wrap(parent,value,desktop_size,color)
	var screen := _screen
	var resize := func():
		label.add_theme_font_size_override("font_size",portrait_size if screen.size.x < screen.size.y else desktop_size)
	screen.resized.connect(resize)
	resize.call()
	return label

func _fade_story_to_black(action: Callable) -> void:
	if is_instance_valid(_story_cover):
		return
	_story_cover = ColorRect.new()
	_story_cover.name = "StoryBlackout"
	_story_cover.color = Color(0,0,0,0)
	_story_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_story_cover)
	_story_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_transition = create_tween()
	_story_transition.tween_property(_story_cover,"color:a",1.0,STORY_FADE_OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_story_transition.tween_interval(STORY_BLACK_HOLD_SECONDS)
	_story_transition.tween_callback(func():
		_story_transition = null
		_story_handoff = true
		action.call())

func _reveal_story_screen() -> void:
	_story_handoff = false
	if is_instance_valid(_story_shade):
		_story_shade.modulate.a = 1.0
	_story_transition = create_tween()
	_story_transition.tween_property(_story_cover,"color:a",0.0,STORY_FADE_IN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_story_transition.tween_callback(func():
		_story_transition = null
		_clear_story_cover())

func _clear_story_cover() -> void:
	if is_instance_valid(_story_cover):
		remove_child(_story_cover)
		_story_cover.queue_free()
	_story_cover = null

func _close_story_after_fade(action: Callable) -> void:
	if _story_fading_out or not is_instance_valid(_story_shade):
		return
	if _prologue_open:
		_fade_story_to_black(action)
		return
	_story_fading_out = true
	if _story_transition != null and _story_transition.is_valid():
		_story_transition.kill()
	_story_transition = _story_shade.create_tween()
	_story_transition.tween_property(_story_shade,"modulate:a",0.0,STORY_FADE_OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_story_transition.tween_callback(func():
		_story_transition = null
		action.call())


func _story_continue(parent: Control, action: Callable, identifier: String) -> Button:
	var done := _guide_confirm(_dialog_actions(parent),_close_story_after_fade.bind(action),identifier)
	done.flat = true
	var screen := _screen
	var resize := func():
		var portrait := screen.size.x < screen.size.y
		done.custom_minimum_size = Vector2(160,104) if portrait else Vector2(88,40)
		done.add_theme_font_size_override("font_size",38 if portrait else 16)
	screen.resized.connect(resize)
	resize.call()
	return done

func _show_prologue() -> void:
	var card := _story_layer("Prologue",704.0)
	var title := _sift_logo(card,"PrologueTitle",PROLOGUE_LOGO_HEIGHT)
	var passages := _column(card,0)
	var labels: Array[Label] = []
	for i in range(PROLOGUE_PARAGRAPHS.size()):
		var label := _wrap(passages,"",20,TEXT)
		label.name = "PrologueParagraph%d" % i
		labels.append(label)
	var next := _story_continue(card,_start,"PrologueContinue")
	var screen := _screen
	var fit := func():
		var portrait := screen.size.x < screen.size.y
		card.add_theme_constant_override("separation",36 if portrait else 22)
		passages.add_theme_constant_override("separation",54 if portrait else 29)
		_fit_sift_logo(title,PORTRAIT_LOGO_HEIGHT if portrait else PROLOGUE_LOGO_HEIGHT)
		for i in range(labels.size()):
			labels[i].text = DemoLocale.text(PROLOGUE_PARAGRAPHS[i]).replace("|","\n" if portrait else (" " if DemoLocale.language() == "en" else ""))
			labels[i].add_theme_font_size_override("font_size",40 if portrait else 20)
			labels[i].add_theme_constant_override("line_spacing",10 if portrait else 7)
	screen.resized.connect(fit)
	fit.call()
	next.grab_focus()

func _node_transfer_guide() -> String:
	if not game.data.has("campaign"):
		return ""
	return "\n"+DemoLocale.text("接続済みノード間は「転送」で移動できる" if game.feature_unlocked("travel") \
		else "居住認証AI撃破後は接続済みノード間を「転送」できる")

func _show_coach() -> void:
	if _compute_intake_pending():
		return
	if _settings_open or not _collection_open.is_empty():
		return
	if not _coach_enabled or not _block_intro.is_empty():
		return
	var key := ""
	var message := ""
	var restore := ""
	var target_names: Array[String] = []
	if _screen.find_child("ResourceManager",true,false) != null:
		key = "resources"
		message = DemoLocale.text("総容量を3用途に配分する\n接続済みノードで中周の境界を動かす\n増えた容量はストレージに入る")
		target_names = ["BudgetRing"]
		restore = "CloseResources"
	elif _facilities_open:
		key = "nodes"
		message = DemoLocale.text("確保済みノードの現地でネットワーク容量を使い接続\nノード上で他のノードの接続を解除\n帰還先は現在地の接続済みノードに変更できる")+_node_transfer_guide()
		target_names = ["FacilityStatus_%d_%d" % [game.position.x,game.position.y]]
		restore = "CloseFacilities"
	elif _editor and not (_organize or _formation_open or _fusion_open):
		var joined: bool = _editor_return.get("entry","") == "recruit"
		if _tab == "parts" or (joined and not _coach_seen.has("loadout")):
			key = "loadout"
			var entry_hint := DemoLocale.text("左のスイッチをオンにすると新ユニットが稼働する") if joined else DemoLocale.text("左でユニットを選ぶ")
			message = entry_hint + DemoLocale.text("\n稼働の開始と配置変更は探索中いつでもできる\n待機への切替とギアなどの変更は接続済みノードだけ\nスキルモジュールは探索中でも接続・切断できる")
			target_names.append(("Active_" if joined else "RosterEntry_") + _member)
			restore = target_names[0] if joined else "PartsTab"
		else:
			key = "tactical"
			message = DemoLocale.text("分類と条件で対象を選び、行は上から順に判定\nトリガーは稼働中のみ設定でき、条件成立時に即発動\n設定は探索中いつでも変更できる\n行数や設定枠の変更は接続済みノードだけ")
			if game.protocols[_member].is_empty():
				target_names = ["AddLine"]
			else:
				target_names = ["TargetCategory_0","Target_0","Action_0"]
			restore = "LinesTab"
	elif game.combat != null:
		if game.data.has("campaign") and not _coach_seen.has("battle_allies"):
			key = "battle_allies"
			message = DemoLocale.text("HPが0になると戦闘不能\nアイコンで効果と状態異常を確認\n名前の下のヘイトは通常の単体攻撃で狙われる確率\n攻撃や回復などで割合が変わる")
			target_names = ["BattleAllies"]
		elif _coach_seen.has("battle"):
			key = "retreat"
			message = DemoLocale.text("不利なときは「逃走」を試せる")
			target_names = ["RetreatBattle"]
		else:
			key = "battle"
			message = DemoLocale.text("戦闘は事前に設定したプロトコルとトリガーに従って自動で進む\n探索中は編成管理からいつでも設定を変えられる")
			if not game.data.get("campaign",{}).get("field_protection",{}).is_empty():
				message += "\n" + DemoLocale.text("装甲は有利属性の攻撃か感電・遅延で崩せる")
			target_names = ["BattleFormation"]
		restore = "PauseBattle"
	elif not (_editor or _organize or _resources_open or _facilities_open or _encounter_confirm_open or _archive_restore_open or _developer_open or game.completed
			or not game.summary.is_empty() or not game.loot.is_empty() or not game.recruitment_notice.is_empty() or not game.return_alert.is_empty() or not game.story_notice.is_empty()):
		if _node_arrival_coach_pending and game.owned_facilities.has(game.position):
			key = "node_arrival"
			message = DemoLocale.text("確保したノードでは、左のネットワークから接続できる\n接続済みの現地ノードを帰還先に設定できる")
			target_names = ["Facilities"]
			restore = "Facilities"
		elif not _coach_seen.has("map"):
			key = "map"
			message = DemoLocale.text("明るい枠で示された隣のマスに進む\n信号の発信源を見つけることが目標")
			var current := game.position
			target_names = ["Tile_%d_%d" % [current.x,current.y]]
			for direction: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
				var adjacent := current+direction
				if game.tile_at(adjacent) in [".","R","C","F"]:
					target_names.append("Tile_%d_%d" % [adjacent.x,adjacent.y])
					break
		elif not _coach_seen.has("compute"):
			key = "compute"
			message = DemoLocale.text("演算資源は敵対勢力やアーカイブから取得可能\nノード維持のため、指定周期内に一定数の確保が必要\n確保できない場合は予備品を失うことになる")
			target_names = ["ComputeReadings"]
		elif game.cycles != _seen_compute_shortfall_cycle and game.compute_cycles_left() == 1 and game.compute_held < game.compute_goal():
			key = "compute_shortfall"
			message = DemoLocale.text("演算資源の取込まで残り1周期\n未達で帰還すると、不足量に応じて予備モジュールを失うことがある\n使用中のモジュールは失わない")
			target_names = ["ComputeReadings"]
		else:
			key = "capacity"
			message = DemoLocale.text("総容量のグラフで配分と使用量を確認できる")
			target_names = ["CapacityGauge","CapacityLegend"]
	if key.is_empty() or _coach_seen.has(key):
		return
	var targets: Array[Control] = []
	for identifier in target_names:
		var target := _screen.find_child(identifier,true,false) as Control
		if target != null:
			targets.append(target)
	if targets.is_empty():
		return
	if key == "compute_shortfall":
		_seen_compute_shortfall_cycle = game.cycles
	else:
		_coach_seen[key] = true
	if key == "node_arrival":
		_node_arrival_coach_pending = false
	# 穴を含めて背後の操作を止め、デフォルトのTab移動も案内内に留める。
	for child in _screen.get_children():
		_coach_modes[child] = child.process_mode
		child.process_mode = Node.PROCESS_MODE_DISABLED
	var card_width := CoachOverlay.CARD_WIDTH if key in ["map","retreat"] else 560.0
	# 地図はレイアウト確定や画面サイズの変更で同じ座標のノードを再生成する。
	var resolve_targets := _current_map_coach_targets.bind(target_names) if key == "map" else Callable()
	var overlay := CoachOverlay.new(targets,DIALOG_EDGE,card_width,resolve_targets)
	_coach_overlay = overlay
	overlay.set_meta("screen",key)
	overlay.set_meta("restore",restore)
	_screen.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := _card(overlay,DIALOG_FILL,DIALOG_EDGE,16)
	card.get_parent().name = "CoachCard"
	_wrap(card,message,17,TEXT).name = "CoachText"
	var action_parent: Control = card
	if key == "capacity":
		_show_budget_guide(card)
		var footer := MarginContainer.new()
		footer.add_theme_constant_override("margin_top",16)
		card.add_child(footer)
		action_parent = footer
	var actions := _row(action_parent,10)
	actions.alignment = BoxContainer.ALIGNMENT_END
	var done := _guide_confirm(actions,_finish_coach,"CoachDone")
	done.custom_minimum_size.x = 76
	done.focus_next = NodePath(".")
	done.focus_previous = NodePath(".")
	overlay.attach_card(card.get_parent())
	overlay.set_meta(DialogBackdrop.PANEL,card.get_parent())
	overlay.set_meta(DialogBackdrop.DISMISS,_finish_coach)
	done.grab_focus()

func _current_map_coach_targets(identifiers: Array[String]) -> Array[Control]:
	var targets: Array[Control] = []
	if not is_instance_valid(_map_grid):
		return targets
	for identifier in identifiers:
		var cell := _map_grid.get_node_or_null(NodePath(identifier)) as Control
		if cell != null:
			targets.append(cell)
	return targets

func _finish_coach() -> void:
	if not is_instance_valid(_coach_overlay):
		return
	var key: String = _coach_overlay.get_meta("screen","")
	var restore: String = _coach_overlay.get_meta("restore","")
	_screen.remove_child(_coach_overlay)
	_coach_overlay.queue_free()
	_coach_overlay = null
	for child: Node in _coach_modes:
		child.process_mode = _coach_modes[child]
	_coach_modes.clear()
	if key == "capacity" and _opening_signal_armed:
		_opening_signal_armed = false
		game.queue_signal_reception()
	if key in ["map","compute","compute_shortfall","battle_allies","battle"]:
		_show_coach()
		return
	if key == "loadout" and _tab == "lines" and _editor_return.get("entry","") == "recruit":
		_show_coach()
		if is_instance_valid(_coach_overlay):
			return
	if not restore.is_empty():
		var button := _screen.find_child(restore,true,false) as Button
		if button != null and not button.disabled:
			if button.has_node("FocusHint"):
				_restore_field_tool_focus(restore)
			else:
				button.grab_focus()

func _freight_advice(cost: int) -> String:
	var destination: Vector2i = game.data.campaign.freight_passage.destination
	return DemoLocale.text("%sまで片道目安 %d EN") % [game.base_name(destination),cost]

func _field(parent: Control) -> void:
	var field := _row(parent,10)
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field_tools(field)
	var map := _card(field,MAP_BACKDROP,EDGE,10)
	var map_panel := map.get_parent() as PanelContainer
	map_panel.name = "MapPanel"
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var ribbon := _card(field,PANEL,EDGE,10)
	var resources := ribbon.get_parent() as PanelContainer
	resources.name = "ResourcePanel"
	var resource_style := resources.get_theme_stylebox("panel") as StyleBoxFlat
	resource_style.set_border_width_all(0)
	resource_style.draw_center = false
	_resource_readings(ribbon)
	_map(map,resources)
	var reflow := _fit_resource_width.bind(resources)
	_screen.resized.connect(reflow)
	reflow.call()

func _fit_resource_width(resources: PanelContainer) -> void:
	resources.custom_minimum_size.x = _field_sidebar_width()

func _field_sidebar_width() -> float:
	var extra := maxf(0.0,_screen.size.x-1200.0)
	return minf(FIELD_SIDEBAR_MAX_WIDTH,FIELD_SIDEBAR_WIDTH+extra*0.15)

func _sift_logo(parent: Control, id: String, height: float) -> TextureRect:
	var logo := TextureRect.new()
	logo.name = id
	# DPITextureの描画済みの縁を、縮小補間で二重にぼかさない。
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.accessibility_name = "SIFT"
	_fit_sift_logo(logo,height)
	parent.add_child(logo)
	return logo

func _fit_sift_logo(logo: TextureRect, height: float) -> void:
	# 元のSVGを表示用の論理サイズに合わせ、描画密度はビューポートに任せる。
	if not _logo_textures.has(height):
		var sized := SIFT_LOGO.duplicate() as DPITexture
		sized.base_scale = height/SIFT_LOGO.get_height()
		_logo_textures[height] = sized
	logo.texture = _logo_textures[height]
	logo.custom_minimum_size = Vector2(ceilf(height*SIFT_LOGO.get_width()/SIFT_LOGO.get_height()),height)

func _field_header(parent: Control) -> void:
	var header := _row(parent,21)
	header.name = "FieldHeader"
	_sift_logo(header,"FieldTitle",FIELD_LOGO_HEIGHT)
	var cluster_roster := _row(header,9)
	cluster_roster.name = "ClusterRosterHeader"
	var cluster := _button(cluster_roster,"Cluster %d" % (game.cluster_index()+1),Callable(),"ChooseCluster")
	cluster.icon = cluster.get_theme_icon("arrow","OptionButton")
	cluster.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cluster.add_theme_constant_override("icon_max_width",11)
	cluster.custom_minimum_size.y = 36
	cluster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cluster.disabled = not game.can_switch_cluster()
	_style_cluster_header_button(cluster)
	cluster.pressed.connect(_open_cluster_picker.bind(cluster))
	var roster := _row(cluster_roster,8)
	roster.name = "FieldRoster"
	var frame := _style(INK,ACCENT,6,0,8)
	frame.draw_center = false
	frame.content_margin_left = 36
	frame.content_margin_top = 4
	frame.content_margin_bottom = 4
	var highlight := frame.duplicate() as StyleBoxFlat
	highlight.set_border_width_all(1)
	for key: String in game.active:
		var unit_name := DemoLocale.text(game.data.characters[key].name)
		var button := _button(roster,unit_name,_open_editor.bind(key),"FieldUnit_" + key)
		_tint_unit_button(button,key)
		button.disabled = not _can_open_editor()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.accessibility_name = DemoLocale.text("%sのタクティカルを開く") % unit_name
		button.add_theme_font_size_override("font_size",16)
		var font := _bold_font()
		button.add_theme_font_override("font",font)
		var width := font.get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		button.custom_minimum_size = Vector2(minf(ceilf(width)+44.0,180.0),32.0)
		for state in ["normal","disabled"]:
			button.add_theme_stylebox_override(state,frame)
		for state in ["hover","pressed","focus"]:
			button.add_theme_stylebox_override(state,highlight)
		var crest := _crest(button,key,Crest.Kind.UNIT,"FieldCrest_" + key,21)
		crest.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		crest.offset_left = 8
		crest.offset_right = 8 + crest.custom_minimum_size.x
		crest.offset_top = -crest.custom_minimum_size.y*0.5
		crest.offset_bottom = crest.custom_minimum_size.y*0.5

func _field_tools(parent: Control) -> void:
	var sidebar := _column(parent,8)
	var tools := _column(sidebar,8)
	tools.name = "FieldTools"
	tools.custom_minimum_size.x = FIELD_TOOLS_WIDTH
	var finished := DemoLocale.text("走破を完了しました") if game.completed else ""
	_field_tool(tools,"Resources",DemoLocale.text("リソース管理"),"cpu",_open_resources,finished)
	_field_tool(tools,"Loadout",DemoLocale.text("編成管理"),"settings-2",_open_editor,finished)
	var facility_lock := finished
	if facility_lock.is_empty() and not game.owned_facilities.has(game.position):
		facility_lock = DemoLocale.text("確保済みノードの現地で開けます")
	_field_tool(tools,"Facilities",DemoLocale.text("ノード管理"),"network",_open_facilities,facility_lock)
	var return_lock := finished
	if return_lock.is_empty() and not game.underway:
		return_lock = DemoLocale.text("探索に出発すると帰還できます")
	_field_tool(tools,"Return",DemoLocale.text("帰還"),"undo-2",func(): _act(game.return_to_base),return_lock)
	var divider_margin := MarginContainer.new()
	divider_margin.add_theme_constant_override("margin_top",COLLECTION_DIVIDER_MARGIN)
	divider_margin.add_theme_constant_override("margin_bottom",COLLECTION_DIVIDER_MARGIN)
	divider_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sidebar.add_child(divider_margin)
	var divider := ColorRect.new()
	divider.name = "CollectionDivider"
	divider.color = COLLECTION_DIVIDER
	divider.custom_minimum_size = Vector2(FIELD_TOOLS_WIDTH*0.7,1)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider_margin.add_child(divider)
	var collections := _column(sidebar,4)
	collections.name = "CollectionTools"
	for category: String in COLLECTION_TOOLS:
		var entry: Array = COLLECTION_TOOLS[category]
		var button := _field_tool(collections,"CollectionTool_" + category,entry[0] + "一覧",entry[1],_open_collection.bind(category),"")
		button.custom_minimum_size.y = 32
		button.add_theme_constant_override("icon_max_width",19)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(space)
	_field_tool(sidebar,"DemoManual",_settings_text("マニュアル","Manual"),"",_open_manual,"")
	_field_tool(sidebar,"DemoSettings",_settings_text("設定","Settings"),"settings-2",_open_settings,"")

func _style_cluster_header_button(button: Button) -> void:
	for state in ["normal","hover","pressed","disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.set_border_width_all(0)
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		style.draw_center = state in ["hover","pressed"]
		button.add_theme_stylebox_override(state,style)
	button.add_theme_stylebox_override("hover_pressed",button.get_theme_stylebox("pressed"))
	button.add_theme_stylebox_override("focus",_style(Color(ACCENT,0.15),Color.TRANSPARENT,5,0))

func _open_cluster_picker(opener: Button) -> void:
	if not game.can_switch_cluster():
		return
	_close_protocol_picker(false)
	var popup := Control.new()
	popup.name = "ClusterPicker"
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.add_child(popup)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_protocol_picker = popup
	_protocol_picker_opener = opener
	var options := _card(popup,DIALOG_FILL,DIALOG_EDGE,7)
	var box := options.get_parent() as PanelContainer
	box.custom_minimum_size.x = 192.0
	popup.set_meta(DialogBackdrop.PANEL,box)
	popup.set_meta(DialogBackdrop.DISMISS,_close_protocol_picker)
	var place := func():
		if is_instance_valid(box):
			var origin := opener.get_global_rect().position - popup.global_position
			box.position = Vector2(origin.x,origin.y+opener.size.y+5.0)
	opener.item_rect_changed.connect(place)
	popup.tree_exiting.connect(func():
		if is_instance_valid(opener) and opener.item_rect_changed.is_connected(place):
			opener.item_rect_changed.disconnect(place))
	place.call()
	for index in Session.CLUSTER_LIMIT:
		var label := "Cluster %d" % (index+1)
		if not game.cluster_saved(index):
			label += DemoLocale.text("（未登録）")
		var selected: bool = index == game.cluster_index()
		var option := _button(options,label,_select_cluster.bind(index),"PickerChoice_%d" % index,
			ButtonRole.SELECTED if selected else ButtonRole.STANDARD)
		option.alignment = HORIZONTAL_ALIGNMENT_LEFT
		option.custom_minimum_size.y = 53 if _screen.size.x < _screen.size.y else 38
		if selected:
			option.grab_focus()

func _select_cluster(index: int) -> void:
	_close_protocol_picker(false)
	var changed: bool = game.switch_cluster(index)
	_render()
	if not changed:
		var button := _screen.find_child("ChooseCluster",true,false) as Button
		button.tooltip_text = game.notice

func _field_tool(parent: Control, key: String, title: String, icon: String, action: Callable, disabled_reason: String) -> Button:
	var button := _button(parent,"",Callable(),key)
	button.custom_minimum_size.y = 40
	var tooltip := DemoLocale.display(title if disabled_reason.is_empty() else title + "\n" + disabled_reason)
	button.tooltip_text = tooltip
	button.accessibility_name = DemoLocale.display(title)
	button.disabled = not disabled_reason.is_empty()
	match key:
		"DemoSettings": button.icon = SETTINGS_ICON
		"DemoManual": button.icon = MANUAL_ICON
		_: button.icon = Lucide.texture(icon)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width",22)
	button.add_theme_color_override("icon_normal_color",MUTED)
	button.add_theme_color_override("icon_hover_color",ACCENT)
	button.add_theme_color_override("icon_focus_color",ACCENT)
	button.add_theme_color_override("icon_disabled_color",FAINT.darkened(0.38))

	var hint := PanelContainer.new()
	hint.name = "FocusHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.position = Vector2(FIELD_TOOLS_WIDTH + 6.0,4.0)
	hint.z_index = 1
	hint.add_theme_stylebox_override("panel",_style(LIFT,EDGE,5,1,6))
	button.add_child(hint)
	_label(hint,title,14,TEXT).mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	button.focus_entered.connect(func(): hint.visible = not button.is_hovered() and not button.has_meta(SILENT_TOOL_FOCUS))
	button.focus_exited.connect(func():
		hint.hide()
		button.remove_meta(SILENT_TOOL_FOCUS))
	button.mouse_entered.connect(hint.hide)
	button.mouse_exited.connect(func(): hint.visible = button.has_focus() and not button.has_meta(SILENT_TOOL_FOCUS))
	button.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
			button.tooltip_text = tooltip)
	button.pressed.connect(func():
		_silence_field_tool(button)
		action.call())
	return button

func _silence_field_tool(button: Button) -> void:
	button.set_meta(SILENT_TOOL_FOCUS,true)
	button.tooltip_text = ""
	var hint := button.get_node_or_null("FocusHint") as Control
	if hint != null:
		hint.hide()

func _restore_field_tool_focus(key: String) -> void:
	if is_instance_valid(_coach_overlay) or not _block_intro.is_empty():
		return
	var entry := _screen.find_child(key,true,false) as Button
	if entry != null and not entry.disabled and entry.can_process():
		# 復帰時にキーボードの操作位置だけを戻し、説明は選び直すまで出さない。
		_silence_field_tool(entry)
		entry.grab_focus()


func _open_manual() -> void:
	_manual_opener.call()

func _launch_manual() -> void:
	if OS.has_feature("web"):
		# Keep the current expedition open. Mobile browsers can present the popup as a tab.
		JavaScriptBridge.eval("window.open(new URL('./manual/?from=game', window.location.href).href, '_blank', 'popup=yes,width=1024,height=820,noopener,noreferrer')",true)
	elif DisplayServer.get_name() != "headless":
		OS.shell_open(MANUAL_URL)


func _open_collection(category: String) -> void:
	_collection_open = category
	_render()

func _close_collection() -> void:
	var category := _collection_open
	_collection_open = ""
	_render()
	_restore_field_tool_focus("CollectionTool_" + category)

func _collection_panel() -> void:
	var preview: bool = game.developer.show_collections
	var actual := game.collection_entries(_collection_open)
	var rows := game.collection_entries(_collection_open,true) if preview else actual
	if _collection_open == "protocols" and not preview:
		rows = actual.filter(func(row): return row.collected)
	var panel := _overlay(890,600,false,_close_collection)
	panel.get_parent().name = "CollectionPanel"
	var heading := _row(panel,12)
	var info: Array = COLLECTION_TOOLS[_collection_open]
	var title := _label(heading,info[0],26,TEXT)
	title.name = "CollectionTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fit_orientation_control(title,36,68,26,46)
	var obtained := actual.filter(func(row): return row.collected).size()
	if preview:
		_fit_orientation_control(_label(heading,DemoLocale.text("全件表示"),14,AMBER),36,68,14,24)
	var count := _label(heading,"%d / %d" % [obtained,actual.size()],18,LIME)
	count.name = "CollectionCount"
	_fit_orientation_control(count,36,68,18,34)
	var guidance := _wrap(panel,info[2],16,MUTED)
	_fit_orientation_control(guidance,25,50,16,28)
	var panes := _row(panel,12)
	panes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var classifications: VBoxContainer
	var is_module := _collection_open == "modules"
	var is_unit := _collection_open == "units"
	var is_condition := _collection_open in ["protocols","triggers"]
	if is_module or is_condition or is_unit:
		var class_box := _card(panes,PANEL,EDGE,10)
		class_box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		class_box.get_parent().name = "CollectionClassification"
		class_box.get_parent().size_flags_stretch_ratio = 0.30 if is_module else (0.73 if is_unit else 0.83)
		_collection_column_title(class_box,DemoLocale.text("分類"))
		classifications = _scroll(class_box,0,is_unit)
	if is_module:
		_module_collection(panes,classifications,rows)
	else:
		_collection_content(panes,classifications,rows,is_condition,is_unit,obtained)
	var close := _button(_dialog_actions(panel),DemoLocale.text("閉じる"),_close_collection,"CloseCollection")
	_fit_orientation_control(close,40,72,17,30)
	close.grab_focus()

func _collection_content(panes: Control, classifications: Control, rows: Array[Dictionary],
		is_condition: bool, is_unit: bool, obtained: int) -> void:
	var list_box := _card(panes,PANEL,EDGE,10)
	list_box.get_parent().name = "CollectionList"
	list_box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_condition:
		list_box.get_parent().size_flags_stretch_ratio = 1.35
	elif is_unit:
		list_box.get_parent().size_flags_stretch_ratio = 0.92
	if classifications != null:
		_collection_column_title(list_box,DemoLocale.text("名称") if is_unit else DemoLocale.text("条件"))
	var list := _scroll(list_box,0,is_unit)
	if is_condition:
		_classified_collection(classifications,list,rows,"ConditionCategory_",_condition_catalog_entry)
	else:
		var detail_box := _card(panes,PANEL,EDGE,10 if is_unit else 14)
		detail_box.get_parent().name = "CollectionDetail"
		detail_box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail_box.get_parent().size_flags_stretch_ratio = 1.65 if is_unit else 1.25
		if is_unit:
			_collection_column_title(detail_box,DemoLocale.text("情報"))
		var detail := _scroll(detail_box,0,is_unit)
		if is_unit:
			_unit_collection(classifications,list,detail,rows)
		else:
			var detail_title := _wrap(detail,"",21,TEXT)
			detail_title.name = "CollectionDetailTitle"
			_fit_orientation_control(detail_title,31,55,21,36)
			var detail_body := _wrap(detail,DemoLocale.text("取得後に内容を確認できる") if obtained == 0 else DemoLocale.text("取得済みの項目を選ぶ"),17,MUTED)
			detail_body.name = "CollectionDetailBody"
			_fit_orientation_control(detail_body,27,47,17,30)
			var entries := ButtonGroup.new()
			for row in rows:
				_collection_entry(list,entries,row,_show_collection_detail.bind(detail_title,detail_body,row))
	if rows.is_empty():
		_wrap(list,DemoLocale.text("この区画に記録はない"),16,MUTED)

func _collection_column_title(parent: Control, title: String) -> void:
	_fit_orientation_control(_label(parent,title,16,MUTED),26,43,16,26)

func _fit_collection_row(control: Control, font: int, tall_font: int) -> void:
	_fit_orientation_control(control,42,66,font,tall_font)

func _collection_entry(list: Control, group: ButtonGroup, row: Dictionary, show: Callable) -> Button:
	var button := _button(list,row.title,show,
		"CollectionItem_" + str(row.key).validate_node_name())
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.toggle_mode = true
	button.button_group = group
	button.disabled = not row.collected
	button.add_theme_color_override("font_disabled_color",Color("#727981"))
	_fit_collection_row(button,17,27)
	button.accessibility_name = DemoLocale.display(row.title) + (DemoLocale.text("、未取得") if button.disabled and _collection_open != "logs" else "")
	return button

func _module_collection(panes: Control, classifications: Control, rows: Array[Dictionary]) -> void:
	var pane := _card(panes,PANEL,EDGE,14)
	pane.get_parent().name = "ModuleComparisonPane"
	pane.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := _wrap(pane,"",24,TEXT)
	title.name = "ModuleFamilyTitle"
	_fit_orientation_control(title,31,45,24,34)
	var intro := _wrap(pane,"",16,MUTED)
	intro.name = "ModuleFamilyIntro"
	_fit_orientation_control(intro,24,35,16,23)
	var profile := RichTextLabel.new()
	profile.name = "ModuleFamilyProfile"
	profile.bbcode_enabled = true
	profile.fit_content = true
	profile.scroll_active = false
	profile.autowrap_mode = TextServer.AUTOWRAP_OFF
	profile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	profile.add_theme_color_override("default_color",ACCENT)
	pane.add_child(profile)
	profile.hide()
	_fit_orientation_control(profile,24,35,16,23)
	var list := _scroll(pane,0,true,"ModuleComparisonInset")
	list.name = "ModuleComparisonRows"
	var grouped := {}
	for row in rows:
		var family: String = row.family
		if not grouped.has(family):
			grouped[family] = []
		grouped[family].append(row)
	var choices := ButtonGroup.new()
	for family: String in grouped:
		var entries: Array = grouped[family]
		var choose := _show_module_family.bind(family,entries,title,intro,profile,list)
		var button := _button(classifications,entries[0].family_label,choose,"ModuleCategory_" + family)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = choices
		_fit_orientation_control(button,37,66,17,26)
		if choices.get_pressed_button() == null:
			button.set_pressed_no_signal(true)
			choose.call()
	if rows.is_empty():
		_wrap(list,DemoLocale.text("この区画に記録はない"),16,MUTED)

func _show_module_family(family: String, entries: Array, title: Label, intro: Label, profile: RichTextLabel, list: Control) -> void:
	if title.has_meta("family") and title.get_meta("family") == family:
		return
	title.set_meta("family",family)
	title.text = DemoLocale.display(entries[0].family_label)
	intro.text = DemoLocale.text(MODULE_FAMILY_NOTES.get(family,"同じ系統のモジュールを比較する"))
	var shared_weapon: bool = game.data.get("weapon_families",{}).has(family)
	var base: Dictionary = game.data.items[entries[0].key]
	var weapon: bool = base.has("weapon")
	var armor: bool = base.has("armor_attribute")
	profile.visible = shared_weapon or armor
	profile.text = DemoLocale.display(_module_fixed_note(base,true)) if profile.visible else ""
	profile.accessibility_name = profile.get_parsed_text()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	_collection_scroller(list).set_deferred("scroll_vertical",0)
	var header := _row(list,10)
	header.name = "ModuleComparisonColumns"
	_module_name_cell(header,DemoLocale.text("モジュール"),MUTED,true)
	if weapon:
		_module_comparison_cell(header,"CatalogAttackHeading",DemoLocale.text("攻撃"),76,MUTED,true)
		_module_comparison_cell(header,"CatalogSuccessHeading",DemoLocale.text("成功率"),95,MUTED,true)
	if armor:
		_module_comparison_cell(header,"CatalogDefenseHeading",DemoLocale.text("防御"),76,MUTED,true)
	_module_comparison_cell(header,"CatalogEffectHeading",DemoLocale.text("耐性") if armor else DemoLocale.text("効果"),116 if weapon or armor else 255,MUTED,true)
	_module_comparison_cell(header,"CatalogCostHeading",DemoLocale.text("コスト"),98,MUTED,true)
	var lines: Array[HBoxContainer] = [header]
	for row: Dictionary in entries:
		lines.append(_module_comparison_entry(list,row,weapon,armor))
	_fit_module_comparison_columns(lines)

func _fit_module_comparison_columns(lines: Array[HBoxContainer]) -> void:
	# 端末のフォントで最大幅を測り、回転後も全行で同じ列幅を使う。
	var widths: Dictionary = {}
	for line in lines:
		for cell in line.get_children():
			if cell is Label:
				var key := str(cell.name).trim_suffix("Heading")
				var font := (cell as Label).get_theme_font("font")
				var portrait_font := MODULE_PORTRAIT_HEADING_FONT if line == lines[0] else MODULE_PORTRAIT_VALUE_FONT
				var text_width := font.get_string_size(cell.text,HORIZONTAL_ALIGNMENT_LEFT,-1,portrait_font).x
				widths[key] = maxf(widths.get(key,0.0),maxf(cell.custom_minimum_size.x,ceilf(text_width)+6.0))
	for line in lines:
		for cell in line.get_children():
			if cell is Label:
				cell.custom_minimum_size.x = widths[str(cell.name).trim_suffix("Heading")]

func _module_comparison_entry(list: Control, row: Dictionary, weapon: bool, armor: bool) -> HBoxContainer:
	var entry := _column(list,4)
	entry.name = "CollectionItem_" + str(row.key).validate_node_name()
	entry.set_meta("collected",row.collected)
	var divider := HSeparator.new()
	var rule := StyleBoxLine.new()
	rule.color = COLLECTION_DIVIDER
	divider.add_theme_stylebox_override("separator",rule)
	entry.add_child(divider)
	var line := _row(entry,10)
	_module_name_cell(line,Modules.align_module_name(row.title,row.title),TEXT if row.collected else Color("#727981"))
	if not row.collected:
		return line
	var item: Dictionary = game.data.items[row.key]
	if weapon:
		_module_comparison_cell(line,"CatalogAttack","%+d" % int(item.value),76,TEXT)
		_module_comparison_cell(line,"CatalogSuccess","%d%%" % game.weapon_rate(item),95,TEXT)
	var effect := _weapon_effect_value(item) if weapon else _effect_note(item,"",true)
	if armor:
		_module_comparison_cell(line,"CatalogDefense","%+d" % int(item.value),76,TEXT)
		effect = Modules.STATUS_NAMES.get(item.get("resistance",""),DemoLocale.text("なし"))
	_module_comparison_cell(line,"CatalogEffect",effect,116 if weapon or armor else 255,TEXT)
	_module_comparison_cell(line,"CatalogCost",str(int(item.cost)),98,TEXT)
	var note := DemoLocale.text(item.get("description",""))
	if item.has("support"):
		var fixed := _module_fixed_note(item)
		note = fixed if note.is_empty() else note + " · " + fixed
	if not note.is_empty():
		var caption := _label(entry,note,13,MUTED)
		caption.name = "CatalogModuleNote"
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_fit_orientation_control(caption,16,23,13,18)
	return line

func _module_name_cell(row: Control, title: String, color: Color, heading := false) -> void:
	var name_cell := _column(row,0)
	name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label := _label(name_cell,title,16,color)
	label.name = "CatalogModuleName"
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit_orientation_control(label,27,40,14 if heading else 17,21 if heading else 26)

func _module_comparison_cell(row: Control, identifier: String, value: String, width: float, color: Color,
		heading := false) -> void:
	var label := _label(row,value,16,color)
	label.name = identifier
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = width
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_fit_orientation_control(label,27,40,14 if heading else 17,MODULE_PORTRAIT_HEADING_FONT if heading else MODULE_PORTRAIT_VALUE_FONT)

func _condition_catalog_entry(list: Control, row: Dictionary) -> void:
	var item := PanelContainer.new()
	item.name = "CollectionItem_" + str(row.key).validate_node_name()
	item.set_meta("collected",row.collected)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("panel",_style(BUTTON_FILL,BUTTON_EDGE,5,1,9))
	list.add_child(item)
	var label := _wrap(item,row.title,17,TEXT if row.collected else Color("#727981"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit_orientation_control(item,37,66,17,27)
	_fit_orientation_control(label,20,32,17,27)

func _classified_collection(classifications: Control, list: Control, rows: Array[Dictionary], prefix: String,
		add: Callable, reset := Callable()) -> void:
	var lists := {}
	var labels := {}
	for row in rows:
		var family: String = row.family
		if not lists.has(family):
			var group := _column(list,7)
			group.hide()
			lists[family] = group
			labels[family] = row.family_label
		add.call(lists[family],row)
	var categories := ButtonGroup.new()
	for family: String in lists:
		var label: String = labels[family]
		var activate := _select_collection_category.bind(family,lists,_collection_scroller(list),reset)
		var button := _button(classifications,label,activate,prefix + family)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = categories
		_fit_orientation_control(button,37,66,17,26)
		if categories.get_pressed_button() == null:
			button.set_pressed_no_signal(true)
			activate.call()

func _collection_scroller(body: Control) -> ScrollContainer:
	var parent := body.get_parent()
	return (parent.get_parent() if parent is MarginContainer else parent) as ScrollContainer

func _select_collection_category(family: String, lists: Dictionary, scroll: ScrollContainer, reset: Callable) -> void:
	if lists[family].visible:
		return
	for key: String in lists:
		lists[key].visible = key == family
	scroll.set_deferred("scroll_vertical",0)
	if reset.is_valid():
		reset.call()

func _unit_collection(classifications: Control, list: Control, detail: Control, rows: Array[Dictionary]) -> void:
	var entries := ButtonGroup.new()
	var reset := func():
		var selected := entries.get_pressed_button()
		if selected != null:
			selected.set_pressed_no_signal(false)
		_clear_unit_collection(detail)
	var add := func(group: Control, row: Dictionary):
		var button := _collection_entry(group,entries,row,_show_unit_collection.bind(detail,row))
		if row.collected:
			_tint_unit_button(button,row.crest,Crest.Kind.UNIT if row.family == "unit" else Crest.Kind.ENEMY)
	_classified_collection(classifications,list,rows,"UnitCategory_",add,reset)

func _clear_unit_collection(detail: Control) -> void:
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	_collection_scroller(detail).set_deferred("scroll_vertical",0)

func _show_unit_collection(detail: Control, row: Dictionary) -> void:
	if not row.collected:
		return
	_clear_unit_collection(detail)
	var ally: bool = row.family == "unit"
	var heading := _row(detail,14)
	_catalog_portrait(heading,row,"UnitCatalogCrest",100)
	var title := _wrap(heading,row.title,19,_identity_name_ink(row.crest,Crest.Kind.UNIT if ally else Crest.Kind.ENEMY))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit_orientation_control(title,38,56,19,28)
	_unit_collection_text(detail,row.intro,false).name = "UnitCatalogIntro"
	if not ally and not row.forms.is_empty():
		_catalog_defeated_forms(detail,row)
	if ally:
		_unit_collection_text(detail,DemoLocale.text("初期ステータス  Lv.%d") % row.level,true)
		_unit_stat_bars(detail,row.stats,true)
		if row.has("final_stats"):
			_unit_collection_text(detail,DemoLocale.text("最終ステータス  Lv.%d") % row.final_level,true)
			_unit_stat_bars(detail,row.final_stats,true).name = "FinalUnitStats"
		_unit_collection_text(detail,DemoLocale.text("固有スキル"),true)
		if row.skill != DemoLocale.text("なし") or not row.level_passive.has("id"):
			var innate := _unit_collection_text(detail,row.skill,false)
			if row.skill != DemoLocale.text("なし"):
				_emphasize_skill_name(innate)
		for tier in [["Lv.20",row.level_passive],[DemoLocale.text("隠し区画"),row.key_passive]]:
			var passive: Dictionary = tier[1]
			if not passive.has("id"):
				continue
			_unit_collection_text(detail,"%s　%s" % [tier[0],DemoLocale.text("習得済み") if passive.learned else DemoLocale.text("未習得")],true)
			var skill_name := _unit_collection_text(detail,passive.name,false)
			skill_name.name = "CatalogSkillName_" + String(passive.id)
			_emphasize_skill_name(skill_name)
			_unit_collection_text(detail,passive.detail,false).name = "CatalogSkillDetail_" + String(passive.id)

func _catalog_portrait(parent: Control, row: Dictionary, identifier: String, edge: int, form := {}) -> Crest:
	var ally: bool = row.family == "unit"
	var key: String = row.crest
	var frame := Control.new()
	frame.custom_minimum_size = Vector2.ONE * edge
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	var limit := bool(form.get("limit",false)) or bool(row.get("limit",false))
	if row.get("base_key","") == "inheritance" or limit:
		var pitch := float(edge)/5.0
		frame.add_child(InheritanceBoardLattice.new(Vector2i(5,5),pitch,pitch,limit))
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mark := _crest(center,key,Crest.Kind.UNIT if ally else Crest.Kind.ENEMY,identifier,edge)
	if ally and not game.capstone(key).is_empty():
		mark.enable_capstone_form(key)
	elif row.family == "ai":
		mark.enable_ai_board(key,limit,false,_ai_crest_role(str(row.get("base_key","")),bool(row.get("required_ai_visual",false))))
	if not ally:
		var silhouette: Dictionary = form if not form.is_empty() else row.get("catalog_form",{})
		if not silhouette.is_empty():
			mark.apply_enemy_form(silhouette)
	return mark

func _catalog_defeated_forms(detail: Control, row: Dictionary) -> void:
	var label := _unit_collection_text(detail,DemoLocale.text("撃破パターン"),true)
	label.name = "CatalogDefeatedTitle"
	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	detail.add_child(grid)
	for index in row.forms.size():
		var form: Dictionary = row.forms[index]
		var card := _card(grid,INK,EDGE,6)
		card.get_parent().custom_minimum_size.x = 90
		var art := CenterContainer.new()
		card.add_child(art)
		_catalog_portrait(art,row,"CatalogDefeatedCrest_%d" % index,64,form)

func _unit_collection_text(parent: Control, content: String, heading: bool) -> Label:
	var text := _wrap(parent,content,16,ACCENT if heading else TEXT)
	_fit_orientation_control(text,23,34,16,24)
	return text

func _emphasize_skill_name(label: Label) -> void:
	label.add_theme_font_override("font",_bold_font())

func _bold_font() -> FontVariation:
	if _bold_font_cache == null:
		_bold_font_cache = FontVariation.new()
		_bold_font_cache.base_font = WEB_FONT.base_font
		_bold_font_cache.variation_opentype = {2003265652:700.0}
	return _bold_font_cache

func _show_collection_detail(title: Label, body: Label, row: Dictionary) -> void:
	if not row.collected:
		return
	title.text = DemoLocale.display(row.title)
	body.text = DemoLocale.display(row.body)

func _resource_readings(parent: Control) -> void:
	var amounts := game.capacity_breakdown()
	var budget := game.capacity_budget()
	var energy := [game.maintenance,game.maintenance_limit()]
	var ring := CapacityRing.new(game.resource_tree(),false)
	ring.name = "CapacityGauge"
	_capacity_gauge = ring
	parent.add_child(ring)
	_capacity_legend(parent,budget,amounts,energy,game.module_usage())
	_field_progress(parent)
	_compute_readings(parent)

func _field_progress(parent: Control) -> void:
	var top_space := Control.new()
	top_space.custom_minimum_size.y = 12.0
	top_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(top_space)
	var progress := _column(parent,2)
	progress.name = "ExpeditionProgress"
	progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var labels := {
		"cells":"踏破マス","nodes":"確保ノード","logs":"探索ログ","archives":"アーカイブ",
		"admin":"管理者キー","units":"ユニット","modules":"モジュール","enemies":"撃破した敵",
		"protocols":"プロトコル","triggers":"トリガー",
	}
	var records := game.expedition_progress()
	var ink := Color("#858c93")
	for key: String in labels:
		if not records.has(key):
			continue
		var row := _row(progress,14)
		row.name = "ExpeditionProgress_"+key
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := _label(row,DemoLocale.text(labels[key]),12,ink)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := _label(row,"%d%%" % int(records[key].percent),12,ink)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_reserve_reading_width(value,"100%")

func _compute_readings(parent: Control) -> void:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size.y = 43
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)
	var block := _column(parent,0)
	block.name = "ComputeReadings"
	var maximum := int(game.data.compute.max_amount)
	var goal := game.compute_goal()
	var row := Control.new()
	row.name = "ComputeRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(row)
	var numbers := _column(row,4)
	numbers.name = "ComputeNumbers"
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label(numbers,DemoLocale.text("演算資源"),16,ACCENT).name = "ComputeTitle"
	var amount := _label(numbers,"%d / %d" % [game.compute_held,goal],18,TEXT)
	amount.name = "ComputeAmount"
	var deadline := _label(numbers,DemoLocale.text("残周期 %d") % game.compute_cycles_left(),14,MUTED)
	deadline.name = "ComputeDeadline"
	_reserve_reading_width(amount,"%d / %d" % [maximum,maximum])
	_reserve_reading_width(deadline,DemoLocale.text("残周期 %d") % int(game.data.compute.intake_cycles))
	var chart := ComputeCircle.new(game.compute_held,goal)
	chart.name = "ComputeCircle"
	row.add_child(chart)
	var goal_center := _label(chart,str(goal),18,TEXT)
	goal_center.name = "ComputeGoalCenter"
	goal_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	goal_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chart.resized.connect(func():
		goal_center.add_theme_font_size_override("font_size",clampi(floori(chart.size.x*0.33),12,18)))
	var reflow := _align_compute_chart.bind(row,chart,numbers)
	row.resized.connect(reflow)
	numbers.minimum_size_changed.connect(reflow)
	reflow.call()

func _align_compute_chart(row: Control, chart: Control, numbers: Control) -> void:
	var reading_size := numbers.get_combined_minimum_size().ceil()
	var side_width := reading_size.x+COMPUTE_LABEL_GAP
	row.custom_minimum_size = Vector2(side_width+COMPUTE_MIN_DIAMETER,reading_size.y)
	var diameter := minf(reading_size.y,maxf(0.0,row.size.x-side_width))
	var left := (row.size.x-diameter-side_width)*0.5
	var center_y := row.size.y*0.5
	chart.size = Vector2.ONE*diameter
	chart.position = Vector2(left,center_y-diameter*0.5)
	numbers.size = reading_size
	# 円の位置を保ち、右側の3行だけを空いている分だけ離す。
	var text_left := left+diameter+COMPUTE_LABEL_GAP
	var text_nudge := clampf(row.size.x-text_left-reading_size.x,0.0,COMPUTE_LABEL_NUDGE)
	numbers.position = Vector2(text_left+text_nudge,center_y-reading_size.y*0.5)

func _reserve_reading_width(label: Label, longest: String) -> void:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var widest := "0"
	for digit in "123456789":
		if font.get_string_size(digit,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > font.get_string_size(widest,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x:
			widest = digit
	var sample := ""
	for glyph in longest:
		sample += widest if glyph.is_valid_int() else glyph
	label.custom_minimum_size.x = ceilf(font.get_string_size(sample,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x)

func _capacity_legend(parent: Control, budget: Dictionary, amounts: Dictionary, energy: Array, modules: Dictionary) -> void:
	var legend := _column(parent,4)
	legend.name = "CapacityLegend"
	legend.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var stored := int(game.storage_usage().stock)
	var maximum := maxi(0,int(energy[1]))
	var baseline := clampi(int(game.data.base_maintenance),0,maximum)
	var values := [
		_capacity_usage_key(legend,"maintenance",int(energy[0]),maximum-baseline),
		_capacity_usage_key(legend,"storage",Capacity.total(modules)+stored,int(budget.storage)),
		_capacity_usage_key(legend,"facility",int(amounts.facility),int(budget.facility)),
	]
	# 数値列は必要な幅だけを揃え、凡例全体を円の中心へ寄せる。
	var width := 0.0
	for value: Label in values:
		width = maxf(width,value.get_combined_minimum_size().x)
	for value: Label in values:
		value.custom_minimum_size.x = width
	if baseline > 0:
		var energy_row := values[0].get_parent() as HBoxContainer
		var color: Color = CapacityRing.PALETTES[CapacityRing.Layer.MIDDLE].maintenance
		var extra := _label(energy_row,"+ %d" % baseline,15,color)
		extra.name = "CapacityBase_maintenance"
		var bonus_width := extra.get_combined_minimum_size().x
		# 配分側の数値が3行で揃うよう、エネルギー以外は基礎分の列を空ける。
		for index in range(1,values.size()):
			var empty := Control.new()
			empty.custom_minimum_size.x = bonus_width
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			values[index].get_parent().add_child(empty)

func _capacity_usage_key(parent: Control, key: String, amount: int, limit: int) -> Label:
	var entry := _capacity_key(parent,key,CapacityRing.Layer.MIDDLE)
	var title := entry.get_child(-1) as Label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gap := Control.new()
	gap.custom_minimum_size.x = 10.0
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(gap)
	var value := _label(entry,"%d / %d" % [amount,limit],15,MUTED)
	value.name = "CapacityRate_" + key
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if key == "maintenance":
		entry.tooltip_text = DemoLocale.text("外周の色はエネルギーの残量")
	else:
		entry.tooltip_text = DemoLocale.text("投入 %d / 予算 %d") % [amount,limit] if limit > 0 else DemoLocale.text("予算なし")
	return value

func _capacity_key(parent: Control, key: String, layer: int, font_size := 15) -> HBoxContainer:
	var entry := _row(parent,4)
	entry.name = "CapacityKey_" + key
	entry.mouse_filter = Control.MOUSE_FILTER_PASS
	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.color = CapacityRing.PALETTES[layer][key]
	swatch.custom_minimum_size = Vector2(9,9)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(swatch)
	_label(entry,DemoLocale.text(KIND[key]),font_size,TEXT)
	return entry

func _map(parent: VBoxContainer, resources: Control) -> void:
	if game.completed:
		var status := DemoLocale.text("走破完了")
		if game.campaign_stage == 4:
			status += DemoLocale.text("  ·  解除後")
		var state := _label(parent,status,14,LIME)
		state.name = "RunState"
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		state.mouse_filter = Control.MOUSE_FILTER_PASS
		state.tooltip_text = "SEED %d" % game.seed
	var passage_cost := game.freight_passage_cost()
	if passage_cost >= 0:
		var color := AMBER if game.maintenance <= passage_cost and not game.developer.free_energy else MUTED
		_wrap(parent,_freight_advice(passage_cost)+DemoLocale.text("　移動のみ"),14,color).name = "FreightPassage"
	var area := Control.new()
	area.name = "MapArea"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.clip_contents = true
	parent.add_child(area)
	var grid := GridContainer.new()
	grid.name = "MapGrid"
	grid.columns = game.data.map[0].length()
	grid.add_theme_constant_override("h_separation",TILE_GAP)
	grid.add_theme_constant_override("v_separation",TILE_GAP)
	area.add_child(grid)
	_map_area = area
	_map_grid = grid
	if _map_camera_owner != game.position or _map_camera_cycle != game.cycles:
		_map_camera = Vector2(game.position)
		_map_camera_owner = game.position
		_map_camera_cycle = game.cycles
	var compact := TextureRect.new()
	compact.name = "CompactMap"
	compact.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	compact.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(compact)
	_map_compact = compact
	var cursor := Control.new()
	cursor.name = "CompactCurrentPosition"
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(cursor)
	cursor.draw.connect(func():
		cursor.draw_arc(Vector2.ZERO,12.0 if _screen.size.x < _screen.size.y else 8.0,0,TAU,28,LIME,1.5,true))
	_map_cursor = cursor
	_inheritance_point = _visible_inheritance_site()
	if _inheritance_point.x >= 0:
		var marker := Control.new()
		marker.name = "InheritanceMapMarker"
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		area.add_child(marker)
		marker.draw.connect(func():
			MapMarkers.draw_inheritance(marker,marker.size*0.5,marker.size.x))
		_inheritance_marker = marker
	var signal_overlay := MapSignal.new()
	signal_overlay.name = "MapSignalPulse"
	signal_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	signal_overlay.route = _signal_route
	signal_overlay.age = _signal_age
	signal_overlay.echo_routes = _signal_echo_routes
	signal_overlay.project_point = func(point: Vector2i) -> Vector2:
		return _map_local(Vector2(point),float(_map_edge+TILE_GAP)*_map_grid.scale.x)
	area.add_child(signal_overlay)
	signal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_signal_overlay = signal_overlay
	var recenter := _button(area,DemoLocale.text("現在地"),_recenter_map,"MapRecenter")
	recenter.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	recenter.offset_left = -87.0
	recenter.offset_right = -7.0
	recenter.offset_top = 7.0
	recenter.offset_bottom = 45.0
	recenter.tooltip_text = DemoLocale.text("現在地を地図の中央に戻す")
	_map_recenter = recenter
	if not game.data.has("campaign"):
		_map_rows = game.data.map.size()
		for y in _map_rows:
			for x in grid.columns:
				_draw_cell(grid,Vector2i(x,y))
	var outside := _style(MAP_BACKDROP,Color("#182128"),3)
	area.draw.connect(_draw_map_outside.bind(area,grid,outside))
	grid.resized.connect(area.queue_redraw)
	area.resized.connect(_fit_map.bind(resources))
	_fit_map(resources)
	_map_legend(parent)


func _map_legend(parent: Control) -> void:
	var legend := _column(parent,4)
	legend.name = "MapLegend"
	legend.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var terrain := _row(legend,MAP_LEGEND_BASE_GAP)
	var kinds := MAP_TERRAIN_LEGEND if game.data.has("campaign") else LEGACY_TERRAIN_LEGEND
	for kind in kinds:
		_map_legend_item(terrain,kind)
	var locations := _row(legend,MAP_LEGEND_BASE_GAP)
	var lower: Array[Control] = [
		_map_legend_item(locations,"current",DemoLocale.text("現在地")),
		_map_legend_item(locations,"return",DemoLocale.text("帰還先")),
	]
	var spacer := Control.new()
	spacer.name = "Legend_NodeSpacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locations.add_child(spacer)
	lower.append(spacer)
	var network := _row(locations,MAP_LEGEND_BASE_GAP)
	network.name = "Legend_network"
	var heading := _label(network,DemoLocale.text("ノード："),16,MUTED)
	heading.name = "NodeLegendHeading"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lower.append(heading)
	lower.append(_map_legend_item(network,"site",DemoLocale.text("未確保")))
	for kind: String in ["offline","base"]:
		lower.append(_map_legend_item(network,kind))
	var fit := _fit_map_legend.bind(parent,terrain,locations,network,lower)
	_screen.resized.connect(fit)
	fit.call()

func _fit_map_legend(parent: Control, terrain: HBoxContainer, locations: HBoxContainer,
		network: HBoxContainer, lower: Array[Control]) -> void:
	var upper := terrain.get_children()
	var gap_count := upper.size()-1
	var panel := parent.get_parent() as PanelContainer
	var field := panel.get_parent() as HBoxContainer
	var padding := panel.get_theme_stylebox("panel").get_minimum_size().x
	var available := _screen.size.x-PAGE_MARGIN.x*2-FIELD_TOOLS_WIDTH-_field_sidebar_width() \
		-field.get_theme_constant("separation")*2-padding
	var font_size := 16
	var widths: Array[float] = []
	var gap := MAP_LEGEND_BASE_GAP
	for candidate in range(16,11,-1):
		widths.clear()
		var total := float(MAP_LEGEND_BASE_GAP*gap_count)
		for index in upper.size():
			var width := maxf(_map_legend_width(upper[index],candidate),_map_legend_width(lower[index],candidate))
			widths.append(width)
			total += width
		font_size = candidate
		if total <= available:
			# 文字の寸法を決めた後の余りだけを、全段で同じ間隔に使う。
			gap = mini(MAP_LEGEND_MAX_GAP,MAP_LEGEND_BASE_GAP+floori((available-total)/gap_count))
			break
	for row: HBoxContainer in [terrain,locations,network]:
		row.add_theme_constant_override("separation",gap)
	for group in [upper,lower]:
		for index in group.size():
			var item := group[index] as Control
			var caption := _map_legend_caption(item)
			if caption != null:
				caption.add_theme_font_size_override("font_size",font_size)
			item.custom_minimum_size.x = widths[index]

func _map_legend_caption(item: Control) -> Label:
	return item.get_child(1) as Label if item is HBoxContainer else item as Label

func _map_legend_width(item: Control, font_size: int) -> float:
	var caption := _map_legend_caption(item)
	if caption == null:
		return 0.0
	var font := caption.get_theme_font("font")
	var text_width := ceilf(font.get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)
	if item is HBoxContainer:
		var icon := item.get_child(0) as Control
		return icon.get_combined_minimum_size().x + item.get_theme_constant("separation") + text_width
	return text_width

func _map_legend_item(parent: Control, kind: String, text := "") -> HBoxContainer:
	var appearance: Dictionary = MapMarkers.STYLE[kind]
	var item := _row(parent,5)
	item.name = "Legend_" + kind
	var swatch := Panel.new()
	swatch.custom_minimum_size = Vector2(26,24)
	swatch.add_theme_stylebox_override("panel",_style(appearance.fill,EDGE,4))
	item.add_child(swatch)
	MapMarkers.add_symbol(swatch,kind,21)
	if appearance.has("glyph"):
		var dot := _label(swatch,appearance.glyph,19,appearance.ink)
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var caption := _label(item,appearance.name if text.is_empty() else text,16,MUTED)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return item

func _fit_map(resources: Control) -> void:
	var rows: int = mini(game.data.map.size(),12) if game.data.has("campaign") else game.data.map.size()
	var columns := mini(game.data.map[0].length(),MAP_DENSITY_COLUMNS)
	var gaps := Vector2(columns-1,rows-1) * TILE_GAP
	var sidebar := _field_sidebar_width()
	var preferred_width := _map_area.size.x+resources.size.x-sidebar-(sidebar-FIELD_TOOLS_WIDTH)
	var fit_height := _map_area.size.y
	if not game.completed:
		# 表示範囲を広げてもマスの基準寸法を変えない。
		var map := _map_area.get_parent() as VBoxContainer
		fit_height -= ceilf(map.get_theme_font("font","Label").get_height(15)) + map.get_theme_constant("separation")
	var space := (Vector2(minf(_map_area.size.x,preferred_width),fit_height)-gaps)/Vector2(columns,rows)
	_map_edge = clampi(floori(minf(space.x,space.y)),MIN_TILE_EDGE,MAX_TILE_EDGE)
	for cell in _map_grid.get_children():
		cell.custom_minimum_size = Vector2.ONE*_map_edge
	_map_grid.reset_size()
	_place_map()

func _map_bounds() -> Rect2i:
	if game.data.has("campaign"):
		var campaign: Dictionary = game.data.campaign
		if game.feature_unlocked("admin_key"):
			return Rect2i(campaign.map_min,campaign.map_max-campaign.map_min+Vector2i.ONE)
	return Rect2i(Vector2i.ZERO,Vector2i(game.data.map[0].length(),game.data.map.size()))

func _fill_campaign_map() -> void:
	var bounds := _map_bounds()
	var stride := float(_map_edge+TILE_GAP)*_map_grid.scale.x
	var reach := _map_area.size/(stride*2.0)
	var origin := Vector2i((_map_camera-reach).floor()).max(bounds.position)
	var last := Vector2i((_map_camera+reach).ceil()).min(bounds.end-Vector2i.ONE)
	var needed := Rect2i(origin,last-origin+Vector2i.ONE)
	var cached := Rect2i(_map_origin,Vector2i(_map_grid.columns,_map_rows))
	if cached.encloses(needed) and _map_grid.get_child_count() > 0:
		return
	origin = (origin-MAP_CACHE_PADDING).max(bounds.position)
	last = (last+MAP_CACHE_PADDING).min(bounds.end-Vector2i.ONE)
	for cell in _map_grid.get_children():
		_map_grid.remove_child(cell)
		cell.queue_free()
	_map_origin = origin
	_map_rows = last.y-origin.y+1
	_map_grid.columns = last.x-origin.x+1
	for y in range(origin.y,last.y+1):
		for x in range(origin.x,last.x+1):
			_draw_cell(_map_grid,Vector2i(x,y))
	_map_grid.reset_size()

func _map_zoom_limit() -> float:
	var size := _map_area.size
	return clampf(minf(size.x,size.y)/(3.0*_map_edge+2.0*TILE_GAP),1.0,MAP_ZOOM_MAX)

func _place_map() -> void:
	var zoom := minf(_map_zoom,_map_zoom_limit())
	var pitch := float(_map_edge+TILE_GAP)*zoom
	_map_grid.scale = Vector2.ONE*zoom
	_map_grid.visible = zoom > MAP_ZOOM_MIN
	_map_compact.visible = not _map_grid.visible
	_map_cursor.visible = _map_compact.visible
	if _map_grid.visible:
		if game.data.has("campaign"):
			_fill_campaign_map()
		_map_grid.position = _map_local(Vector2(_map_origin),pitch)-Vector2.ONE*_map_edge*zoom*0.5
	else:
		var bounds := _map_bounds()
		if _map_compact.texture == null:
			var image := Image.create_empty(bounds.size.x,bounds.size.y,false,Image.FORMAT_RGB8)
			for y in bounds.size.y:
				for x in bounds.size.x:
					var pixel := Vector2i(x,y)
					var point := bounds.position+pixel
					image.set_pixelv(pixel,LIME if point == game.position else _compact_cell_color(point))
			_map_compact.texture = ImageTexture.create_from_image(image)
		_map_compact.position = _map_local(Vector2(bounds.position),pitch)-Vector2.ONE*pitch*0.5
		_map_compact.size = Vector2(bounds.size)*pitch
		_map_cursor.position = _map_local(Vector2(game.position),pitch)
		_map_cursor.queue_redraw()
	if is_instance_valid(_inheritance_marker):
		_inheritance_marker.size = Vector2.ONE*pitch*2.0
		_inheritance_marker.position = _map_local(Vector2(_inheritance_point),pitch)-_inheritance_marker.size*0.5
		_inheritance_marker.queue_redraw()
	_signal_overlay.queue_redraw()
	_map_recenter.visible = _map_camera.distance_to(Vector2(game.position)) > 0.01
	_map_area.queue_redraw()

func _visible_inheritance_site() -> Vector2i:
	if game.data.has("campaign") and game.campaign_stage == 4 and not game.completed:
		for site: Dictionary in game.data.campaign.sites:
			if site.kind == "final":
				var point := Vector2i(int(site.at[0]),int(site.at[1]))
				if game.map_visible(point) and not game.encounter_site(point).is_empty():
					return point
				break
	return Vector2i(-1,-1)

func _map_local(point: Vector2, pitch: float) -> Vector2:
	return _map_area.size*0.5+(point-_map_camera)*pitch

func _pan_map(delta: Vector2) -> void:
	var pitch := float(_map_edge+TILE_GAP)*_map_grid.scale.x
	var bounds := _map_bounds()
	_map_camera = (_map_camera-delta/pitch).clamp(Vector2(bounds.position),Vector2(bounds.end-Vector2i.ONE))
	_place_map()

func _recenter_map() -> void:
	_map_camera = Vector2(game.position)
	_place_map()

func _zoom_map_input(factor: float) -> void:
	_zoom_map(pow(factor,MAP_ZOOM_SENSITIVITY))

func _zoom_map(factor: float) -> void:
	# 操作時は現在の実表示倍率を起点にし、上限に達しても逆向きですぐ戻せる。
	var current := _map_grid.scale.x
	var next := clampf(current*factor,MAP_ZOOM_MIN,_map_zoom_limit())
	if factor > 1.0:
		_map_compact_pause_until = 0
	elif factor < 1.0 and next < MAP_COMPACT_DETENT:
		var now := Time.get_ticks_msec()
		if _map_compact_pause_until != 0:
			if now < _map_compact_pause_until:
				return
			_map_compact_pause_until = 0
		elif _map_zoom >= MAP_COMPACT_DETENT:
			# 最も広域の手前でいったん止め、縮小を続けた場合だけ簡易表示へ進む。
			next = MAP_COMPACT_DETENT
			_map_compact_pause_until = now + MAP_COMPACT_PAUSE_MS
	_map_zoom = next
	_place_map()

func _handle_map_input(event: InputEvent) -> bool:
	var enabled := is_instance_valid(_map_area) and _map_area.can_process() and not is_instance_valid(_coach_overlay) \
		and not is_instance_valid(_protocol_picker)
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_map_emulated_press = enabled and _map_accepts_pointer(event.position)
			return _map_emulated_press
		var handled := _map_emulated_press
		_map_emulated_press = false
		return handled
	if not enabled:
		return false
	var area := _map_area.get_global_rect()
	if event is InputEventMouseButton:
		if area.has_point(event.position) and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_map_input(MAP_ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/MAP_ZOOM_STEP)
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _map_accepts_pointer(event.position):
				_map_mouse_down = true
				_map_mouse_start = event.position
				_map_mouse_previous = event.position
				_map_mouse_dragging = false
				return true
			if not event.pressed and _map_mouse_down:
				_map_mouse_down = false
				if not _map_mouse_dragging and event.position.distance_to(_map_mouse_start) <= MAP_TAP_SLOP:
					_tap_map_cell(_map_mouse_start,event.position,area)
				return true
	elif event is InputEventMouseMotion and _map_mouse_down and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _map_mouse_dragging or event.position.distance_to(_map_mouse_start) > MAP_TAP_SLOP:
			_pan_map(event.position-_map_mouse_previous)
			_map_mouse_previous = event.position
			_map_mouse_dragging = true
		return true
	elif event is InputEventMagnifyGesture and area.has_point(event.position):
		if _map_touches.is_empty() and event.factor > 0.0:
			_zoom_map_input(event.factor)
		return true
	elif event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _map_touches.is_empty():
				if not _map_accepts_pointer(event.position):
					return false
				_map_touch_start = event.position
				_map_touch_dragging = false
				_map_touch_multi = _active_touches.size() > 1
				_map_touch_is_tap = not _map_touch_multi
			else:
				_map_touch_multi = true
				_map_touch_is_tap = false
			_map_touches[event.index] = event.position
			return true
		if _map_touches.has(event.index):
			_map_touches.erase(event.index)
			if _map_touch_is_tap and not event.canceled and event.position.distance_to(_map_touch_start) <= MAP_TAP_SLOP:
				_tap_map_cell(_map_touch_start,event.position,area)
			return true
	elif event is InputEventScreenDrag and _map_touches.has(event.index):
		var previous_point: Vector2 = _map_touches[event.index]
		var previous_span := _map_pinch_span()
		_map_touches[event.index] = event.position
		var span := _map_pinch_span()
		if previous_span > 1.0 and span > 1.0:
			_zoom_map_input(span/previous_span)
		elif not _map_touch_multi and (_map_touch_dragging or event.position.distance_to(_map_touch_start) > MAP_TAP_SLOP):
			_pan_map(event.position-(previous_point if _map_touch_dragging else _map_touch_start))
			_map_touch_dragging = true
			_map_touch_is_tap = false
		return true
	return false

func _map_accepts_pointer(point: Vector2) -> bool:
	return _map_area.get_global_rect().has_point(point) and not (_map_recenter.visible and _map_recenter.get_global_rect().has_point(point))

func _map_pinch_span() -> float:
	if _map_touches.size() != 2:
		return 0.0
	var points := _map_touches.values()
	return points[0].distance_to(points[1])

func _tap_map_cell(start: Vector2, finish: Vector2, area: Rect2) -> void:
	if not area.has_point(finish):
		return
	var pitch := float(_map_edge+TILE_GAP)*_map_grid.scale.x
	var at := Vector2i((_map_camera+(finish-area.get_center())/pitch).round())
	if not _map_bounds().has_point(at):
		return
	var edge := Vector2.ONE*_map_edge*_map_grid.scale.x
	var hit := Rect2(area.position+_map_local(Vector2(at),pitch)-edge*0.5,edge)
	if hit.has_point(start) and hit.has_point(finish):
		var tile := game.tile_at(at) if game.map_visible(at) else "?"
		if _map_cell_usable(at,tile):
			_tile(at)

func _map_cell_usable(point: Vector2i, tile: String) -> bool:
	if game.completed:
		return false
	if point == game.position:
		return _can_confirm_encounter() or game.owned_facilities.has(point) or not game.damaged_archive(point).is_empty() or game.admin_link(point) != null
	var distance := absi(point.x-game.position.x)+absi(point.y-game.position.y)
	return tile != "#" if distance == 1 else game.developer_destination(point)

func _draw_map_outside(area: Control, grid: GridContainer, style: StyleBoxFlat) -> void:
	if is_instance_valid(_map_compact) and _map_compact.visible:
		return
	for cell in _map_outside_cells(area,grid):
		area.draw_style_box(style,cell)

func _map_outside_cells(area: Control, grid: GridContainer) -> Array[Rect2]:
	var cells: Array[Rect2] = []
	var edge := _map_edge*grid.scale.x
	var gap := TILE_GAP*grid.scale.x
	var core := Rect2(grid.position,grid.size*grid.scale)
	var pitch := edge+gap
	# 先頭の実セルを基準に、表示領域に完全に収まるマスだけを並べる。
	var first := core.position.posmod(pitch)
	var count := ((area.size-first+Vector2.ONE*gap)/pitch).floor()
	for y in range(int(count.y)):
		for x in range(int(count.x)):
			var cell := Rect2(first+Vector2(x,y)*pitch,Vector2.ONE*edge)
			if not cell.intersects(core):
				cells.append(cell)
	return cells

func _exploration_actions(parent: Control) -> void:
	var actions := _row(parent,8)
	actions.custom_minimum_size.y = FIELD_FOOTER_HEIGHT
	var message := game.notice
	var status := _label(actions,message,13,AMBER)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	status.tooltip_text = DemoLocale.display(message)
	if game.admin_link(game.position) != null and game.can_edit("line"):
		_button(actions,DemoLocale.text("隠し区画へ") if game.admin_gate(game.position) else DemoLocale.text("本編へ戻る"),
			_interact,"AdminTransfer")

func _facility_tip(site: Dictionary) -> String:
	var tip := DemoLocale.text("\n入ると自動で確保\n接続は現地で行う（容量 %d）") % int(site.connection_cost)
	tip += DemoLocale.text("\n現在の帰還先 %s\n接続後に別途登録できる") % game.base_name(game.registered_base)
	var key: String = site.recruit
	if not key.is_empty():
		tip += DemoLocale.text("\n加入済み  %s") % game.data.characters[key].name if game.recruited.has(key) else DemoLocale.text("\n加入  %s") % _recruit_name(key)
	return tip

func _interact() -> void:
	if game.owned_facilities.has(game.position):
		_open_facilities()
	elif not game.damaged_archive(game.position).is_empty():
		_archive_restore_open = true
		_render()
	elif _can_confirm_encounter():
		_encounter_confirm_open = true
		_render()
	else:
		_act(game.interact)

func _encounter_confirmation() -> void:
	if game.can_decide_inheritance():
		_inheritance_choice()
		return
	var panel := _overlay(480,0,false,_close_encounter_confirmation)
	var post := game.guard_post(game.position)
	var boss := post.is_empty()
	var kind := "Boss" if boss else "Guard"
	panel.get_parent().name = kind + "Confirmation"
	_label(panel,str(game.encounter_site(game.position).get("name",DemoLocale.text("最終AI"))) if boss else str(game.data.enemies[post.enemy].name),27,TEXT)
	if not boss:
		_wrap(panel,post.clue,17,AMBER)
		_ai_retry_hint(panel,{"kind":"guard","group":[post.enemy]})
	else:
		var site := game.encounter_site(game.position)
		if site.get("kind") == "relay":
			_wrap(panel,DemoLocale.text("このAIを倒すと次のブロックへ進める"),16,MUTED).name = "BlockGuardHint"
		if site.get("kind") == "capstone":
			_wrap(panel,DemoLocale.text("解放　%s / %s") % [game.data.characters[site.unit].name,_passive_text(game.data.campaign.capstones[site.unit])],15,ACCENT)
		_ai_retry_hint(panel,site)
	var issue := game.boss_party_issue() if boss else ""
	var detail := _wrap(panel,DemoLocale.text("交戦を開始するか") if issue.is_empty() else issue,17,TEXT if issue.is_empty() else AMBER)
	detail.name = kind + "ConfirmationText"
	var actions := _dialog_actions(panel)
	var decline := _button(actions,DemoLocale.text("見送る"),_close_encounter_confirmation,"Decline" + kind)
	var fight := _button(actions,DemoLocale.text("交戦する"),_confirm_encounter,"Confirm" + kind,ButtonRole.PRIMARY)
	fight.disabled = not issue.is_empty()
	decline.grab_focus()

func _passive_text(passive: Dictionary) -> String:
	return ("%s: %s" if DemoLocale.language() == "en" else "%s　%s") % [DemoLocale.text(passive.name),DemoLocale.text(passive.detail)]

func _ai_retry_hint(panel: Control, site: Dictionary) -> void:
	if not game.has_ai_attempt(game.position,site):
		return
	var primary: Dictionary = game.data.enemies[site.group[0]]
	var defense: String = primary.get("armor_attribute","")
	var tuning: Dictionary = game.data.get("combat_modules",{})
	var weaknesses := PackedStringArray()
	var resistances := PackedStringArray()
	for attribute: String in Modules.ATTRIBUTES:
		var ratio := Modules.multiplier(attribute,defense,tuning)
		var label := DemoLocale.text(Modules.ATTRIBUTES[attribute])
		if ratio > 1.0:
			weaknesses.append(label)
		elif ratio < 1.0:
			resistances.append(label)
	for status: String in Modules.STATUS_NAMES:
		if status in site.get("resistances",[]):
			resistances.append(DemoLocale.text(Modules.STATUS_NAMES[status]))
	var none := DemoLocale.text("なし")
	var line := DemoLocale.text("GLITCH解析　弱点：%s・耐性：%s") % [
		none if weaknesses.is_empty() else " / ".join(weaknesses),
		none if resistances.is_empty() else " / ".join(resistances)]
	_label(panel,line,15,MUTED).name = "AiRetryReadout"

func _close_archive_restore() -> void:
	_archive_restore_open = false
	_render()

func _archive_restore() -> void:
	var panel := _overlay(430,0,false,_close_archive_restore)
	panel.get_parent().name = "ArchiveRestore"
	_label(panel,DemoLocale.text("破損アーカイブ"),26,TEXT)
	var archive := game.damaged_archive(game.position)
	var reason := game.restore_issue()
	if game.feature_unlocked("restore") and not archive.is_empty():
		var cost := game.energy_cost(int(archive.energy))
		var line := DemoLocale.text("エネルギーを消費せず内部のモジュールを復元する") if cost == 0 else DemoLocale.text("エネルギー %d を消費して内部のモジュールを復元する") % cost
		_wrap(panel,line,16,TEXT)
	if not reason.is_empty():
		_wrap(panel,reason,15,AMBER)
	var actions := _dialog_actions(panel)
	var close := _button(actions,DemoLocale.text("閉じる"),_close_archive_restore,"CloseArchiveRestore")
	var apply := _button(actions,DemoLocale.text("復元"),func():
		_archive_restore_open = false
		_act(game.restore_archive),"RestoreArchive",ButtonRole.PRIMARY)
	apply.disabled = not reason.is_empty()
	close.grab_focus()

func _inheritance_choice() -> void:
	var panel := _overlay(600,0,false,_close_encounter_confirmation)
	panel.get_parent().name = "InheritanceChoice"
	_label(panel,DemoLocale.text("継承システム"),26,TEXT)
	var intro := _wrap(panel,String(game.data.campaign.narrative.inheritance)+DemoLocale.text("\nすでに次のAIの起動準備が始まっている"),16,TEXT)
	intro.name = "InheritanceIntro"
	_ai_retry_hint(panel,game.encounter_site(game.position))
	var inset := MarginContainer.new()
	inset.name = "InheritanceOptions"
	inset.add_theme_constant_override("margin_top",18)
	inset.add_theme_constant_override("margin_left",32)
	panel.add_child(inset)
	var descriptions := _column(inset,6)
	_wrap(descriptions,DemoLocale.text("残す　一部ノードの補助電力は続くが、次のAIが起動する"),15,MUTED)
	_wrap(descriptions,DemoLocale.text("壊す　AIの統制を断ち、残ったノードから新しい文明を始める"),15,MUTED)
	var issue := game.boss_party_issue()
	if not issue.is_empty():
		_wrap(panel,DemoLocale.text("交戦には")+issue,14,AMBER)
	var footer := MarginContainer.new()
	footer.add_theme_constant_override("margin_top",18)
	panel.add_child(footer)
	var actions := _dialog_actions(footer)
	var back := _button(actions,DemoLocale.text("戻る"),_close_encounter_confirmation,"BackInheritance")
	_button(actions,DemoLocale.text("残す"),_preserve_inheritance,"PreserveSystem")
	var fight := _button(actions,DemoLocale.text("壊す"),_confirm_encounter,"FightSystem",ButtonRole.DANGER)
	fight.disabled = not issue.is_empty()
	back.grab_focus()

func _preserve_inheritance() -> void:
	_encounter_confirm_open = false
	_act(game.preserve_system)

func _close_encounter_confirmation() -> void:
	_encounter_confirm_open = false
	_render()

func _confirm_encounter() -> void:
	_encounter_confirm_open = false
	_act(game.interact)

func _open_facilities() -> void:
	if not _can_open_editor() or not game.owned_facilities.has(game.position):
		return
	_facility_block = game.sector_number(game.position)
	_facilities_open = true
	_render()

func _close_facilities() -> void:
	_facilities_open = false
	_render()

func _facility_panel() -> void:
	const WIDTH := 740.0
	const COMPACT_WIDTH := 590.0
	var panel := _overlay(WIDTH,0,false,_close_facilities)
	panel.get_parent().name = "FacilityPanel"
	var title := _label(panel,DemoLocale.text("ノード管理"),26,TEXT)
	_facility_network_usage(title)
	var gap := Control.new()
	gap.name = "FacilityHeaderGap"
	gap.custom_minimum_size.y = 4
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(gap)
	if game.data.has("campaign"):
		var tabs := _row(panel,5)
		tabs.name = "FacilityBlocks"
		for index: int in mini(game.furthest_block_reached(),game.data.campaign.blocks.size()):
			var block := index + 1
			var block_name := String(game.data.campaign.blocks[index].name)
			var caption := DemoLocale.display(block_name).trim_suffix(_settings_text("ブロック"," Block"))
			var selected := block == _facility_block
			var tab := _button(tabs,caption,_select_facility_block.bind(block),
				"FacilityBlock_%d" % block,ButtonRole.SELECTED if selected else ButtonRole.STANDARD)
			tab.toggle_mode = true
			tab.set_pressed_no_signal(selected)
			tab.accessibility_name = DemoLocale.display(block_name)
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_compact_facility_button(tab)
	var list := _scroll(panel)
	var list_scroll := list.get_parent() as ScrollContainer
	list_scroll.name = "FacilityList"
	var table := GridContainer.new()
	table.name = "FacilityRows"
	table.columns = 6
	table.add_theme_constant_override("h_separation",6)
	table.add_theme_constant_override("v_separation",3)
	list.add_child(table)
	var shown := 0
	var status_cells: Array[Label] = []
	var node_names: Array[Label] = []
	var name_width := 0.0
	var current_marker: Label
	for point: Vector2i in game.owned_facilities:
		if game.sector_number(point) != _facility_block:
			continue
		shown += 1
		var connected := game.connected_facilities.has(point)
		var is_return := point == game.registered_base
		var color := LIME if connected else TEXT
		var node_name := _label(table,game.base_name(point),15,color)
		node_name.name = "FacilityName_%d_%d" % [point.x,point.y]
		node_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		node_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		node_name.mouse_filter = Control.MOUSE_FILTER_PASS
		node_name.tooltip_text = node_name.text
		node_names.append(node_name)
		var font := node_name.get_theme_font("font")
		name_width = maxf(name_width,font.get_string_size(node_name.text,HORIZONTAL_ALIGNMENT_LEFT,-1,
			node_name.get_theme_font_size("font_size")).x)
		var status_row := _row(table,8)
		var status := _label(status_row,DemoLocale.text("接続済み") if connected else DemoLocale.text("未接続"),14,color)
		status.name = "FacilityStatus_%d_%d" % [point.x,point.y]
		status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		status.accessibility_name = status.text
		status.mouse_filter = Control.MOUSE_FILTER_PASS
		status.tooltip_text = status.text
		status_cells.append(status)
		if point == game.position:
			var here := _label(status_row,DemoLocale.text("現在地"),12,MUTED)
			current_marker = here
			here.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			here.mouse_filter = Control.MOUSE_FILTER_PASS
			here.tooltip_text = DemoLocale.text("現在地")
			here.accessibility_name = here.tooltip_text
			node_name.tooltip_text += " / " + here.tooltip_text
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		table.add_child(spacer)
		var row := _row(table,5)
		var cost := _label(row,DemoLocale.text("容量 %d") % game.facility_cost(point),13,MUTED)
		cost.name = "FacilityCost_%d_%d" % [point.x,point.y]
		cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var reason := game.disconnection_issue(point) if connected else game.connection_issue(point)
		var verb := "Disconnect" if connected else "Connect"
		var action := game.disconnect_facility if connected else game.connect_facility
		var button := _button(row,_settings_text("切断","Disconnect") if connected else DemoLocale.text("接続"),_act.bind(action.bind(point)),
			"Facility%s_%d_%d" % [verb,point.x,point.y])
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_compact_facility_button(button)
		button.custom_minimum_size.x = 78 if DemoLocale.language() == "en" else 42
		button.disabled = not reason.is_empty()
		button.tooltip_text = DemoLocale.display(reason)
		var transfer := _row(table,0)
		if game.feature_unlocked("travel") and connected and point != game.position:
			var travel := _button(transfer,DemoLocale.text("転送"),func():
				if game.fast_travel(point):
					_facilities_open = false
				_render(),"FastTravel_%d_%d" % [point.x,point.y])
			_compact_facility_button(travel)
			travel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			travel.tooltip_text = DemoLocale.display(game.travel_issue(point))
			travel.disabled = not travel.tooltip_text.is_empty()
		var destination := _row(table,5)
		var register := _item_switch(destination,"FacilityRegister_%d_%d" % [point.x,point.y],
			game.base_name(point),DemoLocale.text("帰還先"),is_return)
		register.text = ""
		register.custom_minimum_size = Vector2(38,28)
		var caption := _label(destination,_settings_text("帰還先","Return") if is_return else "",13,ACCENT)
		caption.name = "FacilityReturnLabel_%d_%d" % [point.x,point.y]
		caption.custom_minimum_size.x = 48
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		register.accessibility_name = DemoLocale.text("%sを帰還先に設定") % DemoLocale.display(game.base_name(point))
		register.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		register.disabled = is_return or not connected or point != game.position
		register.add_theme_icon_override("checked_disabled",register.get_theme_icon("checked"))
		register.add_theme_icon_override("unchecked_disabled",register.get_theme_icon("unchecked"))
		var plain := StyleBoxEmpty.new()
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
			plain.set_content_margin(side,3 if side in [SIDE_LEFT,SIDE_RIGHT] else 5)
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			register.add_theme_stylebox_override(state,plain)
		register.add_theme_color_override("font_disabled_color",ACCENT)
		register.tooltip_text = ""
		register.toggled.connect(func(selected: bool):
			if selected:
				_act(game.register_base))
	if shown == 0:
		_label(list,_settings_text("確保済みノードなし","No secured nodes"),15,MUTED).name = "FacilityBlockEmpty"
	var close := _button(_dialog_actions(panel),DemoLocale.text("閉じる"),_close_facilities,"CloseFacilities")
	_compact_facility_button(close)
	var fit := func():
		var compact := _screen.size.x >= _screen.size.y and shown <= 3
		if current_marker != null:
			current_marker.text = current_marker.tooltip_text if _screen.size.x >= 500.0 else "◆"
		for node_name: Label in node_names:
			node_name.custom_minimum_size.x = minf(ceilf(name_width),maxf(42.0,_screen.size.x-325.0))
		for status: Label in status_cells:
			status.text = status.tooltip_text if _screen.size.x >= 500.0 else ("●" if status.get_theme_color("font_color") == LIME else "○")
		_fit_list_dialog(panel,list,Vector2(COMPACT_WIDTH if compact else WIDTH,540),Vector2(12,18))
	_screen.resized.connect(fit)
	list.minimum_size_changed.connect(fit)
	fit.call()

func _select_facility_block(block: int) -> void:
	_facility_block = block
	_render()
	var tab := _screen.find_child("FacilityBlock_%d" % block,true,false) as Button
	if tab != null:
		tab.grab_focus()

func _compact_facility_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size",13)
	for state: String in ["normal","hover","pressed"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.set_content_margin(SIDE_LEFT,6)
		style.set_content_margin(SIDE_RIGHT,6)
		style.set_content_margin(SIDE_TOP,5)
		style.set_content_margin(SIDE_BOTTOM,5)
		button.add_theme_stylebox_override(state,style)

func _facility_network_usage(title: Label) -> void:
	var used := game.connection_capacity()
	var limit := int(game.capacity_budget().facility)
	var row := _row(title,8)
	row.name = "FacilityNetwork"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	var label := _label(row,DemoLocale.text("ネットワーク"),14,MUTED)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill: Color = CapacityRing.PALETTES[CapacityRing.Layer.OUTER].connected
	var bar := _meter(row,used,limit,fill,8)
	bar.name = "FacilityNetworkUsage"
	bar.custom_minimum_size.x = 42
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_END
	var reading := _label(row,"%d / %d" % [used,limit],14,TEXT)
	reading.name = "FacilityNetworkReading"
	reading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fit := func():
		var available := title.size.x - title.get_minimum_size().x - 16.0
		var minimum := row.get_combined_minimum_size()
		row.offset_left = -clampf(available,minimum.x,236.0)
		row.offset_bottom = -4.0
		row.offset_top = row.offset_bottom - minimum.y
	title.resized.connect(fit)
	fit.call()

func _recruit_name(key: String) -> String:
	var definition: Dictionary = game.data.characters[key]
	var name: String = definition.name
	if not definition.skill.is_empty():
		name += DemoLocale.text("（%s）") % DemoLocale.text(game.data.skills[definition.skill].name)
	return name

func _recruitment() -> void:
	var notice := game.recruitment_notice
	var panel := _overlay(555,0,false,func(): _act(game.dismiss_recruitment))
	panel.get_parent().name = "RecruitmentPanel"
	_label(panel,DemoLocale.text("ユニットが加入"),27,LIME)
	_wrap(panel,DemoLocale.text("%sを確保") % notice.name,16,ACCENT).name = "ConfirmedFacility"
	var row := _row(panel,8)
	_crest(row,notice.recruit,Crest.Kind.UNIT,"JoinedCrest",24)
	var label := _wrap(row,_recruit_name(notice.recruit),19,_identity_name_ink(notice.recruit))
	label.name = "JoinedMember"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(panel,DemoLocale.text("総容量 +%d") % int(notice.capacity_bonus),16,ACCENT).name = "JoinedCapacity"
	var actions := _dialog_actions(panel)
	_button(actions,DemoLocale.text("編成管理を開く"),_open_joined_tactical.bind(notice.recruit),"OpenJoinedLoadout")
	_button(actions,DemoLocale.text("閉じる"),func(): _act(game.dismiss_recruitment),"DismissRecruitment",ButtonRole.PRIMARY)

func _open_joined_tactical(key: String) -> void:
	if not game.dismiss_recruitment():
		return
	if not game.return_alert.is_empty():
		_joined_member_after_return = key
		_render()
		return
	_show_joined_tactical(key)

func _show_joined_tactical(key: String) -> void:
	_editor_return = {"tab":_tab,"source":key,"entry":"recruit"}
	_editor = true
	_member = key
	_tab = "lines"
	_editor_scroll = 0
	_render()
	if is_instance_valid(_coach_overlay):
		return
	var active_button := _screen.find_child("Active_" + key,true,false) as Button
	if active_button != null and not active_button.disabled:
		active_button.grab_focus()
	else:
		_screen.find_child("LinesTab",true,false).grab_focus()

func _draw_cell(parent: Control, point: Vector2i) -> void:
	var known := game.map_visible(point)
	var player := point == game.position
	var near := absi(point.x - game.position.x) + absi(point.y - game.position.y) == 1
	var tile := game.tile_at(point) if known else "?"
	var kind := "unknown"
	var description := DemoLocale.text("未踏")
	match tile:
		"#":
			kind = "wall"
			description = DemoLocale.text("壁 / 通行不可")
		".", "R":
			kind = "trail"
			description = DemoLocale.text("通路")
			if not game.field_log(point).is_empty():
				kind = "field_log"
				description = MapMarkers.STYLE.field_log.name
		"X", "D":
			if game.opened.has(point):
				kind = "trail"
				description = DemoLocale.text("開通済み")
			else:
				kind = "barrier" if tile == "X" else "door"
				description = DemoLocale.text("障害物除去 %d") % game.energy_cost(game.data.debris_cost) if tile == "X" else DemoLocale.text("扉のハック %d") % game.energy_cost(game.data.door_cost)
		"B", "F":
			description = game.base_name(point)
			if point == game.registered_base:
				kind = "return"
				description += DemoLocale.text(" / 帰還先")
			elif game.connected_facilities.has(point):
				kind = "base"
				description += DemoLocale.text(" / 接続済み")
			elif game.owned_facilities.has(point):
				kind = "offline"
				description += DemoLocale.text(" / 確保済み・未接続 / 接続容量 %d") % game.facility_cost(point)
			else:
				kind = "site"
				description += DemoLocale.text(" / 未確保") + _facility_tip(game.facility_offer(point))
		"C":
			var emptied := game.emptied_chests.has(point)
			kind = "trail" if emptied else "crate"
			description = DemoLocale.text("回収済みのアーカイブ") if emptied else MapMarkers.STYLE.crate.name
		"G":
			var rematch := game.encounter_site(point)
			var post := game.guard_post(point)
			kind = "trail" if post.is_empty() and rematch.is_empty() else "ai"
			description = String(rematch.name) if not rematch.is_empty() else (DemoLocale.text("通路") if post.is_empty() else str(game.data.enemies[post.enemy].name))
		"P":
			var emptied := game.emptied_chests.has(point)
			kind = "trail" if emptied else "damaged"
			description = DemoLocale.text("復元済みのアーカイブ") if emptied else DemoLocale.text("破損アーカイブ / 復元")
		"L":
			kind = "admin_key" if game.admin_gate(point) else "locked_passage"
			description = DemoLocale.text("管理者キーが必要") if game.admin_gate(point) else DemoLocale.text("未開通のブロック間ゲート")
		"A":
			var encounter := game.encounter_site(point)
			var inheritance: bool = game.data.has("campaign") and encounter.get("kind") == "final"
			if inheritance:
				kind = "trail"
				description = DemoLocale.text("信号源") if point == _inheritance_point else DemoLocale.text("通路")
			else:
				kind = "trail" if encounter.is_empty() else "ai"
				description = (DemoLocale.text("戦闘済み") if encounter.is_empty() else encounter.name) if game.data.has("campaign") else DemoLocale.text("旧人類 AI")
	if game.admin_gate(point) and known and tile != "L":
		kind = "admin_entrance"
		description = DemoLocale.text("管理者ゲート / 開通済み")
	elif known and game.admin_link(point) != null:
		kind = "admin_entrance"
		description = DemoLocale.text("本編への転送点")
	if player:
		kind = "current"
		description = DemoLocale.text("現在地 / ") + description
	elif near and tile in [".","R","B","F","C","A","G"]:
		description += DemoLocale.text(" / 移動 %d") % game.move_cost()
	var warp := not near and game.developer_destination(point)
	if warp:
		description += DemoLocale.text(" / 任意移動")
	var appearance: Dictionary = MapMarkers.STYLE[kind]
	var fill: Color = MAP_FOG_FILL if kind == "unknown" else appearance.fill
	var color: Color = appearance.ink
	var cell := Button.new()
	cell.name = "Tile_%d_%d" % [point.x,point.y]
	cell.text = appearance.get("glyph","")
	cell.accessibility_name = DemoLocale.display(description)
	cell.custom_minimum_size = Vector2.ONE*_map_edge
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if near or player or warp else Control.CURSOR_ARROW
	cell.add_theme_font_size_override("font_size",22)
	var border := (LIME if player else ACCENT) if near and tile != "#" or player else Color("#212931")
	cell.add_theme_stylebox_override("normal",_style(fill,border,3))
	cell.add_theme_stylebox_override("disabled",_style(fill,border,3))
	cell.add_theme_stylebox_override("hover",_style(fill.lightened(0.13),color,3))
	cell.add_theme_stylebox_override("pressed",_style(fill.darkened(0.16),color,3))
	cell.add_theme_color_override("font_color",color)
	cell.add_theme_color_override("font_disabled_color",color)
	cell.add_theme_color_override("font_hover_color",color)
	cell.add_theme_color_override("font_pressed_color",color)
	cell.add_theme_color_override("font_focus_color",color)
	cell.disabled = not _map_cell_usable(point,tile)
	cell.pressed.connect(_tile.bind(point))
	parent.add_child(cell)
	MapMarkers.add_symbol(cell,kind,TILE_SYMBOL_EDGE)

func _can_confirm_encounter() -> bool:
	return (not game.encounter_site(game.position).is_empty() or not game.guard_post(game.position).is_empty()) and game.can_edit("line")

func _show_block_intro() -> void:
	var body := _story_layer("BlockIntro",640.0)
	_story_copy(body,String(_block_intro.title),30,48,TEXT)
	_story_copy(body,String(_block_intro.detail),20,38,MUTED).name = "BlockIntroText"
	var done := _story_continue(body,func():
		_block_intro.clear()
		_render(),"CloseBlockIntro")
	done.grab_focus()

func _campaign_notice() -> void:
	if bool(game.story_notice.get("ai_defeat",false)):
		var aftermath := _story_layer("CampaignNotice",680.0)
		_story_copy(aftermath,String(game.story_notice.title),28,46,TEXT).name = "AiDefeatTitle"
		_story_copy(aftermath,String(game.story_notice.detail),20,38,MUTED).name = "AiDefeatDetail"
		var receipt: Dictionary = game.story_notice.receipt
		if not receipt.is_empty():
			var reward := _column(aftermath,7)
			_story_copy(reward,DemoLocale.text(String(receipt.title)),16,33,ACCENT)
			_story_copy(reward,DemoLocale.display(String(receipt.detail)),16,31,MUTED)
		_story_continue(aftermath,func(): _act(game.dismiss_story),"CloseCampaignNotice").grab_focus()
		return
	if game.story_notice.has("capacity_bonus"):
		var log_body := _story_layer("CampaignNotice",640.0)
		_story_copy(log_body,String(game.story_notice.title),28,46,TEXT)
		_story_copy(log_body,String(game.story_notice.detail),20,38,MUTED)
		var bonus := int(game.story_notice.capacity_bonus)
		_story_copy(log_body,DemoLocale.text("総容量  +%d") % bonus,16,32,ACCENT).name = "FieldLogCapacity"
		_story_continue(log_body,func(): _act(game.dismiss_story),"CloseCampaignNotice").grab_focus()
		return
	var question: String = game.story_notice.get("question","")
	if not question.is_empty():
		var body := _story_layer("CampaignNotice",680.0)
		_story_copy(body,question,25,43,TEXT).name = "BlockQuestion"
		var progress := _column(body,7)
		_story_copy(progress,String(game.story_notice.title),16,33,ACCENT)
		_story_copy(progress,String(game.story_notice.get("gate_detail",game.story_notice.detail)),16,31,MUTED).name = "CampaignProgressDetail"
		var unlock := String(game.story_notice.get("unlock",""))
		if not unlock.is_empty():
			var receipt := _column(body,5)
			var analysis := String(game.story_notice.get("unlock_analysis",""))
			if not analysis.is_empty():
				_story_copy(receipt,analysis,16,31,MUTED).name = "CampaignUnlockAnalysis"
			_story_copy(receipt,unlock,18,33,LIME).name = "CampaignUnlockDetail"
		_story_continue(body,func(): _act(game.dismiss_story),"CloseCampaignNotice").grab_focus()
		return
	var panel := _overlay(560,0)
	panel.get_parent().name = "CampaignNotice"
	_label(panel,game.story_notice.title,25,TEXT)
	_wrap(panel,game.story_notice.detail,16,MUTED)
	var actions := _dialog_actions(panel)
	_button(actions,"OK",func(): _act(game.dismiss_story),"CloseCampaignNotice",ButtonRole.PRIMARY).grab_focus()

func _forced_return() -> void:
	var alert := game.return_alert
	var panel := _overlay(440,0,false,_dismiss_return_alert)
	_label(panel,DemoLocale.text("自動帰還"),27,LIME)
	_wrap(panel,alert.reason,17,TEXT).name = "ForcedReturnReason"
	if alert.needed > 0:
		_label(panel,DemoLocale.text("必要 %d   ·   残り %d") % [alert.needed,alert.available],15,AMBER).name = "ForcedReturnBudget"
	_wrap(panel,DemoLocale.text("帰還先  %s") % game.base_name(alert.destination),16,ACCENT).name = "ForcedReturnDestination"
	_button(_dialog_actions(panel),DemoLocale.text("確認"),_dismiss_return_alert,"DismissReturn",ButtonRole.PRIMARY)

func _dismiss_return_alert() -> void:
	game.dismiss_return_alert()
	var joined := _joined_member_after_return
	_joined_member_after_return = ""
	if not joined.is_empty():
		_show_joined_tactical(joined)
	else:
		_render()

func _pickup() -> void:
	var panel := _overlay(760,425)
	_label(panel,MapMarkers.STYLE.crate.name,27,TEXT).name = "ArchiveTitle"
	_compute_reward(panel)
	var count := _reward_count(panel)
	var list := _scroll(panel)
	list.get_parent().name = "LootScroll"
	_reward_rows(list,count)
	_reward_actions(panel,"ConfirmLoot")

func _compute_reward(parent: Control) -> void:
	if game.compute_pending <= 0:
		return
	var received := game.compute_claimable()
	var title := DemoLocale.text("演算資源 +%d") % received if received > 0 else DemoLocale.text("演算資源は上限に到達")
	if 0 < received and received < game.compute_pending:
		title += DemoLocale.text("（上限まで）")
	_label(parent,title,15,LIME).name = "ComputeReward"

func _reward_count(parent: Control) -> Label:
	if _loot_selection.size() != game.loot.size():
		_loot_selection.resize(game.loot.size())
		_loot_selection.fill(true)
	var count := _label(parent,_reward_count_text(),16,ACCENT)
	count.name = "LootCount"
	return count

func _reward_count_text() -> String:
	if game.loot.is_empty():
		return DemoLocale.text("獲得候補なし")
	return DemoLocale.text("獲得候補 %d 個中 %d 個を取得予定") % [game.loot.size(),_loot_selection.count(true)]

func _reward_rows(list: Control, count: Label) -> void:
	var order := Collections.module_positions(game.data)
	var indices := range(game.loot.size())
	indices.sort_custom(func(a: int,b: int) -> bool:
		var left: int = order[game.loot[a]]
		var right: int = order[game.loot[b]]
		return a < b if left == right else left < right)
	for index: int in indices:
		var item: Dictionary = game.data.items[game.loot[index]]
		var card := _card(list,PANEL,EDGE,7)
		var row := _row(card,10)
		var description := _column(row,1)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wrap(description,item.name,17,TEXT).name = "LootItem_%d" % index
		_wrap(description,DemoLocale.text("%s  ·  %s  ·  容量 %d") % [_module_kind(item),_effect_note(item),item.cost],
			14,MUTED).name = "LootEffect_%d" % index
		var choice := _item_switch(row,"LootChoice_%d" % index,item.name,DemoLocale.text("取得"),_loot_selection[index])
		choice.toggled.connect(_choose_reward.bind(index,choice,count))

func _item_switch(parent: Control, identifier: String, item: String, verb: String, selected: bool) -> CheckButton:
	var choice := CheckButton.new()
	choice.name = identifier
	choice.custom_minimum_size = Vector2(104,38)
	choice.accessibility_name = DemoLocale.text("%sを%s") % [DemoLocale.display(item),verb]
	choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	choice.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	choice.add_theme_stylebox_override("normal",_style(LIFT,Color.TRANSPARENT,5,0,9))
	choice.add_theme_stylebox_override("pressed",_style(INK,Color.TRANSPARENT,5,0,9))
	choice.add_theme_stylebox_override("hover",_style(LIFT.lightened(0.09),Color.TRANSPARENT,5,0,9))
	choice.add_theme_stylebox_override("hover_pressed",_style(INK.lightened(0.09),Color.TRANSPARENT,5,0,9))
	parent.add_child(choice)
	_refresh_item_switch(choice,selected,verb)
	return choice

func _refresh_item_switch(choice: CheckButton, selected: bool, verb: String) -> void:
	choice.set_pressed_no_signal(selected)
	choice.text = verb if selected else ""
	choice.tooltip_text = DemoLocale.text("%s予定") % verb if selected else (DemoLocale.text("見送り予定") if verb == DemoLocale.text("取得") else DemoLocale.text("破棄しない"))

func _choose_reward(keep: bool, index: int, choice: CheckButton, count: Label) -> void:
	_loot_selection[index] = keep
	_refresh_item_switch(choice,keep,DemoLocale.text("取得"))
	count.text = _reward_count_text()
	_update_reward_space()

func _reward_actions(parent: Control, confirm_id: String, stacked := false) -> void:
	var footer := parent if stacked else _row(parent,8)
	var hint := _wrap(footer,"",14,MUTED)
	hint.name = "RewardSpace"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var actions := _row(footer,8) if stacked else footer as HBoxContainer
	if stacked:
		actions.alignment = BoxContainer.ALIGNMENT_END
		hint.visible = not game.loot.is_empty()
	if not game.loot.is_empty():
		_button(actions,DemoLocale.text("予備品を整理"),_open_storage,"RewardStorage").disabled = game.reserve_count() == 0
		_button(actions,DemoLocale.text("全取得"),_confirm_rewards.bind(true),"ClaimAllLoot").custom_minimum_size.x = 96
	_button(actions,DemoLocale.text("次へ"),_confirm_rewards,confirm_id,ButtonRole.PRIMARY).custom_minimum_size.x = 96
	_update_reward_space()

func _update_reward_space() -> void:
	var all := _screen.find_child("ClaimAllLoot",true,false) as Button
	if all == null:
		return
	var next := _screen.find_child("ConfirmLoot",true,false) as Button
	if next == null:
		next = _screen.find_child("ContinueBattle",true,false) as Button
	var message := _screen.find_child("RewardSpace",true,false) as Label
	var selected_issue := game.reserve_issue(_loot_selection.count(true))
	var all_issue := game.reserve_issue(game.loot.size())
	var guidance := selected_issue
	if guidance.is_empty() and not all_issue.is_empty():
		guidance = DemoLocale.text("全取得には %d 枠必要") % game.loot.size()
	message.text = DemoLocale.text("ストレージの空き %d / %d 枠") % [game.reserve_free(),game.reserve_limit()]
	if not guidance.is_empty():
		message.text += "\n" + guidance
	message.add_theme_color_override("font_color",AMBER if not all_issue.is_empty() else MUTED)
	all.disabled = not all_issue.is_empty()
	all.tooltip_text = all_issue
	next.disabled = not selected_issue.is_empty()
	next.tooltip_text = selected_issue

func _confirm_rewards(all := false) -> void:
	var confirmed := game.confirm_all_loot() if all else game.confirm_loot(_loot_selection)
	if confirmed:
		_loot_selection.clear()
		_paused = false
	_render()

func _open_storage() -> void:
	_organize = true
	if _reserve_family.is_empty():
		_reserve_family = _parts_family
	_discard_ids.clear()
	_render()

func _close_storage_step() -> void:
	if not _discard_ids.is_empty():
		_discard_ids.clear()
	else:
		_organize = false
	_render()

func _storage() -> void:
	var panel := _overlay(800,0,false,_close_storage_step)
	var box := panel.get_parent() as PanelContainer
	box.name = "ReservePanel"
	var fit := func():
		var portrait := _screen.size.x < _screen.size.y
		var preferred := Vector2(1040,760) if portrait else Vector2(800,500)
		var available := _screen.size - Vector2(PAGE_MARGIN.x*2,OVERLAY_VERTICAL_INSET*2)
		box.custom_minimum_size = preferred.min(available)
	_screen.resized.connect(fit)
	fit.call()
	var title := _label(panel,DemoLocale.text("予備品の整理"),24,TEXT)
	_fit_orientation_control(title,35,51,24,32)
	var storage := _label(panel,DemoLocale.text("ストレージ %d / %d  ·  空き %d 枠") % [game.reserve_count(),game.reserve_limit(),game.reserve_free()],16,LIME)
	_fit_orientation_control(storage,24,36,16,24)
	var names := Collections.module_family_names(game.data)
	var grouped := {}
	for item: Dictionary in _ordered_module_instances(game.inventory):
		if item.owner.is_empty():
			var family := Collections.module_family(game.data.items[item.key],names)
			var entries: Array = grouped.get_or_add(family,[])
			entries.append(item)
	var families: Array[String] = []
	for family: String in names:
		if grouped.has(family):
			families.append(family)
	var navigation_host: HBoxContainer
	if not families.is_empty():
		if not grouped.has(_reserve_family):
			_reserve_family = families[0]
		navigation_host = _row(panel,0)
	var items := _scroll(panel)
	var footer := _row(panel,8)
	var target := _wrap(footer,"",15,AMBER)
	target.name = "DiscardTarget"
	target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var confirm := _button(footer,DemoLocale.text("この個体を破棄"),_discard_confirm,"ConfirmDiscard",ButtonRole.DANGER)
	var close := _button(footer,DemoLocale.text("閉じる"),_close_storage_step,"CloseStorage")
	_fit_orientation_control(target,25,44,15,23)
	_fit_orientation_control(confirm,38,58,15,23)
	_fit_orientation_control(close,38,58,15,23)
	var choices := {}
	var lists := {}
	for family: String in families:
		var group := _column(items,7)
		group.visible = family == _reserve_family
		lists[family] = group
		var entries: Array = grouped[family]
		var widths := _part_parameter_widths(entries)
		var common := _reserve_common_fields(entries)
		if not common.is_empty():
			var profile := _wrap(group,_format_module_fixed_fields(common),14,MUTED)
			profile.name = "ReserveProfile_" + family
			_fit_orientation_control(profile,21,31,14,20)
		for item: Dictionary in entries:
			var choice := _reserve_row(group,item,widths,common)
			if not choice.disabled:
				choices[item.id] = {"button":choice,"title":game.module_name(item)}
				choice.toggled.connect(_choose_discard.bind(item.id,choices,target,confirm,close))
	if navigation_host != null:
		var scroll := items.get_parent() as ScrollContainer
		var nav := _module_navigation(navigation_host,names,grouped,_reserve_family,_reserve_family_memory,"Reserve")
		nav.family_changed.connect(func(family: String):
			lists[_reserve_family].hide()
			_reserve_family = family
			lists[_reserve_family].show()
			scroll.scroll_vertical = 0)
	else:
		_label(items,DemoLocale.text("なし"),14,MUTED)
	_review_discard(choices,target,confirm,close)

func _reserve_common_fields(entries: Array) -> Dictionary:
	var common := _module_fixed_fields(game.module_values(entries[0]))
	for index in range(1,entries.size()):
		var fields := _module_fixed_fields(game.module_values(entries[index]))
		for key: String in common.keys():
			if common[key] != fields.get(key):
				common.erase(key)
	return common

func _reserve_row(parent: Control, item: Dictionary, widths: Dictionary, common: Dictionary) -> CheckButton:
	var description := _column(parent,2)
	var heading := _row(description,PART_COLUMN_GAP)
	var title := _aligned_module_instance(item)
	var name_label := _wrap(heading,title,16,TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit_orientation_control(name_label,24,36,16,24)
	var module := game.module_values(item)
	var values := _part_parameters(module)
	if values.has("PowerBase"):
		var attack := _part_weapon_power_cell(heading,item.id,values,widths,TEXT)
		attack.name = "ReserveAttack_%d" % item.id
		for cell in attack.get_children():
			_fit_orientation_control(cell,24,36,13,22)
		var success := _part_cell(heading,"Success",item.id,values.Success,widths.Success,TEXT)
		success.name = "ReserveSuccess_%d" % item.id
		success.autowrap_mode = TextServer.AUTOWRAP_OFF
		_fit_orientation_control(success,24,36,13,22)
	elif values.has("Power"):
		var defense := _part_cell(heading,"Power",item.id,values.Power,widths.Power,TEXT)
		defense.name = "ReservePower_%d" % item.id
		defense.autowrap_mode = TextServer.AUTOWRAP_OFF
		_fit_orientation_control(defense,24,36,13,22)
	var summary := _label(heading,"%s  ·  %s" % [values.Effect,values.Capacity],14,MUTED)
	summary.name = "ReserveOverview_%d" % item.id
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fit_orientation_control(summary,24,36,14,20)
	var fields := _module_fixed_fields(module)
	for key: String in common:
		fields.erase(key)
	if not fields.is_empty():
		var detail := _wrap(description,_format_module_fixed_fields(fields),14,MUTED)
		detail.name = "ReserveVariant_%d" % item.id
		_fit_orientation_control(detail,21,31,14,20)
	var choice := _item_switch(heading,"Discard_%d" % item.id,title,DemoLocale.text("破棄"),_discard_ids.has(item.id))
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fit_orientation_control(choice,38,58,15,22)
	if game.cluster_uses_module(item.id):
		choice.disabled = true
		choice.text = DemoLocale.text("別のClusterで使用中")
		choice.tooltip_text = choice.text
		choice.accessibility_name = title + "　" + choice.text
	return choice

func _choose_discard(selected: bool, id: int, choices: Dictionary, target: Label, confirm: Button, close: Button) -> void:
	if selected:
		if not _discard_ids.has(id):
			_discard_ids.append(id)
	else:
		_discard_ids.erase(id)
	_review_discard(choices,target,confirm,close)

func _review_discard(choices: Dictionary, target: Label, confirm: Button, close: Button) -> void:
	for id in choices:
		_refresh_item_switch(choices[id].button,_discard_ids.has(id),DemoLocale.text("破棄"))
	var count := _discard_ids.size()
	target.text = ""
	if count == 1:
		target.text = DemoLocale.text("%s を破棄する") % DemoLocale.display(choices[_discard_ids[0]].title)
	elif count > 1:
		target.text = DemoLocale.text("%d 個を破棄する") % count
	confirm.text = DemoLocale.text("選択した品を破棄" if count > 1 else "この個体を破棄")
	confirm.disabled = count == 0
	close.text = DemoLocale.text("選択を解除") if count > 0 else DemoLocale.text("閉じる")

func _discard_confirm() -> void:
	game.discard_reserves(_discard_ids)
	_discard_ids.clear()
	_render()

func _effect_value(value: String, field: String, highlighted: String) -> String:
	return "[color=#%s]%s[/color]" % [LIME.to_html(false),value] if field == highlighted else value

func _module_fixed_note(item: Dictionary, color_values := false) -> String:
	if item.has("support"):
		return DemoLocale.text(item.support.label)
	return _format_module_fixed_fields(_module_fixed_fields(item),color_values)

func _module_fixed_fields(item: Dictionary) -> Dictionary:
	if item.has("weapon"):
		var weapon: Dictionary = item.weapon
		var scope: String = {"row":DemoLocale.text("横一列"),"column":DemoLocale.text("縦一列")}.get(weapon.get("pattern",""),DemoLocale.text("単体"))
		return {"属性":Modules.ATTRIBUTES[weapon.attribute],"範囲":scope,"回数":str(int(weapon.hits))}
	if item.has("armor_attribute"):
		return {"対属性":Modules.ATTRIBUTES[item.armor_attribute]}
	if item.has("support"):
		return {"効果":item.support.label}
	return {}

func _format_module_fixed_fields(fields: Dictionary, color_values := false) -> String:
	var parts := PackedStringArray()
	for label: String in fields:
		var value := DemoLocale.text(String(fields[label]))
		if color_values:
			value = "[color=#%s]%s[/color]" % [MODULE_PROFILE_VALUE.to_html(false),value]
		parts.append("%s: %s" % [DemoLocale.text(label),value])
	return DemoLocale.text("・").join(parts)

func _module_kind(item: Dictionary) -> String:
	if item.kind == "gear" and item.stat == "power":
		return DemoLocale.text("武器")
	if item.kind == "gear" and item.stat == "armor":
		return DemoLocale.text("防具")
	if item.kind == "gear" and item.stat == "accuracy":
		return DemoLocale.text("サポート")
	var skill: Dictionary = game.data.skills.get(item.get("value",""),{})
	return DemoLocale.text("サポート") if item.has("support") or skill.get("effect") == "shield" else KIND[item.kind]

func _weapon_effect_value(item: Dictionary, highlighted := "") -> String:
	var name := _effect_value(DemoLocale.text(Modules.STATUS_NAMES.get(str(item.get("effect","")),"なし")),"effect",highlighted)
	if int(item.get("effect_bonus",0)) > 0:
		name += _effect_value(" +%d" % item.effect_bonus,"effect_bonus",highlighted)
	return name

func _module_attack_penalty_note(item: Dictionary) -> String:
	var penalty := int(item.get("attack_hit_penalty",0))
	return " · " + (DemoLocale.text("命中 −%dpt") % penalty) if penalty > 0 else ""

func _effect_note(item: Dictionary, highlighted := "", compact := false) -> String:
	if item.has("support"):
		return (DemoLocale.text("効果量 %s") % _effect_value("%+d" % int(item.amount),"amount",highlighted)) + _module_attack_penalty_note(item)
	if item.kind == "skill":
		var skill: Dictionary = game.data.skills[item.value]
		var power := int(skill.power)+int(item.get("skill_power_bonus",0))
		var power_label := _effect_value(str(power),"skill_power_bonus",highlighted)
		var effect := DemoLocale.text("威力 %s") % power_label
		if skill.effect == "cleanse":
			var status := DemoLocale.text(Modules.STATUS_NAMES.get(skill.get("status",""),"状態"))
			effect = DemoLocale.text("%s解除 · エネルギー %d") % [status,Combat.trigger_cost(game.data,"skill:"+str(item.value))]
			if skill.get("restore_hp",false):
				effect += " · " + (DemoLocale.text("回復 %d") % power)
		elif skill.effect == "shield":
			var status := DemoLocale.text(Modules.STATUS_NAMES[skill.status])
			effect = DemoLocale.text("%sを遮断 · エネルギー %d") % [status,skill.cost]
		elif skill.effect in ["heal","revive"]:
			effect = DemoLocale.text("%s %s · エネルギー %d") % [DemoLocale.text("蘇生") if skill.effect == "revive" else DemoLocale.text("回復"),power_label,skill.cost]
		if not compact:
			effect = "%s  ·  %s" % [skill.name,effect]
		return effect
	var value := _effect_value("+%d" % int(item.value),"value",highlighted)
	if item.stat == "accuracy":
		return DemoLocale.text("武器成功率 %spt") % value
	if item.kind == "gear":
		if item.stat == "power":
			return DemoLocale.text("攻撃 %s · 効果 %s") % [value,_weapon_effect_value(item,highlighted)]
		if item.stat == "armor":
			var resistance := str(item.get("resistance",""))
			return DemoLocale.text("防御 %s · 耐性 %s") % [value,Modules.effect_name(resistance)]
		return DemoLocale.text("補助 %s %s") % [DemoLocale.text(STAT[item.stat]),value]
	return ("%s %s" % [DemoLocale.text(STAT[item.stat]),value]) + _module_attack_penalty_note(item)

func _loadout() -> void:
	var panel := _overlay(1060,645,false,_close_editor)
	panel.get_parent().name = "LoadoutPanel"
	_label(panel,DemoLocale.text("編成管理"),26,TEXT)
	var line := _row(panel,8)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party := _card(line,PANEL,EDGE,12)
	party.get_parent().custom_minimum_size.x = 232
	_button(party,DemoLocale.text("ユニット配置"),_open_unit_formation,"OpenUnitFormation").disabled = not game.can_edit("formation")
	_label(party,DemoLocale.text("ユニット   %d / %d") % [game.active.size(),game.data.max_party],17,ACCENT)
	var roster := party
	if game.recruited.size() > 3:
		roster = _scroll(party,_roster_scroll)
		var roster_view := roster.get_parent() as ScrollContainer
		roster_view.name = "RosterScroll"
		roster_view.get_v_scroll_bar().value_changed.connect(func(value: float): _roster_scroll = int(value))
	for index in game.recruited.size():
		var key: String = game.recruited[index]
		if index > 0:
			var divider := HSeparator.new()
			divider.name = "RosterDivider_" + key
			var line_style := StyleBoxLine.new()
			line_style.color = Color("#242d34")
			line_style.grow_begin = 0.0
			line_style.grow_end = 0.0
			line_style.thickness = 1
			divider.add_theme_stylebox_override("separator",line_style)
			roster.add_child(divider)
		_member_card(roster,key)
	var middle := _column(line,9)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_character(middle)
	var tabs := _row(middle,8)
	_loadout_tab(tabs,"モジュール","parts","PartsTab")
	_loadout_tab(tabs,"タクティカル","lines","LinesTab")
	_loadout_storage_bar(tabs)
	if not game.notice.is_empty():
		_label(middle,game.notice,15,AMBER).name = "Notice"
	match _tab:
		"parts": _parts(middle)
		_: _protocols(middle)
	_button(_dialog_actions(panel),DemoLocale.text("閉じる"),_close_editor,"CloseLoadout")

func _loadout_tab(parent: Control, title: String, tab: String, identifier: String) -> void:
	var button := _button(parent,DemoLocale.text(title),_switch_tab.bind(tab),identifier)
	var selected := _tab == tab
	var affected := _unavailable_protocol_units() if tab == "lines" else PackedStringArray()
	if not selected and affected.is_empty():
		return
	for state in ["normal","hover","pressed"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if selected:
			style.bg_color = style.bg_color.lightened(0.105)
		if not affected.is_empty():
			_set_tactical_warning_border(style)
		button.add_theme_stylebox_override(state,style)
	if not affected.is_empty():
		var focus := button.get_theme_stylebox("focus").duplicate() as StyleBoxFlat
		_set_tactical_warning_border(focus)
		button.add_theme_stylebox_override("focus",focus)
		button.add_theme_stylebox_override("hover_pressed",button.get_theme_stylebox("pressed"))
		var reason := DemoLocale.text("使用不可のプロトコル：%s") % DemoLocale.text("、").join(affected)
		button.tooltip_text = reason
		button.accessibility_name = button.text + "　" + reason

func _unavailable_protocol_units() -> PackedStringArray:
	var affected := PackedStringArray()
	for unit: String in game.recruited:
		var lines: Array = game.protocols.get(unit,[])
		if lines.is_empty():
			continue
		var actions := game.available_actions(unit)
		if lines.any(func(line): return not actions.has(line.action)):
			affected.append(game.data.characters[unit].name)
	return affected

func _set_tactical_warning_border(style: StyleBoxFlat) -> void:
	style.border_color = TACTICAL_WARNING_BORDER
	style.set_border_width_all(2)

func _loadout_storage_bar(toolbar: HBoxContainer) -> void:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toolbar.add_child(spacer)
	_add_affinity_diagram(spacer,true)

	var reading := _row(toolbar,9)
	reading.name = "LoadoutUsage"
	reading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title := _label(reading,DemoLocale.text(Capacity.LABELS.storage),13,MUTED)
	title.name = "LoadoutStorageTitle"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fit_orientation_control(title,16,25,13,20)
	var meter := _row(reading,12)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := ColorRect.new()
	bar.name = "LoadoutStorageBar"
	bar.color = ResourceAllocationFlow.FREE_BAND
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_child(bar)
	var resize := func():
		bar.custom_minimum_size = Vector2(248 if _tab == "parts" else 332,14) if _screen.size.y > _screen.size.x else Vector2(248,8)
	_screen.resized.connect(resize)
	resize.call()

	var total := int(game.capacity_budget().storage)
	var amounts := game.module_usage()
	amounts["stored"] = int(game.storage_usage().stock)
	var used := Capacity.total(amounts)
	amounts["empty"] = maxi(0,total-used)
	var palette: Dictionary = CapacityRing.PALETTES[CapacityRing.Layer.MODULES].merged({
		"stored":CapacityRing.PALETTES[CapacityRing.Layer.OUTER].stored,
		"empty":ResourceAllocationFlow.FREE_BAND,
	})
	var description := PackedStringArray()
	var offset := 0
	var boundaries: Array[float] = []
	for kind: String in Capacity.MODULE_USES + ["stored","empty"]:
		var amount := int(amounts[kind])
		description.append("%s %d" % [DemoLocale.text(Capacity.LABELS[kind]),amount])
		if amount <= 0 or offset >= total:
			continue
		if offset > 0:
			boundaries.append(float(offset)/total)
		var end := mini(total,offset+amount)
		var segment := ColorRect.new()
		segment.name = "LoadoutStorage_"+kind
		segment.color = palette[kind]
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(segment)
		segment.anchor_left = float(offset)/total
		segment.anchor_right = float(end)/total
		segment.anchor_bottom = 1.0
		segment.offset_left = 0.0
		segment.offset_right = 0.0
		segment.offset_top = 0.0
		segment.offset_bottom = 0.0
		offset = end
	# 区切りは容量幅に足さず、隣接する色の境界の上だけに置く。
	for index in boundaries.size():
		var divider := ColorRect.new()
		divider.name = "LoadoutStorageDivider_%d" % index
		divider.color = INK
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(divider)
		divider.anchor_left = boundaries[index]
		divider.anchor_right = boundaries[index]
		divider.anchor_bottom = 1.0
		divider.offset_left = -0.5
		divider.offset_right = 0.5
		divider.offset_top = 0.0
		divider.offset_bottom = 0.0
	var numbers := _label(meter,"%d / %d" % [used,total],13,TEXT)
	numbers.name = "LoadoutStorageReading"
	numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	numbers.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fit_orientation_control(numbers,16,25,13,20)
	_reserve_reading_width(numbers,"000 / 000")
	bar.accessibility_name = "%s %d: %s" % [DemoLocale.text(Capacity.LABELS.storage),total,", ".join(description)]

func _open_unit_formation() -> void:

	if not game.can_edit("formation"):
		return
	_formation_open = true
	_formation_draft = game.ally_formation()
	_formation_selected = ""
	_render()

func _close_unit_formation() -> void:
	_formation_open = false
	_formation_draft.clear()
	_formation_selected = ""
	_render()
	_screen.find_child("OpenUnitFormation",true,false).grab_focus()

func _apply_unit_formation() -> void:
	if game.apply_ally_formation(_formation_draft):
		_close_unit_formation()

func _unit_formation() -> void:
	var portrait := _formation_is_portrait()
	var zoom := 3 if portrait else 1
	var panel := _overlay(0,0,false,_close_unit_formation) if portrait else _overlay(430,408,false,_close_unit_formation)
	var shell := panel.get_parent() as PanelContainer
	shell.name = "UnitFormationPanel"
	if portrait:
		shell.custom_minimum_size = Vector2(1040,1080)
		shell.add_theme_stylebox_override("panel",_style(DIALOG_FILL,DIALOG_EDGE,14,1,48))
		panel.add_theme_constant_override("separation",28)
	_screen.resized.connect(_refresh_formation_orientation.bind(portrait))
	_label(panel,DemoLocale.text("ユニット配置"),20 * zoom if portrait else 26,TEXT)
	var hint := _label(panel,DemoLocale.text("ユニットを選んで配置を変更") if _formation_selected.is_empty() else DemoLocale.text("光るマスへ移動／別のユニットと入れ替え"),(14 if portrait else 16) * zoom,MUTED)
	hint.name = "FormationHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if game.data.has("weapon_families"):
		var ranks := _wrap(panel,DemoLocale.text("後衛：左寄せ　前衛：右寄せ") + "\n"
			+ DemoLocale.text("後衛の武器ダメージ −%d%%") % Formation.ALLY_REAR_WEAPON_PENALTY + "\n"
			+ DemoLocale.text("前衛が生存中、後衛への単体攻撃ダメージ −%d%%") % Formation.ALLY_REAR_COVER_REDUCTION,
			13 * zoom,MUTED)
		ranks.name = "FormationRankHint"
		ranks.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var stage := CenterContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(stage)
	var board := _card(stage,PANEL,EDGE,8)
	var edge := 110 if portrait else EDIT_FORMATION_EDGE
	var grid := _formation_grid(board,Formation.ALLY_SIZE,edge,"UnitFormationGrid")
	var field := grid.get_parent() as Control
	var pitch := edge + BATTLE_CELL_GAP
	var targets: Array[Vector2i] = []
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	# 家紋の中心は4マスのすき間にあるため、盤面でも押下を受け付ける。
	field.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			var cell := Vector2i((event.position / float(pitch)).floor())
			var tile := grid.get_node_or_null("FormationTile_%d_%d" % [cell.x,cell.y]) as Button
			if tile != null and not tile.disabled:
				_pick_formation_cell(cell)
	)
	for y in Formation.ALLY_SIZE.y:
		for x in Formation.ALLY_SIZE.x:
			var cell := Vector2i(x,y)
			var occupant := Formation.ally_at(_formation_draft,cell)
			var draft := Formation.ally_move(_formation_draft,_formation_selected,cell)
			var tile := _button(grid,"",_pick_formation_cell.bind(cell),"FormationTile_%d_%d" % [x,y])
			tile.custom_minimum_size = Vector2.ONE * edge
			tile.disabled = occupant.is_empty() and draft.is_empty()
			tile.add_theme_stylebox_override("disabled",_style(INK,EDGE,2))
			tile.add_theme_stylebox_override("normal",_style(INK,EDGE,2))
			tile.add_theme_stylebox_override("hover",_style(LIFT,DIALOG_EDGE,2))
			tile.add_theme_stylebox_override("pressed",_style(LIFT,DIALOG_EDGE,2))
			if not occupant.is_empty():
				tile.tooltip_text = DemoLocale.text(game.data.characters[occupant].name)
			if not draft.is_empty():
				targets.append(cell)
	for key in game.active:
		_formation_emblem(field,_formation_draft[key],pitch,key,Crest.Kind.UNIT,
			"EditFormationCrest_" + key,EDIT_FORMATION_CREST_EDGE * zoom,true,key == _formation_selected)
	for cell in targets:
		var mark := Panel.new()
		mark.name = "FormationTarget_%d_%d" % [cell.x,cell.y]
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2(cell) * pitch + Vector2.ONE * (5 * zoom)
		mark.size = Vector2(8,8) * zoom
		mark.add_theme_stylebox_override("panel",_style(ACCENT,ACCENT,3,0))
		field.add_child(mark)
	var actions := _dialog_actions(panel)
	var apply := _button(actions,DemoLocale.text("適用"),_apply_unit_formation,"ApplyUnitFormation",ButtonRole.PRIMARY)
	apply.disabled = _formation_draft == game.ally_formation()
	var close := _button(actions,DemoLocale.text("閉じる"),_close_unit_formation,"CloseUnitFormation")
	if portrait:
		actions.add_theme_constant_override("separation",24)
		for action in [apply,close]:
			action.custom_minimum_size = Vector2(213,134)
			action.add_theme_font_size_override("font_size",44)

func _formation_is_portrait() -> bool:
	var dimensions := get_viewport_rect().size
	return dimensions.x < dimensions.y

func _refresh_formation_orientation(was_portrait: bool) -> void:
	if _formation_open and was_portrait != _formation_is_portrait():
		_render.call_deferred()

func _pick_formation_cell(cell: Vector2i) -> void:
	var occupant := Formation.ally_at(_formation_draft,cell)
	var target: Vector2i = _formation_draft[occupant] if not occupant.is_empty() and occupant != _formation_selected else cell
	var moved := Formation.ally_move(_formation_draft,_formation_selected,target)
	if not moved.is_empty():
		_formation_draft = moved
		_formation_selected = ""
	else:
		_formation_selected = "" if _formation_selected == occupant else occupant
	_render()
	_screen.find_child("FormationTile_%d_%d" % [cell.x,cell.y],true,false).grab_focus()

func _member_card(parent: Control, key: String) -> void:
	var member := _column(parent,3)
	member.name = "RosterEntry_" + key
	member.mouse_filter = Control.MOUSE_FILTER_PASS
	member.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_enable_roster_row_selection(member,key)
	if key == _member:
		member.draw.connect(func(): member.draw_rect(Rect2(Vector2.ZERO,member.size),ROSTER_SELECTED_BG))
		member.resized.connect(member.queue_redraw)
		var mark := Line2D.new()
		mark.name = "RosterSelection_" + key
		mark.default_color = ROSTER_SELECTED_MARK
		mark.width = 0.9
		mark.antialiased = true
		member.add_child(mark)
		var fit_mark := func():
			# 行の左余白に描き、紋やユニット名の位置は動かさない。
			mark.points = PackedVector2Array([Vector2(-5.5,0.0),Vector2(-5.5,member.size.y)])
		member.resized.connect(fit_mark)
		fit_mark.call()
	var in_party := game.active.has(key)
	var def: Dictionary = game.data.characters[key]
	var selection := _row(member,7)
	selection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest(selection,key,Crest.Kind.UNIT,"RosterCrest_" + key,28).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var select_button := _button(selection,def.name,func(): _select_member(key),"Member_" + key,ButtonRole.SELECTED if key == _member else ButtonRole.STANDARD)
	select_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	select_button.custom_minimum_size.y = 30
	var bare := _style(Color.TRANSPARENT,Color.TRANSPARENT,0,0,3)
	for state in ["normal","pressed","hover","hover_pressed"]:
		select_button.add_theme_stylebox_override(state,bare)
	_tint_unit_button(select_button,key)
	var tip: String = def.call
	if not def.skill.is_empty():
		tip += DemoLocale.text("\n固有  ") + DemoLocale.text(String(game.data.skills[def.skill].name))
	select_button.tooltip_text = DemoLocale.display(tip)
	var stats := game.stats(key)
	var level := _label(selection,"Lv.%d" % stats.level,15,MUTED)
	level.name = "RosterLevel_" + key
	level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 見た目のトグル左端を、上段の名前の字面に合わせる。
	var lower := MarginContainer.new()
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lower.add_theme_constant_override("margin_left",27)
	member.add_child(lower)
	var comparison := _row(lower,6)
	comparison.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var change := _item_switch(comparison,"Active_" + key,def.name,DemoLocale.text("稼働"),in_party)
	change.text = ""
	change.custom_minimum_size = Vector2(42,32)
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change.add_theme_icon_override("checked_disabled",change.get_theme_icon("checked"))
	change.add_theme_icon_override("unchecked_disabled",change.get_theme_icon("unchecked"))
	var plain := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","hover_pressed","disabled"]:
		change.add_theme_stylebox_override(state,plain)
	change.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,FAINT,5))
	var caption := _label(comparison,DemoLocale.text("稼働") if in_party else "",13,ACCENT)
	caption.name = "SortieLabel_" + key
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var issue := ""
	if in_party:
		if not game.can_edit("party"):
			issue = DemoLocale.text("待機への変更は接続済みのノードで行う")
		elif game.active.size() == 1:
			issue = DemoLocale.text("稼働するユニットが最低1体必要")
	else:
		issue = game.party_add_issue(key)
	change.disabled = not issue.is_empty()
	change.tooltip_text = issue if change.disabled else (DemoLocale.text("待機にする") if in_party else DemoLocale.text("稼働させる"))
	change.toggled.connect(func(enabled: bool): _act(game.set_active.bind(key,enabled)))
	_roster_stat_bars(comparison,key,stats)

func _enable_roster_row_selection(member: Control, key: String) -> void:
	var press := [Vector2.INF]
	member.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and event.position.distance_to(press[0]) >= ROSTER_TAP_SLOP:
			press[0] = Vector2.INF
		if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			press[0] = event.position
		else:
			var is_tap: bool = event.position.distance_to(press[0]) < ROSTER_TAP_SLOP
			press[0] = Vector2.INF
			if is_tap and Rect2(Vector2.ZERO,member.size).has_point(event.position):
				member.accept_event()
				if key != _member:
					_select_member(key))

func _roster_stat_bars(parent: Control, key: String, stats: Dictionary) -> void:
	var chart := _row(parent,4)
	chart.name = "RosterStats_" + key
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for axis: Array in UNIT_STAT_AXES:
		var bar := _unit_stat_meter(axis,int(stats[axis[1]]))
		bar.name = axis[0]
		bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
		bar.custom_minimum_size = Vector2(8,26)
		chart.add_child(bar)

func _switch_tab(tab: String) -> void:
	_tab = tab
	_editor_scroll = 0
	game.notice = ""
	_render()

func _select_member(key: String) -> void:
	_member = key
	_editor_scroll = 0
	game.notice = ""
	_render()

func _editor_character(parent: Control) -> void:
	var stats := game.stats(_member)
	var body := _card(parent,LIFT,EDGE,10)
	var heading := _row(body,2)
	_crest(heading,_member,Crest.Kind.UNIT,"DetailCrest_" + _member,22)
	var unit_name := _label(heading,String(stats.name),16,_identity_name_ink(_member))
	unit_name.name = "DetailUnitName"
	unit_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var identity_gap := Control.new()
	identity_gap.custom_minimum_size.x = 14
	identity_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(identity_gap)
	var experience := DemoLocale.text("上限") if stats.xp_next == 0 else "EXP %d / %d" % [stats.xp,stats.xp_next]
	var readout := _label(heading,"Lv.%d   HP %d/%d   ·   %s" % [stats.level,game.hp[_member],stats.hp,experience],16,TEXT)
	readout.name = "UnitReadout"
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var gap := Control.new()
	gap.custom_minimum_size.x = 22
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(gap)
	_unit_stat_bars(heading,stats)
	var campaign: Dictionary = game.data.get("campaign",{})
	const SKILL_FONT_SIZE := 14
	var name_width := 0.0
	for skill_tier in ["level_passives","capstones"]:
		for passive: Dictionary in campaign.get(skill_tier,{}).values():
			name_width = maxf(name_width,_bold_font().get_string_size(DemoLocale.text(passive.name),HORIZONTAL_ALIGNMENT_LEFT,-1,SKILL_FONT_SIZE).x)
	for tier in [["level_passives",game.level_passive(_member)],["capstones",game.capstone(_member)]]:
		var passive: Dictionary = campaign.get(tier[0],{}).get(_member,{})
		if not passive.is_empty():
			var skill_row := _row(body,10)
			var unlocked: bool = not tier[1].is_empty()
			var unavailable := Color("#727981")
			var skill_name := _label(skill_row,passive.name,SKILL_FONT_SIZE,TEXT if unlocked else unavailable)
			skill_name.custom_minimum_size.x = ceilf(name_width)
			skill_name.name = "LoadoutSkillName_" + String(passive.id)
			_emphasize_skill_name(skill_name)
			_wrap(skill_row,passive.detail,14,MUTED if unlocked else unavailable).size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _unit_stat_bars(parent: Control, stats: Dictionary, catalog := false) -> BoxContainer:
	var chart: BoxContainer = _column(parent,5) if catalog else _row(parent,12)
	chart.name = "UnitStats"
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL if catalog else Control.SIZE_SHRINK_BEGIN
	for axis: Array in UNIT_STAT_AXES:
		var code: String = axis[0]
		var amount := int(stats[axis[1]])
		var cell := _column(chart,3)
		cell.name = code
		cell.custom_minimum_size.x = 0 if catalog else 70
		cell.tooltip_text = DemoLocale.text("%s %d  /  表示基準 %d") % [code,amount,Combat.UNIT_STAT_MAX]
		var readout := _row(cell,6)
		readout.name = "Readout"
		var title := _label(readout,code,12,MUTED)
		title.name = "Title"
		if code == "CYB":
			title.mouse_filter = Control.MOUSE_FILTER_PASS
			title.tooltip_text = DemoLocale.text("電脳制御｜追加効果とサポートの発動率を上げ、攻撃と回復、不利相性をわずかに補正")
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := _label(readout,str(amount),15,TEXT)
		value.name = "Value"
		var bar := _unit_stat_meter(axis,amount)
		bar.name = "Bar"
		bar.custom_minimum_size.y = 4
		cell.add_child(bar)
		if catalog:
			bar.add_theme_stylebox_override("background",_style(EDGE,EDGE,1,0))
			_fit_orientation_control(title,17,27,13,21)
			_fit_orientation_control(value,17,27,15,23)
			_fit_orientation_control(bar,4,6,14,22)
	return chart

func _unit_stat_meter(axis: Array, amount: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = Combat.UNIT_STAT_MAX
	bar.value = amount
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",StyleBoxEmpty.new())
	var fill: Color = axis[2]
	bar.add_theme_stylebox_override("fill",_style(fill,fill,1,0))
	return bar

func _open_resources() -> void:
	if not _can_open_editor():
		return
	_resources_open = true
	_draft_budget = game.capacity_budget()
	_render()
	if not is_instance_valid(_coach_overlay):
		var first := "PadBudgetBoundary0" if _controller_active and game.can_edit("allocation") else "CloseResources"
		_screen.find_child(first,true,false).grab_focus()

func _close_resources() -> void:
	_controller_boundary = -1
	_controller_budget_before.clear()
	_resources_open = false
	_draft_budget.clear()
	_drag_budget.clear()
	_render()
	_restore_field_tool_focus("Resources")

func _resource_panel() -> void:
	var panel := _overlay(1030,560,false,_close_resources)
	panel.get_parent().name = "ResourceManager"
	var heading := _label(panel,DemoLocale.text("リソース管理"),26,TEXT)
	heading.name = "ResourceManagerTitle"
	_fit_orientation_control(heading,36,68,26,46)
	var editable := game.can_edit("allocation")
	var passage_cost := game.freight_passage_cost()
	if passage_cost >= 0:
		_wrap(panel,_freight_advice(passage_cost)+DemoLocale.text("　移動のみ・消費済みなら帰還して補充"),15,MUTED).name = "FreightPassageBudget"
	var content := BoxContainer.new()
	content.add_theme_constant_override("separation",10)
	panel.add_child(content)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var chart := _column(content,7)
	var flow := ResourceAllocationFlow.new()
	var ring := BudgetRing.new(_draft_budget,game.resource_tree(_draft_budget),editable)
	ring.name = "BudgetRing"
	chart.add_child(ring)
	var reflow := func():
		var portrait := _screen.size.x < _screen.size.y
		var narrow := _screen.size.x < 780.0 or portrait
		flow.fit_portrait(portrait)
		content.vertical = narrow
		chart.custom_minimum_size.x = 0.0 if narrow else 324.0
		ring.custom_minimum_size = Vector2(0,300) if narrow else Vector2(324,324)
	panel.resized.connect(reflow)
	reflow.call()
	var guide := _wrap(chart,DemoLocale.text("内周 総容量  ·  中周 配分  ·  外周 内訳"),14,MUTED)
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fit_orientation_control(guide,0,0,14,27)
	if editable:
		var hint := _label(chart,DemoLocale.text("中周の境界をドラッグ"),14,ACCENT)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fit_orientation_control(hint,0,0,14,27)

	var list := _scroll(content)
	list.get_parent().name = "BudgetScroll"
	var footer := _dialog_actions(panel)
	var message := _wrap(footer,"",14,AMBER)
	message.name = "BudgetMessage"
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var apply := _button(footer,DemoLocale.text("適用"),_apply_budget_edit,"ApplyBudget",ButtonRole.PRIMARY)
	apply.custom_minimum_size.x = 76
	var close := _button(footer,DemoLocale.text("閉じる"),_close_resources,"CloseResources")
	for action in [apply,close]:
		_fit_orientation_control(action,0,100,16,38)
	_fit_orientation_control(message,0,0,14,27)

	var legend_values := {"modules":{},"storage":{}}
	var charts := _resource_dashboard(list,flow,legend_values)
	var preview := _review_budget.bind(ring,flow,charts,legend_values,message,apply)
	if editable:
		_add_controller_budget_controls(chart,ring,preview)
		_refresh_controller_budget_hint()
	ring.drag_started.connect(func(): _drag_budget = _draft_budget.duplicate())
	ring.boundary_moved.connect(_drag_boundary.bind(preview))
	ring.drag_finished.connect(func(): _drag_budget.clear())
	preview.call()

func _add_controller_budget_controls(parent: Control, ring: BudgetRing, preview: Callable) -> void:
	_controller_preview = preview
	var controls := _column(parent,4)
	controls.name = "PadBudgetControls"
	controls.visible = _controller_active
	var row := _row(controls,6)
	for index in range(Capacity.CATEGORIES.size()-1):
		var left := DemoLocale.text(Capacity.LABELS[Capacity.CATEGORIES[index]])
		var right := DemoLocale.text(Capacity.LABELS[Capacity.CATEGORIES[index+1]])
		var button := _button(row,left + " / " + right,_begin_controller_boundary.bind(index),"PadBudgetBoundary%d" % index)
		button.set_meta(&"pad_boundary",index)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_entered.connect(ring.show_controller_boundary.bind(index))
		button.focus_exited.connect(ring.show_controller_boundary.bind(-1))
	var hint := _label(controls,"",13,MUTED)
	hint.name = "PadBudgetHint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _show_budget_guide(parent: Control) -> void:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_top",16)
	inset.add_theme_constant_override("margin_left",24)
	parent.add_child(inset)
	var guide := _column(inset,4)
	guide.name = "BudgetGuide"
	for key: String in BUDGET_GUIDE:
		var row := _row(guide,10)
		var title := _label(row,DemoLocale.text(KIND[key]),14,TEXT)
		title.custom_minimum_size.x = 112
		var description := _wrap(row,DemoLocale.text(BUDGET_GUIDE[key]),14,MUTED)
		description.name = "BudgetGuide_"+key
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _resource_dashboard(parent: Control, flow: ResourceAllocationFlow, legend_values: Dictionary) -> Dictionary:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_top",8)
	parent.add_child(inset)
	var detail := _column(inset,0)
	var flow_frame := MarginContainer.new()
	flow_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(flow_frame)
	flow_frame.add_child(flow)
	flow_frame.resized.connect(func():
		var scale := 0.96 if _screen.size.x < _screen.size.y else 0.99
		var side := roundi(flow_frame.size.x*(1.0-scale)*0.5)
		flow_frame.add_theme_constant_override("margin_left",side)
		flow_frame.add_theme_constant_override("margin_right",side))
	var dashboard := BoxContainer.new()
	dashboard.name = "BudgetDashboard"
	dashboard.add_theme_constant_override("separation",23)
	detail.add_child(dashboard)
	var travel_inset := MarginContainer.new()
	dashboard.add_child(travel_inset)
	var travel_column := _column(travel_inset,20)
	var storage_column := _column(dashboard,0)
	var module_column := _column(dashboard,0)
	var columns := {"maintenance":travel_column,"facility":travel_column,"storage":storage_column,"modules":module_column}
	for column in [travel_inset,storage_column,module_column]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var charts := {}
	var rows: Array[HBoxContainer] = []
	var labels_by_use := {}
	var summaries: Array[VBoxContainer] = []
	for key: String in columns:
		var is_module := key == "modules"
		var row := _row(columns[key],12)
		rows.append(row)
		var graph := ResourceUsageRing.new()
		graph.name = "BudgetUsageChart_"+key
		graph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(graph)

		var labels := _column(row,0)
		labels_by_use[key] = labels
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		labels.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var summary := _column(labels,4)
		summary.alignment = BoxContainer.ALIGNMENT_CENTER
		var color: Color = CapacityRing.PALETTES[CapacityRing.Layer.OUTER if is_module else CapacityRing.Layer.MIDDLE][key]
		var heading := _label(summary,DemoLocale.text(KIND[key]),19,color)
		heading.name = "BudgetLabel_"+key
		_fit_orientation_control(heading,0,0,19,34)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var copy := DemoLocale.text(BUDGET_DESCRIPTIONS[key])
		var description := _wrap(summary,copy,15,ACCENT) if is_module or key == "maintenance" else _label(summary,copy,15,ACCENT)
		description.name = "BudgetDescription_"+key
		_fit_orientation_control(description,0,0,15,29)
		if legend_values.has(key):
			_budget_usage_legend(labels,key,legend_values[key])
		charts[key] = graph
		summaries.append(summary)

	var fit_travel_inset := func():
		var inset_left := 0
		if not dashboard.vertical:
			# 左列の元の取り分に収め、中央と右の列を押し動かさない。
			var width := dashboard.size.x-2*dashboard.get_theme_constant("separation")
			var storage_min := storage_column.get_combined_minimum_size().x
			var module_min := module_column.get_combined_minimum_size().x
			var slot := minf(width/3.0,minf((width-maxf(storage_min,module_min))/2.0,width-storage_min-module_min))
			inset_left = clampi(floori(slot-travel_column.get_combined_minimum_size().x),0,18)
		if travel_inset.get_theme_constant("margin_left") != inset_left:
			travel_inset.add_theme_constant_override("margin_left",inset_left)
	dashboard.resized.connect(fit_travel_inset)
	for column in [travel_column,storage_column,module_column]:
		column.minimum_size_changed.connect(fit_travel_inset)

	var resize_charts := func():
		var portrait := _screen.size.x < _screen.size.y
		var stacked := _screen.size.x < 780.0 or portrait
		var diameter := 112.0 if portrait else ResourceUsageRing.MIN_DIAMETER
		var description := summaries[0].get_node("BudgetDescription_maintenance") as Label
		var line := description.get_theme_font("font").get_height(description.get_theme_font_size("font_size"))
		detail.add_theme_constant_override("separation",ceili(line*2.0))
		dashboard.vertical = stacked
		dashboard.add_theme_constant_override("separation",24 if stacked else 16)
		travel_column.add_theme_constant_override("separation",24 if stacked else 20)
		for row in rows:
			row.add_theme_constant_override("separation",16 if stacked else 12)
			row.alignment = BoxContainer.ALIGNMENT_CENTER if stacked else BoxContainer.ALIGNMENT_BEGIN
		for key in labels_by_use:
			var labels: VBoxContainer = labels_by_use[key]
			labels.size_flags_horizontal = Control.SIZE_FILL if stacked else Control.SIZE_EXPAND_FILL
			labels.custom_minimum_size.x = 350 if portrait else (224 if stacked else (124 if key == "maintenance" else 0))
		for graph in charts.values():
			graph.custom_minimum_size = Vector2.ONE*diameter
		for summary in summaries:
			summary.custom_minimum_size.y = diameter
		fit_travel_inset.call()
	_screen.resized.connect(resize_charts)
	resize_charts.call()
	return charts

func _budget_usage_legend(parent: Control, category: String, values: Dictionary) -> void:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_top",12)
	inset.add_theme_constant_override("margin_bottom",12)
	parent.add_child(inset)
	var storage := category == "storage"
	var prefix := "BudgetStorage" if storage else "BudgetModule"
	var layer := CapacityRing.Layer.OUTER if storage else CapacityRing.Layer.MODULES
	var keys := ["modules","stored"] if storage else Capacity.MODULE_USES
	var legend := _column(inset,4)
	legend.name = prefix+"Legend"
	legend.size_flags_horizontal = Control.SIZE_FILL if storage else Control.SIZE_SHRINK_BEGIN
	if not storage:
		legend.custom_minimum_size.x = 154
	for key: String in keys:
		var entry := _capacity_key(legend,key,layer,13)
		var title := entry.get_child(-1) as Label
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fit_orientation_control(title,0,0,13,26)
		var value := _label(entry,"",13,MUTED)
		_fit_orientation_control(value,0,0,13,26)
		value.name = prefix+"Value_"+key
		_reserve_reading_width(value,"0000")
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		values[key] = value

func _draft_energy() -> Array:
	var maximum := game.maintenance_limit(_draft_budget)
	return [game.projected_maintenance(_draft_budget),maximum]

func _drag_boundary(index: int, target: int, preview: Callable) -> void:
	if _drag_budget.is_empty() or not game.can_edit("allocation"):
		return
	_draft_budget = _drag_budget.duplicate()
	Capacity.move_boundary(_draft_budget,game.budget_minimum(),index,target)
	preview.call()

func _review_budget(ring: BudgetRing, flow: ResourceAllocationFlow, charts: Dictionary, legend_values: Dictionary, message: Label, apply: Button) -> void:
	var energy := _draft_energy()
	var storage := game.storage_usage(_draft_budget)
	var modules := game.module_usage()
	var tree := game.resource_tree(_draft_budget)
	ring.update_budget(_draft_budget,tree)
	flow.set_allocation(tree)
	charts.maintenance.set_usage({"remaining":energy[0]},int(energy[1]))
	charts.modules.set_usage(modules,int(storage.modules))
	var storage_values := {"modules":Capacity.total(modules),"stored":storage.stock}
	charts.storage.set_usage(storage_values,int(_draft_budget.storage))
	var usages := {"modules":modules,"storage":storage_values}
	for category in usages:
		var quantities: Dictionary = usages[category]
		for kind in legend_values[category]:
			legend_values[category][kind].text = str(quantities[kind])
	charts.facility.set_usage({"connected":game.connection_capacity()},int(_draft_budget.facility))
	var issue := game.capacity_plan_issue(_draft_budget)
	var dirty := _draft_budget != game.capacity_budget()
	message.text = DemoLocale.display(issue)
	apply.disabled = not issue.is_empty() or not dirty

func _apply_budget_edit() -> void:
	if game.apply_capacity_plan(_draft_budget):
		_draft_budget = game.capacity_budget()
	_drag_budget.clear()
	_render()

func _can_change_part(instance: Dictionary) -> bool:
	return not instance.is_empty() and (instance.owner.is_empty() or instance.owner == _member)

func _remove_part(id: int) -> void:
	if _can_change_part(game.module_instance(id)):
		_act(game.unequip.bind(id))

func _open_fusion(id: int) -> void:
	var parent := game.module_instance(id)
	if not _can_change_part(parent):
		return
	var material := game.preferred_fusion_material(parent)
	if not game.fusion_issue(parent,material).is_empty():
		return
	_fusion_open = true
	_fusion_parent = id
	_fusion_material = int(material.id)
	_render()

func _close_fusion() -> void:
	_fusion_open = false
	_render()

func _module_fusion() -> void:
	var panel := _overlay(480,292,true,_close_fusion)
	panel.get_parent().name = "FusionPanel"
	var parent := game.module_instance(_fusion_parent)
	var material := game.module_instance(_fusion_material)
	var issue := game.fusion_issue(parent,material)
	var cost := game.energy_cost(game.fusion_cost(parent))
	_label(panel,DemoLocale.text("モジュール合成"),24,TEXT)
	if not parent.is_empty():
		_wrap(panel,DemoLocale.text("%s の性能をランダムで1項目強化する") % game.module_name(parent),15,TEXT)
	if not material.is_empty():
		_wrap(panel,DemoLocale.text("%s とエネルギー %d を消費する") % [game.module_name(material),cost],14,MUTED)
	if not game.developer.free_energy:
		_wrap(panel,DemoLocale.text("探索に使えるエネルギーが減るため、演算資源の不足に注意"),14,AMBER).name = "FusionComputeWarning"
	var reading_block := MarginContainer.new()
	reading_block.add_theme_constant_override("margin_top",18)
	reading_block.add_theme_constant_override("margin_left",32)
	panel.add_child(reading_block)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",3)
	reading_block.add_child(grid)
	_fusion_reading(grid,DemoLocale.text("エネルギー"),"FusionEnergyReading","%d → %d" % [game.maintenance,maxi(0,game.maintenance-cost)],AMBER)
	_fusion_reading(grid,DemoLocale.text("演算資源"),"FusionComputeReading",DemoLocale.text("%d / %d (残周期%d)") % [game.compute_held,game.compute_goal(),game.compute_cycles_left()])
	if not issue.is_empty():
		_wrap(panel,issue,14,AMBER)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(spacer)
	var actions := _row(panel,8)
	actions.alignment = BoxContainer.ALIGNMENT_END
	_button(actions,DemoLocale.text("戻る"),_close_fusion,"CloseFusion")
	var apply := _button(actions,DemoLocale.text("合成"),_confirm_fusion,"ConfirmFusion",ButtonRole.PRIMARY)
	apply.disabled = not issue.is_empty()

func _fusion_reading(grid: GridContainer, heading: String, id: String, value: String, color := TEXT) -> void:
	_label(grid,heading,14,MUTED).name = id + "Heading"
	_label(grid,value,16,color).name = id

func _confirm_fusion() -> void:
	var parent := game.module_instance(_fusion_parent)
	if not _can_change_part(parent):
		_close_fusion()
		return
	var before: Dictionary = parent.get("fusion_gains",{}).duplicate()
	var old_effect: String = parent.get("fusion_effect","")
	if game.fuse_module(_fusion_parent,_fusion_material):
		if String(parent.get("fusion_effect","")) != old_effect:
			_fusion_highlight = {"id":_fusion_parent,"field":"effect"}
		for field in parent.fusion_gains:
			if parent.fusion_gains[field] != before.get(field,0):
				_fusion_highlight = {"id":_fusion_parent,"field":field}
				break
		_fusion_open = false
	_render()

func _ordered_module_instances(instances: Array) -> Array:
	var positions := Collections.module_positions(game.data)
	var sorted := instances.duplicate()
	sorted.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var left: int = positions[a.key]
		var right: int = positions[b.key]
		return int(a.id) < int(b.id) if left == right else left < right)
	return sorted

func _aligned_module_instance(instance: Dictionary) -> String:
	return Modules.align_module_name(game.module_name(instance),game.data.items[instance.key].name)

func _parts(parent: VBoxContainer) -> void:
	var names := Collections.module_family_names(game.data)
	var grouped := {}
	for instance: Dictionary in _ordered_module_instances(game.inventory):
		var family := Collections.module_family(game.data.items[instance.key],names)
		var entries: Array = grouped.get_or_add(family,[])
		entries.append(instance)
	var families: Array[String] = []
	for family: String in names:
		if grouped.has(family):
			families.append(family)
	if not grouped.has(_parts_family):
		_parts_family = families[0] if not families.is_empty() else ""
	var toolbar := _row(parent,8)
	if not families.is_empty():
		_parts_family_tabs(toolbar,names,grouped)
	else:
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toolbar.add_child(gap)
	_button(toolbar,DemoLocale.text("予備品を整理"),_open_storage,"PartsStorage").disabled = game.reserve_count() == 0
	var entries: Array = grouped.get(_parts_family,[])
	var common_profile := ""
	if not entries.is_empty():
		common_profile = _parts_common_profile(entries)
		_wrap(parent,DemoLocale.text(MODULE_FAMILY_NOTES.get(_parts_family,"同じ系統のモジュールを比較する")),15,TEXT).name = "PartFamilyIntro"
		var reading := common_profile if not common_profile.is_empty() else DemoLocale.text("効果と容量は個体ごとに比較する")
		_wrap(parent,reading,13,MUTED).name = "PartFamilyProfile"
	var list := _scroll(parent,_editor_scroll)
	list.get_parent().name = "PartsScroll"
	list.get_parent().horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var table := _column(list,7)
	table.name = "PartsTable"
	var selected: Array = []
	var other: Array = []
	var reserves: Array = []
	for instance in entries:
		match instance.owner:
			var owner when owner == _member:
				selected.append(instance)
			"":
				reserves.append(instance)
			_:
				other.append(instance)
	var widths := _part_parameter_widths(entries)
	var fusion_ids := {}
	if game.can_edit("fusion"):
		for instance in entries:
			if _can_change_part(instance) and game.fusion_cost(instance) > 0 \
					and game.fusion_issue(instance,game.preferred_fusion_material(instance)).is_empty():
				fusion_ids[instance.id] = true
	var show_profile := common_profile.is_empty()
	for instance: Dictionary in selected + other:
		_part_row(table,instance,fusion_ids,widths,show_profile)
	_label(table,DemoLocale.text("予備品"),16,ACCENT).name = "ReservePartsTitle"
	if reserves.is_empty():
		_label(table,DemoLocale.text("なし"),14,FAINT)
	for instance: Dictionary in reserves:
		_part_row(table,instance,fusion_ids,widths,show_profile)
	var scroll: ScrollContainer = list.get_parent()
	scroll.get_v_scroll_bar().value_changed.connect(func(value: float): _editor_scroll = int(value))

func _module_family_tab_bar(parent: Control, identifier: String) -> TabBar:
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var baseline := _style(Color.TRANSPARENT,DIALOG_EDGE,0,0)
	baseline.border_width_bottom = 1
	baseline.content_margin_bottom = 0
	strip.add_theme_stylebox_override("panel",baseline)
	parent.add_child(strip)
	var tabs := TabBar.new()
	tabs.name = identifier
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.clip_tabs = true
	tabs.scrolling_enabled = false
	tabs.add_theme_font_size_override("font_size",15)
	tabs.add_theme_color_override("font_selected_color",TEXT)
	tabs.add_theme_color_override("font_unselected_color",MUTED)
	var active := _style(Color("#202020"),ACCENT,0,0,8)
	active.border_width_bottom = 2
	tabs.add_theme_stylebox_override("tab_selected",active)
	tabs.add_theme_stylebox_override("tab_unselected",_style(Color.TRANSPARENT,Color.TRANSPARENT,0,0,8))
	tabs.add_theme_stylebox_override("tab_hovered",_style(Color("#191919"),Color.TRANSPARENT,0,0,8))
	strip.add_child(tabs)
	return tabs

func _module_navigation(parent: Control, names: Dictionary, entries: Dictionary, current: String,
		memory: Dictionary, prefix: String) -> ModuleFamilyNavigator:
	var navigation := ModuleFamilyNavigator.new()
	navigation.name = prefix + "FamilyNavigation"
	navigation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_theme_constant_override("separation",8)
	parent.add_child(navigation)
	var group := _button(navigation,"",Callable(),prefix + "FamilyGroup")
	group.icon = group.get_theme_icon("arrow","OptionButton")
	group.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var divider := ColorRect.new()
	divider.color = DIALOG_EDGE
	divider.custom_minimum_size = Vector2(1,20)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation.add_child(divider)
	var tabs := _module_family_tab_bar(navigation,prefix + "FamilyTabs")
	var more := _button(navigation,DemoLocale.text("ほか"),Callable(),prefix + "FamilyOverflow")
	more.icon = more.get_theme_icon("arrow","OptionButton")
	more.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	more.hide()
	if prefix == "Reserve":
		_fit_orientation_control(tabs,38,55,15,24)
		_fit_orientation_control(group,38,55,15,24)
		_fit_orientation_control(more,38,55,15,24)
	navigation.configure(names,ModuleFamilyNavigator.grouped_families(game.data,names,entries),
		current,memory,group,tabs,more,_open_protocol_picker)
	return navigation

func _parts_family_tabs(parent: Control, names: Dictionary, grouped: Dictionary) -> void:
	var nav := _module_navigation(parent,names,grouped,_parts_family,_parts_family_memory,"Part")
	nav.family_changed.connect(func(family: String):
		var focus := get_viewport().gui_get_focus_owner()
		var focus_name := String(focus.name) if focus != null else ""
		_parts_family = family
		_editor_scroll = 0
		_render()
		if focus_name.begins_with("PartFamily") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var replacement := _screen.find_child(focus_name,true,false) as Control
			if replacement != null and replacement.is_visible_in_tree():
				replacement.grab_focus())

func _parts_common_profile(entries: Array) -> String:
	var profile := _module_fixed_note(game.data.items[entries[0].key])
	for instance: Dictionary in entries:
		if _module_fixed_note(game.data.items[instance.key]) != profile:
			return ""
	return profile

func _part_row(parent: Control, instance: Dictionary, fusion_ids: Dictionary, widths: Dictionary, show_profile: bool) -> void:
	var item := game.module_values(instance)
	var row := _row(parent,PART_COLUMN_GAP)
	var name_width := 146.0 if fusion_ids.is_empty() else 146.0 - PART_FUSION_WIDTH - PART_COLUMN_GAP
	var identity := _column(row,2)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_part_cell(identity,"Name",instance.id,_aligned_module_instance(instance),name_width,TEXT,15)
	if show_profile and item.has("weapon"):
		_label(identity,_module_fixed_note(item),12,MUTED).name = "PartProfile_%d" % instance.id
	var highlighted := String(_fusion_highlight.get("field","")) if int(_fusion_highlight.get("id",-1)) == int(instance.id) else ""
	var adopted: bool = not instance.owner.is_empty()
	var issue := "" if adopted else game.part_budget_issue(instance.key)
	var equipped_stats: Dictionary = game.stats(instance.owner) if adopted and item.stat == "power" else {}
	var values := _part_parameters(item,highlighted,equipped_stats,true)
	var cells := {}
	for column in PART_PARAMETER_COLUMNS:
		if column == "Power" and values.has("PowerBase"):
			cells[column] = _part_weapon_power_cell(row,instance.id,values,widths,MUTED)
		elif widths.has(column):
			var color := RED if column == "Capacity" and not issue.is_empty() else MUTED
			cells[column] = _part_parameter_cell(row,column,instance.id,values.get(column,""),widths[column],color)
	var tooltip := DemoLocale.display(_module_fixed_note(item))
	var owner_key: String = _member if instance.owner.is_empty() else instance.owner
	if game.data.characters.has(owner_key):
		var stats := game.stats(owner_key)
		var control: Dictionary = game.data.get("cyb_rules",Combat.DEFAULT_CYB_RULES)
		if item.stat == "power":
			var base_rate := game.weapon_rate(item)
			tooltip += DemoLocale.text("\n成功率: %d%%") % base_rate
			if int(stats.accuracy) > 0 or int(stats.attack_hit_penalty) > 0:
				tooltip += DemoLocale.text("\n装備補正込み: %d%%") % Session.weapon_loadout_rate(base_rate,stats)
			if not str(item.get("effect","")).is_empty():
				tooltip += DemoLocale.text("\n%sの追加効果発動率: %d%%") % [stats.name,Combat.cyb_effect_chance(control,int(stats.cyb),"status_base")]
		elif item.has("support"):
			tooltip += DemoLocale.text("\n%sの発動率: %d%%") % [stats.name,Combat.cyb_effect_chance(control,int(stats.cyb),"support_base")]
	if cells.has("Effect"):
		cells.Effect.tooltip_text = tooltip
	if cells.has("Success"):
		cells.Success.tooltip_text = tooltip
	if cells.has("Power") and not equipped_stats.is_empty():
		cells.Power.tooltip_text = DemoLocale.text("武器の攻撃値 + 装着者のATK")
	var owner_name := ""
	if adopted:
		owner_name = String(game.data.characters[instance.owner].name)
	var owner_ink := _identity_name_ink(instance.owner) if adopted else LIME
	_part_cell(row,"Owner",instance.id,owner_name,48.0,owner_ink)
	if not fusion_ids.is_empty():
		var fusion_cell: Control
		if fusion_ids.has(instance.id):
			fusion_cell = _button(row,DemoLocale.text("合成"),_open_fusion.bind(int(instance.id)),"Fuse_%d" % instance.id)
			fusion_cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			fusion_cell = Control.new()
			row.add_child(fusion_cell)
		fusion_cell.custom_minimum_size.x = PART_FUSION_WIDTH
	var can_edit := game.can_edit(item.kind)
	var needs_node: bool = not can_edit and not game.connected_facilities.has(game.position) and game.can_edit("line")
	if adopted:
		var owned := _can_change_part(instance)
		var remove := _button(row,_settings_text("切断","Disconnect"),_remove_part.bind(int(instance.id)),"Remove_%d" % instance.id)
		_layout_part_action(remove)
		remove.disabled = not owned or not can_edit
		if owned and needs_node:
			_part_node_help(remove)
	else:
		var owner := _member
		var adopt := _button(row,DemoLocale.text("接続"),func(): _act(game.equip.bind(instance.id,owner)),"Equip_%d" % instance.id)
		_layout_part_action(adopt)
		var valid_owner := game.active.has(owner)
		adopt.disabled = not can_edit or not valid_owner
		if valid_owner and needs_node:
			_part_node_help(adopt)
		elif not valid_owner:
			adopt.tooltip_text = DemoLocale.text("稼働中のユニットを選ぶ")
		elif not issue.is_empty():
			adopt.tooltip_text = DemoLocale.display(issue)

func _part_node_help(button: Button) -> void:
	# 装備操作を有効にせず、同じ位置の案内だけをポインターとキーボードで選べるようにする。
	var help := _button(button,"",Callable(),"PartNodeHelp")
	help.accessibility_name = button.text
	help.accessibility_description = DemoLocale.text("ノード接続が必要")
	for state in ["normal","hover","pressed"]:
		help.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	help.pressed.connect(_show_part_node_guide.bind(help))

func _show_part_node_guide(opener: Button) -> void:
	if is_instance_valid(_part_node_guide):
		return
	var beneath := _screen.get_child(-1) as Control
	var process := beneath.process_mode
	var close := func(): _close_part_node_guide(beneath,process,opener)
	var panel := _overlay(520,0,false,close)
	_part_node_guide = _screen.get_child(-1) as Control
	beneath.process_mode = Node.PROCESS_MODE_DISABLED
	panel.get_parent().name = "PartNodeGuidePanel"
	_label(panel,DemoLocale.text("ノード接続が必要"),23,TEXT)
	_wrap(panel,DemoLocale.text("接続済みのノード上でモジュールを接続・切断できる\n未接続のノードなら左メニューのネットワークから接続する"),17,MUTED).name = "PartNodeGuideText"
	var done := _guide_confirm(_dialog_actions(panel),close,"ClosePartNodeGuide")
	done.focus_next = NodePath(".")
	done.focus_previous = NodePath(".")
	done.grab_focus()

func _close_part_node_guide(beneath: Control, process: Node.ProcessMode, opener: Button) -> void:
	if not is_instance_valid(_part_node_guide):
		return
	_screen.remove_child(_part_node_guide)
	_part_node_guide.queue_free()
	_part_node_guide = null
	beneath.process_mode = process
	if is_instance_valid(opener):
		opener.grab_focus()

func _equipment_delta(amount: int, unit: String, colored: bool) -> String:
	if amount == 0:
		return ""
	var delta := ("+" if amount > 0 else "−") + str(absi(amount)) + unit
	if colored:
		delta = "[color=#%s]%s[/color]" % [(LIME if amount > 0 else RED).to_html(false),delta]
	return " " + delta

func _part_parameters(item: Dictionary, highlight := "", equipped_stats := {}, color_modifiers := false) -> Dictionary:
	var values := {"Capacity":DemoLocale.text("容量 %d") % int(item.cost)}
	if item.kind == "gear" and item.stat == "power":
		var base_rate := game.weapon_rate(item)
		values.PowerHeading = (DemoLocale.text("攻撃 %s") % "").strip_edges()
		values.PowerBase = _effect_value(str(int(item.value)),"value",highlight)
		values.PowerDelta = ""
		values.Success = DemoLocale.text("成功率 %d%%") % base_rate
		if not equipped_stats.is_empty():
			values.PowerDelta = _equipment_delta(int(equipped_stats.attack),"",color_modifiers)
			values.Success += _equipment_delta(Session.weapon_loadout_rate(base_rate,equipped_stats)-base_rate,"pt",color_modifiers)
		values.Effect = "%s %s" % [DemoLocale.text("効果"),_weapon_effect_value(item,highlight)]
	elif item.kind == "gear" and item.stat == "armor":
		values.Power = DemoLocale.text("防御 %s") % _effect_value("%+d" % int(item.value),"value",highlight)
		values.Effect = "%s %s" % [DemoLocale.text("耐性"),Modules.effect_name(str(item.get("resistance","")))]
	else:
		values.Effect = _effect_note(item,highlight,true)
	return values

func _part_parameter_widths(entries: Array) -> Dictionary:
	var widths := {}
	var font := get_theme_default_font()
	for instance in entries:
		var item := game.module_values(instance)
		var equipped_stats: Dictionary = game.stats(instance.owner) if not instance.owner.is_empty() and item.stat == "power" else {}
		var values := _part_parameters(item,"",equipped_stats)
		for column in values:
			var value: String = DemoLocale.display(values[column])
			var width := ceilf(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+4.0
			widths[column] = maxf(widths.get(column,0.0),width)
	return widths

func _part_weapon_power_cell(row: Control, id: int, values: Dictionary, widths: Dictionary, color: Color) -> Control:
	var power := _row(row,0)
	power.name = "PartPower_%d" % id
	power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power.mouse_filter = Control.MOUSE_FILTER_PASS
	for key in ["PowerHeading","PowerBase","PowerDelta"]:
		var value := _part_parameter_cell(power,key,id,values[key],widths[key],color)
		if key == "PowerBase":
			value.set("horizontal_alignment",HORIZONTAL_ALIGNMENT_RIGHT)
	return power

func _part_parameter_cell(row: Control, column: String, id: int, value: String, width: float, color: Color) -> Control:
	if not value.contains("[color="):
		var label := _part_cell(row,column,id,value,width,color)
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		return label
	var label := RichTextLabel.new()
	label.name = "Part%s_%d" % [column,id]
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.custom_minimum_size.x = width
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_color_override("default_color",color)
	label.add_theme_font_override("normal_font",get_theme_default_font())
	label.add_theme_font_size_override("normal_font_size",13)
	label.text = DemoLocale.display(value)
	row.add_child(label)
	return label

func _part_cell(row: Control, column: String, id: int, value: String, width: float, color: Color, text_size := 13) -> Label:
	var cell := _wrap(row,value,text_size,color)
	cell.name = "Part%s_%d" % [column,id]
	cell.custom_minimum_size.x = width
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return cell

func _layout_part_action(button: Button) -> void:
	var end_label := _settings_text("切断","Disconnect")
	var text_width := button.get_theme_font("font").get_string_size(end_label,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
	var margins := button.get_theme_stylebox("normal").get_minimum_size().x
	button.custom_minimum_size.x = maxf(PART_ACTION_WIDTH,ceilf(text_width+margins))
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _protocols(parent: VBoxContainer) -> void:
	if not game.recruited.has(_member):
		return
	var list := _scroll(parent)
	var lines: Array = game.protocols[_member]
	var stats := game.stats(_member)
	var attack_hint := _attack_setup_hint(stats,lines)
	if not attack_hint.is_empty():
		_wrap(list,attack_hint,14,AMBER).name = "AttackSetupHint"
	var action_keys := Session.actions_from_stats(stats)
	var action_labels := action_keys.map(func(key): return game.action_name(key,true))
	for i in lines.size():
		_protocol_row(list,i,lines[i],lines.size(),action_keys,action_labels)
	var attack: Array = stats.gear_attacks.keys()
	var action: String = "guard" if attack.is_empty() else attack[0]
	var target := "self" if attack.is_empty() else "enemy"
	_button(list,DemoLocale.text("行を追加"),func(): _act(game.set_line.bind(_member,lines.size(),target,action)),"AddLine").disabled = lines.size() >= stats.slots

	if game.active.has(_member):
		_trigger_editor(list,stats.triggers)

func _attack_setup_hint(stats: Dictionary, lines: Array) -> String:
	for line in lines:
		if Targets.definitions().get(Targets.key_for(line.target),{}).get("side","") != "enemy":
			continue
		if stats.gear_attacks.has(line.action):
			return ""
		if str(line.action).begins_with("skill:"):
			var key: String = line.action.trim_prefix("skill:")
			if stats.skills.has(key) and game.data.skills[key].effect == "attack":
				return ""
	if not stats.gear_attacks.is_empty():
		return DemoLocale.text("対象は「%s」、行動は「%s」を選ぶ") % [
			Combat.target_name("enemy",game.data),game.action_name(stats.gear_attacks.keys()[0],true)]
	var innate: String = game.data.characters[_member].skill
	if innate.is_empty() or game.data.skills[innate].effect != "attack" or not stats.skills.has(innate):
		return ""
	return DemoLocale.text("攻撃行が未設定なら「%s → %s」を設定する") % [
		Combat.target_name("enemy",game.data),game.action_name("skill:" + innate)]

func _trigger_editor(parent: Control, limit: int) -> void:
	var member := _member
	var rules: Array = game.triggers[member]
	var box := _card(parent,PANEL,EDGE,8)
	_label(box,DemoLocale.text("トリガー  %d / %d") % [rules.size(),limit],15,ACCENT).name = "TriggerCount"
	_wrap(box,DemoLocale.text("1ユニットにつき1ラウンド1回 · エネルギー +%d") % Combat.TRIGGER_SURCHARGE,13,MUTED)
	var available := Combat.trigger_conditions().filter(func(key): return not game.trigger_actions(member,key).is_empty())
	for index in rules.size():
		var rule: Dictionary = rules[index]
		var family := Combat.trigger_family(rule.condition)
		var row := _row(box,8)
		var action: String = rule.action
		var adopted: bool = action in game.trigger_actions(member,rule.condition)
		var pair := "%s → %s" % [Combat.trigger_condition_name(game.data,rule.condition),game.action_name(action)]
		if not adopted:
			pair += DemoLocale.text("（対応モジュール未採用）")
		_wrap(row,pair,14,TEXT if adopted else MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if family == Combat.LOW_HP_TRIGGER:
			var keys := Targets.THRESHOLDS.map(func(value): return Combat.LOW_HP_TRIGGER + ":%d" % value)
			_option(row,keys,Targets.THRESHOLDS.map(func(value): return "%d%%" % value),
				Combat.LOW_HP_TRIGGER + ":%d" % Combat.trigger_threshold(game.data,rule.condition),
				func(key): _act(game.set_trigger.bind(member,index,key,action)),"Threshold_Trigger_%d" % index)
		_label(row,"−%d" % Combat.trigger_cost(game.data,action),13,MUTED).tooltip_text = DemoLocale.text("発動時のエネルギー消費")
		_button(row,DemoLocale.text("削除"),func(): _act(game.remove_trigger.bind(member,index)),
			"RemoveTrigger" if index == 0 else "RemoveTrigger_%d" % index)
	available = available.filter(func(key): return not rules.any(func(rule): return Combat.trigger_family(rule.condition) == key))
	if available.is_empty() or (not rules.is_empty() and rules.size() >= limit):
		return
	if available == [Combat.LOW_HP_TRIGGER]:
		var pair := Combat.trigger_condition_name(game.data) + DemoLocale.text(" → 回復")
		_button(box,pair + DemoLocale.text(" を設定"),func(): _act(game.set_trigger.bind(member,rules.size(),Combat.LOW_HP_TRIGGER,"heal")),
			"AddTrigger").disabled = rules.size() >= limit
		return
	var add := _button(box,DemoLocale.text("トリガーを追加"),Callable(),"AddTrigger")
	add.disabled = rules.size() >= limit
	add.pressed.connect(func():
		_open_protocol_picker(DemoLocale.text("味方の発動条件を選ぶ"),available,
			available.map(func(key): return Combat.trigger_condition_name(game.data,key)),"",
			func(key):
				var actions: Array = game.trigger_actions(member,key)
				if actions.size() == 1:
					_act(game.set_trigger.bind(member,rules.size(),key,actions[0]))
				elif not actions.is_empty():
					_open_protocol_picker(DemoLocale.text("行動を選ぶ"),actions,actions.map(func(id): return game.action_name(id)),"",
						func(id): _act(game.set_trigger.bind(member,rules.size(),key,id)),add),add))

func _protocol_row(parent: Control, index: int, line: Dictionary, count: int, action_keys: Array, action_labels: Array) -> void:
	var row := _row(parent,6)
	_label(row,"%02d" % (index+1),14,ACCENT)
	var current_key := Targets.key_for(line.target)
	var targets := Targets.definitions().keys().filter(game.protocol_target_visible)
	var groups := {}
	var group_names := {}
	var labels := {}
	var unavailable_targets := []
	for key: String in targets:
		var info: Dictionary = Targets.definitions()[key]
		if not groups.has(info.family):
			groups[info.family] = []
			group_names[info.family] = info.group
		groups[info.family].append(key)
		var label := Combat.target_name(key,game.data)
		if game.protocol_action_for(_member,key,line.action).is_empty():
			unavailable_targets.append(key)
			var required: String = {"enemy_row":DemoLocale.text("横列攻撃"),"enemy_column":DemoLocale.text("縦列攻撃"),"ally_down":DemoLocale.text("蘇生")}.get(key,"")
			label += DemoLocale.text("（対応モジュールなし）") if required.is_empty() else DemoLocale.text("（%sモジュールが必要）") % required
		labels[key] = label
	var group_keys := groups.keys()
	var known := targets.has(current_key)
	var current_group: String = Targets.definitions()[current_key].family if known else group_keys[0]
	var choose_target := func(key: String):
		var choice := game.protocol_action_for(_member,key,line.action)
		if not choice.is_empty():
			_act(game.set_line.bind(_member,index,key,choice))
	var pick_conditions := func(group: String, opener: Button):
		var members: Array = groups[group]
		_open_protocol_picker(group_names[group],members,members.map(func(key): return labels[key]),
			current_key,choose_target,opener,unavailable_targets)
	var category := _picker_field(row,group_names[current_group] if known else DemoLocale.text("分類を選ぶ"),"TargetCategory_%d" % index,0.85)
	category.pressed.connect(func():
		_open_protocol_picker(DemoLocale.text("分類を選ぶ"),group_keys,group_keys.map(func(key): return group_names[key]),
			current_group,func(key): pick_conditions.call(key,category),category))
	var condition := _picker_field(row,Combat.target_name(line.target,game.data) if known else DemoLocale.text("条件を選ぶ"),"Target_%d" % index,1.05)
	condition.pressed.connect(func():
		if known:
			pick_conditions.call(current_group,condition)
		else:
			category.pressed.emit())
	var unavailable: String = "" if action_keys.has(line.action) else line.action
	if not unavailable.is_empty():
		# 外したギアはその行にだけ残し、ほかの行の候補には追加しない。
		action_keys = action_keys + [unavailable]
		action_labels = action_labels + [game.action_name(unavailable,true) + DemoLocale.text("（使用不可）")]
	if current_key == "low":
		var thresholds := Targets.THRESHOLDS.map(func(value): return "low:%d" % value)
		_option(row,thresholds,Targets.THRESHOLDS.map(func(value): return "%d%%" % value),
			"low:%d" % Targets.threshold(line.target,int(game.data.low_hp_percent)),
			func(key): _act(game.set_line.bind(_member,index,key,line.action)), "Threshold_%d" % index)
	_option(row,action_keys,action_labels,line.action,
		func(key):
			var next: String = line.target
			var skill: Dictionary = game.data.skills.get(str(key).trim_prefix("skill:"),{}) if str(key).begins_with("skill:") else {}
			if skill.get("effect","") == "revive":
				next = "ally_down"
			elif not game.protocol_target_visible(next) or (not game.developer.show_collections and (Targets.SPECIAL.has(current_key) or current_key == "weapon_weak") and game.protocol_action_for(_member,next,key) != key):
				var is_heal: bool = key == "heal" or (str(key).begins_with("skill:") and game.data.skills.get(str(key).trim_prefix("skill:"),{}).get("effect") in ["heal","revive"])
				next = "low" if is_heal else ("self" if key == "guard" else "enemy")
			_act(game.set_line.bind(_member,index,next,key)),
		"Action_%d" % index,unavailable)
	_button(row,"↑",func(): _act(game.move_line.bind(_member,index,-1)),"LineUp_%d" % index).disabled = index == 0
	_button(row,"↓",func(): _act(game.move_line.bind(_member,index,1)),"LineDown_%d" % index).disabled = index == count-1
	_button(row,DemoLocale.text("削除"),func(): _act(game.remove_line.bind(_member,index)),"DeleteLine_%d" % index)

func _option(parent: Control, keys: Array, names: Array, selected: String, action: Callable, identifier: String, unavailable := "") -> void:
	var index := keys.find(selected)
	var label: String = names[index] if index >= 0 else DemoLocale.text("選ぶ")
	var field := _picker_field(parent,label,identifier,0.40 if identifier.begins_with("Threshold_") else 1.25)
	field.set_meta("option_labels",names)
	field.set_meta("option_disabled",keys.find(unavailable))
	var title := DemoLocale.text("HPの割合を選ぶ") if identifier.begins_with("Threshold_") else DemoLocale.text("行動を選ぶ")
	field.pressed.connect(func(): _open_protocol_picker(title,keys,names,selected,action,field,[unavailable],identifier.begins_with("Action_")))

func _picker_field(parent: Control, label: String, identifier: String, stretch: float) -> Button:
	var field := _button(parent,label,Callable(),identifier)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.size_flags_stretch_ratio = stretch
	field.alignment = HORIZONTAL_ALIGNMENT_LEFT
	field.clip_text = true
	field.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	field.tooltip_text = DemoLocale.display(label)
	field.icon = field.get_theme_icon("arrow","OptionButton")
	field.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return field

func _open_protocol_picker(title: String, keys: Array, names: Array, selected: String,
		action: Callable, opener: Button, unavailable := [], weapon_profiles := false) -> void:
	_close_protocol_picker(false)
	var panel := _overlay(510,0,false,_close_protocol_picker)
	_protocol_picker = panel.get_parent().get_parent().get_parent()
	_protocol_picker.name = "ProtocolPicker"
	_protocol_picker_opener = opener
	if not title.is_empty():
		var heading := _label(panel,title,21,TEXT)
		heading.name = "ProtocolPickerTitle"
		_fit_protocol_picker_control(heading,38,90,21,44)
	_protocol_picker_rows = _scroll(panel)
	_protocol_picker_scroll = _protocol_picker_rows.get_parent() as ScrollContainer
	_protocol_picker_scroll.name = "ProtocolPickerScroll"
	var focus: Button
	for index in keys.size():
		var key: String = keys[index]
		var item := _button(_protocol_picker_rows,names[index],func():
			_close_protocol_picker()
			action.call(key),"PickerChoice_%d" % index,ButtonRole.SELECTED if key == selected else ButtonRole.STANDARD)
		item.set_meta("picker_value",key)
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.disabled = key in unavailable
		item.clip_text = true
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_fit_protocol_picker_control(item,44,122,16,37)
		if weapon_profiles:
			var profile := _weapon_choice_profile(key)
			if not profile.is_empty():
				_add_weapon_choice_profile(item,profile)
		if not item.disabled and (focus == null or key == selected):
			focus = item
	var close := _button(_dialog_actions(panel),DemoLocale.text("閉じる"),_close_protocol_picker,"CloseProtocolPicker")
	_fit_protocol_picker_control(close,38,100,16,37)
	var rows := _protocol_picker_rows
	var fit := func():
		var maximum := Vector2(900,1060) if _screen.size.x < _screen.size.y else Vector2(510,396)
		_fit_list_dialog(panel,rows,maximum)
	_protocol_picker.resized.connect(fit)
	rows.minimum_size_changed.connect(fit)
	fit.call()
	(focus if focus != null else close).grab_focus()

func _weapon_choice_profile(key: String) -> String:
	if key == Combat.GEAR_PREFIX or not key.begins_with(Combat.GEAR_PREFIX):
		return ""
	var instance := game.module_instance(int(key.trim_prefix(Combat.GEAR_PREFIX)))
	if instance.is_empty():
		return ""
	var values := game.module_values(instance)
	if not values.has("weapon"):
		return ""
	var attribute := DemoLocale.text(Modules.ATTRIBUTES[values.weapon.attribute])
	return "%s · %s" % [attribute,_weapon_effect_value(values)]

func _add_weapon_choice_profile(item: Button, profile: String) -> void:
	# ボタンの名前と選択・フォーカス処理は残し、見た目だけを武器名と概要に分ける。
	for color in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color","font_disabled_color"]:
		item.add_theme_color_override(color,Color.TRANSPARENT)
	var copy := _row(item,12)
	copy.name = "WeaponChoiceCopy"
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := item.get_theme_stylebox("normal")
	copy.offset_left = style.get_margin(SIDE_LEFT)
	copy.offset_right = -style.get_margin(SIDE_RIGHT)
	var name_label := _label(copy,item.text,16,MUTED if item.disabled else TEXT)
	name_label.name = "WeaponChoiceName"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var detail := _label(copy,profile,12,MUTED)
	detail.name = "WeaponChoiceProfile"
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	item.accessibility_description = profile
	for label: Label in [name_label,detail]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var fit := func():
		var portrait := _screen.size.x < _screen.size.y
		name_label.add_theme_font_size_override("font_size",37 if portrait else 16)
		detail.add_theme_font_size_override("font_size",27 if portrait else 12)
	_protocol_picker.resized.connect(fit)
	fit.call()

func _fit_protocol_picker_control(control: Control, height: float, tall_height: float, font: int, tall_font: int) -> void:
	var fit := func():
		var portrait := _screen.size.x < _screen.size.y
		control.custom_minimum_size.y = tall_height if portrait else height
		control.add_theme_font_size_override("font_size",tall_font if portrait else font)
	_protocol_picker.resized.connect(fit)
	fit.call()

func _close_protocol_picker(restore_focus := true) -> void:
	if is_instance_valid(_protocol_picker):
		_protocol_picker.get_parent().remove_child(_protocol_picker)
		_protocol_picker.queue_free()
	_protocol_picker = null
	_protocol_picker_scroll = null
	_protocol_picker_rows = null
	if restore_focus and is_instance_valid(_protocol_picker_opener):
		_protocol_picker_opener.grab_focus()
	_protocol_picker_opener = null

func _handle_protocol_picker(event: InputEvent) -> bool:
	if is_instance_valid(_protocol_picker) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_protocol_picker()
		return true
	return false

func _handle_dialog_backdrop(event: InputEvent) -> bool:
	var layer: Control
	if is_instance_valid(_screen) and _screen.get_child_count() > 0:
		layer = _screen.get_child(-1) as Control
	var hole := _coach_overlay.highlight_rect() if is_instance_valid(_coach_overlay) else Rect2()
	return _dialog_backdrop.handle(event,layer,_active_touches.size(),hole)

func _handle_module_tabs_touch(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag
			or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION)):
		return false
	if not (_organize or (_editor and _tab == "parts")) or is_instance_valid(_coach_overlay) \
			or is_instance_valid(_protocol_picker) or not is_instance_valid(_screen):
		return false
	var navigation := _screen.find_child("ReserveFamilyNavigation" if _organize else "PartFamilyNavigation",
		true,false) as ModuleFamilyNavigator
	return navigation != null and navigation.handle_tabs_touch(event)

func _handle_list_touch(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag
			or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION)):
		return false
	var layer: Control
	if is_instance_valid(_screen) and _screen.get_child_count() > 0 and not is_instance_valid(_coach_overlay):
		layer = _screen.get_child(-1) as Control
	return _list_touch_scroll.handle(event,layer,get_viewport())

func _battle() -> void:
	var battle := game.combat
	var panel := _overlay(945,590)
	panel.get_parent().name = "BattlePanel"
	panel.add_theme_constant_override("separation",6)
	var heading := _row(panel,12)
	var title := _label(heading,DemoLocale.text("交戦   /   ROUND %02d") % battle.round_number,25,TEXT)
	title.name = "BattleRoundTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_affinity_space(title)
	var indicators := _row(heading,32)
	_battle_glyph_legend(indicators)
	_label(indicators,DemoLocale.text("エネルギー %d") % game.maintenance,16,LIME)
	var formation := _row(panel,8)
	formation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	formation.size_flags_stretch_ratio = BATTLE_STAGE_WEIGHT
	formation.name = "BattleFormation"
	var digits := 1
	for actor: Dictionary in battle.allies + battle.enemies:
		digits = maxi(digits,str(actor.max_hp).length())
	var hp_font := get_theme_default_font()
	var hp_width := ceilf(hp_font.get_string_size("0".repeat(digits),HORIZONTAL_ALIGNMENT_LEFT,-1,BATTLE_INFO_FONT).x)
	_fighters(formation,battle.allies,hp_width,true,battle.hate_percentages() if game.data.has("campaign") else {})
	_formation_board(formation,battle.allies,true)
	_formation_board(formation,battle.enemies,false)
	_battle_attack_effects.clear()
	_fighters(formation,battle.enemies,hp_width)
	var card := _card(panel,PANEL,EDGE,12)
	card.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	if battle.history.is_empty():
		_label(_battle_log_row(card,Color.TRANSPARENT),DemoLocale.text("交戦開始"),16,MUTED).name = "BattleLogStart"
	_append_battle_log(card,battle)
	var controls := _row(panel,8)
	var retreat := _button(controls,DemoLocale.text("逃走"),func(): _act(game.try_retreat),"RetreatBattle",ButtonRole.DANGER)
	retreat.disabled = not battle.can_retreat()
	retreat.tooltip_text = DemoLocale.text("成功率 %s%%") % str(snappedf(battle.retreat_chance(),0.1))
	if battle.retreat_failed:
		_label(controls,DemoLocale.text("逃走失敗") if battle.can_retreat() else DemoLocale.text("逃走失敗 / 次ラウンドで再試行"),14,RED).name = "RetreatFeedback"
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(space)
	_button(controls,DemoLocale.text("標準速度") if _fast else DemoLocale.text("高速"),func(): _fast = not _fast; _render(),"BattleSpeed")
	_button(controls,DemoLocale.text("再開") if _paused else DemoLocale.text("一時停止"),func(): _paused = not _paused; _render(),"PauseBattle",
		ButtonRole.PRIMARY if _paused else ButtonRole.STANDARD)
	_button(controls,DemoLocale.text("1 行動進める"),_step_battle,"StepBattle").disabled = not _paused

func _battle_affinity_space(title: Label) -> void:
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(slot)
	var fit := func():
		var text_width := title.get_theme_font("font").get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,title.get_theme_font_size("font_size")).x
		slot.position.x = ceilf(text_width) + 12.0
		slot.size = Vector2(maxf(0.0,title.size.x-slot.position.x),title.size.y)
	title.resized.connect(fit)
	_add_affinity_diagram(slot,true)
	fit.call()

func _add_affinity_diagram(slot: Control, centered: bool) -> void:
	var diagram := AttributeAffinityDiagram.new()
	slot.add_child(diagram)
	var fit := diagram.fit_to_slot.bind(slot,centered)
	slot.resized.connect(fit)
	fit.call()

func _battle_glyph_legend(parent: HBoxContainer) -> void:
	var legend := GridContainer.new()
	legend.columns = Modules.ATTRIBUTES.size()+2
	legend.add_theme_constant_override("h_separation",16)
	legend.add_theme_constant_override("v_separation",3)
	parent.add_child(legend)
	legend.name = "BattleGlyphLegend"
	legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for key: String in Modules.ATTRIBUTES:
		_battle_legend_item(legend,key,DemoLocale.text(Modules.ATTRIBUTES[key]))
	_battle_legend_item(legend,"frame",DemoLocale.text("対属性・効果"),true)
	_battle_legend_item(legend,"armor",DemoLocale.text("装甲"))
	for key: String in Modules.STATUS_NAMES:
		_battle_legend_item(legend,key,DemoLocale.text(Modules.STATUS_NAMES[key]))
	_battle_legend_item(legend,"actions_2",DemoLocale.text("%d行動") % 2)
	_battle_legend_item(legend,"actions_3",DemoLocale.text("%d行動") % 3)

func _battle_legend_item(parent: Control, key: String, title: String, outlined := false) -> void:
	var entry := _row(parent,3)
	entry.name = "LegendResistance" if outlined else "Legend_" + key
	BattleGlyph.add(entry,key,title,outlined,true)
	_label(entry,title,11,MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _save_battle_log_position() -> void:

	if not is_instance_valid(_battle_log):
		return
	if game == null or game.combat != _logged_battle:
		_battle_log = null
		_battle_lines = null
		_logged_battle = null
		_battle_log_offset = -1
		return
	var bar := _battle_log.get_v_scroll_bar()
	var offset := _battle_log.scroll_vertical
	_battle_log_offset = -1 if offset + 2 >= bar.max_value - bar.page else offset
	_battle_log.get_parent().remove_child(_battle_log)

func _append_battle_log(parent: VBoxContainer, battle: Combat) -> void:
	if _battle_log == null:
		_logged_battle = battle
		_battle_lines = _scroll(parent)
		_battle_log = _battle_lines.get_parent() as ScrollContainer
		_battle_log.name = "BattleLogScroll"
		_battle_lines.name = "BattleLogRows"
	else:
		parent.add_child(_battle_log)

	var count := _battle_lines.get_child_count()
	if count > 0 and count < battle.history.size():
		var previous := _battle_lines.get_child(-1)
		previous.get_node("BattleEventMarker").color = Color.TRANSPARENT
		previous.find_child("LatestBattleEvent",true,false).name = "BattleEventHeadline"
	if count < battle.history.size():
		var font := parent.get_theme_font("font","Label")
		var name_widths := _battle_log_name_widths(battle,font)
		for index in range(count,battle.history.size()):
			_battle_event(_battle_lines,battle.history[index],index == battle.history.size() - 1,name_widths.x,name_widths.y)
	_restore_battle_scroll.call_deferred(parent,_battle_log,_battle_log_offset)

func _battle_log_name_widths(battle: Combat, font: Font) -> Vector2:
	var actor_width := 32.0
	var group_width := 0.0
	var separator := ceilf(font.get_string_size("、",HORIZONTAL_ALIGNMENT_LEFT,-1,LOG_FONT_SIZE).x)
	# 履歴で幅を変えず、同じ陣営の最大三体分を先に確保する。
	for team: Array in [battle.allies,battle.enemies]:
		var widths: Array[float] = []
		for actor: Dictionary in team:
			var width := ceilf(font.get_string_size(DemoLocale.display(actor.name),HORIZONTAL_ALIGNMENT_LEFT,-1,LOG_FONT_SIZE).x)
			widths.append(width)
			actor_width = maxf(actor_width,width)
		widths.sort()
		var reserved := 0.0
		for i in mini(widths.size(),3):
			reserved += widths[-1-i] + (separator if i > 0 else 0.0)
		group_width = maxf(group_width,reserved)
	return Vector2(minf(actor_width,LOG_NAME_MAX_WIDTH),minf(maxf(actor_width,group_width),LOG_TARGET_MAX_WIDTH))

func _restore_battle_scroll(parent: Control, scroll: ScrollContainer, offset: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(scroll) and scroll.get_parent() == parent:
		scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value) if offset < 0 else offset

func _formation_board(parent: Control, actors: Array, allied: bool) -> void:
	var board := _card(parent,PANEL,EDGE,8)
	board.get_parent().name = "BattleAllyFormation" if allied else "BattleEnemyFormation"
	var dimensions := Formation.ALLY_SIZE if allied else Formation.ENEMY_SIZE
	var grid := _formation_grid(board,dimensions,BATTLE_CELL_EDGE,"AllyFormationGrid" if allied else "EnemyFormationGrid")
	for index in dimensions.x * dimensions.y:
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2.ONE * BATTLE_CELL_EDGE
		tile.add_theme_stylebox_override("panel",_style(INK,EDGE,2))
		grid.add_child(tile)
	var field := grid.get_parent() as Control
	field.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	if not allied and actors.any(func(actor: Dictionary) -> bool: return actor.key == "inheritance" and int(actor.hp) > 0):
		field.add_child(InheritanceBoardLattice.new(dimensions,BATTLE_CELL_EDGE+BATTLE_CELL_GAP,BATTLE_CELL_EDGE))
	var kind := Crest.Kind.UNIT if allied else Crest.Kind.ENEMY
	for actor: Dictionary in actors:
		var footprint: Vector2i = actor.get("formation_size",Formation.UNIT_SIZE)
		var scale := sqrt(float(footprint.x * footprint.y) / 4.0)
		var ai_form: bool = not allied and (bool(actor.get("named_ai",false))
			or game.data.enemies.get(actor.key,{}).get("catalog_family","") == "ai")
		var usable_edge := mini(footprint.x,footprint.y) * (BATTLE_CELL_EDGE + BATTLE_CELL_GAP) - BATTLE_CELL_GAP
		var wanted_edge := roundi(float(BATTLE_FORMATION_CREST_EDGE) * scale)
		var advanced := allied and not game.capstone(actor.key).is_empty()
		var crest_edge := usable_edge-6 if ai_form or advanced else mini(wanted_edge,usable_edge-2)
		var alive := int(actor.hp) > 0
		var dissolve_age := 0.0
		if not allied and not alive:
			var started := int(_enemy_dissolves.get(int(actor.row),-1))
			dissolve_age = float(Time.get_ticks_msec()-started)/1000.0
			if _fast or started < 0 or dissolve_age >= ENEMY_DISSOLVE_SECONDS:
				continue
		var frame := _formation_emblem(field,actor.formation_cell,BATTLE_CELL_EDGE + BATTLE_CELL_GAP,actor.get("crest_key",actor.key),kind,
			"FormationCrest_%s_%d" % [actor.team,actor.row],crest_edge,alive or not allied,false,footprint,actor,ai_form,advanced)
		if not allied and not alive:
			_dissolve_enemy_frame(frame,actor.row,dissolve_age)
		if alive and not actor.statuses.is_empty():
			_formation_status_layers(frame,actor,allied)
		var side := "%s_%d" % [actor.team,actor.row]
		if not _fast and _battle_attack_effects.has(side):
			var hit: Array = _battle_attack_effects[side]
			var attack_fx := BattleAttackFx.new(hit[0],hit[1],not allied)
			attack_fx.name = "BattleAttackFx_" + side
			frame.add_child(attack_fx)
			attack_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _dissolve_enemy_frame(frame: Control, row: int, age: float) -> void:
	var mark := frame.find_child("FormationCrest_enemy_%d" % row,true,false) as Control
	var fill := frame.get_theme_stylebox("panel") as StyleBoxFlat
	var base_fill := fill.bg_color.a
	var base_rim := fill.border_color.a
	var material := ShaderMaterial.new()
	material.shader = BattleEnemyDissolve
	material.set_shader_parameter("crest_extent",mark.custom_minimum_size)
	mark.material = material
	frame.name = "EnemyDissolve_%d" % row
	var update := func(progress: float):
		material.set_shader_parameter("progress",progress)
		var remainder := 1.0-smoothstep(0.02,1.0,progress)
		fill.bg_color.a = base_fill*remainder
		fill.border_color.a = base_rim*remainder
	var progress := age/ENEMY_DISSOLVE_SECONDS
	update.call(progress)
	var dissolve := frame.create_tween()
	dissolve.tween_method(update,progress,1.0,ENEMY_DISSOLVE_SECONDS-age)
	dissolve.tween_callback(frame.queue_free)


func _formation_status_layers(frame: Control, actor: Dictionary, allied: bool) -> void:
	for behind: bool in [true,false]:
		var effects := BattleStatusFx.new(actor.statuses,int(actor.row),allied,behind)
		if effects.active_statuses.is_empty():
			effects.free()
			continue
		var prefix := "FormationStatusBack" if behind else "FormationStatus"
		effects.name = "%s_%s_%d" % [prefix,actor.team,actor.row]
		frame.add_child(effects)
		if behind:
			frame.move_child(effects,0)
		effects.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _formation_grid(board: Control, dimensions: Vector2i, edge: int, identifier: String) -> GridContainer:
	var field := Control.new()
	field.custom_minimum_size = Vector2(dimensions) * (edge + BATTLE_CELL_GAP) - Vector2.ONE * BATTLE_CELL_GAP
	board.add_child(field)
	var grid := GridContainer.new()
	grid.name = identifier
	grid.columns = dimensions.x
	grid.add_theme_constant_override("h_separation",BATTLE_CELL_GAP)
	grid.add_theme_constant_override("v_separation",BATTLE_CELL_GAP)
	field.add_child(grid)
	return grid

func _ai_crest_role(base_key: String, required: bool) -> String:
	if base_key == "inheritance":
		return ""
	return "required" if required else "optional"


func _formation_emblem(field: Control, cell: Vector2i, pitch: int, key: String, kind: Crest.Kind,
		identifier: String, edge: int, alive: bool, selected := false, footprint := Formation.UNIT_SIZE, actor := {}, ai_form := false, advanced := false) -> Panel:
	var color := _identity_ink(key,kind)
	var frame := Panel.new()
	frame.position = Vector2(cell) * pitch
	frame.size = Vector2(footprint) * pitch - Vector2.ONE * BATTLE_CELL_GAP
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim := color if selected else (color.darkened(0.40) if alive else EDGE)
	var fill := Color(color,0.20 if selected else (0.10 if alive else 0.03))
	frame.add_theme_stylebox_override("panel",_style(fill,rim,3,2 if selected else 1))
	field.add_child(frame)
	var local_limit := ai_form and int(actor.get("hp",0)) > 0 and bool(actor.get("rematch_limit_visual",actor.get("guard_limit_visual",false)))
	if local_limit:
		frame.add_child(InheritanceBoardLattice.new(footprint,pitch,pitch-BATTLE_CELL_GAP,true))
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mark := _crest(center,key,kind,identifier,edge)
	if advanced:
		mark.enable_capstone_form(key)
	if kind == Crest.Kind.ENEMY and not actor.is_empty():
		if ai_form:
			mark.enable_ai_board(key,local_limit,int(actor.get("hp",0)) > 0 and not local_limit and actor.key != "inheritance",
				_ai_crest_role(str(actor.key),bool(actor.get("required_ai_visual",false))))
		elif bool(actor.get("machine",false)) and int(actor.get("hp",0)) > 0:
			mark.enable_machine_rotation()
		_apply_enemy_identity(mark,actor)
	if not alive:
		# VAULTの細い記号は、戦闘不能でも背景から判別できる明るさを残す。
		mark.modulate.a = 0.52 if kind == Crest.Kind.UNIT and key == "bulwark" else 0.32
	return frame

func _fighters(parent: Control, actors: Array, hp_width: float, allied := false, hate := {}) -> void:
	var card := _card(parent,PANEL,EDGE,8)
	card.get_parent().custom_minimum_size.x = BATTLE_INFO_WIDTH
	card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.get_parent().name = "BattleAllies" if allied else "BattleEnemies"
	var list: Control
	var display_actors := actors
	if allied:
		list = Control.new()
		list.custom_minimum_size.y = Formation.ALLY_SIZE.y * (BATTLE_CELL_EDGE+BATTLE_CELL_GAP) - BATTLE_CELL_GAP
		list.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		card.add_child(list)
		display_actors = actors.duplicate()
		display_actors.sort_custom(func(a: Dictionary,b: Dictionary): return _ally_fighter_cell(a).y < _ally_fighter_cell(b).y)
	else:
		list = _scroll(card)
	for actor: Dictionary in display_actors:
		var unit := _column(list,1)
		if allied:
			_align_ally_fighter(unit,_ally_fighter_cell(actor),actor.get("formation_size",Formation.UNIT_SIZE))
		var suffix := "%s_%d" % [actor.team,actor.row]
		var kind := Crest.Kind.UNIT if allied else Crest.Kind.ENEMY
		var color := _identity_ink(actor.key,kind)
		var rows := GridContainer.new()
		rows.columns = 2
		rows.add_theme_constant_override("h_separation",6)
		rows.add_theme_constant_override("v_separation",1)
		unit.add_child(rows)
		var identity := _row(rows,4)
		var crest_name: String = "BattleCrest_" + actor.key if allied else "EnemyCrest_%d" % actor.row
		var emblem := _crest(identity,actor.get("crest_key",actor.key),kind,crest_name,BATTLE_INFO_CREST_EDGE)
		if not allied:
			_apply_enemy_identity(emblem,actor)
			if int(actor.hp) <= 0:
				emblem.modulate.a = 0.0
		var label := _label(identity,actor.name,BATTLE_INFO_FONT,_identity_name_ink(actor.key,kind))
		label.name = "FighterName_" + suffix
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.accessibility_name = label.text
		var text_width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,BATTLE_INFO_FONT).x
		label.resized.connect(func(): label.tooltip_text = label.text if text_width > label.size.x else "")

		var offense_lane := _row(rows,0)
		offense_lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fighter_offense(offense_lane,actor,suffix)
		_fighter_active_statuses(offense_lane,actor,suffix)
		if allied and hate.has(actor.key):
			var focus_lane := _row(rows,0)
			var indent := Control.new()
			indent.custom_minimum_size.x = BATTLE_INFO_CREST_EDGE+identity.get_theme_constant("separation")
			focus_lane.add_child(indent)
			var share := _label(focus_lane,"%d%%" % int(hate[actor.key]),12,MUTED)
			share.name = "FighterHate_" + suffix
			share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			share.custom_minimum_size.x = ceilf(share.get_theme_font("font").get_string_size("100%",HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)
			share.tooltip_text = DemoLocale.text("通常の単体攻撃で狙われる確率")
			share.mouse_filter = Control.MOUSE_FILTER_PASS
			share.accessibility_name = "%s %s" % [share.tooltip_text,share.text]
		else:
			rows.add_child(Control.new())
		var defense_lane := _row(rows,0)
		defense_lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var defense := _fighter_icons(defense_lane,actor,suffix)
		var gap := Control.new()
		gap.custom_minimum_size.x = 7 if defense.visible else 0
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		defense_lane.add_child(gap)
		var hp_ink := _identity_name_ink(actor.key,kind) if allied and actor.key == "sift" else color
		_fighter_hp(defense_lane,actor,suffix,hp_width,hp_ink)
		_meter(unit,actor.hp,actor.max_hp,color).name = "FighterBar_" + suffix
		# 上下で左から2列目を揃え、1列目は名前に必要な幅だけ使う。
		var badge_width := maxf(offense_lane.get_combined_minimum_size().x,defense_lane.get_combined_minimum_size().x)
		var fixed_width := BATTLE_INFO_CREST_EDGE+identity.get_theme_constant("separation")+rows.get_theme_constant("h_separation")+badge_width
		var fit_name := func():
			var available := unit.size.x if unit.size.x > 0.0 else BATTLE_INFO_WIDTH-24.0
			label.custom_minimum_size.x = minf(ceilf(text_width)+1.0,maxf(0.0,floorf(available-fixed_width)))
		unit.resized.connect(fit_name)
		fit_name.call()

func _ally_fighter_cell(actor: Dictionary) -> Vector2i:
	return actor.get("formation_cell",Vector2i(0,int(actor.row)*Formation.UNIT_SIZE.y))

func _align_ally_fighter(unit: VBoxContainer, cell: Vector2i, footprint: Vector2i) -> void:
	var pitch := BATTLE_CELL_EDGE+BATTLE_CELL_GAP
	var middle := cell.y*pitch + (footprint.y*pitch-BATTLE_CELL_GAP)*0.5
	unit.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var fit := func():
		var half_height := unit.get_combined_minimum_size().y*0.5
		unit.offset_top = middle-half_height
		unit.offset_bottom = middle+half_height
	unit.minimum_size_changed.connect(fit)
	fit.call()

func _apply_enemy_identity(mark: Crest, actor: Dictionary) -> void:
	mark.apply_enemy_form(Combat.enemy_identity_form(actor))


func _fighter_active_statuses(parent: Control, actor: Dictionary, suffix: String) -> void:
	var statuses: Dictionary = actor.get("statuses",{})
	if int(actor.hp) <= 0 or statuses.is_empty():
		return
	var gap := Control.new()
	gap.custom_minimum_size.x = 8
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(gap)
	var badges := _row(parent,4)
	badges.name = "FighterActiveStatuses_" + suffix
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for key: String in Modules.STATUS_NAMES:
		var layers: Array = statuses.get(key,[])
		var count := layers.filter(func(layer: Dictionary) -> bool: return int(layer.get("turns",0)) > 0).size()
		if count == 0:
			continue
		var ink: Color = BattleGlyph.INK[key]
		var badge := PanelContainer.new()
		badge.name = "Active_" + key
		var fill := Color("#171a20").lerp(ink,0.31)
		var style := _style(fill,Color.TRANSPARENT,3,0,0)
		for side in [SIDE_LEFT,SIDE_RIGHT]:
			style.set_content_margin(side,4)
		badge.add_theme_stylebox_override("panel",style)
		badge.custom_minimum_size.y = 18
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var title := "%s ×%d" % [DemoLocale.text(Modules.STATUS_NAMES[key]),count]
		badge.tooltip_text = title
		badge.accessibility_name = title
		badges.add_child(badge)
		var contents := _row(badge,3)
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		BattleGlyph.add(contents,key,title).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var number := _label(contents,str(count),11,ink.lerp(Color("#c4c8cd"),0.38))
		number.name = "StatusStacks"
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _fighter_hp(parent: Control, actor: Dictionary, suffix: String, hp_width: float, ink: Color) -> void:
	var hp := _row(parent,3)
	var health := _label(hp,"HP",BATTLE_INFO_FONT,ink)
	health.name = "FighterHp_" + suffix
	health.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for value_key in ["Current","Divider","Max"]:
		var number := "/" if value_key == "Divider" else str(actor.hp if value_key == "Current" else actor.max_hp)
		var value := _label(hp,number,BATTLE_INFO_FONT,ink)
		value.name = "FighterHp%s_%s" % [value_key,suffix]
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if value_key != "Divider":
			value.custom_minimum_size.x = hp_width
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _fighter_offense(parent: Control, actor: Dictionary, suffix: String) -> HBoxContainer:
	var icons := _row(parent,BATTLE_INFO_ICON_GAP)
	icons.name = "FighterOffense_" + suffix
	icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for key: String in game.combat.offensive_glyphs(actor):
		var attribute := Modules.ATTRIBUTES.has(key)
		var label := DemoLocale.text("攻撃属性" if attribute else "付与効果")
		var meaning := DemoLocale.text(Modules.ATTRIBUTES[key] if attribute else Modules.STATUS_NAMES[key])
		BattleGlyph.add(icons,key,label+" "+meaning,false,true)
	var actions := Combat.actions_per_round(actor)
	if actions > 1:
		BattleGlyph.add(icons,"actions_%d" % actions,DemoLocale.text("%d行動") % actions,false,true)
	if float(actor.get("field_protection",1.0)) < 1.0:
		BattleGlyph.add(icons,"armor",DemoLocale.text("装甲"),false,true)
	icons.visible = icons.get_child_count() > 0
	return icons


func _fighter_icons(parent: Control, actor: Dictionary, suffix: String) -> HBoxContainer:
	var icons := _row(parent,BATTLE_INFO_ICON_GAP)
	icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icons.name = "FighterIcons_" + suffix
	var attribute: String = actor.get("armor_attribute","")
	if Modules.ATTRIBUTES.has(attribute):
		BattleGlyph.add(icons,attribute,DemoLocale.text("対属性 ") + DemoLocale.text(Modules.ATTRIBUTES[attribute]),true)
	var resistances: Array = actor.get("resistances",[])
	for key: String in Modules.STATUS_NAMES:
		if key in resistances:
			var title := "%s %s" % [DemoLocale.text("耐性"),DemoLocale.text(Modules.STATUS_NAMES[key])]
			BattleGlyph.add(icons,key,title,true).name = "Resistance_" + key
	icons.visible = icons.get_child_count() > 0
	return icons

func _battle_event(parent: Control, event: Dictionary, latest: bool, actor_width: float, target_width := 0.0) -> void:
	var action: String = _aligned_battle_module_action(event)
	var outcome := ""
	var amount := ""
	var extra := ""
	match event.kind:
		"pass":
			action = ""
			outcome = DemoLocale.text("行動なし")
			extra = DemoLocale.text("遅延で行動不能") if event.get("delay_pass",false) else DemoLocale.text("順番送り")
		"attack":
			outcome = DemoLocale.text("ダメージ")
			amount = str(event.damage)
			if int(event.get("defeated_count",0)) > 0:
				extra = DemoLocale.text("%d体撃破") % event.defeated_count
			elif event.get("defeated",false):
				extra = DemoLocale.text("撃破")
			elif event.get("guarded",false):
				extra = DemoLocale.text("防御で軽減")
		"status":
			outcome = DemoLocale.text("ダメージ")
			amount = str(event.damage)
			extra = DemoLocale.text("撃破") if event.get("defeated",false) else ""
		"support":
			if not event.get("failed",false):
				outcome = {"attack":"ATK","armor":"DEF","speed":"SPD","cyb":"CYB","hate":DemoLocale.text("ヘイト")}[event.stat]
				amount = "%+d" % event.amount
		"shield":
			outcome = DemoLocale.text("シールド")
			extra = event.get("shield_status","")
		"cleanse":
			action = DemoLocale.text("トリガー · ") + action
			outcome = DemoLocale.text("%s解除") % event.get("cleared_status","")
			amount = "%+d" % int(event.heal) if int(event.get("heal",0)) > 0 else ""
			extra = DemoLocale.text("エネルギー −%d") % event.spend if event.spend > 0 else ""
		"heal", "revive":
			if event.get("source") == "trigger":
				action = DemoLocale.text("トリガー · ") + action
			outcome = DemoLocale.text("蘇生" if event.kind == "revive" else "回復")
			amount = "+%d" % event.heal
			extra = DemoLocale.text("エネルギー −%d") % event.spend if event.spend > 0 else ""
		"guard":
			outcome = DemoLocale.text("防御態勢")
	if event.get("failed",false):
		outcome = DemoLocale.text("失敗")
		amount = ""
		extra = DemoLocale.text("エネルギー −%d") % event.spend if event.spend > 0 else ""
	elif event.kind == "attack":
		var details: Array[String] = []
		if not extra.is_empty():
			details.append(extra)
		if int(event.get("hits",1)) > 1:
			details.append("%d HIT" % event.hits)
		if not str(event.get("affinity","")).is_empty():
			details.append(event.affinity)
		if event.get("field_protected",false):
			details.append(DemoLocale.text("装甲軽減"))
		if event.has("resisted_status"):
			details.append(DemoLocale.text("遮断") + " " + event.resisted_status if event.get("shield_blocked",false)
				else DemoLocale.text("%sを防いだ") % event.resisted_status)
		elif event.has("status_name"):
			var count: int = event.get("status_count",1)
			details.append(event.status_name + (" ×%d" % count if count > 1 else "") + (DemoLocale.text("軽減") if event.get("resisted",false) else ""))
		for state: Dictionary in event.get("field_statuses",[]):
			if state.has("resisted_status"):
				var detail: String = DemoLocale.text("遮断") + " " + state.resisted_status if state.get("shield_blocked",false) \
					else DemoLocale.text("%sを防いだ") % state.resisted_status
				if not details.has(detail):
					details.append(detail)
			elif state.has("status_name"):
				details.append(state.status_name + (" ×%d" % int(state.status_count) if int(state.status_count) > 1 else "") + (DemoLocale.text("軽減") if state.get("resisted",false) else ""))
		for target: String in event.get("heal_locks",[]):
			var notice := DemoLocale.text("%s：感染で回復不可") % target
			if not details.has(notice):
				details.append(notice)
		for target: String in event.get("delay_locks",[]):
			var notice := DemoLocale.text("%s：遅延で行動不能") % target
			if not details.has(notice):
				details.append(notice)
		for spread: Dictionary in event.get("status_spreads",[]):
			var label := DemoLocale.text("%s → %s（遮断）") if spread.blocked else DemoLocale.text("%s → %s")
			var detail := label % [spread.status,spread.target]
			if not details.has(detail):
				details.append(detail)
		extra = " · ".join(details)
	if event.has("firmware_notice"):
		extra = event.firmware_notice if extra.is_empty() else event.firmware_notice + " · " + extra
	if event.has("follow_up"):
		var mark := DemoLocale.text("%d回目") % int(event.follow_up)
		extra = mark if extra.is_empty() else extra + " · " + mark
	if event.has("passive_names"):
		extra = " · ".join([extra,DemoLocale.text("・").join(event.passive_names)].filter(func(value): return not value.is_empty()))
	var color := (ENEMY_WHITE if event.team == "enemy" else ACCENT) if latest else Color.TRANSPARENT
	var body := _battle_log_row(parent,color,event)
	var columns := _row(body,LOG_COLUMN_GAP)
	columns.name = "LatestBattleEvent" if latest else "BattleEventHeadline"
	_battle_log_cell(columns,event.actor,actor_width,_identity_name_ink(event.actor_key,Crest.Kind.ENEMY if event.team == "enemy" else Crest.Kind.UNIT)).name = "LogActor"
	var arrow := _label(columns,"" if event.target.is_empty() else "→",LOG_FONT_SIZE,MUTED)
	arrow.name = "LogArrow"
	arrow.custom_minimum_size.x = 18
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_battle_log_cell(columns,event.target,maxf(actor_width,target_width),_battle_target_name_ink(event)).name = "LogTarget"
	var action_slot := MarginContainer.new()
	action_slot.name = "LogActionSlot"
	action_slot.add_theme_constant_override("margin_left",LOG_ACTION_INSET)
	columns.add_child(action_slot)
	_battle_log_action(action_slot,action,event)
	var result := _row(columns,4)
	result.name = "LogResult"
	result.custom_minimum_size.x = LOG_RESULT_WIDTH
	result.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var result_title := _label(result,outcome,LOG_FONT_SIZE,TEXT)
	result_title.name = "LogResultTitle"
	result_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if not amount.is_empty():
		var value := _label(result,amount,LOG_FONT_SIZE,TEXT)
		value.name = "LogResultValue"
		value.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_battle_log_cell(columns,extra,0,MUTED).name = "LogExtra"

func _aligned_battle_module_action(event: Dictionary) -> String:
	var key: String = event.action
	var display: String = event.get("field_action",game.action_name(key))
	for prefix in [Combat.GEAR_PREFIX,Combat.SUPPORT_PREFIX]:
		if not key.begins_with(prefix):
			continue
		var instance := game.module_instance(int(key.trim_prefix(prefix)))
		if not instance.is_empty():
			return Modules.align_module_name(display,game.data.items[instance.key].name)
	return display

func _battle_log_action(parent: Control, action: String, event: Dictionary) -> void:
	var line := _row(parent,4)
	line.custom_minimum_size.x = LOG_ACTION_WIDTH
	line.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var name_cell := _module_attack_label(line,action,LOG_FONT_SIZE)
	name_cell.name = "LogAction"
	name_cell.size_flags_horizontal = Control.SIZE_FILL
	var icons := _row(line,3)
	icons.name = "LogAttackGlyphs"
	icons.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if event.kind == "attack":
		var attribute: String = event.get("attack_attribute","")
		if Modules.ATTRIBUTES.has(attribute):
			BattleGlyph.add(icons,attribute,DemoLocale.text(Modules.ATTRIBUTES[attribute]))
		for key: String in event.get("attack_effects",[]):
			if Modules.STATUS_NAMES.has(key):
				BattleGlyph.add(icons,key,DemoLocale.text(Modules.STATUS_NAMES[key]))
	icons.visible = icons.get_child_count() > 0
	var glyph_space := icons.get_combined_minimum_size().x + 4.0 if icons.visible else 0.0
	var font := name_cell.get_theme_font("normal_font")
	var width := LOG_ACTION_WIDTH - glyph_space - 1.0
	var display := name_cell.get_parsed_text().replace("\n"," ")
	var size := _battle_log_font_size(font,display,width)
	var shown := display
	if _battle_text_width(font,shown,size) > width:
		var suffix := MODULE_ATTACK_SUFFIX if display.ends_with(MODULE_ATTACK_SUFFIX) else ""
		var prefix := display.trim_suffix(suffix) if not suffix.is_empty() else display
		while not prefix.is_empty() and _battle_text_width(font,prefix+"…"+suffix,size) > width:
			prefix = prefix.left(-1)
		shown = prefix + "…" + suffix
	name_cell.text = _module_attack_bbcode(shown)
	name_cell.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_cell.fit_content = false
	name_cell.clip_contents = true
	name_cell.add_theme_font_size_override("normal_font_size",size)
	name_cell.custom_minimum_size = Vector2(ceilf(_battle_text_width(font,shown,size))+1.0,font.get_height(LOG_FONT_SIZE))
	name_cell.accessibility_name = display
	if shown != display:
		name_cell.tooltip_text = display
		name_cell.mouse_filter = Control.MOUSE_FILTER_PASS
	# 文字が縮んでも記号は共通の行高で揃える。
	if icons.visible:
		icons.custom_minimum_size.y = font.get_height(LOG_FONT_SIZE)

func _module_attack_label(parent: Control, value: String, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("normal_font",get_theme_default_font())
	label.add_theme_font_size_override("normal_font_size",font_size)
	label.add_theme_color_override("default_color",TEXT)
	label.text = _module_attack_bbcode(DemoLocale.display(value))
	parent.add_child(label)
	return label

func _module_attack_bbcode(display: String) -> String:
	if display.ends_with(MODULE_ATTACK_SUFFIX):
		var module := display.trim_suffix(MODULE_ATTACK_SUFFIX).replace("[","[lb]")
		return "%s[color=#%s]%s[/color]" % [module,MODULE_ATTACK_SUFFIX_INK.to_html(false),MODULE_ATTACK_SUFFIX]
	return display.replace("[","[lb]")

func _battle_target_name_ink(event: Dictionary) -> Color:

	if event.target.is_empty():
		return TEXT
	if event.kind == "attack" and event.team == "ally":
		return ENEMY_WHITE
	if game.combat != null:
		for actor in game.combat.allies:
			if actor.name == event.target:
				return _identity_name_ink(actor.key)
	return ENEMY_WHITE if event.team == "enemy" and event.kind != "attack" else TEXT

func _battle_log_cell(parent: Control, value: String, width: float, color: Color) -> Label:
	var cell := _label(parent,value.replace("\n"," "),LOG_FONT_SIZE,color)
	var font := cell.get_theme_font("font")
	cell.custom_minimum_size = Vector2(width,font.get_height(LOG_FONT_SIZE))
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cell.accessibility_name = cell.text
	cell.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if width == 0.0:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fit := func():
		var available := cell.size.x if cell.size.x > 0.0 else width
		var size := _battle_log_font_size(font,cell.text,available)
		if cell.get_theme_font_size("font_size") != size:
			cell.add_theme_font_size_override("font_size",size)
		cell.tooltip_text = cell.text if _battle_text_width(font,cell.text,size) > available else ""
		cell.mouse_filter = Control.MOUSE_FILTER_PASS if not cell.tooltip_text.is_empty() else Control.MOUSE_FILTER_IGNORE
	cell.resized.connect(fit)
	fit.call()
	return cell

func _battle_text_width(font: Font, value: String, size: int) -> float:
	return font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x

func _battle_log_font_size(font: Font, value: String, width: float) -> int:
	var size := LOG_FONT_SIZE
	while size > LOG_MIN_FONT_SIZE and _battle_text_width(font,value,size) > width:
		size -= 1
	return size

func _battle_log_row(parent: Control, color: Color, event := {}) -> VBoxContainer:
	var row := _row(parent,8)
	var marker := ColorRect.new()
	marker.name = "BattleEventMarker"
	marker.custom_minimum_size.x = 3
	marker.color = color
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(marker)
	var slot := _row(row,0)
	slot.name = "BattleCrestSlot"
	slot.custom_minimum_size.x = LOG_CREST_EDGE
	slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if not event.is_empty():
		var kind := Crest.Kind.ENEMY if event.team == "enemy" else Crest.Kind.UNIT
		_crest(slot,event.get("crest_key",event.actor_key),kind,"BattleActorCrest",LOG_CREST_EDGE)
	var body := _column(row,2)
	body.name = "BattleEventBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return body

func _summary() -> Control:
	var report := game.summary
	var panel := _overlay(930,540)
	panel.get_parent().name = "ReportPanel"
	var title := DemoLocale.text(Combat.RESULTS[report.result])
	if report.result == "win":
		if report.get("campaign_kind") == "final":
			title = DemoLocale.text("継承システム停止")
		elif report.get("campaign_kind") == "probe":
			title = DemoLocale.text("%s 停止") % report.campaign_name
		elif report.boss:
			title = DemoLocale.text("旧人類 AI 停止")
	var banner := _row(panel,10)
	_label(banner,title,32,LIME if report.result == "win" else AMBER).name = "BattleResult"
	var summary := _column(banner,2)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rounds := DemoLocale.text("戦闘スキップ") if report.get("developer_skip",false) else DemoLocale.text("交戦結果  /  %02d ラウンド") % report.round
	_label(summary,rounds,15,ACCENT).name = "ReportRound"
	_label(summary,DemoLocale.text("撃破 %d") % report.defeated.size(),14,TEXT)
	_battle_supplies(panel,report)
	_report_protocol_rewards(panel,report)

	var columns := _row(panel,12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stats := _scroll(columns)
	var stats_scroll := stats.get_parent() as ScrollContainer
	stats_scroll.name = "ReportScroll"
	stats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_scroll.size_flags_stretch_ratio = 1.3
	_team_performance(stats,report.metrics)
	_outcome_details(stats,report)
	_growth_report(stats,report)
	_report_actions(stats,report)

	var rewards := _card(columns,PANEL,EDGE,8)
	var reward_panel := rewards.get_parent() as PanelContainer
	reward_panel.name = "ReportRewards"
	reward_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compute_reward(rewards)
	if report.result == "wipe":
		_wrap(rewards,DemoLocale.text("ユニットのリストアで演算資源を消費し、保有0"),14,AMBER).name = "ComputeRestore"
	var count := _reward_count(rewards)
	var list := _scroll(rewards)
	list.get_parent().name = "ReportRewardScroll"
	_reward_rows(list,count)
	_reward_actions(rewards,"ContinueBattle",true)
	return _screen.get_child(-1) as Control

func _show_protocol_analysis(report: Control, families: Array, knockouts: Array) -> void:
	report.process_mode = Node.PROCESS_MODE_DISABLED
	var body := _story_layer("ProtocolAnalysisNotice",704.0,true)
	_story_copy(body,DemoLocale.text("戦闘ログを解析"),30,48,TEXT).name = "ProtocolAnalysisTitle"
	for family: String in families:
		var name := DemoLocale.text(Modules.ATTRIBUTES.get(family,Modules.STATUS_NAMES.get(family,family)))
		var detail := DemoLocale.text("%s系統のプロトコルを解放") % name
		_story_copy(body,detail,22,40,LIME).name = "ProtocolAnalysisDetail" if family == families[0] else "ProtocolAnalysisFamily_"+family
	for key: String in knockouts:
		var detail := DemoLocale.text("プロトコル解放：")+Combat.target_name(key,game.data)
		_story_copy(body,detail,22,40,LIME).name = "ProtocolAnalysisSpecial_"+key
	var shade := _story_shade
	var finish := _dismiss_protocol_analysis.bind(report,shade)
	var done := _story_continue(body,finish,"CloseProtocolAnalysis")
	done.disabled = true
	_story_transition = shade.create_tween()
	_story_transition.tween_interval(PROTOCOL_REPORT_LEAD)
	_story_transition.tween_callback(func():
		done.disabled = false
		done.grab_focus())
	_fade_in_story_layer(shade)
	var actions := done.get_parent() as HBoxContainer
	if OS.has_feature("web"):
		var fit_actions := _fit_protocol_actions.bind(body,actions)
		body.item_rect_changed.connect(fit_actions)
		var window := get_window()
		window.size_changed.connect(fit_actions)
		shade.tree_exiting.connect(func(): window.size_changed.disconnect(fit_actions))
		fit_actions.call_deferred()
	shade.gui_input.connect(func(event: InputEvent):
		var tap: bool = event is InputEventScreenTouch and not event.pressed and not event.canceled
		var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
		if tap or click:
			shade.accept_event()
			if not done.disabled:
				_close_story_after_fade(finish))

func _fit_protocol_actions(body: Control, actions: HBoxContainer) -> void:
	if not is_instance_valid(actions) or body.size.x <= 0.0:
		return
	# Webでは、最小描画幅のためにキャンバスの右側がブラウザからはみ出すことがある。
	var pixels: Variant = JavaScriptBridge.eval("(() => {const c=document.getElementById('canvas');if(!c)return -1;const b=c.getBoundingClientRect();return b.width>0?Math.max(0,Math.min(b.right,window.innerWidth)-b.left)*c.width/b.width:-1;})()",true)
	if not (pixels is float or pixels is int) or float(pixels) < 0.0:
		return
	var right := (get_viewport().get_stretch_transform().affine_inverse()*Vector2(float(pixels),0.0)).x
	var available := clampf(right-body.global_position.x-40.0,0.0,body.size.x)
	actions.custom_minimum_size.x = available
	actions.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

func _dismiss_protocol_analysis(report: Control, shade: Control) -> void:
	game.summary.erase("protocol_analysis")
	game.summary.erase("protocol_special")
	_screen.remove_child(shade)
	shade.queue_free()
	_story_shade = null
	_story_fading_out = false
	report.process_mode = Node.PROCESS_MODE_INHERIT
	var next := report.find_child("ContinueBattle",true,false) as Button
	if next != null and not next.disabled:
		if _controller_active:
			_controller_focus(next)
		else:
			next.grab_focus()

func _report_protocol_rewards(parent: Control, report: Dictionary) -> void:
	var unlocked := PackedStringArray()
	for key: String in ["protocol_unlocked","protocol_analysis_drop"]:
		var value: String = report.get(key,"")
		if not value.is_empty():
			unlocked.append(value)
	if not unlocked.is_empty():
		_wrap(parent,DemoLocale.text("プロトコル解放：")+DemoLocale.text("、").join(unlocked),14,LIME).name = "ProtocolUnlock"

func _growth_report(parent: Control, report: Dictionary) -> void:
	var advanced := {}
	for entry: Dictionary in report.get("level_ups",[]):
		advanced[entry.key] = entry
	if not report.metrics.is_empty():
		var grid := GridContainer.new()
		grid.name = "ReportGrowthGrid"
		grid.columns = 4
		grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		grid.add_theme_constant_override("h_separation",12)
		grid.add_theme_constant_override("v_separation",4)
		parent.add_child(grid)
		for key: String in report.metrics:
			var actor: Dictionary = report.metrics[key]
			var leveled := advanced.has(key)
			_label(grid,actor.name,14,_identity_name_ink(key)).name = "ReportGrowthName_" + key
			var xp := int(report.xp_awards.get(key,{}).get("xp",0))
			_label(grid,"EXP +%d" % xp,14,MUTED).name = "ReportExperience_" + key
			var current := int(game.stats(key).level)
			_label(grid,"Lv.%d" % current,14,LIME if leveled else MUTED).name = "ReportLevel_" + key
			var change := _label(grid,"↑" if leveled else "",14,LIME)
			change.name = "ReportLevelChange_" + key
			if leveled:
				change.tooltip_text = DemoLocale.text("%s   レベルアップ   Lv.%d") % [DemoLocale.display(actor.name),current]
				change.accessibility_name = change.tooltip_text
				change.mouse_filter = Control.MOUSE_FILTER_PASS
	for entry: Dictionary in advanced.values():
		if entry.has("learned_passive"):
			_label(parent,DemoLocale.text("習得　%s") % entry.learned_passive,14,LIME)
	var gained := int(report.get("capacity_gained",0))
	if gained > 0:
		_label(parent,DemoLocale.text("総容量 +%d") % gained,14,LIME)

func _battle_supplies(parent: Control, report: Dictionary) -> void:
	var left := int(report.starting_maintenance - report.total_spend)
	_wrap(parent,DemoLocale.text("エネルギー   戦闘中回復 %d   /   戦後回復 %d   /   合計 %d   ·   残り %d") %
		[report.battle_spend,report.after_spend,report.total_spend,left],14,MUTED).name = "ExpenseBreakdown"

func _team_performance(parent: Control, metrics: Dictionary) -> void:
	var team := _card(parent,PANEL,EDGE,8)
	team.get_parent().name = "ReportTeam"
	_label(team,DemoLocale.text("実績"),16,ACCENT)
	var layout := _row(team,12)
	var ring := BattleReportRing.new(metrics)
	ring.name = "ReportTeamRing"
	layout.add_child(ring)

	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation",10)
	table.add_theme_constant_override("v_separation",5)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	layout.add_child(table)
	_label(table,"",14,MUTED)
	for field in BattleReportRing.METRICS:
		var heading_group := _row(table,4)
		heading_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading_group.alignment = BoxContainer.ALIGNMENT_END
		_report_swatch(heading_group,"ReportMetricSwatch_" + field,ring.metric_color(field))
		var heading := _label(heading_group,BattleReportRing.METRICS[field][0],14,MUTED)
		heading.name = "ReportMetricHeading_" + field
		if field == "healing":
			heading.mouse_filter = Control.MOUSE_FILTER_PASS
			heading.tooltip_text = DemoLocale.text("戦闘中にユニットが回復した量")
	var total_heading := _label(table,DemoLocale.text("合計"),15,TEXT)
	total_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for field in BattleReportRing.METRICS:
		_report_metric_cell(table,str(ring.totals[field]),23,TEXT).name = "ReportTotal_" + field

	for key in metrics:
		var actor: Dictionary = metrics[key]
		var identity := _row(table,4)
		_crest(identity,key,Crest.Kind.UNIT,"ReportCrest_" + key,18)
		var name := _label(identity,actor.name,15,_identity_name_ink(key))
		name.name = "ReportUnit_" + key
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for field in BattleReportRing.METRICS:
			var total := ring.totals[field]
			var amount := int(actor[field])
			var share := "%d%%" % roundi(100.0*amount/total) if total > 0 else "—"
			var cell := _report_metric_cell(table,share,15,TEXT if total > 0 else MUTED)
			cell.name = "ReportShare_%s_%s" % [key,field]
			cell.mouse_filter = Control.MOUSE_FILTER_PASS
			cell.tooltip_text = "%s · %s %d / %d" % [DemoLocale.display(actor.name),DemoLocale.text(BattleReportRing.METRICS[field][0]),amount,total]

func _report_swatch(parent: Control, identifier: String, color: Color) -> void:
	var swatch := ColorRect.new()
	swatch.name = identifier
	swatch.color = color
	swatch.custom_minimum_size = Vector2(7,7)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(swatch)

func _report_metric_cell(parent: Control, value: String, font_size: int, color: Color) -> Label:
	var cell := _label(parent,value,font_size,color)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return cell

func _report_actions(parent: Control, report: Dictionary) -> void:
	_label(parent,DemoLocale.text("行動の集計"),16,ACCENT).name = "ReportActionsHeading"
	for key in report.metrics:
		var body := _card(parent,PANEL,EDGE,8)
		var identity := _row(body,6)
		identity.name = "ActionIdentity_" + key
		_crest(identity,key,Crest.Kind.UNIT,"ActionReportCrest_" + key,18)
		_label(identity,report.metrics[key].name,15,_identity_name_ink(key)).name = "ActionUnit_" + key

		var rows: Array = report.ranked_actions[key]
		if rows.is_empty():
			_label(body,DemoLocale.text("実行なし"),14,MUTED).name = "ReportNoActions_" + key
			continue
		var table := GridContainer.new()
		table.name = "ReportActionTable_" + key
		table.columns = 3
		table.add_theme_constant_override("h_separation",10)
		table.add_theme_constant_override("v_separation",4)
		body.add_child(table)
		var type_heading := _label(table,DemoLocale.text("種別"),13,MUTED)
		type_heading.custom_minimum_size.x = type_heading.get_minimum_size().x + 8.0
		_label(table,DemoLocale.text("内容"),13,MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(table,DemoLocale.text("回数"),13,MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for entry in rows:
			var trigger: bool = entry.source == "trigger"
			var kind := _label(table,DemoLocale.text("トリガー") if trigger else DemoLocale.text("プロトコル"),14,ACCENT if trigger else MUTED)
			kind.custom_minimum_size.x = kind.get_minimum_size().x + 8.0
			kind.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			var content := _module_attack_label(table,entry.content,14)
			content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var count := _label(table,DemoLocale.text("%d 回") % entry.count,14,TEXT)
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			count.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

func _outcome_details(parent: Control, report: Dictionary) -> void:
	if report.result == "wipe":
		_wrap(parent,DemoLocale.text("味方が全滅したため帰還"),15,AMBER).name = "OutcomeDetails"
		var last: Dictionary = report.last_action
		if last.get("kind") == "attack" and last.team == "enemy":
			var hit := _row(parent,6)
			_label(hit,DemoLocale.text("最後の被弾"),15,AMBER).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_crest(hit,last.get("crest_key",last.actor_key),Crest.Kind.ENEMY,"LastAttackerCrest",22)
			var detail := _wrap(hit,DemoLocale.text("%s → %s  ダメージ %d") % [last.actor,last.target,last.damage],15,AMBER)
			detail.name = "LastHit"
			detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label(parent,DemoLocale.text("帰還先  %s") % game.base_name(game.registered_base),14,MUTED)
	elif report.result == "retreat":
		_wrap(parent,DemoLocale.text("逃走時の報酬は撃破済みの敵だけが対象"),15,AMBER).name = "OutcomeDetails"
	elif report.result == "escape":
		_wrap(parent,DemoLocale.text("HPとエネルギーが変わらず敵が逃走し、撃破済みの敵だけが報酬の対象"),15,AMBER).name = "OutcomeDetails"

func _dialog_actions(panel: Control) -> HBoxContainer:
	var actions := _row(panel,8)
	actions.alignment = BoxContainer.ALIGNMENT_END
	return actions

func _overlay(width: float, height: float, compact := false, dismiss := Callable(), expand_width := true) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(INK,0.84)
	_screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _card(center,DIALOG_FILL,DIALOG_EDGE,18)
	var box := panel.get_parent() as PanelContainer
	if dismiss.is_valid():
		shade.set_meta(DialogBackdrop.PANEL,box)
		shade.set_meta(DialogBackdrop.DISMISS,dismiss)
	box.custom_minimum_size = Vector2(width,height)
	if height > 0:
		var fit := _fit_overlay.bind(box,Vector2(width,height),compact,expand_width)
		_screen.resized.connect(fit)
		fit.call()
	return panel

func _fit_overlay(box: PanelContainer, minimum: Vector2, compact: bool, expand_width: bool) -> void:
	var available := _screen.size - Vector2(PAGE_MARGIN.x*2,OVERLAY_VERTICAL_INSET*2)
	var preferred := minimum if compact else minimum.max(_screen.size * Vector2(0.92,0.84))
	if not expand_width:
		preferred.x = minimum.x
	box.custom_minimum_size = preferred.min(available).max(Vector2.ZERO)

func _fit_list_dialog(panel: VBoxContainer, rows: VBoxContainer, preferred: Vector2,
	inset := Vector2(PAGE_MARGIN.x,OVERLAY_VERTICAL_INSET)) -> void:
	var box := panel.get_parent() as PanelContainer
	var scroll := rows.get_parent() as ScrollContainer
	var available := _screen.size - inset*2
	var margins := box.get_theme_stylebox("panel").get_minimum_size()
	var fixed_height := margins.y + panel.get_theme_constant("separation") * (panel.get_child_count()-1)
	for child: Control in panel.get_children():
		if child != scroll:
			fixed_height += child.get_combined_minimum_size().y
	var max_list_height := maxf(0.0,minf(preferred.y,available.y)-fixed_height)
	scroll.custom_minimum_size.y = minf(rows.get_combined_minimum_size().y,max_list_height)
	box.custom_minimum_size.x = minf(preferred.x,available.x)

func _identity_ink(key: String, kind: Crest.Kind) -> Color:
	return Crest.unit_color(key) if kind == Crest.Kind.UNIT else ENEMY_WHITE

func _identity_name_ink(key: String, kind: Crest.Kind = Crest.Kind.UNIT) -> Color:
	var color := _identity_ink(key,kind)
	return color.lightened(0.22) if kind == Crest.Kind.UNIT else color

func _tint_unit_button(button: Button, key: String, kind: Crest.Kind = Crest.Kind.UNIT) -> void:
	var color := _identity_name_ink(key,kind)
	for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,color)

func _crest(parent: Control, key: String, kind: Crest.Kind, identifier: String, edge: int) -> Crest:
	if kind == Crest.Kind.ENEMY and game != null:
		var profile: Dictionary = game.data.enemies.get(key,{})
		key = profile.get("catalog_parent",key)
	var mark := Crest.new(key,kind,_identity_ink(key,kind),edge)
	mark.name = identifier
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(mark)
	return mark

func _inset(parent: Control, x: int, y: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",x)
	margin.add_theme_constant_override("margin_right",x)
	margin.add_theme_constant_override("margin_top",y)
	margin.add_theme_constant_override("margin_bottom",y)
	parent.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return margin

func _column(parent: Control, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func _row(parent: Control, gap: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	parent.add_child(box)
	return box

func _card(parent: Control, fill: Color, border: Color, padding: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := _style(fill,border,8)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_content_margin(side,padding)
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var content := _column(panel,6)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if parent is HBoxContainer else Control.SIZE_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return content

func _label(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = DemoLocale.display(value)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _wrap(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := _label(parent,value,size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _meter(parent: Control, current: float, maximum: float, color: Color, height := 5) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maximum
	bar.value = current
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",_style(INK,EDGE,2))
	bar.add_theme_stylebox_override("fill",_style(color,color,2,0))
	parent.add_child(bar)
	return bar

func _button(parent: Control, title: String, action: Callable, identifier := "", role: ButtonRole = ButtonRole.STANDARD) -> Button:
	var button := Button.new()
	button.text = DemoLocale.display(title)
	if not identifier.is_empty():
		button.name = identifier
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if role != ButtonRole.STANDARD:
		button.theme_type_variation = BUTTON_ROLES[role]
	parent.add_child(button)
	if action.is_valid():
		button.pressed.connect(action)
	return button

func _guide_confirm(parent: Control, action: Callable, identifier: String) -> Button:
	return _button(parent,"OK",action,identifier,ButtonRole.PRIMARY)

func _theme_button_role(palette: Theme, role: ButtonRole, fill: Color, rim: Color) -> void:
	var variant: StringName = BUTTON_ROLES[role]
	palette.set_type_variation(variant,&"Button")
	palette.set_stylebox("normal",variant,_style(fill,rim,5,1,9))
	palette.set_stylebox("hover",variant,_style(fill.lightened(0.025),rim.lightened(0.04),5,1,9))
	palette.set_stylebox("pressed",variant,_style(fill.darkened(0.12),rim,5,1,9))

func _scroll(parent: Control, initial := 0, card_inset := false, inset_name := "UnitCatalogScrollInset") -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	if initial > 0:
		scroll.set_deferred("scroll_vertical",initial)
	var content: Control = scroll
	if card_inset:
		var margin := MarginContainer.new()
		margin.name = inset_name
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for side: String in ["left","top","right","bottom"]:
			margin.add_theme_constant_override("margin_"+side,10 if side == "right" else 5)
		scroll.add_child(margin)
		content = margin
	var body := _column(content,7)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return body

func _style(fill: Color, border: Color, radius: int, thickness := 1, padding := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(thickness)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_content_margin(side,padding)
	return style

func _switch_icon(selected: bool, scale := 1.0) -> DPITexture:
	var edge := ACCENT if selected else FAINT
	var track := Color("#353535") if selected else Color("#202020")
	var knob := LIME if selected else MUTED
	# 描画倍率で再ラスタライズし、縦画面でも拡大で縁を荒らさない。
	var svg := ('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="18">'
		+ '<rect x="1.5" y="1.5" width="29" height="15" rx="7.5" fill="#%s" stroke="#%s"/>'
		+ '<circle cx="%d" cy="9" r="5" fill="#%s"/></svg>')
	return DPITexture.create_from_string(svg % [track.to_html(false),edge.to_html(false),
		23 if selected else 9,knob.to_html(false)],scale)

func _set_switch_icons(palette: Theme, type: StringName, scale_factor: float) -> void:
	var checked := _switch_icon(true,scale_factor)
	var unchecked := _switch_icon(false,scale_factor)
	palette.set_icon("checked",type,checked)
	palette.set_icon("unchecked",type,unchecked)
	# 左側に寄せてもONを示すつまみの向きを変えない。
	palette.set_icon("checked_mirrored",type,checked)
	palette.set_icon("unchecked_mirrored",type,unchecked)

func _game_theme() -> Theme:
	var palette := Theme.new()
	palette.default_font_size = 14
	palette.set_type_variation(PORTRAIT_TOGGLE,&"CheckButton")
	_set_switch_icons(palette,&"CheckButton",1.0)
	_set_switch_icons(palette,PORTRAIT_TOGGLE,float(DEVELOPER_TOGGLE_FONTS.y)/DEVELOPER_TOGGLE_FONTS.x)
	if OS.has_feature("web"):
		palette.default_font = WEB_FONT
	for node_type in ["Button","OptionButton"]:
		palette.set_color("font_color",node_type,TEXT)
		palette.set_color("font_hover_color",node_type,TEXT)
		palette.set_color("font_pressed_color",node_type,ACCENT)
		palette.set_color("font_focus_color",node_type,ACCENT)
		palette.set_color("font_disabled_color",node_type,FAINT)
		palette.set_stylebox("normal",node_type,_style(BUTTON_FILL,BUTTON_EDGE,5,1,9))
		palette.set_stylebox("hover",node_type,_style(BUTTON_FILL.lightened(0.03),Color("#404040"),5,1,9))
		palette.set_stylebox("pressed",node_type,_style(INK,Color("#404040"),5,1,9))
		palette.set_stylebox("disabled",node_type,_style(BUTTON_FILL.darkened(0.2),BUTTON_EDGE,5,1,9))
		var focus := _style(Color.TRANSPARENT,BUTTON_FOCUS,5,1)
		palette.set_stylebox("focus",node_type,focus)
	_theme_button_role(palette,ButtonRole.PRIMARY,Color("#171717"),Color("#383838"))
	_theme_button_role(palette,ButtonRole.SELECTED,BUTTON_FILL,Color("#494949"))
	_theme_button_role(palette,ButtonRole.DANGER,Color("#28191b"),Color("#5b393b"))
	palette.set_stylebox("panel","PopupMenu",_style(DIALOG_FILL,DIALOG_EDGE,5,1,7))
	palette.set_stylebox("hover","PopupMenu",_style(EDGE,EDGE,3))
	palette.set_color("font_color","PopupMenu",TEXT)
	palette.set_color("font_hover_color","PopupMenu",LIME)
	palette.set_constant("v_separation","PopupMenu",9)
	palette.set_stylebox("scroll","VScrollBar",_style(INK,INK,2,0,3))
	palette.set_stylebox("grabber","VScrollBar",_style(EDGE,EDGE,2))
	palette.set_stylebox("grabber_highlight","VScrollBar",_style(FAINT,FAINT,2))
	palette.set_stylebox("grabber_pressed","VScrollBar",_style(FAINT,FAINT,2))
	return palette

func _settings_text(ja: String, en: String) -> String:
	return en if DemoLocale.language() == "en" else ja

func _read_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(_preferences_path) == OK:
		var value: Variant = config.get_value("display","language","system")
		if value in LANGUAGE_MODES:
			_language_mode = value
	DemoLocale.apply(_language_mode)

func _set_language(index: int) -> void:
	if index < 0 or index >= LANGUAGE_MODES.size():
		return
	var mode: String = LANGUAGE_MODES[index]
	if mode == _language_mode:
		return
	_language_mode = mode
	DemoLocale.apply(mode)
	var config := ConfigFile.new()
	config.set_value("display","language",mode)
	_settings_result = "" if config.save(_preferences_path) == OK else "preferences"
	_render()
	var picker := _screen.find_child("DemoLanguage",true,false) as OptionButton
	if picker != null:
		picker.grab_focus()

func _save_warning(parent: Control) -> void:
	var warning := _story_copy(parent,_settings_text(
		"開発中のため、更新後のセーブデータの動作は保証されない",
		"This demo is in development. Updates may make saves unusable."),15,26,MUTED)
	warning.name = "SaveCompatibility"

func _show_entry() -> void:
	var panel := _overlay(520,0)
	_fit_portrait_panel_width(panel,560)
	panel.get_parent().name = "DemoEntry"
	_fit_sift_logo(_sift_logo(panel,"EntryLogo",PROLOGUE_LOGO_HEIGHT),PROLOGUE_LOGO_HEIGHT)
	_save_warning(panel)
	_entry_metrics(panel)
	if not _settings_result.is_empty():
		_settings_feedback(panel)
	var actions := _dialog_actions(panel)
	var resume := _settings_button(actions,_settings_text("ロード","Load"),_request_load,"EntryLoad")
	resume.disabled = not SaveSlot.exists(_save_path)
	var new_run := _settings_button(actions,_settings_text("はじめから","New game"),_begin_prologue,"StartNewGame",ButtonRole.PRIMARY)
	new_run.grab_focus()

func _entry_metrics(panel: VBoxContainer) -> void:
	var spacer := Control.new()
	spacer.name = "DemoMetricsGap"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(spacer)
	var row := _row(panel,8)
	var choice := CheckButton.new()
	choice.name = "DemoMetrics"
	choice.text = _settings_text("プレイ状況の送信","Send play statistics")
	choice.layout_direction = Control.LAYOUT_DIRECTION_RTL
	choice.text_direction = Control.TEXT_DIRECTION_LTR
	choice.button_pressed = _metrics_enabled
	choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var plain := StyleBoxEmpty.new()
	for state in ["normal","hover","pressed","hover_pressed","focus"]:
		choice.add_theme_stylebox_override(state,plain)
	for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
		choice.add_theme_color_override(state,MUTED)
	choice.add_theme_color_override("font_focus_color",TEXT)
	choice.add_theme_constant_override("h_separation",10)
	row.add_child(choice)
	_fit_orientation_control(choice,34,80,15,26)
	var screen := _screen
	var fit := func():
		var portrait := screen.size.x < screen.size.y
		spacer.custom_minimum_size.y = 26 if portrait else 15
		choice.theme_type_variation = PORTRAIT_TOGGLE if portrait else &""
	screen.resized.connect(fit)
	fit.call()
	choice.toggled.connect(func(on: bool): _metrics_enabled = on)
	_story_copy(panel,_settings_text("起動と各ブロックのクリア回数のみを集計","Counts game starts and block clears only"),15,26,MUTED)
	_story_copy(panel,_settings_text("個人やプレイの継続は追跡しない","No player or play history tracking"),15,26,MUTED)

func _begin_prologue() -> void:
	_fade_story_to_black(func():
		_entry_open = false
		_prologue_open = true
		_settings_result = ""
		_render())

func _settings_button(parent: Control, title: String, action: Callable, key: String,
		role := ButtonRole.STANDARD) -> Button:
	var button := _button(parent,title,action,key,role)
	_fit_orientation_control(button,38,78,16,29)
	return button

func _open_settings() -> void:
	_settings_open = true
	_settings_result = ""
	_render()

func _close_settings() -> void:
	_settings_open = false
	_settings_result = ""
	_save_prompt = ""
	_render()
	_restore_field_tool_focus("DemoSettings")

func _settings_panel() -> void:
	var panel := _overlay(510,0,false,_close_settings)
	panel.get_parent().name = "DemoSettingsPanel"
	_fit_portrait_panel_width(panel,510)
	_story_copy(panel,_settings_text("設定","Settings"),25,46,TEXT)
	var slot := _row(panel,12)
	var slot_label := _story_copy(slot,_settings_text("セーブデータ　1枠","Save data · 1 slot"),17,29,ACCENT)
	slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save := _settings_button(slot,_settings_text("セーブ","Save"),_request_save,"DemoSave")
	save.disabled = not SaveSlot.can_save(game)
	var load_button := _settings_button(slot,_settings_text("ロード","Load"),_request_load,"DemoLoad")
	load_button.disabled = not SaveSlot.exists(_save_path)
	_story_copy(panel,_settings_text("セーブ先はこのブラウザ内のみ","Saves stay in this browser on this device."),14,25,MUTED)
	_save_warning(panel)
	var language := _row(panel,12)
	var caption := _story_copy(language,_settings_text("言語","Language"),17,29,ACCENT)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var picker := OptionButton.new()
	picker.name = "DemoLanguage"
	picker.add_item(_settings_text("システム設定","System"))
	picker.add_item("日本語")
	picker.add_item(_settings_text("英語","English"))
	picker.select(LANGUAGE_MODES.find(_language_mode))
	picker.item_selected.connect(_set_language)
	language.add_child(picker)
	_fit_orientation_control(picker,38,78,16,29)
	picker.get_popup().add_theme_font_size_override("font_size",29 if _screen.size.x < _screen.size.y else 16)
	if not _settings_result.is_empty():
		_settings_feedback(panel)
	var close := _settings_button(_dialog_actions(panel),_settings_text("閉じる","Close"),_close_settings,
		"CloseDemoSettings",ButtonRole.PRIMARY)
	close.grab_focus()

func _settings_feedback(parent: Control) -> void:
	var line := ""
	match _settings_result:
		"saved": line = _settings_text("セーブした","Saved")
		"incompatible": line = _settings_text("このセーブデータは現行版に対応していない","This save is incompatible with the current version")
		"preferences": line = _settings_text("言語設定を保存できなかった","Could not save the language preference")
		"error": line = _settings_text("セーブデータを保存できなかった","Could not save the game")
	_story_copy(parent,line,15,26,LIME if _settings_result == "saved" else AMBER).name = "SaveFeedback"

func _request_save() -> void:
	if not SaveSlot.can_save(game):
		return
	if SaveSlot.exists(_save_path):
		_save_prompt = "save"
		_render()
	else:
		_commit_save()

func _request_load() -> void:
	if not SaveSlot.exists(_save_path):
		return
	if game != null and SaveSlot.signature(game) != _save_signature:
		_save_prompt = "load"
		_render()
	else:
		_commit_load()

func _close_save_prompt() -> void:
	_save_prompt = ""
	_render()

func _save_confirmation() -> void:
	var panel := _overlay(360,0,false,_close_save_prompt)
	panel.get_parent().name = "SaveConfirmPanel"
	_fit_portrait_panel_width(panel,360,760)
	var saving := _save_prompt == "save"
	var title := _settings_text("セーブを上書き","Overwrite save") if saving else _settings_text("セーブをロード","Load save")
	var message := _settings_text("既存のセーブデータを上書きする","Replace the existing save?") if saving else (
		_settings_text("保存していない進行は失われる","Unsaved progress will be lost."))
	_story_copy(panel,title,23,43,TEXT)
	_story_copy(panel,message,16,28,MUTED)
	var actions := _dialog_actions(panel)
	var cancel := _settings_button(actions,_settings_text("戻る","Back"),_close_save_prompt,"CancelSaveConfirm")
	_settings_button(actions,title,_commit_save if saving else _commit_load,"AcceptSaveConfirm",ButtonRole.DANGER)
	cancel.grab_focus()

func _commit_save() -> void:
	var status := SaveSlot.write(game,_save_path,_coach_seen)
	_save_prompt = ""
	_settings_result = "saved" if status == OK else "error"
	if status == OK:
		_save_signature = SaveSlot.signature(game)
	_render()

func _commit_load() -> void:
	_save_prompt = ""
	var loaded := Tuning.read_campaign() if _campaign_enabled else Tuning.read()
	var result: Dictionary = SaveSlot.read(loaded.data,_save_path) if loaded.get("error","").is_empty() else {}
	if result.get("error",ERR_FILE_CORRUPT) != OK or result.get("game") == null:
		_settings_result = "incompatible"
		_render()
		return
	var restored: Session = result.game
	if result.get("adjusted",false):
		restored.notice = _settings_text("一部の再開情報を現在のデモに合わせて調整した","Some resume details were adjusted for this version")
	_coach_seen.merge(result.get("coach_seen",{}),true)
	_start(restored)

func _can_hold_capacity_gauge() -> bool:
	return game != null and not game.completed and is_instance_valid(_capacity_gauge) and _capacity_gauge.can_process() and not is_instance_valid(_coach_overlay)

func _capacity_gauge_contains(point: Vector2) -> bool:
	var bounds := _capacity_gauge.get_global_rect()
	return point.distance_to(bounds.get_center()) <= minf(bounds.size.x,bounds.size.y)*0.46

func _cancel_developer_hold() -> void:
	_developer_pointer = DEVELOPER_NO_POINTER
	_developer_hold_elapsed = 0.0

func _handle_developer_hold(event: InputEvent) -> bool:
	if not _can_hold_capacity_gauge():
		_cancel_developer_hold()
		return false
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _active_touches.size() != 1 or _developer_pointer != DEVELOPER_NO_POINTER:
				_cancel_developer_hold()
				return false
			return _begin_developer_hold(event.index,event.position)
		if _developer_pointer == event.index:
			_cancel_developer_hold()
			return true
	elif event is InputEventScreenDrag and _developer_pointer == event.index:
		_check_developer_hold_motion(event.position)
		return true
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _active_touches.is_empty():
			return _begin_developer_hold(DEVELOPER_MOUSE_POINTER,event.position)
		if not event.pressed and _developer_pointer == DEVELOPER_MOUSE_POINTER:
			_cancel_developer_hold()
			return true
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _developer_pointer == DEVELOPER_MOUSE_POINTER:
		_check_developer_hold_motion(event.position)
	# A hidden input must not change normal clicks or gestures away from the graph.
	return false

func _begin_developer_hold(pointer: int, point: Vector2) -> bool:
	if _developer_pointer != DEVELOPER_NO_POINTER or not _capacity_gauge_contains(point):
		return false
	_developer_pointer = pointer
	_developer_press_origin = point
	_developer_hold_elapsed = 0.0
	return true

func _check_developer_hold_motion(point: Vector2) -> void:
	if point.distance_to(_developer_press_origin) > DEVELOPER_HOLD_SLOP or not _capacity_gauge_contains(point):
		_cancel_developer_hold()

func _update_developer_hold(delta: float) -> void:
	if _developer_pointer == DEVELOPER_NO_POINTER:
		return
	if not _can_hold_capacity_gauge():
		_cancel_developer_hold()
		return
	_developer_hold_elapsed += delta
	if _developer_hold_elapsed >= DEVELOPER_HOLD_SECONDS:
		_developer_open = true
		_render()

func _close_developer_layer() -> void:
	_developer_open = false
	_render()

func _developer_panel() -> void:
	var panel := _overlay(460,0,false,_close_developer_layer)
	panel.get_parent().name = "DeveloperPanel"
	_fit_portrait_panel_width(panel,460)
	_story_copy(panel,DemoLocale.text("開発者モード"),24,48,TEXT)
	_story_copy(panel,DemoLocale.text("動作確認用の設定　このプレイ内だけで有効"),14,30,MUTED)
	for key: String in DEVELOPER_OPTIONS:
		var section := _column(panel,1)
		var option: Array = DEVELOPER_OPTIONS[key]
		var toggle := CheckButton.new()
		toggle.name = "DeveloperToggle_"+key
		toggle.text = DemoLocale.text(option[0])
		toggle.button_pressed = game.developer[key]
		_fit_orientation_control(toggle,34,92,DEVELOPER_TOGGLE_FONTS.x,DEVELOPER_TOGGLE_FONTS.y)
		var viewport := _screen
		var fit_switch := func():
			toggle.theme_type_variation = PORTRAIT_TOGGLE if viewport.size.x < viewport.size.y else &""
		viewport.resized.connect(fit_switch)
		fit_switch.call()
		toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		section.add_child(toggle)
		_story_copy(section,option[1],13,32,MUTED)
		toggle.toggled.connect(func(on: bool):
			game.developer[key] = on
			if on and key != "show_collections":
				game._metrics_assisted = true)
	var actions := _dialog_actions(panel)
	var close := _button(actions,DemoLocale.text("閉じる"),_close_developer_layer,"CloseDeveloperTools",ButtonRole.PRIMARY)
	_fit_orientation_control(close,38,96,15,40)
	close.grab_focus()

func _fit_portrait_panel_width(panel: VBoxContainer, width: float, portrait_width := 1040.0) -> void:
	var box := panel.get_parent() as PanelContainer
	var screen := _screen
	var resize := func():
		box.custom_minimum_size.x = minf(portrait_width,screen.size.x-80.0) if screen.size.x < screen.size.y else width
	screen.resized.connect(resize)
	resize.call()

func _fit_orientation_control(control: Control, height: float, tall_height: float, font: int, tall_font: int) -> void:
	var screen := _screen
	var resize := func():
		var portrait := screen.size.x < screen.size.y
		control.custom_minimum_size.y = tall_height if portrait else height
		control.add_theme_font_size_override("normal_font_size" if control is RichTextLabel else "font_size",tall_font if portrait else font)
	screen.resized.connect(resize)
	control.tree_exiting.connect(func():
		if is_instance_valid(screen) and screen.resized.is_connected(resize):
			screen.resized.disconnect(resize),CONNECT_ONE_SHOT)
	resize.call()

func _warp_to(point: Vector2i) -> void:
	if game.developer_warp(point):
		_encounter_confirm_open = _can_confirm_encounter()
	_render()

func _compact_cell_color(point: Vector2i) -> Color:
	if not game.map_visible(point):
		return INK
	var tint := Color("#556270") if game.field_log(point).is_empty() else Color("#a78abf")
	match game.tile_at(point):
		"#":
			return Color("#292e35")
		"B","F":
			tint = Color("#75c8c2")
		"A","G":
			var site := game.encounter_site(point)
			var inheritance: bool = game.data.has("campaign") and site.get("kind") == "final"
			if not inheritance and (not site.is_empty() or not game.guard_post(point).is_empty()):
				tint = Color("#c0787a")
		"L","X","D":
			if not game.opened.has(point):
				tint = Color("#b09871")
		"C","P":
			if not game.emptied_chests.has(point):
				tint = Color("#7d9db6")
	if game.data.has("campaign") and game.sector_number(point) > mini(4,game.campaign_stage+1):
		return tint.darkened(0.29)
	return tint
