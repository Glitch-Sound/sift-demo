extends RefCounted
const Locale := preload("res://game/localization.gd")
const Combat := preload("res://game/combat.gd")
## 試遊データを読み込み、起動前に設定の整合を検査する。

const Modules := preload("res://game/combat_modules.gd")
const Formation := preload("res://game/battle_formation.gd")
const Capacity := preload("res://game/capacity.gd")
const PATH := "res://data/tuning.json"
const CAMPAIGN_PATH := "res://data/campaign.json"
const Campaign := preload("res://game/campaign.gd")
const UNIT_STATS := {"hp":1,"attack":0,"armor":0,"speed":0,"cyb":0}
const NUMBERS := {
	"seed": 0, "capacity": 1, "recruit_capacity_bonus": 1, "max_party": 1, "base_maintenance": 1, "maintenance_per_capacity": 1,
	"base_storage": 0, "storage_per_capacity": 1,
	"reveal_radius": 1, "move_cost": 1,
	"debris_cost": 1, "door_cost": 1, "recovery_cost": 1, "recovery_hp": 1,
	"base_slots": 1, "base_trigger_slots": 0, "trigger_hp_percent": 1, "guard_reduction": 0, "low_hp_percent": 1,
}

## path の JSON を読み、成功時は data、失敗時は error に理由を返す。
static func read(path := PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": Locale.text("調整ファイルを開けない: ") + path}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"error": Locale.text("%d 行目: %s") % [json.get_error_line(), json.get_error_message()]}
	if not json.data is Dictionary:
		return {"error": Locale.text("調整ファイルの先頭はオブジェクトにする")}
	_upgrade_gear(json.data)
	_upgrade_tactics(json.data)
	_upgrade_budget(json.data)
	_upgrade_unit_growth(json.data)
	var error := _validate(json.data)
	if error.is_empty() and json.data.has("initial_budgets"):
		for key in json.data.initial_budgets:
			json.data.initial_budgets[key] = int(json.data.initial_budgets[key])
	return {"data": json.data, "error": error}

## 基本設定とブロック設定を読み、4ブロック版の開始状態を返す。
static func read_campaign(base_path := PATH, campaign_path := CAMPAIGN_PATH) -> Dictionary:
	var base := read(base_path)
	if not base.get("error","").is_empty():
		return base
	if not FileAccess.file_exists(campaign_path):
		return {"error":Locale.text("ブロック設定を開けない: ") + campaign_path}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(campaign_path)) != OK:
		return {"error":Locale.text("ブロック設定の%d行目: %s") % [parser.get_error_line(),parser.get_error_message()]}
	var result := Campaign.compose(base.data,parser.data)
	if not result.get("error","").is_empty():
		return result
	var issue := _validate(result.data)
	return result if issue.is_empty() else {"error":issue}

static func _upgrade_unit_growth(config: Dictionary) -> void:
	if not config.has("progression"):
		config.progression = {"level_cap":1,"xp_per_win":1,"xp_by_level":[],"capacity_per_level":0}
	var progression: Variant = config.progression
	if progression is Dictionary and not progression.has("xp_by_level") \
			and _numeric_fields(progression,{"level_cap":1,"xp_first":1,"xp_increment":0}) and progression.level_cap <= 1000:
		var thresholds := []
		for level in int(progression.level_cap) - 1:
			thresholds.append(int(progression.xp_first) + level * int(progression.xp_increment))
		progression.xp_by_level = thresholds
	if not config.has("reliability"):
		config.reliability = {"weapon":100,"enemy":100,"attack_skill":100,"heal":100,"guard":100,"dry_round_limit":3}
	for section in ["characters","enemies"]:
		if not config.get(section) is Dictionary:
			continue
		for actor in config[section].values():
			if not actor is Dictionary:
				continue
			if not actor.has("cyb"):
				actor.cyb = 0
			if section == "characters" and not actor.has("growth"):
				actor.growth = {"hp":0,"attack":0,"armor":0,"speed":0,"cyb":0}

static func _upgrade_gear(config: Dictionary) -> void:
	var items: Variant = config.get("items")
	if items is Dictionary:
		for item in items.values():
			if item is Dictionary and item.get("kind") in ["weapon","armor"]:
				item.kind = "gear"
	var enemies: Variant = config.get("enemies")
	if enemies is Dictionary:
		for enemy in enemies.values():
			if enemy is Dictionary and enemy.has("weapon") and not enemy.has("attack_power"):
				enemy.attack_power = enemy.weapon
				enemy.erase("weapon")

