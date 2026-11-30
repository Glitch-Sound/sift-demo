extends Control
## 地図、編成、全自動戦闘を単一の操作画面に表示する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Combat := preload("res://game/combat.gd")
const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")
const Crest := preload("res://game/crest.gd")
const MapMarkers := preload("res://game/map_markers.gd")
const Lucide := preload("res://game/lucide.gd")
const WEB_FONT := preload("res://assets/fonts/JapaneseFallback.tres")
const INK := Color("#030405")
const PANEL := Color("#080a0d")
const LIFT := Color("#0d1116")
const EDGE := Color("#313943")
const TEXT := Color("#e9f2f0")
const MUTED := Color("#abbfc9")
const FAINT := Color("#839ba7")
const CYAN := Color("#8be3de")
const LIME := Color("#d9ef9e")
const AMBER := Color("#ffc782")
const RED := Color("#ff9b91")
const REPORT_METRICS := {
	"damage": ["与ダメージ", CYAN],
	"taken": ["被ダメージ", RED],
	"healing": ["回復", LIME],
}
const LOG_CREST_EDGE := 22
const KIND := Capacity.LABELS
const STAT := {"hp":"HP","attack":"攻撃","armor":"装甲","speed":"速度","power":"威力",
	"maintenance":"最大量","slots":"行数","triggers":"設定枠"}
const DIRECTIONS := {KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN,KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,
	KEY_W:Vector2i.UP,KEY_S:Vector2i.DOWN,KEY_A:Vector2i.LEFT,KEY_D:Vector2i.RIGHT}

const PAGE_MARGIN := Vector2i(28,18)
const DISPLAY_BUTTON_SIZE := Vector2i(116,38)
const MIN_WINDOW_SIZE := Vector2i(800,540)
const TILE_GAP := 2
const MIN_TILE_EDGE := 30
const MAX_TILE_EDGE := 42
const TILE_SYMBOL_EDGE := 22
const PARTY_CREST_KEY := "sift-team"
const FIELD_SIDEBAR_WIDTH := 250.0
const FIELD_SIDEBAR_MAX_WIDTH := 320.0
const FIELD_TOOLS_WIDTH := 50.0
const MAP_LEGEND_ROWS := [
	["unknown","trail","wall","barrier","door","crate","ai"],
	["current","site","base","offline","return"],
]

var game: Session
var _display_button: Button
var _screen: Control
var _editor := false
var _facilities_open := false
var _organize := false
var _discard_id := -1
var _member := "sift"
var _tab := "parts"
var _editor_return: Dictionary[String,String] = {}
var _loot_selection: Array[bool] = []
var _restart := false
var _paused := false
var _fast := false
var _clock := 0.0
var _logged_battle: Combat
var _battle_log: ScrollContainer
var _battle_lines: VBoxContainer
var _battle_log_offset := -1 # -1 は末尾に追従する。
var _startup_error := ""
var _editor_scroll := 0
var _draft_budget := {}
var _draft_shared := {}

func _ready() -> void:
	theme = _game_theme()
	_configure_window()
	_start()

func _configure_window() -> void:
	var window := get_window()
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if DisplayServer.get_name() == "headless" or window.is_embedded():
		return
	window.min_size = MIN_WINDOW_SIZE
	_display_button = _button(self,"全画面表示",_toggle_display_mode,"ToggleDisplayMode")
	_display_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_display_button.offset_left = -PAGE_MARGIN.x - DISPLAY_BUTTON_SIZE.x
	_display_button.offset_top = -PAGE_MARGIN.y - DISPLAY_BUTTON_SIZE.y
	_display_button.offset_right = -PAGE_MARGIN.x
	_display_button.offset_bottom = -PAGE_MARGIN.y
	window.size_changed.connect(_sync_display_button)
	window.focus_entered.connect(_sync_display_button)
	if OS.get_name() == "macOS":
		if window.has_focus():
			_enter_fullscreen.call_deferred()
		else:
			window.focus_entered.connect(_enter_fullscreen,CONNECT_ONE_SHOT)
	_sync_display_button()

func _enter_fullscreen() -> void:
	get_window().mode = Window.MODE_FULLSCREEN
	_sync_display_button()

func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func _toggle_display_mode() -> void:
	get_window().mode = Window.MODE_WINDOWED if _is_fullscreen() else Window.MODE_FULLSCREEN
	_sync_display_button()

func _sync_display_button() -> void:
	if is_instance_valid(_display_button):
		_display_button.text = "ウィンドウ表示" if _is_fullscreen() else "全画面表示"

func _process(delta: float) -> void:
	if game == null or game.combat == null or _paused:
		_clock = 0.0
		return
	_clock += delta
	if _clock >= float(game.data.fast_battle_seconds if _fast else game.data.normal_battle_seconds):
		_step_battle()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or game == null:
		return
	if event.keycode == KEY_ESCAPE and _organize:
		_close_storage_step()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and (_editor or _restart or _facilities_open):
		_restart = false
		_facilities_open = false
		_close_editor()
		get_viewport().set_input_as_handled()
		return
	if _editor or _organize or _restart or _facilities_open or game.completed or game.combat != null or not game.loot.is_empty() or not game.summary.is_empty() or not game.return_alert.is_empty() or not game.recruitment_notice.is_empty():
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

func _start() -> void:
	var loaded := Tuning.read()
	_startup_error = loaded.get("error", "")
	_editor = false
	_facilities_open = false
	_organize = false
	_discard_id = -1
	_restart = false
	_loot_selection.clear()
	_paused = false
	_fast = false
	_member = "sift"
	_tab = "parts"
	_editor_return.clear()
	_draft_budget.clear()
	_draft_shared.clear()
	_editor_scroll = 0
	if _startup_error.is_empty():
		var config: Dictionary = loaded.data
		var chosen_seed := int(config.seed)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--seed=") and arg.trim_prefix("--seed=").is_valid_int():
				chosen_seed = arg.trim_prefix("--seed=").to_int()
		game = Session.new(config,chosen_seed)
	else:
		game = null
	_render()

func _act(action: Callable) -> void:
	action.call()
	_render()

func _tile(point: Vector2i) -> void:
	if game.discovered.has(point) and game.tile_at(point) in ["X","D"] and not game.opened.has(point):
		_act(game.clear_tile.bind(point))
	elif point == game.position:
		_interact()
	else:
		_act(game.move.bind(point - game.position))

func _can_open_editor() -> bool:
	return not (_editor or _organize or _restart or _facilities_open) and game.can_edit("line")

func _open_editor(shortcut := "") -> void:
	if not _can_open_editor():
		return
	if not shortcut.is_empty():
		if not game.active.has(shortcut):
			return
		_editor_return = {"member":_member,"tab":_tab,"source":shortcut}
		_member = shortcut
		_tab = "lines"
	elif not game.active.has(_member):
		_member = game.active[0]
	_editor = true
	_editor_scroll = 0
	_render()
	if not shortcut.is_empty():
		_screen.find_child("LinesTab",true,false).grab_focus()

func _close_editor() -> void:
	_editor = false
	_draft_budget.clear()
	_draft_shared.clear()
	var source: String = _editor_return.get("source","")
	if not source.is_empty():
		_member = _editor_return.member
		_tab = _editor_return.tab
		_editor_return.clear()
	_render()
	if not source.is_empty():
		var entry := _screen.find_child("FieldUnit_" + source,true,false) as Button
		if entry == null:
			entry = _screen.find_child("Loadout",true,false) as Button
		if entry != null and not entry.disabled:
			entry.grab_focus()

func _step_battle() -> void:
	_clock = 0.0
	game.step_battle()
	_render()

