extends "res://game/capacity_ring.gd"
## 容量リングに乗せた境界ハンドルをドラッグして整数容量を選ぶ。

signal drag_started
signal boundary_moved(index: int, target: int)
signal drag_finished

const HANDLE_FILL := Color("#e9f2f0")
const HANDLE_EDGE := Color("#10171e")
const HIT_RADIUS := 15.0
const HANDLE_SPACING := 21.0

var _budget: Dictionary
var _total: int
var _editable: bool
var _grabbed := -1
var _controller_boundary := -1
var _touch := -1
var _start_offset := 0
var _last_turn := 0.0
var _movement := 0.0

## budget は予算案、tree は容量リングと同じ内訳。
func _init(budget: Dictionary, tree: Dictionary, editable: bool) -> void:
	super(tree)
	_budget = budget.duplicate()
	_total = int(tree.value)
	_editable = editable
	custom_minimum_size = Vector2(324,324)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if editable:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

## 予算案とハンドルの位置を、その場で更新する。
func update_budget(budget: Dictionary, tree: Dictionary) -> void:
	_budget = budget.duplicate()
	refresh(tree)

## 境界ハンドルの位置。周上で隣のハンドルに近い場合は半径方向に離す。
func boundary_point(index: int) -> Vector2:
	var point := _ring_point(index)
	for other in range(Capacity.CATEGORIES.size()-1):
		if other != index and point.distance_to(_ring_point(other)) < HANDLE_SPACING:
			var direction := (point-size*0.5).normalized()
			return point+direction*(index-1)*HANDLE_SPACING
	return point

## 選択中の境界を強調する。負値では通常の表示に戻す。
func show_controller_boundary(index: int) -> void:
	_controller_boundary = index
	queue_redraw()

func _ring_point(index: int) -> Vector2:
	var offset := Capacity.boundary_offset(_budget,index)
	var turn := float(offset)/_total
	var radius := minf(size.x,size.y)*0.5*float(RADIUS_RATIOS[Layer.MIDDLE])
	return size*0.5 + Vector2.from_angle(turn*TAU-PI*0.5)*radius

func _draw() -> void:
	super._draw()
	if not _editable:
		return
	for index in range(Capacity.CATEGORIES.size()-1):
		var point := boundary_point(index)
		var boundary := _ring_point(index)
		if index == _controller_boundary:
			draw_arc(point,11.0,0.0,TAU,32,HANDLE_FILL,2.0,true)
		if not point.is_equal_approx(boundary):
			draw_line(boundary,point,HANDLE_FILL,1.0,true)
		draw_circle(point,7,HANDLE_EDGE,true,-1.0,true)
		draw_circle(point,5,HANDLE_FILL,true,-1.0,true)

func _gui_input(event: InputEvent) -> void:
	if not _editable or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and _grabbed < 0:
			_begin_drag(event.position)
			if _grabbed >= 0:
				_touch = event.index
		elif event.index == _touch:
			_end_drag()
	elif event is InputEventScreenDrag and event.index == _touch:
		_move_drag(event.position)
	elif _touch < 0 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _grabbed < 0:
			_begin_drag(event.position)
		elif not event.pressed:
			_end_drag()
	elif _touch < 0 and event is InputEventMouseMotion and _grabbed >= 0:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_move_drag(event.position)
		else:
			_end_drag()

func _begin_drag(at: Vector2) -> void:
	var nearest := HIT_RADIUS
	var center := size*0.5
	var radial_slop := minf(size.x,size.y)*0.029
	for index in range(Capacity.CATEGORIES.size()-1):
		var point := boundary_point(index)
		var distance := at.distance_to(point)
		if distance < nearest and absf(at.distance_to(center)-point.distance_to(center)) <= radial_slop:
			nearest = distance
			_grabbed = index
	if _grabbed < 0:
		return
	_start_offset = Capacity.boundary_offset(_budget,_grabbed)
	_last_turn = _turn_at(at)
	_movement = 0.0
	drag_started.emit()
	accept_event()

func _move_drag(at: Vector2) -> void:
	var turn := _turn_at(at)
	_movement += wrapf(turn-_last_turn,-0.5,0.5)
	_last_turn = turn
	boundary_moved.emit(_grabbed,roundi(_start_offset+_movement*_total))
	accept_event()

func _end_drag() -> void:
	if _grabbed < 0:
		return
	_grabbed = -1
	_touch = -1
	drag_finished.emit()
	accept_event()

func _turn_at(at: Vector2) -> float:
	return fposmod((at-size*0.5).angle()+PI*0.5,TAU)/TAU
