extends SceneTree

const Save := preload("res://game/save_slot.gd")
const Capacity := preload("res://game/capacity.gd")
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
	_gear_round_trip(config)
	_compute_round_trip(config)
	_check_resource_round_trip(config)
	_check_weapon_reprice_round_trip(config)
	_check_signal_round_trip(config)
	_defeated_forms_round_trip(config)
	_guard_form_round_trip(config)
	_battle_guide_round_trip(config)
	_check_legacy_protocol_counter(config)
	_check_resize_refill_round_trip(config)
	_update_compatibility(config)
	_retired_cleanse_round_trip(config)
	_check_old_version_rejected(config)
	_expect(Save.write(Session.new(config,926),path) == OK,"検証用に現行形式の保存を作る")
	_corrupt_or_incompatible(config)
	DirAccess.remove_absolute(path)
	print("セーブ検証: %d 件、失敗 %d 件" % [checks,failures])
	quit(0 if failures == 0 else 1)

# REQ-033-S07
func _battle_guide_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,8614)
	_expect(Save.write(game,path,{"battle_allies":true,"battle":true}) == OK,"確認済みの初戦ガイドを保存する")
	var restored := Save.read(config,path)
	_expect(restored.error == OK and restored.coach_seen == {"battle_allies":true,"battle":true},
		"味方欄と自動戦闘の案内を表示済みとして再開する")

# REQ-085-S02, REQ-085-S03
func _defeated_forms_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,745)
	if not _expect(game.start_battle(["drone","drone","drone","drone"],false),"同じ機械の4個体と交戦する"):
		return
	var battle := game.combat
	for index in 3:
		var enemy: Dictionary = battle.enemies[index]
		enemy.attack_attribute = "cut" if index < 2 else "impact"
		enemy.armor_attribute = "cyber"
		enemy.statuses = {"shock":[{"turns":4-index}]} if index == 0 else {"burn":[{"turns":3}]}
		battle._damage(battle.allies[0],enemy,enemy.hp,{})
		enemy.statuses.clear()
	battle.result = "retreat"
	game._settle_battle()
	var decline: Array = []
	decline.resize(game.loot.size())
	decline.fill(false)
	_expect(game.confirm_loot(decline),"戦闘を精算する")
	var row: Dictionary = game.collection_entries("units").filter(func(r): return r.key == "enemy_drone").front()
	var forms: Array = row.get("forms",[])
	if _expect(forms.size() == 2,"未撃破を除き、属性違いだけが別の姿として記録される"):
		_expect(forms[0].offense.has("cut") and forms[1].offense.has("impact") and forms[0].defense.has("cyber")
			and not forms[0].has("active") and not forms[1].has("active"),
			"撃破時の攻防属性だけを記録し、受けた異常は持ち込まない")
	_expect(Save.write(game,path) == OK,"撃破した姿を含むセーブを書ける")
	var result := Save.read(config,path)
	if _expect(result.error == OK,"撃破した姿を含むセーブを読める"):
		var loaded: Dictionary = result.game.collection_entries("units").filter(func(r): return r.key == "enemy_drone").front()
		_expect(loaded.get("forms",[]).size() == 2 and loaded.get("forms") == forms,"姿の属性と輪郭を再起動後も維持する")
	var file := FileAccess.open(path,FileAccess.READ)
	var envelope: Dictionary = file.get_var(false)
	file.close()
	var legacy_poses: Array = envelope.payload.optional._defeated_forms.enemy_drone
	legacy_poses.append(legacy_poses[0].merged({"active":["shock"]}))
	legacy_poses.append(legacy_poses[0].merged({"active":["delay"]}))
	_write_envelope({"payload":envelope.payload,"checksum":Save._digest(envelope.payload)})
	var old_poses := Save.read(config,path)
	if _expect(old_poses.error == OK,"状態付きの旧セーブを読める"):
		var old_row: Dictionary = old_poses.game.collection_entries("units").filter(func(r): return r.key == "enemy_drone").front()
		_expect(old_row.forms == forms,"状態だけが違っていた旧記録を同じ形にまとめ、攻撃属性の違いは残す")
	envelope.payload.optional.erase("_defeated_forms")
	_write_envelope({"payload":envelope.payload,"checksum":Save._digest(envelope.payload)})
	var legacy := Save.read(config,path)
	if _expect(legacy.error == OK,"姿を含まないセーブも読める"):
		var legacy_row: Dictionary = legacy.game.collection_entries("units").filter(func(r): return r.key == "enemy_drone").front()
		_expect(legacy_row.collected and legacy_row.get("forms",[]).is_empty(),"従来の撃破済みだけ維持し、姿を作らない")
	var skipped := Session.new(config,746)
	skipped.developer.skip_battle = true
	_expect(skipped.start_battle(["drone"],false),"検証用スキップを実行できる")
	var preview: Dictionary = skipped.collection_entries("units",true).filter(func(r): return r.key == "enemy_drone").front()
	_expect(preview.get("forms",[]).is_empty(),"スキップと全件表示では撃破した姿を追加しない")

