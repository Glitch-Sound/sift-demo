extends Control
## 一つの用途の使用量を、外周と同じ色の区分で表示する。

const CapacityRing := preload("res://game/capacity_ring.gd")
const OUTLINE := Color("#38434a")
const MIN_DIAMETER := 64.0

var _segments: Array[Dictionary] = []
var _reading := Label.new()

func _init() -> void:
	custom_minimum_size = Vector2.ONE*MIN_DIAMETER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reading.name = "UsagePercent"
	_reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reading)
	_reading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_resize_chart)
	_resize_chart()

## 各分類の使用量と、その用途の実際の上限を使用割合へ換算する。
func set_usage(amounts: Dictionary, limit: int) -> void:
	_segments.clear()
	var offset := 0.0
	if limit > 0:
		for key in amounts:
			var end := minf(1.0,offset+float(amounts[key])/limit)
			if end > offset:
				_segments.append({"kind":key,"start":offset,"end":end})
			offset = end
	_reading.text = "%d%%" % roundi(offset*100.0) if limit > 0 else "—"
	queue_redraw()

## 描画する分類と1周に対する区間。空きは含めない。
func segments() -> Array[Dictionary]:
	return _segments

func _resize_chart() -> void:
	_reading.add_theme_font_size_override("font_size",clampi(roundi(size.x*0.25),16,24))
	queue_redraw()

func _draw() -> void:
	var radius := minf(size.x,size.y)*0.5
	var center := size*0.5
	var width := radius * (7.0 / 64.0)
	draw_arc(center,radius-1.0,0,TAU,72,OUTLINE,1.0,true)
	for segment in _segments:
		var span: float = segment.end-segment.start
		var gap := minf(0.006,span*0.2) if _segments.size() > 1 else 0.0
		var layer := CapacityRing.Layer.MODULES if segment.kind in ["slots","triggers","unassigned"] else CapacityRing.Layer.OUTER
		var color: Color = CapacityRing.PALETTES[layer][segment.kind]
		draw_arc(center,radius * (1.0 - 6.5 / 64.0),TAU*(segment.start+gap)-PI*0.5,TAU*(segment.end-gap)-PI*0.5,
			maxi(2,ceili(span*88)),color,width,true)
