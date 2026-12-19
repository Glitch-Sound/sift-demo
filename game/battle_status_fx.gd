extends Control
## 戦闘盤面の家紋に状態ごとの小さな演出を重ねる。

const BACK_KINDS := ["burn","delay"]
const FRONT_KINDS := ["burn","shock","virus"]
const FIRE_SHADER := preload("res://game/status_fire.gdshader")
const EMBER := Color("#ee9b59")
const FLAME := Color("#d96a48")
const SPARK := Color("#8ec0dc")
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
		_glow(p,edge * 3.2,FLAME,opacity * 0.44)
		draw_circle(p,edge * 0.62,Color(EMBER.lightened(0.38),opacity * 0.81),true,-1.0,true)

func _draw_shock(center: Vector2, r: float, t: float) -> void:
	# 記号の外側に短い放電をずらして流し、中央の形を光で塗りつぶさない。
	var core := SPARK.lightened(0.88)
	var rim := SPARK.lerp(Color("#706efa"),0.48)
	var scale := clampf(r/30.0,0.80,2.05)
	for i in range(3):
		var flow := t * (1.86 + float(i)*0.23) + float(i)*0.31
		var age := fposmod(flow,1.0)
		if age >= 0.74:
			continue
		var pulse := floori(flow)
		var energy := smoothstep(0.0,0.10,age) * (1.0 - smoothstep(0.30,0.74,age))
		var angle := float(pulse)*2.39996 + float(i)*2.09 + age*0.92
		var direction := Vector2.from_angle(angle)
		var tangent := direction.orthogonal()
		var edge := 0.75 + float(i%2)*0.12
		var anchor := center + direction*r*edge
		var joints := PackedVector2Array([
			anchor - tangent*r*0.23 - direction*r*0.07,
			anchor - tangent*r*0.13 + direction*r*0.04,
			anchor - tangent*r*0.04 - direction*r*0.018,
			anchor + tangent*r*0.075 + direction*r*0.10,
			anchor + tangent*r*0.125 + direction*r*0.04,
			anchor + tangent*r*0.25 + direction*r*0.075,
		])
		var branch := PackedVector2Array([joints[3],joints[3] + direction*r*0.08 - tangent*r*0.025,
			joints[3] + direction*r*0.16 + tangent*r*0.035])
		draw_polyline(joints,Color(rim,energy*0.15),7.0*scale,true)
		draw_polyline(joints,Color(SPARK,energy*0.36),3.3*scale,true)
		draw_polyline(branch,Color(SPARK,energy*0.38),2.4*scale,true)
		draw_polyline(joints,Color(core,energy*0.96),1.2*scale,true)
		draw_polyline(branch,Color(core,energy*0.81),0.80*scale,true)
		_glow(joints[0],r*0.17,SPARK,energy*0.33)
		_glow(joints[3],r*0.23,rim,energy*0.43)
		_glow(joints[-1],r*0.18,SPARK,energy*0.31)
		for j in range(4):
			var life := clampf((age - float(j)*0.025)/0.72,0.0,1.0)
			var strength := sin(PI*life) * (0.95 - float(j)*0.12)
			var drift := life*r*(0.07 + float(j)*0.026)
			var point := joints[0] if j%2 == 0 else joints[-1]
			point += direction*drift + tangent*drift*(-0.68 if j%2 == 0 else 0.47)
			var width := lerpf(1.2,0.42,life)*scale
			_glow(point,width*4.1,SPARK,strength*0.36)
			draw_circle(point,width,Color(core,strength*0.91),true,-1.0,true)

func _draw_infection(center: Vector2, r: float, t: float) -> void:
	var fumes := Color("#717232")
	for j in range(3):
		var phase := t * 0.71 + float(j) * 2.1
		var mist := center + Vector2(sin(phase) * r * 0.27,cos(phase * 0.81) * r * 0.22)
		_glow(mist,r * (0.42 + float(j) * 0.06),fumes,0.13 + sin(phase) * 0.035)
	for i in range(6):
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
		draw_arc(center,edge,0.0,TAU,42,Color(RING,opacity * 0.12),3.8,true)
		draw_arc(center,edge,0.0,TAU,42,Color(RING,opacity * 0.53),1.2,true)
		draw_arc(center,edge * 0.84,phase,phase + TAU * 0.68,28,Color(RING,opacity * 0.36),1.0,true)
		for j in range(3):
			var angle := phase + TAU * float(j) / 3.0
			var head := center + Vector2.from_angle(angle) * edge
			_glow(head,5.5,RING,opacity * 0.54)
			draw_arc(center,edge,angle - 0.38,angle,8,Color(RING.lightened(0.56),opacity * 0.78),1.4,true)
