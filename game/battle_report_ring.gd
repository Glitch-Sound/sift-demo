extends Control
## 内円を指標で分け、外円をその指標に対するユニットの貢献で分ける。

const METRICS := {
	"damage":["与ダメージ",Color("#528a96")],
	"taken":["被ダメージ",Color("#a66c6c")],
	"healing":["回復",Color("#779d68")],
}
const MEMBER_COLORS := [Color("#8be3de"),Color("#ffc782"),Color("#c0b6f4")]
const METRIC_RADIUS := 0.74
const MEMBER_RADIUS := 0.88
const STROKE := 5.5
const SECTOR_GAP := 0.0025

var totals: Dictionary[String,int] = {}
var _member_colors: Dictionary[String,Color] = {}
var _rings: Dictionary[String,Array] = {}

## metrics は戦闘に参加したユニットIDとその実績を出撃順に並べた辞書。
func _init(metrics: Dictionary) -> void:
	custom_minimum_size = Vector2(148,148)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for member in metrics:
		_member_colors[member] = MEMBER_COLORS[_member_colors.size() % MEMBER_COLORS.size()]
	for field in METRICS:
		var total := 0
		for actor in metrics.values():
			total += int(actor[field])
		totals[field] = total
		var span := metric_span(field)
		var segments: Array[Dictionary] = []
		var cumulative := 0
		for member in metrics:
			var amount := int(metrics[member][field])
			if amount == 0:
				continue
			var start := lerpf(span.x,span.y,float(cumulative)/total)
			cumulative += amount
			var end := lerpf(span.x,span.y,float(cumulative)/total)
			segments.append({"member":member,"start":start,"end":end})
		_rings[field] = segments
	resized.connect(queue_redraw)

## 戦闘に参加したユニットIDの、全指標で共通の色を返す。
func member_color(member: String) -> Color:
	return _member_colors[member]

## 指標の内円の区画を、全円を1とする始点と終点で返す。
func metric_span(field: String) -> Vector2:
	var index := METRICS.keys().find(field)
	return Vector2(float(index)/METRICS.size(),float(index+1)/METRICS.size())

## 内円の区画と表の見出しで共用する指標色を返す。
func metric_color(field: String) -> Color:
	return METRICS[field][1]

## 外円で指標の区画を分けるユニットと、それぞれの円周上の区間を返す。
func sectors(field: String) -> Array:
	return _rings[field]

func _draw() -> void:
	var center := size*0.5
	var edge := minf(center.x,center.y)
	for field in METRICS:
		var span := metric_span(field)
		_draw_sector(center,edge*METRIC_RADIUS,span.x,span.y,metric_color(field))
		for sector in sectors(field):
			_draw_sector(center,edge*MEMBER_RADIUS,sector.start,sector.end,member_color(sector.member))

func _draw_sector(center: Vector2, radius: float, start: float, end: float, color: Color) -> void:
	var span := end-start
	var gap := minf(SECTOR_GAP,span*0.2)
	var from := TAU*(start+gap)-PI*0.5
	var to := TAU*(end-gap)-PI*0.5
	draw_arc(center,radius,from,to,maxi(2,ceili(span*144)),color,STROKE,true)
