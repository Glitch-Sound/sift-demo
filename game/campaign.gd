extends RefCounted
## 調整データに4ブロックの地形、経路と進行条件を重ねる。

const Formation := preload("res://game/battle_formation.gd")

const SIDE := 100
const BLOCK_SIZE := 50
const ORIGINS := [Vector2i(0,0),Vector2i(50,0),Vector2i(50,50),Vector2i(0,50)]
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
		return _error("4ブロック、ボス、ゲート、追加経験値を指定する")
	var world: Array = []
	for y in SIDE:
		world.append("#".repeat(SIDE) if y >= base.map.size() else String(base.map[y]).rpad(SIDE,"#"))
	var data := base.duplicate(true)
	var config: Dictionary = layout.duplicate(true)
	var release_archives := {}
	var counts := [0,0,0,0]
	var cap := int(base.progression.level_cap)
	for index in range(4):
		var block: Variant = config.blocks[index]
		if not block is Dictionary or _point(block.get("origin")) != ORIGINS[index] or not block.get("name") is String \
				or String(block.name).is_empty() or not block.get("routes") is Array or block.routes.is_empty():
			return _error("ブロック%dの原点、名称、経路が不正" % (index+1))
		if not _int_between(block.get("level_cap"),cap,99) or (index == 0 and int(block.level_cap) != cap):
			return _error("ブロック%dのレベル上限が不正" % (index+1))
		cap = int(block.level_cap)
		for phase in ["normal","released"]:
			var issue := _profile_error(block.get(phase),base)
			if not issue.is_empty():
				return _error("ブロック%d %s: %s" % [index+1,phase,issue])
			block[phase]["name"] = block.name
		for route in block.routes:
			if not route is Array or route.size() < 2:
				return _error("経路には2点以上が必要")
			for segment in range(1,route.size()):
				var start := _point(route[segment-1])
				var end := _point(route[segment])
				if not _inside(start) or not _inside(end) or (start.x != end.x and start.y != end.y):
					return _error("経路は地図内の水平・垂直線で指定する")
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
		return _error("追加経験値は、初期上限から最高上限の手前までを指定する")
	for index in range(4):
		var block: Dictionary = config.blocks[index]
		for field in ["nodes","archives","released_archives"]:
			if not block.get(field,{}) is Dictionary:
				return _error("ノードとアーカイブは座標つきで指定する")
			for key in block.get(field,{}):
				var point := _parse_key(key)
				var item: Variant = block[field][key]
				if block_number(point) != index+1 or _tile(world,point) != ".":
					return _error("ノードまたはアーカイブは所属ブロック内の空いた通路に置く: %s" % key)
				if field == "nodes":
					if not item is Dictionary or not item.get("name") is String or not _int_between(item.get("connection_cost"),1,999) or item.get("recruit") != "":
						return _error("追加ノードの名称、容量または加入設定が不正: %s" % key)
					data.facilities[key] = item
					_put(world,point,"F")
				elif not _refs(item,data.items):
					return _error("アーカイブのモジュール参照が不正: %s" % key)
				elif field == "archives":
					data.chests[key] = item
					_put(world,point,"C")
				else:
					release_archives[key] = item
	var sites := {}
	var required := {}
	for site in config.sites:
		if not site is Dictionary:
			return _error("ボスの設定が不正")
		var point := _point(site.get("at"))
		var block := block_number(point)
		var kind: Variant = site.get("kind")
		var stage: Variant = site.get("stage")
		var key := _key(point)
		if block == 0 or _tile(world,point) not in [".","A"] or sites.has(key) or release_archives.has(key) \
				or not site.get("name") is String or not _int_between(stage,0,5) or not _scale(site.get("enemy_scale",1.0)) \
				or not _group_fits(site.get("group"),data.enemies) or not _int_between(site.get("min_stage",0),0,4) \
				or not _int_between(site.get("min_party",1),1,int(data.max_party)) \
				or (site.has("reward") and not _refs(site.reward,data.items)):
			return _error("ボスの座標、戦力、条件を確認する: %s" % key)
		if kind == "optional":
			if int(stage) != 0:
				return _error("寄り道ボスは進行段階を変更しない")
		else:
			var expected_stage := block if block < 4 else (4 if kind == "probe" else 5)
			if kind != ("relay" if block < 4 else ("probe" if expected_stage == 4 else "final")) \
					or int(stage) != expected_stage or required.has(int(stage)) or int(site.get("min_stage",0)) >= int(stage):
				return _error("必須ボスは継電1〜3、初戦4、最終戦5の順にする")
			required[int(stage)] = point
		sites[key] = site
		counts[block-1] += 1
		_put(world,point,"A")
	if counts != [6,6,6,6] or required.size() != 5:
		return _error("各ブロックに6体ずつ、必須の戦闘を計5つ置く")
	var gates := {}
	for gate in config.gates:
		if not gate is Dictionary:
			return _error("ゲートの定義が不正")
		var point := _point(gate.get("at"))
		var key := _key(point)
		if not _inside(point) or _tile(world,point) != "." or release_archives.has(key) or gates.has(key) \
				or not _int_between(gate.get("stage"),1,4):
			return _error("ゲートは空いた通路に置き、開通する段階を指定する: %s" % key)
		gates[key] = int(gate.stage)
	for row in range(SIDE):
		for column in range(SIDE):
			var point := Vector2i(column,row)
			if _tile(world,point) == "A" and not sites.has(_key(point)):
				return _error("旧区画の最終AIマスを進行用のボスに割り当てる")
	var reach_error := _reachability(world,gates,required,sites,release_archives)
	if not reach_error.is_empty():
		return _error(reach_error)
	config["legacy_extent"] = Vector2i(String(base.map[0]).length(),base.map.size())
	config["site_index"] = sites
	config["gate_index"] = gates
	config["release_index"] = release_archives
	data["campaign"] = config
	data["map"] = world
	return {"data":data,"error":""}

