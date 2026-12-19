extends Control
## 操作行の余白に、4属性が有利になる順をアイコンと矢印で表示する。

const Modules := preload("res://game/combat_modules.gd")
const Glyph := preload("res://game/battle_glyph.gd")
const Locale := preload("res://game/localization.gd")
const EXTENT := Vector2(170,36)
const COMPACT_EXTENT := Vector2(66,36)
const COMPACT_POINTS := [Vector2(12,8),Vector2(54,8),Vector2(54,28),Vector2(12,28)]
const INK := Color("#858f97")
const ICON_SIZE := 16.0
var _icons: Array[TextureRect] = []
var _compact := false
const NODES := [Vector2(14,10),Vector2(61,10),Vector2(108,10),Vector2(155,10)]

func _ready() -> void:
	name = "AttributeAffinityDiagram"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = EXTENT
	var key := "cut"
	var names := PackedStringArray()
	for _point in NODES:
		var title := Locale.text(Modules.ATTRIBUTES[key])
		names.append(title)
		var icon := Glyph.add(self,key,title)
		_icons.append(icon)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key = advantage_against(key)
	names.append(names[0])
	accessibility_name = Locale.text("属性相性")
	accessibility_description = Locale.text("矢印の先に有利") + "　" + " → ".join(names)
	_sync_glyphs()

func _sync_glyphs() -> void:
	var points := COMPACT_POINTS if _compact else NODES
	var icon_edge := 14.0 if _compact else ICON_SIZE
	for index in _icons.size():
		_icons[index].size = Vector2.ONE * icon_edge
		_icons[index].position = points[index] - Vector2.ONE * icon_edge * 0.5
	queue_redraw()

## 攻撃属性 key が有利になる防御属性を返す。
func advantage_against(key: String) -> String:
	return Modules.STRONG_AGAINST.get(key,"")

func _draw() -> void:
	if _compact:
		_arrow(PackedVector2Array([Vector2(22,8),Vector2(44,8)]))
		_arrow(PackedVector2Array([Vector2(54,16),Vector2(54,20)]))
		_arrow(PackedVector2Array([Vector2(44,28),Vector2(22,28)]))
		_arrow(PackedVector2Array([Vector2(12,20),Vector2(12,16)]))
		return
	for index in range(1,NODES.size()):
		_arrow(PackedVector2Array([NODES[index-1] + Vector2(12,0),NODES[index] - Vector2(12,0)]))
	_arrow(PackedVector2Array([Vector2(155,20),Vector2(155,30),Vector2(14,30),Vector2(14,21)]))

func _arrow(points: PackedVector2Array) -> void:
	draw_polyline(points,INK,1.1,true)
	var tip := points[-1]
	var direction := (tip - points[-2]).normalized()
	var side := direction.orthogonal() * 2.5
	var root := tip - direction * minf(4.0,tip.distance_to(points[-2])*0.65)
	draw_polyline(PackedVector2Array([root + side,tip,root - side]),INK,1.1,true)

## slot の空き領域の中で図を収める。centered は左右中央に置くときに指定する。
func fit_to_slot(slot: Control, centered: bool) -> void:
	var compact := slot.size.x < 126.0
	if compact != _compact:
		_compact = compact
		_sync_glyphs()
	var extent := COMPACT_EXTENT if _compact else EXTENT
	size = extent
	var factor := minf(1.0,minf(slot.size.x/extent.x,slot.size.y/extent.y))
	visible = factor >= 0.65
	scale = Vector2.ONE * maxf(0.001,factor)
	var fitted := extent * factor
	position = Vector2((slot.size.x-fitted.x)*0.5 if centered else 0.0,(slot.size.y-fitted.y)*0.5)
