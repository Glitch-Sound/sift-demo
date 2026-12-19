extends HBoxContainer
## 大分類の選択と種類のタブを共有し、入りきらない種類だけを別の候補に出す。

signal family_changed(family: String)

const Locale := preload("res://game/localization.gd")
const Modules := preload("res://game/combat_modules.gd")
const CATEGORY_ORDER := ["cut","impact","bullet","cyber","armor","support","expansion","other"]

var groups := {}
var selected_family := ""
var selected_group := ""
var overflow: Array[String] = []

var _names := {}
var _memory := {}
var _group_button: Button
var _more_button: Button
var _tabs: TabBar
var _strip: Control
var _open_picker: Callable
var _shown: Array[String] = []
var _queued := false
var _updating := false
var _finger := -1
var _touch_origin := Vector2.ZERO
var _touch_tab := -1

## 調整データと所持品の分類から大分類ごとの種類を、既存の分類順でまとめる。
static func grouped_families(data: Dictionary, names: Dictionary, entries: Dictionary) -> Dictionary:
	var result := {}
	for group: String in CATEGORY_ORDER:
		for family: String in names:
			if not entries.has(family):
				continue
			var first: Dictionary = entries[family][0]
			if _group_for(data.items[first.key]) == group:
				var choices: Array = result.get_or_add(group,[])
				choices.append(family)
	return result

static func _group_for(item: Dictionary) -> String:
	var attribute := String(item.get("weapon",{}).get("attribute",""))
	if Modules.ATTRIBUTES.has(attribute):
		return attribute
	if item.get("stat") == "armor":
		return "armor"
	if item.get("kind") in ["slots","triggers"]:
		return "expansion"
	if item.get("kind") in ["gear","stat","skill"]:
		return "support"
	return "other"

## 左のボタンと、大分類の選択肢で共通に使用する表示名を返す。
static func group_label(group: String) -> String:
	if Modules.ATTRIBUTES.has(group):
		return Locale.text("武器：%s") % Locale.text(Modules.ATTRIBUTES[group])
	if Locale.language() == "en":
		return {"armor":"Armor","support":"Support","expansion":"Expansion","other":"Other"}.get(group,"Other")
	return {"armor":"装甲","support":"補助","expansion":"拡張","other":"その他"}.get(group,"その他")

## 全種類の必要幅が available を超えたときも selected はタブに残す。
static func fit_tabs(families: Array, widths: Dictionary, selected: String, available: float, more_width: float) -> Array[String]:
	var total := 0.0
	for family: String in families:
		total += float(widths[family])
	var shown: Array[String] = []
	if total <= available:
		shown.assign(families)
		return shown
	var remaining := maxf(0.0,available-more_width-float(widths[selected]))
	var keep := {selected:true}
	for family: String in families:
		if family != selected and float(widths[family]) <= remaining:
			keep[family] = true
			remaining -= float(widths[family])
	for family: String in families:
		if keep.has(family):
			shown.append(family)
	return shown

## 構築済みのコントロールを接続する。memory は同じ画面で再描画しても選択を保つ。
func configure(labels: Dictionary, categories: Dictionary, current: String, memory: Dictionary,
		group_button: Button, tabs: TabBar, more_button: Button, picker: Callable) -> void:
	_names = labels
	groups = categories
	_memory = memory
	_group_button = group_button
	_tabs = tabs
	_strip = tabs.get_parent() as Control
	_more_button = more_button
	_open_picker = picker
	selected_family = current
	selected_group = category_for_family(current)
	_memory[selected_group] = selected_family
	_group_button.text = group_label(selected_group)
	_group_button.pressed.connect(_show_groups)
	_more_button.pressed.connect(_show_overflow)
	_tabs.tab_changed.connect(func(index: int):
		if not _updating and index >= 0:
			_select_family(_tabs.get_tab_metadata(index)))
	resized.connect(_queue_fit)
	_strip.resized.connect(_queue_fit)
	_queue_fit()

