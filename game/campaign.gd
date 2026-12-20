extends RefCounted
## 調整データに4ブロックの地形、経路と進行条件を重ねる。

const Locale := preload("res://game/localization.gd")
const FieldEncounters := preload("res://game/field_encounters.gd")
const Formation := preload("res://game/battle_formation.gd")
const Combat := preload("res://game/combat.gd")
const Modules := preload("res://game/combat_modules.gd")
const Rewards := preload("res://game/reward_pools.gd")

const WEAPON_MODEL_ORDER := ["standard","wild","hunger"]
const ENEMY_STAT_INPUT_MAX := 10000
const BLOCK_SIZE := 25
const SIDE := BLOCK_SIZE * 2
const ORIGINS := [Vector2i.ZERO,Vector2i(BLOCK_SIZE,0),Vector2i(BLOCK_SIZE,BLOCK_SIZE),Vector2i(0,BLOCK_SIZE)]
const LEGACY_WIDTH := BLOCK_SIZE-1
const DIRS := [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]

## 座標の所属ブロックを1から4で返す。範囲外は0。
static func block_number(point: Vector2i) -> int:
	if not _inside(point):
		return 0
	if point.y < BLOCK_SIZE:
		return 1 if point.x < BLOCK_SIZE else 2
	return 4 if point.x < BLOCK_SIZE else 3

