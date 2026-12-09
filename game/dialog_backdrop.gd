extends RefCounted
## 最前面のダイアログの背景だけでクリックとタップを判定する。

const PANEL := &"backdrop_panel"
const DISMISS := &"backdrop_dismiss"
const SLOP := 12.0
const MOUSE := -1
const NONE := -2

var _pointer := NONE
var _layer: Control
var _start := Vector2.ZERO
var _tap := false
var _suppress_mouse := false

## フォーカスの喪失時に押下と合成入力の追跡を破棄する。
func cancel() -> void:
	_pointer = NONE
	_layer = null
	_suppress_mouse = false

## 最前面で始まった背景操作のイベントを消費し、短い解放だけで戻る。
## layer は現在の最前面、touch_count はイベントを反映した指の本数、hole は案内の強調領域。
func handle(event: InputEvent, layer: Control, touch_count: int, hole := Rect2()) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			var handled: bool = _suppress_mouse or (event.pressed and _outside(layer,event.position,hole))
			_suppress_mouse = handled and event.pressed
			return handled
		return _edge(layer,hole,MOUSE,event.position,event.pressed,false,touch_count == 0)
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if touch_count == 1:
				_suppress_mouse = _outside(layer,event.position,hole)
			elif _pointer != NONE:
				_tap = false
		return _edge(layer,hole,event.index,event.position,event.pressed,event.canceled,touch_count == int(event.pressed))
	if event is InputEventScreenDrag and _pointer == event.index:
		return _motion(layer,hole,event.position)
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _pointer == MOUSE:
		return _motion(layer,hole,event.position)
	return false

func _edge(layer: Control, hole: Rect2, pointer: int, at: Vector2, pressed: bool, canceled: bool, solo: bool) -> bool:
	if pressed and not canceled:
		if not _outside(layer,at,hole):
			return false
		if _pointer == NONE:
			_pointer = pointer
			_layer = layer
			_start = at
			_tap = solo
		return true
	if _pointer != pointer:
		return false
	var dismiss := _tap and solo and not canceled and _layer == layer 		and at.distance_to(_start) < SLOP and _outside(layer,at,hole)
	# 戻る操作で画面が作り直されても、残った合成マウス入力を止める。
	_pointer = NONE
	_layer = null
	if dismiss:
		var action: Callable = layer.get_meta(DISMISS)
		action.call()
	return true

func _motion(layer: Control, hole: Rect2, at: Vector2) -> bool:
	_tap = _tap and _layer == layer and at.distance_to(_start) < SLOP and _outside(layer,at,hole)
	return true

func _outside(layer: Control, point: Vector2, hole: Rect2) -> bool:
	if not is_instance_valid(layer) or not layer.can_process() or not layer.has_meta(PANEL):
		return false
	var panel: Control = layer.get_meta(PANEL)
	var bounds := panel.get_global_rect()
	return bounds.has_area() and not bounds.has_point(point) and not hole.has_point(point)
