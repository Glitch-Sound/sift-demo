extends SceneTree

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Combat := preload("res://game/combat.gd")
const Save := preload("res://game/save_slot.gd")
const Scene := preload("res://game/main.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var config: Dictionary = Tuning.read_campaign().data
	_check_switch(config)
	_check_protection(config)
	_check_growth_and_old_save(config)
	await _check_picker(config)
	print("クラスタ: %d 件失敗" % failures)
	quit(int(failures > 0))

func _expect(value: bool, reason: String) -> void:
	if not value:
		failures += 1
		push_error(reason)

# REQ-076-S01, REQ-076-S02
func _check_switch(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	var budget := game.capacity_budget()
	_expect(game.cluster_index() == 0 and not game.cluster_saved(1),"新規時は Cluster 1 のみ")
	_expect(game.switch_cluster(1) and game.cluster_saved(0) and game.capacity_budget() == budget,"空欄は直前のコピー")
	_expect(game.apply_capacity_plan({"maintenance":45,"storage":45,"facility":10}),"別の容量を設定")
	_expect(game.apply_ally_formation({"sift":Vector2i(1,2)}),"別の配置を設定")
	_expect(game.set_line("sift",0,"self","guard"),"別の戦闘設定を選ぶ")
	game.position += Vector2i.RIGHT
	var point := game.position
	game.hp.sift = 7
	game.maintenance = 18
	_expect(not game.can_edit("allocation") and game.switch_cluster(0),"ノード外で切り替えるが容量は編集できない")
	_expect(game.capacity_budget() == budget and game.maintenance == 18 and game.hp.sift == 7 and game.position == point,"構成以外は共有する")
	_expect(game.switch_cluster(1) and game.capacity_budget().maintenance == 45 and game.ally_formation().sift == Vector2i(1,2)
		and game.protocols.sift[0].action == "guard","容量、配置とプロトコルを復元する")
	_expect(game.switch_cluster(2) and not game.switch_cluster(3),"保存対象は3枠まで")
	game.maintenance = 56
	_expect(game.switch_cluster(0) and game.maintenance == 51 and game.switch_cluster(1) and game.maintenance == 51,
		"上限を超える分を丸め、切替で回復しない")
	var original := game.capacity_budget()
	game._cluster_slots[2].budget.facility = 0
	var active := game.active.duplicate()
	_expect(not game.switch_cluster(2) and game.cluster_index() == 1 and game.capacity_budget() == original and game.active == active,
		"既存の接続を収めない枠は現在値を変更せずに拒否する")
	game._cluster_slots[2].budget.facility = 10
	var path := "user://cluster-test-%d.dat" % OS.get_process_id()
	_expect(Save.write(game,path) == OK,"3枠をセーブに記録する")
	var loaded: Session = Save.read(config,path).game
	_expect(loaded != null and loaded.cluster_index() == 1 and loaded.cluster_saved(0)
		and loaded.cluster_saved(2) and loaded.switch_cluster(2) and loaded.protocols.sift[0].action == "guard","選択と非選択の枠を復元する")
	DirAccess.remove_absolute(path)
	game.start_battle(["scout"],false)
	_expect(not game.switch_cluster(0) and game.cluster_index() == 1,"戦闘中は切替不可")

# REQ-076-S03
func _check_protection(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	var weapon := int(str(game.protocols.sift[0].action).trim_prefix(Combat.GEAR_PREFIX))
	var key: String = game.module_instance(weapon).key
	var other := game.grant(key)
	game.campaign_stage = 2
	_expect(game.switch_cluster(1) and game.unequip(weapon),"予備品に戻す")
	_expect(game.cluster_uses_module(weapon) and not game.discard_reserve(weapon),"別枠で使用中の予備品を捨てない")
	_expect(not game.fusion_materials(game.module_instance(other)).has(game.module_instance(weapon))
		and not game.fuse_module(other,weapon),"別枠で使用中の個体は合成素材にならない")
	for item in game.inventory.duplicate():
		if item.owner.is_empty() and item.id not in [weapon,other]:
			game.discard_reserve(item.id)
	game._settle_compute_intake()
	_expect(not game.module_instance(weapon).is_empty() and game.module_instance(other).is_empty(),
		"不足しても別枠の同名個体は守り、通常の予備品は喪失する")
	_expect(game.switch_cluster(0) and game.unequip(weapon),"最後の使用枠でも外す")
	_expect(not game.cluster_uses_module(weapon) and game.discard_reserve(weapon),"どの枠も使わなくなれば破棄できる")

# REQ-076-S01, REQ-076-S02
func _check_growth_and_old_save(config: Dictionary) -> void:
	var game := Session.new(config,913)
	var old_budget := game.capacity_budget()
	game.switch_cluster(1)
	var growth := int(config.progression.capacity_per_level)
	game._levels.sift += 1
	game._grow_capacity_budget(growth)
	_expect(game.switch_cluster(0) and game.capacity_budget() == {
		"maintenance":old_budget.maintenance,"storage":old_budget.storage+growth,"facility":old_budget.facility},
		"別枠を選択中に増えた共通容量は戻した枠のストレージにも入る")
	game.position += Vector2i.RIGHT
	game.maintenance = 22
	game.hp.sift = 7
	var path := "user://before-clusters-%d.dat" % OS.get_process_id()
	_expect(Save.write(game,path) == OK,"移行テスト用の保存ができる")
	var file := FileAccess.open(path,FileAccess.READ)
	var envelope: Dictionary = file.get_var(false)
	file.close()
	envelope.payload.optional.erase("_cluster_index")
	envelope.payload.optional.erase("_cluster_slots")
	envelope.checksum = Save._digest(envelope.payload)
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_var(envelope,false)
	file.close()
	var restored: Session = Save.read(config,path).game
	_expect(restored != null and restored.cluster_index() == 0 and not restored.cluster_saved(1)
		and restored.position == game.position and restored.maintenance == 22 and restored.hp.sift == 7
		and restored.protocols == game.protocols and restored.inventory == game.inventory,
		"枠がない従来のバージョン4でも進行や装備を保ったままCluster 1で開く")
	DirAccess.remove_absolute(path)

# REQ-076-S01, REQ-076-S03, REQ-003-S06
func _check_picker(config: Dictionary) -> void:
	var screen = Scene.instantiate()
	root.add_child(screen)
	screen._coach_enabled = false
	var game := Session.new(config,7419)
	game._read_block_intros[1] = true
	screen._start(game)
	await process_frame
	var header := screen.find_child("FieldHeader",true,false) as Control
	var chip := header.find_child("ChooseCluster",true,false) as Button
	_expect(chip != null and chip.text.contains("Cluster 1") and header.get_child(1).get_child(0) == chip
		and (chip.get_theme_stylebox("normal") as StyleBoxFlat).get_border_width(SIDE_LEFT) == 0,
		"探索ヘッダーのタイトルとユニットの間に構成を表示する")
	if chip == null:
		return
	chip.pressed.emit()
	var choice := screen.find_child("PickerChoice_1",true,false) as Button
	_expect(choice != null and choice.text.contains("Cluster 2"),"3枠を選べる")
	choice.pressed.emit()
	_expect(game.cluster_index() == 1 and screen.find_child("ChooseCluster",true,false).text.contains("Cluster 2"),"選択後ヘッダーを更新")
	var weapon := int(str(game.protocols.sift[0].action).trim_prefix(Combat.GEAR_PREFIX))
	game.unequip(weapon)
	screen._open_storage()
	var discard := screen.find_child("Discard_%d" % weapon,true,false) as CheckButton
	_expect(discard != null and discard.disabled,"別枠使用中の個体は整理画面で選択できない")
	var held := game.inventory.duplicate(true)
	_expect(not game.discard_reserves([3,weapon]) and game.inventory == held,
		"別枠使用中を含む一括破棄を全体ごと拒否する")
	screen.queue_free()
