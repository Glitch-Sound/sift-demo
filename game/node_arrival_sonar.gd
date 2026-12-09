extends Control
## 初回到達の波を描く。地図の情報や操作には触れない。

signal finished

const SHADER := preload("res://game/node_arrival_sonar.gdshader")
const INK := Color("#a0dcda")
const SECONDS := 1.86

var _geometry: Callable
var _explored: Array[Vector2i]
var _gap_ratio: float
var _elapsed := 0.0
var _rim := ColorRect.new()
var _material := ShaderMaterial.new()

## geometry はマス中心と表示辺長、explored は中心基準の開示済みセル、gap_ratio はセル間隔と辺長の比。
func _init(geometry: Callable, explored: Array[Vector2i], gap_ratio: float) -> void:
	_geometry = geometry
	_explored = explored
	_gap_ratio = gap_ratio
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 到達通知を待つ間も、地図を描画して経過時間を保つ。
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = SHADER
	_material.set_shader_parameter("power",0.0)
	_rim.material = _material
	add_child(_rim)
	_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= SECONDS:
		set_process(false)
		finished.emit()
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var geometry: Vector3 = _geometry.call()
	var center := Vector2(geometry.x,geometry.y)
	var edge := geometry.z
	var limit := _frame_distance(center)*0.94
	if limit <= 0.0:
		_material.set_shader_parameter("power",0.0)
		return
	var u := _elapsed/SECONDS
	var radius := lerpf(minf(edge*0.12,limit),limit,1.0-pow(1.0-u,2.25))
	var opacity := smoothstep(0.0,0.045,u)*pow(1.0-u,1.65)
	_material.set_shader_parameter("extent",size)
	_material.set_shader_parameter("origin",center)
	_material.set_shader_parameter("wave_radius",radius)
	_material.set_shader_parameter("power",opacity)
	if edge < 4.0:
		return
	for offset in _explored:
		var cell := center+Vector2(offset)*edge*(1.0+_gap_ratio)
		var behind := (radius-center.distance_to(cell))/edge
		var echo := smoothstep(-0.28,0.12,behind)*(1.0-smoothstep(0.12,0.73,behind))
		echo *= smoothstep(13.0,clampf(minf(size.x,size.y)*0.15,35.0,88.0),_frame_distance(cell))
		if echo > 0.001:
			var rect := Rect2(cell-Vector2.ONE*edge*0.5,Vector2.ONE*edge).grow(-1.0)
			draw_rect(rect,Color(INK,echo*opacity*0.08))
			draw_rect(rect,Color(INK,echo*opacity*0.26),false,1.2,true)

func _frame_distance(at: Vector2) -> float:
	return minf(minf(at.x,size.x-at.x),minf(at.y,size.y-at.y))