# REQ-085-S02, REQ-085-S03
func _guard_form_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,747)
	var guard_site: Dictionary = {}
	var point := ""
	for key: String in config.campaign.rematch_index:
		if config.campaign.rematch_index[key].group[0] == "guard":
			guard_site = config.campaign.rematch_index[key]
			point = key
			break
	if not _expect(not guard_site.is_empty(),"高出力警備AIの再戦を選べる"):
		return
	var xy := point.split(",")
	game.position = Vector2i(int(xy[0]),int(xy[1]))
	if not _expect(game.start_battle(guard_site.group,false,guard_site),"再戦の編成で交戦する"):
		return
	var battle := game.combat
	var enemy: Dictionary = battle.enemies[0]
	enemy.hp = 1
	enemy.statuses = {"burn":[{"turns":1,"amount":10,"source":battle.allies[0]}],"delay":[{"turns":3}]}
	var event := battle._tick_damage(enemy)
	_expect(event.get("defeated",false),"延焼の最後の継続ダメージで撃破する")
	enemy.statuses.clear()
	battle.result = "retreat"
	game._settle_battle()
	var decline: Array = []
	decline.resize(game.loot.size())
	decline.fill(false)
	_expect(game.confirm_loot(decline) and Save.write(game,path) == OK,"撃破を精算して保存する")
	var loaded := Save.read(config,path)
	if _expect(loaded.error == OK,"再戦の姿を含むセーブを読める"):
		var id := "rematch_" + point.replace(",","_")
		var row: Dictionary = loaded.game.collection_entries("units").filter(func(r): return r.key == id).front()
		_expect(row.collected and row.forms.size() == 1 and row.forms[0].limit and not row.forms[0].has("active"),
			"撃破時の付着状態を記録せず、解除形態の外周は維持する")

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

# REQ-001-S03, REQ-062-S02
func _gear_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,661)
	var equipped: Array[int] = []
	for key: String in ["scatter","focus_lens"]:
		var id := game.grant(key)
		if not _expect(game.equip(id,"sift"),"3個以上を容量内で採用する: " + key):
			return
		equipped.append(id)
	var action := "gear:%d" % equipped[0]
	_expect(game.set_line("sift",0,"enemy",action) and Save.write(game,path) == OK,"追加の武器を設定して保存する")
	var result := Save.read(config,path)
	if _expect(result.error == OK,"保存したギアとプロトコルを復元する"):
		_expect(result.game.inventory == game.inventory and result.game.module_usage() == game.module_usage()
			and result.game.protocols.sift[0].action == action,"3個以上の装備、容量と個体別の武器を維持する")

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

# REQ-062-S02, REQ-027-S02
func _check_resource_round_trip(config: Dictionary) -> void:
	var before_update := config.duplicate(true)
	before_update.initial_budgets = {"maintenance":35,"storage":55,"facility":10}
	before_update.facilities["1,1"].connection_cost = 1
	var game := Session.new(before_update,88)
	game.maintenance -= 1
	var remaining := game.maintenance
	var plan := game.capacity_budget()
	plan.maintenance += 1
	plan.storage -= 1
	var item := game.grant("actions")
	_expect(game.apply_capacity_plan(plan) and game.equip(item,"sift") and game.maintenance == remaining,
		"新しい予算と採用状態を作る")
	_expect(Save.write(game,path) == OK,"初期配分の更新前に編集した配分を保存する")
	var saved_bytes := FileAccess.get_file_as_bytes(path)
	var result := Save.read(config,path)
	if _expect(result.error == OK and not result.adjusted,"新しい初期値の設定から現行セーブを読み込める"):
		_expect(result.game.capacity_budget() == plan and result.game.module_usage() == game.module_usage()
			and result.game.inventory == game.inventory and result.game.maintenance == remaining
			and result.game.maintenance_limit() == game.maintenance_limit() and result.game.reserve_limit() == game.reserve_limit(),
			"保存した配分、採用品、エネルギーの残量と上限、保管枠を復元する")
	_expect(FileAccess.get_file_as_bytes(path) == saved_bytes,"ロードでセーブデータを書き換えない")

