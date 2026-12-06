extends RefCounted
## 表示言語を解決し、操作や保存に使うIDを変えずに文字列を翻訳する。

const SYSTEM := "system"
const JAPANESE := "ja"
const ENGLISH := "en"
const DICTIONARIES := ["res://data/english_ui.json","res://data/english_content.json"]

static var _language := JAPANESE
static var _dictionary := {}
static var _fragments: Array = []

static func resolve(mode: String) -> String:
	if mode in [JAPANESE,ENGLISH]:
		return mode
	if DisplayServer.get_name() == "headless":
		return JAPANESE
	return JAPANESE if OS.get_locale_language() == JAPANESE else ENGLISH

static func apply(mode: String) -> String:
	_language = resolve(mode)
	return _language

static func language() -> String:
	return _language

static func text(source: String) -> String:
	if _language == JAPANESE or source.is_empty():
		return source
	_read_dictionaries()
	return String(_dictionary.get(source,source))

## 複数の項目を組み合わせる表示では、データ由来の名称も変換する。
static func display(source: String) -> String:
	var translated := text(source)
	if _language == JAPANESE or translated != source:
		return translated
	var contains_japanese := false
	for i in source.length():
		var code := source.unicode_at(i)
		if code >= 0x3040 and code <= 0x30ff or code >= 0x3400 and code <= 0x9fff:
			contains_japanese = true
			break
	if not contains_japanese:
		return source
	for fragment: String in _fragments:
		if translated.contains(fragment):
			translated = translated.replace(fragment,_dictionary[fragment])
	return translated

static func _read_dictionaries() -> void:
	if not _dictionary.is_empty():
		return
	for path: String in DICTIONARIES:
		var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if entries is Dictionary:
			_dictionary.merge(entries,true)
			if path.ends_with("_content.json"):
				_fragments = entries.keys()
	_fragments.sort_custom(func(a: String,b: String): return a.length() > b.length())
