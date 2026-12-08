extends SceneTree

const Save := preload("res://game/save_slot.gd")
const Session := preload("res://game/session.gd")
const Tuning := preload("res://game/tuning.gd")
const SLOT := "user://test-save-slot-%s.dat"
const RNGS := ["_encounter_rng","_field_enemy_rng","_patrol_rng","_retreat_rng","_formation_rng","_loot_rng","_archive_reward_rng",
	"_battle_reward_rng","_combat_rng","_compute_drop_rng","_compute_loss_rng","_fusion_rng"]

var failures := 0
var checks := 0
var path: String

func _initialize() -> void:
	call_deferred("_run")

# REQ-062-S02
func _run() -> void:
	path = SLOT % OS.get_process_id()
	DirAccess.remove_absolute(path)
	var tuning := Tuning.read_campaign()
	if not _expect(tuning.get("error","").is_empty(),"4ブロック版の調整を読み込む"):
		quit(1)
		return
	var config: Dictionary = tuning.data
	for region: Dictionary in config.regions:
		region.chance = 0
	config.compute.chest_drop_percent = 100
	var game := Session.new(config,9223372036854775000)
	_expect(not Save.exists(path) and Save.read(config,path).error == ERR_FILE_NOT_FOUND,"初回は保存枠がない")
	_expect(Save.write(game,path) == OK and Save.exists(path),"探索開始時点を保存できる")
	var saved := Save.signature(game)
	var initial := Save.read(config,path)
	_expect(initial.error == OK and initial.game != null and Save.signature(initial.game) == saved,"初回の状態と64bitシードが一致する")
	_archive_round_trip(game,config)
	_compute_round_trip(config)
	_update_compatibility(config)
	_restore_addon_budget(config)
	_corrupt_or_incompatible(config)
	DirAccess.remove_absolute(path)
	print("セーブ検証: %d 件、失敗 %d 件" % [checks,failures])
	quit(0 if failures == 0 else 1)

# REQ-062-S02
func _archive_round_trip(game: Session, config: Dictionary) -> void:
	_expect(game.move(Vector2i.RIGHT) and game.move(Vector2i.RIGHT) and not game.loot.is_empty(),"現行地図上でアーカイブを開ける")
	var before := Save.read(config,path)
	_expect(not Save.can_save(game) and Save.write(game,path) == ERR_BUSY and Save.signature(before.game) == Save.signature(Save.read(config,path).game),
		"報酬ダイアログの途中では保存できず既存のファイルも変わらない")
	_expect(game.compute_pending > 0 and game.confirm_all_loot(),"初回の報酬と演算資源を取得する")
	var here := game.position
	for i in RNGS.size():
		game.get(RNGS[i]).state = (-9223372036854775000 + i) if i % 2 == 0 else (9223372036854775000 - i)
	game.developer.show_collections = true
	var signature := Save.signature(game)
	game.notice = "操作の案内"
	_expect(Save.signature(game) == signature and Save.write(game,path) == OK,"案内を変更しても差分扱いせず同じ枠を上書きできる")
	var outcome := Save.read(config,path)
	if not _expect(outcome.error == OK and outcome.game != null,"探索状態の上書きを読み込める: " + str(outcome.error)):
		return
	var restored: Session = outcome.game
	_expect(Save.signature(restored) == signature and restored.seed == game.seed and restored.inventory == game.inventory \
		and restored.capacity_budget() == game.capacity_budget() and restored.events.size() == 1 and restored.notice.is_empty(),
		"現在地、容量、持ち物と編成を再現し、表示履歴は保持しない")
	_expect(not restored.developer.values().has(true),"開発者設定は読込時に戻らない")
	for key in RNGS:
		_expect(restored.get(key).state == game.get(key).state and restored.get(key).randi() == game.get(key).randi(),
			"64bit乱数状態と次の抽選が一致する: " + key)
	_expect(restored.emptied_chests.has(here) and restored._archive_compute_rolls.has(here),"現在周期の開封済みと初回演算資源の抽選済みを両方で保持する")
	for sample: Session in [game,restored]:
		sample._arrive(here,"C",false)
		_expect(sample.loot.is_empty() and sample.compute_pending == 0,"同じ周期中は同じアーカイブを回収できない")
		_expect(sample.return_to_base(),"帰還して次の周期へ進める")
		sample._arrive(here,"C",false)
		_expect(not sample.loot.is_empty() and sample.compute_pending == 0,"次周期はモジュールを再抽選し演算資源は抽選しない")
	_expect(restored.loot == game.loot and restored.compute_held == game.compute_held,"読込後も次周期の抽選と演算資源残量が一致する")
	_expect(restored.confirm_all_loot() and restored.start_battle(["scout"],false) and Save.write(restored,path) == ERR_BUSY,"戦闘中の保存を拒否する")