# REQ-062-S02
func _check_weapon_reprice_round_trip(config: Dictionary) -> void:
	var old_config := config.duplicate(true)
	# 切替前の容量でストレージ予算を使い切っていた個体を復元する。
	old_config.items.coil.cost = 6
	var game := Session.new(old_config,88)
	var weapon := game.grant("coil","sift")
	var action := "gear:%d" % weapon
	game.protocols.sift = [{"target":"enemy","action":action}]
	var budget := game.budget_minimum()
	budget.maintenance += game.total_capacity()-Capacity.total(budget)
	if not _expect(game.apply_capacity_plan(budget),"再価格付け前のストレージ上限の編成を作る"):
		return
	game.maintenance = game.maintenance_limit()-3
	_expect(game.switch_cluster(1) and game.switch_cluster(0),"移行前の同じ上限配分を別枠にも保存する")
	if not _expect(Save.write(game,path) == OK,"旧価格で編成を保存する"):
		return
	var old_bytes := FileAccess.get_file_as_bytes(path)
	var result := Save.read(config,path)
	if not _expect(result.error == OK,"武器の容量更新後も現在のセーブを読める"):
		return
	var restored: Session = result.game
	var revised := restored.capacity_budget()
	_expect(result.adjusted and revised.storage == budget.storage+1 and revised.maintenance == budget.maintenance-1
		and revised.facility == budget.facility and restored.maintenance == game.maintenance,
		"空きのエネルギー予算1を装備の新価格へ配分し、残エネルギーは増やさない")
	_expect(restored.module_instance(weapon).owner == "sift" and restored.protocols.sift[0].action == action
		and restored.inventory == game.inventory and FileAccess.get_file_as_bytes(path) == old_bytes,
		"採用品と設定とセーブファイルを保持する")
	_expect(restored.cluster_saved(1) and not restored.switch_cluster(1)
		and restored.cluster_index() == 0 and restored.capacity_budget() == revised,
		"容量が足りなくなった保存枠は消さず、切替時も現行の編成を守る")

# REQ-001-S02
func _check_resize_refill_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,88)
	var original := game.capacity_budget()
	var smaller := original.duplicate()
	smaller.maintenance -= 4
	smaller.storage += 4
	game.maintenance -= 2
	_expect(game.apply_capacity_plan(smaller) and game.maintenance == game.maintenance_limit()
		and Save.write(game,path) == OK,"消費した後で縮小し、表示上満タンの状態を保存する")
	var loaded := Save.read(config,path)
	if _expect(loaded.error == OK and not loaded.adjusted,"縮小済みの状態を復元する"):
		var resumed: Session = loaded.game
		var remaining := resumed.maintenance
		_expect(resumed.apply_capacity_plan(original) and resumed.maintenance == remaining,
			"読込を挟んでも再拡張でエネルギーを補充しない")

# REQ-062-S02
func _check_old_version_rejected(config: Dictionary) -> void:
	var game := Session.new(config,926)
	_expect(Save.write(game,path) == OK,"新しい保存形式で保存する")
	var file := FileAccess.open(path,FileAccess.READ)
	var payload: Dictionary = file.get_var(false).payload
	file.close()
	payload.version = 4
	payload.optional._budgets = {"maintenance":30,"modules":30,"storage":30,"facility":10}
	_write_envelope({"payload":payload,"checksum":Save._digest(payload)})
	var bytes := FileAccess.get_file_as_bytes(path)
	_expect(Save.read(config,path).error == ERR_FILE_UNRECOGNIZED and FileAccess.get_file_as_bytes(path) == bytes,
		"旧形式を変更せずに読み込みを拒否する")