static func _upgrade_tactics(config: Dictionary) -> void:
	if config.has("base_actions"):
		if not config.has("base_trigger_slots"):
			config.base_trigger_slots = 0
		if not config.has("trigger_hp_percent"):
			config.trigger_hp_percent = 50
		config.erase("base_actions")
	var items: Variant = config.get("items")
	if items is Dictionary:
		for item in items.values():
			if item is Dictionary and item.get("kind") == "actions" and item.get("stat") == "actions":
				item.kind = "triggers"
				item.stat = "triggers"
				if item.get("name") == "並列コア":
					item.name = "トリガーメモリ"

# デモの保存形式とは別に、旧版の調整JSONの予算キーを受け入れる。
static func _upgrade_budget(config: Dictionary) -> void:
	var budget: Variant = config.get("initial_budgets")
	if not budget is Dictionary or not _integer(config.get("capacity"),1):
		return
	var modules: Variant = budget.get("modules")
	if budget.has("hardware"):
		var tactical: Variant = budget.get("tactical",budget.get("protocol_actions"))
		if tactical == null and _integer(budget.get("slots"),0) and _integer(budget.get("actions"),0):
			tactical = int(budget.slots)+int(budget.actions)
		var values := [budget.get("components"),budget.get("skill"),tactical,budget.get("addon",0)]
		if not values.all(func(value): return _integer(value,0)):
			return
		modules = int(values[0])+int(values[1])+int(values[2])+int(values[3])
	if not _integer(modules,0):
		return
	var merged := {}
	for key in Capacity.CATEGORIES:
		if not _integer(budget.get(key),0):
			return
		merged[key] = int(budget[key])
	merged.storage += int(modules)
	config.initial_budgets = Capacity.fill_budget(merged,int(config.capacity))

static func _integer(value: Variant, minimum: int) -> bool:
	return (value is float or value is int) and value >= minimum and value <= 2147483647 and value == floor(value)

static func _validate_compute(options: Variant, facility_count: int) -> String:
	if not options is Dictionary or not _numeric_fields(options,{"max_amount":1,"initial_goal":1,
			"facility_increment":0,"intake_cycles":1,"enemy_drop_percent":0,"enemy_amount":1,
			"chest_drop_percent":0,"chest_amount":1,"max_reserve_loss":1}):
		return Locale.text("演算資源の上限、目標、周期、ドロップと損失の整数設定を確認する")
	if options.enemy_drop_percent > 100 or options.chest_drop_percent > 100:
		return Locale.text("演算資源のドロップ率は100%まで")
	if int(options.initial_goal) + maxi(0,facility_count-1) * int(options.facility_increment) > int(options.max_amount):
		return Locale.text("全ノードを接続したときの演算資源の目標は上限以下にする")
	return ""

static func _numeric_fields(record: Dictionary, fields: Dictionary) -> bool:
	for field in fields:
		if not _integer(record.get(field), fields[field]):
			return false
	return true

static func _refs(values: Variant, options: Dictionary, minimum := 1) -> bool:
	if not values is Array or values.size() < minimum:
		return false
	for key in values:
		if not key is String or not options.has(key):
			return false
	return true

