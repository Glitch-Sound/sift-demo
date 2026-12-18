extends RefCounted
## 戦闘表示、列攻撃、対象までの距離に使う位置と占有範囲を決める。

const ALLY_SIZE := Vector2i(3,6)
const ENEMY_SIZE := Vector2i(8,6)
const UNIT_SIZE := Vector2i(2,2)
const ALLY_REAR_WEAPON_PENALTY := 5
const ALLY_REAR_COVER_REDUCTION := 15
const ENEMY_LIMIT := int(ENEMY_SIZE.x / float(UNIT_SIZE.x)) * int(ENEMY_SIZE.y / float(UNIT_SIZE.y))
const ALLY_LIMIT := int(ALLY_SIZE.y / float(UNIT_SIZE.y))
const _ALLY_DEFAULTS := [Vector2i(1,2),Vector2i(0,0),Vector2i(0,4)]

## 味方の枠が敵に近い右寄せの位置かを返す。
static func ally_is_front(cell: Vector2i) -> bool:
	return cell.x == ALLY_SIZE.x - UNIT_SIZE.x

## 出撃中のキーに対応する2×2枠を返す。既存の枠を保持し、入らないときだけ上下順のまま詰め直す。
static func ally_layout(active: Array, previous: Dictionary) -> Dictionary:
	var result := {}
	for key in active:
		if previous.has(key):
			result[key] = previous[key]
	var origins := _ALLY_DEFAULTS.duplicate()
	for y in range(ALLY_SIZE.y - UNIT_SIZE.y + 1):
		for x in range(ALLY_SIZE.x - UNIT_SIZE.x + 1):
			origins.append(Vector2i(x,y))
	for key in active:
		if result.has(key):
			continue
		for origin: Vector2i in origins:
			if not _overlaps(origin,result):
				result[key] = origin
				break
		if not result.has(key):
			var ordered := result.keys()
			ordered.sort_custom(func(a: String, b: String): return result[a].y < result[b].y)
			ordered.append(key)
			for index in ordered.size():
				var member: String = ordered[index]
				var before: Vector2i = result.get(member,Vector2i.ZERO)
				result[member] = Vector2i(before.x,index * UNIT_SIZE.y)
	return result

## 出撃中の全キーが盤面内に収まり、占有範囲が重ならないか返す。
static func valid_ally_layout(active: Array, layout: Dictionary) -> bool:
	if layout.size() != active.size():
		return false
	var used := {}
	for key in active:
		var origin = layout.get(key)
		if not origin is Vector2i or not Rect2i(Vector2i.ZERO,ALLY_SIZE).encloses(Rect2i(origin,UNIT_SIZE)) or _overlaps(origin,used):
			return false
		used[key] = origin
	return true

## 指定マスを占有するユニットキーを返す。空きなら空文字。
static func ally_at(layout: Dictionary, cell: Vector2i) -> String:
	for key in layout:
		if Rect2i(layout[key],UNIT_SIZE).has_point(cell):
			return key
	return ""

## 指定した枠の左上へ移動する案を返す。別の枠の左上なら入れ替え、無効なら空を返す。
static func ally_move(layout: Dictionary, key: String, target: Vector2i) -> Dictionary:
	if not layout.has(key) or layout[key] == target:
		return {}
	var moved := layout.duplicate()
	var other := ally_at(layout,target)
	if not other.is_empty() and other != key:
		if layout[other] != target:
			return {}
		moved[other] = layout[key]
	moved[key] = target
	return moved if valid_ally_layout(layout.keys(),moved) else {}

static func _overlaps(origin: Vector2i, layout: Dictionary) -> bool:
	var frame := Rect2i(origin,UNIT_SIZE)
	for occupied in layout.values():
		if frame.intersects(Rect2i(occupied,UNIT_SIZE)):
			return true
	return false