static func _profile_error(profile: Variant, data: Dictionary) -> String:
	if not profile is Dictionary or not _decimal_between(profile.get("chance"),0.0,1.0) \
			or not _scale(profile.get("enemy_scale",1.0)) or not _refs(profile.get("drops"),data.items) \
			or not profile.get("groups") is Array or profile.groups.is_empty():
		return "遭遇率、敵の強さ、編成、ドロップ候補が必要"
	for group in profile.groups:
		if not _group_fits(group,data.enemies):
			return "遭遇グループに不明な敵がいる"
	if profile.has("patrol_group") and (not _group_fits(profile.patrol_group,data.enemies) or not _decimal_between(profile.get("patrol_chance"),0.0,1.0)):
		return "巡回機の編成または確率が不正"
	for key in ["xp_per_win","move_cost"]:
		if profile.has(key) and not _int_between(profile[key],1,999):
			return "経験値と移動費には正の整数が必要"
	if profile.has("module_drops"):
		var rule: Variant = profile.module_drops
		if not rule is Dictionary or not _int_between(rule.get("one_percent"),0,100) \
				or not _int_between(rule.get("two_percent"),0,100) or rule.one_percent+rule.two_percent > 100:
			return "モジュールドロップ率の合計は100以下"
	if profile.has("compute"):
		var rule: Variant = profile.compute
		if not rule is Dictionary:
			return "演算資源の調整値が不正"
		for key in rule:
			if key not in ["enemy_amount","chest_amount","enemy_drop_percent","chest_drop_percent"] \
					or not _int_between(rule[key],0,100 if key.ends_with("percent") else int(data.compute.max_amount)):
				return "演算資源の取得条件が不正"
	return ""

static func _reachability(world: Array, gates: Dictionary, required: Dictionary, sites: Dictionary, archives: Dictionary) -> String:
	var home := Vector2i(-1,-1)
	for y in SIDE:
		var x: int = world[y].find("B")
		if x >= 0:
			home = Vector2i(x,y)
			break
	if not _inside(home):
		return "開始ノードがない"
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
			return "進行段階%dのボスへ到達できない" % (stage+1)
		for later in range(stage+2,6):
			if reached.has(required[later]):
				return "進行段階%dで、後の必須ボス%dを迂回して到達できる" % [stage+1,later]
		if stage == 4:
			for key in sites.keys()+archives.keys():
				if not reached.has(_parse_key(key)):
					return "最終区画の開通後も到達できない: %s" % key
	return ""

static func _tile(world: Array, point: Vector2i) -> String:
	return world[point.y][point.x]

static func _put(world: Array, point: Vector2i, glyph: String) -> void:
	var row: String = world[point.y]
	world[point.y] = row.substr(0,point.x)+glyph+row.substr(point.x+1)

static func _error(message: String) -> Dictionary:
	return {"error":"ブロック設定: " + message}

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

static func _group_fits(values: Variant, enemies: Dictionary) -> bool:
	if not _refs(values,enemies):
		return false
	var sizes: Array[Vector2i] = []
	for key in values:
		sizes.append(Formation.enemy_size(enemies[key]))
	return not Formation.enemy_layout(sizes).is_empty()

static func _scale(value: Variant) -> bool:
	return _decimal_between(value,0.1,8.0)

static func _decimal_between(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum

static func _int_between(value: Variant, minimum: int, maximum: int) -> bool:
	return _decimal_between(value,minimum,maximum) and floorf(float(value)) == float(value)
