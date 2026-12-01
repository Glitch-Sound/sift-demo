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
	"crate": {"name":"アーカイブ","icon":"package","fill":Color("#15292e"),"ink":Color("#8be3de")},
	"site": {"name":"未確保施設","icon":"flag","fill":Color("#18252a"),"ink":Color("#8be3de")},
	"base": {"name":"接続中","icon":"map-pin","fill":Color("#142728"),"ink":Color("#d9ef9e")},
	"offline": {"name":"未接続","icon":"map-pin","strike":true,"fill":Color("#292017"),"ink":Color("#e7b28a")},
	"return": {"name":"帰還先","icon":"house","fill":Color("#142728"),"ink":Color("#d9ef9e")},
	"ai": {"name":"最終AI","icon":"cpu","fill":Color("#301c21"),"ink":Color("#ff9b91")},
}

## 共有の SVG 図柄を表示する。シンボルのない種類では何も加えない。
static func add_symbol(parent: Control, kind: String, edge: float) -> void:
	var style: Dictionary = STYLE[kind]
	var icon: String = style.get("icon","")
	if icon.is_empty():
		return
	var texture := Lucide.texture(icon)
	if texture == null:
		return
	var view := TextureRect.new()
	view.name = "Symbol"
	view.texture = texture
	view.self_modulate = style.ink
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var half := edge * 0.5
	view.offset_left = -half
	view.offset_right = half
	view.offset_top = -half
	view.offset_bottom = half

	if style.get("strike",false):
		var strike := ColorRect.new()
		strike.name = "OfflineSlash"
		strike.color = style.ink
		strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(strike)
		strike.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		strike.offset_left = -edge*0.45
		strike.offset_right = edge*0.45
		strike.offset_top = -0.8
		strike.offset_bottom = 0.8
		strike.pivot_offset = Vector2(edge*0.45,0.8)
		strike.rotation = -PI*0.25
