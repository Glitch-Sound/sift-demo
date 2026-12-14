extends Control
## 演算資源の回収目標への進捗を、表示枠に収まる全円で描く。

const FILL := Color("#ef6d73")
const EMPTY := Color("#26343e")
const GOAL_TICK := Color("#bfccd3")
const TICK_EDGE := Color("#151f26")
const START := -PI*0.5
const SEGMENTS := 144
const STROKE := 4.5

var _progress: float

## 取込目標は半周、目標の2倍で円を満たす。
func _init(held: int, goal: int) -> void:
	_progress = clampf(float(held)/(2.0*goal),0.0,1.0) if goal > 0 else 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var radius := (minf(size.x,size.y)-STROKE)*0.5-0.5
	if radius <= 0.0:
		return
	var center := size*0.5
	draw_arc(center,radius,START,START+TAU,SEGMENTS+1,EMPTY,STROKE,true)
	if _progress > 0.0:
		draw_arc(center,radius,START,START+TAU*_progress,maxi(2,ceili(SEGMENTS*_progress)+1),FILL,STROKE,true)
	var tick := goal_tick(radius)
	draw_line(tick[0],tick[1],TICK_EDGE,3.0,true)
	draw_line(tick[0],tick[1],GOAL_TICK,1.2,true)

## 半周の位置に、色の付いた進捗をまたぐ細い目盛りを固定する。
func goal_tick(radius: float) -> PackedVector2Array:
	var center := size*0.5
	# 開始位置は真上なので、半周は真下。枠内に収まる長さだけ引く。
	return PackedVector2Array([
		center+Vector2.DOWN*maxf(0.0,radius-STROKE*0.90),
		center+Vector2.DOWN*(radius+STROKE*0.42),
	])