# REQ-062-S02
# REQ-032-S02
func _compute_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,711)
	var point := Vector2i.ZERO
	for key: String in config.facilities:
		var xy := key.split(",")
		var candidate := Vector2i(int(xy[0]),int(xy[1]))
		if candidate != game.registered_base and game.facility_cost(candidate) <= int(game.capacity_budget().facility)-game.connection_capacity():
			point = candidate
			break
	game.owned_facilities[point] = true
	game.position = point
	if not _expect(game.connect_facility(point),"追加ノードを接続する"):
		return
	game.underway = true
	game.return_to_base()
	game.underway = true
	if not _expect(game.disconnect_facility(point) and Save.write(game,path) == OK,"同じ周期中に切断して保存する"):
		return
	var loaded := Save.read(config,path)
	if not _expect(loaded.error == OK,"取込の集計途中から再開する"):
		return
	var restored: Session = loaded.game
	var base := int(config.compute.initial_goal)
	var period := int(config.compute.intake_cycles)
	for i in range(1,period):
		restored.underway = true
		restored.compute_held = base
		restored.return_to_base()
	_expect(restored.compute_intake.goal == base and restored.compute_goal() == base+roundi(2.0*int(config.compute.facility_increment)/period),
		"終了済みの周期と保存時点の切断前の最大値を両方引き継ぐ")

# REQ-062-S02
func _restore_addon_budget(config: Dictionary) -> void:
	var game := Session.new(config,926)
	var cell := 0
	for instance in game.inventory:
		if instance.key == "maintenance_cell":
			cell = instance.id
			break
	if not _expect(cell > 0 and game.equip(cell,Session.HOME_OWNER) and Save.write(game,path) == OK,"採用済みの蓄電器と新予算を保存する"):
		return
	var fresh := Save.read(config,path)
	_expect(fresh.error == OK and Save.signature(fresh.game) == Save.signature(game),"新しいアドオンの配分と採用品をそのまま復元する")
	var file := FileAccess.open(path,FileAccess.READ)
	var payload: Dictionary = file.get_var(false).payload
	file.close()
	var old: Dictionary = payload.optional._budgets
	old.tactical += old.addon
	old.erase("addon")
	_write_envelope({"payload":payload,"checksum":Save._digest(payload)})
	var migrated := Save.read(config,path)
	_expect(migrated.error == OK and migrated.adjusted and migrated.game.inventory == game.inventory
		and migrated.game.capacity_budget() == game.capacity_budget() and migrated.game.maintenance_limit() == game.maintenance_limit(),
		"旧予算では空いているタクティカルから振り替え、採用済みの蓄電器と上限を維持する")
	var minimum := game.budget_minimum()
	var freed := int(old.software)-int(minimum.skill)-int(minimum.tactical)
	old.skill = minimum.skill
	old.tactical = minimum.tactical
	old.software -= freed
	old.hardware += freed
	old.components += freed
	_write_envelope({"payload":payload,"checksum":Save._digest(payload)})
	migrated = Save.read(config,path)
	if _expect(migrated.error == OK and migrated.adjusted,"SWに空きがなくても旧セーブを読める"):
		var restored: Session = migrated.game
		var item: Dictionary = restored.inventory.filter(func(entry): return entry.id == cell).front()
		_expect(item.owner.is_empty() and restored.inventory.size() == game.inventory.size()
			and restored.capacity_budget().hardware == old.hardware and restored.capacity_budget().software == old.software
			and restored.capacity_budget().addon == 0 and restored.protocols == game.protocols and restored.position == game.position,
			"入りきらない蓄電器を失わず予備に戻し、進行と戦闘設定を維持する")