## JSONから共通地図と各ブロックの定義を構成する。不正な入力なら理由を返す。
static func compose(base: Dictionary, layout: Variant) -> Dictionary:
	if not layout is Dictionary or not layout.get("blocks") is Array or layout.blocks.size() != 4 \
			or not layout.get("sites") is Array or not layout.get("gates") is Array or not layout.get("xp_after_10") is Array:
		return _error(Locale.text("4ブロック、ボス、ゲート、追加経験値を指定する"))
	var world: Array = []
	# 単独区画の検証用地形を保持し、4ブロック版だけAI・扉・障害物の旧マスを通路にする。
	for y in SIDE:
		world.append("#".repeat(SIDE) if y >= base.map.size() else String(base.map[y]).replace("A",".").replace("D",".").replace("X",".").left(LEGACY_WIDTH).rpad(SIDE,"#"))
	var data := base.duplicate(true)
	for key in data.chests.keys():
		if _parse_key(key).x >= LEGACY_WIDTH:
			data.chests.erase(key)
	var config: Dictionary = layout.duplicate(true)
	var narrative: Variant = config.get("narrative")
	if not narrative is Dictionary or ["inheritance","preserved","destroyed"].any(func(key): return not _story_text(narrative.get(key))):
		return _error(Locale.text("継承システムと2つの結末の本文を指定する"))
	for pair in [["new_units","characters"],["new_items","items"],["new_skills","skills"]]:
		var section: Variant = config.get(pair[0],{} if pair[0] == "new_skills" else null)
		if not section is Dictionary:
			return _error(Locale.text("追加ユニットとモジュールの定義を指定する"))
		for key in section:
			if data[pair[1]].has(key):
				return _error(Locale.text("追加定義の名前が重複: ") + String(key))
			data[pair[1]][key] = section[key]
	var early: Variant = config.get("early_progression")
	if not early is Dictionary or not early.get("xp_before_10") is Array \
			or early.xp_before_10.size() != int(base.progression.level_cap)-1 \
			or early.xp_before_10.any(func(value): return not _int_between(value,1,10000)) \
			or not _int_between(early.get("legacy_xp_per_win"),1,10000) \
			or not _int_between(early.get("sweep_gap"),1,int(base.progression.level_cap)-1):
		return _error(Locale.text("本編序盤の経験値、報酬と区画攻略の到達目安を指定する"))
	for field: String in ["enemy_hp_bonus","enemy_attack_bonus"]:
		var key := "legacy_"+field
		if not _int_between(early.get(key,0),0,ENEMY_STAT_INPUT_MAX):
			return _error(Locale.text("地域の敵能力補正は正数または0"))
		for region: Dictionary in data.regions:
			region[field] = int(early.get(key,0))
	if early.has("module_drops"):
		if not _valid_module_drop_rates(early.module_drops):
			return _error(Locale.text("モジュールドロップ率の合計は100以下"))
		data.module_drops = early.module_drops.duplicate()
	var opening: Variant = early.get("opening_enemies",{})
	if not opening is Dictionary:
		return _error(Locale.text("外周区の通常敵の調整は敵種別ごとに指定する"))
	for key in opening:
		var row: Variant = opening[key]
		if not data.enemies.has(key) or not row is Dictionary \
				or not _int_between(row.get("hp"),1,ENEMY_STAT_INPUT_MAX) \
				or not _int_between(row.get("attack_bonus"),0,ENEMY_STAT_INPUT_MAX):
			return _error(Locale.text("外周区の通常敵に有効なHPと攻撃加算を指定する"))
	var required_balance: Variant = config.get("required_ai_balance",{})
	if not required_balance is Dictionary or (not required_balance.is_empty() and not _required_ai_balance_valid(required_balance)):
		return _error("必須AIの基準レベルと戦闘補正が不正")
	var optional_balance: Variant = config.get("optional_ai_balance",{})
	if not optional_balance is Dictionary or (not optional_balance.is_empty() and (required_balance.is_empty() or not _ai_level_balance_valid(optional_balance,4) or not _decimal_between(optional_balance.get("status_chance_factor"),0.25,0.49))):
		return _error("任意AIの基準レベルと戦闘補正が不正")
	var protection: Variant = config.get("field_protection",{})
	if not protection is Dictionary:
		return _error(Locale.text("通常敵の装甲倍率の定義が不正"))
	for enemy in protection:
		if not data.enemies.has(enemy) or not Modules.ATTRIBUTES.has(data.enemies[enemy].get("armor_attribute","")) \
				or not _decimal_between(protection[enemy],0.25,1.0):
			return _error(Locale.text("通常敵の装甲倍率の定義が不正"))
	var weapon_issue := _compose_weapons(data,config.get("weapon_families"),config.get("weapon_capacity_basis"))
	if not weapon_issue.is_empty():
		return _error(weapon_issue)
	var copy_issue := _module_copy_error(data.items)
	if not copy_issue.is_empty():
		return _error(copy_issue)
	var profile_issue := _battle_profiles(data,config.get("battle_profiles"))
	if not profile_issue.is_empty():
		return _error(profile_issue)
	if config.has("field_encounters") and not FieldEncounters.configure(data,config.field_encounters):
		return _error(Locale.text("通常遭遇の強さ、割合と個体設定を確認する"))
	var revisit: Variant = config.get("released_revisit")
	if not revisit is Dictionary or not _decimal_between(revisit.get("encounter_factor"),0.0,1.0) \
			or not _int_between(revisit.get("enemy_compute"),1,int(base.compute.max_amount)) \
			or not _int_between(revisit.get("archive_compute"),1,int(base.compute.max_amount)):
		return _error("解除後の再訪に有効な遭遇率倍率と演算資源量を指定する")
	var release_archives := {}
	var counts := [0,0,0,0]
	var cap := int(base.progression.level_cap)
	for index in range(4):
		var block: Variant = config.blocks[index]
		if not block is Dictionary or _point(block.get("origin")) != ORIGINS[index] or not block.get("name") is String \
				or String(block.name).is_empty() or not block.get("routes") is Array or block.routes.is_empty():
			return _error(Locale.text("ブロック%dの原点、名称、経路が不正") % (index+1))
		if not _story_text(block.get("intro")) or not _story_text(block.get("question")):
			return _error(Locale.text("ブロック%dの導入と問いを指定する") % (index+1))
		if not _int_between(block.get("level_cap"),cap,99) or (index == 0 and int(block.level_cap) != cap):
			return _error(Locale.text("ブロック%dのレベル上限が不正") % (index+1))
		cap = int(block.level_cap)
		for phase in ["normal","released"]:
			var issue := _profile_error(block.get(phase),data)
			if not issue.is_empty():
				return _error(Locale.text("ブロック%d %s: %s") % [index+1,phase,issue])
			block[phase]["name"] = block.name
		for route in block.routes:
			if not route is Array or route.size() < 2:
				return _error(Locale.text("経路には2点以上が必要"))
			for segment in range(1,route.size()):
				var start := _point(route[segment-1])
				var end := _point(route[segment])
				if not _inside(start) or not _inside(end) or (start.x != end.x and start.y != end.y):
					return _error(Locale.text("経路は地図内の水平・垂直線で指定する"))
				var step := Vector2i(signi(end.x-start.x),signi(end.y-start.y))
				var next := start
				while true:
					if _tile(world,next) == "#":
						_put(world,next,".")
					if next == end:
						break
					next += step
	if layout.xp_after_10.size() != cap-int(base.progression.level_cap) \
			or layout.xp_after_10.any(func(value): return not _int_between(value,1,10000)):
		return _error(Locale.text("追加経験値は、初期上限から最高上限の手前までを指定する"))
	for index in range(4):
		var block: Dictionary = config.blocks[index]
		var terrain_issue := _expand_maze(world,block.get("maze",[]),ORIGINS[index])
		if not terrain_issue.is_empty():
			return _error(Locale.text("ブロック%dの追加通路: %s") % [index+1,terrain_issue])
		for field in ["nodes","archives","released_archives"]:
			if not block.get(field,{}) is Dictionary:
				return _error(Locale.text("ノードとアーカイブは座標つきで指定する"))
			for key in block.get(field,{}):
				var point := _parse_key(key)
				var item: Variant = block[field][key]
				if block_number(point) != index+1 or _tile(world,point) != ".":
					return _error(Locale.text("ノードまたはアーカイブは所属ブロック内の空いた通路に置く: %s") % key)
				if field == "nodes":
					if not item is Dictionary or not item.get("name") is String or not _int_between(item.get("connection_cost"),1,999) or not item.get("recruit") is String or (item.recruit != "" and not data.characters.has(item.recruit)):
						return _error(Locale.text("追加ノードの名称、容量または加入設定が不正: %s") % key)
					data.facilities[key] = item
					_put(world,point,"F")
				elif not _refs(item,data.items):
					return _error(Locale.text("アーカイブのモジュール参照が不正: %s") % key)
				elif field == "archives":
					data.chests[key] = item
					_put(world,point,"C")
				else:
					release_archives[key] = item
	if config.has("guard_firmware") and not _firmware_valid(config.guard_firmware):
		return _error(Locale.text("AIの固有行動の設定が不正"))
	var sites := {}
	var required := {}
	for site in config.sites:
		if site is Dictionary and site.get("kind") == "optional" and not optional_balance.is_empty() and not _ai_matchup_valid(site.get("matchup")):
			return _error("任意AIの属性補正が不正: " + str(site.get("name","")))
		if not site is Dictionary:
			return _error(Locale.text("ボスの設定が不正"))
		var point := _point(site.get("at"))
		var block := block_number(point)
		var kind: Variant = site.get("kind")
		var stage: Variant = site.get("stage")
		for field in ["neutral_damage_factor","neutral_status_chance_factor","status_chance_factor","favored_unexposed_damage_factor"]:
			if site.has(field) and ((kind != "optional" and not _int_between(stage,1,5)) \
				or not _decimal_between(site[field],0.0,1.0)):
				return _error("専用AIの相性・状態補正が不正: " + str(site.get("name","")))
		for field in ["favored_level_curve","favored_level_accuracy_curve","favored_level_status_curve"]:
			if not site.has(field):
				continue
			var curve: Variant = site[field]
			if (kind != "optional" and not _int_between(stage,1,4)) or not curve is Array or curve.size() != 2 \
					or not curve.all(func(factor): return _decimal_between(factor,0.0,1.0)) or float(curve[1]) > float(curve[0]):
				return _error("専用AIのレベル差補正が不正: " + str(site.get("name","")))
		var key := _key(point)
		if block == 0 or _tile(world,point) not in [".","A"] or sites.has(key) or release_archives.has(key) \
				or not site.get("name") is String or not _int_between(stage,0,5) or not _scale(site.get("enemy_scale",1.0)) \
				or not _group_fits(site.get("group"),data.enemies,true) or not _int_between(site.get("min_stage",0),0,4) \
				or not _int_between(site.get("min_party",1),1,int(data.max_party)) \
				or (site.has("reward") and not _refs(site.reward,data.items)) or not _battle_adjustments_valid(site):
			return _error(Locale.text("ボスの座標、戦力、条件を確認する: %s") % key)
		if kind == "optional":
			if int(stage) != 0:
				return _error(Locale.text("寄り道ボスは進行段階を変更しない"))
		else:
			var expected_stage := block if block < 4 else (4 if kind == "probe" else 5)
			if kind != ("relay" if block < 4 else ("probe" if expected_stage == 4 else "final")) \
					or int(stage) != expected_stage or required.has(int(stage)) or int(site.get("min_stage",0)) >= int(stage):
				return _error(Locale.text("必須ボスは継電1〜3、初戦4、最終戦5の順にする"))
			required[int(stage)] = point
		sites[key] = site
		counts[block-1] += 1
		_put(world,point,"A")
	if counts != [6,6,6,6] or required.size() != 5:
		return _error(Locale.text("各ブロックに6体ずつ、必須の戦闘を計5つ置く"))
	var rematches: Variant = config.get("rematches")
	if not rematches is Array or rematches.size() != 4 or data.get("guard_posts",{}).size() != 1:
		return _error(Locale.text("認証ボス3体と警備機の再戦を設定する"))
	var rematch_index := {}
	for i in rematches.size():
		var row: Variant = rematches[i]
		var key: String = _key(required[i+1]) if i < 3 else data.guard_posts.keys()[0]
		if not row is Dictionary or not row.get("name") is String or not _group_fits(row.get("group"),data.enemies,true) \
				or not _scale(row.get("enemy_scale")) or not _refs(row.get("reward"),data.items) or not _battle_adjustments_valid(row):
			return _error(Locale.text("再戦の戦力、経験値または報酬を確認する"))
		row.merge({"kind":"rematch","stage":0,"min_stage":4,"min_party":3},true)
		rematch_index[key] = row
	config["rematch_index"] = rematch_index
	var gates := {}
	for gate in config.gates:
		if not gate is Dictionary:
			return _error(Locale.text("ゲートの定義が不正"))
		var point := _point(gate.get("at"))
		var key := _key(point)
		if not _inside(point) or _tile(world,point) != "." or release_archives.has(key) or gates.has(key) \
				or not _int_between(gate.get("stage"),1,4):
			return _error(Locale.text("ゲートは空いた通路に置き、開通する段階を指定する: %s") % key)
		gates[key] = int(gate.stage)
	if not _block_crossings_valid(world,gates,required):
		return _error(Locale.text("ブロックの境界は手前の必須AIと先の進行ゲート1〜3だけで順に接続する"))
	var relocations: Variant = config.get("relocated_recruits")
	if not relocations is Dictionary:
		return _error(Locale.text("旧区画の加入地点を指定する"))
	for from in relocations:
		var to: Variant = relocations[from]
		if not base.facilities.has(from) or not data.facilities.has(to) or String(base.facilities[from].recruit).is_empty() or not String(data.facilities[to].recruit).is_empty():
			return _error(Locale.text("既存の加入先は空いているノードへ移す"))
		data.facilities[to].recruit = data.facilities[from].recruit
		data.facilities[from].recruit = ""
	var retired: Variant = config.get("retired_legacy_nodes",[])
	if not retired is Array:
		return _error(Locale.text("廃止する旧ノードを指定する"))
	for key in retired:
		var point := _parse_key(key)
		if not _inside(point) or not base.facilities.has(key) or not data.facilities.has(key) \
				or _tile(world,point) != "F" or not String(data.facilities[key].recruit).is_empty():
			return _error(Locale.text("廃止できる旧ノードは開始地点と加入先以外: %s") % key)
		data.facilities.erase(key)
		_put(world,point,".")
	var spacing_error := _node_spacing_issue(world,data.facilities,config.get("minimum_node_steps"))
	if not spacing_error.is_empty():
		return _error(spacing_error)
	var progression_error := _build_extensions(config,data,world,gates,release_archives)
	if not progression_error.is_empty():
		return _error(progression_error)
	var log_issue := _field_log_issue(config,world,gates,release_archives)
	if not log_issue.is_empty():
		return _error(log_issue)
	var reach_gates := gates.duplicate()
	for door in config.exterior_gates:
		reach_gates[_key(door)] = 4
	var side_sites := release_archives.duplicate()
	for key in config.damaged_index:
		side_sites[key] = true
	for door in config.exterior_gates:
		side_sites[_key(door)] = true
	var reach_error := _reachability(world,reach_gates,required,sites,side_sites)
	if not reach_error.is_empty():
		return _error(reach_error)
	var pressure: Variant = config.get("enemy_attack_pressure")
	if not pressure is Dictionary or not _int_between(pressure.get("field_percent"),1,100) \
			or not _int_between(pressure.get("route_percent"),int(pressure.field_percent)+1,150) \
			or not _int_between(pressure.get("fixed_percent"),1,100):
		return _error(Locale.text("本編の通常戦、最短経路、固定戦の攻撃補正を指定する"))
	config["main_route_tiles"] = _main_route_tiles(world,reach_gates,required)
	var approaches: Variant = config.get("safe_approaches")
	if not approaches is Array or approaches.any(func(key): return not _inside(_parse_key(key)) or _tile(world,_parse_key(key)) != "."):
		return _error(Locale.text("安全な加入支線は通路を指定する"))
	var freight_issue := _build_freight_passage(config,world,data)
	if not freight_issue.is_empty():
		return _error(freight_issue)
	config["legacy_extent"] = Vector2i(LEGACY_WIDTH,base.map.size())
	var sampling: Variant = config.get("reward_sampling")
	if not sampling is Dictionary or not _int_between(sampling.get("block_1_low_capacity"),1,999) \
			or not _int_between(sampling.get("block_1_low_percent"),0,100) \
			or not _int_between(sampling.get("battle_any_group_percent"),0,100) \
			or not _int_between(sampling.get("block_1_placed_power_margin"),0,99):
		return _error(Locale.text("ブロック1の低容量と戦闘の報酬抽選率を指定する"))
	data["reward_pools"] = Rewards.build(data.items,data.skills,int(sampling.block_1_low_capacity))
	config["site_index"] = sites
	config["gate_index"] = gates
	config["release_index"] = release_archives
	data["campaign"] = config
	data["map"] = world
	return {"data":data,"error":""}

