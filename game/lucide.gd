extends RefCounted
## 同梱のLucide SVGのインポート結果を読み込み、描画用のテクスチャを共用する。

static var _icons: Dictionary = {}

## ファイル名の拡張子を除いたアイコン名からテクスチャを返す。
static func texture(icon: String) -> Texture2D:
	if not _icons.has(icon):
		_icons[icon] = load("res://assets/lucide/%s.svg" % icon)
	return _icons[icon]
