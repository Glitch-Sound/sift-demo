extends RefCounted
## 一覧の指タップとドラッグを分け、マウスとキーボードの操作を変更しない。

const TAP_SLOP := 12.0

var _touches := {}
var _index := -1
var _target: ScrollContainer
var _point := Vector2.ZERO
var _offset := Vector2i.ZERO
var _dragged := false
var _emulated_press := false

## フォーカスを失い、ブラウザから指を離した通知が来ない場合の追跡を破棄する。
func cancel() -> void:
	_touches.clear()
	_index = -1
	_target = null
	_emulated_press = false

## 最前面の階層にあるスクロール一覧だけでタッチを処理する。
func handle(event: InputEvent, layer: Control, viewport: Viewport) -> bool:
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_emulated_press = _scroll_at(layer,event.position) != null
			return _emulated_press
		var handled := _emulated_press
		_emulated_press = false
		return handled
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_touches[event.index] = true
			if _index >= 0:
				_dragged = true
				return true
			if _touches.size() > 1:
				return false
			_target = _scroll_at(layer,event.position)
			if _target == null:
				return false
			_index = event.index
			_point = event.position
			_offset = Vector2i(_target.scroll_horizontal,_target.scroll_vertical)
			_dragged = false
			return true
		_touches.erase(event.index)
		if event.index == _index:
			var tap: bool = not _dragged and not event.canceled and event.position.distance_to(_point) < TAP_SLOP
			if tap and is_instance_valid(_target) and _scroll_at(layer,event.position) == _target:
				_click.call_deferred(viewport,layer,_target,_point,event.position)
			_index = -1
			_target = null
			return true
	elif event is InputEventScreenDrag and event.index == _index:
		var delta: Vector2 = event.position-_point
		_dragged = _dragged or delta.length() >= TAP_SLOP
		if _dragged and is_instance_valid(_target):
			if _overflow(_target.get_h_scroll_bar(),_target.horizontal_scroll_mode):
				_target.scroll_horizontal = _offset.x-roundi(delta.x)
			if _overflow(_target.get_v_scroll_bar(),_target.vertical_scroll_mode):
				_target.scroll_vertical = _offset.y-roundi(delta.y)
		return true
	return false

func _scroll_at(control: Control, point: Vector2) -> ScrollContainer:
	if not is_instance_valid(control) or not control.is_visible_in_tree() or not control.can_process():
		return null
	if (control.clip_contents or control is ScrollContainer) and not control.get_global_rect().has_point(point):
		return null
	for index in range(control.get_child_count()-1,-1,-1):
		var child := control.get_child(index) as Control
		var nested := _scroll_at(child,point)
		if nested != null:
			return nested
	if control is ScrollContainer and (_overflow(control.get_v_scroll_bar(),control.vertical_scroll_mode)
			or _overflow(control.get_h_scroll_bar(),control.horizontal_scroll_mode)):
		return control
	return null

func _overflow(bar: ScrollBar, mode: ScrollContainer.ScrollMode) -> bool:
	return mode != ScrollContainer.SCROLL_MODE_DISABLED and bar.max_value-bar.min_value > bar.page

func _click(viewport: Viewport, layer: Control, target: ScrollContainer, start: Vector2, finish: Vector2) -> void:
	if not is_instance_valid(layer) or not layer.is_visible_in_tree() or layer.get_parent().get_child(-1) != layer \
			or not is_instance_valid(target) or not target.is_visible_in_tree() or not target.can_process():
		return
	# 標準のGUIに判定を戻し、ボタン、チェック、数値入力で同じタップを使う。
	var motion := InputEventMouseMotion.new()
	motion.position = start
	motion.global_position = start
	viewport.push_input(motion,true)
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.pressed = pressed
		click.position = start if pressed else finish
		click.global_position = click.position
		viewport.push_input(click,true)
