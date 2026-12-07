extends Control
## 戦闘盤面の家紋に状態ごとの小さな演出を重ねる。

const BACK_KINDS := ["burn","delay"]
const FRONT_KINDS := ["burn","shock","virus"]
const FIRE_SHADER := preload("res://game/status_fire.gdshader")
const EMBER := Color("#ee9b59")
const FLAME := Color("#d96a48")
const SPARK := Color("#70c9ff")
const BUBBLE := Color("#a7d758")
const RING := Color("#b1bbdc")
const FRAME_MS := 33

var active_statuses: Array[String] = []
var _behind := false
var _phase := 0.0
var _previous_frame := -1
var _fire: ShaderMaterial
static var _glow_brush: GradientTexture2D

## 付着中の状態を採用し、同じ盤面上の別ユニットとは表示の位相をずらす。
## behind で家紋の背面と前面に置く演出を分ける。
func _init(statuses: Dictionary, row: int, allied: bool, behind: bool) -> void:
	_behind = behind
	for kind: String in (BACK_KINDS if behind else FRONT_KINDS):
		if not statuses.get(kind,[]).is_empty():
			active_statuses.append(kind)
	_phase = float(row) * 0.239 + (0.43 if allied else 0.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _ready() -> void:
	if not _behind or "burn" not in active_statuses:
		return
	var flame := ColorRect.new()
	flame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flame.show_behind_parent = true
	_fire = ShaderMaterial.new()
	_fire.shader = FIRE_SHADER
	flame.material = _fire
	add_child(flame)
	flame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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
	if _fire != null:
		_fire.set_shader_parameter("age",t)
	if not _behind and "burn" in active_statuses:
		_draw_burn(center,radius,t)
	if "virus" in active_statuses:
		_draw_infection(center,radius,t)
	if "shock" in active_statuses:
		_draw_shock(center,radius,t)

func _glow(p: Vector2, radius: float, ink: Color, alpha: float) -> void:
	if _glow_brush == null:
		var falloff := Gradient.new()
		falloff.offsets = PackedFloat32Array([0.0,0.28,0.59,1.0])
		falloff.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.67),Color(1,1,1,0.20),Color(1,1,1,0)])
		_glow_brush = GradientTexture2D.new()
		_glow_brush.width = 48
		_glow_brush.height = 48
		_glow_brush.gradient = falloff
		_glow_brush.fill = GradientTexture2D.FILL_RADIAL
		_glow_brush.fill_from = Vector2(0.5,0.5)
		_glow_brush.fill_to = Vector2(1.0,0.5)
	draw_texture_rect(_glow_brush,Rect2(p - Vector2.ONE * radius,Vector2.ONE * radius * 2.0),
		false,Color(ink,alpha))

func _draw_burn(center: Vector2, r: float, t: float) -> void:
	for i in range(8):
		var age := fposmod(t * (0.69 + float(i % 3) * 0.095) + float(i) * 0.217,1.0)
		var lane := (float(i) - 3.5) * r * age * 0.23
		var drift := sin(t * 4.25 + float(i) * 3.1 + age * 3.5) * age * 5.0
		var p := center + Vector2(lane + drift,r * (0.46 - 1.25 * age))
		var opacity := sin(PI * age)
		var edge := lerpf(2.0,0.65,age)
		_glow(p,edge * 3.2,FLAME,opacity * 0.62)
		draw_circle(p,edge * 0.62,Color(EMBER.lightened(0.38),opacity * 0.94),true,-1.0,true)

func _draw_shock(center: Vector2, r: float, t: float) -> void:
	_glow(center,r * 1.08,SPARK,0.14)
	for i in range(2):
		var flow := t * (2.8 + float(i) * 0.39) + float(i) * 0.318
		var age := fposmod(flow,1.0)
		if age >= 0.69:
			continue
		var pulse := floori(flow)
		var nonce := float(pulse * 89 + i * 31)
		var angle := float(pulse) * 2.39996 + float(i) * 2.12
		var direction := Vector2.from_angle(angle)
		var root := center + direction.rotated(0.65) * r * (0.12 if i == 0 else 0.30)
		var end := center + direction * r * (1.04 if i == 0 else 0.94)
		var power := smoothstep(0.0,0.06,age) * (1.0 - smoothstep(0.34,0.69,age))
		if age > 0.25 and age < 0.33:
			power *= 0.40
		var bolt := _electric_path(root,end,nonce,21,r * 0.25)
		_draw_arc_spark(bolt,power,1.0 if i == 0 else 0.84)
		var split := 9 if i == 0 else 13
		var base := bolt[split]
		var side := -1.0 if pulse % 2 == 0 else 1.0
		var tip := base + direction.rotated(side * 1.17) * r * 0.38
		var branch := _electric_path(base,tip,nonce + 29.5,12,r * 0.13)
		_draw_arc_spark(branch,power * 0.65,0.53)
		_glow(bolt[8],r * 0.40,SPARK,power * 0.37)
		_glow(bolt[16],r * 0.25,SPARK,power * 0.27)

