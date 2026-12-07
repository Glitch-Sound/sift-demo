extends SceneTree

const Metrics := preload("res://game/demo_metrics.gd")
const Save := preload("res://game/save_slot.gd")
const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
var sent: Array[String] = []
var problems := 0

func _initialize() -> void:
	call_deferred("_run")

# REQ-063-S01 / REQ-063-S02
func _run() -> void:
	var menu := (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	menu._metrics.send = func(event): sent.append(event)
	var toggle := menu.find_child("DemoMetrics",true,false) as CheckButton
	_expect(toggle != null and toggle.button_pressed and sent.is_empty(),"起動画面は初期ONでまだ送信しない")
	var gap := menu.find_child("DemoMetricsGap",true,false) as Control
	var warning := menu.find_child("SaveCompatibility",true,false) as Label
	_expect(gap != null and warning != null and gap.get_index() == warning.get_index()+1
		and gap.custom_minimum_size.y >= 15,"セーブの注意書きの次に1行分の余白を入れる")
	_expect(toggle.layout_direction == Control.LAYOUT_DIRECTION_RTL
		and toggle.get_theme_stylebox("normal") is StyleBoxEmpty and toggle.get_theme_stylebox("hover") is StyleBoxEmpty
		and toggle.get_theme_stylebox("pressed") is StyleBoxEmpty,"トグルを左にして枠と背景を描かない")
	_expect(toggle.get_theme_icon("checked_mirrored") == toggle.get_theme_icon("checked")
		and toggle.get_theme_icon("unchecked_mirrored") == toggle.get_theme_icon("unchecked"),"左側でもON/OFFの見た目は共通にする")
	_expect(_has_smoothed_switch_edges(toggle),"通常サイズのON/OFFで輪郭を滑らかに描く")
	var landscape_switch_width := toggle.get_theme_icon("checked").get_width()
	toggle.theme_type_variation = menu.PORTRAIT_TOGGLE
	_expect(toggle.get_theme_icon("checked_mirrored") == toggle.get_theme_icon("checked")
		and toggle.get_theme_icon("unchecked_mirrored") == toggle.get_theme_icon("unchecked")
		and toggle.get_theme_icon("checked").get_width() > landscape_switch_width,
		"縦画面でも左右で同じ大きいスイッチを使う")
	_expect(_has_smoothed_switch_edges(toggle),"縦画面サイズのON/OFFで輪郭を滑らかに描く")
	toggle.button_pressed = false
	menu.find_child("StartNewGame",true,false).pressed.emit()
	_expect(sent.is_empty(),"プロローグでは記録しない")
	for _phase in range(2):
		menu._story_transition.custom_step(3.0)
	menu.find_child("PrologueContinue",true,false).pressed.emit()
	menu._story_transition.custom_step(3.0)
	_expect(sent.is_empty() and menu.game != null,"OFFなら起動を記録しない")
	menu.game.campaign_stage = 1
	menu._render()
	_expect(sent.is_empty(),"OFFならクリアも記録しない")
	menu.queue_free()
	await process_frame

	var metrics := Metrics.new()
	metrics.send = func(event): sent.append(event)
	metrics.start(0,true)
	for stage in [1,1,2,3,4,4]:
		metrics.observe(stage,false,true,false)
	metrics.observe(5,true,true,false)
	metrics.observe(5,true,true,false)
	_expect(sent == ["launch","block_1_clear","block_2_clear","block_3_clear","block_4_clear"],"各報酬と結末を一度ずつ記録する")

	sent.clear()
	metrics = Metrics.new()
	metrics.send = func(event): sent.append(event)
	metrics.start(3,true)
	metrics.observe(3,false,true,false)
	metrics.start(0,true)
	metrics.observe(1,false,true,false)
	metrics.observe(4,false,true,false)
	metrics.observe(5,true,true,true)
	_expect(sent == ["launch"],"ロード済み進行、ロードし直し、リミッター解除、開発補助を集計しない")
	var sample := Session.new(Tuning.read_campaign().data,8)
	sample._metrics_assisted = true
	var path := "user://test-sift-metrics-%d.dat" % OS.get_process_id()
	_expect(Save.write(sample,path) == OK and Save.read(sample.data,path).game._metrics_assisted,
		"開発補助使用後のロードでも集計対象にならない")
	DirAccess.remove_absolute(path)
	print("プレイ集計: 成功" if problems == 0 else "プレイ集計: 失敗")
	quit(0 if problems == 0 else 1)

func _has_smoothed_switch_edges(toggle: CheckButton) -> bool:
	for state in ["checked","unchecked"]:
		var pixels := toggle.get_theme_icon(state).get_image()
		var has_partial := false
		for y in pixels.get_height():
			for x in pixels.get_width():
				var alpha := pixels.get_pixel(x,y).a
				if alpha > 0.0 and alpha < 1.0:
					has_partial = true
		if not has_partial:
			return false
	return true

func _expect(condition: bool, message: String) -> void:
	if not condition:
		problems += 1
		push_error(message)
