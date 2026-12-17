extends SceneTree
## 既存の走破記録と右側の達成率が、同じ全体母数を参照することを確認する。

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Saves := preload("res://game/save_slot.gd")
const Scene := preload("res://game/main.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, description: String) -> bool:
	if not ok:
		failures += 1
		push_error(description)
	return ok

# REQ-074-S02
func _check_records(game: Session, data: Dictionary) -> void:
	var first: Dictionary = game.call("expedition_progress")
	_expect(first.size() == 10 and first.cells.done == 1 and first.cells.total == 1250 + data.campaign.exterior_tiles.size(),
		"開始地点を数え、未開通の外部区画を母数に含める")
	_expect(first.enemies.done == 0 and first.units.done == 1 and first.admin.done == 0
		and first.archives.total > data.chests.size() and first.nodes.total == data.facilities.size(),
		"外部と未解放の地点を含め、開始時の取得だけを数える")
	game.developer.reveal_map = true
	_expect(game.call("expedition_progress") == first,"地図を開示しても踏破ではない")
	game.developer.reveal_map = false
	var walked: Vector2i = game.position + Vector2i.RIGHT
	game._walked_tiles[walked] = true
	game._walked_tiles[Vector2i(999,999)] = true
	_expect(game.call("expedition_progress").cells.done == first.cells.done+1,"踏破は有効な座標1つにつき一度だけ数える")
	game._walked_tiles.erase(Vector2i(999,999))
	var items_before: int = first.modules.done
	var key: String = data.items.keys().filter(func(k): return not game._collected_modules.has(k))[0]
	var id := game.grant(key)
	var duplicate := game.grant(key)
	_expect(game.call("expedition_progress").modules.done == items_before+1,"同じモジュールは種類として一度だけ数える")
	_expect(game.discard_reserve(id) and game.discard_reserve(duplicate)
		and game.call("expedition_progress").modules.done == items_before+1,"手放しても取得履歴は残す")
	var where := (data.chests.keys()[0] as String).split(",")
	var chest := Vector2i(int(where[0]),int(where[1]))
	game._archive_compute_rolls[chest] = true
	game.emptied_chests[chest] = true
	game.emptied_chests.clear()
	_expect(game.call("expedition_progress").archives.done == 1,"再生成されても開封した地点を維持する")
	var before_save: Dictionary = game.call("expedition_progress")
	var path := "user://progress-check-%d.dat" % OS.get_process_id()
	var wrote := Saves.write(game,path)
	var restored := Saves.read(data,path)
	_expect(wrote == OK and restored.error == OK and restored.game.call("expedition_progress") == before_save,
		"既存セーブ形式で割合を再現する")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	game.campaign_stage = 4
	var after: Dictionary = game.call("expedition_progress")
	_expect(after.admin.done == 1 and after.cells.total == first.cells.total and after.archives.total == first.archives.total
		and after.enemies.total == first.enemies.total,"解放で変わるのは達成数で、母数は最初から同じ")

# REQ-074-S01
func _check_hud(data: Dictionary) -> void:
	var screen = Scene.instantiate()
	screen._coach_enabled = false
	root.add_child(screen)
	current_scene = screen
	var game := Session.new(data,int(data.seed))
	game._read_block_intros[1] = true
	screen._start(game)
	screen._block_intro.clear()
	screen._render()
	for frame in range(8):
		await process_frame
	var progress := screen.find_child("ExpeditionProgress",true,false) as Control
	if not _expect(progress != null,"サンバーストと演算資源の間に達成率を表示する"):
		return
	var legend := screen.find_child("CapacityLegend",true,false) as Control
	var compute := screen.find_child("ComputeReadings",true,false) as Control
	_expect(progress.get_child_count() == 10 and progress.global_position.y >= legend.get_global_rect().end.y
		and compute.global_position.y >= progress.get_global_rect().end.y,"余白に見出しなしで10項目を並べる")
	var circle := screen.find_child("ComputeCircle",true,false) as Control
	var numbers := screen.find_child("ComputeNumbers",true,false) as Control
	var gap := numbers.global_position.x-circle.get_global_rect().end.x
	_expect(gap > 24.0 and gap <= 34.01 and absf(progress.get_global_rect().get_center().x-compute.get_global_rect().get_center().x) <= 1.0,
		"上の配置を維持して演算資源の文字だけを右に寄せる")
	for row in progress.get_children():
		var title := row.get_child(0) as Label
		var value := row.get_child(1) as Label
		_expect(row.get_child_count() == 2 and title != null and value != null and value.text.ends_with("%")
			and value.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT && title.get_theme_font_size("font_size") < 15,
			"1項目につき小さなラベルと右揃えのパーセントだけを表示する")

func _run() -> void:
	var data: Dictionary = Tuning.read_campaign().data
	var game := Session.new(data,int(data.seed))
	if _expect(game.has_method("expedition_progress"),"保存履歴から全体の達成率を集計する"):
		_check_records(game,data)
	await _check_hud(data)
	print("探索の達成率: " + ("成功" if failures == 0 else "失敗"))
	quit(int(failures > 0))
