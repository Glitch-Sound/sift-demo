extends Control
## 総容量から4用途への配分を、太さが配分に比例する帯で表示する。

const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")
const Locale := preload("res://game/localization.gd")

const CHART_HEIGHT := 114.0
const LABEL_SIZE := 14
const LABEL_GAP := 12.0
const PORTRAIT_SCALE := 2.6
const INK := Color("#e9f2f0")

var _total_caption: Label
var _total_reading: Label
var _names := {}
var _values := {}
var _budget := {}
var _total := 0
var _bands: Array[Dictionary] = []
var _scale := 1.0
var _source_x := 0.0
var _destination_x := 0.0

func _init() -> void:
	name = "BudgetAllocationFlow"
	custom_minimum_size.y = CHART_HEIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_total_caption = _add_label("AllocationCaption",Locale.text("リソース総量"),LABEL_SIZE,INK)
	_total_reading = _add_label("AllocationTotal","",24,INK)
	for kind: String in Capacity.CATEGORIES:
		var color: Color = CapacityRing.PALETTES[CapacityRing.Layer.MIDDLE][kind]
		_names[kind] = _add_label("AllocationName_"+kind,Locale.text(Capacity.LABELS[kind]),LABEL_SIZE,color)
		var value := _add_label("AllocationValue_"+kind,"",LABEL_SIZE,INK)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_values[kind] = value
	resized.connect(_layout)

## 縦画面でのビューポート縮小を補い、図の高さと文字を拡大する。
func fit_portrait(portrait: bool) -> void:
	_scale = PORTRAIT_SCALE if portrait else 1.0
	custom_minimum_size.y = CHART_HEIGHT*_scale
	for label in get_children():
		var preferred := 24 if label == _total_reading else LABEL_SIZE
		label.add_theme_font_size_override("font_size",roundi(preferred*_scale))
	_layout()

## 総容量と4用途の配分案を容量単位で表示する。
func set_allocation(budget: Dictionary, total: int) -> void:
	_budget = budget.duplicate()
	_total = total
	_total_reading.text = str(total)
	for kind: String in Capacity.CATEGORIES:
		_values[kind].text = str(int(budget[kind]))
	_layout()

## 描画する帯の用途、両端の開始位置、太さと色を返す。
func bands() -> Array[Dictionary]:
	return _bands

func _add_label(id: String, text: String, font_size: int, ink: Color) -> Label:
	var label := Label.new()
	label.name = id
	label.text = text
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func _layout() -> void:
	if _budget.is_empty():
		return
	_bands.clear()
	_total_caption.reset_size()
	_total_reading.reset_size()
	var total_height := _total_caption.size.y+_total_reading.size.y
	_total_caption.position = Vector2(0,(size.y-total_height)*0.5)
	_total_reading.position = Vector2(0,_total_caption.position.y+_total_caption.size.y)
	var gap := LABEL_GAP*_scale
	_source_x = maxf(_total_caption.size.x,_total_reading.size.x)+gap

	var title_width := 0.0
	var value_width := 0.0
	var row := 0.0
	for kind: String in Capacity.CATEGORIES:
		var title: Vector2 = _names[kind].get_minimum_size()
		var value: Vector2 = _values[kind].get_minimum_size()
		title_width = maxf(title_width,title.x)
		value_width = maxf(value_width,value.x)
		row = maxf(row,maxf(title.y,value.y))
	var label_x := size.x-title_width-value_width-gap
	_destination_x = label_x-gap
	# 各行に文字の高さを確保し、余った高さだけを比率に応じて帯へ配る。
	var flow_height := maxf(0.0,size.y-row*Capacity.CATEGORIES.size())
	var source_y := (size.y-flow_height)*0.5
	var row_start := 0.0
	for kind: String in Capacity.CATEGORIES:
		var thickness := flow_height*float(_budget[kind])/_total if _total > 0 else 0.0
		var center_y := row_start+(row+thickness)*0.5
		_names[kind].size = Vector2(title_width,row)
		_names[kind].position = Vector2(label_x,center_y-row*0.5)
		_values[kind].size = Vector2(value_width,row)
		_values[kind].position = Vector2(size.x-value_width,center_y-row*0.5)
		if thickness > 0.0:
			_bands.append({"kind":kind,"source":source_y,"destination":center_y-thickness*0.5,
				"thickness":thickness,"color":CapacityRing.PALETTES[CapacityRing.Layer.MIDDLE][kind]})
		source_y += thickness
		row_start += row+thickness
	queue_redraw()

func _draw() -> void:
	if _destination_x <= _source_x:
		return
	if not _bands.is_empty():
		var top := float(_bands.front().source)
		var bottom := float(_bands.back().source)+float(_bands.back().thickness)
		draw_rect(Rect2(_source_x-4.0*_scale,top,4.0*_scale,bottom-top),CapacityRing.PALETTES[CapacityRing.Layer.INNER].total)
	for band: Dictionary in _bands:
		var points := PackedVector2Array()
		var lower := PackedVector2Array()
		for step in range(25):
			var t := float(step)/24.0
			var y := lerpf(band.source,band.destination,smoothstep(0.0,1.0,t))
			var x := lerpf(_source_x,_destination_x,t)
			points.append(Vector2(x,y))
			lower.append(Vector2(x,y+float(band.thickness)))
		lower.reverse()
		points.append_array(lower)
		draw_colored_polygon(points,band.color)
