extends Control
## 初回到達の波を描く。地図の情報や操作には触れない。

signal finished

const SHADER := preload("res://game/node_arrival_sonar.gdshader")
const INK := Color("#a0dcda")
const SECONDS := 2.70
const SWEEP_SECONDS := 1.86
const FAST_SWEEP_SECONDS := 0.62
const ECHO_DELAY := 0.29
const SPARK_CORE := Color("#e8ffeb")
const SPARK_COOL := Color("#9de0fb")

var _geometry: Callable
var _map_frame: Callable
var _explored: Array[Vector2i]
var _gap_ratio: float
var _elapsed := 0.0
var _rim := ColorRect.new()
var _material := ShaderMaterial.new()

## geometry は画面内のマス中心と表示辺長、map_frame は画面内の地図の枠。
## explored は中心基準の開示済みセル、gap_ratio はセル間隔と辺長の比。
func _init(geometry: Callable, map_frame: Callable, explored: Array[Vector2i], gap_ratio: float) -> void:
	_geometry = geometry
	_map_frame = map_frame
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
	var far_corner := Vector2(maxf(center.x,size.x-center.x),maxf(center.y,size.y-center.y))
	var limit := far_corner.length()+maxf(36.0,minf(size.x,size.y)*0.08)
	var sweep := _sweep_time()
	var lead := _wave(sweep,0.0,edge*0.12,limit)
	var echo_wave := _wave(sweep,ECHO_DELAY,edge*0.12,limit)
	_material.set_shader_parameter("extent",size)
	_material.set_shader_parameter("origin",center)
	_material.set_shader_parameter("wave_radii",Vector2(lead.x,echo_wave.x))
	_material.set_shader_parameter("wave_powers",Vector2(lead.y,echo_wave.y))
	_draw_cell_echoes(center,edge,lead)
	_draw_sparks(center,lead,19,0.0)
	_draw_sparks(center,echo_wave,13,1.62)

func _sweep_time() -> float:
	if _elapsed <= FAST_SWEEP_SECONDS:
		return _elapsed
	var tail := clampf((_elapsed-FAST_SWEEP_SECONDS)/(SECONDS-FAST_SWEEP_SECONDS),0.0,1.0)
	var boost := (SECONDS-SWEEP_SECONDS)/(SWEEP_SECONDS-FAST_SWEEP_SECONDS)
	# 継ぎ目の速度を保ったまま、後半に余韻を持たせる。
	var eased := tail+boost*tail*(1.0-tail)*(1.0-tail)
	return lerpf(FAST_SWEEP_SECONDS,SWEEP_SECONDS,eased)

func _wave(sweep: float, delay: float, start: float, limit: float) -> Vector3:
	var phase := clampf((sweep-delay)/(SWEEP_SECONDS-delay),0.0,1.0)
	var travel := phase*(1.42-0.42*phase)
	var radius := lerpf(start,limit,travel)
	var opacity := smoothstep(0.0,0.09,phase)*(1.0-smoothstep(0.08,1.0,phase))
	opacity *= 1.0-smoothstep(0.60,0.96,phase)
	return Vector3(radius,opacity,phase)

func _draw_cell_echoes(center: Vector2, edge: float, lead: Vector3) -> void:
	if edge < 4.0:
		return
	var frame: Rect2 = _map_frame.call()
	for offset in _explored:
		var cell := center+Vector2(offset)*edge*(1.0+_gap_ratio)
		var behind := (lead.x-center.distance_to(cell))/edge
		var echo := smoothstep(-0.28,0.12,behind)*(1.0-smoothstep(0.12,0.73,behind))
		if echo > 0.001:
			var rect := Rect2(cell-Vector2.ONE*edge*0.5,Vector2.ONE*edge).grow(-1.0)
			if frame.encloses(rect):
				draw_rect(rect,Color(INK,echo*lead.y*0.08))
				draw_rect(rect,Color(INK,echo*lead.y*0.26),false,1.2,true)

func _draw_sparks(center: Vector2, wave: Vector3, count: int, offset: float) -> void:
	for i in count:
		var seed := float(i)+offset
		var spark := _spark_sample(center,wave,seed)
		if spark.z < 0.012:
			continue
		var point := Vector2(spark.x,spark.y)
		var core := spark.w
		var tint := SPARK_CORE.lerp(SPARK_COOL,fposmod(seed*0.382,1.0)*0.72)
		if fposmod(seed*0.618,1.0) > 0.64:
			var tail := center.direction_to(point)*core*4.5
			draw_line(point-tail,point,Color(tint,spark.z*0.34),1.0,true)
		draw_circle(point,core*3.2,Color(tint,spark.z*0.10),true,-1.0,true)
		draw_circle(point,core*1.9,Color(tint,spark.z*0.28),true,-1.0,true)
		draw_circle(point,core,Color(tint,spark.z),true,-1.0,true)

func _spark_sample(center: Vector2, wave: Vector3, seed: float) -> Vector4:
	var grain := fposmod(seed*0.754877,1.0)
	var birth := 0.035+grain*0.27
	var death := 0.63+fposmod(seed*0.438,1.0)*0.35
	var drift := maxf(0.0,wave.z-birth)
	var angle := seed*2.399963+sin(seed*5.13)*0.24
	angle += drift*(grain-0.5)*0.34+drift*sin(seed*3.41+drift*8.0)*0.10
	var spread := minf(wave.x*0.18,15.0)
	var radius := maxf(0.0,wave.x+spread*sin(seed*3.71)+drift*(grain-0.5)*82.0)
	var point := center+Vector2.from_angle(angle)*radius
	var envelope := smoothstep(birth,birth+0.08,wave.z)*(1.0-smoothstep(death-0.17,death,wave.z))
	var pulse := pow(0.5+0.5*sin(seed*8.07+drift*(16.0+grain*16.0)),2.0)
	var alpha := wave.y*envelope*(0.32+0.68*pulse)
	var core := (0.72+0.92*grain)*(0.86+0.25*pulse)
	return Vector4(point.x,point.y,alpha,core)
