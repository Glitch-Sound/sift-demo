extends RefCounted
## プロトコルの対象条件と取得順を定義する。

const Modules := preload("res://game/combat_modules.gd")
const START := ["enemy","low","self"]
const SPECIAL := {"enemy_row":"row","enemy_column":"column","ally_down":"revive"}
const THRESHOLDS := [5,10,15,20,25,30,35,40,45,50,55,60,65,70,75,80,85,90,95,100]
static var _entries := _build()

static func definitions() -> Dictionary:
	return _entries

static func key_for(rule: String) -> String:
	if rule.begins_with("low:") and rule.get_slice(":",1) in THRESHOLDS.map(func(n): return str(n)) and rule.get_slice_count(":") == 2:
		return "low"
	return rule

static func threshold(rule: String, fallback: int) -> int:
	return int(rule.get_slice(":",1)) if rule.begins_with("low:") else fallback

static func name_for(rule: String, fallback: int) -> String:
	var item: Dictionary = _entries.get(key_for(rule),{})
	if key_for(rule) == "low":
		return "HP %d%% 未満の味方" % threshold(rule,fallback)
	return str(item.get("name",rule))

static func reward_order() -> Array:
	var first := ["enemy_any","ally_any","enemy_hp_min","ally_hp_min","weapon_weak","enemy_far","enemy_small","enemy_large"]
	for key: String in _entries:
		if key not in START and key not in first and not SPECIAL.has(key):
			first.append(key)
	return first

static func _add(rows: Dictionary, key: String, family: String, group: String, title: String, side: String, op: String, arg := "", full := "") -> void:
	rows[key] = {"family":family,"group":group,"title":title,"name":full if not full.is_empty() else title,
		"side":side,"op":op,"arg":arg}

static func _build() -> Dictionary:
	var rows := {}
	_add(rows,"enemy","enemy_placement","敵：配置","最も近い","enemy","distance","min","最も近い敵")
	_add(rows,"enemy_far","enemy_placement","敵：配置","最も遠い","enemy","distance","max","最も遠い敵")
	_add(rows,"enemy_small","enemy_placement","敵：配置","最も小さい","enemy","size","min","最も小さい敵")
	_add(rows,"enemy_large","enemy_placement","敵：配置","最も大きい","enemy","size","max","最も大きい敵")
	_add(rows,"enemy_row","enemy_placement","敵：配置","横に並んだ","enemy","strip","row","横に並んだ敵")
	_add(rows,"enemy_column","enemy_placement","敵：配置","縦に並んだ","enemy","strip","column","縦に並んだ敵")
	_add(rows,"enemy_any","enemy_target","敵：対象","任意の敵","enemy","any")
	for side: String in ["enemy","ally"]:
		var clan := "敵" if side == "enemy" else "味方"
		if side == "ally":
			_add(rows,"self","ally_target","味方：対象","自身",side,"self")
			_add(rows,"ally_any","ally_target","味方：対象","任意の味方",side,"any")
			_add(rows,"low","ally_parameters","味方：パラメータ","HPが指定割合未満",side,"threshold")
			_add(rows,"ally_hp_min","ally_parameters","味方：パラメータ","残りHP割合が最も低い",side,"hp_ratio","","残りHP割合が最も低い味方")
		var stats := {"attack":"ATK","armor":"DEF","speed":"SPD","cyb":"CYB"}
		if side == "enemy":
			stats = {"hp":"残りHP","attack":"ATK","armor":"DEF","speed":"SPD","cyb":"CYB"}
		for stat: String in stats:
			for dir: String in ["max","min"]:
				var title: String = stats[stat]+"が最も"+("高い" if dir == "max" else "低い")
				_add(rows,side+"_"+stat+"_"+dir,side+"_parameters",clan+"：パラメータ",title,side,"stat_"+dir,stat,title+clan)
		for attribute: String in ["cut","impact","bullet","cyber"]:
			for kind: String in ["resist","weak"]:
				var title: String = Modules.ATTRIBUTES[attribute]+("に強い" if kind == "resist" else "に弱い")
				_add(rows,side+"_"+attribute+"_"+kind,side+"_traits",clan+"：特性",title,side,kind,attribute,title+clan)
		if side == "enemy":
			_add(rows,"weapon_weak","enemy_traits","敵：特性","この武器に弱い敵",side,"weak","weapon")
		for entry: Array in [["burn","延焼"],["shock","感電"],["virus","感染"],["delay","遅延"]]:
			for present: bool in [true,false]:
				var title: String = entry[1]+("中" if present else "していない")
				_add(rows,side+"_"+entry[0]+("_on" if present else "_off"),side+"_states",clan+"：状態",title,side,"state_on" if present else "state_off",entry[0],title+clan)
		if side == "ally":
			_add(rows,"ally_down","ally_states","味方：状態","戦闘不能",side,"down","","戦闘不能の味方")
	return rows
