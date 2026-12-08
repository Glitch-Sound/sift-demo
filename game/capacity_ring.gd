extends Control
## 予算、投入と、エネルギーとストレージの使用状況を3層で描く。

const Locale := preload("res://game/localization.gd")
const Capacity := preload("res://game/capacity.gd")
enum Layer { INNER, MIDDLE, OUTER }

const RADIUS_RATIOS := [0.742,0.811,0.88]
const STROKE_RATIO := 0.046
const SECTOR_GAP := 3.0
const CENTER_TEXT_WIDTH := 114.0
const PALETTES := [
	{"hardware":Color("#478c84"),"software":Color("#a067ad")},
	{"maintenance":Color("#a4b87c"),"components":Color("#93a9c5"),"storage":Color("#74ad98"),
		"facility":Color("#b9a56a"),"skill":Color("#b28baa"),"tactical":Color("#a795ca"),"addon":Color("#897fc1")},
	{"maintenance":Color("#d9ef9e"),"stat":Color("#8bd4e7"),"gear":Color("#f6ad94"),
		"storage":Color("#78deb4"),"facility":Color("#e9cd79"),"skill":Color("#e8aedd"),
		"slots":Color("#ffc782"),"triggers":Color("#c0b6f4"),"addon":Color("#bca9ff")},
]

var _layers: Array = []
var _storage_slots: Array
var _show_hover_hints: bool
var _reading: Label

## budget は2層の予算、amounts は要素別投入、energy は現在量と最大量。
## storage_slots を渡す探索画面では、外周を使用枠 / 上限で表示する。
## show_hover_hints はグラフにカーソルを置いた際の説明を表示するかどうか。
func _init(budget: Dictionary, amounts: Dictionary, total: int, energy: Array, storage_slots := [], show_hover_hints := true) -> void:
	_storage_slots = storage_slots.duplicate()
	_show_hover_hints = show_hover_hints
	custom_minimum_size = Vector2(230,226)
	mouse_filter = Control.MOUSE_FILTER_PASS
	if _show_hover_hints:
		tooltip_text = Locale.text("内周: HW / SW予算　中周: カテゴリ予算\n外周: 投入容量 / エネルギーは残量")
		if not _storage_slots.is_empty():
			tooltip_text += Locale.text("、ストレージは使用枠")
	_layers = _build_layers(budget,amounts,total,energy)
	var used := Capacity.total(amounts)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation",2)
	center.add_child(lines)
	_add_center_label(lines,"CapacityTitle",Locale.text("総容量"),15,15,Color("#e9f2f0"))
	_reading = _add_center_label(lines,"CapacityReading","%d / %d" % [used,total],31,18,Color("#e9f2f0"))
	resized.connect(queue_redraw)

func _build_layers(budget: Dictionary, amounts: Dictionary, total: int, energy: Array) -> Array:
	var layers := [[],[],[]]
	var next_group := 0
	for group in Capacity.GROUPS:
		var group_end := next_group + int(budget[group])
		_add_sector(layers[0],group,next_group,group_end,total,Locale.text("%s予算 %d / 総容量 %d") % [
			Locale.text(Capacity.LABELS[group]),budget[group],total])
		var next_category := next_group
		for category in Capacity.GROUPS[group]:
			var category_end := next_category + int(budget[category])
			_add_sector(layers[1],category,next_category,category_end,total,Locale.text("%s 予算 %d") % [
				Locale.text(Capacity.LABELS[category]),budget[category]])
			if category == "maintenance":
				_add_usage_sectors(layers[2],category,next_category,category_end,total,energy,int(amounts.maintenance))
				next_category = category_end
				continue
			if category == "storage" and not _storage_slots.is_empty():
				_add_usage_sectors(layers[2],category,next_category,category_end,total,_storage_slots,int(amounts.storage))
				next_category = category_end
				continue
			var next_element := next_category
			for kind in Capacity.ELEMENTS[category]:
				var element_end := next_element + int(amounts[kind])
				_add_sector(layers[2],kind,next_element,element_end,total,Locale.text("%s %d / 予算 %d") % [
					Locale.text(Capacity.LABELS[kind]),amounts[kind],budget[category]])
				next_element = element_end
			_add_unused(layers[2],next_element,category_end,total)
			next_category = category_end
		next_group = group_end
	return layers

