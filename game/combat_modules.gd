extends RefCounted
## 戦闘モジュールの属性、追加効果と表示名を定義する。

const Locale := preload("res://game/localization.gd")
const ATTRIBUTES := {"cut":"切断","cyber":"電脳","bullet":"貫通","impact":"衝撃"}
const STRONG_AGAINST := {"cut":"cyber","cyber":"bullet","bullet":"impact","impact":"cut"}
const EFFECTS := {"burn":"延焼","shock":"感電","virus":"ウイルス","delay":"遅延"}
const STATUS_NAMES := {"burn":"延焼","shock":"感電","virus":"感染","delay":"遅延"}
const STATUS_TURNS := 3
const STATUS_MAX_STACKS := 3
const STATUS_RESISTANCE_FACTOR := 0.5
const DEFAULT_STATUSES := {
	"burn":{"amount":10,"maximum":30},
	"shock":{"amount":28,"maximum":84},
	"virus":{"amount":40,"maximum":90,"secondary":10,"secondary_maximum":30},
	"delay":{"amount":35,"maximum":90,"secondary":10,"secondary_maximum":30},
}

## 武器の基礎成功率を0〜100で返す。個別値がなければ分類値、旧定義は共通値を使う。
static func weapon_rate(data: Dictionary, item: Dictionary) -> int:
	var profile: Dictionary = item.get("weapon",{})
	var rates: Dictionary = data.get("combat_modules",{}).get("weapon_rates",{})
	return int(profile.get("rate",rates.get(item.get("catalog_family",""),data.reliability.weapon)))

## 攻撃属性と対属性からダメージの倍率を返す。未定義の属性は等倍とする。
static func multiplier(attack: String, defense: String, config: Dictionary) -> float:
	if not ATTRIBUTES.has(attack) or not ATTRIBUTES.has(defense):
		return 1.0
	if STRONG_AGAINST[attack] == defense:
		return float(config.get("advantage",1.5))
	if STRONG_AGAINST[defense] == attack:
		return float(config.get("disadvantage",0.75))
	return 1.0

## 同じ追加効果を、生体相手の猛毒と機械相手のウイルスに表示し分ける。
static func effect_name(effect: String, machine := true) -> String:
	if effect == "virus" and not machine:
		return Locale.text("猛毒")
	return Locale.text(EFFECTS.get(effect,"なし"))

## 和名の派生名、合成段階や行動の前に、基本名を4字幅に揃える表示用の余白を入れる。
static func align_module_name(display: String, defined_name: String) -> String:
	if Locale.language() != Locale.JAPANESE:
		return display
	var base := defined_name.get_slice(" - ",0)
	if base.length() == 3 and display.begins_with(base) and display.length() > base.length():
		# 和文フォントの全角空白は基本名の漢字1字と同幅。
		return base + "　" + display.substr(base.length())
	return display
