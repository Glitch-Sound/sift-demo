extends RefCounted
## プロトコルの対象条件と取得順を定義する。

const Locale := preload("res://game/localization.gd")
const Modules := preload("res://game/combat_modules.gd")
const START := ["enemy","low","self"]
const SPECIAL := {"enemy_row":"row","enemy_column":"column","ally_down":"revive"}
const THRESHOLDS := [10,20,30,40,50,60,70,80,90,100]
static var _entries := _build()
static var _english_entries := {}

static func definitions() -> Dictionary:
	if Locale.language() == "en":
		if _english_entries.is_empty():
			_english_entries = _build(true)
		return _english_entries
	return _entries

static func key_for(rule: String) -> String:
	if rule.begins_with("low:") and rule.get_slice(":",1) in THRESHOLDS.map(func(n): return str(n)) and rule.get_slice_count(":") == 2:
		return "low"
	return rule

static func threshold(rule: String, fallback: int) -> int:
	return int(rule.get_slice(":",1)) if rule.begins_with("low:") else fallback

static func name_for(rule: String, fallback: int) -> String:
	var item: Dictionary = definitions().get(key_for(rule),{})
	if key_for(rule) == "low":
		return Locale.text("HP %d%% 未満の味方") % threshold(rule,fallback)
	return str(item.get("name",rule))

static func reward_order() -> Array:
	var first := ["enemy_any","ally_any","enemy_hp_min","ally_hp_min","weapon_weak","enemy_far","enemy_small","enemy_large"]
	for key: String in _entries:
		if key not in START and key not in first and not SPECIAL.has(key) and analysis_family(key).is_empty():
			first.append(key)
	return first

## 戦闘の観測で開く対象条件に対応する属性または状態IDを返す。
static func analysis_family(key: String) -> String:
	var condition: Dictionary = _entries.get(key,{})
	var argument := str(condition.get("arg",""))
	if condition.get("op") in ["weak","resist"] and Modules.ATTRIBUTES.has(argument):
		return argument
	if condition.get("op") in ["state_on","state_off"] and Modules.STATUS_NAMES.has(argument):
		return argument
	return ""

## 初回の解析で確定取得する条件IDを返す。
static func analysis_first(family: String) -> String:
	if Modules.ATTRIBUTES.has(family):
		return "enemy_%s_weak" % family
	if Modules.STATUS_NAMES.has(family):
		return "enemy_%s_on" % family
	return ""

static func _add(rows: Dictionary, key: String, family: String, group: String, title: String, side: String, op: String, arg := "", full := "") -> void:
	rows[key] = {"family":family,"group":group,"title":title,"name":full if not full.is_empty() else title,
		"side":side,"op":op,"arg":arg}

static func _build(english := false) -> Dictionary:
	var rows := {}
	var localized := func(source: String) -> String: return Locale.text(source) if english else source
	_add(rows,"enemy","enemy_placement",localized.call("敵：配置"),localized.call("最も近い"),"enemy","distance","min",localized.call("最も近い敵"))
	_add(rows,"enemy_far","enemy_placement",localized.call("敵：配置"),localized.call("最も遠い"),"enemy","distance","max",localized.call("最も遠い敵"))
	_add(rows,"enemy_small","enemy_placement",localized.call("敵：配置"),localized.call("最も小さい"),"enemy","size","min",localized.call("最も小さい敵"))
	_add(rows,"enemy_large","enemy_placement",localized.call("敵：配置"),localized.call("最も大きい"),"enemy","size","max",localized.call("最も大きい敵"))
	_add(rows,"enemy_row","enemy_placement",localized.call("敵：配置"),localized.call("横に並んだ"),"enemy","strip","row",localized.call("横に並んだ敵"))
	_add(rows,"enemy_column","enemy_placement",localized.call("敵：配置"),localized.call("縦に並んだ"),"enemy","strip","column",localized.call("縦に並んだ敵"))
	_add(rows,"enemy_any","enemy_target",localized.call("敵：対象"),localized.call("任意の敵"),"enemy","any")
	for side: String in ["enemy","ally"]:
		var clan: String = localized.call("敵") if side == "enemy" else localized.call("味方")
		if side == "ally":
			_add(rows,"self","ally_target",localized.call("味方：対象"),localized.call("自身"),side,"self")
			_add(rows,"ally_any","ally_target",localized.call("味方：対象"),localized.call("任意の味方"),side,"any")
			_add(rows,"low","ally_parameters",localized.call("味方：パラメータ"),localized.call("HPが指定割合未満"),side,"threshold")
			_add(rows,"ally_hp_min","ally_parameters",localized.call("味方：パラメータ"),localized.call("残りHP割合が最も低い"),side,"hp_ratio","",localized.call("残りHP割合が最も低い味方"))
		var stats := {"attack":"ATK","armor":"DEF","speed":"SPD","cyb":"CYB"}
		if side == "enemy":
			stats = {"hp":localized.call("残りHP"),"attack":"ATK","armor":"DEF","speed":"SPD","cyb":"CYB"}
		for stat: String in stats:
			for dir: String in ["max","min"]:
				var title: String = stats[stat]+localized.call("が最も")+(localized.call("高い") if dir == "max" else localized.call("低い"))
				_add(rows,side+"_"+stat+"_"+dir,side+"_parameters",clan+localized.call("：パラメータ"),title,side,"stat_"+dir,stat,(clan + ": " + title if english else title+clan))
		for attribute: String in ["cut","impact","bullet","cyber"]:
			for kind: String in ["resist","weak"]:
				var title: String = Modules.ATTRIBUTES[attribute]+("に強い" if kind == "resist" else "に弱い")
				if english:
					title = ("Resistant to " if kind == "resist" else "Weak to ") + localized.call(Modules.ATTRIBUTES[attribute])
				_add(rows,side+"_"+attribute+"_"+kind,side+"_traits",clan+localized.call("：特性"),title,side,kind,attribute,(clan + ": " + title if english else title+clan))
		if side == "enemy":
			_add(rows,"weapon_weak","enemy_traits",localized.call("敵：特性"),localized.call("この武器に弱い敵"),side,"weak","weapon")
		for entry: Array in Modules.STATUS_NAMES.keys().map(func(key): return [key,Modules.STATUS_NAMES[key]]):
			for present: bool in [true,false]:
				var title: String = entry[1]+("中" if present else "していない")
				if english:
					title = ("Affected by " if present else "Not affected by ") + localized.call(entry[1])
				_add(rows,side+"_"+entry[0]+("_on" if present else "_off"),side+"_states",clan+localized.call("：状態"),title,side,"state_on" if present else "state_off",entry[0],(clan + ": " + title if english else title+clan))
		if side == "ally":
			_add(rows,"ally_down","ally_states",localized.call("味方：状態"),localized.call("戦闘不能"),side,"down","",localized.call("戦闘不能の味方"))
	return rows
