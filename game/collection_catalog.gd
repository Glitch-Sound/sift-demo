extends RefCounted
## ゲームの定義と収集履歴を、閲覧用の項目に変換する。

const Combat := preload("res://game/combat.gd")

const MODULE_FAMILIES := {
	"blade":"切断刃",
	"scattergun":"散弾銃",
	"electromagnetic":"電磁砲",
	"phase_lance":"位相槍",
	"armor":"複合装甲",
	"drive":"駆動系",
	"reinforcement":"補強セル",
	"power":"蓄電器",
	"control_memory":"制御メモリ",
	"repair_code":"修復コード",
	"amplifier":"増幅器",
	"interference":"干渉器",
	"unclassified":"未分類",
}

## モジュールは合成数に関係なく、図鑑用に定義された系統ごとに並べる。
static func modules(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var groups := {}
	for family: String in MODULE_FAMILIES:
		groups[family] = []
	for key: String in data.items:
		var item: Dictionary = data.items[key]
		var family: String = str(item.get("catalog_family",""))
		if not MODULE_FAMILIES.has(family):
			family = "unclassified"
		var row := _entry(key,item.name,collected.has(key))
		row["family"] = family
		row["family_label"] = MODULE_FAMILIES[family]
		groups[family].append(row)
	var rows: Array[Dictionary] = []
	for family: String in groups:
		rows.append_array(groups[family])
	return rows

## プロトコルの対象を、何を基準に選ぶかで分類する。
static func protocols(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key: String in Combat.TARGETS:
		match key:
			"enemy":
				rows.append(_condition_entry(key,"enemy_distance","敵：距離","1番近い",collected))
			"low":
				rows.append(_condition_entry(key,"ally_hp","味方：HP","%d%% 以下" % int(data.low_hp_percent),collected))
			"self":
				rows.append(_condition_entry(key,"self","対象","自身",collected))
			_:
				rows.append(_condition_entry(key,"other","その他",Combat.target_name(key,data),collected))
	return rows

## トリガーは発動条件を並べ、行動は収集対象に含めない。
static func triggers(data: Dictionary, collected: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key: String in Combat.TRIGGER_ACTIONS:
		if key == Combat.LOW_HP_TRIGGER:
			rows.append(_condition_entry(key,"ally_hp","味方：HP","%d%% 未満になった瞬間" % int(data.trigger_hp_percent),collected))
		else:
			rows.append(_condition_entry(key,"other","その他",Combat.trigger_condition_name(data,key),collected))
	return rows

static func _condition_entry(key: String, family: String, label: String, title: String, collected: Dictionary) -> Dictionary:
	var row := _entry(key,title,collected.has(key))
	row["family"] = family
	row["family_label"] = label
	return row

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