func _add_usage_sectors(layer: Array, kind: String, start: int, end: int, total: int, reading: Array, invested: int) -> void:
	var current: int = reading[0] if not reading.is_empty() else 0
	var maximum: int = reading[1] if not reading.is_empty() else 0
	var portion := clampf(float(current) / maximum,0.0,1.0) if maximum > 0 else 0.0
	var filled := start + (end - start) * portion
	var title := Locale.text("ストレージ") if kind == "storage" else Locale.text("エネルギー")
	var unit := Locale.text(" 枠") if kind == "storage" else ""
	var hint := Locale.text("%s %d / %d%s\n容量投入 %d / 予算 %d") % [title,current,maximum,unit,invested,end-start]
	_add_sector(layer,kind,start,filled,total,hint)
	_add_sector(layer,"empty",filled,end,total,hint)

func _add_unused(layer: Array, start: int, end: int, total: int) -> void:
	_add_sector(layer,"empty",start,end,total,Locale.text("未投入 %d") % (end-start))

func _add_sector(layer: Array, kind: String, start: float, end: float, total: int, hint: String) -> void:
	if start < end:
		layer.append({"kind":kind,"start":start/total,"end":end/total,"hint":hint})

func _add_center_label(parent: Control, key: String, text: String, preferred: int, wrap_at: int, color: Color) -> Label:
	var label := Label.new()
	label.name = key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	_fit_center_label(label,text,preferred,wrap_at)
	return label

func _fit_center_label(label: Label, text: String, preferred: int, wrap_at: int) -> void:
	label.text = text
	var font := label.get_theme_font("font")
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,preferred).x
	var pair := text.split(" / ")
	if width * wrap_at / preferred > CENTER_TEXT_WIDTH and pair.size() == 2:
		var first := pair[0] + " /"
		label.text = first + "\n" + pair[1]
		width = maxf(font.get_string_size(first,HORIZONTAL_ALIGNMENT_LEFT,-1,preferred).x,
			font.get_string_size(pair[1],HORIZONTAL_ALIGNMENT_LEFT,-1,preferred).x)
	var fitted := mini(preferred,maxi(1,floori(preferred * CENTER_TEXT_WIDTH / maxf(width,1.0))))
	label.add_theme_font_size_override("font_size",fitted)

## 枠を作り直さず編集中の予算、投入、最大量を描画へ反映する。
func refresh(budget: Dictionary, amounts: Dictionary, total: int, energy: Array) -> void:
	_layers = _build_layers(budget,amounts,total,energy)
	_fit_center_label(_reading,"%d / %d" % [Capacity.total(amounts),total],31,18)
	queue_redraw()

## 各層の扇を、1周を1とする区間で返す。
func sectors() -> Array:
	return _layers

func _get_tooltip(at_position: Vector2) -> String:
	if not _show_hover_hints:
		return ""
	var point := at_position - size * 0.5
	var radius := minf(size.x,size.y) * 0.5
	var turn := fposmod(point.angle() + PI * 0.5,TAU) / TAU
	for index in _layers.size():
		if absf(point.length() - radius * float(RADIUS_RATIOS[index])) > radius * 0.045:
			continue
		for sector in _layers[index]:
			if turn >= sector.start and turn < sector.end:
				return sector.hint
	return tooltip_text

func _draw() -> void:
	var radius := minf(size.x,size.y)*0.5
	var width := radius * STROKE_RATIO
	if radius <= 0.0:
		return
	for index in _layers.size():
		var ring_radius := radius * float(RADIUS_RATIOS[index])
		for sector in _layers[index]:
			if sector.kind == "empty":
				continue
			var color: Color = PALETTES[index][sector.kind]
			var span: float = sector.end - sector.start
			var gap := minf(SECTOR_GAP / (2.0 * TAU * ring_radius),span * 0.2) if span < 1.0 else 0.0
			var start: float = sector.start + gap
			var end: float = sector.end - gap
			_paint(start,end,ring_radius,width,color)

func _paint(start: float, end: float, radius: float, width: float, color: Color) -> void:
	if end <= start:
		return
	draw_arc(size*0.5,radius,TAU*start-PI*0.5,TAU*end-PI*0.5,
		maxi(2,ceili(144*(end-start))),color,width,true)