func _render() -> void:
	_save_battle_log_position()
	if is_instance_valid(_screen):
		remove_child(_screen)
		_screen.queue_free()
	_screen = Control.new()
	add_child(_screen)
	move_child(_screen,0)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = INK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := _inset(_screen,PAGE_MARGIN.x,PAGE_MARGIN.y)
	if game != null and (game.combat != null or not game.summary.is_empty() or not game.loot.is_empty()
			or not game.return_alert.is_empty() or not game.recruitment_notice.is_empty() or _editor or _organize or _restart or _facilities_open):
		page.process_mode = Node.PROCESS_MODE_DISABLED
	var layout := _column(page, 13)
	if game == null:
		_label(layout, "SIFT", 46, TEXT)
		_label(layout, "調整ファイルを確認する", 24, AMBER)
		_wrap(layout, _startup_error, 17, TEXT)
		_button(layout, "再読み込み", _start, "Retry", true)
		return
	_field_header(layout)
	_field(layout)
	_exploration_actions(layout)
	if _organize:
		_storage()
	elif game.combat != null:
		_battle()
	elif not game.summary.is_empty():
		_summary()
	elif not game.loot.is_empty():
		_pickup()
	elif not game.recruitment_notice.is_empty():
		_recruitment()
	elif not game.return_alert.is_empty():
		_forced_return()
	elif _facilities_open:
		_facility_panel()
	elif _editor:
		_loadout()
	elif _restart:
		_restart_prompt()

func _field(parent: Control) -> void:
	var field := _row(parent,10)
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field_tools(field)
	var map := _card(field,PANEL,EDGE,10)
	var map_panel := map.get_parent() as PanelContainer
	map_panel.name = "MapPanel"
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map(map)

	var ribbon := _card(field,PANEL,EDGE,10)
	var resources := ribbon.get_parent() as PanelContainer
	resources.name = "ResourcePanel"
	_resource_readings(ribbon)
	var reflow := _fit_resource_width.bind(resources)
	_screen.resized.connect(reflow)
	reflow.call()

func _fit_resource_width(resources: PanelContainer) -> void:
	resources.custom_minimum_size.x = _field_sidebar_width()

func _field_sidebar_width() -> float:
	var extra := maxf(0.0,_screen.size.x-1200.0)
	return minf(FIELD_SIDEBAR_MAX_WIDTH,FIELD_SIDEBAR_WIDTH+extra*0.15)

func _party_identity(parent: Control, place: String, title: String, edge: int) -> void:
	_crest(parent,PARTY_CREST_KEY,Crest.Kind.PARTY,"PartyCrest" + place,edge)
	var name := _label(parent,title,17,TEXT)
	name.name = "PartyName" + place
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _field_header(parent: Control) -> void:
	var header := _row(parent,21)
	header.name = "FieldHeader"
	var title := _label(header,"SIFT",20,TEXT)
	title.name = "FieldTitle"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_party_identity(_row(header,6),"Field","パーティ",23)
	var roster := _row(header,8)
	roster.name = "FieldRoster"
	var frame := _style(INK,CYAN,6,0,8)
	frame.draw_center = false
	frame.content_margin_left = 36
	frame.content_margin_top = 4
	frame.content_margin_bottom = 4
	var highlight := frame.duplicate() as StyleBoxFlat
	highlight.set_border_width_all(1)
	for key: String in game.active:
		var unit_name: String = game.data.characters[key].name
		var button := _button(roster,unit_name,_open_editor.bind(key),"FieldUnit_" + key)
		button.disabled = not _can_open_editor()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.tooltip_text = "%sのタクティカルを開く" % unit_name
		button.accessibility_name = button.tooltip_text
		button.add_theme_font_size_override("font_size",16)
		var font := button.get_theme_font("font")
		var width := font.get_string_size(unit_name,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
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
	var tools := _column(parent,8)
	tools.name = "FieldTools"
	tools.custom_minimum_size.x = FIELD_TOOLS_WIDTH
	_field_tool(tools,"Loadout","編成・タクティカル","settings-2",_open_editor).disabled = game.completed
	if game.owned_facilities.has(game.position) and not game.completed:
		_field_tool(tools,"Facilities","施設管理","map-pin",_open_facilities)
	_field_tool(tools,"Return","帰還","undo-2",func(): _act(game.return_to_base)).disabled = not game.underway or game.completed

func _field_tool(parent: Control, key: String, title: String, icon: String, action: Callable) -> Button:
	var button := _button(parent,"",action,key)
	button.custom_minimum_size.y = 40
	button.tooltip_text = title
	button.accessibility_name = title
	button.icon = Lucide.texture(icon)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width",22)
	button.add_theme_color_override("icon_normal_color",MUTED)
	button.add_theme_color_override("icon_hover_color",CYAN)
	button.add_theme_color_override("icon_focus_color",CYAN)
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
	button.focus_entered.connect(func(): hint.visible = not button.is_hovered())
	button.focus_exited.connect(hint.hide)
	button.mouse_entered.connect(hint.hide)
	button.mouse_exited.connect(func(): hint.visible = button.has_focus())
	return button

func _resource_readings(parent: Control) -> void:
	var amounts := game.capacity_breakdown()
	var budget := game.capacity_budget()
	var energy := [game.maintenance,game.maintenance_limit()]
	var ring := CapacityRing.new(budget,amounts,int(game.data.capacity),energy)
	ring.name = "CapacityGauge"
	parent.add_child(ring)
	var help := _button(ring,"?",_toggle_resource_help.bind(ring,budget,amounts),"ResourceHelp")
	help.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	help.offset_left = -34
	help.offset_bottom = 30
	help.tooltip_text = "予算と投入の内訳を表示"
	help.accessibility_name = "予算と投入の内訳"
	help.focus_exited.connect(_hide_resource_help.bind(ring))
	help.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			_hide_resource_help(ring)
			help.accept_event())
	_capacity_legend(parent,budget,amounts,energy)

func _capacity_legend(parent: Control, budget: Dictionary, amounts: Dictionary, energy: Array) -> void:
	var legend := _column(parent,4)
	legend.name = "CapacityLegend"
	for group in Capacity.GROUPS:
		_capacity_key(legend,group,CapacityRing.Layer.INNER)
		var column := _capacity_legend_items(legend)
		for category in Capacity.GROUPS[group]:
			var elements := column
			var members: Array = Capacity.ELEMENTS[category]
			if members.size() > 1:
				_capacity_key(column,category,CapacityRing.Layer.MIDDLE)
				elements = _capacity_legend_items(column)
			for kind in members:
				if kind == "maintenance":
					_capacity_usage_key(elements,kind,int(energy[0]),int(energy[1]))
				else:
					_capacity_usage_key(elements,kind,int(amounts[kind]),int(budget[category]))

func _capacity_usage_key(parent: Control, key: String, amount: int, limit: int) -> void:
	var entry := _capacity_key(parent,key,CapacityRing.Layer.OUTER)
	var rate := "%d%%" % roundi(float(amount)*100.0/limit) if limit > 0 else "—"
	var value := _label(entry,rate,15,MUTED)
	value.name = "CapacityRate_" + key
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	entry.mouse_filter = Control.MOUSE_FILTER_PASS
	if key == "maintenance":
		entry.tooltip_text = "エネルギー残量 %d / %d" % [amount,limit]
	else:
		entry.tooltip_text = "投入 %d / 予算 %d" % [amount,limit] if limit > 0 else "予算なし"

func _capacity_legend_items(parent: Control) -> VBoxContainer:
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left",16)
	parent.add_child(indent)
	return _column(indent,1)

func _capacity_key(parent: Control, key: String, layer: int) -> HBoxContainer:
	var entry := _row(parent,4)
	entry.name = "CapacityKey_" + key
	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.color = CapacityRing.PALETTES[layer][key]
	swatch.custom_minimum_size = Vector2(9,9)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(swatch)
	_label(entry,KIND[key],15,TEXT)
	return entry