func _update_compatibility(config: Dictionary) -> void:
	var sample := Session.new(config,123)
	sample._levels.sift = 7
	sample._experience.sift = 8
	sample.campaign_stage = 2
	sample._grow_capacity_budget(sample.total_capacity()-Capacity.total(sample._budgets))
	sample.inventory[0]["fusion_count"] = 1
	sample.inventory[0]["fusion_gains"] = {"value":2}
	_expect(Save.write(sample,path) == OK,"更新前の育成・合成入りセーブを作る")
	var file := FileAccess.open(path,FileAccess.READ)
	var entry: Dictionary = file.get_var(false)
	file.close()
	var current: Dictionary = entry.payload.duplicate(true)
	current.optional.erase("_compute_window")
	current.optional.erase("coach_seen")
	_write_envelope({"payload":current,"checksum":Save._digest(current)})
	var before_window := Save.read(config,path)
	_expect(before_window.error == OK and before_window.game.compute_goal() == int(config.compute.initial_goal)
		and before_window.coach_seen.is_empty(),
		"接続履歴が無い現行版のセーブも既存の目標で再開する")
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

# REQ-059-S08
func _retired_cleanse_round_trip(config: Dictionary) -> void:
	var legacy := config.duplicate(true)
	legacy.items.sanitize_code = {"name":"汎用解除","kind":"skill","stat":"skill","value":"sanitize","cost":4}
	legacy.skills.sanitize = {"name":"汎用解除","effect":"cleanse","power":1,"cost":2}
	var game := Session.new(legacy,6423)
	var id: int = game.grant("sanitize_code","sift")
	var reserve: int = game.grant("sanitize_code")
	game.grant("actions","sift")
	game.triggers.sift = [{"condition":"ally_status_virus","action":"skill:sanitize"},
		{"condition":"ally_status_burn","action":"skill:sanitize"}]
	_expect(Save.write(game,path) == OK,"旧品を採用した状態で現行形式のセーブを作る")
	var restored := Save.read(config,path)
	if not _expect(restored.error == OK and restored.adjusted,"汎用解除があっても他の探索記録を失わず再開する"):
		return
	var loaded: Session = restored.game
	_expect(loaded.seed == game.seed and loaded.position == game.position and loaded.inventory.size() == game.inventory.size()
		and loaded.module_instance(id).key == "purge_virus" and loaded.module_instance(id).owner == "sift"
		and loaded.module_instance(reserve).key == "purge_shock","個体番号と採用先を維持し、専用品へ置換する")
	_expect(loaded.triggers.sift == [{"condition":"ally_status_virus","action":"skill:purge_virus"}]
		and not loaded._collected_modules.has("sanitize_code") and loaded._collected_modules.has("purge_virus"),
		"引き継げる設定だけを有効にし、図鑑に旧品を残さない")

# REQ-075-S01
func _check_signal_round_trip(config: Dictionary) -> void:
	var game := Session.new(config,987)
	game._signal_steps = Session.SIGNAL_WALK_INTERVAL-1
	if not _expect(Save.write(game,path) == OK,"信号の歩数を保存できる"):
		return
	var restored: Session = Save.read(config,path).game
	_expect(restored != null and restored._signal_steps == game._signal_steps,"保存前の信号の歩数を引き継ぐ")

# REQ-012-S13
func _check_legacy_protocol_counter(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	game._protocol_wins = 5
	game._protocol_battles = 8
	game._collected_protocols["enemy_any"] = true
	_expect(Save.write(game,path) == OK,"従来形式に変換できる保存を作る")
	var input := FileAccess.open(path,FileAccess.READ)
	var envelope: Dictionary = input.get_var()
	input.close()
	envelope.payload.optional.erase("_protocol_battles")
	envelope.checksum = Save._digest(envelope.payload)
	_write_envelope(envelope)
	var loaded := Save.read(config,path)
	_expect(loaded.error == OK and loaded.game._protocol_battles == 5 and loaded.game.protocol_target_visible("enemy_any"),
		"過去の戦闘数がなければ確認できる勝利数を使い、取得した条件は保つ" + str([loaded.error, loaded.game.get("_protocol_battles") if loaded.game != null else -1, loaded.game.protocol_target_visible("enemy_any") if loaded.game != null else false, envelope.payload.core.get("_protocol_wins")]))
