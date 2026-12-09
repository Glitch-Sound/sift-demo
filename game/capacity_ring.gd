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
	{"total":Color("#4c5055")},
	{"maintenance":Color("#a4b87c"),"modules":Color("#a795ca"),"storage":Color("#74ad98"),"facility":Color("#b9a56a")},
	{"maintenance":Color("#d9ef9e"),"modules":Color("#a795ca"),"storage":Color("#78deb4"),"facility":Color("#e9cd79"),
		"slots":Color("#ffc782"),"triggers":Color("#c0b6f4"),"addon":Color("#8bd4e7"),"unassigned":Color("#e8aedd")},
]

var _layers: Array = []
var _show_hover_hints: bool
var _reading: Label

## 予算、実際の使用量、分類済みモジュールを3層で表示する。
func _init(budget: Dictionary, amounts: Dictionary, total: int, energy: Array, storage := [], show_hover_hints := true, modules := {}) -> void:
	_show_hover_hints = show_hover_hints
	custom_minimum_size = Vector2(230,226)
	mouse_filter = Control.MOUSE_FILTER_PASS
	if _show_hover_hints:
		tooltip_text = Locale.text("内周: 総容量　中周: 用途別の配分\n外周: 使用状況")
	_layers = _build_layers(budget,amounts,total,energy,storage,modules)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation",2)
	center.add_child(lines)
	_add_center_label(lines,"CapacityTitle",Locale.text("リソース総量"),15,Color("#e9f2f0"))
	_reading = _add_center_label(lines,"CapacityReading",str(total),31,Color("#e9f2f0"))
	resized.connect(queue_redraw)

func _build_layers(budget: Dictionary, amounts: Dictionary, total: int, energy: Array, storage: Array, modules: Dictionary) -> Array:
	var layers := [[],[],[]]
	if total <= 0:
		return layers
	_add_sector(layers[0],"total",0,total,total,Locale.text("総容量"))
	var start := 0
	for category in Capacity.CATEGORIES:
		var finish := start + int(budget[category])
		var title := Locale.text(Capacity.LABELS[category])
		_add_sector(layers[1],category,start,finish,total,Locale.text("%s 予算 %d") % [title,budget[category]])
		match category:
			"maintenance":
				_add_usage_sectors(layers[2],category,start,finish,total,energy,true)
			"storage":
				_add_usage_sectors(layers[2],category,start,finish,total,storage)
			"facility":
				_add_usage_sectors(layers[2],category,start,finish,total,[amounts.facility,budget.facility])
			"modules":
				var next := start
				for kind in Capacity.MODULE_USES:
					var used := int(modules.get(kind,0))
					var end := mini(finish,next+used)
					_add_sector(layers[2],kind,next,end,total,Locale.text("%s %d / 予算 %d") % [
						Locale.text(Capacity.LABELS[kind]),used,budget.modules])
					next = end
				_add_sector(layers[2],"empty",next,finish,total,Locale.text("空きリソース %d") % (finish-next))
		start = finish
	return layers

func _add_usage_sectors(layer: Array, kind: String, start: int, end: int, total: int, reading: Array, unfilled := false) -> void:
	var current: int = reading[0] if not reading.is_empty() else 0
	var maximum: int = reading[1] if not reading.is_empty() else 0
	var used := maximum - clampi(current,0,maxi(0,maximum)) if unfilled else current
	var portion := clampf(float(used) / maximum,0.0,1.0) if maximum > 0 else 0.0
	var filled := start + (end - start) * portion
	var hint := "%s %d / %d" % [Locale.text(Capacity.LABELS[kind]),current,maximum]
	if unfilled:
		hint = Locale.text("エネルギー未充填 %d / %d（残り %d）") % [used,maximum,current]
	_add_sector(layer,kind,start,filled,total,hint)
	_add_sector(layer,"empty",filled,end,total,hint)

func _add_sector(layer: Array, kind: String, start: float, end: float, total: int, hint: String) -> void:
	if start < end:
		layer.append({"kind":kind,"start":start/total,"end":end/total,"hint":hint})

func _add_center_label(parent: Control, key: String, text: String, preferred: int, color: Color) -> Label:
	var label := Label.new()
	label.name = key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	_fit_center_label(label,text,preferred)
	return label

func _fit_center_label(label: Label, text: String, preferred: int) -> void:
	label.text = text
	var font := label.get_theme_font("font")
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,preferred).x
	var fitted := mini(preferred,maxi(1,floori(preferred * CENTER_TEXT_WIDTH / maxf(width,1.0))))
	label.add_theme_font_size_override("font_size",fitted)

## 枠を作り直さず編集中の予算、投入、最大量を描画へ反映する。
func refresh(budget: Dictionary, amounts: Dictionary, total: int, energy: Array, storage := [], modules := {}) -> void:
	_layers = _build_layers(budget,amounts,total,energy,storage,modules)
	_fit_center_label(_reading,str(total),31)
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