func _toggle_resource_help(ring: Control, budget: Dictionary, amounts: Dictionary) -> void:
	if ring.has_node("ResourceHelpPanel"):
		_hide_resource_help(ring)
		return
	var content := _card(ring,LIFT,EDGE,9)
	var panel := content.get_parent() as PanelContainer
	panel.name = "ResourceHelpPanel"
	panel.z_index = 1
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_top = 34
	_label(content,"内周　HW / SW予算",14,TEXT)
	_label(content,"中周　カテゴリ予算",13,TEXT)
	_wrap(content,"外周　投入容量 / エネルギーは残量",13,TEXT)
	_label(content,"HW %d / SW %d / 総容量 %d" % [budget.hardware,budget.software,game.data.capacity],13,MUTED)
	var rows := GridContainer.new()
	rows.columns = 2
	rows.add_theme_constant_override("h_separation",8)
	content.add_child(rows)
	for category in Capacity.ELEMENTS:
		_label(rows,KIND[category],13,CapacityRing.PALETTES[CapacityRing.Layer.MIDDLE][category])
		_label(rows,"%d / %d" % [Capacity.category_total(amounts,category),budget[category]],13,TEXT)
	_wrap(content,"エネルギー %は残量 / 最大。他の%は投入 / 予算。—は分母なし。",12,MUTED)
	_wrap(content,"空白　未投入 / エネルギー消費分",12,MUTED)
	_wrap(content,"エネルギー　移動1歩 %d。開通と回復にも使う。" % game.move_cost(),12,MUTED)

func _hide_resource_help(ring: Control) -> void:
	var panel := ring.get_node_or_null("ResourceHelpPanel")
	if panel != null:
		ring.remove_child(panel)
		panel.queue_free()

func _bar_segment(parent: HBoxContainer, amount: int, color: Color) -> void:
	var segment := Panel.new()
	segment.custom_minimum_size.y = 9
	segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	segment.size_flags_stretch_ratio = float(amount)
	segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	segment.add_theme_stylebox_override("panel",_style(color,EDGE if color == INK else color,2))
	parent.add_child(segment)