static func _validate(data: Dictionary) -> String:
	if not _numeric_fields(data, NUMBERS):
		return Locale.text("シード、容量または行動費の整数設定を確認する")
	for key in ["initial_maintenance_allocation","initial_storage_allocation"]:
		if not data.has("initial_budgets") and data.has(key) and not _integer(data[key],0):
			return Locale.text("旧形式の初期配分を確認する")
	if not _integer(data.get("boss_min_party",1),1) or int(data.get("boss_min_party",1)) > int(data.max_party):
		return Locale.text("最終AIの最低稼働数は1以上、最大編成数以下にする")
	if data.max_party > Formation.ALLY_LIMIT or data.low_hp_percent > 100 or data.trigger_hp_percent > 100:
		return Locale.text("最大編成は3人、回復対象の閾値は100%まで")
	if not _seconds(data.get("normal_battle_seconds")) or not _seconds(data.get("fast_battle_seconds")):
		return Locale.text("戦闘の表示間隔は正の秒数にする")
	for section in ["facilities","chests","characters","skills","items","enemies","field_heal"]:
		if not data.get(section) is Dictionary:
			return section + Locale.text(" の定義がない")
	if not data.get("guard_posts",{}) is Dictionary:
		return Locale.text("警備機の配置を確認する")
	var fusion: Variant = data.get("fusion",{})
	if not fusion is Dictionary:
		return Locale.text("モジュール合成の調整値を確認する")
	if data.has("fusion"):
		var costs: Variant = fusion.get("energy_costs")
		if not costs is Array or costs.size() != 3 or not _numeric_fields(fusion,{"power_step":1}):
			return Locale.text("合成の費用と強化量を確認する")
		var previous := 0
		for cost in costs:
			if not _integer(cost,previous+1):
				return Locale.text("合成の費用は回数ごとに増やす")
			previous = int(cost)
	var progression: Variant = data.get("progression")
	var reliability: Variant = data.get("reliability")
	if not progression is Dictionary or not _numeric_fields(progression,{"level_cap":1,"xp_per_win":1,"capacity_per_level":0}) or progression.level_cap > 1000:
		return Locale.text("レベル上限、経験値と容量増加の設定を確認する")
	var thresholds: Variant = progression.get("xp_by_level")
	if not thresholds is Array or thresholds.size() != int(progression.level_cap)-1 \
			or thresholds.any(func(amount): return not _integer(amount,1)):
		return Locale.text("必要経験値はLv1から上限の手前まで正の整数で指定する")
	if not reliability is Dictionary or not _numeric_fields(reliability,{"weapon":0,"enemy":0,"attack_skill":0,"heal":0,"guard":0,"dry_round_limit":2}):
		return Locale.text("基礎成功率の設定を確認する")
	for key in ["weapon","enemy","attack_skill","heal","guard"]:
		if reliability[key] > 100:
			return Locale.text("基礎成功率は100以下にする")
	if int(data.capacity) + maxi(0,data.characters.size()-1)*int(data.recruit_capacity_bonus) + data.characters.size()*(int(progression.level_cap)-1)*int(progression.capacity_per_level) > 2147483647:
		return Locale.text("加入後の総容量は整数設定の上限以下にする")
	var module_drops: Variant = data.get("module_drops")
	if not module_drops is Dictionary or not _numeric_fields(module_drops,{"one_percent":0,"two_percent":0}) \
		or module_drops.one_percent + module_drops.two_percent > 100:
		return Locale.text("戦闘のモジュールドロップ率は0以上で合計100%まで")
	var compute_issue := _validate_compute(data.get("compute"),1 if data.has("campaign") else data.facilities.size())
	if not compute_issue.is_empty():
		return compute_issue
	for section in ["map","starting_items","regions","boss_group"]:
		if not data.get(section) is Array or data[section].is_empty():
			return section + Locale.text(" を空にできない")
	if not _numeric_fields(data.field_heal, {"power":1,"cost":1}):
		return Locale.text("回復の威力と消費を確認する")
	for skill in data.skills.values():
		if not skill is Dictionary or not skill.get("name") is String or skill.get("effect") not in ["attack","heal","revive","cleanse"] or not _numeric_fields(skill, {"power":1,"cost":0}):
			return Locale.text("スキルの定義を確認する")
		if skill.has("restore_hp") and (not skill.restore_hp is bool or skill.effect != "cleanse"):
			return Locale.text("解除後のHP回復を確認する")
		if skill.has("status") and (skill.effect != "cleanse" or not Modules.STATUS_NAMES.has(skill.status)):
			return Locale.text("専用の状態解除は対応する状態を指定する")
		if (skill.effect in ["heal","revive","cleanse"] and skill.cost < 1) or (skill.effect == "attack" and skill.cost != 0):
			return Locale.text("回復、状態解除、蘇生のエネルギー消費を確認する")
	var blocks: Array = data.get("campaign",{}).get("blocks",[])
	var final_level := int(progression.level_cap) if blocks.is_empty() else int(blocks.back().level_cap)
	for character in data.characters.values():
		if not _actor(character) or not _numeric_fields(character, {"cost":1,"skill_cost":0}) or not character.get("call") is String or (character.get("skill") != "" and not data.skills.has(character.get("skill"))):
			return Locale.text("キャラの能力または固有スキルを確認する")
		if not _growth(character.get("growth"),character,final_level):
			return Locale.text("ユニット別の5能力の成長率を確認する")
		if character.has("late_growth"):
			var late: Variant = character.late_growth
			if not late is Dictionary or not _integer(late.get("after_level"),1) \
					or int(late.after_level) >= final_level or not _growth(late.get("rates"),character,final_level):
				return Locale.text("後半の成長開始レベルと5能力の成長率を確認する")
		if character.skill.is_empty() and character.skill_cost != 0:
			return Locale.text("固有スキルがないユニットのスキル容量は0にする")
	if not data.characters.has("sift"):
		return Locale.text("初期キャラ sift が必要")
	for enemy in data.enemies.values():
		if not _actor(enemy) or not _numeric_fields(enemy, {"attack_power":1}):
			return Locale.text("敵の能力を確認する")
		if enemy.has("footprint"):
			var size: Variant = enemy.footprint
			if not size is Array or size.size() != 2 or not _integer(size[0],1) or not _integer(size[1],1) \
					or size[0] > Formation.ENEMY_SIZE.x or size[1] > Formation.ENEMY_SIZE.y or size[0] * size[1] < 4:
				return Locale.text("敵の占有範囲は盤面内の4マス以上にする")
	var control: Variant = data.get("cyb_rules",Combat.DEFAULT_CYB_RULES)
	if not control is Dictionary:
		return Locale.text("CYBの補正を設定する")
	for key in ["status_base","support_base","effect_gain"]:
		if not _percent(control.get(key),100.0):
			return Locale.text("CYBの発動率の設定は0〜100とする")
	for key in ["damage_gain","heal_gain","disadvantage_relief"]:
		if not _percent(control.get(key),0.1):
			return Locale.text("CYBの効果量と相性の補正は0〜0.1とする")
	var retreat: Variant = data.get("retreat",{})
	if not retreat is Dictionary or not _percent(retreat.get("base_percent",75),100.0) \
			or not _percent(retreat.get("spd_percent_per_point",0.15),1.0):
		return Locale.text("逃走率とSPD補正を確認する")
	if not _seconds(data.get("patrol_opening_seconds",4.0)):
		return Locale.text("強敵戦の開始猶予を確認する")
	var module_rules: Variant = data.get("combat_modules",{})
	if not module_rules is Dictionary:
		return Locale.text("戦闘モジュールの調整を確認する")
	if not module_rules.is_empty():
		var rates: Variant = module_rules.get("weapon_rates")
		var statuses: Variant = module_rules.get("statuses")
		if not rates is Dictionary or not statuses is Dictionary or not _percent(module_rules.get("disadvantage"),1.0) \
					or not _percent(module_rules.get("advantage"),4.0) or module_rules.advantage < 1.0:
			return Locale.text("武器分類、属性倍率と追加効果の調整を確認する")
		for rate in rates.values():
			if not _integer(rate,0) or rate > 100:
				return Locale.text("武器分類の基礎発動率は0から100までにする")
		for key in Modules.EFFECTS:
			var status: Variant = statuses.get(key)
			if not status is Dictionary or not _numeric_fields(status,{"amount":1,"maximum":1}) or status.amount > status.maximum or status.maximum > 99:
				return Locale.text("各状態の効果量と上限を確認する")
			if key in ["virus","delay"] and (not _numeric_fields(status,{"secondary":1,"secondary_maximum":1}) \
					or status.secondary > status.secondary_maximum or status.secondary_maximum > 100):
				return Locale.text("感染と遅延の追加補正と上限を確認する")
	for key: String in ["protocol_basic_drop_percent","protocol_analysis_drop_percent","protocol_special_drop_percent"]:
		if not _integer(data.get(key),0) or int(data[key]) > 100:
			return Locale.text("プロトコルの取得率は0から100までにする")
	var item_stats := {"gear":["power","hp","attack","armor","speed","cyb","accuracy"],"stat":["hp","attack","armor","speed","cyb"],
		"slots":["slots"],"triggers":["triggers"],"skill":["skill"]}
	for item in data.items.values():
		if not item is Dictionary or not item.get("name") is String or not _integer(item.get("cost"), 1):
			return Locale.text("モジュールの名称と容量を確認する")
		var kind: Variant = item.get("kind")
		if not item_stats.has(kind) or item.get("stat") not in item_stats[kind]:
			return Locale.text("モジュールの種別と効果先を確認する")
		if item.has("weapon"):
			var weapon: Variant = item.weapon
			if kind != "gear" or item.stat != "power" or not weapon is Dictionary or weapon.get("attribute") not in Modules.ATTRIBUTES \
					or not _numeric_fields(weapon,{"hits":1}) or not _integer(weapon.get("reach",0),0) or int(weapon.get("reach",0)) > 12 or weapon.hits > 8 \
					or weapon.get("pattern","") not in ["","row","column"] \
					or not module_rules.get("weapon_rates",{}).has(item.get("catalog_family")) \
					or (item.get("effect","") != "" and item.effect not in Modules.EFFECTS):
				return Locale.text("武器の属性、範囲、回数、分類と効果を確認する")
		if item.has("armor_attribute"):
			if kind != "gear" or item.stat != "armor" or item.armor_attribute not in Modules.ATTRIBUTES \
					or (item.get("resistance","") != "" and item.resistance not in Modules.EFFECTS):
				return Locale.text("防具の対属性と耐性を確認する")
		if item.has("support"):
			var action: Variant = item.support
			if kind != "skill" or not action is Dictionary or action.get("stat") not in ["attack","armor","speed","cyb"] \
					or not _integer(action.get("duration"),1) or not action.get("label") is String \
					or not _integer(item.get("amount"),-100) or item.amount == 0 or item.amount > 100:
				return Locale.text("サポートの対象能力、期間と効果量を確認する")
		elif kind == "skill" and not data.skills.has(item.get("value")):
			return Locale.text("モジュールスキルの参照先がない")
		if item.has("attack_hit_penalty"):
			var increases_atk: bool = (kind == "stat" and item.stat == "attack") or (item.has("support") and item.support.stat == "attack" and int(item.amount) > 0)
			if not increases_atk or not _integer(item.attack_hit_penalty,1) or int(item.attack_hit_penalty) > 100:
				return Locale.text("攻撃の命中補正を確認する")
		if item.stat == "accuracy" and (not _integer(item.get("value"),1) or int(item.value) > 15):
			return Locale.text("武器成功率補正は1から15までにする")
		if kind != "skill" and not _integer(item.get("value"), 1):
			return Locale.text("モジュールの効果は正の整数にする")
	for key in data.characters:
		var starter: Variant = data.characters[key].get("starting_weapon","")
		if not starter is String:
			return Locale.text("加入時の初期武器を確認する")
		if not starter.is_empty():
			var definition: Dictionary = data.items.get(starter,{})
			if key == "sift" or definition.get("kind") != "gear" or definition.get("stat") != "power" \
					or int(definition.cost) > int(data.recruit_capacity_bonus):
				return Locale.text("加入時の初期武器をモジュールの増加予算に収める")
	var inventory: Array = []
	var reserves := 0
	var gear_count := 0
	for item in data.starting_items:
		if not item is Dictionary or not data.items.has(item.get("item")) or item.get("owner") not in ["sift",""]:
			return Locale.text("初期モジュールの参照先と採用先を確認する")
		inventory.append({"key":item.item,"owner":item.owner})
		if item.owner.is_empty():
			reserves += 1
			continue
		var definition: Dictionary = data.items[item.item]
		if definition.kind == "gear":
			gear_count += 1
			if gear_count > Capacity.GEAR_SLOTS:
				return Locale.text("初期ギアが共通枠の上限を超える")
	var starting_amounts := Capacity.distribute(data,["sift"],inventory,0)
	if data.has("initial_budgets") and not data.initial_budgets is Dictionary:
		return Locale.text("初期予算をオブジェクトで指定する")
	if not _refs(data.boss_group, data.enemies) or not data.boss_group.has("ai"):
		return Locale.text("最終戦の敵と ai の指定を確認する")
	if not _enemy_group_fits(data.boss_group,data.enemies):
		return Locale.text("最終戦の敵は配置マス数以下にする")
	var previous_x := -1
	for region in data.regions:
		if not region is Dictionary or not region.get("name") is String or not _integer(region.get("min_x"), 0):
			return Locale.text("地域の名前と開始座標を確認する")
		var chance: Variant = region.get("chance")
		if (not chance is float and not chance is int) or chance < 0 or chance > 1:
			return Locale.text("遭遇率は0以上1以下にする")
		if ((previous_x < 0 and region.min_x != 0) or region.min_x <= previous_x
				or not region.get("groups") is Array or region.groups.is_empty()
				or not _refs(region.get("drops"), data.items)):
			return Locale.text("地域の順序、遭遇グループ、報酬表を確認する")
		for group in region.groups:
			if not _refs(group, data.enemies):
				return Locale.text("遭遇グループの敵が見つからない")
			if not _enemy_group_fits(group,data.enemies):
				return Locale.text("遭遇グループの敵は配置マス数以下にする")
		if region.has("patrol_chance") or region.has("patrol_group"):
			if not _percent(region.get("patrol_chance"),1.0) or not _refs(region.get("patrol_group"),data.enemies) \
					or not _enemy_group_fits(region.patrol_group,data.enemies):
				return Locale.text("強敵の遭遇率と配置を確認する")
		previous_x = int(region.min_x)
	return _map_error(data,starting_amounts,reserves)

