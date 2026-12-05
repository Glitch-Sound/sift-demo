extends RefCounted
## 戦闘モジュールの属性、追加効果と表示名を定義する。

const ATTRIBUTES := {"cut":"切断","cyber":"電脳","bullet":"弾丸","impact":"衝突"}
const STRONG_AGAINST := {"cut":"cyber","cyber":"bullet","bullet":"impact","impact":"cut"}
const EFFECTS := {"burn":"延焼","shock":"感電","virus":"ウイルス","delay":"遅延"}
const DEFAULT_STATUSES := {
	"burn":{"turns":2,"amount":2},"shock":{"turns":1,"amount":3},
	"virus":{"turns":4,"amount":1},"delay":{"turns":1,"amount":1},
}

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
		return "猛毒"
	return EFFECTS.get(effect,"なし")