## 配給ブロックの長距離搬送路からの1歩の設定費。搬送帯の外では0を返す。
static func freight_step_cost(passage: Dictionary, point: Vector2i) -> int:
	if not passage.is_empty() and block_number(point) == 3 and point.x >= int(passage.west_x) and point.x <= int(passage.east_x):
		return int(passage.step_cost)
	return 0

static func _build_freight_passage(config: Dictionary, world: Array, data: Dictionary) -> String:
	var passage: Variant = config.get("freight_passage")
	var walk := int(data.move_cost)
	if not passage is Dictionary or not _int_between(passage.get("west_x"),BLOCK_SIZE+1,SIDE-4) \
			or not _int_between(passage.get("east_x"),int(passage.west_x),SIDE-2) \
			or not _int_between(passage.get("step_cost"),walk+1,99):
		return Locale.text("長距離搬送路の範囲と通常より高い移動費を指定する")
	var origin := _point(passage.get("from"))
	var destination := _point(passage.get("to"))
	if block_number(origin) != 3 or block_number(destination) != 3 or _tile(world,origin) != "F" \
			or _tile(world,destination) != "F" or origin.x <= int(passage.east_x) or destination.x >= int(passage.west_x):
		return Locale.text("長距離搬送路の両側に出発と到着のノードを指定する")
	for key in config.blocks[2].nodes:
		if freight_step_cost(passage,_parse_key(key)) > 0:
			return Locale.text("長距離搬送路の帯内にノードは置けない")
	passage["origin"] = origin
	passage["destination"] = destination
	for phase in ["normal","released"]:
		var default_cost := int(config.blocks[2][phase].get("move_cost",walk))
		var minimum := _freight_route_cost(world,passage,default_cost)
		if minimum < 0:
			return Locale.text("長距離搬送路の両側に通行可能な経路が必要")
		passage[phase+"_cost"] = minimum
	return ""

static func _freight_route_cost(world: Array, passage: Dictionary, default_cost: int) -> int:
	var origin: Vector2i = passage.origin
	var pending: Array[Vector2i] = [origin]
	var distance := {origin:0}
	while not pending.is_empty():
		pending.sort_custom(func(a,b): return int(distance[a]) > int(distance[b]))
		var point: Vector2i = pending.pop_back()
		if point == passage.destination:
			return int(distance[point])
		var step := freight_step_cost(passage,point)
		var next_cost := int(distance[point]) + (default_cost if step == 0 else step)
		for direction: Vector2i in DIRS:
			var next := point + direction
			if block_number(next) != 3 or _tile(world,next) == "#" or next_cost >= int(distance.get(next,2147483647)):
				continue
			distance[next] = next_cost
			if not pending.has(next):
				pending.append(next)
	return -1

static func _expand_maze(world: Array, rows: Variant, origin: Vector2i) -> String:
	var side := BLOCK_SIZE-2
	if not rows is Array or (not rows.is_empty() and rows.size() != side):
		return Locale.text("ブロック境界を除いた行を指定する")
	for y in rows.size():
		var row: Variant = rows[y]
		if not row is String or row.length() != side:
			return Locale.text("ブロック境界を除いた列を指定する")
		for x in side:
			if row[x] == "#":
				continue
			var point := origin+Vector2i(x+1,y+1)
			if row[x] != "." or _tile(world,point) != "#":
				return Locale.text("既存の通路とイベントの地形を保ち、壁だけを通路に変える: ")+_key(point)
			_put(world,point,".")
	return ""

static func _field_log_issue(config: Dictionary, world: Array, gates: Dictionary, release_archives: Dictionary) -> String:
	var logs: Variant = config.get("field_logs")
	if not logs is Dictionary or not _int_between(config.get("field_log_capacity"),1,999):
		return Locale.text("探索ログの地点と容量報酬を指定する")
	for key in logs:
		var point := _parse_key(key)
		var record: Variant = logs[key]
		if not _inside(point) or _key(point) != key or _tile(world,point) != "." or gates.has(key) \
				or release_archives.has(key) or config.damaged_index.has(key) or config.exterior_gates.has(point) \
				or config.get("safe_approaches",[]).has(key):
			return Locale.text("探索ログは既存イベントを避けて通路に置く: ") + String(key)
		if not record is Dictionary or not _story_text(record.get("title")) or not _story_text(record.get("body")):
			return Locale.text("探索ログの題名と本文を指定する: ") + String(key)
	return ""

static func _story_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()

# 単独区画の基準データは保持し、本編にだけ全能力の新配分を適用する。
static func _battle_profiles(data: Dictionary, profiles: Variant) -> String:
	if not profiles is Dictionary:
		return Locale.text("本編用の能力配分を指定する")
	var accuracy: Variant = profiles.get("accuracy")
	if not accuracy is Dictionary or not _int_between(accuracy.get("enemy"),0,100):
		return Locale.text("本編用の敵基礎命中率を指定する")
	data.reliability.enemy = accuracy.enemy
	for section in ["characters","enemies"]:
		var rows: Variant = profiles.get(section)
		if not rows is Dictionary or rows.size() != data[section].size():
			return Locale.text("全個体の能力配分が必要: ") + section
		var limit := Combat.UNIT_STAT_MAX if section == "characters" else ENEMY_STAT_INPUT_MAX
		for key in data[section]:
			var row: Variant = rows.get(key)
			if not row is Dictionary or Combat.UNIT_STAT_KEYS.any(func(stat): return not _int_between(row.get(stat),1 if stat == "hp" else 0,limit)):
				return Locale.text("能力配分が範囲外: ") + key
			var expected := Combat.UNIT_STAT_KEYS.duplicate()
			if section == "characters":
				expected.append("growth")
				if row.has("late_growth"):
					expected.append("late_growth")
			if row.size() != expected.size() or row.keys().any(func(field): return field not in expected):
				return Locale.text("本編用の能力配分に未定義の項目がある: ") + key
			data[section][key].merge(row,true)
	return ""

static func _battle_adjustments_valid(site: Dictionary) -> bool:
	var stats: Variant = site.get("primary",{})
	var resistances: Variant = site.get("resistances",[])
	if not resistances is Array or resistances.any(func(kind): return not Modules.STATUS_NAMES.has(kind)):
		return false
	if site.has("firmware") and not _firmware_valid(site.firmware):
		return false
	if site.has("attack_attribute") and not Modules.ATTRIBUTES.has(site.attack_attribute):
		return false
	if not stats is Dictionary or not _int_between(site.get("xp_bonus",0),0,1000) or site.get("attack_status","") not in ["","burn","shock","virus","delay"]:
		return false
	for key in stats:
		if key not in Combat.UNIT_STAT_KEYS or not _int_between(stats[key],1 if key == "hp" else 0,ENEMY_STAT_INPUT_MAX):
			return false
	return true

