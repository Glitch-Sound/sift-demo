extends SceneTree
## 4ブロック版の画面が起動し、表示範囲の地図と進行通知を操作できることを確認する。

const Main := preload("res://game/main.gd")
const Scene := preload("res://game/main.tscn")
var screen: Main
var failures := 0
var capture_dir := ""

func _initialize() -> void:
	call_deferred("_run")

# REQ-048-S01
func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	screen = Scene.instantiate()
	screen._coach_enabled = false
	root.add_child(screen)
	current_scene = screen
	await _frames()
	screen._start(false)
	await _frames()
	if not _expect(screen.game != null and screen.game.data.has("campaign"),"通常起動で4ブロック版を読み込む: "+screen._startup_error):
		quit(1)
		return
	var game := screen.game
	_expect(screen._map_grid.get_child_count() < 2500,"表示範囲外まで1万マスを描画しない")
	_check_center(game.position)
	await _capture("block-1")
	var gate: Dictionary = game.data.campaign.gates[0]
	var point := Vector2i(int(gate.at[0]),int(gate.at[1]))
	game.position = point-Vector2i.RIGHT
	game.discovered[game.position] = true
	game.discovered[point] = true
	screen._render()
	await _frames()
	var before := game.maintenance
	var locked := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if _expect(locked != null and locked.tooltip_text.contains("未開通"),"ゲートは地図で未開通と判別できる"):
		locked.pressed.emit()
		await _frames()
		_expect(game.position != point and game.maintenance == before,"未開通ゲートの確認はエネルギーを消費しない")
	game.campaign_stage = 1
	game.data.campaign.blocks[1].normal.chance = 0.0
	screen._render()
	await _frames()
	var open := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	if _expect(open != null and not open.disabled,"可視範囲の端以外にも移動できる"):
		open.pressed.emit()
		await _frames()
		_expect(game.position == point and game.sector_number(game.position) == 2,"ゲートを通ってブロック2へ移動する")
		_check_center(point)
	await _capture("block-2")
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "probe")[0]
	game.campaign_stage = 3
	game.position = Vector2i(int(site.at[0]),int(site.at[1]))
	screen._render()
	await _frames()
	screen._interact()
	await _frames()
	_expect(screen.find_child("BossConfirmation",true,false) != null and _text_present(site.name),"初戦のボス名を確認画面に表示する")
	screen._close_encounter_confirmation()
	_check_story()
	await _frames()
	await _capture("limiter-release")
	var done := screen.find_child("CloseCampaignNotice",true,false) as Button
	if _expect(done != null and _text_present("旧ブロックに強化個体"),"解除と再探索を画面で案内する"):
		done.pressed.emit()
		await _frames()
		_expect(game.story_notice.is_empty(),"確認後は探索へ戻る")
	await _check_inheritance_choices()
	print("4ブロック画面: %s" % ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))

# REQ-048-S02
func _check_story() -> void:
	var game := screen.game
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "probe")[0]
	game._pending_site = site
	game._commit_campaign_site()
	screen._render()

func _check_center(point: Vector2i) -> void:
	var focus := screen.find_child("Tile_%d_%d" % [point.x,point.y],true,false) as Button
	_expect(focus != null and focus.get_global_rect().get_center().distance_to(screen._map_area.get_global_rect().get_center()) <= 1.5,
		"画面に描いた地図は常に現在地を中心にする")

func _expect(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition

func _text_present(text: String) -> bool:
	return screen.find_children("*","Label",true,false).any(func(node): return node.text.contains(text))

func _capture(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(capture_dir.path_join(name+".png")) == OK,"確認画面を保存できる")

func _frames() -> void:
	for _frame in range(3):
		await process_frame

# REQ-049-S01
func _check_inheritance_choices() -> void:
	var game := screen.game
	var site: Dictionary = game.data.campaign.sites.filter(func(row): return row.kind == "final")[0]
	game.position = Vector2i(int(site.at[0]),int(site.at[1]))
	screen._render()
	await _frames()
	screen._interact()
	await _frames()
	var keep := screen.find_child("PreserveSystem",true,false) as Button
	var fight := screen.find_child("FightSystem",true,false) as Button
	var back := screen.find_child("BackInheritance",true,false) as Button
	if not _expect(keep != null and fight != null and back != null and _text_present("引き継ぎ信号")
			and _text_present("起動準備が始まっている") and _text_present("補助電力は続く") and _text_present("新しい文明") and fight.text == "壊す",
			"信号の正体と両方の代償を確認できる"):
		return
	_expect(fight.disabled and not keep.disabled and back.has_focus(),"戦闘条件が足りなくても維持を選べ、戻るに初期フォーカスを置く")
	for member in ["patch","pulse"]:
		game.recruited.append(member)
		game._init_character(member)
		game.active.append(member)
	screen._render()
	await _frames()
	fight = screen.find_child("FightSystem",true,false) as Button
	back = screen.find_child("BackInheritance",true,false) as Button
	_expect(fight != null and not fight.disabled,"3体稼働中はどちらの結末も選べる")
	var intro := screen.find_child("InheritanceIntro",true,false) as Label
	var options := screen.find_child("InheritanceOptions",true,false) as MarginContainer
	if _expect(intro != null and options != null,"説明と選択肢は別の段落にする"):
		var first := options.get_child(0).get_child(0) as Label
		_expect(first.global_position.y >= intro.get_global_rect().end.y + 18 and first.global_position.x == intro.global_position.x + 32,"選択肢は1行空けて字下げする")
		var last := options.get_child(0).get_child(1) as Label
		_expect(back.global_position.y >= last.get_global_rect().end.y + 24,"選択肢の説明とボタンの間を1行空ける")
	await _capture("inheritance-choice")
	back.pressed.emit()
	await _frames()
	_expect(not game.completed and game.combat == null,"戻るだけでは結末を決めない")
	screen._interact()
	await _frames()
	keep = screen.find_child("PreserveSystem",true,false) as Button
	keep.pressed.emit()
	await _frames()
	_expect(game.completed and game.ending == "preserved" and _text_present("走破完了：継承"),"維持を選んだ結果を画面に表示する")
	await _capture("inheritance-preserved")