func _update_compatibility(config: Dictionary) -> void:
	var sample := Session.new(config,123)
	sample._levels.sift = 7
	sample._experience.sift = 8
	sample.campaign_stage = 2
	sample._grow_capacity_budget(sample.total_capacity()-int(sample._budgets.hardware)-int(sample._budgets.software))
	sample.inventory[0]["fusion_count"] = 1
	sample.inventory[0]["fusion_gains"] = {"value":2}
	_expect(Save.write(sample,path) == OK,"更新前の育成・合成入りセーブを作る")
	var file := FileAccess.open(path,FileAccess.READ)
	var entry: Dictionary = file.get_var(false)
	file.close()
	var current: Dictionary = entry.payload.duplicate(true)
	var old: Dictionary = current.core.duplicate(true)
	old.merge(current.optional)
	var v1 := {"format":"SIFT","version":1,"state":old,"rng":current.rng,"events":["以前のログ"]}
	_write_envelope({"payload":v1,"checksum":Save._digest(v1)})
	var unmodified := Save.read(config,path)
	_expect(unmodified.error == OK and Save.signature(unmodified.game) == Save.signature(sample),"初期形式を新しい読み込み処理で移行できる")
	current.optional.erase("_compute_window")
	current.optional.erase("coach_seen")
	_write_envelope({"payload":current,"checksum":Save._digest(current)})
	var before_window := Save.read(config,path)
	_expect(before_window.error == OK and before_window.game.compute_goal() == int(config.compute.initial_goal)
		and before_window.coach_seen.is_empty(),
		"接続履歴が無い旧v2セーブも既存の目標で再開する")
	current.optional.position = Vector2i(100000,100000)
	current.optional.registered_base = current.optional.position
	current.optional._ally_layout = {"sift":Vector2i(-1,-1)}
	current.optional.protocols.sift = [{"target":"removed-target","action":"guard"}]
	current.optional.compute_intake = {"legacy":true}
	current.optional.erase("hp")
	current.optional._budgets = {"old_category":20}
	current.optional["future_extra"] = 5
	current.optional.coach_seen = {"map":true,"future_guide":true,"tactical":"invalid","loadout":false}
	current.erase("rng")
	_write_envelope({"payload":current,"checksum":Save._digest(current)})
	var adjusted := Save.read(config,path)
	if _expect(adjusted.error == OK and adjusted.adjusted,"旧配置や無い補助情報を吸収して続きから遊べる"):
		var restored: Session = adjusted.game
		_expect(adjusted.coach_seen == {"map":true},"未知・不正な案内だけを除き、有効な履歴を残す")
		_expect(restored.campaign_stage == 2 and restored._levels.sift == 7 and restored._experience.sift == 8 and restored.inventory == sample.inventory,
			"進行、成長、所持品・合成の記録は更新で変わらない")
		_expect(restored.position == restored.registered_base and restored.connected_facilities.has(restored.position) and restored._ally_layout.is_empty()
			and restored.protocols.sift.is_empty() and restored.compute_intake.is_empty() and restored.hp.sift == restored.stats("sift").hp,
			"旧座標では接続済みのノードへ戻り、配置・旧設定・HPは現行ルールに合わせる")
	current.erase("optional")
	_write_envelope({"payload":current,"checksum":Save._digest(current)})
	_expect(Save.read(config,path).error == OK,"補助セクションが丸ごと無くてもコアだけで再開できる")
	current.core.erase("_levels")
	_write_envelope({"payload":current,"checksum":Save._digest(current)})
	_expect(Save.read(config,path).error == ERR_FILE_CORRUPT,"必須の育成情報が欠けた場合は上書きせず拒否する")
	Save.write(sample,path)

# REQ-062-S02
func _corrupt_or_incompatible(config: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.READ)
	var envelope: Dictionary = file.get_var(false)
	file.close()
	envelope.payload.version += 1
	_write_envelope(envelope)
	_expect(Save.read(config,path).error == ERR_FILE_UNRECOGNIZED,"対応していない保存形式を区別する")
	envelope.payload.version -= 1
	envelope.payload.core.cycles = "not a cycle"
	envelope.checksum = Save._digest(envelope.payload)
	_write_envelope(envelope)
	_expect(Save.read(config,path).error == ERR_FILE_CORRUPT,"構造が読めても不正な必須情報を拒否する")
	envelope.payload.core.cycles = 0
	envelope.checksum = Save._digest(envelope.payload)
	envelope.payload.rng._fusion_rng += 1
	_write_envelope(envelope)
	_expect(Save.read(config,path).error == ERR_FILE_CORRUPT,"長さが同じでもチェックサムの不一致を拒否する")
	file = FileAccess.open(path,FileAccess.WRITE)
	file.store_32(99)
	file.store_32(0)
	file.close()
	var damaged := Save.read(config,path)
	_expect(damaged.error == ERR_FILE_CORRUPT and damaged.game == null,"途中で欠損した保存の読込では新しい状態を返さない")

func _write_envelope(envelope: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_var(envelope,false)
	file.close()

func _expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition
