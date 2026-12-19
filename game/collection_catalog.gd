extends RefCounted
## ゲームの定義と収集履歴を、閲覧用の項目に変換する。

const Locale := preload("res://game/localization.gd")
const CombatModules := preload("res://game/combat_modules.gd")
const Targets := preload("res://game/protocol_targets.gd")
const Combat := preload("res://game/combat.gd")
const Campaign := preload("res://game/campaign.gd")

const MODULE_FAMILIES := {
	"blade":"切断刃",
	"scattergun":"散弾銃",
	"electromagnetic":"電磁砲",
	"phase_lance":"位相槍",
	"armor_cut":"繊維装甲",
	"armor_impact":"緩衝装甲",
	"armor_bullet":"積層装甲",
	"armor_cyber":"遮断装甲",
	"armor":"複合装甲",
	"drive":"駆動系",
	"reinforcement":"補強セル",
	"control_memory":"制御メモリ",
	"repair_code":"修復コード",
	"cleanse":"状態解除",
	"shield":"遮断符",
	"interference":"干渉器",
	"unclassified":"未分類",
}

const SERIES_ORDER := ["","burn","shock","virus","delay"]
const MODEL_ORDER := ["standard","wild","hunger"]
const INTERFERENCE_ORDER := ["amplifier","stabilizer","interference"]

const FieldEncounters := preload("res://game/field_encounters.gd")

## 図鑑と編成で使う分類IDと表示名を定義順で返す。
static func module_family_names(data: Dictionary) -> Dictionary:
	var names := {}
	var weapons: Dictionary = data.get("weapon_families",{})
	for family: String in weapons:
		names[family] = weapons[family].label
	names.merge(MODULE_FAMILIES)
	return names

## item の定義が names に無い場合は未分類とする。
static func module_family(item: Dictionary, names: Dictionary) -> String:
	var family: String = item.get("catalog_family","")
	# 表示上だけ統合し、報酬の候補を分ける元の分類は変えない。
	if family in INTERFERENCE_ORDER:
		family = "interference"
	return family if names.has(family) else "unclassified"

## モジュールは合成数に関係なく、図鑑用に定義された系統ごとに並べる。
static func modules(data: Dictionary, collected: Dictionary, preview := false) -> Array[Dictionary]:
	var names := module_family_names(data)
	var groups := {}
	for family: String in names:
		groups[family] = []
	var definition_indexes := {}
	var item_keys: Array = data.items.keys()
	for index in item_keys.size():
		definition_indexes[item_keys[index]] = index
	var position := 0
	for key: String in item_keys:
		var item: Dictionary = data.items[key]
		var family := module_family(item,names)
		var row := _entry(key,item.name,preview or collected.has(key))
		row["family"] = family
		row["family_label"] = names[family]
		row["series_order"] = _module_series_order(data,item)
		row["definition_order"] = position
		var base: String = item.get("catalog_base",key)
		row["variant_base_order"] = int(definition_indexes.get(base,position))
		row["variant_base_series"] = int(_module_series_order(data,data.items.get(base,item)) / MODEL_ORDER.size())
		row["subfamily_order"] = maxi(0,INTERFERENCE_ORDER.find(item.get("catalog_family","")))
		position += 1
		groups[family].append(row)
	var rows: Array[Dictionary] = []
	for family: String in groups:
		groups[family].sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			if a.subfamily_order != b.subfamily_order:
				return a.subfamily_order < b.subfamily_order
			if family in ["interference","drive","reinforcement","repair_code","cleanse"]:
				if a.variant_base_series != b.variant_base_series:
					return a.variant_base_series < b.variant_base_series
				if a.variant_base_order != b.variant_base_order:
					return a.variant_base_order < b.variant_base_order
				return a.definition_order < b.definition_order
			return a.definition_order < b.definition_order if a.series_order == b.series_order else a.series_order < b.series_order)
		rows.append_array(groups[family])
	return rows

static func _module_series_order(data: Dictionary, item: Dictionary) -> int:
	var status: String = item.get("effect",item.get("resistance",""))
	if item.kind == "skill" and not item.has("support"):
		var definition: Dictionary = data.skills.get(item.get("value",""),{})
		if definition.get("effect") in ["cleanse","shield"]:
			status = definition.get("status","")
	var series := maxi(0,SERIES_ORDER.find(status))
	var tier := MODEL_ORDER.find(item.get("weapon_model",""))
	if item.get("armor_model","") == "hunger":
		tier = MODEL_ORDER.find("hunger")
	if tier < 0:
		# 無銘を、重装・強化版などの状態によらない派生よりも先に置く。
		tier = int(String(item.name).contains(" - "))
	return series * MODEL_ORDER.size() + tier

## 表示用の分類・系列順を返す。画面側の個体IDや報酬インデックスは変更しない。
static func module_positions(data: Dictionary) -> Dictionary:
	var positions := {}
	var rows := modules(data,{})
	for index in rows.size():
		positions[rows[index].key] = index
	return positions

## プロトコルの対象を、何を基準に選ぶかで分類する。
static func protocols(_data: Dictionary, collected: Dictionary, preview := false) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key: String in Targets.definitions():
		var item: Dictionary = Targets.definitions()[key]
		rows.append(_condition_entry(key,item.family,item.group,item.title,collected,preview))
	return rows

## トリガーは発動条件を並べ、行動は収集対象に含めない。
static func triggers(data: Dictionary, collected: Dictionary, preview := false) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key: String in Combat.trigger_conditions():
		if key == Combat.LOW_HP_TRIGGER:
			rows.append(_condition_entry(key,"ally_hp",Locale.text("味方：HP"),Locale.text("%d%% 未満になった瞬間") % int(data.trigger_hp_percent),collected,preview))
		else:
			var down := key == Combat.DOWN_TRIGGER
			var title := Locale.text("戦闘不能になった瞬間") if down else Locale.text("%sが付いた瞬間") % Locale.text(Combat.TRIGGER_STATUS_NAMES[Combat.TRIGGER_STATUSES[key]])
			rows.append(_condition_entry(key,"ally_down" if down else "ally_state",Locale.text("味方：戦闘不能") if down else Locale.text("味方：状態"),title,collected,preview))
	return rows

static func _condition_entry(key: String, family: String, label: String, title: String, collected: Dictionary, preview: bool) -> Dictionary:
	var row := _entry(key,title,preview or collected.has(key))
	row["family"] = family
	row["family_label"] = label
	return row

## 未読のログは題名と本文を伏せ、設定順の番号だけを出す。
static func logs(data: Dictionary, collected: Dictionary, preview := false) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var records: Dictionary = data.get("campaign",{}).get("field_logs",{})
	for point_key: String in records:
		var xy := point_key.split(",")
		var read := preview or collected.has(Vector2i(int(xy[0]),int(xy[1])))
		var record: Dictionary = records[point_key]
		var title: String = record.title if read else Locale.text("未取得ログ %02d") % (rows.size()+1)
		var row := _entry(str(rows.size()),title,read)
		row["body"] = record.body if read else ""
		rows.append(row)
	return rows

static func _entry(key: String, title: String, collected: bool) -> Dictionary:
	return {"key":key,"title":title,"collected":collected}

const UNIT_FAMILIES := {"unit":"ユニット","faction":"生存者","machine":"機械","ai":"AI"}
const NAMED_TRAITS := {
	"relay":"ブロック間の通路を封鎖",
	"optional":"区画内を守る独立戦力",
	"probe":"制限解除に関わる中枢のAI",
	"final":"文明維持の判断を継承するシステム",
	"capstone":"特定ユニットの最終スキルを解放",
	"rematch":"リミッター解除後の強化個体",
}

## 座標付きの交戦名が付いた敵を、通常個体と再戦から区別する。
static func site_unit_key(coordinate: String, kind: String) -> String:
	return ("rematch_" if kind == "rematch" else "site_") + coordinate.replace(",","_")

## 味方の加入と敵の撃破を、分類ごとの図鑑にまとめる。
static func units(data: Dictionary, recruited: Array, defeated: Dictionary, capstones: Dictionary, preview := false, levels := {}, defeated_forms := {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var missing := {}
	for key: String in data.characters:
		var definition: Dictionary = data.characters[key]
		var joined := preview or key in recruited
		var row := _unit_entry("unit_" + key,"unit",definition.name,joined,missing)
		if joined:
			row.crest = key
			row.intro = definition.get("intro",definition.call)
			row.level = 1
			row.stats = _base_unit_stats(definition,row.level)
			if preview:
				var blocks: Array = data.get("campaign",{}).get("blocks",[])
				row.final_level = int(blocks.back().level_cap) if not blocks.is_empty() else int(data.progression.level_cap)
				row.final_stats = _base_unit_stats(definition,row.final_level)
			row.skill = data.skills.get(definition.skill,{}).get("name",Locale.text("なし"))
			var rules: Dictionary = data.get("campaign",{})
			row.level_passive = rules.get("level_passives",{}).get(key,{}).duplicate()
			row.key_passive = rules.get("capstones",{}).get(key,{}).duplicate()
			row.level_passive["learned"] = preview or int(levels.get(key,1)) >= 20
			row.key_passive["learned"] = preview or capstones.has(key)
		rows.append(row)
	var campaign: Dictionary = data.get("campaign",{})
	for key: String in data.enemies:
		if not campaign.is_empty() and key in ["ai","inheritance"]:
			continue
		var definition: Dictionary = data.enemies[key]
		if definition.has("catalog_parent"):
			continue
		var family: String = definition.get("catalog_family","machine" if definition.get("machine",true) else "faction")
		var row := _enemy_unit(data,"enemy_" + key,key,family,definition.name,{},defeated,missing,preview,defeated_forms)
		rows.append(row)
	for area in ["site_index","exterior_bosses","rematch_index"]:
		var sites: Dictionary = campaign.get(area,{})
		for point: String in sites:
			var site: Dictionary = sites[point]
			var row := _enemy_unit(data,site_unit_key(point,str(site.kind)),site.group[0],"ai",site.name,site,defeated,missing,preview,defeated_forms)
			rows.append(row)
	return rows

static func _base_unit_stats(definition: Dictionary, level: int) -> Dictionary:
	var values := {}
	for stat: String in Combat.UNIT_STAT_KEYS:
		values[stat] = mini(Combat.grown_unit_stat(definition,stat,level),Combat.UNIT_STAT_MAX)
	return values

static func _unit_entry(key: String, family: String, title: String, known: bool, missing: Dictionary) -> Dictionary:
	if not known:
		missing[family] = int(missing.get(family,0)) + 1
		title = "%s %02d" % [Locale.text("未加入") if family == "unit" else Locale.text("未撃破"),missing[family]]
	var row := _entry(key,title,known)
	row.family = family
	row.family_label = UNIT_FAMILIES[family]
	return row

static func _enemy_unit(data: Dictionary, id: String, key: String, family: String, title: String,
		site: Dictionary, defeated: Dictionary, missing: Dictionary, preview: bool, forms: Dictionary) -> Dictionary:
	var row := _unit_entry(id,family,title,preview or defeated.has(id),missing)
	if row.collected:
		var definition: Dictionary = data.enemies[key]
		row.crest = key if site.is_empty() else id
		row.base_key = key
		row.limit = site.get("kind","") == "rematch"
		row.required_ai_visual = int(site.get("stage",0)) in [1,2,3,4] or (row.limit and key != "guard")
		row.forms = forms.get(id,[]).duplicate(true)
		row.intro = site.get("intro",definition.get("intro",Locale.text("廃墟に残る自律戦力")))
		row.variant_profile = site.is_empty() and definition.get("catalog_has_variants",false)
		row.attack = CombatModules.ATTRIBUTES.get(site.get("attack_attribute",definition.get("attack_attribute","")),Locale.text("なし"))
		row.defense = CombatModules.ATTRIBUTES.get(definition.get("armor_attribute",""),Locale.text("なし"))
		row.trait = site.get("trait",NAMED_TRAITS.get(site.get("kind",""),definition.get("trait",Locale.text("標準個体"))))
		var rules: Dictionary = definition.get("field_tactics",{}) if site.is_empty() else FieldEncounters.named(site,_site_block(data,site))
		row.catalog_form = Combat.enemy_identity_form({
			"attack_attribute":site.get("attack_attribute",definition.get("attack_attribute","")),
			"attack_status":site.get("attack_status",""),"armor_attribute":definition.get("armor_attribute",""),
			"resistances":site.get("resistances",[]),"tactics":rules})
		row.actions_per_round = Combat.actions_per_round({"tactics":rules})
		var tactics := FieldEncounters.traits(rules)
		if not tactics.is_empty():
			row.trait = Locale.text(row.trait) + " · " + tactics
	return row


static func _site_block(data: Dictionary, site: Dictionary) -> int:
	var coordinate: Array = site.get("at",[])
	if coordinate.size() != 2:
		return 4
	var point := Vector2i(int(coordinate[0]),int(coordinate[1]))
	return int(data.get("campaign",{}).get("exterior_tiles",{}).get(point,Campaign.block_number(point)))
