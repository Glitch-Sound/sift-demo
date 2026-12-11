extends RefCounted
## 走破全体の到達可能な定義と、既存の探索・収集履歴を照合する。

const Catalog := preload("res://game/collection_catalog.gd")
const Targets := preload("res://game/protocol_targets.gd")
const Combat := preload("res://game/combat.gd")
const DIRECTIONS := [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]

var _definitions := {}
var _start := Vector2i.ZERO

## 検証済み設定から、一度だけ走破全体の母数を用意する。
func _init(data: Dictionary) -> void:
	var campaign: Dictionary = data.get("campaign",{})
	var nodes := _points(data.facilities)
	var archives := _points(data.chests)
	archives.merge(_points(campaign.get("damaged_index",{})))
	archives.merge(_points(campaign.get("release_index",{})))
	var cells := _reachable(data.map,campaign.get("exterior_tiles",{}),campaign.get("admin_transfers",{}))
	nodes[_start] = true
	var enemies := {}
	for entry in Catalog.units(data,[],{},{}):
		if entry.family != "unit":
			enemies[entry.key] = true
	_definitions = {
		"cells":cells,"nodes":nodes,"logs":_points(campaign.get("field_logs",{})),
		"archives":archives,"admin":{"access":true} if not campaign.is_empty() else {},
		"units":data.characters,"modules":data.items,"enemies":enemies,
		"protocols":Targets.definitions(),"triggers":Combat.trigger_conditions(),
	}

## 達成数、全体数、切り捨ての整数割合を返す。対象のない項目は返さない。
func summary(history: Dictionary) -> Dictionary:
	var records := {}
	for key: String in _definitions:
		var eligible: Variant = _definitions[key]
		var total: int = eligible.size()
		if total == 0:
			continue
		var done := 0
		var flags: Variant = history.get(key,{})
		for id in flags:
			if eligible.has(id):
				done += 1
		if key == "cells" and not flags.has(_start) and eligible.has(_start):
			done += 1
		records[key] = {"done":done,"total":total,"percent":floori(float(done)*100.0/total)}
	return records

func _points(definitions: Dictionary) -> Dictionary:
	var result := {}
	for key: String in definitions:
		var xy := key.split(",")
		result[Vector2i(int(xy[0]),int(xy[1]))] = true
	return result

func _reachable(map: Array, exterior: Dictionary, transfers: Dictionary) -> Dictionary:
	var passable := exterior.duplicate()
	for y in map.size():
		var row: String = map[y]
		for x in row.length():
			if row[x] == "#":
				continue
			var coordinate := Vector2i(x,y)
			passable[coordinate] = true
			if row[x] == "B":
				_start = coordinate
	if not passable.has(_start):
		return {}
	var walked := {_start:true}
	var queue: Array[Vector2i] = [_start]
	var index := 0
	while index < queue.size():
		var point := queue[index]
		index += 1
		for direction: Vector2i in DIRECTIONS:
			_enqueue(point+direction,passable,walked,queue)
		if transfers.has(point):
			_enqueue(transfers[point],passable,walked,queue)
	return walked

func _enqueue(point: Vector2i, passable: Dictionary, walked: Dictionary, queue: Array[Vector2i]) -> void:
	if passable.has(point) and not walked.has(point):
		walked[point] = true
		queue.append(point)
