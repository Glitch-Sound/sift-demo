extends Control
## 演算資源の回収目標への進捗を、表示枠に収まる全円で描く。

const FILL := Color("#ef6d73")
const EMPTY := Color("#26343e")
const START := -PI*0.5
const SEGMENTS := 144
const STROKE := 4.5

var _progress: float

## 演算資源の保有量と取込目標を受け取り、目標超過分は円を満たしたままにする。
func _init(held: int, goal: int) -> void:
	_progress = clampf(float(held)/goal,0.0,1.0) if goal > 0 else 0.0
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
