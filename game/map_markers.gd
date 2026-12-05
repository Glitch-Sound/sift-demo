extends RefCounted
## マップのセルと凡例で図柄、色と名前を共有する。

const Lucide := preload("res://game/lucide.gd")
const STYLE := {
	"current": {"name":"現在地","icon":"circle-dot","fill":Color("#d9ef9e"),"ink":Color("#030405")},
	"unknown": {"name":"未踏","fill":Color("#07090c"),"ink":Color("#839ba7")},
	"trail": {"name":"通路","glyph":"·","fill":Color("#111b22"),"ink":Color("#839ba7")},
	"wall": {"name":"壁","icon":"brick-wall","fill":Color("#2d353d"),"ink":Color("#a6b2b9")},
	"barrier": {"name":"障害物","icon":"construction","fill":Color("#292017"),"ink":Color("#ffc782")},
	"door": {"name":"扉","icon":"door-closed","fill":Color("#292017"),"ink":Color("#ffc782")},
	"locked_passage": {"name":"未開通","glyph":"×","fill":Color("#1b2025"),"ink":Color("#8798a4")},
	"admin_key": {"name":"管理者キー","fill":Color("#28221c"),"ink":Color("#e2c79b")},
	"admin_entrance": {"name":"管理者入口","glyph":"›","fill":Color("#202936"),"ink":Color("#a5bfd3")},
	"damaged": {"name":"破損アーカイブ","icon":"package","fill":Color("#30261b"),"ink":Color("#d5ac7f")},
	"field_log": {"name":"探索ログ","fill":Color("#252334"),"ink":Color("#c3afd7")},
	"crate": {"name":"アーカイブ","icon":"package","fill":Color("#15292e"),"ink":Color("#8be3de")},
	"site": {"name":"未確保ノード","icon":"radar","fill":Color("#18252a"),"ink":Color("#8be3de")},
	"base": {"name":"接続済み","icon":"link-2","fill":Color("#142728"),"ink":Color("#d9ef9e")},
	"offline": {"name":"未接続","icon":"unlink-2","fill":Color("#292017"),"ink":Color("#e7b28a")},
	"return": {"name":"帰還先","icon":"log-in","fill":Color("#142728"),"ink":Color("#d9ef9e")},
	"ai": {"name":"AI","icon":"cpu","fill":Color("#301c21"),"ink":Color("#ff9b91")},
}

## 地図と凡例で共有する図柄を表示する。シンボルのない種類では何も加えない。
static func add_symbol(parent: Control, kind: String, edge: float) -> void:
	var style: Dictionary = STYLE[kind]
	var view: Control
	if kind == "field_log":
		view = Control.new()
		view.draw.connect(func(): _draw_field_log(view,style.ink))
	elif kind == "admin_key":
		view = Control.new()
		view.draw.connect(func(): draw_admin_key(view,view.size*0.5,view.size.x))
	else:
		var icon: String = style.get("icon","")
		if icon.is_empty():
			return
		var texture := Lucide.texture(icon)
		if texture == null:
			return
		var symbol := TextureRect.new()
		symbol.texture = texture
		symbol.self_modulate = style.ink
		symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		view = symbol
	view.name = "Symbol"
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var half := edge * 0.5
	view.offset_left = -half
	view.offset_right = half
	view.offset_top = -half
	view.offset_bottom = half

static func _draw_field_log(view: Control, ink: Color) -> void:
	var edge := view.size.x
	var outline := PackedVector2Array()
	for point: Vector2 in [Vector2(0.2,0.12),Vector2(0.61,0.12),Vector2(0.80,0.31),
			Vector2(0.80,0.88),Vector2(0.2,0.88),Vector2(0.2,0.12)]:
		outline.append(point*edge)
	var width := maxf(1.0,edge*0.073)
	view.draw_polyline(outline,ink,width,true)
	view.draw_polyline(PackedVector2Array([Vector2(0.61,0.12)*edge,Vector2(0.61,0.31)*edge,
		Vector2(0.80,0.31)*edge]),ink,width,true)
	for y in [0.50,0.68]:
		view.draw_line(Vector2(0.34,y)*edge,Vector2(0.66,y)*edge,ink,width,true)

## 未開通の管理者入口に、円形の持ち手と斜めの軸を持つ鍵を描く。
static func draw_admin_key(canvas: CanvasItem, center: Vector2, edge: float) -> void:
	var ink: Color = STYLE.admin_key.ink
	var width := maxf(1.15,edge*0.091)
	var ring := center+Vector2(-0.16,-0.16)*edge
	canvas.draw_arc(ring,edge*0.18,0,TAU,18,ink,width,true)
	canvas.draw_line(center+Vector2(-0.03,-0.03)*edge,center+Vector2(0.34,0.34)*edge,ink,width,true)
	for tooth in [0.18,0.32]:
		canvas.draw_line(center+Vector2(tooth,tooth)*edge,center+Vector2(tooth+0.12,tooth-0.12)*edge,ink,width,true)

## 発信源を専用の環と四隅で示す。中心と地形は隠さない。
static func draw_inheritance(canvas: CanvasItem, center: Vector2, edge: float) -> void:
	var ink := Color("#cbb9dd")
	var shadow := Color("#121019")
	var stroke := clampf(edge*0.028,1.0,3.5)
	var diamond := PackedVector2Array()
	for offset: Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		diamond.append(center+offset*edge*0.35)
	canvas.draw_polyline(diamond,shadow,stroke+2.0,true)
	canvas.draw_polyline(diamond,ink,stroke,true)
	canvas.draw_arc(center,edge*0.16,0,TAU,24,ink,stroke,true)
	if edge < 18.0:
		return
	for corner: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var bend := center+corner*edge*0.45
		var points := PackedVector2Array([bend-Vector2(corner.x,0)*edge*0.13,bend,bend-Vector2(0,corner.y)*edge*0.13])
		canvas.draw_polyline(points,shadow,stroke+2.0,true)
		canvas.draw_polyline(points,ink,stroke,true)
