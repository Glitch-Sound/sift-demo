extends Control
## 命中した枠に、属性または装甲による反応を短く描く。

const DURATION := 0.50
# 紋の枠内で広がりを強めつつ、隣のユニットの表示には重ねない。
const RADIUS_RATIO := 0.47
const CUT := Color("#73dfff")
const IMPACT := Color("#f2ab72")
const PIERCE := Color("#ffe291")
const CYBER := Color("#b487ff")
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
	var r := minf(size.x,size.y) * RADIUS_RATIO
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
	var a := 1.0 - smoothstep(0.20,0.65,u)
	var lead := clampf(u * 8.9 + 0.08,0.0,1.0)
	var points := PackedVector2Array()
	for i in range(20):
		points.append(_cut_path(center,r,float(i) * lead / 19.0))
	if a > 0.0:
		var ribbon := points.duplicate()
		for i in range(points.size()-2,0,-1):
			var p := float(i) / 19.0
			ribbon.append(points[i] + Vector2(-0.88,-0.47) * r * sin(PI*p) * (0.12 + 0.20*u))
		draw_colored_polygon(ribbon,Color(CUT,a * 0.42))
	draw_polyline(points,Color(CUT,a * 0.15),r*0.43,true)
	draw_polyline(points,Color(CUT,a * 0.45),r*0.22,true)
	for i in range(1,points.size()):
		var p := float(i) * lead / 19.0
		var taper := lerpf(1.0,maxf(2.8,r*0.12),sin(PI*p))
		draw_line(points[i-1],points[i],Color(CUT.lightened(0.73),a * (0.73 + 0.26*sin(PI*p))),taper,true)
	if lead < 1.0:
		draw_circle(_cut_path(center,r,lead),1.65,Color(Color.WHITE,a * 0.88),true,-1.0,true)
	for i in range(22):
		var along := float(i) / 21.0
		var age := (u - along * 0.16) / (0.30 + float(i%3)*0.035)
		if age <= 0.0 or age >= 1.0 or along > lead:
			continue
		var path := clampf(along + age*0.18,0.0,1.0)
		var side := -1.0 if i%2 == 0 else 1.0
		var point := _cut_path(center,r,path) + Vector2(0.88,0.47) * side * r * (0.045 + age*(0.16+float(i%4)*0.065))
		var ink := 1.0 - smoothstep(0.16,1.0,age)
		_spark(point,Vector2(-0.48,0.88),r*(0.09+float(i%3)*0.048),CUT,ink,1.2+float(i%3)*0.38)

func _draw_impact(center: Vector2, r: float, u: float) -> void:
	var core := 1.0 - smoothstep(0.02,0.32,u)
	draw_circle(center,r*(0.12+0.32*u),Color(IMPACT.lightened(0.68),core*0.69),true,-1.0,true)
	for i in range(2):
		var wave := (u - float(i)*0.13)/(1.0-float(i)*0.13)
		if wave < 0.0:
			continue
		var radius := r*lerpf(0.14,0.97-float(i)*0.09,1.0-pow(1.0-wave,1.9))
		var ink := pow(1.0-wave,1.15)*(1.0-float(i)*0.35)
		draw_arc(center,radius,0.0,TAU,48,Color(IMPACT,ink*0.19),r*0.40,true)
		draw_arc(center,radius,0.0,TAU,48,Color(IMPACT,ink*0.63),r*0.18,true)
		draw_arc(center,radius,0.0,TAU,48,Color(IMPACT.lightened(0.53),ink),maxf(1.5,r*0.065),true)
	_specks(center,r,u,IMPACT,24,0.95)

func _draw_pierce(center: Vector2, r: float, u: float) -> void:
	for i in range(3):
		var step := clampf((u - float(i) * 0.055) * 3.8,0.0,1.0)
		var a := 1.0 - step
		var v := Vector2(incoming,-0.22)
		var head := center + Vector2(0.0,(float(i)-1.0)*r*0.19) + v * r * lerpf(-0.98,1.03,step)
		var tail := head - v * r * (0.25 + 0.48 * a)
		draw_line(tail,head,Color(PIERCE,a * 0.22),r * 0.45,true)
		draw_line(tail,head,Color(PIERCE,a * 0.58),r * 0.24,true)
		draw_line(tail,head,Color(PIERCE.lightened(0.72),a),maxf(2.0,r * 0.10),true)
	var contact := center + Vector2(incoming,-0.22) * r * 0.15
	var burst := (u - 0.12) / 0.52
	if burst >= 0.0 and burst < 1.0:
		var travel := 1.0 - pow(1.0-burst,2.7)
		var ink := 1.0 - smoothstep(0.06,1.0,burst)
		draw_circle(contact,r*(0.19+burst*0.18),Color(PIERCE,ink * 0.32),true,-1.0,true)
		var axis := Vector2(incoming,-0.22).normalized()
		for i in range(4):
			var ray := axis.rotated(float(i)*PI/2.0)
			var span := r*(0.58 if i%2 == 0 else 0.26)
			var w := r*0.07
			var star := PackedVector2Array([contact-ray.orthogonal()*w,contact+ray*span,contact+ray.orthogonal()*w])
			draw_colored_polygon(star,Color(PIERCE.lightened(0.77),ink*0.9))
		for i in range(24):
			var dir := Vector2(incoming,0.0).rotated(float(i)*2.39996)
			var point := contact + dir * r * (0.035 + travel*(0.25 + float(i%5)*0.095))
			_spark(point,dir,r*(0.08+float(i%4)*0.055),PIERCE,ink,1.25+float(i%3)*0.4)

