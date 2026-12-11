extends RefCounted
## 標準ゲームパッドのイベントを押下ごとの方向または操作へ変換する。

const BUTTONS := {
	JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
	JOY_BUTTON_A: &"confirm", JOY_BUTTON_B: &"cancel",
	JOY_BUTTON_LEFT_SHOULDER: &"zoom_out", JOY_BUTTON_RIGHT_SHOULDER: &"zoom_in",
}
const STICK_ENTER := 0.55
const STICK_RELEASE := 0.35
var _held: Dictionary = {}

## フォーカス喪失と接続変更に合わせて押下の追跡を解除する。
func reset() -> void:
	_held.clear()

## 押下の最初の1回だけ方向や操作名を返す。未対応や解放はnullを返す。
func decode(event: InputEvent) -> Variant:
	if event is InputEventJoypadButton and BUTTONS.has(event.button_index):
		var key := Vector2i(event.device,event.button_index+2)
		if not event.pressed:
			_held.erase(key)
		elif not _held.has(key):
			_held[key] = true
			return BUTTONS[event.button_index]
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		var key := Vector2i(event.device,event.axis)
		if absf(event.axis_value) <= STICK_RELEASE:
			_held.erase(key)
		elif absf(event.axis_value) >= STICK_ENTER:
			var sign_value := 1 if event.axis_value > 0.0 else -1
			if _held.get(key,0) != sign_value:
				_held[key] = sign_value
				return (Vector2i.RIGHT if event.axis == JOY_AXIS_LEFT_X else Vector2i.DOWN)*sign_value
	return null
