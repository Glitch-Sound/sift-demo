extends Control
## 継承システムが起動中の敵盤面に、マスの占有と無関係な背景回路を描く。

const Pulse := preload("res://game/circuit_pulse.gd")
const Crest := preload("res://game/crest.gd")
const VIOLET := Color("#b499fa")
const CYAN := Color("#8fc9e8")
var _columns: int
var _rows: int
var _pitch: float
var _edge: float
var _outer: Color
var _inner: Color
var _routes: Array
var _local_guard: bool

## dimensions は敵側の盤面の列数と行数。pitch と edge はマス間隔とマスの辺を表す。
func _init(dimensions: Vector2i, pitch: float, edge: float, local_guard := false) -> void:
	_local_guard = local_guard
	_columns = dimensions.x
	_rows = dimensions.y
	_pitch = pitch
	_edge = edge
	size = Vector2(dimensions-Vector2i.ONE)*pitch+Vector2.ONE*edge
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_outer = Crest.LIMIT_OUTER_INK if local_guard else VIOLET
	_inner = Crest.LIMIT_INNER_INK if local_guard else CYAN
	name = "GuardLimitLattice" if local_guard else "InheritanceBoardLattice"
	_routes = _make_routes()
	var flow := Pulse.new()
	add_child(flow)
	flow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flow.set_geometry(_routes,[_outer.lightened(0.38),_outer.lightened(0.34),_inner.lightened(0.22),_inner.lightened(0.26)],
		6.4 if local_guard else 8.0,0.07)

func _draw() -> void:
	# 細い端子を全マスに敷き、占有枠とは異なる線の薄さにする。
	for y in _rows:
		for x in _columns:
			var at := Vector2(x,y)*_pitch
			var alpha := 0.33 if (x+y)%4 == 0 else 0.19
			draw_line(at+Vector2(4,7),at+Vector2(4,4),Color(_outer,alpha),0.95,true)
			draw_line(at+Vector2(4,4),at+Vector2(10,4),Color(_outer,alpha),0.95,true)
			draw_circle(at+Vector2(_edge-5,_edge-5),1.05,Color(_inner,alpha*0.82),true,-1.0,true)
	for index in _routes.size():
		var ink := _outer if index < 2 else _inner
		var points: PackedVector2Array = _routes[index]
		draw_polyline(points,Color(ink,0.10),4.0,true)
		draw_polyline(points,Color(ink,0.29 if index < 2 else 0.22),1.05,true)
		for endpoint: Vector2 in [points[0],points[-1]]:
			draw_circle(endpoint,3.0,Color(ink,0.13),true,-1.0,true)
			draw_circle(endpoint,1.28,Color(ink,0.57),true,-1.0,true)
	if not _local_guard:
		_draw_auxiliary_traces()

func _draw_auxiliary_traces() -> void:
	var paths := [
		[Vector2(.03,.17),Vector2(.15,.17),Vector2(.22,.09),Vector2(.35,.09),Vector2(.41,.15)],
		[Vector2(.03,.47),Vector2(.20,.47),Vector2(.25,.40),Vector2(.35,.40),Vector2(.39,.36)],
		[Vector2(.04,.60),Vector2(.15,.60),Vector2(.21,.55),Vector2(.29,.55),Vector2(.35,.61)],
		[Vector2(.07,.88),Vector2(.18,.88),Vector2(.27,.95),Vector2(.44,.95),Vector2(.51,.87)],
		[Vector2(.96,.09),Vector2(.82,.09),Vector2(.76,.14),Vector2(.64,.14),Vector2(.59,.20)],
		[Vector2(.97,.45),Vector2(.88,.45),Vector2(.76,.54),Vector2(.64,.54),Vector2(.58,.48)],
		[Vector2(.96,.63),Vector2(.89,.63),Vector2(.82,.57),Vector2(.73,.57),Vector2(.69,.61)],
		[Vector2(.94,.91),Vector2(.83,.91),Vector2(.75,.85),Vector2(.63,.85),Vector2(.57,.91)],
	]
	for i in paths.size():
		var color := _outer if i % 2 == 0 else _inner
		var points := PackedVector2Array()
		for point: Vector2 in paths[i]:
			points.append(point*size)
		draw_polyline(points,Color(color,0.22 if i % 3 == 0 else 0.16),0.62,true)
		draw_circle(points[-1],0.9,Color(color,0.28),true,-1.0,true)


func _make_routes() -> Array:
	var low := Vector2(7,7)
	var extents := size-2.0*low
	var normalized := [
		[Vector2(0,0.31),Vector2(0.08,0.31),Vector2(0.18,0.16),Vector2(0.35,0.16),Vector2(0.47,0.35),Vector2(0.75,0.35),Vector2(0.85,0.18),Vector2(1,0.18)],
		[Vector2(0,0.72),Vector2(0.15,0.72),Vector2(0.25,0.87),Vector2(0.42,0.87),Vector2(0.54,0.65),Vector2(0.72,0.65),Vector2(0.86,0.77),Vector2(1,0.77)],
		[Vector2(0.08,0),Vector2(0.08,0.13),Vector2(0.26,0.43),Vector2(0.45,0.43),Vector2(0.62,0.63),Vector2(0.81,0.63),Vector2(0.94,0.84),Vector2(0.94,1)],
		[Vector2(0.22,1),Vector2(0.22,0.86),Vector2(0.35,0.68),Vector2(0.49,0.68),Vector2(0.66,0.44),Vector2(0.84,0.44),Vector2(0.92,0.30),Vector2(0.92,0)],
	]
	var result := []
	for index in normalized.size():
		var points := PackedVector2Array()
		for point: Vector2 in normalized[index]:
			points.append(low+point*extents)
		result.append(points)
	return result
