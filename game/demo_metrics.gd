extends RefCounted
## 公開デモの起動とブロッククリアだけを、識別子なしの出来事として通知する。

const BRIDGE := "res://telemetry/sift_firebase.js"
var send := Callable()
var _started := false
var _highest := 0

## 送信先をゲーム本体から分ける。Web以外では何もしない。
func setup_web() -> void:
	if not OS.has_feature("web") or not FileAccess.file_exists(BRIDGE):
		return
	JavaScriptBridge.eval(FileAccess.get_file_as_string(BRIDGE),true)
	send = func(event: String): JavaScriptBridge.eval("globalThis.__SIFT_DEMO_METRICS__?.send("+JSON.stringify(event)+")",true)

## 同じページ内のロードでは起動を再送せず、ロード済みのクリアは常に集計外にする。
func start(stage: int, enabled: bool) -> void:
	_highest = maxi(_highest,clampi(stage if stage < 4 else (4 if stage == 5 else 3),0,4))
	if _started:
		return
	_started = true
	if enabled and send.is_valid():
		send.call("launch")

## 報酬精算で確定した進行、または結末だけを見る。再戦や管理者操作は集計しない。
func observe(stage: int, finished: bool, enabled: bool, assisted: bool) -> void:
	if not _started:
		return
	var reached := 4 if finished else mini(stage,3)
	if reached <= _highest or reached > _highest + 1:
		return
	_highest = reached
	if enabled and not assisted and send.is_valid():
		send.call("block_%d_clear" % reached)
