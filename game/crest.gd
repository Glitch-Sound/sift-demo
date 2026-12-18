extends Control
## 線と面で識別記号を描く。基本形と戦闘中の補助形を別の層に置く。

enum Kind { UNIT, ENEMY }

const BattleGlyph := preload("res://game/battle_glyph.gd")
const TRAIT_INK := Color("#88a8bb")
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

# 頂点を24単位のグリッドに置く。多角形は空白で座標を、縦線で面を分ける。
const UNIT_FORMS := {
	"sift":"3,3 16,3 16,6 6,6 6,16 3,16|21,21 8,21 8,18 18,18 18,8 21,8|9,8 13,8 13,12 9,12",
	"bulwark":"2,4 8,4 8,7 5,7 5,17 8,17 8,20 2,20|22,4 16,4 16,7 19,7 19,17 16,17 16,20 22,20|10,7 14,7 14,17 10,17",
	"relay":"2,4 7,4 13,12 7,20 2,20 8,12|11,4 16,4 22,12 16,20 11,20 17,12",
	"patch":"10,2 14,2 14,10 21,10 21,14 14,14 14,22 10,22|3,10 8,10 8,14 3,14",
	"pulse":"3,12 8,12 11,4 15,16 18,11 22,11 22,15 20,15 15,21 11,12 10,16 3,16",
	"prism":"11,2 21,10 17,10 11,6 5,12 11,18 15,14 19,14 11,22 1,12|18,4 22,4 22,8 18,8",
	"echo":"20,3 20,7 7,7 7,17 20,17 20,21 3,21 3,3|10,10 18,10 18,14 10,14",
	"drift":"2,7 8,7 12,3 20,3 20,7 14,7 9,12 2,12|4,17 10,17 15,12 22,12 22,17 16,17 12,21 4,21",
	"null":"4,4 10,4 10,20 4,20|14,4 20,4 20,20 14,20",
}
const ENEMY_FORMS := {
	"scout":"2,12 8,12 12,16 16,12 22,12 12,22|8,4 16,4 16,7 8,7",
	"runner":"3,17 12,5 21,5 21,9 14,9 8,17|10,20 17,11 21,11 15,20",
	"drone":"3,5 21,5 21,9 3,9|3,15 21,15 21,19 3,19|10,10 14,10 14,14 10,14",
	"guard":"4,3 20,3 20,12 12,21 4,12|10,19 14,19 12,23",
	"patrol":"2,4 18,4 22,8 18,12 2,12 6,8|4,15 16,15 20,19 4,19",
	"ai":"2,8 11,2 11,7 6,11 6,15 2,15|22,16 13,22 13,17 18,13 18,9 22,9|9,9 15,9 15,15 9,15",
	"inheritance":"3,4 12,9 21,4 21,8 12,13 3,8|3,11 12,16 21,11 21,15 12,20 3,15",
	"sentinel":"2,4 7,4 7,16 11,20 7,22 2,17|22,4 17,4 17,16 13,20 17,22 22,17|10,5 14,5 14,14 10,14",
	"warden":"3,3 21,3 21,7 7,7 7,20 3,20|10,10 21,10 21,14 14,14 14,20 10,20",
	"field_weak_10":"3,3 7,3 7,10 12,10 18,4 22,4 22,7 19,7 13,13 7,13 7,21 3,21|12,14 16,13 18,15 16,17|17,18 19,16 22,19 22,21 19,21",
	"field_strong_08":"2,20 7,6 11,11 16,2 21,6 16,10 12,19 8,15 6,22|17,13 21,13 21,21 17,21",
}

# 背骨のシルエットと切片の形・位置を離して選ぶ。実データ内の重複はテストで検出する。
const SPINES := [
	"2,3 6,3 6,14 10,18 10,22 6,22 2,18",
	"2,21 9,2 13,2 6,21",
	"2,4 13,4 13,8 7,8 7,13 10,13 10,17 7,17 7,22 2,22",
	"2,3 7,8 7,16 12,21 7,21 2,16",
	"2,5 6,2 12,6 12,10 6,7 6,17 9,20 4,20 2,18",
	"2,3 10,3 10,7 6,7 6,21 2,21",
	"2,4 7,4 7,9 12,9 12,13 7,13 7,20 2,20",
	"2,5 11,5 11,9 6,9 6,14 11,14 11,18 2,18",
	"2,2 7,2 7,16 12,16 12,21 2,21",
	"2,4 7,8 12,4 12,9 7,13 7,21 2,21",
	"2,4 7,4 12,9 7,14 7,21 2,21 2,13 6,9",
	"2,3 6,3 6,9 11,12 6,15 6,21 2,21",
]
const TERMINALS := [
	"0,0 7,0 7,4 0,4",
	"0,2 3,0 7,2 4,5",
	"0,0 4,0 7,5 3,5",
	"0,0 7,0 7,4 3,4 3,6 0,6",
	"0,0 3,0 3,3 7,3 7,6 0,6",
	"0,0 3,0 3,6 0,6",
	"0,0 7,0 5,5 2,5",
	"0,1 7,1 7,4 4,4 4,6 1,6",
]
const STATUS_FORMS := {
	"burn":"2,5.2 5.1,1 6.2,1.9 4.5,4.6 7.2,3.5 7.7,4.8 4.4,6.3",
	"shock":"18.6,2.1 22.5,2.1 22.5,3.5 19.4,3.5 18,4.7 17.2,3.6|19.7,5.4 22.0,5.4 22.0,6.8 19.7,6.8",
	"virus":"2.1,18.5 4.1,16.5 6.1,18.5 4.1,20.5|5.7,20.5 7.1,19.1 8.5,20.5 7.1,21.9",
	"delay":"17.3,17.3 22.2,17.3 22.2,18.8 17.3,18.8|18.7,20.3 22.2,20.3 22.2,21.8 18.7,21.8",
}
const TRAIT_FORMS := {
	"armor":"8,20.8 16,20.8 17,22.2 7,22.2",
	"firmware":"21,8.6 22.6,10.7 22.6,13.3 21,15.4 20.1,14.5 21.3,12.9 21.3,11.1 20.1,9.5",
}
static var _shapes: Dictionary = {}

