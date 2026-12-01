extends "res://game/capacity_ring.gd"
## 容量リングに乗せた境界ハンドルをドラッグして整数容量を選ぶ。

signal drag_started
signal boundary_moved(group: String, index: int, target: int)
signal drag_finished

const HANDLE_FILL := Color("#e9f2f0")
const HANDLE_EDGE := Color("#10171e")
const HIT_RADIUS := 12.0

var _budget: Dictionary
var _total: int
var _editable: bool
var _grabbed := {}
var _last_turn := 0.0
var _movement := 0.0

## budget は予算案。amounts と energy は容量リングと同じ内訳。editable は操作可否。
func _init(budget: Dictionary, amounts: Dictionary, total: int, energy: Array, editable: bool) -> void:
	super(budget,amounts,total,energy)
	_budget = budget.duplicate()
	_total = total
	_editable = editable
	custom_minimum_size = Vector2(324,324)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if editable:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

## 予算案とハンドルの位置を、その場で更新する。
func refresh(budget: Dictionary, amounts: Dictionary, total: int, energy: Array) -> void:
	_budget = budget.duplicate()
	super.refresh(budget,amounts,total,energy)

## 編集する境界のリング上の位置。単位はこのコントロールの論理px。
func boundary_point(group: String, index: int) -> Vector2:
	var offset := Capacity.boundary_offset(_budget,group,index)
	var turn := float(offset)/_total
	var layer := Layer.INNER if group.is_empty() else Layer.MIDDLE
	var radius := minf(size.x,size.y)*0.5*float(RADIUS_RATIOS[layer])
	return size*0.5 + Vector2.from_angle(turn*TAU-PI*0.5)*radius

func _handles() -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"group":"","index":0}]
	for group in Capacity.GROUPS:
		for index in range(Capacity.GROUPS[group].size()-1):
			result.append({"group":group,"index":index})
	return result

func _draw() -> void:
	super._draw()
	if not _editable:
		return
	for handle in _handles():
		var point := boundary_point(handle.group,handle.index)
		if handle.group.is_empty():
			draw_rect(Rect2(point-Vector2(7,7),Vector2(14,14)),HANDLE_EDGE)
			draw_rect(Rect2(point-Vector2(5,5),Vector2(10,10)),HANDLE_FILL)
		else:
			draw_circle(point,7,HANDLE_EDGE,true,-1.0,true)
			draw_circle(point,5,HANDLE_FILL,true,-1.0,true)

func _gui_input(event: InputEvent) -> void:
	if not _editable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_drag(event.position)
		else:
			_end_drag()
	elif event is InputEventMouseMotion and not _grabbed.is_empty():
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_end_drag()
			return
		var turn := _turn_at(event.position)
		_movement += wrapf(turn-_last_turn,-0.5,0.5)
		_last_turn = turn
		boundary_moved.emit(_grabbed.group,_grabbed.index,roundi(_grabbed.offset+_movement*_total))
		accept_event()

func _begin_drag(at: Vector2) -> void:
	var nearest := HIT_RADIUS
	for handle in _handles():
		var distance := at.distance_to(boundary_point(handle.group,handle.index))
		if distance < nearest:
			nearest = distance
			_grabbed = handle
	if _grabbed.is_empty():
		return
	_grabbed.offset = Capacity.boundary_offset(_budget,_grabbed.group,_grabbed.index)
	_last_turn = _turn_at(at)
	_movement = 0.0
	drag_started.emit()
	accept_event()

func _end_drag() -> void:
	if _grabbed.is_empty():
		return
	_grabbed = {}
	drag_finished.emit()
	accept_event()

func _turn_at(at: Vector2) -> float:
	return fposmod((at-size*0.5).angle()+PI*0.5,TAU)/TAU
