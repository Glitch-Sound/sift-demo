extends Control
## ユニットと敵種を識別する SIFT の紋を描く。紋は表示にだけ使う。

enum Kind { UNIT, ENEMY }

const ENEMY_SIDES := {
	"scout":4, "runner":4, "drone":6, "guard":8, "patrol":5,
	"ai":3, "sentinel":5, "warden":6,
}
const UNIT_COLORS := {
	"sift":Color("#c8c8c8"),
	"patch":Color("#cea774"),
	"pulse":Color("#b2a0db"),
	"prism":Color("#d6a671"),
	"bulwark":Color("#8eae79"),
	"relay":Color("#b9829f"),
	"echo":Color("#7a9cc7"),
	"drift":Color("#bcae85"),
	"null":Color("#92949d"),
}
const DEFAULT_UNIT_COLOR := Color("#83a6cc")

var polygons: Array
var _ink: Color
const TOMOE_RIM_WIDTH := 0.12

var rim_radius := 0.0
var _outline_width := 1.0

## key は不変の識別子。kind はユニットまたは敵。
func _init(key: String, kind: Kind, ink: Color, edge: int) -> void:
	polygons = shape_for(key,kind)
	_ink = ink
	if kind == Kind.UNIT and key == "sift":
		_outline_width = 0.65
		rim_radius = 0.94
	custom_minimum_size = Vector2(edge,edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## ユニットの識別子から、表示場所や稼働順に依存しない色を返す。
static func unit_color(key: String) -> Color:
	return UNIT_COLORS.get(key,DEFAULT_UNIT_COLOR)

## 同じ識別子と種類から単位正方形内の図形を返す。
static func shape_for(key: String, kind: Kind) -> Array:
	if kind == Kind.ENEMY:
		return [_enemy_outline(key)]
	if key == "sift":
		return _glitch_mark()
	var bytes := ("SIFT/crest/v1/unit\n%s" % key).sha256_buffer()
	var folds: int = [2,3,4,3,2][bytes[0]%5]
	var orientation := -PI/2 + (TAU/folds)*float(bytes[1]%4)*0.25
	var width := 0.15 + float(bytes[2]%4)*0.027
	var root := 0.34 + float(bytes[3]%3)*0.045
	var arm := [
		Vector2(root,0),Vector2(0.63,-width),Vector2(0.92,0),Vector2(0.63,width),
	]
	match bytes[4]%3:
		1:
			arm = [
				Vector2(root,-width),Vector2(0.72,-width),Vector2(0.92,0),
				Vector2(0.72,width),Vector2(root,width),Vector2(root+0.12,0),
			]
		2:
			arm = [
				Vector2(root,0),Vector2(0.52,-width),Vector2(0.86,-width*0.64),
				Vector2(0.92,0),Vector2(0.86,width*0.64),Vector2(0.52,width),
			]
	var shape := _radial_copies(arm,folds,orientation)
	if bytes[5]%2 == 0:
		var hub: Array[Vector2] = []
		var corners := maxi(folds,4) if folds != 3 else 3
		for corner in corners:
			hub.append(Vector2.from_angle(orientation+TAU*corner/corners)*0.16)
		shape.append(PackedVector2Array(hub))
	return shape

static func _enemy_outline(key: String) -> PackedVector2Array:
	var bytes := ("SIFT/crest/v1/enemy\n%s" % key).sha256_buffer()
	var sides: int = ENEMY_SIDES.get(key,3+bytes[0]%6)
	var direction := -PI/2 + TAU/sides*float(bytes[1]%4)*0.25
	var points := PackedVector2Array()
	if key == "inheritance":
		for index in 10:
			var radius := 0.68 if index%2 == 1 else 0.92
			points.append(Vector2.from_angle(PI/10+TAU*index/10)*radius)
		return points
	# 各辺に同じ刻みを反復し、外周がつながった敵の紋を作る。
	var cut := 0.18 + float(bytes[2]%4)*0.05
	var depth := 0.70 + float(bytes[3]%4)*0.06
	var corner := Vector2(0.95,0)
	var next := corner.rotated(TAU/sides)
	var left := corner.lerp(next,cut)
	var right := corner.lerp(next,1.0-cut)
	var step := [corner,left,left*depth,right*depth,right]
	for segment: PackedVector2Array in _radial_copies(step,sides,direction):
		points.append_array(segment)
	return points

static func _glitch_mark() -> Array:
	# 丸い頭から外周を回る細い尾まで、1つの閉じた曲線を反復する。
	const STEPS_PER_CURVE := 10
	var curves := [
		[Vector2(0.2690,-0.4966),Vector2(0.3276,-0.4276),Vector2(0.3621,-0.2034),Vector2(0.2069,-0.1103)],
		[Vector2(0.2069,-0.1103),Vector2(0.0138,0.0034),Vector2(-0.2207,-0.1034),Vector2(-0.2828,-0.2724)],
		[Vector2(-0.2828,-0.2724),Vector2(-0.3448,-0.4241),Vector2(-0.2379,-0.6448),Vector2(-0.0828,-0.7207)],
		[Vector2(-0.0828,-0.7207),Vector2(0.1034,-0.8310),Vector2(0.3310,-0.7655),Vector2(0.4862,-0.6586)],
		[Vector2(0.4862,-0.6586),Vector2(0.8345,-0.4207),Vector2(0.8724,-0.0207),Vector2(0.6793,0.3552)],
		[Vector2(0.6793,0.3552),Vector2(0.7621,0.0414),Vector2(0.6000,-0.3379),Vector2(0.3517,-0.4793)],
		[Vector2(0.3517,-0.4793),Vector2(0.1931,-0.5759),Vector2(0.0862,-0.5517),Vector2(0.0034,-0.4138)],
		[Vector2(0.0034,-0.4138),Vector2(0.0828,-0.4966),Vector2(0.1793,-0.5379),Vector2(0.2690,-0.4966)],
	]
	var lobe: Array[Vector2] = []
	for curve: Array in curves:
		var start: Vector2 = curve[0]
		for step in STEPS_PER_CURVE:
			lobe.append(start.bezier_interpolate(curve[1],curve[2],curve[3],float(step)/STEPS_PER_CURVE))
	return _radial_copies(lobe,3,0.0)

static func _radial_copies(points: Array, folds: int, orientation: float) -> Array:
	var copies: Array = []
	for branch in folds:
		copies.append(_rotate(points,orientation+TAU*branch/folds))
	return copies

static func _rotate(points: Array, angle: float) -> PackedVector2Array:
	var transformed := PackedVector2Array()
	for point: Vector2 in points:
		transformed.append(point.rotated(angle))
	return transformed

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(center.x,center.y) - 1.5
	if radius <= 0.0:
		return
	if rim_radius > 0.0:
		draw_arc(center,radius*rim_radius,0.0,TAU,96,_ink,radius*TOMOE_RIM_WIDTH,true)
	for polygon: PackedVector2Array in polygons:
		var path := PackedVector2Array()
		for point in polygon:
			path.append(center+point*radius)
		draw_colored_polygon(path,_ink)
		path.append(path[0])
		draw_polyline(path,_ink,_outline_width,true)