func _draw_cyber(center: Vector2, r: float, u: float) -> void:
	var a := 1.0 - u
	var edge := r * lerpf(0.29,0.87,smoothstep(0.0,1.0,u))
	for i in range(4):
		var corner := Vector2.from_angle(float(i) * PI/2.0+PI/4.0) * edge * sqrt(2.0)
		var part := PackedVector2Array([center + corner * Vector2(1.0,0.53),center + corner,center + corner * Vector2(0.53,1.0)])
		draw_polyline(part,Color(CYBER,a * 0.20),r*0.39,true)
		draw_polyline(part,Color(CYBER,a * 0.55),r*0.20,true)
		draw_polyline(part,Color(CYBER.lightened(0.64),a * 0.96),maxf(1.6,r*0.075),true)
	for i in range(3):
		var scan := (u-float(i)*0.115)/0.65
		if scan <= 0.0 or scan >= 1.0:
			continue
		var reach := r * (0.66-float(i)*0.095)
		var line := center + Vector2(0.0,r*lerpf(-0.68,0.78,scan))
		var power := sin(PI*scan)*(0.58-float(i)*0.13)
		draw_rect(Rect2(line-Vector2(reach,r*0.12),Vector2(reach*2.0,r*0.24)),Color(CYBER,power*0.37))
		draw_line(line-Vector2(reach,0.0),line+Vector2(reach,0.0),Color(CYBER.lightened(0.57),power),maxf(1.1,r*0.056),true)
	for i in range(48):
		var group := floori(float(i) / 12.0)
		var age := (u - float(group)*0.17 - float(i%12)*0.009) / 0.48
		if age <= 0.0 or age >= 1.0:
			continue
		var theta := float(i) * 2.39996
		var p := center + Vector2.from_angle(theta) * r * (0.14 + float(group)*0.16 + float(i%3)*0.046)
		var pixel := Vector2(2.0 + float(i%4)*1.75,1.5 + float(i%3)*1.55)
		var ink := smoothstep(0.0,0.27,age) * (1.0 - smoothstep(0.38,1.0,age))
		draw_rect(Rect2((p - pixel*0.5 - Vector2.ONE).round(),pixel + Vector2.ONE*2.0),Color(CYBER,ink*0.34))
		draw_rect(Rect2((p - pixel*0.5).round(),pixel),Color(CYBER.lightened(0.25),ink*0.91))

func _draw_armor(center: Vector2, r: float, u: float) -> void:
	var a := 1.0 - smoothstep(0.20,0.96,u)
	var normal := Vector2(-incoming,0.0)
	var contact := center + normal * r * 0.55
	var shell := PackedVector2Array()
	for i in range(7):
		var angle := float(i) * TAU / 6.0 - PI / 6.0
		shell.append(center + Vector2.from_angle(angle) * r * 0.71)
	draw_colored_polygon(shell,Color(ARMOR,a * 0.12))
	draw_polyline(shell,Color(ARMOR,a * 0.09),9.0,true)
	draw_polyline(shell,Color(ARMOR,a * 0.26),5.1,true)
	draw_polyline(shell,Color(ARMOR.lightened(0.47),a * 0.88),2.0,true)
	for i in range(8):
		var dir := normal.rotated((float(i)-3.5) * 0.37)
		var head := contact + dir * r * (0.08 + u * (0.43 + float(i%3)*0.15))
		draw_line(head - dir * r * 0.14,head,Color(ARMOR.lightened(0.54),a),1.35,true)

func _specks(center: Vector2, r: float, u: float, ink: Color, count: int, reach: float) -> void:
	for i in range(count):
		var dir := Vector2.from_angle(float(i) * 2.39996 + 0.51)
		var p := center + dir * r * (0.10 + smoothstep(0.0,1.0,u) * reach * (0.67 + float(i%4)*0.09))
		var length := r * lerpf(0.12 + float(i%4)*0.035,0.06,u)
		var glow := (1.0 - u) * (0.56 + float(i%3)*0.15)
		_spark(p,dir,length,ink,glow,1.15 + float(i%2)*0.4)

func _spark(point: Vector2, direction: Vector2, length: float, ink: Color, alpha: float, width: float) -> void:
	var tail := point - direction * length
	draw_line(tail,point,Color(ink,alpha * 0.24),width + 2.5,true)
	draw_line(tail,point,Color(ink.lightened(0.34),alpha),width,true)
