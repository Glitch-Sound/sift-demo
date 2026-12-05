extends RefCounted
## ゲームの定義と収集履歴を、閲覧用の項目に変換する。

const Combat := preload("res://game/combat.gd")

## モジュールは個体番号や合成数に関係なく種類単位で並べる。
static func modules(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key: String in data.items:
		var item: Dictionary = data.items[key]
		var row := _entry(key,item.name,collected.has(key))
		row["kind"] = item.kind
		rows.append(row)
	return rows

## プロトコルは行動を並べ、攻撃ギアは種類でまとめる。
static func protocols(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for action: String in Combat.ACTIONS:
		rows.append(_entry(action,Combat.action_name(action,data),collected.has(action)))
	for key: String in data.items:
		var item: Dictionary = data.items[key]
		if item.kind == "gear" and item.stat == "power":
			var action := Combat.GEAR_PREFIX + key
			rows.append(_entry(action,"攻撃：%s" % item.name,collected.has(action)))
	for key: String in data.skills:
		var action := "skill:" + key
		rows.append(_entry(action,Combat.action_name(action,data),collected.has(action)))
	return rows

## トリガーは設定できる条件と行動の組を並べる。
static func triggers(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for condition: String in Combat.TRIGGER_ACTIONS:
		var action: String = Combat.TRIGGER_ACTIONS[condition]
		var key := trigger_key(condition,action)
		var title := "%s → %s" % [Combat.trigger_condition_name(data,condition),Combat.action_name(action,data)]
		rows.append(_entry(key,title,collected.has(key)))
	return rows

## 閲覧履歴に使う条件と行動の識別子を組み立てる。
static func trigger_key(condition: String, action: String) -> String:
	return "%s_%s" % [condition,action]

## 未読のログは題名と本文を伏せ、設定順の番号だけを出す。
static func logs(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var records: Dictionary = data.get("campaign",{}).get("field_logs",{})
	for point_key: String in records:
		var xy := point_key.split(",")
		var read := collected.has(Vector2i(int(xy[0]),int(xy[1])))
		var record: Dictionary = records[point_key]
		var title: String = record.title if read else "未取得ログ %02d" % (rows.size()+1)
		var row := _entry(str(rows.size()),title,read)
		row["body"] = record.body if read else ""
		rows.append(row)
	return rows

static func _entry(key: String, title: String, collected: bool) -> Dictionary:
	return {"key":key,"title":title,"collected":collected}