static func _enemy_group_fits(group: Array, enemies: Dictionary) -> bool:
	var sizes: Array[Vector2i] = []
	for key in group:
		sizes.append(Formation.enemy_size(enemies[key]))
	return not Formation.enemy_layout(sizes).is_empty()

static func _percent(value: Variant, maximum: float) -> bool:
	return (value is float or value is int) and value >= 0 and value <= maximum

static func _seconds(value: Variant) -> bool:
	return (value is float or value is int) and value > 0.0 and value <= 30.0

static func _actor(value: Variant) -> bool:
	return value is Dictionary and value.get("name") is String and _numeric_fields(value, UNIT_STATS)

static func _growth(rates: Variant, base: Dictionary, level_cap: int) -> bool:
	if not rates is Dictionary or rates.size() != UNIT_STATS.size():
		return false
	for stat in UNIT_STATS:
		var rate: Variant = rates.get(stat)
		if not (rate is float or rate is int) or not is_finite(float(rate)) or rate < 0 or rate > 2147483647 or base[stat] + rate * (level_cap-1) > 2147483647:
			return false
	return true

static func _map_error(data: Dictionary, starting_amounts: Dictionary, reserves: int) -> String:
	var rows: Array = data.map
	if not rows[0] is String or rows[0].is_empty():
		return Locale.text("地図の最初の行が不正")
	var width: int = rows[0].length()
	var starts := 0
	var bosses := 0
	var facilities := 0
	var chests := 0
	var guards := 0
	var guard_posts: Dictionary = data.get("guard_posts",{})
	for y in rows.size():
		if not rows[y] is String or rows[y].length() != width:
			return Locale.text("地図の行幅をそろえる")
		for x in width:
			var tile: String = rows[y][x]
			var key := "%d,%d" % [x,y]
			match tile:
				"B", "F":
					var site: Variant = data.facilities.get(key)
					if not site is Dictionary or not site.get("name") is String:
						return Locale.text("ノード情報がない: ") + key
					if not _integer(site.get("connection_cost"),1):
						return Locale.text("接続容量は正の整数にする: ") + key
					if tile == "B":
						starting_amounts.facility = int(site.connection_cost)
						var budget := Capacity.initial_budget(data,starting_amounts,reserves)
						starting_amounts.storage = Capacity.storage_needed(data,reserves)
						var issue := Capacity.budget_issue(int(data.capacity),budget,starting_amounts)
						if not issue.is_empty():
							return Locale.text("初期予算: ") + issue
						if site.get("recruit") != "":
							return Locale.text("開始ノードの固有キャラは空にする")
						starts += 1
					elif site.get("recruit") != "" and (site.get("recruit") == "sift" or not data.characters.has(site.get("recruit"))):
						return Locale.text("ノードの固有キャラ参照を確認する: ") + key
					facilities += 1
				"C":
					if not _refs(data.chests.get(key), data.items):
						return Locale.text("アーカイブの品が見つからない: ") + key
					chests += 1
				"A":
					bosses += 1
				"G":
					var guard: Variant = guard_posts.get(key)
					if not guard is Dictionary or not data.enemies.has(guard.get("enemy")) or not guard.get("clue") is String or guard.clue.is_empty():
						return Locale.text("警備機の定義を確認する: ") + key
					guards += 1
				"#", ".", "R", "X", "D":
					pass
				_:
					return Locale.text("不明な地図記号: ") + tile
	var expected_bosses: int = data.campaign.site_index.size() if data.has("campaign") else 1
	if starts != 1 or bosses != expected_bosses or facilities != data.facilities.size() or chests != data.chests.size():
		return Locale.text("地図とノード、アーカイブ、最終AIの定義を一致させる")
	if guards != guard_posts.size():
		return Locale.text("地図と警備機の配置を一致させる")
	return ""
