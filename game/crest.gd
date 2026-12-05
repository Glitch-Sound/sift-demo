extends Control
## ユニットと敵種を識別する SIFT の紋を描く。紋は表示にだけ使う。

enum Kind { UNIT, ENEMY }

const NAMESPACE := {Kind.UNIT:"unit",Kind.ENEMY:"enemy"}
const UNIT_COLORS := {
	"sift":Color("#76b9b5"),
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

## key は不変の識別子。kind はユニットまたは敵。
func _init(key: String, kind: Kind, ink: Color, edge: int) -> void:
	polygons = shape_for(key,kind)
	_ink = ink
	custom_minimum_size = Vector2(edge,edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## ユニットの識別子から、表示場所や稼働順に依存しない色を返す。
static func unit_color(key: String) -> Color:
	return UNIT_COLORS.get(key,DEFAULT_UNIT_COLOR)

## 同じ識別子と種類から単位正方形内の図形を返す。
static func shape_for(key: String, kind: Kind) -> Array:
	var bytes := ("SIFT/crest/v1/%s\n%s" % [NAMESPACE[kind],key]).sha256_buffer()
	var folds: int = [2,3,4,3,2][bytes[0]%5]
	var orientation := -PI/2 + (TAU/folds) * float(bytes[1]%4) * 0.25
	var width := 0.17 + float(bytes[2]%3)*0.04
	var root := 0.32 + float(bytes[3]%3)*0.025
	var arm := [
		Vector2(root,-width*0.58),Vector2(0.48,-width),Vector2(0.82,-width),
		Vector2(0.66,0),Vector2(0.82,width),Vector2(0.48,width),Vector2(root,width*0.58),
	]
	var shape: Array = []
	for branch in folds:
		shape.append(_rotate(arm,orientation+TAU*branch/folds))
	var hub := [Vector2(-0.15,-0.15),Vector2(0.15,-0.15),Vector2(0.15,0.15),Vector2(-0.15,0.15)]
	shape.append(_rotate(hub,orientation+PI/4))
	return shape

static func _rotate(points: Array, angle: float) -> PackedVector2Array:
	var transformed := PackedVector2Array()
	for point: Vector2 in points:
		transformed.append(point.rotated(angle))
	return transformed

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(center.x,center.y) - 1.5
	for polygon: PackedVector2Array in polygons:
		var path := PackedVector2Array()
		for point in polygon:
			path.append(center+point*radius)
		draw_colored_polygon(path,_ink)
		path.append(path[0])
		draw_polyline(path,_ink,1.0,true)