static func _firmware_valid(rule: Variant) -> bool:
	if not rule is Dictionary or not rule.get("name") is String or rule.name.is_empty():
		return false
	if rule.get("mode") not in ["retarget","burst","pressure","shield"]:
		return false
	var attribute: Variant = rule.get("attribute","")
	return (attribute == "" or Modules.ATTRIBUTES.has(attribute)) \
		and _int_between(rule.get("below",0),0,95) and _int_between(rule.get("start",2),2,12) \
		and _int_between(rule.get("every",3),2,8) and _int_between(rule.get("power",100),30,120)

static func _node_spacing_issue(world: Array, facilities: Dictionary, minimum: Variant) -> String:
	if not _int_between(minimum,1,SIDE):
		return Locale.text("ノード間隔の最低歩数を指定する")
	var points := {}
	for key in facilities:
		points[_parse_key(key)] = facilities[key].name
	# 通路が解放された後にも近接しないよう、最短歩数には壁だけを障害として扱う。
	for origin: Vector2i in points:
		var open: Array[Vector2i] = [origin]
		var distance := {origin:0}
		var cursor := 0
		while cursor < open.size():
			var point := open[cursor]
			cursor += 1
			var steps := int(distance[point])+1
			if steps >= int(minimum):
				break
			for direction: Vector2i in DIRS:
				var next := point + direction
				if not _inside(next) or _tile(world,next) == "#" or distance.has(next):
					continue
				if points.has(next):
					return Locale.text("ノード間隔が不足: %s → %s は%d歩、最短%d歩が必要") % [points[origin],points[next],steps,int(minimum)]
				distance[next] = steps
				open.append(next)
	return ""

static func _build_extensions(config: Dictionary, data: Dictionary, world: Array, gates: Dictionary, released: Dictionary) -> String:
	var recruitment := [0,0,0,0]
	var nodes := [0,0,0,0]
	var recruits := {"sift":true}
	for key in data.facilities:
		var block := block_number(_parse_key(key))-1
		var unit: String = data.facilities[key].recruit
		nodes[block] += 1
		if not unit.is_empty():
			if recruits.has(unit):
				return Locale.text("加入ユニットが重複: ") + unit
			recruits[unit] = true
			recruitment[block] += 1
	if nodes.any(func(amount): return amount < 1 or amount > 9) or recruitment != [2,3,3,0] or recruits.size() != data.characters.size():
		return Locale.text("各ブロックに1〜9ノード、加入は2、3、3、0体にする")
	if not _int_between(config.get("extra_recruit_capacity"),1,int(data.recruit_capacity_bonus)):
		return Locale.text("追加加入の容量を指定する")
	var passive_ids := {}
	for section: String in ["level_passives","capstones"]:
		var skills: Variant = config.get(section)
		if not skills is Dictionary or skills.size() != recruits.size():
			return Locale.text("各ユニットの習得スキルを指定する: ") + section
		for unit in recruits:
			var passive: Variant = skills.get(unit)
			if not passive is Dictionary or not passive.get("id") is String or String(passive.id).is_empty() \
					or passive_ids.has(passive.id) or not passive.get("name") is String or String(passive.name).is_empty() \
					or not passive.get("detail") is String or String(passive.detail).is_empty():
				return Locale.text("固有パッシブの定義を確認する: ") + String(unit)
			passive_ids[passive.id] = true
	var damaged: Variant = config.get("damaged_archives")
	if not damaged is Dictionary or damaged.is_empty():
		return Locale.text("破損アーカイブを指定する")
	for key in damaged:
		var point := _parse_key(key)
		var row: Variant = damaged[key]
		if not _inside(point) or _tile(world,point) != "." or released.has(key) or not row is Dictionary or not _refs(row.get("items"),data.items) or not _int_between(row.get("energy"),1,999):
			return Locale.text("破損アーカイブの位置と報酬を確認する: ") + String(key)
	var exterior: Variant = config.get("exterior")
	if not exterior is Array or exterior.size() != 9:
		return Locale.text("本編外の9区画を指定する")
	var gap: Variant = config.get("minimum_admin_gate_gap")
	if not _int_between(gap,1,SIDE):
		return Locale.text("管理者入口の最低間隔を指定する")
	var outside := {}
	var bosses := {}
	var entrances := {}
	var transfers := {}
	var assigned := {}
	var counts := [0,0,0]
	var origin := Vector2i.ZERO
	var end := Vector2i(SIDE-1,SIDE-1)
	for row in exterior:
		if not row is Dictionary or not _int_between(row.get("block"),1,3):
			return Locale.text("隠し区画は第1〜第3ブロックに属する")
		var block := int(row.block)
		var door := _point(row.get("door"))
		var key := _key(door)
		if block_number(door) != block or _tile(world,door) != "." or gates.has(key) or damaged.has(key) or released.has(key):
			return Locale.text("未使用通路に管理者ゲートを置く: ") + key
		for previous: Vector2i in entrances:
			var delta := door-previous
			if absi(delta.x)+absi(delta.y) < int(gap):
				return Locale.text("管理者入口の間隔を確保する: ") + key
		var path: Variant = row.get("route")
		if not path is Array or path.size() < 2:
			return Locale.text("隠し区画の経路が必要")
		var start := _exterior_point(path[0])
		if bool(row.get("transfer",false)):
			var exits: int = DIRS.filter(func(direction):
				var neighbor: Vector2i = door+direction
				return _inside(neighbor) and _tile(world,neighbor) != "#").size()
			if start == Vector2i(999,999) or exits != 1 or door.x in [0,SIDE-1] or door.y in [0,SIDE-1]:
				return Locale.text("内部入口は通路を塞がない支線に置き、外部区画へつなぐ: ") + key
			transfers[door] = start
			transfers[start] = door
		elif absi(start.x-door.x)+absi(start.y-door.y) != 1:
			return Locale.text("管理者ゲートの隣から外側の通路を開始する")
		for i in range(1,path.size()):
			var a := _exterior_point(path[i-1])
			var b := _exterior_point(path[i])
			if a == Vector2i(999,999) or b == Vector2i(999,999) or (a.x != b.x and a.y != b.y):
				return Locale.text("本編外の経路を水平・垂直線で指定する")
			var v := Vector2i(signi(b.x-a.x),signi(b.y-a.y))
			while true:
				if _inside(a) or (outside.has(a) and outside[a] != entrances.size()+1):
					return Locale.text("隠し区画は本編や別の区画と重ならない")
				outside[a] = entrances.size()+1
				origin = origin.min(a)
				end = end.max(a)
				if a == b:
					break
				a += v
		var boss: Variant = row.get("boss")
		if not boss is Dictionary or not boss.get("name") is String or not recruits.has(boss.get("unit")) or assigned.has(boss.unit) \
				or not _group_fits(boss.get("group"),data.enemies,true) or not _scale(boss.get("enemy_scale")) or not _refs(boss.get("reward"),data.items) \
				or not _battle_adjustments_valid(boss) or boss.get("kind") != "capstone" or boss.get("stage") != 0 or boss.get("min_stage") != 4 or boss.get("min_party") != 3:
			return Locale.text("隠し区画のボスと解放先を確認する")
		var target := _exterior_point(boss.get("at"))
		if outside.get(target) != entrances.size()+1 or bosses.has(_key(target)):
			return Locale.text("強敵は区画内の通路に置く")
		assigned[boss.unit] = true
		bosses[_key(target)] = boss
		counts[block-1] += 1
		entrances[door] = entrances.size()+1
	if counts != [3,3,3]:
		return Locale.text("第1〜第3ブロックに外側の区画を3つずつ置く")
	for point: Vector2i in outside:
		for direction in DIRS:
			var neighbor: Vector2i = point + direction
			if (_inside(neighbor) and _tile(world,neighbor) != "#" and entrances.get(neighbor) != outside[point]) or (outside.has(neighbor) and outside[point] != outside[neighbor]):
				return Locale.text("隠し区画の入口は管理者ゲートだけにする")
	var sectors := {}
	for point: Vector2i in outside:
		sectors[point] = int(exterior[outside[point]-1].block)
	config["damaged_index"] = damaged
	config["exterior_bosses"] = bosses
	config["exterior_tiles"] = sectors
	config["exterior_gates"] = entrances
	config["admin_transfers"] = transfers
	config["map_min"] = origin
	config["map_max"] = end
	return ""