## 現在の所持品の中で family が属する大分類を返す。
func category_for_family(family: String) -> String:
	for key: String in groups:
		if family in groups[key]:
			return key
	return ""

func _show_groups() -> void:
	var keys := groups.keys()
	var labels := keys.map(func(key): return group_label(key))
	_open_picker.call("",keys,labels,selected_group,_select_group,_group_button)

func _show_overflow() -> void:
	if overflow.is_empty():
		return
	var labels := overflow.map(func(key): return Locale.display(_names[key]))
	_open_picker.call(Locale.text("種類を選ぶ"),overflow.duplicate(),labels,selected_family,_select_family,_more_button)

func _select_group(group: String) -> void:
	var members: Array = groups[group]
	var previous: String = _memory.get(group,"")
	_select_family(previous if previous in members else String(members[0]))

func _select_family(family: String) -> void:
	if family == selected_family:
		return
	selected_family = family
	selected_group = category_for_family(family)
	_memory[selected_group] = family
	_group_button.text = group_label(selected_group)
	_queue_fit()
	family_changed.emit(family)

## このタブ列内だけ、指の押下と解放を追跡する。合成マウスの二重反応は消費する。
func handle_tabs_touch(event: InputEvent) -> bool:
	if not _tabs.is_visible_in_tree():
		return false
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT:
		return _finger >= 0 or _tabs.get_global_rect().has_point(event.position)
	if event is InputEventScreenDrag and event.index == _finger:
		if event.position.distance_to(_touch_origin) >= 12.0:
			_touch_tab = -1
		return true
	if event is not InputEventScreenTouch:
		return false
	var local: Vector2 = _tabs.get_global_transform_with_canvas().affine_inverse() * event.position
	if event.pressed and not event.canceled:
		if _finger >= 0:
			_touch_tab = -1
			return true
		var index := _tab_at(local)
		if index < 0:
			return false
		_finger = event.index
		_touch_origin = event.position
		_touch_tab = index
		return true
	if event.index != _finger:
		return false
	var index := _tab_at(local)
	var select: bool = not event.canceled and index >= 0 and index == _touch_tab \
		and event.position.distance_to(_touch_origin) < 12.0
	_finger = -1
	if select:
		_tabs.current_tab = index
	return true

func _tab_at(point: Vector2) -> int:
	for index in _tabs.tab_count:
		if _tabs.get_tab_rect(index).has_point(point):
			return index
	return -1

func _queue_fit() -> void:
	if not _queued and is_inside_tree():
		_queued = true
		_fit.call_deferred()

func _fit() -> void:
	_queued = false
	if not is_inside_tree() or not groups.has(selected_group):
		return
	var families: Array = groups[selected_group]
	var available := _strip.size.x
	if _more_button.visible:
		available += _more_button.size.x + float(get_theme_constant("separation"))
	if available <= 0.0:
		return
	var widths := {}
	var font := _tabs.get_theme_font("font")
	var font_size := _tabs.get_theme_font_size("font_size")
	var horizontal_margin := maxf(_tabs.get_theme_stylebox("tab_selected").get_minimum_size().x,
		_tabs.get_theme_stylebox("tab_unselected").get_minimum_size().x)
	for family: String in families:
		widths[family] = ceilf(font.get_string_size(Locale.display(_names[family]),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x) + horizontal_margin + 5.0
	var more_width := _more_button.get_combined_minimum_size().x + float(get_theme_constant("separation"))
	var shown := fit_tabs(families,widths,selected_family,available,more_width)
	overflow.clear()
	for family: String in families:
		if family not in shown:
			overflow.append(family)
	_more_button.visible = not overflow.is_empty()
	_updating = true
	if _shown != shown:
		_shown = shown
		_tabs.clear_tabs()
		for family in shown:
			var index := _tabs.tab_count
			_tabs.add_tab(Locale.display(_names[family]))
			_tabs.set_tab_metadata(index,family)
	_tabs.current_tab = shown.find(selected_family)
	_updating = false
