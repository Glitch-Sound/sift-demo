extends Control
## 戦闘盤面の家紋に状態ごとの小さな演出を重ねる。

const KINDS := ["burn","shock","virus","delay"]
const EMBER := Color("#ee9b59")
const FLAME := Color("#d96a48")
const SPARK := Color("#a9d7fc")
const BUBBLE := Color("#b1ce8b")
const RING := Color("#b1bbdc")
const FRAME_MS := 33

var active_statuses: Array[String] = []
var _phase := 0.0
var _previous_frame := -1

## 付着中の状態を採用し、同じ盤面上の別ユニットとは表示の位相をずらす。
func _init(statuses: Dictionary, row: int, allied: bool) -> void:
	for kind: String in KINDS:
		if not statuses.get(kind,[]).is_empty():
			active_statuses.append(kind)
	_phase = float(row) * 0.239 + (0.43 if allied else 0.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(_delta: float) -> void:
	var frame := floori(float(Time.get_ticks_msec()) / FRAME_MS)
	if frame != _previous_frame:
		_previous_frame = frame
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x,size.y) * 0.42
	# 戦闘行動で描画ノードを作り直しても、アニメーションの位相を保つ。
	var t := maxf(0.0,float(_previous_frame)) * FRAME_MS * 0.001 + _phase
	if "delay" in active_statuses:
		_draw_delay(center,radius,t)
	if "burn" in active_statuses:
		_draw_burn(center,radius,t)
	if "virus" in active_statuses:
		_draw_infection(center,radius,t)
	if "shock" in active_statuses:
		_draw_shock(center,radius,t)

func _draw_burn(center: Vector2, r: float, t: float) -> void:
	for i in range(7):
		var age := fposmod(t * (0.71 + float(i % 3) * 0.09) + float(i) * 0.217,1.0)
		var lane := (float(i) - 3.0) * r * 0.19
		var drift := sin(t * 2.9 + float(i) * 3.1) * (2.0 + age * 2.0)
		var p := center + Vector2(lane + drift,r * (0.78 - 1.46 * age))
		var opacity := sin(PI * age)
		var width := (1.0 - age) * 3.6 + 0.8
		draw_line(p + Vector2(-drift * 0.3,5.0),p,Color(FLAME,opacity * 0.63),width,true)
		draw_circle(p,maxf(0.8,width * 0.35),Color(EMBER,opacity * 0.89),true,-1.0,true)

func _draw_shock(center: Vector2, r: float, t: float) -> void:
	for i in range(2):
		var burst_time := t * 2.9 + float(i) * 0.48
		var age := fposmod(burst_time,1.0)
		if age >= 0.4:
			continue
		var angle := float(floori(burst_time)) * 2.39996 + float(i) * 2.1
		var points := PackedVector2Array()
		for j in range(5):
			var theta := angle + (float(j) - 2.0) * 0.19
			var jagged := 0.82 if j % 2 == 0 else 0.59
			points.append(center + Vector2.from_angle(theta) * r * jagged)
		var strength := 1.0 - age / 0.4
		draw_polyline(points,Color(SPARK,strength * 0.29),3.1,true)
		draw_polyline(points,Color(SPARK,strength * 0.94),1.25,true)
		draw_circle(points[-1],1.45,Color(SPARK,strength * 0.92),true,-1.0,true)

func _draw_infection(center: Vector2, r: float, t: float) -> void:
	for i in range(6):
		var age := fposmod(t * (0.53 + float(i % 3) * 0.062) + float(i) * 0.193,1.0)
		var lane := sin(float(i) * 3.9) * r * (0.18 + age * 0.45)
		var p := center + Vector2(lane + sin(t * 2.5 + float(i)) * 1.7,r * (0.33 - age * 1.08))
		var edge := lerpf(1.2,3.6,age)
		var opacity := sin(PI * age)
		draw_circle(p,edge,Color(BUBBLE,opacity * 0.09),true,-1.0,true)
		draw_arc(p,edge,0.0,TAU,16,Color(BUBBLE,opacity * 0.85),1.15,true)

func _draw_delay(center: Vector2, r: float, t: float) -> void:
	for i in range(2):
		var age := fposmod(t / 2.65 + float(i) * 0.5,1.0)
		var edge := r * lerpf(1.0,0.27,smoothstep(0.0,1.0,age))
		var opacity := sin(PI * age)
		draw_arc(center,edge,0.0,TAU,36,Color(RING,opacity * 0.56),1.4,true)