static func _exterior_point(value: Variant) -> Vector2i:
	if value is Array and value.size() == 2 and _int_between(value[0],-24,SIDE+23) and _int_between(value[1],-24,SIDE+23):
		var point := Vector2i(int(value[0]),int(value[1]))
		if not _inside(point):
			return point
	return Vector2i(999,999)

static func _valid_module_drop_rates(rule: Variant) -> bool:
	return rule is Dictionary and _int_between(rule.get("one_percent"),0,100) \
		and _int_between(rule.get("two_percent"),0,100) and rule.one_percent+rule.two_percent <= 100

static func _profile_error(profile: Variant, data: Dictionary) -> String:
	if not profile is Dictionary or not _decimal_between(profile.get("chance"),0.0,1.0) \
			or not _scale(profile.get("enemy_scale",1.0)) or not _refs(profile.get("drops"),data.items) \
			or not profile.get("groups") is Array or profile.groups.is_empty():
		return Locale.text("遭遇率、敵の強さ、編成、ドロップ候補が必要")
	for group in profile.groups:
		if not _group_fits(group,data.enemies):
			return Locale.text("遭遇グループに不明な敵がいる")
	if profile.has("patrol_group") and (not _group_fits(profile.patrol_group,data.enemies) or not _decimal_between(profile.get("patrol_chance"),0.0,1.0)):
		return Locale.text("巡回機の編成または確率が不正")
	for key in ["enemy_attack_bonus","enemy_hp_bonus"]:
		if not _int_between(profile.get(key,0),0,ENEMY_STAT_INPUT_MAX):
			return Locale.text("地域の敵能力補正は正数または0")
	for key in ["xp_per_win","move_cost"]:
		if profile.has(key) and not _int_between(profile[key],1,999):
			return Locale.text("経験値と移動費には正の整数が必要")
	if profile.has("module_drops") and not _valid_module_drop_rates(profile.module_drops):
		return Locale.text("モジュールドロップ率の合計は100以下")
	if profile.has("compute"):
		var rule: Variant = profile.compute
		if not rule is Dictionary:
			return Locale.text("演算資源の調整値が不正")
		for key in rule:
			if key not in ["enemy_amount","chest_amount","enemy_drop_percent","chest_drop_percent"] \
					or not _int_between(rule[key],0,100 if key.ends_with("percent") else int(data.compute.max_amount)):
				return Locale.text("演算資源の取得条件が不正")
	return ""

static func _block_crossings_valid(world: Array, gates: Dictionary, required: Dictionary) -> bool:
	var crossings := {}
	for offset in SIDE:
		for direction: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
			var seam := Vector2i(BLOCK_SIZE-1,offset) if direction == Vector2i.RIGHT else Vector2i(offset,BLOCK_SIZE-1)
			var next := seam+direction
			if _tile(world,seam) == "#" or _tile(world,next) == "#":
				continue
			var left := block_number(seam)
			var right := block_number(next)
			var stage := mini(left,right)
			if absi(left-right) != 1 or crossings.has(stage):
				return false
			var source := seam if left == stage else next
			var destination := next if source == seam else seam
			if source != required.get(stage) or gates.has(_key(source)) or int(gates.get(_key(destination),0)) != stage:
				return false
			crossings[stage] = true
	return crossings.size() == 3

