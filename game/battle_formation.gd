extends RefCounted
## 戦闘の表示専用の位置と占有範囲を決める。戦闘判定の行番号とは独立している。

const ALLY_SIZE := Vector2i(4,6)
const ENEMY_SIZE := Vector2i(8,6)
const UNIT_SIZE := Vector2i(2,2)
const ENEMY_LIMIT := int(ENEMY_SIZE.x / float(UNIT_SIZE.x)) * int(ENEMY_SIZE.y / float(UNIT_SIZE.y))
const ALLY_CELLS := [Vector2i(2,2),Vector2i(0,2),Vector2i(0,4)]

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