func _map(parent: VBoxContainer) -> void:
	var top := _row(parent,8)
	var point := _label(top,"%s   %02d,%02d" % [game.region_at(game.position).name,game.position.x,game.position.y],15,CYAN)
	point.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := _label(top,"走破完了" if game.completed else ("探索中" if game.underway else "拠点待機"),14,LIME)
	state.name = "RunState"
	state.mouse_filter = Control.MOUSE_FILTER_PASS
	state.tooltip_text = "SEED %d" % game.seed
	var map_scroll := ScrollContainer.new()
	map_scroll.name = "MapArea"
	map_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_scroll.follow_focus = true
	parent.add_child(map_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_scroll.add_child(center)
	var grid := GridContainer.new()
	grid.name = "MapGrid"
	grid.columns = game.data.map[0].length()
	grid.add_theme_constant_override("h_separation",TILE_GAP)
	grid.add_theme_constant_override("v_separation",TILE_GAP)
	center.add_child(grid)
	for y in game.data.map.size():
		for x in grid.columns:
			_draw_cell(grid,Vector2i(x,y))
	var outside := _style(PANEL,Color("#182128"),3)
	map_scroll.draw.connect(_draw_map_outside.bind(map_scroll,grid,outside))
	center.item_rect_changed.connect(map_scroll.queue_redraw)
	grid.item_rect_changed.connect(map_scroll.queue_redraw)
	map_scroll.resized.connect(_fit_map.bind(map_scroll,grid))
	_fit_map(map_scroll,grid)
	_map_legend(parent)

func _map_legend(parent: Control) -> void:
	var legend := _column(parent,4)
	legend.name = "MapLegend"
	for kinds in MAP_LEGEND_ROWS:
		var row := _row(legend,14)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for kind in kinds:
			_map_legend_item(row,kind)

func _map_legend_item(parent: Control, kind: String) -> void:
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
	var caption := _label(item,appearance.name,16,MUTED)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _fit_map(area: ScrollContainer, grid: GridContainer) -> void:
	var rows: int = game.data.map.size()
	var gaps := Vector2(grid.columns-1,rows-1) * TILE_GAP
	# 右欄と同じ幅を基準に密度を決め、左メニューで空いた幅には範囲外セルを描く。
	var extra := _field_sidebar_width() - FIELD_TOOLS_WIDTH
	var space := (area.size - Vector2(extra,0) - gaps) / Vector2(grid.columns,rows)
	var edge := clampi(floori(minf(space.x,space.y)),MIN_TILE_EDGE,MAX_TILE_EDGE)
	for cell in grid.get_children():
		cell.custom_minimum_size = Vector2(edge,edge)
	area.queue_redraw()
	_keep_nearby_visible(area,grid,game.position)

func _draw_map_outside(area: Control, grid: GridContainer, style: StyleBoxFlat) -> void:
	for cell in _map_outside_cells(area,grid):
		area.draw_style_box(style,cell)

func _map_outside_cells(area: Control, grid: GridContainer) -> Array[Rect2]:
	var cells: Array[Rect2] = []
	var edge := (grid.get_child(0) as Control).size.x
	if edge < MIN_TILE_EDGE:
		return cells
	var core := Rect2(grid.global_position-area.global_position,grid.size)
	var pitch := edge + TILE_GAP
	# 先頭の実セルを基準に、表示領域に完全に収まるマスだけを並べる。
	var first := core.position.posmod(pitch)
	var count := ((area.size-first+Vector2.ONE*TILE_GAP)/pitch).floor()
	for y in range(int(count.y)):
		for x in range(int(count.x)):
			var cell := Rect2(first+Vector2(x,y)*pitch,Vector2.ONE*edge)
			if not cell.intersects(core):
				cells.append(cell)
	return cells

func _keep_nearby_visible(area: ScrollContainer, grid: GridContainer, current: Vector2i) -> void:
	await get_tree().process_frame
	if not is_instance_valid(area) or not area.is_inside_tree():
		return
	var visible_area := area.get_global_rect()
	for offset in [Vector2i.ZERO,Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		var point: Vector2i = current + offset
		if point.x < 0 or point.x >= grid.columns or point.y < 0:
			continue
		var index := point.y * grid.columns + point.x
		if index >= grid.get_child_count():
			continue
		var cell := grid.get_child(index) as Control
		if not visible_area.encloses(cell.get_global_rect()):
			area.ensure_control_visible(cell)

func _exploration_actions(parent: Control) -> void:
	var actions := _row(parent,8)
	var message := game.notice
	var status := _label(actions,message,13,AMBER)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	status.tooltip_text = message
	if _can_interact():
		_button(actions,_interact_name(),func(): _act(game.interact),"Interact",true).tooltip_text = "E で現在地の操作を行う。"
	_button(actions,"最初から",_show_restart,"Restart")
	if is_instance_valid(_display_button):
		var space := Control.new()
		space.custom_minimum_size = DISPLAY_BUTTON_SIZE
		actions.add_child(space)

func _facility_tip(site: Dictionary) -> String:
	var tip := "\n入ると自動で確保。接続は現地で行う（容量 %d）。" % int(site.connection_cost)
	tip += "\n現在の帰還先 %s。接続後に別途登録できる。" % game.base_name(game.registered_base)
	var key: String = site.recruit
	tip += "\n加入済み  %s" % game.data.characters[key].name if game.recruited.has(key) else "\n加入  %s" % _recruit_name(key)
	return tip

func _interact() -> void:
	if game.owned_facilities.has(game.position) and not _can_interact():
		_open_facilities()
	else:
		_act(game.interact)

func _open_facilities() -> void:
	_facilities_open = true
	_render()

func _close_facilities() -> void:
	_facilities_open = false
	_render()

func _facility_panel() -> void:
	var panel := _overlay(570,0)
	panel.get_parent().name = "FacilityPanel"
	_label(panel,"施設管理",26,TEXT)
	var budget := int(game.capacity_budget().facility)
	var used := game.connection_capacity()
	_label(panel,"接続 %d　　ベース %d / %d　　空き %d" % [
		game.connected_facilities.size(),used,budget,budget-used
	],16,CYAN).name = "FacilityBudget"
	var list := _scroll(panel)
	(list.get_parent() as ScrollContainer).custom_minimum_size.y = minf(200,game.owned_facilities.size()*68)
	for point: Vector2i in game.owned_facilities:
		var row := _row(list,10)
		var connected := game.connected_facilities.has(point)
		var status := "帰還先" if point == game.registered_base else ("接続中" if connected else "未接続")
		var item := _column(row,3)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var here := "　現在地" if point == game.position else ""
		_label(item,"%s　%s%s" % [game.base_name(point),status,here],16,LIME if connected else TEXT)
		var reason := game.disconnection_issue(point) if connected else game.connection_issue(point)
		var cost := game.facility_cost(point)
		var details := "容量 %d" % cost
		if not reason.is_empty():
			details += "　" + reason
		_wrap(item,details,14,MUTED)
		var verb := "Disconnect" if connected else "Connect"
		var action := game.disconnect_facility if connected else game.connect_facility
		var button := _button(row,"解除" if connected else "接続",_act.bind(action.bind(point)),
			"Facility%s_%d_%d" % [verb,point.x,point.y])
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.disabled = not reason.is_empty()
	_button(panel,"閉じる",_close_facilities,"CloseFacilities",true)

func _recruit_name(key: String) -> String:
	var definition: Dictionary = game.data.characters[key]
	var name: String = definition.name
	if not definition.skill.is_empty():
		name += "（%s）" % game.data.skills[definition.skill].name
	return name

func _recruitment() -> void:
	var notice := game.recruitment_notice
	var panel := _overlay(555,0)
	panel.get_parent().name = "RecruitmentPanel"
	_label(panel,"義体が加入",27,LIME)
	_wrap(panel,"%sを確保" % notice.name,16,CYAN).name = "ConfirmedFacility"
	var row := _row(panel,8)
	_crest(row,notice.recruit,Crest.Kind.UNIT,"JoinedCrest",24)
	var label := _wrap(row,_recruit_name(notice.recruit),19,TEXT)
	label.name = "JoinedMember"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_button(panel,"確認",func(): _act(game.dismiss_recruitment),"DismissRecruitment",true)

func _draw_cell(parent: Control, point: Vector2i) -> void:
	var known := game.discovered.has(point)
	var player := point == game.position
	var near := absi(point.x - game.position.x) + absi(point.y - game.position.y) == 1
	var tile := game.tile_at(point) if known else "?"
	var kind := "unknown"
	var description := "未踏"
	match tile:
		"#":
			kind = "wall"
			description = "壁 / 通行不可"
		".", "R":
			kind = "trail"
			description = "通路"
		"X", "D":
			if game.opened.has(point):
				kind = "trail"
				description = "開通済み"
			else:
				kind = "barrier" if tile == "X" else "door"
				description = "障害物除去 %d" % game.data.debris_cost if tile == "X" else "扉のハック %d" % game.data.door_cost
		"B", "F":
			description = game.base_name(point)
			if point == game.registered_base:
				kind = "return"
				description += " / 帰還先"
			elif game.connected_facilities.has(point):
				kind = "base"
				description += " / 接続中"
			elif game.owned_facilities.has(point):
				kind = "offline"
				description += " / 確保済み・未接続 / 接続容量 %d" % game.facility_cost(point)
			else:
				kind = "site"
				description += " / 未確保" + _facility_tip(game.facility_offer(point))
		"C":
			var emptied := game.emptied_chests.has(point)
			kind = "trail" if emptied else "crate"
			description = "回収済みの宝箱" if emptied else "固定宝箱"
		"A":
			kind = "ai"
			description = "旧人類 AI"
	if player:
		kind = "current"
		description = "現在地 / " + description
	elif near and tile in [".","R","B","F","C","A"]:
		description += " / 移動 %d" % game.move_cost()
	var appearance: Dictionary = MapMarkers.STYLE[kind]
	var fill: Color = appearance.fill
	var color: Color = appearance.ink
	var cell := Button.new()
	cell.name = "Tile_%d_%d" % [point.x,point.y]
	cell.text = appearance.get("glyph","")
	cell.tooltip_text = description
	cell.custom_minimum_size = Vector2(MIN_TILE_EDGE,MIN_TILE_EDGE)
	cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if near or player else Control.CURSOR_ARROW
	cell.add_theme_font_size_override("font_size",22)
	var border := (LIME if player else CYAN) if near and tile != "#" or player else Color("#212931")
	cell.add_theme_stylebox_override("normal",_style(fill,border,3))
	cell.add_theme_stylebox_override("disabled",_style(fill,border,3))
	cell.add_theme_stylebox_override("hover",_style(fill.lightened(0.13),color,3))
	cell.add_theme_stylebox_override("pressed",_style(fill.darkened(0.16),color,3))
	cell.add_theme_color_override("font_color",color)
	cell.add_theme_color_override("font_disabled_color",color)
	cell.add_theme_color_override("font_hover_color",color)
	cell.add_theme_color_override("font_pressed_color",color)
	cell.add_theme_color_override("font_focus_color",color)
	cell.disabled = game.completed or not ((near and tile != "#") or (player and (_can_interact() or game.owned_facilities.has(point))))
	cell.pressed.connect(_tile.bind(point))
	parent.add_child(cell)
	MapMarkers.add_symbol(cell,kind,TILE_SYMBOL_EDGE)

func _interact_name() -> String:
	if game.connected_facilities.has(game.position):
		return "帰還先に登録"
	return "AI と交戦"

func _can_interact() -> bool:
	if game.completed:
		return false
	if game.connected_facilities.has(game.position):
		return game.position != game.registered_base
	return game.tile_at(game.position) == "A"

func _forced_return() -> void:
	var alert := game.return_alert
	var panel := _overlay(535,0)
	_label(panel,"自動帰還",27,LIME)
	_wrap(panel,alert.reason,17,TEXT).name = "ForcedReturnReason"
	if alert.needed > 0:
		_label(panel,"必要 %d   ·   残り %d" % [alert.needed,alert.available],15,AMBER).name = "ForcedReturnBudget"
	_wrap(panel,"帰還先  %s" % game.base_name(alert.destination),16,CYAN).name = "ForcedReturnDestination"
	_button(panel,"確認",func(): _act(game.dismiss_return_alert),"DismissReturn",true)

func _show_restart() -> void:
	_restart = true
	_render()

func _restart_prompt() -> void:
	var panel := _overlay(555,0)
	_label(panel,"走破を最初から",26,TEXT)
	_wrap(panel,"進行中の探索を初期化し、調整ファイルを読み直して新しい走破を始める。",15,MUTED)
	var actions := _row(panel,7)
	_button(actions,"戻る",func(): _restart = false; _render(),"CancelRestart")
	_button(actions,"初期化して開始",_start,"ConfirmRestart",true)

func _pickup() -> void:
	var panel := _overlay(760,425)
	_label(panel,"宝箱",27,TEXT)
	var count := _reward_count(panel)
	var list := _scroll(panel)
	list.get_parent().name = "LootScroll"
	_reward_rows(list,count)
	_reward_actions(panel,"ConfirmLoot")

func _reward_count(parent: Control) -> Label:
	if _loot_selection.size() != game.loot.size():
		_loot_selection.resize(game.loot.size())
		_loot_selection.fill(true)
	var count := _label(parent,_reward_count_text(),16,CYAN)
	count.name = "LootCount"
	return count

func _reward_count_text() -> String:
	if game.loot.is_empty():
		return "獲得候補なし"
	return "獲得候補 %d 個中 %d 個を取得予定" % [game.loot.size(),_loot_selection.count(true)]

func _reward_rows(list: Control, count: Label) -> void:
	for index in game.loot.size():
		var item: Dictionary = game.data.items[game.loot[index]]
		var card := _card(list,PANEL,EDGE,7)
		var row := _row(card,10)
		var description := _column(row,1)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wrap(description,item.name,17,TEXT).name = "LootItem_%d" % index
		_wrap(description,"%s  ·  %s  ·  容量 %d" % [KIND[item.kind],_effect_note(item),item.cost],
			14,MUTED).name = "LootEffect_%d" % index
		var choice := Button.new()
		choice.name = "LootChoice_%d" % index
		choice.toggle_mode = true
		choice.set_pressed_no_signal(_loot_selection[index])
		choice.text = "取得" if _loot_selection[index] else "見送り"
		choice.custom_minimum_size.x = 104
		choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		choice.toggled.connect(_choose_reward.bind(index,choice,count))
		row.add_child(choice)

func _choose_reward(keep: bool, index: int, choice: Button, count: Label) -> void:
	_loot_selection[index] = keep
	choice.text = "取得" if keep else "見送り"
	count.text = _reward_count_text()
	_update_reward_space()

func _reward_actions(parent: Control, confirm_id: String) -> void:
	var actions := _row(parent,8)
	var hint := _wrap(actions,"",14,MUTED)
	hint.name = "RewardSpace"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not game.loot.is_empty():
		_button(actions,"予備品を整理",_open_storage,"RewardStorage").disabled = game.reserve_count() == 0
		_button(actions,"全取得",_confirm_rewards.bind(true),"ClaimAllLoot").custom_minimum_size.x = 96
	_button(actions,"次へ",_confirm_rewards,confirm_id,true).custom_minimum_size.x = 96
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
	if guidance.is_empty():
		guidance = "全取得には %d 枠必要。" % game.loot.size() if not all_issue.is_empty() else "全取得は見送り分も取得して進む。"
	message.text = "保管の空き %d / %d 枠\n%s" % [game.reserve_free(),game.reserve_limit(),guidance]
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
	_discard_id = -1
	_render()

func _close_storage_step() -> void:
	if _discard_id >= 0:
		_discard_id = -1
	else:
		_organize = false
	_render()

func _storage() -> void:
	var panel := _overlay(690,390)
	_label(panel,"予備品の整理",24,TEXT)
	_label(panel,"保管 %d / %d  ·  空き %d 枠" % [game.reserve_count(),game.reserve_limit(),game.reserve_free()],16,LIME)
	if _discard_id >= 0:
		for item in game.inventory:
			if item.id != _discard_id or not item.owner.is_empty():
				continue
			_wrap(panel,"%s #%02d を破棄する。ストレージが1つ空く。" % [game.data.items[item.key].name,item.id],18,AMBER).name = "DiscardTarget"
			_button(panel,"この個体を破棄",_discard_confirm,"ConfirmDiscard")
			break
	else:
		var items := _scroll(panel)
		for item in game.inventory:
			if not item.owner.is_empty():
				continue
			var row := _row(items,8)
			var name := _label(row,"%s #%02d" % [game.data.items[item.key].name,item.id],16,TEXT)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_button(row,"破棄を確認",_ask_discard.bind(item.id),"Discard_%d" % item.id)
	_button(panel,"戻る",_close_storage_step,"CloseStorage")

func _ask_discard(id: int) -> void:
	_discard_id = id
	_render()

func _discard_confirm() -> void:
	game.discard_reserve(_discard_id)
	_discard_id = -1
	_render()

func _effect_note(item: Dictionary) -> String:
	if item.kind == "skill":
		var skill: Dictionary = game.data.skills[item.value]
		return "%s  ·  回復 %d  ·  エネルギー %d" % [skill.name,skill.power,skill.cost] if skill.effect == "heal" else "%s  ·  威力 %d" % [skill.name,skill.power]
	if item.kind == "gear":
		if item.stat == "power":
			return "攻撃 威力 +%d" % item.value
		if item.stat == "armor":
			return "防御 +%d" % item.value
		return "補助 %s +%d" % [STAT[item.stat],item.value]
	return "%s +%d" % [STAT[item.stat],item.value]

func _loadout() -> void:
	var panel := _overlay(1060,645)
	panel.get_parent().name = "LoadoutPanel"
	var head := _row(panel,10)
	_party_identity(_row(head,6),"Editor",str(ProjectSettings.get_setting("application/config/name")),27)
	var title := _label(head,"編成・タクティカル",26,TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var limit := int(game.data.capacity)
	var used := game.used_capacity()
	var shared := _column(head,4)
	_meter(shared,used,limit,CYAN,8)
	_label(shared,"総容量  %d / %d   ·   未投入 %d" % [used,limit,limit-used],16,LIME)
	_button(head,"探索に戻る",_close_editor,"CloseLoadout")
	var line := _row(panel,8)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var party := _card(line,PANEL,EDGE,12)
	party.get_parent().custom_minimum_size.x = 232
	_label(party,"義体   %d / %d" % [game.active.size(),game.data.max_party],17,CYAN)
	for key in game.recruited:
		_member_card(party,key)
	var middle := _column(line,9)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_character(middle)
	var tabs := _row(middle,8)
	_button(tabs,"部品と採用",func(): _switch_tab("parts"),"PartsTab",_tab == "parts")
	_button(tabs,"タクティカル",func(): _switch_tab("lines"),"LinesTab",_tab == "lines")
	_button(tabs,"予算・投入",func(): _switch_tab("allocation"),"AllocationTab",_tab == "allocation")
	if not game.notice.is_empty():
		_label(middle,game.notice,15,AMBER).name = "Notice"
	match _tab:
		"parts": _parts(middle)
		"allocation": _allocation_editor(middle)
		_: _protocols(middle)

func _member_card(parent: Control, key: String) -> void:
	var member := _card(parent,LIFT, CYAN if key == _member else EDGE,8)
	var in_party := game.active.has(key)
	var def: Dictionary = game.data.characters[key]
	var selection := _row(member,7)
	_crest(selection,key,Crest.Kind.UNIT,"RosterCrest_" + key,28)
	var select_button := _button(selection,def.name,func(): _select_member(key),"Member_" + key,key == _member)
	select_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(member,"%s  ·  %s" % [def.call,"出撃中" if in_party else "待機"],13,MUTED)
	if not def.skill.is_empty():
		_label(member,"固有  " + game.data.skills[def.skill].name,13,LIME)
	_button(member,"待機にする" if in_party else "編成に加える",func(): _act(game.set_active.bind(key,not in_party)),"Active_" + key).disabled = not game.can_edit("party") or (in_party and game.active.size() == 1)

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
	_meter(body,game.hp[_member],stats.hp,LIME)
	var heading := _row(body,7)
	_crest(heading,_member,Crest.Kind.UNIT,"DetailCrest_" + _member,22)
	_label(heading,"%s   HP %d/%d  ·  攻撃 %d  ·  装甲 %d  ·  速度 %d" % [stats.name,game.hp[_member],stats.hp,stats.attack,stats.armor,stats.speed],16,TEXT)
	var limits := _wrap(body,"ギア %d/%d  ·  プロトコル %d行  ·  トリガー %d枠  ·  移動費 %d" %
		[game.gear_count(_member),Capacity.GEAR_SLOTS,stats.slots,stats.triggers,game.move_cost()],15,CYAN)
	limits.name = "GearProtocolLimits"

func _allocation_editor(parent: Control) -> void:
	if _draft_budget.is_empty():
		_draft_budget = game.capacity_budget()
		_draft_shared = game.shared_allocation()
	var editable := game.can_edit("allocation")
	var list := _scroll(parent)
	list.get_parent().name = "BudgetScroll"
	var footer := _row(parent,8)
	var message := _wrap(footer,"",14,MUTED)
	message.name = "BudgetMessage"
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var apply := _button(footer,"適用",_apply_budget_edit,"ApplyBudget",true)
	apply.custom_minimum_size.x = 76
	var investment_labels := {}
	var preview := _review_budget.bind(message,apply,investment_labels)
	var amounts := game.capacity_breakdown()
	var groups := _row(list,8)
	for group in Capacity.GROUPS:
		var card := _card(groups,LIFT,EDGE,8)
		(card.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_budget_input(card,KIND[group] + "予算","Budget_" + group,group,_draft_budget,editable,preview)
		for category in Capacity.GROUPS[group]:
			var label := _budget_input(card,"%s  ·  投入 %d" % [KIND[category],Capacity.category_total(amounts,category)],
				"Budget_" + category,category,_draft_budget,editable,preview)
			if category in ["maintenance","storage"]:
				investment_labels[category] = label
	var investment := _card(list,LIFT,EDGE,8)
	_label(investment,"最大量への投入",15,CYAN)
	for key in ["maintenance","storage"]:
		_budget_input(investment,KIND[key],"Allocation_" + key,key,_draft_shared,editable,preview)
	_button(list,"予備品を整理",_open_storage,"AllocationStorage").disabled = game.reserve_count() == 0
	preview.call()

func _budget_input(parent: Control, title: String, identifier: String, key: String, values: Dictionary,
		editable: bool, preview: Callable) -> Label:
	var row := _row(parent,6)
	var label := _wrap(row,title,14,TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var input := SpinBox.new()
	input.name = identifier
	input.custom_minimum_size.x = 80
	input.max_value = int(game.data.capacity)
	input.step = 1
	input.editable = editable
	input.update_on_text_changed = true
	input.value = int(values[key])
	input.get_line_edit().accessibility_name = title
	input.value_changed.connect(func(value: float):
		values[key] = int(value)
		preview.call())
	row.add_child(input)
	return label

func _review_budget(message: Label, apply: Button, investment_labels: Dictionary) -> void:
	var issue := game.capacity_plan_issue(_draft_budget,_draft_shared)
	var amounts := game.capacity_breakdown()
	for key in investment_labels:
		var current := int(amounts[key])
		var planned := current - game.allocation(key) + int(_draft_shared[key])
		var label: Label = investment_labels[key]
		label.text = "%s  ·  投入 %d" % [KIND[key],current]
		if current != planned:
			label.text += " → %d" % planned
	message.text = issue
	message.add_theme_color_override("font_color",AMBER)
	apply.disabled = not issue.is_empty() or (_draft_budget == game.capacity_budget() and _draft_shared == game.shared_allocation())

func _apply_budget_edit() -> void:
	if game.apply_capacity_plan(_draft_budget,_draft_shared):
		_draft_budget.clear()
		_draft_shared.clear()
	_render()

func _parts(parent: VBoxContainer) -> void:
	var toolbar := _row(parent,8)
	var reserve := _label(toolbar,"予備 %d / %d  ·  空き %d 枠" % [game.reserve_count(),game.reserve_limit(),game.reserve_free()],14,MUTED)
	reserve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(toolbar,"予備品を整理",_open_storage,"PartsStorage").disabled = game.reserve_count() == 0
	var list := _scroll(parent,_editor_scroll)
	list.get_parent().name = "PartsScroll"
	for in_use in [true,false]:
		_label(list,"採用中" if in_use else "予備品",16,CYAN)
		var count := 0
		for instance in game.inventory:
			if instance.owner.is_empty() == in_use:
				continue
			count += 1
			_part_row(list,instance)
		if count == 0:
			_label(list,"なし",14,FAINT)
	var scroll: ScrollContainer = list.get_parent()
	scroll.get_v_scroll_bar().value_changed.connect(func(value: float): _editor_scroll = int(value))

func _part_row(parent: Control, instance: Dictionary) -> void:
	var item: Dictionary = game.data.items[instance.key]
	var row := _row(parent,8)
	var name := _label(row,"%s #%02d" % [item.name,instance.id],15,TEXT)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row,"%s   %s   容量 %d" % [KIND[item.kind],_effect_note(item),item.cost],13,MUTED)
	var adopted: bool = not instance.owner.is_empty()
	if adopted:
		var label := "共通" if instance.owner == Session.HOME_OWNER else String(game.data.characters[instance.owner].name)
		_label(row,label,13,LIME)
		_button(row,"外す",func(): _act(game.unequip.bind(instance.id)),"Remove_%d" % instance.id).disabled = not game.can_edit(item.kind)
	else:
		var owner := Session.HOME_OWNER if item.kind == "maintenance" else _member
		var limit := int(game.data.capacity)
		var after := game.capacity_with_part(instance.key)
		var available := limit - after
		var remaining := "残り %d" % available if available >= 0 else "超過 %d" % -available
		var issue := game.part_budget_issue(instance.key)
		var preview := "採用後 %d/%d · %s" % [after,limit,remaining]
		if not issue.is_empty():
			preview += "\n" + issue.get_slice("。",0)
		_label(row,preview,13,CYAN if issue.is_empty() else AMBER).name = "CapacityPreview_%d" % instance.id
		_button(row,"採用",func(): _act(game.equip.bind(instance.id,owner)),"Equip_%d" % instance.id).disabled = not game.can_edit(item.kind) or (owner != Session.HOME_OWNER and not game.active.has(owner))

func _protocols(parent: VBoxContainer) -> void:
	_wrap(parent,"プロトコルは自分の手番に、上から最初に成立する1行を実行。",13,MUTED)
	if not game.active.has(_member):
		_label(parent,"編成に加えるとタクティカルを設定できる。",14,AMBER)
		return
	var list := _scroll(parent)
	var lines: Array = game.protocols[_member]
	for i in lines.size():
		_protocol_row(list,i,lines[i],lines.size())
	var stats := game.stats(_member)
	var attack: Array = stats.gear_attacks.keys()
	var action: String = "guard" if attack.is_empty() else attack[0]
	var target := "self" if attack.is_empty() else "enemy"
	_button(list,"行を追加",func(): _act(game.set_line.bind(_member,lines.size(),target,action)),"AddLine",true).disabled = lines.size() >= stats.slots

	_trigger_editor(list,stats.triggers)

func _trigger_editor(parent: Control, limit: int) -> void:
	var rules: Array = game.triggers[_member]
	var box := _card(parent,PANEL,EDGE,8)
	_label(box,"トリガー  %d / %d" % [rules.size(),limit],15,CYAN).name = "TriggerCount"
	var condition := Combat.trigger_condition_name(game.data)
	var pair := "%s → 回復" % condition
	var timing := "同じ義体・条件で1ラウンド1回  ·  エネルギー −%d" % int(game.data.field_heal.cost)
	_wrap(box,timing,13,MUTED)
	if rules.is_empty():
		_button(box,pair + " を設定",func(): _act(game.set_trigger.bind(_member,0,Combat.LOW_HP_TRIGGER,"heal")),
			"AddTrigger",true).disabled = limit == 0
		if limit == 0:
			_wrap(box,"トリガーメモリを接続拠点で採用すると設定できる。",13,MUTED)
	else:
		var row := _row(box,8)
		_wrap(row,pair,14,TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(row,"削除",func(): _act(game.remove_trigger.bind(_member,0)),"RemoveTrigger")

func _protocol_row(parent: Control, index: int, line: Dictionary, count: int) -> void:
	var row := _row(parent,6)
	_label(row,"%02d" % (index+1),14,CYAN)
	var targets := Combat.TARGETS.keys()
	var actions := game.available_actions(_member)
	var unavailable: String = "" if actions.has(line.action) else line.action
	if not unavailable.is_empty():
		actions.append(unavailable)
	_option(row,targets,targets.map(func(x): return Combat.target_name(x,game.data)),line.target,
		func(key): _act(game.set_line.bind(_member,index,key,line.action)), "Target_%d" % index)
	_option(row,actions,actions.map(func(key):
		var title := game.action_name(key)
		return title + "（使用不可）" if key == unavailable else title),line.action,
		func(key): _act(game.set_line.bind(_member,index,line.target,key)), "Action_%d" % index,unavailable)
	_button(row,"↑",func(): _act(game.move_line.bind(_member,index,-1)),"LineUp_%d" % index).disabled = index == 0
	_button(row,"↓",func(): _act(game.move_line.bind(_member,index,1)),"LineDown_%d" % index).disabled = index == count-1
	_button(row,"削除",func(): _act(game.remove_line.bind(_member,index)),"DeleteLine_%d" % index)

func _option(parent: Control, keys: Array, names: Array, selected: String, action: Callable, identifier: String, unavailable := "") -> void:
	var field := OptionButton.new()
	field.name = identifier
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.fit_to_longest_item = false
	field.clip_text = true
	for index in names.size():
		field.add_item(names[index])
		field.set_item_disabled(index,keys[index] == unavailable)
	var selected_index := keys.find(selected)
	field.select(selected_index)
	if selected_index >= 0:
		field.tooltip_text = names[selected_index]
	field.item_selected.connect(func(index: int): action.call(keys[index]))
	parent.add_child(field)

func _battle() -> void:
	var battle := game.combat
	var panel := _overlay(945,590)
	panel.get_parent().name = "BattlePanel"
	var heading := _row(panel,12)
	var title := _label(heading,"交戦   /   ROUND %02d" % battle.round_number,25,TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(heading,"エネルギー残量 %d" % game.maintenance,16,LIME)
	var formation := _row(panel,10)
	_fighters(formation,"味方",battle.allies,CYAN,true)
	_fighters(formation,"敵",battle.enemies,RED)
	var card := _card(panel,PANEL,EDGE,12)
	card.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	if battle.history.is_empty():
		_label(_battle_log_row(card,Color.TRANSPARENT),"交戦開始",16,MUTED).name = "BattleLogStart"
	_append_battle_log(card,battle)
	var controls := _row(panel,8)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(space)
	_button(controls,"標準速度" if _fast else "高速",func(): _fast = not _fast; _render(),"BattleSpeed")
	_button(controls,"再開" if _paused else "一時停止",func(): _paused = not _paused; _render(),"PauseBattle")
	_button(controls,"1 行動進める",_step_battle,"StepBattle",true).disabled = not _paused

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
	for index in range(count,battle.history.size()):
		_battle_event(_battle_lines,battle.history[index],index == battle.history.size() - 1)
	_restore_battle_scroll.call_deferred(parent,_battle_log,_battle_log_offset)

func _restore_battle_scroll(parent: Control, scroll: ScrollContainer, offset: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(scroll) and scroll.get_parent() == parent:
		scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value) if offset < 0 else offset

func _fighters(parent: Control, heading: String, actors: Array, color: Color, allied := false) -> void:
	var card := _card(parent,PANEL,EDGE,10)
	card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := _row(card,6)
	if allied:
		_crest(title,PARTY_CREST_KEY,Crest.Kind.PARTY,"PartyCrestBattle",20)
	_label(title,heading,15,color)
	for actor in actors:
		var line := _row(card,7)
		var is_alive: bool = actor.hp > 0
		var suffix := "%s_%d" % [actor.team,actor.row]
		if allied:
			_crest(line,actor.key,Crest.Kind.UNIT,"BattleCrest_" + actor.key,24)
		else:
			_crest(line,actor.key,Crest.Kind.ENEMY,"EnemyCrest_%d" % actor.row,24)
		var label := _wrap(line,"%s   %s" % [actor.name,"防御中" if actor.guard else ""],14,TEXT if is_alive else FAINT)
		label.name = "FighterName_" + suffix
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var health := _label(line,"HP %d/%d" % [actor.hp,actor.max_hp],14,color)
		health.name = "FighterHp_" + suffix
		health.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_meter(card,actor.hp,actor.max_hp,color)

func _battle_event(parent: Control, event: Dictionary, latest: bool) -> void:
	var headline: String
	match event.kind:
		"pass":
			headline = "R%02d  %s   |   実行なし・順番送り" % [event.round,event.actor]
		"attack":
			headline = "R%02d  %s → %s   |   %d行 %s   ·   ダメージ %d" % [event.round,event.actor,event.target,event.line,game.action_name(event.action),event.damage]
		"heal":
			var origin := "トリガー" if event.get("source") == "trigger" else "%d行 %s" % [event.line,game.action_name(event.action)]
			headline = "R%02d  %s → %s   |   %s   ·   回復 +%d   ·   エネルギー −%d" % [event.round,event.actor,event.target,origin,event.heal,event.spend]
		_:
			headline = "R%02d  %s → %s   |   %d行 防御" % [event.round,event.actor,event.target,event.line]
	var is_enemy_attack: bool = event.team == "enemy" and event.kind == "attack"
	var color := (RED if is_enemy_attack else CYAN) if latest else Color.TRANSPARENT
	var body := _battle_log_row(parent,color,event)
	_wrap(body,headline,16,TEXT).name = "LatestBattleEvent" if latest else "BattleEventHeadline"
	for skip in event.skips:
		var detail: String = skip.reason if skip.line == 0 else "%d行 不成立  ·  %s → %s  ·  %s" % [skip.line,game.action_name(skip.action),skip.target,skip.reason]
		_wrap(body,detail,12,FAINT)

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
		_crest(slot,event.actor_key,kind,"BattleActorCrest",LOG_CREST_EDGE)
	var body := _column(row,2)
	body.name = "BattleEventBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return body

func _summary() -> void:
	var report := game.summary
	var panel := _overlay(930,540)
	panel.get_parent().name = "ReportPanel"
	var title: String = Combat.RESULTS[report.result]
	if report.boss and report.result == "win":
		title = "旧人類 AI 停止"
	var banner := _row(panel,10)
	_label(banner,title,32,LIME if report.result == "win" else AMBER).name = "BattleResult"
	var summary := _column(banner,2)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(summary,"交戦結果  /  %02d ラウンド" % report.round,15,CYAN).name = "ReportRound"
	_label(summary,"撃破 %d" % report.defeated.size(),14,TEXT)
	_battle_supplies(panel,report)

	var list := _scroll(panel)
	list.get_parent().name = "ReportScroll"
	var overview := BoxContainer.new()
	overview.name = "ReportOverview"
	overview.add_theme_constant_override("separation",12)
	list.add_child(overview)
	overview.resized.connect(func(): overview.vertical = overview.size.x < 780)
	var rewards := _card(overview,PANEL,EDGE,8)
	rewards.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rewards.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var count := _reward_count(rewards)
	_reward_rows(rewards,count)
	_combat_metrics(overview,report.metrics)
	_outcome_details(list,report)
	_report_details(list,report)
	_reward_actions(panel,"ContinueBattle")

func _battle_supplies(parent: Control, report: Dictionary) -> void:
	var left := int(report.starting_maintenance - report.total_spend)
	var strip := _row(parent,3)
	strip.name = "BattleSupplyBar"
	for part in [[report.battle_spend,AMBER],[report.after_spend,CYAN],[left,INK]]:
		if part[0] > 0:
			_bar_segment(strip,part[0],part[1])
	if strip.get_child_count() == 0:
		_bar_segment(strip,1,INK)
	_wrap(parent,"エネルギー   戦闘中回復 %d   /   戦後回復 %d   /   合計 %d   ·   残り %d" %
		[report.battle_spend,report.after_spend,report.total_spend,left],14,MUTED).name = "ExpenseBreakdown"

func _combat_metrics(parent: Control, metrics: Dictionary) -> void:
	var maximum := 1
	for actor in metrics.values():
		maximum = maxi(maximum,maxi(actor.damage,maxi(actor.taken,actor.healing)))
	var figures := _card(parent,PANEL,EDGE,8)
	figures.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	figures.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_label(figures,"義体別の実績   ·   共通目盛 0–%d" % maximum,16,CYAN)
	for key in metrics:
		var actor: Dictionary = metrics[key]
		var member := _card(figures,LIFT,EDGE,7)
		var identity := _row(member,6)
		_crest(identity,key,Crest.Kind.UNIT,"ReportCrest_" + key,20)
		_label(identity,actor.name,16,LIME)
		var bars := _row(member,8)
		for field in REPORT_METRICS:
			var metric := _column(bars,2)
			metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var appearance: Array = REPORT_METRICS[field]
			var tag := "%s_%s" % [key,field]
			_label(metric,"%s %d" % [appearance[0],actor[field]],13,TEXT).name = "MetricValue_" + tag
			_meter(metric,actor[field],maximum,appearance[1],5,"MetricBar_" + tag)

func _report_details(list: Control, report: Dictionary) -> void:
	_label(list,"行動の集計",17,CYAN)
	var cards := GridContainer.new()
	cards.add_theme_constant_override("h_separation",8)
	cards.add_theme_constant_override("v_separation",8)
	list.add_child(cards)
	list.resized.connect(_fit_report_cards.bind(cards))
	for key in report.metrics:
		var actor: Dictionary = report.metrics[key]
		var card := _card(cards,PANEL,EDGE,10)
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var identity := _row(card,7)
		_label(identity,actor.name,18,LIME)
		_label(card,"プロトコル別実行回数",14,CYAN)
		_report_counts(card,report.executed[key])
		_label(card,"トリガー発動 %d 回" % int(report.triggered[key]),14,CYAN).name = "TriggerReport_" + key
		var reasons: Dictionary = report.passed[key]
		var pass_count := 0
		for count in reasons.values():
			pass_count += int(count)
		_label(card,"行動見送り %d 回" % pass_count,14,AMBER if pass_count > 0 else MUTED)
		if pass_count > 0:
			_report_counts(card,reasons)

func _fit_report_cards(cards: GridContainer) -> void:
	var list := cards.get_parent() as Control
	cards.columns = 2 if list.size.x >= 1020.0 else 1

func _outcome_details(parent: Control, report: Dictionary) -> void:
	if report.result == "wipe":
		_wrap(parent,"味方が全滅したため帰還。",15,AMBER).name = "OutcomeDetails"
		var last: Dictionary = report.last_action
		if last.get("kind") == "attack" and last.team == "enemy":
			var hit := _row(parent,6)
			_label(hit,"最後の被弾",15,AMBER).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_crest(hit,last.actor_key,Crest.Kind.ENEMY,"LastAttackerCrest",22)
			var detail := _wrap(hit,"%s → %s  ダメージ %d。" % [last.actor,last.target,last.damage],15,AMBER)
			detail.name = "LastHit"
			detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label(parent,"帰還先  %s" % game.base_name(game.registered_base),14,MUTED)
	elif report.result == "escape":
		_wrap(parent,"1ラウンドの間に HP とエネルギーが変わらず、敵が逃走。撃破済みの敵だけが報酬の対象。",15,AMBER).name = "OutcomeDetails"

func _report_counts(parent: Control, counters: Dictionary) -> void:
	if counters.is_empty():
		_label(parent,"0 回",13,MUTED)
	for count in counters:
		_wrap(parent,"%s   ×%d" % [count,counters[count]],13,MUTED)

func _overlay(width: float, height: float) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(INK,0.84)
	_screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _card(center,LIFT,CYAN,18)
	var box := panel.get_parent() as PanelContainer
	box.custom_minimum_size = Vector2(width,height)
	if height > 0:
		var fit := _fit_overlay.bind(box,Vector2(width,height))
		_screen.resized.connect(fit)
		fit.call()
	return panel

func _fit_overlay(box: PanelContainer, minimum: Vector2) -> void:
	var available := _screen.size - Vector2(PAGE_MARGIN.x*2,PAGE_MARGIN.y*2 + DISPLAY_BUTTON_SIZE.y*2)
	var preferred := minimum.max(_screen.size * Vector2(0.74,0.78))
	box.custom_minimum_size = preferred.min(available).max(Vector2.ZERO)

func _crest(parent: Control, key: String, kind: Crest.Kind, identifier: String, edge: int) -> Crest:
	var colors := {Crest.Kind.UNIT:CYAN,Crest.Kind.PARTY:LIME,Crest.Kind.ENEMY:RED}
	var mark := Crest.new(key,kind,colors[kind],edge)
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
	label.text = value
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _wrap(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := _label(parent,value,size,color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _meter(parent: Control, current: float, maximum: float, color: Color, height := 5, identifier := "") -> void:
	var bar := ProgressBar.new()
	if not identifier.is_empty():
		bar.name = identifier
	bar.show_percentage = false
	bar.max_value = maximum
	bar.value = current
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",_style(INK,EDGE,2))
	bar.add_theme_stylebox_override("fill",_style(color,color,2,0))
	parent.add_child(bar)

func _button(parent: Control, title: String, action: Callable, identifier := "", primary := false) -> Button:
	var button := Button.new()
	button.text = title
	if not identifier.is_empty():
		button.name = identifier
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		_button_colors(button,LIME,INK)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _button_colors(button: Button, fill: Color, color: Color) -> void:
	button.add_theme_stylebox_override("normal",_style(fill,fill,5,1,9))
	button.add_theme_stylebox_override("hover",_style(fill.lightened(0.2),fill,5,1,9))
	button.add_theme_stylebox_override("pressed",_style(fill.darkened(0.2),fill,5,1,9))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state,color)

func _scroll(parent: Control, initial := 0) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	if initial > 0:
		scroll.set_deferred("scroll_vertical",initial)
	var body := _column(scroll,7)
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

func _game_theme() -> Theme:
	var palette := Theme.new()
	palette.default_font_size = 14
	if OS.has_feature("web"):
		palette.default_font = WEB_FONT
	for node_type in ["Button","OptionButton"]:
		palette.set_color("font_color",node_type,TEXT)
		palette.set_color("font_hover_color",node_type,TEXT)
		palette.set_color("font_pressed_color",node_type,CYAN)
		palette.set_color("font_focus_color",node_type,CYAN)
		palette.set_color("font_disabled_color",node_type,FAINT)
		palette.set_stylebox("normal",node_type,_style(LIFT,EDGE,5,1,9))
		palette.set_stylebox("hover",node_type,_style(LIFT.lightened(0.09),CYAN,5,1,9))
		palette.set_stylebox("pressed",node_type,_style(INK,CYAN,5,1,9))
		palette.set_stylebox("disabled",node_type,_style(PANEL,EDGE,5,1,9))
		var focus := _style(Color.TRANSPARENT,CYAN,5,2)
		palette.set_stylebox("focus",node_type,focus)
	palette.set_stylebox("panel","PopupMenu",_style(LIFT,CYAN,5,1,7))
	palette.set_stylebox("hover","PopupMenu",_style(EDGE,EDGE,3))
	palette.set_color("font_color","PopupMenu",TEXT)
	palette.set_color("font_hover_color","PopupMenu",LIME)
	palette.set_constant("v_separation","PopupMenu",9)
	palette.set_stylebox("scroll","VScrollBar",_style(INK,INK,2,0,3))
	palette.set_stylebox("grabber","VScrollBar",_style(EDGE,EDGE,2))
	palette.set_stylebox("grabber_highlight","VScrollBar",_style(FAINT,FAINT,2))
	palette.set_stylebox("grabber_pressed","VScrollBar",_style(FAINT,FAINT,2))
	return palette
