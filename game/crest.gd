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
var _outline_width := 1.0

## key は不変の識別子。kind はユニットまたは敵。
func _init(key: String, kind: Kind, ink: Color, edge: int) -> void:
	polygons = shape_for(key,kind)
	_ink = ink
	if kind == Kind.UNIT and key == "sift":
		_outline_width = 0.7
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
	# 半径に応じて角度と幅を変え、先細りの抜き形だけを描く。
	const SAMPLE_COUNT := 24
	var sweep: Array[Vector2] = []
	for step in range(SAMPLE_COUNT+1):
		sweep.append(_tomoe_point(float(step)/SAMPLE_COUNT,1.0))
	for step in range(SAMPLE_COUNT-1,0,-1):
		sweep.append(_tomoe_point(float(step)/SAMPLE_COUNT,-1.0))
	# 15度の向きで外接範囲の縦横を揃え、個々の図形は変形しない。
	return _radial_copies(sweep,3,PI/12)

static func _tomoe_point(progress: float, side: float) -> Vector2:
	var radius := 0.14+0.83*progress
	var angle := -1.67+1.56*pow(1.0-progress,1.25)
	var taper := 0.29*pow(sin(PI*progress),1.17)*(1.20-0.40*progress)
	return Vector2.from_angle(angle+side*taper)*radius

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
	for polygon: PackedVector2Array in polygons:
		var path := PackedVector2Array()
		for point in polygon:
			path.append(center+point*radius)
		draw_colored_polygon(path,_ink)
		path.append(path[0])
		draw_polyline(path,_ink,_outline_width,true)