var polygons: Array
var accents: Dictionary = {}
var _ink: Color

## key は不変の表示識別子。kind はユニットまたは敵。
func _init(key: String, kind: Kind, ink: Color, edge: int) -> void:
	polygons = shape_for(key,kind)
	_ink = ink
	custom_minimum_size = Vector2(edge,edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

## ユニットの識別子から、表示場所や稼働順に依存しない色を返す。
static func unit_color(key: String) -> Color:
	return UNIT_COLORS.get(key,DEFAULT_UNIT_COLOR)

## 同じ識別子と種類から、中央を原点とする基本図形の複製を返す。
static func shape_for(key: String, kind: Kind) -> Array:
	var id := "%s:%s" % [kind,key]
	if not _shapes.has(id):
		var forms := UNIT_FORMS if kind == Kind.UNIT else ENEMY_FORMS
		_shapes[id] = _read_grid(forms[key]) if forms.has(key) else _generated_form(id)
	return _shapes[id].duplicate()

## 敵の実際の特性と現在の状態を、基本形とは別の層に反映する。
func apply_enemy_state(armored: bool, actions: int, firmware: bool, statuses: Dictionary, alive: bool) -> void:
	accents = {}
	if armored:
		_add_accent("armor",TRAIT_FORMS.armor,TRAIT_INK)
	if actions > 1:
		var bars := "8,2.1 11,2.1 11,3.5 8,3.5|13,2.1 16,2.1 16,3.5 13,3.5"
		if actions > 2:
			bars = "7,2.1 9,2.1 9,3.5 7,3.5|11,2.1 13,2.1 13,3.5 11,3.5|15,2.1 17,2.1 17,3.5 15,3.5"
		_add_accent("actions",bars,TRAIT_INK)
	if firmware:
		_add_accent("firmware",TRAIT_FORMS.firmware,TRAIT_INK)
	if alive:
		for key: String in STATUS_FORMS:
			var layers: Array = statuses.get(key,[])
			if layers.any(func(layer: Dictionary) -> bool: return int(layer.get("turns",0)) > 0):
				_add_accent(key,STATUS_FORMS[key],BattleGlyph.INK[key])
	queue_redraw()

func _add_accent(key: String, recipe: String, ink: Color) -> void:
	accents[key] = {"polygons":_read_grid(recipe),"ink":ink}

static func _read_grid(recipe: String, offset := Vector2.ZERO) -> Array:
	var result := []
	for part: String in recipe.split("|",false):
		var polygon := PackedVector2Array()
		for point: String in part.split(" ",false):
			var xy := point.split(",")
			polygon.append((Vector2(xy[0].to_float(),xy[1].to_float()) + offset - Vector2(12,12))/12.0)
		result.append(polygon)
	return result

static func _generated_form(key: String) -> Array:
	var token := ("SIFT/unit-id/v3\n"+key).sha256_buffer()
	var shape := _read_grid(SPINES[token[0]%SPINES.size()])
	shape.append_array(_read_grid(TERMINALS[token[1]%TERMINALS.size()],Vector2(14,2+int(token[2]%3)*2)))
	shape.append_array(_read_grid(TERMINALS[token[3]%TERMINALS.size()],Vector2(14,13+int(token[4]%3)*2)))
	if token[5]%2 == 0:
		for index in shape.size():
			var mirrored := PackedVector2Array()
			for point: Vector2 in shape[index]:
				mirrored.append(Vector2(-point.x,point.y))
			shape[index] = mirrored
	return shape

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(center.x,center.y) - 1.5
	if radius <= 0.0:
		return
	_draw_shapes(polygons,_ink,center,radius if accents.is_empty() else radius*0.75)
	var depth := clampf(radius*0.027,0.24,0.72)
	for accent: Dictionary in accents.values():
		# 輪郭にかからない補助形に、重なった場合だけ見える程度の浅い影を添える。
		_draw_shapes(accent.polygons,Color(0.02,0.03,0.05,0.23),
			center+Vector2(0.65,1.0)*depth,radius,0.28)
		var accent_ink: Color = accent.ink.lerp(_ink,0.12)
		_draw_shapes(accent.polygons,accent_ink,center,radius,0.33)

func _draw_shapes(shapes: Array, ink: Color, center: Vector2, radius: float, edge := 0.65) -> void:
	for polygon: PackedVector2Array in shapes:
		var path := PackedVector2Array()
		for point: Vector2 in polygon:
			path.append(center+point*radius)
		draw_colored_polygon(path,ink)
		path.append(path[0])
		draw_polyline(path,ink,edge,true)
