extends Control
## 命中した枠に、属性または装甲による反応を短く描く。

const DURATION := 0.50
const CUT := Color("#d4f6ff")
const IMPACT := Color("#f2ab72")
const PIERCE := Color("#ffe291")
const CYBER := Color("#c2a8f6")
const ARMOR := Color("#a9c9df")

var attribute: String
var armored: bool
var incoming: float
var elapsed := 0.0

## attribute は命中した攻撃の属性、blocked は追加の装甲軽減、towards_right は攻撃側からの向き。
func _init(kind: String, blocked: bool, towards_right: bool) -> void:
	attribute = kind
	armored = blocked
	incoming = 1.0 if towards_right else -1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var r := minf(size.x,size.y) * 0.43
	var u := clampf(elapsed / DURATION,0.0,1.0)
	if armored:
		_draw_armor(center,r,u)
		return
	match attribute:
		"cut": _draw_cut(center,r,u)
		"impact": _draw_impact(center,r,u)
		"bullet": _draw_pierce(center,r,u)
		"cyber": _draw_cyber(center,r,u)

func _cut_path(center: Vector2, r: float, position: float) -> Vector2:
	return center + Vector2(lerpf(0.53,-0.52,position) + sin(PI*position) * 0.13,
		lerpf(-0.97,0.97,position)) * r

func _draw_cut(center: Vector2, r: float, u: float) -> void:
	var a := 1.0 - smoothstep(0.16,0.55,u)
	var lead := clampf(u * 8.9 + 0.08,0.0,1.0)
	var points := PackedVector2Array()
	for i in range(20):
		points.append(_cut_path(center,r,float(i) * lead / 19.0))
	draw_polyline(points,Color(CUT,a * 0.095),3.5,true)
	for i in range(1,points.size()):
		var p := float(i) * lead / 19.0
		var taper := lerpf(0.64,1.43,sin(PI*p))
		draw_line(points[i-1],points[i],Color(CUT.lightened(0.28),a * (0.73 + 0.26*sin(PI*p))),taper,true)
	if lead < 1.0:
		draw_circle(_cut_path(center,r,lead),0.94,Color(Color.WHITE,a * 0.88),true,-1.0,true)
	if u > 0.06 and u < 0.37:
		_specks(center,r,(u - 0.06)/0.31,CUT,5,0.48)

func _draw_impact(center: Vector2, r: float, u: float) -> void:
	var edge := r * lerpf(0.16,0.98,smoothstep(0.0,1.0,u))
	var a := 1.0 - u
	draw_circle(center,r * maxf(0.06,0.26 - u*0.2),Color(IMPACT,a * a * 0.17),true,-1.0,true)
	draw_arc(center,edge,0.0,TAU,32,Color(IMPACT,a * 0.24),5.2,true)
	draw_arc(center,edge,0.0,TAU,32,Color(IMPACT.lightened(0.29),a * 0.77),1.6,true)
	if u > 0.11:
		draw_arc(center,edge * 0.80,0.2,TAU - 0.20,28,Color(IMPACT,a * 0.30),1.0,true)
	_specks(center,r,u,IMPACT,8,0.94)

func _draw_pierce(center: Vector2, r: float, u: float) -> void:
	for i in range(3):
		var step := clampf((u - float(i) * 0.055) * 3.8,0.0,1.0)
		var a := 1.0 - step
		var v := Vector2(incoming,-0.22)
		var head := center + Vector2(0.0,(float(i)-1.0)*r*0.19) + v * r * lerpf(-0.98,1.03,step)
		var tail := head - v * r * (0.25 + 0.48 * a)
		draw_line(tail,head,Color(PIERCE,a * 0.21),4.0,true)
		draw_line(tail,head,Color(PIERCE.lightened(0.48),a),1.5,true)
	_specks(center + Vector2(incoming*r*0.19,0.0),r,u,PIERCE,5,0.70)

func _draw_cyber(center: Vector2, r: float, u: float) -> void:
	var a := 1.0 - u
	var edge := r * lerpf(0.26,0.66,smoothstep(0.0,1.0,u))
	for i in range(4):
		var corner := Vector2.from_angle(float(i) * PI/2.0+PI/4.0) * edge * sqrt(2.0)
		var part := PackedVector2Array([center + corner * Vector2(1.0,0.53),center + corner,center + corner * Vector2(0.53,1.0)])
		draw_polyline(part,Color(CYBER,a * 0.19),4.8,true)
		draw_polyline(part,Color(CYBER.lightened(0.25),a * 0.91),1.45,true)
	for i in range(8):
		var theta := float(i) * 2.39996
		var p := center + Vector2.from_angle(theta) * r * (0.13 + float(i%3)*0.25 + u * 0.12)
		var pixel := Vector2(3.0 + float(i%3)*1.3,1.0 + float(i%2)*2.0)
		draw_rect(Rect2((p - pixel * 0.5).round(),pixel),Color(CYBER,a * (0.75 - 0.13 * float(i%3))))

func _draw_armor(center: Vector2, r: float, u: float) -> void:
	var a := 1.0 - smoothstep(0.20,0.96,u)
	var normal := Vector2(-incoming,0.0)
	var contact := center + normal * r * 0.55
	var shell := PackedVector2Array()
	for i in range(7):
		var angle := float(i) * TAU / 6.0 - PI / 6.0
		shell.append(center + Vector2.from_angle(angle) * r * 0.71)
	draw_colored_polygon(shell,Color(ARMOR,a * 0.12))
	draw_polyline(shell,Color(ARMOR,a * 0.21),5.1,true)
	draw_polyline(shell,Color(ARMOR.lightened(0.47),a * 0.82),1.6,true)
	for i in range(6):
		var dir := normal.rotated((float(i)-2.5) * 0.47)
		var head := contact + dir * r * (0.08 + u * (0.43 + float(i%3)*0.15))
		draw_line(head - dir * r * 0.14,head,Color(ARMOR.lightened(0.54),a),1.35,true)

func _specks(center: Vector2, r: float, u: float, ink: Color, count: int, reach: float) -> void:
	for i in range(count):
		var dir := Vector2.from_angle(float(i) * 2.39996 + 0.51)
		var p := center + dir * r * (0.11 + u * reach * (0.69 + float(i%3)*0.17))
		draw_line(p - dir * r * (0.18 - 0.08*u),p,Color(ink,(1.0 - u)*0.78),1.25,true)