static func _reachability(world: Array, gates: Dictionary, required: Dictionary, sites: Dictionary, archives: Dictionary) -> String:
	var home := Vector2i(-1,-1)
	for y in SIDE:
		var x: int = world[y].find("B")
		if x >= 0:
			home = Vector2i(x,y)
			break
	if not _inside(home):
		return Locale.text("開始ノードがない")
	for stage in range(5):
		var queue := [home]
		var reached := {home:true}
		var i := 0
		while i < queue.size():
			var point: Vector2i = queue[i]
			i += 1
			for direction in DIRS:
				var next: Vector2i = point + direction
				if reached.has(next) or not _inside(next) or _tile(world,next) == "#" or int(gates.get(_key(next),0)) > stage:
					continue
				reached[next] = true
				queue.append(next)
		if not reached.has(required[stage+1]):
			return Locale.text("進行段階%dのボスへ到達できない") % (stage+1)
		for later in range(stage+2,6):
			if reached.has(required[later]):
				return Locale.text("進行段階%dで、後の必須ボス%dを迂回して到達できる") % [stage+1,later]
		if stage == 4:
			for y in SIDE:
				for x in SIDE:
					var point := Vector2i(x,y)
					if not reached.has(point) and _tile(world,point) != "#":
						return Locale.text("開通後も通れないマスは壁にする: ") + _key(point)
			for key in sites.keys()+archives.keys():
				if not reached.has(_parse_key(key)):
					return Locale.text("最終区画の開通後も到達できない: %s") % key
	return ""

## 固定の入口から必須地点まで、どれかの最短経路上にある本編マスを返す。
static func _main_route_tiles(world: Array, gates: Dictionary, required: Dictionary) -> Dictionary:
	var home := Vector2i(-1,-1)
	for y in SIDE:
		var x: int = world[y].find("B")
		if x >= 0:
			home = Vector2i(x,y)
			break
	var entries := {1:home,5:required[4]}
	for key: String in gates:
		var stage := int(gates[key])
		var point := _parse_key(key)
		if stage in [1,2,3] and block_number(point) == stage+1:
			entries[stage+1] = point
	var result := {}
	for stage in range(1,6):
		var start: Vector2i = entries[stage]
		var goal: Vector2i = required[stage]
		var sector := mini(stage,4)
		var from := _route_distances(world,gates,start,sector,stage-1)
		var to := _route_distances(world,gates,goal,sector,stage-1)
		var distance := int(from.get(goal,-1))
		for point: Vector2i in from:
			if to.has(point) and int(from[point])+int(to[point]) == distance:
				result[point] = true
	return result

static func _route_distances(world: Array, gates: Dictionary, start: Vector2i, block: int, stage: int) -> Dictionary:
	var queue: Array[Vector2i] = [start]
	var distances := {start:0}
	var cursor := 0
	while cursor < queue.size():
		var point := queue[cursor]
		cursor += 1
		for direction: Vector2i in DIRS:
			var next := point+direction
			if distances.has(next) or block_number(next) != block or _tile(world,next) == "#" or int(gates.get(_key(next),0)) > stage:
				continue
			distances[next] = int(distances[point])+1
			queue.append(next)
	return distances

static func _tile(world: Array, point: Vector2i) -> String:
	return world[point.y][point.x]

static func _put(world: Array, point: Vector2i, glyph: String) -> void:
	var row: String = world[point.y]
	world[point.y] = row.substr(0,point.x)+glyph+row.substr(point.x+1)

static func _error(message: String) -> Dictionary:
	return {"error":Locale.text("ブロック設定: ") + message}

static func _point(value: Variant) -> Vector2i:
	if value is Array and value.size() == 2 and _int_between(value[0],0,SIDE-1) and _int_between(value[1],0,SIDE-1):
		return Vector2i(int(value[0]),int(value[1]))
	return Vector2i(-1,-1)

static func _parse_key(value: Variant) -> Vector2i:
	if not value is String:
		return Vector2i(-1,-1)
	var coordinate: PackedStringArray = value.split(",")
	if coordinate.size() == 2 and coordinate[0].is_valid_int() and coordinate[1].is_valid_int():
		return _point([int(coordinate[0]),int(coordinate[1])])
	return Vector2i(-1,-1)

static func _key(point: Vector2i) -> String:
	return "%d,%d" % [point.x,point.y]

static func _inside(point: Vector2i) -> bool:
	return point.x >= 0 and point.x < SIDE and point.y >= 0 and point.y < SIDE

static func _refs(values: Variant, choices: Dictionary) -> bool:
	return values is Array and not values.is_empty() and values.all(func(key): return key is String and choices.has(key))

static func _group_fits(values: Variant, enemies: Dictionary, ai_rear := false) -> bool:
	if not _refs(values,enemies):
		return false
	var sizes: Array[Vector2i] = []
	for key in values:
		sizes.append(Formation.enemy_size(enemies[key]))
	return not Formation.enemy_layout(sizes,null,ai_rear).is_empty()

static func _ai_level_balance_valid(rules: Dictionary, count: int) -> bool:
	var levels: Variant = rules.get("reference_levels")
	var factors: Variant = rules.get("level_factors")
	return levels is Array and levels.size() == count \
		and levels.all(func(level): return _int_between(level,1,50)) \
		and factors is Array and factors.size() == levels.size() \
		and factors.all(func(factor): return _decimal_between(factor,0.0,1.0))

static func _ai_matchup_valid(values: Variant) -> bool:
	return values is Array and values.size() == 3 \
		and _int_between(values[0],-30,50) and _int_between(values[1],-30,50) and _int_between(values[2],0,50)

static func _required_ai_balance_valid(rules: Dictionary) -> bool:
	var matchups: Variant = rules.get("matchups")
	var status_factors: Variant = rules.get("status_effect_factors")
	return _ai_level_balance_valid(rules,5) \
		and _decimal_between(rules.get("disadvantage_damage_factor"),0.0,1.0) \
		and _decimal_between(rules.get("enemy_advantage_damage_factor"),1.0,2.0) \
		and matchups is Array and matchups.size() == 5 and matchups.all(_ai_matchup_valid) \
		and status_factors is Dictionary and status_factors.size() == 2 \
		and _decimal_between(status_factors.get("burn"),0.01,1.0) and _decimal_between(status_factors.get("shock"),0.01,1.0)

static func _scale(value: Variant) -> bool:
	return _decimal_between(value,0.1,8.0)

