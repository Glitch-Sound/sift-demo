extends Control
## ユニットと敵種を識別する SIFT の紋を描く。紋は表示にだけ使う。

enum Kind { UNIT, ENEMY }

enum EnemyForm { OUTWARD, INWARD, POINTED }

# 同じ部品と回転数の組を使わず、敵種ごとに異なる紋にする。
const ENEMY_RECIPES := {
	"scout":Vector2i(2,EnemyForm.OUTWARD),
	"runner":Vector2i(2,EnemyForm.INWARD),
	"drone":Vector2i(3,EnemyForm.OUTWARD),
	"guard":Vector2i(4,EnemyForm.POINTED),
	"patrol":Vector2i(3,EnemyForm.POINTED),
	"ai":Vector2i(4,EnemyForm.OUTWARD),
	"inheritance":Vector2i(5,EnemyForm.POINTED),
	"sentinel":Vector2i(4,EnemyForm.INWARD),
	"warden":Vector2i(2,EnemyForm.POINTED),
	"field_strong_08":Vector2i(5,EnemyForm.OUTWARD),
	"field_strong_09":Vector2i(5,EnemyForm.POINTED),
	"field_strong_13":Vector2i(5,EnemyForm.INWARD),
	"field_extreme_02":Vector2i(6,EnemyForm.INWARD),
	"field_weak_17":Vector2i(6,EnemyForm.POINTED),
}
const UNIT_COLORS := {
	"sift":Color("#b35f73"),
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

# 巴の尾が境界を横切る半径を使い、抜き模様を背景へつなぐ。
const TOMOE_FIELD_RADIUS := 0.78
const TOMOE_MASK_EDGE := 256
static var _tomoe_texture: ImageTexture

var polygons: Array
var _ink: Color
var _knockout: ImageTexture

## key は不変の識別子。kind はユニットまたは敵。
func _init(key: String, kind: Kind, ink: Color, edge: int) -> void:
	polygons = shape_for(key,kind)
	_ink = ink
	if kind == Kind.UNIT and key == "sift":
		if _tomoe_texture == null:
			_tomoe_texture = ImageTexture.create_from_image(_glitch_knockout_image(polygons))
		_knockout = _tomoe_texture
	custom_minimum_size = Vector2(edge,edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## ユニットの識別子から、表示場所や稼働順に依存しない色を返す。
static func unit_color(key: String) -> Color:
	return UNIT_COLORS.get(key,DEFAULT_UNIT_COLOR)

## 同じ識別子と種類から単位正方形内の図形を返す。
static func shape_for(key: String, kind: Kind) -> Array:
	if kind == Kind.ENEMY:
		return _enemy_mark(key)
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

static func _enemy_mark(key: String) -> Array:
	var bytes := ("SIFT/crest/v1/enemy\n%s" % key).sha256_buffer()
	var recipe: Vector2i = ENEMY_RECIPES.get(key,Vector2i(2+bytes[0]%3,bytes[1]%3))
	var folds := recipe.x
	var direction := -PI/2 + (TAU/folds)*float(bytes[2]%4)*0.25
	var width := 0.145 + float(bytes[3]%4)*0.024
	var root := 0.34 + float(bytes[4]%3)*0.04
	var arm: Array[Vector2] = [Vector2(root,-width),Vector2(0.93,0),Vector2(root,width)]
	match recipe.y:
		EnemyForm.INWARD:
			arm = [Vector2(root,0),Vector2(0.88,-width),Vector2(0.88,width)]
		EnemyForm.POINTED:
			arm = [Vector2(root,-width*0.64),Vector2(0.70,-width),Vector2(0.94,0),
				Vector2(0.70,width),Vector2(root,width*0.64)]
	var mark := _radial_copies(arm,folds,direction)
	match key:
		"guard":
			mark.append(_enemy_hub(folds,direction+PI/folds,0.19))
		"ai":
			# 外側の三角の間に菱形を置き、2層が重ならないようにする。
			var diamond := [Vector2(0.135,0),Vector2(0.258,-0.075),
				Vector2(0.39,0),Vector2(0.258,0.075)]
			mark.append_array(_radial_copies(diamond,folds,direction+PI/folds))
		"inheritance":
			mark.append(_enemy_hub(folds,direction,0.22))
	return mark

static func _enemy_hub(folds: int, direction: float, radius: float) -> PackedVector2Array:
	var hub := PackedVector2Array()
	for corner in folds:
		hub.append(Vector2.from_angle(direction+TAU*corner/folds)*radius)
	return hub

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

static func _glitch_knockout_image(lobes: Array) -> Image:
	var contour := PackedVector2Array()
	for step in 120:
		contour.append(Vector2.from_angle(TAU*step/120.0)*TOMOE_FIELD_RADIUS)
	for lobe: PackedVector2Array in lobes:
		# 外縁で切り離された細い破片は残さず、中央の輪郭だけを使う。
		for piece: PackedVector2Array in Geometry2D.clip_polygons(contour,lobe):
			if Geometry2D.is_point_in_polygon(Vector2.ZERO,piece):
				contour = piece
				break
		# 外縁と尾の間にできる細い突起を落とす。
	const TIP_ROUNDING := 0.014
	var path := ""
	for core: PackedVector2Array in Geometry2D.offset_polygon(contour,-TIP_ROUNDING,Geometry2D.JOIN_ROUND):
		var area := 0.0
		for index in core.size():
			area += core[index].cross(core[(index+1)%core.size()])
		if absf(area) < 0.003:
			continue
		for rounded: PackedVector2Array in Geometry2D.offset_polygon(core,TIP_ROUNDING,Geometry2D.JOIN_ROUND):
			path += " M %f %f" % [rounded[0].x,rounded[0].y]
			for index in range(1,rounded.size()):
				path += " L %f %f" % [rounded[index].x,rounded[index].y]
			path += " Z"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="-1 -1 2 2"><path fill="#fff" fill-rule="evenodd" d="%s"/></svg>' % [TOMOE_MASK_EDGE,TOMOE_MASK_EDGE,path]
	var mask := Image.new()
	mask.load_svg_from_string(svg)
	return mask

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
	if _knockout != null:
		draw_texture_rect(_knockout,Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2.0),false,_ink)
		return
	for polygon: PackedVector2Array in polygons:
		var path := PackedVector2Array()
		for point in polygon:
			path.append(center+point*radius)
		draw_colored_polygon(path,_ink)
		path.append(path[0])
		draw_polyline(path,_ink,1.0,true)
