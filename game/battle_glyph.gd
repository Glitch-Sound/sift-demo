extends RefCounted
## 戦闘のHP欄、ログと凡例で使う小さな図柄のテクスチャを生成して共用する。

const PATHS := {
	"frame":"",
	"cut":"M4 20L19 5l1-1-1 6-9 9M4 15l5 5",
	"impact":"M12 7l4 5-4 5-4-5zM5 7l-2 5 2 5m14-10 2 5-2 5",
	"bullet":"M3 12h16m-5-5 5 5-5 5M6 7l4 5-4 5",
	"cyber":"M6 6h12v12H6zM9 9h6v6H9zM9 3v3m6-3v3M9 18v3m6-3v3M3 9h3m-3 6h3m12-6h3m-3 6h3",
	"armor":"M12 3l7 3v6c0 4-3 7-7 9-4-2-7-5-7-9V6z",
	"actions_2":"M4 7l5 5-5 5m9-10 5 5-5 5",
	"actions_3":"M2 7l4 5-4 5m8-10 4 5-4 5m8-10 4 5-4 5",
	"burn":"M12 2c1 5 6 6 7 11 1 4-2 8-7 8-4 0-7-3-7-7 0-3 2-5 4-7 0 3 1 4 2 5 2-2 3-6 1-10z",
	"shock":"M13 2L5 13h6l-1 9 9-12h-6z",
	"virus":"M12 6a6 6 0 1 0 0 12 6 6 0 1 0 0-12zM12 3v3m0 12v3M3 12h3m12 0h3M5 5l2.5 2.5m9 9L19 19M5 19l2.5-2.5m9-9L19 5M10 10h.1m4 3h.1",
	"delay":"M12 3a9 9 0 1 0 0 18 9 9 0 1 0 0-18zM12 7v5l4 2",
}
const INK := {
	"burn":Color("#dfa784"),
	"shock":Color("#d8c57a"),
	"virus":Color("#a9c493"),
	"delay":Color("#b1bbdc"),
}
static var _textures: Dictionary = {}

## key の図柄を作り、title をツールチップと読み上げ名に使う。
## outlined は対属性のような耐性情報を枠で示すときに指定する。
## aligned は枠の有無によらず同じ大きさの表示マスに揃えるときに指定する。
## 戻り値は追加した図柄で、呼び出し側で個別名を付けるときに使う。
static func add(parent: Control, key: String, title: String, outlined := false, aligned := false) -> TextureRect:
	var variant_key := key + (":outlined" if outlined else (":aligned" if aligned else ""))
	if not _textures.has(variant_key):
		var bounds := "-4 -4 32 32" if outlined or aligned else "0 0 24 24"
		var outline := '<rect x="-2.8" y="-2.8" width="29.6" height="29.6" rx="5" fill="none" stroke="white" stroke-width="1.7" opacity=".68"/>' if outlined else ""
		var path: String = PATHS[key]
		var mark := "" if path.is_empty() else '<path d="%s" fill="none" stroke="white" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>' % path
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="%s">%s%s</svg>' % [bounds,outline,mark]
		var raster := Image.new()
		raster.load_svg_from_string(svg)
		_textures[variant_key] = ImageTexture.create_from_image(raster)
	var badge := TextureRect.new()
	badge.name = key
	badge.texture = _textures[variant_key]
	badge.custom_minimum_size = Vector2(17,17) if outlined or aligned else Vector2(13,13)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.self_modulate = INK.get(key,Color("#acb6be"))
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	badge.tooltip_text = title
	badge.accessibility_name = title
	parent.add_child(badge)
	return badge
