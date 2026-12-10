extends Control
## 初回到達の波を描く。地図の情報や操作には触れない。

signal finished

const SHADER := preload("res://game/node_arrival_sonar.gdshader")
const INK := Color("#a0dcda")
const SECONDS := 1.86
const ECHO_DELAY := 0.29
const OUTWARD_FADE := Vector2(0.56,0.98)
const SPARK_CORE := Color("#e8ffeb")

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
	_material.set_shader_parameter("wave_powers",Vector2.ZERO)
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
		_material.set_shader_parameter("wave_powers",Vector2.ZERO)
		return
	var lead := _wave(0.0,minf(edge*0.12,limit),limit)
	var echo_wave := _wave(ECHO_DELAY,minf(edge*0.12,limit),limit*0.90)
	var frame_fade := Vector2(13.0,clampf(minf(size.x,size.y)*0.24,48.0,136.0))
	_material.set_shader_parameter("extent",size)
	_material.set_shader_parameter("frame_fade",frame_fade)
	_material.set_shader_parameter("origin",center)
	_material.set_shader_parameter("wave_radii",Vector2(lead.x,echo_wave.x))
	_material.set_shader_parameter("wave_powers",Vector2(lead.y,echo_wave.y))
	_draw_cell_echoes(center,edge,lead,frame_fade)
	_draw_sparks(center,lead,19,0.0,frame_fade)
	_draw_sparks(center,echo_wave,13,1.62,frame_fade)

func _wave(delay: float, start: float, limit: float) -> Vector2:
	var phase := clampf((_elapsed-delay)/(SECONDS-delay),0.0,1.0)
	var travel := 1.0-pow(1.0-phase,2.25)
	var radius := lerpf(minf(start,limit),limit,travel)
	var opacity := smoothstep(0.0,0.07,phase)*pow(1.0-phase,1.65)
	var outward := 1.0-smoothstep(OUTWARD_FADE.x,OUTWARD_FADE.y,travel)
	opacity *= outward*outward
	return Vector2(radius,opacity)

func _draw_cell_echoes(center: Vector2, edge: float, lead: Vector2, frame_fade: Vector2) -> void:
	if edge < 4.0:
		return
	for offset in _explored:
		var cell := center+Vector2(offset)*edge*(1.0+_gap_ratio)
		var behind := (lead.x-center.distance_to(cell))/edge
		var echo := smoothstep(-0.28,0.12,behind)*(1.0-smoothstep(0.12,0.73,behind))
		echo *= smoothstep(frame_fade.x,frame_fade.y,_frame_distance(cell))
		if echo > 0.001:
			var rect := Rect2(cell-Vector2.ONE*edge*0.5,Vector2.ONE*edge).grow(-1.0)
			draw_rect(rect,Color(INK,echo*lead.y*0.08))
			draw_rect(rect,Color(INK,echo*lead.y*0.26),false,1.2,true)

func _draw_sparks(center: Vector2, wave: Vector2, count: int, offset: float, frame_fade: Vector2) -> void:
	for i in count:
		var seed := float(i)+offset
		var angle := seed*2.399963+sin(seed*5.13)*0.24
		var spread := minf(wave.x*0.18,12.0)
		var radius := wave.x+spread*sin(seed*3.71)+_elapsed*2.8*cos(seed*4.79)
		var point := center+Vector2.from_angle(angle)*radius
		var shimmer := 0.70+0.30*sin(seed*8.07+_elapsed*(3.5+fposmod(seed,3.0)))
		var alpha := wave.y*shimmer*smoothstep(frame_fade.x,frame_fade.y,_frame_distance(point))
		if alpha < 0.015:
			continue
		var core := 0.9+0.65*fposmod(seed*0.618,1.0)
		draw_circle(point,core*3.8,Color(INK,alpha*0.11),true,-1.0,true)
		draw_circle(point,core*2.0,Color(INK,alpha*0.35),true,-1.0,true)
		draw_circle(point,core,Color(SPARK_CORE,alpha),true,-1.0,true)

func _frame_distance(at: Vector2) -> float:
	return minf(minf(at.x,size.x-at.x),minf(at.y,size.y-at.y))
