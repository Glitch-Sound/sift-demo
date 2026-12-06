extends Control
## ユニットと敵種を識別する SIFT の紋を描く。紋は表示にだけ使う。

enum Kind { UNIT, ENEMY }

const ENEMY_OUTLINES := {
	"scout":[4,0.0,0.76,0.88],
	"runner":[4,PI/4,1.28,0.70],
	"drone":[6,0.0,0.92,0.73],
	"guard":[8,PI/8,0.83,0.83],
	"patrol":[5,PI/2,0.95,0.88],
	"ai":[3,-PI/2,0.92,0.95],
	"inheritance":[10,PI/10,0.92,0.92],
	"sentinel":[5,-PI/2,0.86,0.94],
	"warden":[6,PI/6,0.82,0.97],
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

static func _enemy_outline(key: String) -> PackedVector2Array:
	var bytes := key.sha256_buffer()
	var outline: Array = ENEMY_OUTLINES.get(key,[int(bytes[0]%5)+5,float(bytes[1]%80)*0.01,0.80,0.90])
	var points := PackedVector2Array()
	for index in int(outline[0]):
		var angle := float(outline[1]) + TAU*index/int(outline[0])
		var radius := 0.68 if key == "inheritance" and index%2 == 1 else 1.0
		points.append(Vector2(cos(angle)*float(outline[2]),sin(angle)*float(outline[3]))*radius)
	if key == "inheritance":
		return points
	var shell := PackedVector2Array()
	var slot := int(bytes[0]) % points.size()
	for index in points.size():
		var point := points[index]
		shell.append(point)
		if index == slot:
			var next := points[(index+1) % points.size()]
			var left := point.lerp(next,0.25)
			var right := point.lerp(next,0.75)
			shell.append_array(PackedVector2Array([left,left*0.58,right*0.58,right]))
	return shell

static func _glitch_mark() -> Array:
	# 巴の太い部分は塗らず、回転する細い抜き形だけを描く。
	var sweep := [
		Vector2(-0.13,-0.97),Vector2(0.09,-0.935),Vector2(0.28,-0.825),
		Vector2(0.43,-0.67),Vector2(0.55,-0.46),Vector2(0.59,-0.24),
		Vector2(0.59,-0.113),Vector2(0.46,-0.152),Vector2(0.32,-0.133),
		Vector2(0.19,-0.064),Vector2(0.093,0.065),Vector2(0.036,-0.018),
		Vector2(0.012,-0.058),Vector2(0.14,-0.109),Vector2(0.252,-0.183),
		Vector2(0.338,-0.29),Vector2(0.386,-0.414),Vector2(0.399,-0.537),
		Vector2(0.379,-0.657),Vector2(0.3,-0.747),Vector2(0.205,-0.844),
		Vector2(0.069,-0.915),
	]
	return [_rotate(sweep,0.0),_rotate(sweep,TAU/3.0),_rotate(sweep,TAU*2.0/3.0)]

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
		draw_polyline(path,_ink,_outline_width,true)