static func _decimal_between(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum

static func _int_between(value: Variant, minimum: int, maximum: int) -> bool:
	return _decimal_between(value,minimum,maximum) and floorf(float(value)) == float(value)


static func _module_copy_error(items: Dictionary) -> String:
	var names := {}
	for key: String in items:
		var item: Dictionary = items[key]
		var title: Variant = item.get("name")
		var description: Variant = item.get("description")
		if not _story_text(title) or title.contains("#") or names.has(title) or not _story_text(description) \
				or description.contains("。") or description.contains("\n"):
			return Locale.text("モジュールの固有名と1行の説明を確認する: ") + key
		names[title] = true
	return ""


## 分類と個別品の設定を、本編のアイテム定義にまとめる。
static func _compose_weapons(data: Dictionary, families: Variant, capacity: Variant) -> String:
	if not families is Dictionary or families.size() != 16:
		return Locale.text("武器は16分類にする")
	if not capacity is Dictionary or not _int_between(capacity.get("base"),1,10) \
			or not _int_between(capacity.get("attack_margin"),-10,10) \
			or not _decimal_between(capacity.get("damage_per_capacity"),1,20) or not _decimal_between(capacity.get("strip_targets"),1,3) \
			or not _int_between(capacity.get("effect"),1,10) \
			or not _int_between(capacity.get("strip_surcharge"),0,10):
		return Locale.text("武器の基礎容量の係数を確認する")
	var effect_surcharges: Variant = capacity.get("effect_surcharges")
	if not effect_surcharges is Dictionary or effect_surcharges.size() != Modules.EFFECTS.size() \
			or not effect_surcharges.has_all(Modules.EFFECTS.keys()) \
			or not effect_surcharges.values().all(func(value): return _int_between(value,0,10)):
		return Locale.text("武器の基礎容量の係数を確認する")
	var profiles := {}
	var registered := {}
	var labels := {}
	var attributes := {}
	var rates: Dictionary = data.combat_modules.weapon_rates
	for key: String in families:
		var entry: Variant = families[key]
		if not entry is Dictionary or not entry.get("label") is String or String(entry.label).is_empty() or labels.has(entry.label) \
				or not Modules.ATTRIBUTES.has(entry.get("attribute")) or entry.get("pattern") not in ["","row","column"] \
				or not _int_between(entry.get("hits"),1,3) or not _int_between(entry.get("rate"),60,90) \
				or not entry.get("variants") is Array or entry.variants.size() != 15 \
				or not entry.get("fusion_effects") is Array or entry.fusion_effects.is_empty() \
				or not entry.fusion_effects.all(func(effect): return Modules.EFFECTS.has(effect)):
			return Locale.text("武器の分類、属性、対象、回数と効果候補を確認する: ") + key
		labels[entry.label] = true
		attributes[entry.attribute] = int(attributes.get(entry.attribute,0))+1
		profiles[key] = {"label":entry.label,"attribute":entry.attribute,"pattern":entry.pattern,
			"hits":int(entry.hits),"fusion_effects":entry.fusion_effects.duplicate()}
		rates[key] = int(entry.rate)
		var by_effect := {}
		var effects := [""]+Modules.EFFECTS.keys()
		for index in entry.variants.size():
			var variant: Variant = entry.variants[index]
			if not variant is Dictionary or not variant.get("key") is String or String(variant.key).is_empty() \
					or registered.has(variant.key) or not WEAPON_MODEL_ORDER.has(variant.get("model")) or not _int_between(variant.get("attack"),1,99) \
					or (variant.has("rate") and not _int_between(variant.rate,60,90)) \
					or (variant.get("effect") != "" and not Modules.EFFECTS.has(variant.get("effect"))):
				return Locale.text("分類ごとに15点の武器の名称、攻撃、効果とモデルを指定する: ") + key
			if data.items.has(variant.key) and not data.items[variant.key].has("weapon"):
				return Locale.text("既存の武器以外と名前が重複: ") + String(variant.key)
			registered[variant.key] = true
			var grades: Dictionary = by_effect.get_or_add(variant.effect,{})
			if grades.has(variant.model):
				return Locale.text("同じ分類と効果のモデルは重複できない: ")+key
			var item := {"name":variant.get("name"),"description":variant.get("description"),
				"catalog_family":key,"kind":"gear","stat":"power",
				"variant_index":effects.find(variant.effect)*WEAPON_MODEL_ORDER.size()+WEAPON_MODEL_ORDER.find(variant.model)+1,
				"weapon_model":variant.model,"value":int(variant.attack),"effect":variant.effect,
				"weapon":{"attribute":entry.attribute,"pattern":entry.pattern,"hits":int(entry.hits)}}
			if variant.has("rate"):
				item.weapon.rate = int(variant.rate)
			# 等倍、基準のATKとDEFの差で、使用者の行動1回あたりを比較する。
			var per_hit := maxf(0.0,float(variant.attack)+float(capacity.attack_margin))
			var strip := not String(entry.pattern).is_empty()
			var target_count := float(capacity.strip_targets) if strip else 1.0
			var damage := per_hit*int(entry.hits)*(float(Modules.weapon_rate(data,item))/100.0)*target_count
			var cost := int(capacity.base)+ceili(damage/float(capacity.damage_per_capacity))
			var effect_cost := 0 if String(variant.effect).is_empty() else int(capacity.effect)+int(effect_surcharges[variant.effect])
			item.cost = cost + effect_cost + (int(capacity.strip_surcharge) if strip else 0)
			data.items[variant.key] = item
			grades[variant.model] = item
		for effect: String in effects:
			var grades: Dictionary = by_effect.get(effect,{})
			if not _valid_weapon_models(data,grades):
				return Locale.text("標準、狂、喰の攻撃、成功率と容量の関係を確認する: ")+key
	for key in Modules.ATTRIBUTES:
		if attributes.get(key,0) != 4:
			return Locale.text("各属性に武器を4分類ずつ指定する")
	for key in data.items:
		if data.items[key].has("weapon") and not registered.has(key):
			return Locale.text("既存の武器に対応する試作武器を指定する: ") + String(key)
	data["weapon_families"] = profiles
	return ""


static func _valid_weapon_models(data: Dictionary, grades: Dictionary) -> bool:
	if not grades.has_all(WEAPON_MODEL_ORDER):
		return false
	var standard: Dictionary = grades.standard
	var wild: Dictionary = grades.wild
	var hunger: Dictionary = grades.hunger
	var rate := Modules.weapon_rate(data,standard)
	return wild.value > standard.value and wild.cost == standard.cost and Modules.weapon_rate(data,wild) < rate \
		and hunger.value > standard.value and hunger.cost > standard.cost and Modules.weapon_rate(data,hunger) == rate