## 敵の数と配置専用の乱数から、出現順に重複しない2×2枠の左上を返す。
## count は1以上、ENEMY_LIMIT以下。rng はこの抽選で進む。
static func enemy_cells(count: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var positions := _draw_positions(_origins(Vector2i.ONE),count,rng)
	if positions.size() == count:
		return positions
	# 密な配置で空きが飛び飛びになった場合も、整列枠なら全員が入る。
	return _draw_positions(_origins(UNIT_SIZE),count,rng)

static func _origins(step: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(0,ENEMY_SIZE.y - UNIT_SIZE.y + 1,step.y):
		for x in range(0,ENEMY_SIZE.x - UNIT_SIZE.x + 1,step.x):
			result.append(Vector2i(x,y))
	return result

static func _draw_positions(free: Array[Vector2i], count: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	while positions.size() < count and not free.is_empty():
		var origin: Vector2i = free.pop_at(rng.randi_range(0,free.size()-1))
		positions.append(origin)
		var used := Rect2i(origin,UNIT_SIZE)
		for index in range(free.size() - 1,-1,-1):
			if used.intersects(Rect2i(free[index],UNIT_SIZE)):
				free.remove_at(index)
	return positions

## 調整データの幅と高さから占有範囲を返す。未指定なら2×2。
static func enemy_size(definition: Dictionary) -> Vector2i:
	var size: Array = definition.get("footprint",[UNIT_SIZE.x,UNIT_SIZE.y])
	return Vector2i(int(size[0]),int(size[1]))

## 敵ごとの大きさを配置する。収まらないときは空。rng がない場合は決定的に探索する。
## ai_rear が真なら先頭のAIを右端、残りをその手前に置く。
static func enemy_layout(sizes: Array[Vector2i], rng: RandomNumberGenerator = null, ai_rear := false) -> Array[Vector2i]:
	if sizes.is_empty() or sizes.size() > ENEMY_LIMIT:
		return []
	var indices := range(sizes.size())
	var total := 0
	for size in sizes:
		if size.x < 1 or size.y < 1 or size.x * size.y < 4 or size.x > ENEMY_SIZE.x or size.y > ENEMY_SIZE.y:
			return []
		total += size.x * size.y
	if total > ENEMY_SIZE.x * ENEMY_SIZE.y:
		return []
	# 同行が1体までなら、従来の上下位置を保って横方向だけ整える。
	var rear_x := ENEMY_SIZE.x - sizes[0].x if ai_rear else -1
	if ai_rear and (sizes.size() == 1 or (sizes.size() == 2 and sizes[1].x <= rear_x)):
		var drawn := enemy_layout(sizes,rng)
		drawn[0].x = rear_x
		if drawn.size() == 2:
			drawn[1].x = mini(drawn[1].x,rear_x-sizes[1].x)
		return drawn
	if not ai_rear and sizes.all(func(size): return size == UNIT_SIZE):
		return enemy_cells(sizes.size(),rng) if rng != null else _origins(UNIT_SIZE).slice(0,sizes.size())
	indices.sort_custom(func(a: int, b: int): return sizes[a].x * sizes[a].y > sizes[b].x * sizes[b].y)
	var candidates := {}
	for size in sizes:
		if candidates.has(size):
			continue
		var options := []
		for y in range(ENEMY_SIZE.y - size.y + 1):
			for x in range(ENEMY_SIZE.x - size.x + 1):
				var mask := 0
				for dy in size.y:
					mask |= ((1 << size.x) - 1) << ((y + dy) * ENEMY_SIZE.x + x)
				options.append([Vector2i(x,y),mask])
		if rng != null:
			for index in range(options.size() - 1,0,-1):
				var other := rng.randi_range(0,index)
				var saved: Array = options[index]
				options[index] = options[other]
				options[other] = saved
		candidates[size] = options
	var positions: Array[Vector2i] = []
	positions.resize(sizes.size())
	return positions if _place_enemy(0,0,indices,sizes,candidates,positions,{},rear_x) else []

static func _place_enemy(depth: int, occupied: int, indices: Array, sizes: Array[Vector2i], candidates: Dictionary,
		positions: Array[Vector2i], rejected: Dictionary, rear_x: int) -> bool:
	if depth == indices.size():
		return true
	var state := occupied | (depth << (ENEMY_SIZE.x * ENEMY_SIZE.y))
	if rejected.has(state):
		return false
	var index: int = indices[depth]
	for candidate: Array in candidates[sizes[index]]:
		var origin: Vector2i = candidate[0]
		if rear_x >= 0 and (origin.x != rear_x if index == 0 else origin.x + sizes[index].x > rear_x):
			continue
		if (occupied & int(candidate[1])) != 0:
			continue
		positions[index] = origin
		if _place_enemy(depth+1,occupied | int(candidate[1]),indices,sizes,candidates,positions,rejected,rear_x):
			return true
	rejected[state] = true
	return false