func _electric_path(start: Vector2, end: Vector2, seed: float, count: int, wobble: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var normal := (end - start).normalized().orthogonal()
	for i in range(count):
		var step := float(i) / float(count - 1)
		var envelope := sin(PI * step)
		var bend := sin(seed * 0.71 + step * 9.3) * 0.58 + sin(seed * 1.17 - step * 22.0) * 0.27
		var grain := sin(seed * 13.06 + float(i) * 44.67) * 0.19
		points.append(start.lerp(end,step) + normal * (bend + grain) * envelope * wobble)
	return points

func _draw_arc_spark(points: PackedVector2Array, energy: float, width: float) -> void:
	draw_polyline(points,Color(SPARK,energy * 0.16),width * 8.4,true)
	draw_polyline(points,Color(SPARK,energy * 0.44),width * 3.45,true)
	draw_polyline(points,Color(SPARK.lightened(0.88),energy * 0.99),width * 1.1,true)

func _draw_infection(center: Vector2, r: float, t: float) -> void:
	var fumes := Color("#717232")
	for j in range(3):
		var phase := t * 0.71 + float(j) * 2.1
		var mist := center + Vector2(sin(phase) * r * 0.27,cos(phase * 0.81) * r * 0.22)
		_glow(mist,r * (0.42 + float(j) * 0.06),fumes,0.13 + sin(phase) * 0.035)
	for i in range(8):
		var age := fposmod(t * (0.41 + float(i % 3) * 0.085) + float(i) * 0.173,1.0)
		var lane := sin(float(i) * 3.9) * r * (0.12 + age * 0.61)
		var p := center + Vector2(lane + sin(t * 2.6 + float(i)) * (1.1 + age * 3.3),
			r * (0.39 - age * 1.2))
		var radius := lerpf(0.77,2.23,age) * (1.0 if i % 3 == 0 else 0.70)
		var opacity := smoothstep(0.0,0.21,age) * (1.0 - smoothstep(0.65,1.0,age))
		var points := PackedVector2Array()
		var tilt := sin(t * 2.7 + float(i)) * 0.57
		for j in range(25):
			var angle := float(j) * TAU / 24.0
			var blob := Vector2(cos(angle),sin(angle) * (1.09 + sin(float(i) * 2.0) * 0.17))
			var wobble := 1.0 + sin(angle * 2.0 + t * 3.3 + float(i)) * 0.05
			points.append(p + blob.rotated(tilt) * radius * wobble)
		_glow(p + Vector2(0.0,-radius * 0.4),radius * 2.85,fumes,opacity * 0.67)
		draw_colored_polygon(points,Color(0.105,0.17,0.035,opacity * 0.77))
		draw_polyline(points,Color(BUBBLE,opacity * 0.44),1.2,true)
		draw_polyline(points,Color(BUBBLE.lightened(0.26),opacity * 0.86),1.05,true)
		draw_arc(p,radius * 0.88,3.6 + tilt,4.5 + tilt,7,Color(BUBBLE.lightened(0.56),opacity * 0.88),1.05,true)
		if i % 2 == 0:
			_glow(p + Vector2(3.7,-1.3) * radius,radius * 0.72,BUBBLE,opacity * 0.64)

func _draw_delay(center: Vector2, r: float, t: float) -> void:
	for i in range(2):
		var age := fposmod(t / 4.35 + float(i) * 0.5,1.0)
		var edge := r * lerpf(1.0,0.24,smoothstep(0.0,1.0,age))
		var opacity := sin(PI * age)
		var phase := t * 0.20 + float(i) * PI
		draw_arc(center,edge,0.0,TAU,42,Color(RING,opacity * 0.18),5.5,true)
		draw_arc(center,edge,0.0,TAU,42,Color(RING,opacity * 0.61),1.5,true)
		draw_arc(center,edge * 0.84,phase,phase + TAU * 0.68,28,Color(RING,opacity * 0.36),1.0,true)
		for j in range(3):
			var angle := phase + TAU * float(j) / 3.0
			var head := center + Vector2.from_angle(angle) * edge
			_glow(head,5.5,RING,opacity * 0.54)
			draw_arc(center,edge,angle - 0.38,angle,8,Color(RING.lightened(0.56),opacity * 0.91),1.8,true)
