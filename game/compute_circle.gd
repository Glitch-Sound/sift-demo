extends Control
## 演算資源の比率と目標を、右の読み取り欄に高さを合わせた全円で描く。

const FILL := Color("#ef6d73")
const EMPTY := Color("#26343e")
const GOAL := Color("#ffc782")
const START := -PI*0.5
const SEGMENTS := 144
const STROKE := 4.5

var _readings: Control
var _progress: float
var _target: float

## 直径を合わせる読み取り欄と、演算資源の保有量、上限および取込目標を受け取る。
func _init(readings: Control, held: int, maximum: int, goal: int) -> void:
	_readings = readings
	_progress = clampf(float(held)/maximum,0.0,1.0)
	_target = clampf(float(goal)/maximum,0.0,1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	_readings.minimum_size_changed.connect(_fit_to_readings)
	_fit_to_readings()

func _fit_to_readings() -> void:
	custom_minimum_size = Vector2.ONE*ceilf(_readings.get_combined_minimum_size().y)

func _draw() -> void:
	var radius := (minf(size.x,size.y)-STROKE)*0.5-0.5
	if radius <= 0.0:
		return
	var center := size*0.5
	draw_arc(center,radius,START,START+TAU,SEGMENTS+1,EMPTY,STROKE,true)
	if _progress > 0.0:
		draw_arc(center,radius,START,START+TAU*_progress,maxi(2,ceili(SEGMENTS*_progress)+1),FILL,STROKE,true)
	var direction := Vector2.from_angle(START+TAU*_target)
	draw_line(center+direction*(radius-STROKE*1.45),center+direction*(radius+STROKE*0.5),GOAL,2.0,true)
