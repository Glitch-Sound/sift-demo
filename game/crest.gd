extends Control

## 線と面で識別記号を描く。基本形と戦闘中の補助形を別の層に置く。

const Pulse := preload("res://game/circuit_pulse.gd")

enum Kind { UNIT, ENEMY }

const BattleGlyph := preload("res://game/battle_glyph.gd")
const TRAIT_INK := Color("#88a8bb")
const UNIT_COLORS := {
	"sift":Color("#b35f73"),
	"patch":Color("#cea774"),
	"pulse":Color("#b2a0db"),
	"prism":Color("#d6a671"),
	"bulwark":Color("#a4cca3"),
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
# 攻撃属性は辺、付与できる状態異常は角に置く。色がなくても形で区別する。
const ATTRIBUTE_FORMS := {
	"cut":"0.8,9.1 5.0,7.5 5.4,8.8 1.2,10.4",
	"impact":"9,0.1 11.6,0.1 11.6,1.4 9,1.4|12.4,0.1 15,0.1 15,1.4 12.4,1.4",
	"bullet":"1,14.2 5.0,14.2 5.7,14.9 5.0,15.6 1,15.6 2.1,14.9",
	"cyber":"8.4,23.4 10.8,23.4 10.8,22.8 13.2,22.8 13.2,23.4 15.6,23.4 15.6,24 8.4,24",
}
const DEFENSE_KEYS := ["cut","impact","bullet","cyber","burn","shock","virus","delay"]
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
# 大型盤面でだけ、主要AIの仕事に合わせた輪郭を使う。
const AI_PROFILE := {
	"guard":0,"site_24_2":1,"site_38_24":2,"site_25_38":3,"site_12_37":4,"site_2_47":5,
}
const AI_SIGNAL := [Color("#7ea9ed"),Color("#64d5e2"),Color("#78cdb2"),
	Color("#a6a1e9"),Color("#81bcea"),Color("#b69ef1")]
const AI_PLATES := [
	"1,9 5,5 8,5 6,9 6,16 3,18 1,15|23,9 19,5 16,5 18,9 18,16 21,18 23,15|8,19 16,19 18,22 6,22",
	"2,7 7,2 13,2 11,5 7,5 4,8 4,13 2,16|22,8 22,17 17,22 11,22 13,19 17,19 19,17 19,11|6,17 9,18 9,22 5,22 3,20",
	"2,4 8,4 8,8 4,8 4,11 2,11|16,3 22,3 22,10 19,10 19,7 16,7|2,14 5,14 5,18 8,18 8,21 2,21|17,16 22,16 22,21 15,21",
	"2,6 9,2 12,2 10,5 6,7 6,11 2,12|22,12 18,13 18,17 14,19 12,22 15,22 22,18|2,16 5,15 8,19 7,22 3,21|16,2 19,2 22,5 22,8 19,9 16,5",
	"12,1 18,4 18,7 12,4 6,7 6,4|2,9 5,8 5,16 8,19 7,21 2,17|22,9 19,8 19,16 16,19 17,21 22,17|9,20 12,21 15,20 15,22 12,23 9,22",
	"12,1 17,4 15,6 12,4 7,8 4,8|23,12 20,17 18,15 20,12 16,7 16,4|12,23 7,20 9,18 12,20 17,16 20,16|1,12 4,7 6,9 4,12 8,17 8,20",
]
const AI_TRACES := [
	"3,11 7,7 9,7 11,9|21,11 17,7 15,7 13,9|8,20 10,18 14,18 16,20",
	"3,11 7,7 10,7 12,9 16,9|21,13 17,17 14,17 12,15 9,15|7,21 7,17 9,15",
	"3,6 9,6 11,8 15,8 17,6 21,6|3,19 8,19 10,17 14,17 16,19 21,19|21,9 21,12 17,12",
	"4,8 10,4 12,4 14,7|20,16 14,20 12,20 10,17|6,20 4,17 8,13|18,4 20,7 16,11",
	"4,10 8,6 10,6 12,8 14,6 16,6 20,10|4,14 8,18 12,18 16,18 20,14|12,2 12,4|12,20 12,22",
	"12,2 16,6 13,9|22,12 18,16 15,13|12,22 8,18 11,15|2,12 6,8 9,11",
]
const FINAL_INNER_PLATES := "3,4 8,4 10,6 8,8 5,8 3,6|20,3 20,8 18,10 16,8 16,5 18,3|21,20 16,20 14,18 16,16 19,16 21,18|4,21 4,16 6,14 8,16 8,19 6,21"
const FINAL_INNER_TRACES := "3,5 8,5 11,8 11,10|19,3 19,8 16,11 14,11|21,19 16,19 13,16 13,14|5,21 5,16 8,13 10,13|8,2 10,2 12,4 14,4 16,2|22,8 22,10 20,12 20,14 22,16|16,22 14,22 12,20 10,20 8,22|2,16 2,14 4,12 4,10 2,8"
const FINAL_CORE_INK := Color("#a2d9fb")
const LIMIT_OUTER_INK := Color("#f09358")
const LIMIT_INNER_INK := Color("#fff2b6")
const CAPSTONE_FRAME := "1,8 8,1 11,1 8,3 3,8 3,11 1,13|16,1 23,8 23,11 21,9 15,3 13,3 13,1|23,16 16,23 13,23 16,21 21,16 21,13 23,11|8,23 1,16 1,13 3,15 9,21 11,21 11,23"
const CAPSTONE_PROFILE := {"sift":0,"patch":1,"pulse":2,"prism":3,"bulwark":4,"relay":5,"echo":6,"drift":7,"null":8}
const CAPSTONE_PLATES := [
	"2,6 6,2 13,2 11,5 7,5 5,8 5,12 2,10|22,15 22,19 18,22 11,22 13,19 17,19 19,17 19,13|4,16 7,16 9,19 9,21 5,21 3,19",
	"3,4 7,4 7,7 5,8 5,16 7,17 7,20 3,20 1,17 1,7|21,4 17,4 17,7 19,8 19,16 17,17 17,20 21,20 23,17 23,7|9,20 15,20 17,22 7,22",
	"2,8 6,4 10,4 7,8 7,12 9,15 4,15 2,12|14,3 20,3 23,7 20,11 16,11 19,7|13,17 19,12 22,12 22,16 17,21 9,21",
	"4,4 10,2 13,2 10,6 7,7 7,10 3,9|20,20 14,22 11,22 14,18 17,17 17,14 21,15|19,4 22,7 22,10 18,11 18,8 16,6|5,20 2,17 2,14 6,13 6,16 8,18",
	"2,4 9,4 9,7 6,7 6,17 9,17 9,20 2,20|15,4 22,4 22,20 15,20 15,17 18,17 18,7 15,7|7,22 17,22 19,23 5,23",
	"2,11 5,6 13,2 18,2 15,5 8,8 5,12|6,17 10,14 15,13 18,9 22,8 22,12 17,17 11,19|10,22 16,20 21,16 23,16 22,20 17,23",
	"4,3 17,3 20,5 20,7 15,7 13,5 4,5|2,9 7,9 9,11 9,13 6,13 4,11 2,11|22,13 17,13 15,15 15,17 18,17 20,15 22,15|4,17 9,17 11,19 20,19 20,21 7,21 4,19",
	"3,3 11,3 11,5 7,5 7,9 3,9|21,21 13,21 13,19 17,19 17,15 21,15|14,2 19,2 22,5 22,9 19,9 19,6 16,6|2,15 5,15 5,18 8,18 10,22 5,22 2,19",
	"8,2 16,2 19,5 16,6 8,6 5,5|8,22 16,22 19,19 16,18 8,18 5,19|2,9 5,7 7,9 7,15 5,17 2,15|22,9 19,7 17,9 17,15 19,17 22,15",
]
const CAPSTONE_TRACES := [
	"2,11 2,7 7,2 12,2|22,13 22,17 17,22 12,22|6,17 9,17 11,19",
	"3,11 11,3 13,3 21,11|3,13 11,21 13,21 21,13|12,4 12,8|12,20 12,16",
	"2,4 10,4 13,7 22,7|2,11 8,11 10,13 14,13 16,11 22,11|2,18 13,18 16,15 22,15",
	"3,3 3,18 6,21 9,21|21,3 21,18 18,21 15,21|6,7 6,15|18,7 18,15",
	"7,2 7,8 5,10 5,14 7,16 7,22|17,2 17,8 19,10 19,14 17,16 17,22|9,3 15,3|9,21 15,21",
	"2,12 6,12 6,7 10,7 10,2|22,12 18,12 18,17 14,17 14,22|2,16 8,16 8,12|22,8 16,8 16,12",
	"2,6 6,3 21,3|23,18 19,21 3,21|5,9 8,7 16,7 18,9|19,15 16,17 8,17 6,15",
	"2,16 5,16 11,4 14,4|22,8 19,8 13,20 10,20|3,20 6,20|18,4 21,4",
	"3,3 6,3 14,12 6,21 3,21|12,3 15,3 23,12 15,21 12,21|16,7 20,12 16,17",
]
const CAPSTONE_FRAMES := [
	"1,7 6,2 12,2 12,4 7,4 3,8 3,13 1,13|23,17 18,22 12,22 12,20 17,20 21,16 21,11 23,11",
	"3,10 10,3 12,1 14,3 21,10 18,10 12,4 6,10|3,14 6,14 12,20 18,14 21,14 14,21 12,23 10,21",
	"2,5 10,5 12,7 22,7 22,9 11,9 9,7 2,7|2,17 13,17 15,15 22,15 22,17 16,17 14,19 2,19",
	"2,3 7,3 7,5 4,5 4,19 7,19 7,21 2,21|22,3 17,3 17,5 20,5 20,19 17,19 17,21 22,21",
	"5,2 19,2 19,4 16,4 16,7 14,7 14,4 10,4 10,7 8,7 8,4 5,4|5,22 8,22 8,19 10,19 10,22 14,22 14,19 16,19 16,22 19,22 19,24 5,24",
	"2,13 5,7 9,7 9,2 14,2 14,4 11,4 11,9 6,9 4,13|22,11 19,17 15,17 15,22 10,22 10,20 13,20 13,15 18,15 20,11",
	"2,7 6,4 22,4 22,6 7,6 4,8 4,10 2,10|22,17 18,20 2,20 2,18 17,18 20,16 20,14 22,14",
	"2,17 5,17 11,5 13,5 9,13 14,13 8,22 6,22 10,15 8,15 6,19 2,19|15,4 19,4 22,7 22,12 20,12 20,8 18,6 15,6",
	"4,2 9,2 18,12 9,22 4,22 13,12|14,2 16,2 24,12 16,22 14,22 22,12",
]
static var _shapes: Dictionary = {}

var polygons: Array
var accents: Dictionary = {}
var ai_board_detail: Dictionary = {}
var machine_backplate := PackedVector2Array()
var capstone_detail: Dictionary = {}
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

## 基本形には重ねず、敵自身の攻撃・防御と特性を外周の形で表す。
func apply_enemy_form(form: Dictionary) -> void:
	var armored: bool = form.armored
	var actions: int = form.actions
	var firmware: bool = form.firmware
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
	for key: String in form.offense:
		if ATTRIBUTE_FORMS.has(key):
			_add_accent(key,ATTRIBUTE_FORMS[key],Color("#d1dbe5"))
		elif STATUS_FORMS.has(key):
			_add_accent(key,STATUS_FORMS[key],BattleGlyph.INK[key])
	for index in DEFENSE_KEYS.size():
		var key: String = DEFENSE_KEYS[index]
		if key in form.defense:
			# 耐性は左端の短い切り欠き。攻撃の長い線・角の形とは混同しない。
			var y := 10.6 + float(index % 4)*0.78 + (5.45 if index >= 4 else 0.0)
			_add_accent("resist_" + key,"0.25,%f 1.28,%f 1.28,%f 0.25,%f" % [y,y,y+0.58,y+0.58],TRAIT_INK)
	queue_redraw()

## 盤面のAIにだけ、識別子から決まる回路と装甲を加える。
func enable_ai_board(key: String, limit_released := false, local_flow := false) -> void:
	var token := ("SIFT/ai-board/v1\n"+key).sha256_buffer()
	var profile: int = AI_PROFILE.get(key,int(token[0])%AI_PLATES.size())
	var hue: int = profile if AI_PROFILE.has(key) else int(token[1])%AI_SIGNAL.size()
	ai_board_detail = {"plates":_read_grid(AI_PLATES[profile]),"traces":_read_grid(AI_TRACES[profile]),
		"ink":AI_SIGNAL[hue],"ports":3+int(token[2])%4,"offset":int(token[3])%6}
	if limit_released:
		ai_board_detail.ink = LIMIT_OUTER_INK
		ai_board_detail.plate_base = Color("#51243b")
		ai_board_detail.frame = _read_grid(CAPSTONE_FRAME)
		ai_board_detail.plates = _read_grid(AI_PLATES[5])
		ai_board_detail.traces = _read_grid(AI_TRACES[5])
		ai_board_detail.inner = {"traces":_read_grid(FINAL_INNER_TRACES),"plates":_read_grid(FINAL_INNER_PLATES),
			"ink":LIMIT_INNER_INK}
	elif key in ["site_2_47","inheritance"]:
		ai_board_detail.inner = {"traces":_read_grid(FINAL_INNER_TRACES),"plates":_read_grid(FINAL_INNER_PLATES)}
	if local_flow:
		var flow := Pulse.new()
		flow.show_behind_parent = true
		add_child(flow)
		flow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var update := _arrange_pulse.bind(flow,float(token[3])/255.0)
		resized.connect(update)
		update.call()
	queue_redraw()

func _arrange_pulse(flow: Pulse, phase: float) -> void:
	var center := size*0.5
	var radius := minf(center.x,center.y)-1.5
	if radius <= 0.0:
		return
	var paths := []
	var inks := []
	for i in mini(2,ai_board_detail.traces.size()):
		paths.append(_at_radius(ai_board_detail.traces[i],center,radius))
		inks.append(ai_board_detail.ink.lightened(0.48))
	flow.set_geometry(paths,inks,6.4,phase)

## 基本記号を核に残し、半透明の外殻と継承システムと同じ構造の内層を組む。
func enable_capstone_form(key: String) -> void:
	var profile: int = CAPSTONE_PROFILE.get(key,0)
	capstone_detail = {"plates":_read_grid(CAPSTONE_PLATES[profile]),"traces":_read_grid(CAPSTONE_TRACES[profile]),
		"frame":_read_grid(CAPSTONE_FRAMES[profile]),
		"ink":Color("#b4b9c1"),"plate_base":Color("#272a2e"),"opacity":0.22,
		"ports":4+profile%3,"offset":profile,
		"inner":{"traces":_read_grid(FINAL_INNER_TRACES),"plates":_read_grid(FINAL_INNER_PLATES),
			"ink":Color("#e0e1e4"),"opacity":0.26}}
	queue_redraw()

## 機械の盤面記号の右下に、透けた面を一枚だけ置く。
func enable_machine_board() -> void:
	machine_backplate = _read_grid("12,5 20,5 23,8 23,17 19,22 9,22 7,19 7,10")[0]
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
	if not ai_board_detail.is_empty():
		_draw_structured_mark(ai_board_detail,center,radius)
	elif not capstone_detail.is_empty():
		_draw_structured_mark(capstone_detail,center,radius)
	elif not machine_backplate.is_empty():
		draw_colored_polygon(_at_radius(machine_backplate,center,radius),Color(0.46,0.65,0.74,0.32))
	var core_radius := radius if accents.is_empty() else radius*0.75
	if not ai_board_detail.is_empty():
		core_radius = radius*0.57
	elif not capstone_detail.is_empty():
		core_radius = radius*0.53
		# 記号の色は変えず、回路との間に短く浅い影を落とす。
		var lift := clampf(radius*0.042,0.55,1.4)
		_draw_shapes(polygons,Color(0.015,0.02,0.028,0.38),
			center+Vector2(0.65,1.0)*lift,core_radius,0.5)
	_draw_shapes(polygons,_ink,center,core_radius)
	var depth := clampf(radius*0.027,0.24,0.72)
	for accent: Dictionary in accents.values():
		# 輪郭にかからない補助形に、重なった場合だけ見える程度の浅い影を添える。
		_draw_shapes(accent.polygons,Color(0.02,0.03,0.05,0.23),
			center+Vector2(0.65,1.0)*depth,radius,0.28)
		var accent_ink: Color = accent.ink.lerp(_ink,0.12)
		_draw_shapes(accent.polygons,accent_ink,center,radius,0.33)

func _draw_structured_mark(detail: Dictionary, center: Vector2, radius: float) -> void:
	var signal_ink: Color = detail.ink
	var opacity: float = detail.get("opacity",1.0)
	var plate_base: Color = detail.get("plate_base",Color("#203149"))
	for panel: PackedVector2Array in detail.get("frame",[]):
		var path := _at_radius(panel,center,radius)
		draw_colored_polygon(path,Color(signal_ink,0.24*opacity))
		path.append(path[0])
		draw_polyline(path,Color(signal_ink,0.58*opacity),0.85,true)
	# 暗い面を先に置き、回路の光と中央の識別記号を手前に残す。
	for plate: PackedVector2Array in detail.plates:
		var path := _at_radius(plate,center,radius)
		draw_colored_polygon(path,Color(signal_ink.lerp(plate_base,0.50),0.30*opacity))
		path.append(path[0])
		draw_polyline(path,Color(signal_ink,0.52*opacity),0.95,true)
	for trace: PackedVector2Array in detail.traces:
		var path := _at_radius(trace,center,radius)
		draw_polyline(path,Color(signal_ink,0.15*opacity),4.4,true)
		draw_polyline(path,Color(signal_ink,0.84*opacity),1.15,true)
		draw_circle(path[0],1.45,Color(signal_ink.lightened(0.38),opacity),true,-1.0,true)
		draw_circle(path[-1],0.95,Color(signal_ink,opacity),true,-1.0,true)
	var port_step := radius*0.112
	var offset: int = detail.offset
	for index in int(detail.ports):
		var x := center.x + port_step*(float(index)-2.4)
		var y := center.y + radius*(0.53 if (offset+index)%3 != 0 else -0.55)
		var w := 1.1 if (index+offset)%2 == 0 else 2.25
		draw_rect(Rect2(Vector2(x,y),Vector2(w,1.15)),Color(signal_ink,0.71*opacity))
	# 核を囲み切らない補助線で、多層の厚みを見せる。
	for side: float in [-1.0,1.0]:
		var a := center+Vector2(side*0.49,-0.23)*radius
		var b := center+Vector2(side*0.49,0.23)*radius
		draw_line(a,b,Color(signal_ink,0.33*opacity),0.9,true)
	if detail.has("inner"):
		_draw_final_layers(center,radius,detail.inner)

func _draw_final_layers(center: Vector2, radius: float, inner: Dictionary) -> void:
	# 外殻から離した内装と接点を、基本記号の下に通す。
	var ink: Color = inner.get("ink",FINAL_CORE_INK)
	var alpha: float = inner.get("opacity",1.0)
	for plate: PackedVector2Array in inner.plates:
		var path := _at_radius(plate,center,radius*0.81)
		draw_colored_polygon(path,Color(ink,0.18*alpha))
		path.append(path[0])
		draw_polyline(path,Color(ink,0.64*alpha),0.92,true)
	for index in inner.traces.size():
		var path := _at_radius(inner.traces[index],center,radius*0.94)
		draw_polyline(path,Color(ink,0.13*alpha),4.8,true)
		draw_polyline(path,Color(ink,(0.80 if index < 4 else 0.54)*alpha),1.04,true)
		var joint := path[-1]
		if index < 4:
			draw_circle(joint,3.1,Color(ink,0.16*alpha),true,-1.0,true)
			draw_circle(joint,1.42,Color(ink.lightened(0.58),alpha),true,-1.0,true)
	for side in range(4):
		var angle := float(side)*PI/2.0 + PI/4.0
		var along := Vector2.from_angle(angle)
		for j in range(3):
			var node := center+along*radius*(0.45+float(j)*0.07)
			draw_circle(node,0.76+float(j)*0.19,Color(ink,(0.84-float(j)*0.13)*alpha),true,-1.0,true)

func _at_radius(points: PackedVector2Array, center: Vector2, radius: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	for point: Vector2 in points:
		path.append(center+point*radius)
	return path

func _draw_shapes(shapes: Array, ink: Color, center: Vector2, radius: float, edge := 0.65) -> void:
	for polygon: PackedVector2Array in shapes:
		var path := _at_radius(polygon,center,radius)
		draw_colored_polygon(path,ink)
		path.append(path[0])
		draw_polyline(path,ink,edge,true)
