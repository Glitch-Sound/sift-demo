extends Control
## 歩行経路に沿って進み、消えていく信号を地図に重ねる。

const DURATION := 1.75
const WEAK_DURATION := 0.92
const WEAK_HINT_POINTS := 6
const WEAK_COLOR := Color("#ff8a8f")
const WEAK_GLOW := Color("#f44e5c")
const FALLBACK_HINT_POINTS := 10
const COLOR := Color("#65b9ec")
const CORE := Color("#baf5fe")
var route: Array[Vector2i] = []
var age := 0.0
var weak := false
var project_point: Callable

## 表示枠の外に初めて出るマスを含め、受信演出に使う経路を返す。
## 経路全体が枠内なら、近くの短い手がかりだけにする。
func path_for_view(path: Array[Vector2i], view_size: Vector2) -> Array[Vector2i]:
	var frame := Rect2(Vector2.ZERO,view_size)
	if not project_point.is_valid() or path.is_empty() or not frame.has_point(project_point.call(path.front())):
		return path.slice(0,FALLBACK_HINT_POINTS)
	for i in range(1,path.size()):
		if not frame.has_point(project_point.call(path[i])):
			return path.slice(0,i+1)
	return path.slice(0,FALLBACK_HINT_POINTS)

func _draw() -> void:
	if route.size() < 2 or not project_point.is_valid():
		return
	var incoming := arrival_points()
	if weak:
		_draw_weak(incoming)
		return
	var steps := incoming.size()-1
	var t := clampf(age/DURATION,0.0,1.0)
	var head := _travelled_segments(t,steps)
	var fade := smoothstep(0.0,0.055,t)*(1.0-smoothstep(0.59,1.0,t))
	for i in mini(steps,ceili(head)):
		var a: Vector2 = project_point.call(incoming[i])
		var b: Vector2 = project_point.call(incoming[i+1])
		for part in 8:
			var from := float(part)/8.0
			var to := minf(float(part+1)/8.0,head-float(i))
			if to <= from:
				break
			var lag := head-(float(i)+(from+to)*0.5)
			var crest := exp(-lag*0.94)
			var echo := exp(-absf(lag-1.36)*5.0)*0.38
			var level := (0.21+0.68*crest+echo)*fade
			var start := a.lerp(b,from)
			var finish := a.lerp(b,to)
			draw_line(start,finish,Color(COLOR,0.22*level),8.0,true)
			draw_line(start,finish,Color(COLOR,0.59*level),3.8,true)
			draw_line(start,finish,Color(CORE,level),1.35,true)
		if float(i+1) <= head:
			var glow := 0.2+0.8*exp(-(head-float(i+1)))
			draw_circle(b,3.1,Color(COLOR,fade*glow*0.28),true,-1.0,true)
			draw_circle(b,1.3,Color(CORE,fade*glow),true,-1.0,true)

	if t >= 0.63:
		var received := clampf((t-0.63)/0.37,0.0,1.0)
		var center: Vector2 = project_point.call(route.front())
		var strength := sin(received*PI)*(1.0-received)
		draw_arc(center,lerpf(5.0,12.0,received),0.0,TAU,32,Color(COLOR,0.7*strength),2.5,true)
		draw_arc(center,lerpf(5.0,12.0,received),0.0,TAU,32,Color(CORE,strength),1.0,true)

## 短い赤の断続光で本信号と見分ける。光輪は出さない。
func _draw_weak(incoming: Array[Vector2i]) -> void:
	var steps := incoming.size()-1
	var t := clampf(age/WEAK_DURATION,0.0,1.0)
	var head := _travelled_segments(t,steps)
	var fade := smoothstep(0.0,0.09,t)*(1.0-smoothstep(0.58,1.0,t))
	for i in mini(steps,ceili(head)):
		var a: Vector2 = project_point.call(incoming[i])
		var b: Vector2 = project_point.call(incoming[i+1])
		for part in 6:
			var from := float(part)/6.0
			var to := minf(float(part+1)/6.0,head-float(i))
			if to <= from:
				break
			var lag := head-float(i)-(from+to)*0.5
			var interference := 0.44 if (i*3+part+floori(t*15.0)) % 7 == 0 else 1.0
			var level := (0.19+0.43*exp(-lag*1.35))*fade*interference
			draw_line(a.lerp(b,from),a.lerp(b,to),Color(WEAK_GLOW,0.64*level),4.0,true)
			draw_line(a.lerp(b,from),a.lerp(b,to),Color(WEAK_COLOR,level),1.40,true)

func _travelled_segments(progress: float, steps: int) -> float:
	return ease(clampf(progress/0.63,0.0,1.0),0.9)*float(steps)

## 描画の順番を、経路の手前側からではなく受信点に向かう向きで返す。
func arrival_points() -> Array[Vector2i]:
	var received_route := route.duplicate()
	received_route.reverse()
	return received_route
