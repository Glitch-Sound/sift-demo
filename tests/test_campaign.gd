extends SceneTree

const Save := preload("res://game/save_slot.gd")
const Locale := preload("res://game/localization.gd")
const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Campaign := preload("res://game/campaign.gd")
const FieldEncounters := preload("res://game/field_encounters.gd")
const Formation := preload("res://game/battle_formation.gd")
const Combat := preload("res://game/combat.gd")
const Capacity := preload("res://game/capacity.gd")
const Collections := preload("res://game/collection_catalog.gd")
const DIRECTIONS := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const STORY_KINDS := ["relay","relay","relay","probe","final"]

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

# REQ-048-S01
func _run() -> void:
	var original := Tuning.read()
	var setup := Tuning.read_campaign()
	if not _expect(String(original.get("error","")).is_empty() and String(setup.get("error","")).is_empty(),"既存区画と4ブロックを読み込む: " + String(setup.get("error",""))):
		quit(1)
		return
	var config: Dictionary = setup.data
	var campaign: Dictionary = config.campaign
	if OS.get_cmdline_user_args().has("--probe-survivor-roles"):
		_check_survivor_field_roles(config)
		print("生存者の通常遭遇: %d件、失敗%d件" % [checks,failures])
		quit(int(failures > 0))
		return
	_check_ai_rear_positions(config)
	if OS.get_cmdline_user_args().has("--probe-ai-rear"):
		print("AI後方配置: %d 件、失敗 %d 件" % [checks,failures])
		quit(int(failures > 0))
		return
	_check_signal_walk(config)
	_check_signal_shortest(config)
	_check_nearby_ai_signal(config)
	if OS.get_cmdline_user_args().has("--probe-ai-signal"):
		print("AI信号の経路: %d 件、失敗 %d 件" % [checks,failures])
		quit(int(failures > 0))
		return
	_check_status_shields(config)
	if OS.get_cmdline_user_args().has("--probe-status-shield"):
		print("状態シールド: %d 件、失敗 %d 件" % [checks,failures])
		quit(int(failures > 0))
		return
	_check_weapon_families(config)
	_check_module_copy(config)
	_check_module_series_order(config)
	_check_support_pairs(config)
	_check_repeatable_archives(config)
	_check_revisit_compute(config)
	_check_reward_sampling(config)
	_check_hate_archives(config)
	_check_weapon_scope_and_fusion(config)
	_check_board_distance(config)
	_check_ally_ranks(config)
	_check_weapon_success(config)
	_check_paid_weapon_accuracy(config)
	_check_defense_and_support(config)
	_check_unit_passives(config)
	_check_log_locations(config)
	_check_read_log(config)
	_check_open_campaign_paths(original.data,config)
	_check_invalid_config(original.data)
	_check_labyrinth(original.data,config)
	_check_node_spacing(original.data,config)
	_check_battle_profiles(config)
	_check_enemy_stat_scale(original.data)
	_check_developer_rules(config)
	_check_developer_endings(config)
	_check_developer_energy(config)
	_check_freight_passage(config)
	_check_level_and_rematches(_deterministic_config(config))
	_check_ai_defeat_notices(config)
	_check_first_encounters(config)
	_check_regional_pressure(config)
	_check_campaign_attack_pressure(original.data,config)
	_check_reference_xp(config)
	_check_progression_and_drop_floor(config)
	_check_field_protection(config)
	_check_field_patterns(config)
	_check_survivor_field_roles(config)
	_check_enemy_follow_ups(config)
	_expect(not original.data.has("campaign") and original.data.progression.level_cap == 10,"従来の読み込みは従来の区画と上限を維持する")
	var dimensions_valid: bool = config.map.size() == 50 and config.map.all(func(row): return row.length() == 50)
	if not _expect(dimensions_valid and campaign.blocks.size() == 4,"25×25の4ブロックを50×50の地図として読み込む"):
		quit(1)
		return
	var required := _staged(campaign.sites)
	var gates := _staged(campaign.gates)
	var optional: Array = campaign.sites.filter(func(site): return site.kind == "optional")
	var bosses_by_block := [0,0,0,0]
	for site in campaign.sites:
		var block := Campaign.block_number(_point(site.at))
		if block > 0:
			bosses_by_block[block-1] += 1
	if not _expect(required.size() == 5 and gates.size() == 4 and bosses_by_block == [6,6,6,6]
			and campaign.site_index.size() == campaign.sites.size() and campaign.gate_index.size() == gates.size(),
			"各ブロックに6つの専用戦闘、全体でゲート4箇所を登録する"):
		quit(1)
		return
	for index in STORY_KINDS.size():
		_expect(required[index].kind == STORY_KINDS[index] and int(required[index].stage) == index + 1,
			"本筋の専用戦闘はリレー、監査、最終AIの順: %d" % (index + 1))
	for i in gates.size():
		_expect(int(gates[i].stage) == i + 1,"ゲートの解除順: %d" % (i + 1))
	_check_admin_entrances(config)
	_check_progression_features(_deterministic_config(config))
	_check_roster_routes(_deterministic_config(config))
	config = _deterministic_config(config)
	var game := Session.new(config,int(config.seed))
	_expect(game.sector_number(Vector2i(24,24)) == 1 and game.sector_number(Vector2i(25,24)) == 2
		and game.sector_number(Vector2i(25,25)) == 3 and game.sector_number(Vector2i(24,25)) == 4,
		"継ぎ目の前後で4ブロックを区別する")
	_check_route(game,required,gates,optional)
	_check_preserve(config,required.back())
	print("4ブロック検証: %s (%d件、失敗%d件)" % ["成功" if failures == 0 else "失敗",checks,failures])
	quit(0 if failures == 0 else 1)

## 専用戦闘とゲートを確実に検証するための調整。通常の勝率や攻略時の資源量は測らない。
func _deterministic_config(original: Dictionary) -> Dictionary:
	var config := original.duplicate(true)
	config.base_maintenance = 10000
	config.retreat = {"base_percent":100,"spd_percent_per_point":0}
	config.module_drops = {"one_percent":0,"two_percent":0}
	config.compute.enemy_drop_percent = 0
	for region in config.regions:
		region.chance = 0
		region.patrol_chance = 0
	for key in config.characters:
		config.characters[key].attack = 10000
		config.characters[key].hp = 10000
		config.characters[key].armor = 10000
		config.characters[key].speed = 10000
		config.characters[key].cyb = 10000
	for block in config.campaign.blocks:
		for phase in ["normal","released"]:
			block[phase].chance = 0
			block[phase].patrol_chance = 0
			block[phase].module_drops = {"one_percent":0,"two_percent":0}
			block[phase].compute = {"enemy_drop_percent":0,"chest_drop_percent":100,"chest_amount":1 if phase == "normal" else 7}
	return config

# REQ-005-S03
func _check_open_campaign_paths(base: Dictionary, config: Dictionary) -> void:
	var former := 0
	for y in base.map.size():
		for x in 24:
			if base.map[y][x] not in ["D","X"]:
				continue
			former += 1
			_expect(config.map[y][x] == ".","元の扉と障害物を普通の通路にした: %d,%d" % [x,y])
	_expect(former > 0 and config.map.all(func(row): return not row.contains("X") and not row.contains("D")),
		"4ブロック版には扉と障害物が残らない")
	var game := Session.new(_deterministic_config(config),7419)
	game.position = Vector2i(3,1)
	var before := game.maintenance
	_expect(game.move(Vector2i.RIGHT) and game.position == Vector2i(4,1)
		and game.maintenance == before-game.move_cost() and game.opened.is_empty(),
		"隣の元障害物には通常の移動費だけで入れる")

func _check_invalid_config(base: Dictionary) -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(Tuning.CAMPAIGN_PATH))
	if not _expect(layout is Dictionary,"生のブロック定義を読み直せる"):
		return
	var broken: Dictionary = layout.duplicate(true)
	broken.sites.pop_back()
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"各ブロックの専用戦闘数が不足すると拒否する")
	broken = layout.duplicate(true)
	broken.sites[0].at = [17,1]
	_expect(String(Campaign.compose(base,broken).error).contains("手前の必須AI"),"境界から離れた必須AIを拒否する")
	broken = layout.duplicate(true)
	broken.sites[0].group = ["unknown_enemy"]
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"不明なボス編成を拒否する")
	broken = layout.duplicate(true)
	broken.gates[0].stage = 2
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"初期段階で次の必須戦闘に到達できないデータを拒否する")
	broken = layout.duplicate(true)
	broken.blocks[0].routes.append([[24,9],[25,9]])
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"進行ゲートでない境界の開口を拒否する")
	broken = layout.duplicate(true)
	broken.minimum_admin_gate_gap = 50
	_expect(String(Campaign.compose(base,broken).error).contains("管理者入口の間隔"),"設定より近い管理者入口を拒否する")
	broken = layout.duplicate(true)
	broken.exterior[0].route[0] = [15,1]
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"本編へはみ出す外部区画の設定を拒否する")
	broken = layout.duplicate(true)
	broken.exterior[1].boss.unit = broken.exterior[0].boss.unit
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"最終パッシブを同じユニットへ重複割当しない")

# REQ-055-S04
func _check_node_spacing(base: Dictionary, config: Dictionary) -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tuning.CAMPAIGN_PATH))
	var game := Session.new(config,7419)
	game.campaign_stage = 5
	var patch := _recruit_node(game,"patch")
	_expect(_path(game,patch).size() >= int(layout.minimum_node_steps),
		"開始地点から最初の加入ノードまで設定した最低歩数を確保する")
	layout.blocks[0].nodes["2,1"] = {"name":"近接ノード","connection_cost":3,"recruit":""}
	_expect(String(Campaign.compose(base,layout).error).contains("ノード間隔"),
		"通路上に既存ノードの隣へ置く設定を拒否する")

# REQ-048-S01 / REQ-048-S02
func _check_route(game: Session, required: Array, gates: Array, optional: Array) -> void:
	# 既存の加入とアーカイブへ、実際に地図を移動する。
	var old_chest := Vector2i(3,1)
	var old_node := _recruit_node(game,"pulse")
	var first_passage := Vector2i(4,1)
	if _walk_to_side(game,old_chest).x < 0 or not _step(game,old_chest,true) or not _step(game,first_passage):
		return
	var old_loot: Dictionary = game.inventory.back().duplicate()
	if not _walk(game,old_node) or not _expect(game.connect_facility(old_node),"旧区画の観測ノードに接続できる") \
			or not _walk(game,_recruit_node(game,"patch")):
		return
	if not _expect(game.recruited.has("pulse") and game.recruited.has("patch")
			and game.set_active("pulse",true) and game.set_active("patch",true),
			"既存の2人が同じノードで加入し、稼働3体を揃えられる"):
		return
	if not _expect(game.emptied_chests.has(old_chest) and game.owned_facilities.has(old_node),"旧区画の確保・回収を記録している"):
		return

	var released: Dictionary = game.data.campaign.blocks[3].released_archives
	if not _expect(not released.is_empty(),"監査前の検証対象になる追加アーカイブを定義する"):
		return
	var released_archive := _parse(released.keys()[0])
	_expect(game.tile_at(released_archive) != "C","監査前は追加アーカイブを表示しない")
	# Lv10から先の閾値の境界だけを確認するための専用状態。
	game._levels.sift = 10
	_expect(game.stats("sift").xp_next == 0,"第1ブロックではLv10から先の必要経験値はない")

	var locked_optional: Array = optional.filter(func(site): return int(site.get("min_stage",0)) == 4)
	for site in locked_optional:
		_expect(game.encounter_site(_point(site.at)).is_empty(),"監査前の追加強敵は出現しない")

	for index in required.size():
		var stage := index + 1
		var goal := _point(required[index].at)
		if stage == 4:
			_expect(game.region_at(goal).compute.chest_amount == 1,"監査戦前は通常の調整値を読む")
		var gate := _point(gates[index].at) if index < gates.size() else Vector2i(-1,-1)
		if stage < 4:
			_expect(game.sector_number(goal) == stage and game.sector_number(gate) == stage+1
				and (goal-gate).length_squared() == 1,
				"ブロックの唯一の境界通路を手前側の必須AIが塞ぐ: %d" % stage)
		var near := Vector2i(-1,-1)
		if index < gates.size():
			near = _walk_to_side(game,gate)
			if near.x < 0:
				return
			var energy := game.maintenance
			var cycles := game.cycles
			var discovery := game.discovered.duplicate()
			_expect(game.gate_locked(gate) and not game.move(gate-near) and game.position == near
				and game.maintenance == energy and game.cycles == cycles and game.discovered == discovery,
				"閉じたゲートは移動・消費・帰還・開示を起こさない: %d" % stage)
		if not _walk(game,goal):
			return
		if stage == 1:
			if not _expect(game.interact() and game.try_retreat() and game.summary.result == "retreat"
					and _confirm(game) and game.campaign_stage == 0 and game.story_notice.is_empty()
					and game.gate_locked(gate) and not game.encounter_site(goal).is_empty(),
					"逃走を精算してもリレーの認証は進まず再挑戦できる"):
				return
		if stage == 1:
			_expect(not game.feature_unlocked("travel") and not game.feature_unlocked("fusion"),"逃走の精算では転送も合成も解放されない")
			if not _check_wipe(game,goal,gate) or not _walk(game,goal):
				return
		if not _expect(game.interact(),"専用戦闘を開始できる: %d" % stage):
			return
		if not _resolve(game,goal,stage):
			return
		if stage < 5:
			_expect(game.feature_unlocked(["travel","fusion","restore","admin_key"][stage-1]),"必須ボスの勝利精算で機能が解放される: %d" % stage)
		if stage == 4:
			if not _check_release(game,locked_optional,old_chest,old_node,first_passage,released_archive,old_loot):
				return
		if index < gates.size():
			if not _walk(game,near):
				return
			_expect(not game.gate_locked(gate),"対応する戦闘を精算したゲートだけ通れる: %d" % stage)
			if not _cross_both_ways(game,near,gate):
				return
			_expect(game.position == gate and game.campaign_stage == stage,"解放後は逆方向にも通常移動できる: %d" % stage)
			if stage == 1:
				_expect(game.stats("sift").xp_next == int(game.data.campaign.xp_after_10[0]),
					"第2ブロックに入るとLv10の上限が解放され、戻っても維持する")
	_expect(game.completed and game.campaign_stage == 5 and game.get("ending") == "destroyed","継承システムの破壊を精算して走破を確定する")

# REQ-053-S04
func _check_ai_defeat_notices(config: Dictionary) -> void:
	var quotes: Dictionary = config.campaign.ai_defeat_epilogues
	var names: Array = config.campaign.sites.filter(func(site): return site.kind == "optional").map(func(site): return site.name)
	names.append_array(config.campaign.rematches.map(func(site): return site.get("epilogue_key",site.name)))
	names.append_array(config.campaign.exterior_bosses.values().map(func(site): return site.name))
	names.append(config.enemies.guard.name)
	_expect(quotes.size() == names.size() and names.all(func(ai): return quotes.has(ai)), "個別に出会う未収録の専用AIすべてに固有の撃破後文がある")
	Locale.apply(Locale.ENGLISH)
	_expect(quotes.values().all(func(copy): return Locale.text(copy) != copy), "AI撃破後文はすべて英語で表示できる")
	Locale.apply(Locale.JAPANESE)
	var game := Session.new(config,int(config.seed))
	var optional: Dictionary = config.campaign.site_index["2,9"]
	game.position = Vector2i(2,9)
	if not _expect(game.interact(), "任意AI戦を開始できる"):
		return
	game.combat.result = "retreat"
	game.step_battle()
	_expect(_confirm(game) and game.story_notice.is_empty() and not game.encounter_site(game.position).is_empty(), "逃走を精算しても撃破後文を出さない")
	if not _expect(game.interact(), "逃走後に再挑戦できる"):
		return
	game.combat.skip_as_victory()
	game.combat.allies[0].hp = 1
	game.combat.maintenance = 0
	game.step_battle()
	_expect(game.summary.result == "win" and game.summary.recovery_shortfall and game.story_notice.is_empty()
		and not Save.can_save(game), "勝利直後は戦闘結果を先に表示する")
	var reserves := game.reserve_count()
	_expect(_confirm(game,true) and game.reserve_count() > reserves and not game.return_alert.is_empty()
		and game.position == game.registered_base and not Save.can_save(game), "報酬精算は自動帰還より先で、帰還が済むまで保存できない")
	_expect(game.dismiss_return_alert() and game.story_notice.title == "生活電力監視AI 停止"
		and game.story_notice.detail == "最後に消えたのは、節電を呼びかける表示灯だった\n節電目標は達成された"
		and not Save.can_save(game) and not game._can_explore(), "帰還後に倒したAIの通知を保持し、通知中は探索や保存ができない")
	_expect(game.dismiss_story() and not game.dismiss_story() and Save.can_save(game),
		"通知を閉じると一度だけ探索へ戻せる")
	var path := "user://sift-ai-defeat-%d.dat" % OS.get_process_id()
	var written := Save.write(game,path)
	var loaded := Save.read(config,path)
	DirAccess.remove_absolute(path)
	_expect(written == OK and int(loaded.get("error",-1)) == OK and loaded.game.story_notice.is_empty()
		and loaded.game.encounter_site(Vector2i(2,9)).is_empty(), "保存と再読込で同じ撃破通知を繰り返さない")
	var guard := Session.new(config,int(config.seed))
	guard.position = Vector2i(4,3)
	if not _expect(guard.interact(),"初回の高出力警備AIと交戦できる"):
		return
	Locale.apply(Locale.ENGLISH)
	guard.combat.skip_as_victory()
	guard.step_battle()
	_expect(_confirm(guard) and guard.story_notice.title == "High-Output Guard AI shut down"
		and guard.story_notice.detail == "The first recorded intruder was a resident looking for shelter\nThe building was the only thing under protection"
		and guard.dismiss_story() and guard.guard_post(Vector2i(4,3)).is_empty(), "最初の警備AIも英語で通知し、再戦の発生は変えない")
	var rematch := Session.new(config,int(config.seed))
	rematch.campaign_stage = 4
	rematch.position = Vector2i(4,3)
	for unit: String in ["patch","pulse"]:
		rematch.recruited.append(unit)
		rematch._init_character(unit)
		rematch.active.append(unit)
	if _expect(rematch.interact() and rematch.combat.enemies[0].name == "高出力警備AI","再戦の高出力警備AIと短い名前で交戦できる"):
		rematch.combat.skip_as_victory()
		rematch.step_battle()
		_expect(_confirm(rematch) and rematch.story_notice.get("title") == "High-Output Guard AI shut down"
			and rematch.story_notice.get("detail") == Locale.text("警備出力の上限は解除された\n誰を守るのかを確認する処理は、追加されなかった"),"再戦は短い英語名で、初戦とは異なる再戦専用の撃破文を表示する")
	Locale.apply(Locale.JAPANESE)

func _check_wipe(game: Session, site: Vector2i, gate: Vector2i) -> bool:
	if not _expect(game.interact(),"再挑戦で専用戦闘を開ける"):
		return false
	# 戦闘不能の境界を検証するので、ここだけ味方側HPを事前に0へ固定する。
	for ally in game.combat.allies:
		ally.hp = 0
	game.step_battle()
	return _expect(game.summary.get("result") == "wipe" and _confirm(game)
		and game.position == game.registered_base and game.campaign_stage == 0 and game.story_notice.is_empty()
		and game.gate_locked(gate) and not game.encounter_site(site).is_empty(),
		"全滅を精算してもゲートは閉じたまま、帰還後に再挑戦できる")

func _cross_both_ways(game: Session, near: Vector2i, gate: Vector2i) -> bool:
	var far := gate + (gate-near)
	if not _step(game,gate) or not _step(game,far) or not _step(game,gate) or not _step(game,near):
		return false
	return _step(game,gate)

# REQ-052-S02
func _resolve(game: Session, site: Vector2i, next_stage: int, guaranteed_rewards := []) -> bool:
	var before := game.campaign_stage
	if next_stage == 5 and not _check_final_enemy(game):
		return false
	for i in 1000:
		if game.combat == null:
			break
		game.step_battle()
	if not _expect(game.combat == null and game.summary.get("result") == "win","実際の行動と勝敗判定で専用戦闘に勝つ: %d" % next_stage):
		return false
	_expect(game.campaign_stage == before and not game.completed and game.story_notice.is_empty(),
		"戦闘に勝っただけでは報酬・進行・完了を確定しない: %d" % next_stage)
	if next_stage == 4 and before < next_stage:
		_expect(game.summary.get("campaign_name") == "文明維持AI","戦闘結果でも中枢のAI固有名を保持する")
	_expect(game.loot.size() == guaranteed_rewards.size(),"追加強敵は設定数の報酬候補を抽選する")
	for index in guaranteed_rewards.size():
		_expect(game.data.items[game.loot[index]].kind == game.data.items[guaranteed_rewards[index]].kind,
			"追加強敵の報酬は設定した分類に沿う")
	var reserve_before := game.reserve_count()
	if not _expect(_confirm(game,not guaranteed_rewards.is_empty()) and game.campaign_stage == next_stage,"結果を確定して進行を更新する: %d" % next_stage):
		return false
	_expect(game.encounter_site(site).is_empty(),"撃破確定後の専用戦闘は再出現しない")
	_expect(game.completed == (next_stage == 5),"継承システム以外の勝利では走破しない")
	if next_stage == 5:
		_expect(game.ending == "destroyed" and game.story_notice.title == "走破完了：新しい文明" and String(game.story_notice.detail).contains("自分たちの手で新しい文明"),"破壊の結末を表示する")
	if not guaranteed_rewards.is_empty():
		_expect(game.reserve_count() == reserve_before + 1,"任意の強敵の報酬を確定すると予備に入る")
	_expect(not game.story_notice.is_empty() and (before != next_stage or game.story_notice.get("ai_defeat",false)),
		"必須の進行または任意AIの初回撃破を精算後に通知する")
	if next_stage > before and next_stage < 5:
		_expect(game.story_notice.get("question") == game.data.campaign.blocks[next_stage-1].question,"必須ボスの勝利精算で対応する問いを出す: %d" % next_stage)
		if next_stage <= 2:
			var feature := "ファストトラベルを解放" if next_stage == 1 else "モジュール合成を解放"
			_expect(String(game.story_notice.detail).ends_with("\n"+feature),"勝利通知にはそのブロックで開いた機能だけを表示する: %d" % next_stage)
	else:
		_expect(not game.story_notice.has("question"),"任意の戦闘と結末では問いを再表示しない")
	if not game.story_notice.is_empty():
		_expect(not game.move(Vector2i.RIGHT),"進行の通知を閉じるまで移動しない")
		_expect(game.dismiss_story() and game.story_notice.is_empty(),"進行の通知を閉じられる")
	return true

# REQ-048-S02
func _check_release(game: Session, optional: Array, old_chest: Vector2i, old_node: Vector2i, old_passage: Vector2i, archive: Vector2i, old_loot: Dictionary) -> bool:
	_expect(game.emptied_chests.has(old_chest) and game.owned_facilities.has(old_node)
		and game.connected_facilities.has(old_node) and game.inventory.has(old_loot)
		and game.tile_at(old_passage) == "." and game.discovered.has(old_passage) and game.discovered.has(old_chest) and game.recruited.has("patch"),
		"監査後も既存の地図・確保・取得・加入を保持する")
	# REQ-048-S03
	_expect(game.region_at(game.position).compute.chest_amount == 7
		and game.region_at(Vector2i(3,1)).compute.chest_amount == 7,
		"監査後の調整値は現在のブロックだけでなく旧ブロックにも適用される")
	if not _expect(not optional.is_empty(),"監査後に出現する追加強敵がある"):
		return false
	for entry in optional:
		_expect(not game.encounter_site(_point(entry.at)).is_empty(),"監査後に追加強敵が出現する")
	var target := _point(optional[0].at)
	if not _walk(game,target) or not _expect(game.interact(),"監査後の追加強敵と交戦できる"):
		return false
	if not _resolve(game,target,4,optional[0].reward):
		return false
	var near := _walk_to_side(game,archive)
	if near.x < 0:
		return false
	var compute_before := game.compute_held
	return _step(game,archive) and _expect(game.emptied_chests.has(archive)
		and game.compute_held == compute_before + int(game.data.campaign.released_revisit.archive_compute),
		"解放後のアーカイブを開けると、解放後の量の演算資源を受け取る")

func _confirm(game: Session, keep_first := false) -> bool:
	var decisions: Array[bool] = []
	decisions.resize(game.loot.size())
	decisions.fill(false)
	if keep_first and not decisions.is_empty():
		decisions[0] = true
	return game.confirm_loot(decisions)

func _step(game: Session, point: Vector2i, keep_first := false) -> bool:
	var direction := point - game.position
	if game.tile_at(point) in ["D","X"] and not game.opened.has(point):
		if not _expect(game.clear_tile(point),"経路の扉・障害物を解放できる: %s" % point):
			return false
	if not _expect(game.move(direction) and game.position == point,
			"地図を隣接移動で進める: %s → %s (%s)" % [game.position-direction,point,game.notice]):
		return false
	if game.story_notice.has("capacity_bonus") and not _expect(game.dismiss_story(),"通過した探索ログを閉じる"):
		return false
	if not game.recruitment_notice.is_empty() and not _expect(game.dismiss_recruitment(),"加入通知を閉じる"):
		return false
	if not game.loot.is_empty() or game.compute_pending > 0:
		return _expect(_confirm(game,keep_first),"アーカイブの結果を確定できる")
	return _expect(game.combat == null and game.return_alert.is_empty(),"経路用の固定条件ではランダム遭遇・自動帰還が発生しない")

func _walk(game: Session, target: Vector2i) -> bool:
	var steps := _path(game,target)
	if not _expect(game.position == target or not steps.is_empty(),
			"通行可能な経路がある: %s → %s" % [game.position,target]):
		return false
	for point in steps:
		if not _step(game,point):
			return false
	return true

func _walk_to_side(game: Session, destination: Vector2i) -> Vector2i:
	for offset: Vector2i in DIRECTIONS:
		var near := destination + offset
		var steps := _path(game,near,destination)
		if near != game.position and steps.is_empty():
			continue
		for point in steps:
			if not _step(game,point):
				return Vector2i(-1,-1)
		return near
	_expect(false,"指定マスに入らず隣接マスまで到達できる: %s" % destination)
	return Vector2i(-1,-1)

## 見た目ではなく実際のタイルとゲートの状態を読む。歩行は別途 Session.move で検証する。
func _path(game: Session, target: Vector2i, avoid := Vector2i(-1,-1)) -> Array[Vector2i]:
	var cursor := 0
	var open: Array[Vector2i] = [game.position]
	var from := {game.position:game.position}
	while cursor < open.size():
		var point := open[cursor]
		cursor += 1
		if point == target:
			var route: Array[Vector2i] = []
			while point != game.position:
				route.push_front(point)
				point = from[point]
			return route
		for direction: Vector2i in DIRECTIONS:
			var next := point + direction
			if next != avoid and not from.has(next) and game.tile_at(next) != "#" and not game.gate_locked(next):
				open.append(next)
				from[next] = point
	return []

func _staged(entries: Array) -> Array:
	var positive := entries.filter(func(entry): return int(entry.stage) > 0)
	positive.sort_custom(func(a,b): return int(a.stage) < int(b.stage))
	return positive

func _recruit_node(game: Session, unit: String) -> Vector2i:
	for coordinates: String in game.data.facilities:
		if game.data.facilities[coordinates].recruit == unit:
			return _parse(coordinates)
	return Vector2i(-1,-1)

func _point(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]),int(pair[1]))

func _parse(coordinates: String) -> Vector2i:
	var parts := coordinates.split(",")
	return Vector2i(int(parts[0]),int(parts[1]))

func _expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition

# REQ-049-S01
func _check_preserve(config: Dictionary, site: Dictionary) -> void:
	var game := Session.new(config,int(config.seed))
	if not _expect(game.has_method("preserve_system"),"継承システムを戦わずに残す選択がある"):
		return
	var before := game.maintenance
	_expect(not game.call("preserve_system") and not game.completed,"無関係なマスでは結末を選べない")
	game.position = _point(site.at)
	_expect(not game.call("preserve_system") and game.campaign_stage == 0,"AI撃破前は結末を選べない")
	game.campaign_stage = 4
	_expect(game.call("preserve_system") and game.completed and game.campaign_stage == 5 and game.get("ending") == "preserved"
		and game.combat == null and game.maintenance == before and String(game.story_notice.get("detail","")).contains("新しいAIが起動"),"残す選択で戦闘もエネルギー消費もなく補助電力と次のAIが残る")
	_expect(game.dismiss_story() and game.completed and not game.can_decide_inheritance() and not game.interact()
		and not game.call("preserve_system"),"結末の通知を閉じても選び直したり交戦したりできない")

# REQ-049-S02
func _check_final_enemy(game: Session) -> bool:
	return _expect(game.combat.enemies[0].key == "inheritance" and game.combat.enemies.all(func(enemy): return enemy.key != "ai"),
		"後半は旧人類AIの再戦ではなく継承システムと戦う")

# REQ-050-S05
func _check_admin_entrances(config: Dictionary) -> void:
	var spacing: int = int(config.campaign.get("minimum_admin_gate_gap",20))
	var doors: Array = config.campaign.exterior_gates.keys()
	var shortest := 200
	var interior := 0
	for i in doors.size():
		var point: Vector2i = doors[i]
		if point.x not in [0,49] and point.y not in [0,49]:
			interior += 1
		for j in range(i+1,doors.size()):
			var delta: Vector2i = point-doors[j]
			shortest = mini(shortest,absi(delta.x)+absi(delta.y))
	_expect(doors.size() == 9 and interior == 4 and spacing == 14 and shortest >= spacing,
		"9つの管理者入口が外周と内側に分散する: 内側%d、最短%d" % [interior,shortest])
	for region: Dictionary in config.campaign.exterior:
		if not bool(region.get("transfer",false)):
			continue
		var game := Session.new(_deterministic_config(config),7419)
		var door := _point(region.door)
		var exit := _point(region.route[0])
		var choices := DIRECTIONS.filter(func(direction): return game.tile_at(door+direction) != "#")
		if not _expect(choices.size() == 1,"内側の入口はメイン通路を塞がない"):
			continue
		var approach: Vector2i = choices[0]
		game.position = door+approach
		var energy := game.maintenance
		_expect(not game.move(-approach) and game.maintenance == energy and game.tile_at(exit) == "#",
			"管理者キー取得前は内部から入れない")
		game.campaign_stage = 4
		var cost := game.move_cost()
		_expect(game.move(-approach) and game.position == exit and game.maintenance == energy-cost,
			"内部入口を一歩踏むと対応する外側の区画に転送される")
		_expect(game.interact() and game.position == door and game.sector_number(door) == int(region.block),
			"外部の転送点から同じ内部入口へ戻れる")


# REQ-050-S01 / REQ-050-S02 / REQ-050-S03 / REQ-050-S04
func _check_progression_features(config: Dictionary) -> void:
	# 高出力のテスト編成でも、パッシブ解放の前後は上限未満で比較する。
	config.characters.sift.attack = 90
	var counts := [0,0,0,0]
	var recruits := [0,0,0,0]
	for key in config.facilities:
		var index := Campaign.block_number(_parse(key))-1
		counts[index] += 1
		if not String(config.facilities[key].recruit).is_empty():
			recruits[index] += 1
	_expect(counts == [7,9,8,8] and recruits == [2,3,3,0] and config.characters.size() == 9,"32ノードと9ユニットを登録する")
	_expect(config.campaign.get("damaged_index",{}).size() >= 4,"旧区画に破損アーカイブがある")
	_expect(config.campaign.get("exterior_bosses",{}).size() == 9,"本編地図の外側に9区画がある")
	var game := Session.new(config,int(config.seed))
	_expect(not config.facilities.has("2,5") and not config.facilities.has("21,8") and game.tile_at(Vector2i(2,5)) == "." and game.tile_at(Vector2i(21,8)) == ".", "移設した旧ノードのマスは通路として残す")
	var home := game.position
	var other := Vector2i(20,2)
	game.owned_facilities[other] = true
	game.position = other
	_expect(game.connect_facility(other) and not game.fast_travel(home) and not game.feature_unlocked("fusion"),
		"両端が接続済みでも、居住の必須AI撃破前は転送も合成もできない")
	game.campaign_stage = 1
	var material := game.grant("cutter")
	_expect(game.feature_unlocked("travel") and not game.feature_unlocked("fusion") and not game.feature_unlocked("restore")
		and game.fusion_issue(game.module_instance(1),game.module_instance(material)) == "第2ブロックの必須ボス撃破で合成を解放",
		"居住の必須AI撃破後は転送だけが解放され、合成は生産の必須AI撃破まで使えない")
	_expect(not game.fast_travel(Vector2i(2,13)) and game.position == other,"転送解放後も未接続ノードには転送できない")
	game.position = Vector2i(2,13)
	_expect(not game.fast_travel(home),"接続していない出発地からの転送もできない")
	game.position = home
	game.maintenance -= 10
	game.compute_held = 45
	var energy := game.maintenance
	_expect(game.fast_travel(other) and game.position == other and game.maintenance == energy and game.cycles == 0
		and game.compute_held == 45 and game.registered_base == home and game.campaign_stage == 1,
		"居住撃破後の転送は無料で帰還先、資源、周期を変えない")
	game.campaign_stage = 2
	_expect(game.feature_unlocked("fusion") and game.fusion_issue(game.module_instance(1),game.module_instance(material)).is_empty()
		and game.feature_unlocked("travel") and not game.feature_unlocked("restore"),
		"生産の必須AI撃破後に、接続済みノードで合成できる")
	game.position = Vector2i(5,15)
	_expect(not game.restore_archive() and game.maintenance == energy,"破損アーカイブは解放前に復元できない")
	game.campaign_stage = 3
	game.maintenance = 7
	_expect(not game.restore_archive() and game.maintenance == 7,"エネルギーが足りない場合は復元しない")
	game.maintenance = 8
	_expect(game.restore_archive() and game.maintenance == 0 and game.loot.size() == 1
		and config.items[game.loot[0]].weapon.attribute == "cut","復元で設定の費用を払い、候補を開く")
	_expect(_confirm(game) and game.position == home and game.cycles == 1,"復元で使い切った場合は報酬の精算後に帰還する")
	game.position = Vector2i(5,15)
	_expect(not game.damaged_archive(Vector2i(5,15)).is_empty(),"自動帰還で破損アーカイブも未復元に戻る")
	game.dismiss_return_alert()
	_expect(game.restore_archive() and game.compute_pending == 0 and _confirm(game)
		and game.damaged_archive(Vector2i(5,15)).is_empty(),"費用を再度払い復元し、同じ周期には再取得できない")
	game.position = Vector2i(25,12)
	var before := game.total_capacity()
	_expect(_walk(game,_recruit_node(game,"prism")) and game.recruited.has("prism"),"脇道の追加ノードでPROXYが加入する")
	_expect(game.total_capacity() == before+10 and game.stats("prism").level == 1,"追加加入の容量と加入時レベルを別々に反映する")
	var entry := Vector2i(15,0)
	var outside := Vector2i(15,-1)
	_expect(game.gate_locked(entry) and game.tile_at(outside) == "#","管理者キーなしで本編外へ出られない")
	game.campaign_stage = 4
	game.position = Vector2i(15,1)
	_expect(game.move(Vector2i.UP) and game.move(Vector2i.UP) and game.position == outside
		and game.sector_number(outside) == 1 and game.discovered.has(outside),"管理者キーで本編外へ通常移動できる")
	_expect(_walk(game,Vector2i(18,-7)),"管理者ゲートを越えて区画の強敵に到達する")
	for unit in ["patch","pulse"]:
		game.recruited.append(unit)
		game._init_character(unit)
		game.active.append(unit)
	var saved_level: int = game._levels.sift
	game._levels.sift = 19
	_expect(not game.has_method("level_passive") or game.call("level_passive","sift").is_empty(),"Lv19では固有パッシブを習得しない")
	game._levels.sift = 20
	_expect(game.has_method("level_passive") and game.call("level_passive","sift").get("id") == "glitch_switch","REQ-060-S01: Lv20で逐次検証を習得する")
	game._levels.sift = saved_level
	if not _expect(game.interact() and game.try_retreat() and _confirm(game) and game.capstone("sift").is_empty(),"逃走は最終パッシブを解放しない"):
		return
	if not _expect(game.interact(),"外側の強敵に挑める"):
		return
	for i in 1000:
		if game.combat == null:
			break
		game.step_battle()
	_expect(game.summary.get("result") == "win" and game.capstone("sift").is_empty(),"勝利しても精算前は最終パッシブを有効にしない")
	_expect(_confirm(game) and not game.completed and game.campaign_stage == 4 and game.capstone("sift").get("id") == "glitch_retry"
		and game.encounter_site(game.position).is_empty() and game.story_notice.get("ai_defeat",false)
		and game.story_notice.get("receipt",{}).get("title") == "最終パッシブ解放",
		"精算で対応する固有パッシブを解放し、既存の通知内容を撃破後文と一緒に表示する")
	_expect(game.dismiss_story(),"解放通知を閉じる")
	for region in config.campaign.exterior:
		var boss: Dictionary = region.boss
		if boss.unit == "sift":
			continue
		game.position = _point(region.route[0]) if bool(region.get("transfer",false)) else _point(region.door)
		if not _walk(game,_point(boss.at)) or not _expect(game.interact(),"隠し区画のボスを起動: %s" % boss.unit):
			return
		for i in 1000:
			if game.combat == null:
				break
			game.step_battle()
		if not _expect(game.summary.get("result") == "win" and _confirm(game) and not game.capstone(boss.unit).is_empty() and game.dismiss_story(),"対応する既存ユニットだけを解放: %s" % boss.unit):
			return
	_expect(game.unlocked_capstones.size() == 9 and not game.completed and not game.recruited.has("null"),"全9パッシブを解放し、未加入分の解放も保持する")

# REQ-050-S03
func _check_roster_routes(config: Dictionary) -> void:
	var game := Session.new(config,int(config.seed))
	var stages := _staged(config.campaign.sites)
	var entries := [Vector2i(1,1),Vector2i(26,2),Vector2i(38,26)]
	var roles_by_block := [[],[],[]]
	for block in range(1,4):
		game.campaign_stage = block-1
		var entrance: Vector2i = entries[block-1]
		var main := _point(stages[block-1].at)
		for key in config.facilities:
			var node := _parse(key)
			if game.sector_number(node) != block or String(config.facilities[key].recruit).is_empty():
				continue
			var member: String = config.facilities[key].recruit
			roles_by_block[block-1].append(config.characters[member].get("role",""))
			var saved := game.position
			game.position = entrance
			var direct := _path(game,main).size()
			var detour := _path(game,node).size()
			game.position = node
			_expect(detour > 0 and _path(game,main).size()+detour > direct,"加入地点は最短経路から外れる: %s" % key)
			game.position = saved
			if not _walk(game,node):
				return
	for roles: Array in roles_by_block:
		roles.sort()
	_expect(roles_by_block == [["attacker","support"],["attacker","balanced","tank"],["balanced","support","tank"]],"加入する役割はブロック内で重複しない")
	_expect(game.recruited.size() == 9 and game.active == ["sift"],"実移動で9体を加入させても稼働編成は変えない")
	for unit in game.recruited:
		_expect(game.stats(unit).level == 1 and game.stats(unit).xp == 0,"全ユニットがLv1・経験値0で加入する: " + unit)


# REQ-039-S04 / REQ-039-S05 / REQ-051-S04
func _check_battle_profiles(config: Dictionary) -> void:
	var game := Session.new(config,int(config.seed))
	var stat_keys := ["hp","attack","armor","speed","cyb"]
	var units := {
		"sift":["GLITCH","balanced",[72,70,65,67,76]],
		"drift":["FORK","balanced",[69,70,64,77,70]],
		"prism":["PROXY","balanced",[69,68,65,69,79]],
		"bulwark":["VAULT","tank",[83,56,80,55,59]],
		"null":["GATE","tank",[79,55,84,56,59]],
		"patch":["TRIAGE","support",[66,55,65,68,83]],
		"echo":["SYNC","support",[63,56,63,73,82]],
		"pulse":["BURST","attacker",[62,84,53,79,61]],
		"relay":["RUSH","attacker",[60,80,52,84,63]],
	}
	_expect(config.characters.size() == units.size() and game.active == ["sift"],"9人のうちGLITCHだけで開始する")
	for key: String in units:
		var expected: Array = units[key]
		var definition: Dictionary = config.characters[key]
		_expect(definition.name == expected[0] and definition.get("role","") == expected[1]
			and not str(definition.intro).contains("ユニット"),"役割と人間としての紹介を持つ: "+key)
		var cap := int(config.campaign.blocks.back().level_cap)
		var role_stays_distinct := true
		for level in range(1,cap+1):
			game._levels[key] = level
			var points := stat_keys.map(func(stat): return int(Combat.grown_unit_stat(definition,stat,level)))
			match expected[1]:
				"balanced":
					role_stays_distinct = role_stays_distinct and int(points.max())-int(points.min()) <= 16
				"tank":
					role_stays_distinct = role_stays_distinct and mini(points[0],points[2]) > maxi(maxi(points[1],points[3]),points[4])
				"support":
					role_stays_distinct = role_stays_distinct and points[4] == points.max()
				"attacker":
					role_stays_distinct = role_stays_distinct and mini(points[1],points[3]) > maxi(maxi(points[0],points[2]),points[4])
		_expect(role_stays_distinct,"加入からLv50までタイプに沿った基礎能力: "+key)
		_expect(stat_keys.map(func(stat): return Combat.grown_unit_stat(definition,stat,cap)) == expected[2],
			"Lv50は役割内で近い基本配分を保つ: "+key)
	_expect(config.characters.sift.intro == "旧文明のAI技師、認証網が人々を締め出したとき、たまたま検証のため自分の端末の認証を切っており、難を逃れた",
		"GLITCHの紹介に人間の経歴と偶然の生存を表示する")
	var cap_fixture := config.duplicate(true)
	cap_fixture.characters.bulwark.hp = 98
	var cap_game := Session.new(cap_fixture,int(config.seed))
	cap_game.grant("cells","bulwark")
	_expect(cap_game.stats("bulwark").hp == 100,"装備で上限を超える最大HPは100に制限する")
	var bases := {}
	var vit_enemies := 0
	for key: String in config.enemies:
		var row: Dictionary = config.enemies[key]
		if row.has("field_base"):
			continue
		var signature := str(stat_keys.map(func(stat): return int(row[stat])))
		_expect(not bases.has(signature),"通常敵の能力配分が重複しない: " + key)
		bases[signature] = true
		vit_enemies += int(stat_keys.all(func(stat): return int(row.hp) >= int(row[stat])))
	_expect(vit_enemies < bases.size(),"敵にもVIT以外が最高の個体がいる")
	game.campaign_stage = 4
	for unit in ["patch","pulse"]:
		game.recruited.append(unit)
		game._init_character(unit)
		game.active.append(unit)
	for site: Dictionary in config.campaign.sites + config.campaign.rematches + config.campaign.exterior_bosses.values():
		var point: Array = site.get("at",[4,3])
		game.position = Vector2i(int(point[0]),int(point[1]))
		if not _expect(game.start_battle(site.group,false,site),"本編の名前付き戦闘を開始できる: " + str(site.name)):
			continue
		var primary: Dictionary = site.get("primary",{})
		var first: Dictionary = game.combat.enemies[0]
		_expect(primary.keys().all(func(stat): return int(first.max_hp if stat == "hp" else first[stat]) == (_pressure_expected(int(primary[stat]),int(config.campaign.enemy_attack_pressure.fixed_percent)) if stat == "attack" and int(site.get("stage",0)) == 0 else int(primary[stat]))),
			"名前付き戦闘の個別能力を実戦に適用する: " + str(site.name))
		game.combat = null

# REQ-051-S04
func _check_enemy_stat_scale(base: Dictionary) -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tuning.CAMPAIGN_PATH))
	layout.battle_profiles.enemies.scout.hp = 125
	layout.sites[0].primary = {"hp":160,"attack":128,"armor":131,"speed":122,"cyb":119}
	var setup := Campaign.compose(base,layout)
	if not _expect(setup.get("error","").is_empty(),"本編の通常敵と名前付きの能力に100超を設定できる"):
		return
	var game := Session.new(setup.data,7419)
	var position := Vector2i(24,2)
	game.position = position
	var site: Dictionary = setup.data.campaign.site_index["24,2"]
	_expect(game.start_battle(site.group,false,site) and game.combat.enemies[0].max_hp == 160
		and game.combat.enemies[0].attack == 128 and game.combat.enemies[0].armor == 131
		and game.combat.enemies[0].speed == 122 and game.combat.enemies[0].cyb == 119,
		"名前付きの敵の能力を100に丸めない")
	game.combat = null
	game.region_at(position).enemy_scale = 1.2
	_expect(game.start_battle(["scout"],false) and game.combat.enemies[0].max_hp == 150 + int(game.region_at(position).enemy_hp_bonus),
		"通常敵の地域倍率と地域補正をかけた後も100に丸めない")

# REQ-051-S01 / REQ-051-S03
func _check_level_and_rematches(config: Dictionary) -> void:
	_expect(config.campaign.blocks.map(func(block): return int(block.level_cap)) == [10,20,30,50], "区画レベル上限は10、20、30、50")
	var game := Session.new(config,int(config.seed))
	var major := _staged(config.campaign.sites)
	var first := _point(major[0].at)
	game._cleared_sites[first] = true
	_expect(game.encounter_site(first).is_empty(),"解除前は撃破した認証ボスが復活しない")
	game.campaign_stage = 4
	_expect(game.encounter_site(first).get("kind") == "rematch","解除後は認証ボスが再起動する")
	_expect(game.encounter_site(Vector2i(4,3)).get("kind") == "rematch","解除後は高出力警備AIが再起動する")
	for unit in ["patch","pulse"]:
		game.recruited.append(unit)
		game._init_character(unit)
		game.active.append(unit)
	var guard_body := {}
	for point in [first,_point(major[1].at),_point(major[2].at),Vector2i(4,3)]:
		game.position = point
		_expect(game.interact() and game.try_retreat() and _confirm(game) and not game.encounter_site(point).is_empty(),
			"逃走後も復活した強敵には挑戦できる")
		if not _expect(game.interact(),"復活後の固定戦を開始する"):
			return
		if point == Vector2i(4,3):
			guard_body = game.combat.enemies[0].duplicate(true)
		for i in 1000:
			if game.combat == null:
				break
			game.step_battle()
		_expect(game.summary.get("result") == "win" and _confirm(game) and game.campaign_stage == 4 and game.story_notice.get("ai_defeat",false) and game.dismiss_story()
			and game.encounter_site(point).is_empty() and not game.gate_locked(Vector2i(25,2)),
			"再戦の精算は一度だけで、物語とゲートの進行を変更しない")
	var alternate := config.duplicate(true)
	for candidate: Dictionary in alternate.campaign.sites:
		if int(candidate.stage) == 5:
			candidate.primary.hp += 40
			candidate.primary.attack += 10
			alternate.campaign.site_index["2,47"] = candidate
	var comparison := Session.new(alternate,int(config.seed))
	comparison.campaign_stage = 4
	for unit in ["patch","pulse"]:
		comparison.recruited.append(unit)
		comparison._init_character(unit)
		comparison.active.append(unit)
	comparison.position = Vector2i(4,3)
	if _expect(comparison.interact(),"最終戦の本体設定を変えても警備AIと再戦できる"):
		var after: Dictionary = comparison.combat.enemies[0]
		_expect(["max_hp","armor","attack","attack_power","speed","cyb"].all(func(stat): return after.get(stat) == guard_body.get(stat)),
			"最終戦の本体設定は再戦の高出力警備AIの能力を変えない")
	game._furthest_block = 4
	game._levels.sift = 49
	_expect(game.stats("sift").xp_next > 0,"旧ブロックに戻ってもLv50まで育成できる")
	game._levels.sift = 50
	_expect(game.stats("sift").xp_next == 0,"Lv50で上限に達する")
	for block in range(1,4):
		_check_block_sweep(config,block)

func _check_block_sweep(config: Dictionary, block: int) -> void:
	var game := Session.new(config,int(config.seed))
	game.campaign_stage = block-1
	game._furthest_block = block
	var cap := int(config.campaign.blocks[block-1].level_cap)
	game._levels.sift = cap-5
	var optional := []
	for site in config.campaign.sites:
		if game.sector_number(_point(site.at)) == block:
			optional.append(site)
	for site in optional.slice(0,-1):
		game._cleared_sites[_point(site.at)] = true
	game.position = _point(optional.back().at)
	if not _expect(game.interact(),"区画内で最後に残った専用戦を開始する"):
		return
	for i in 1000:
		if game.combat == null:
			break
		game.step_battle()
	_expect(game.summary.get("result") == "win" and game.stats("sift").level == cap-3 and game.stats("sift").xp_next > 0,
		"専用戦を一通り攻略しても追加育成を残す: %d" % block)


# REQ-007-S04
func _check_first_encounters(config: Dictionary) -> void:
	var outcomes := []
	for group: Array in config.regions[0].groups:
		var wins := 0
		var single_hits := 0
		var wipes := 0
		var min_hp := 100
		var max_hp := 0
		for seed in range(7419,7479):
			var game := Session.new(config,seed)
			game.position = Vector2i(2,1)
			if not _expect(game.start_battle(group,false),"開始地点付近の通常戦を開始: "+str(group)):
				return
			var battle := game.combat
			var first_hit := true
			for _step in range(80):
				if not battle.result.is_empty():
					break
				var event := battle.step()
				if first_hit and event.get("actor","") == game.stats("sift").name and int(event.get("damage",0)) > 0:
					first_hit = false
					single_hits += int(event.defeated)
			wins += int(battle.result == "win")
			wipes += int(battle.result == "wipe")
			var remaining := int(battle.allies[0].hp)
			min_hp = mini(min_hp,remaining)
			max_hp = maxi(max_hp,remaining)
		_expect(single_hits == 0,"GLITCHの初期装備は開始地点付近の通常敵を一撃で倒さない: "+str(group))
		_expect(wins >= 45 if group == ["scout"] else (wipes >= 45 and wins < 20),
			"初期編成でも弱い単独戦は勝てるが、本筋の多人数や強い通常敵は全滅しやすい: "+str(group))
		outcomes.append({"group":group,"wins":wins,"one_hit_kills":single_hits,"wipes":wipes,"end_hp":[min_hp,max_hp]})
	var outside := Session.new(config,7419)
	outside.position = Vector2i(5,1)
	outside.start_battle(["scout","runner"],false)
	for enemy in outside.combat.enemies:
		var region := outside.region_at(outside.position)
		var expected := Combat.enemy_stats(config.enemies[enemy.key],{},region.get("enemy_scale",1.0),true)
		_expect(enemy.max_hp == int(expected.hp)+int(region.get("enemy_hp_bonus",0)) and enemy.attack == _pressure_expected(int(expected.attack)+int(region.get("enemy_attack_bonus",0)),_test_field_percent(config,outside.position)),
			"隣の制御区では同じ敵でも開始地点付近の補正を適用しない")
	for mode in ["patrol","guard","released"]:
		var game := Session.new(config,7419)
		game.position = Vector2i(2,1)
		game.campaign_stage = 4 if mode == "released" else 0
		var key := "patrol" if mode == "patrol" else "scout"
		var region := game.region_at(game.position)
		var expected := Combat.enemy_stats(config.enemies[key],{},region.get("enemy_scale",1.0),true)
		if _expect(game.start_battle([key],false,{},mode == "guard"),"補正対象外の戦闘を開始する: "+mode):
			_expect(game.combat.enemies[0].max_hp == int(expected.hp)+(0 if mode == "guard" else int(region.get("enemy_hp_bonus",0))),"外周区用のHP補正を使わない: "+mode)
	print("外周区の初期戦闘: "+JSON.stringify(outcomes))


# REQ-051-S04
func _check_regional_pressure(config: Dictionary) -> void:
	var points := [Vector2i(20,2),Vector2i(29,5),Vector2i(38,28),Vector2i(12,38)]
	var previous := 0
	var previous_hp := 0
	for index in points.size():
		var game := Session.new(config,7419)
		game.position = points[index]
		game.campaign_stage = index
		var region := game.region_at(game.position)
		var bonus := int(region.get("enemy_attack_bonus",0))
		var hp_bonus := int(region.get("enemy_hp_bonus",0))
		var base := Combat.enemy_stats(config.enemies.warden,{},region.get("enemy_scale",1.0),true)
		_expect(game.start_battle(["warden"],false) and game.combat.enemies[0].attack == _pressure_expected(int(base.attack)+bonus,_test_field_percent(config,points[index]))
			and game.combat.enemies[0].max_hp == int(base.hp)+hp_bonus and game.combat.enemies[0].armor == base.armor,
			"通常敵のHPと攻撃だけに地域補正を適用する: %d" % (index+1))
		_expect(bonus > previous and hp_bonus > previous_hp,"通常敵のHPと火力補正を段階的に増やす")
		previous = bonus
		previous_hp = hp_bonus


# 既存補正に新しい攻撃力の倍率を加えた値。敵能力の組立処理から独立して計算する。
func _pressure_expected(base: int, percent: int) -> int:
	return base+maxi(1,roundi(float(base)*float(percent)/100.0))

func _test_field_percent(config: Dictionary, point: Vector2i) -> int:
	# 内外の分類は REQ-051-S11 の固定座標で別に観測する。
	var entry: Dictionary = config.campaign.enemy_attack_pressure
	return int(entry.route_percent if config.campaign.main_route_tiles.has(point) else entry.field_percent)

# REQ-051-S11
func _check_campaign_attack_pressure(legacy: Dictionary, config: Dictionary) -> void:
	var data := config.duplicate(true)
	# 地域の差をなくして、経路の内と外で同じ敵を比較する。
	for block: Dictionary in data.campaign.blocks:
		block.normal.enemy_attack_bonus = 0
	for region: Dictionary in data.regions:
		region.enemy_attack_bonus = 0
	var opening: Dictionary = data.campaign.early_progression
	opening.opening_enemies = {}
	var game := Session.new(data,7419)
	var route := Vector2i(23,2)
	var side := Vector2i(2,13)
	var old := Session.new(legacy,7419)
	_expect(old.start_battle(["warden"],false) and old.combat.enemies[0].attack == int(legacy.enemies.warden.attack),
		"本編外の単独区画の攻撃値を変えない")
	game.position = side
	var base := Combat.enemy_stats(data.enemies.warden,{},float(game.region_at(side).get("enemy_scale",1.0)),true)
	if not _expect(game.start_battle(["warden"],false),"本筋を外れた通常遭遇を開始"):
		return
	var branch: int = game.combat.enemies[0].attack
	_expect(branch > int(base.attack) and game.combat.enemies[0].max_hp == int(base.hp)+int(game.region_at(side).get("enemy_hp_bonus",0)),
		"寄り道でも攻撃力を上げ、HPは変えない")
	game.combat = null
	game.position = route
	var route_base := Combat.enemy_stats(data.enemies.warden,{},float(game.region_at(route).get("enemy_scale",1.0)),true)
	if not _expect(game.start_battle(["warden"],false),"本筋の通常遭遇を開始"):
		return
	var pressure: int = game.combat.enemies[0].attack
	var tune: Dictionary = data.campaign.enemy_attack_pressure
	_expect(pressure == _pressure_expected(int(route_base.attack),int(tune.route_percent)) and branch == _pressure_expected(int(base.attack),int(tune.field_percent))
		and int(tune.route_percent) > int(tune.field_percent),"本筋では寄り道より強い攻撃力補正を適用する")
	game.combat = null
	game.registered_base = Vector2i(20,2)
	_expect(game.start_battle(["warden"],false) and game.combat.enemies[0].attack == pressure,
		"帰還先を変えても本筋の攻撃力補正は変わらない")
	game.combat = null
	var site: Dictionary = data.campaign.site_index["24,2"]
	game.position = Vector2i(24,2)
	if _expect(game.start_battle(site.group,false,site),"固定の必須戦を開始"):
		_expect(int(game.combat.enemies[0].attack) == int(site.primary.attack),"必須戦の戦力と既存の攻略条件を維持する")
	game.combat = null
	var optional: Dictionary = data.campaign.site_index["2,9"]
	game.position = Vector2i(2,9)
	if _expect(game.start_battle(optional.group,false,optional),"任意AIの固定戦を開始"):
		_expect(int(game.combat.enemies[0].attack) > int(optional.primary.attack),"任意AIにも通常戦とは別の攻撃力補正を適用する")

# REQ-051-S01
# REQ-051-S05
func _check_reference_xp(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	var field_wins := [50,50,56,51]
	var total := 0
	for index in field_wins.size():
		var ordinal := index+1
		game._furthest_block = ordinal
		var normal := int(config.campaign.blocks[index].normal.xp_per_win)
		total += field_wins[index]*normal
		for site: Dictionary in config.campaign.sites:
			if game.sector_number(_point(site.at)) == ordinal:
				total += normal+int(site.xp_bonus)
		if ordinal < 4:
			var target := int(config.campaign.blocks[index].level_cap)-3
			_expect(total >= game._xp_to_level("sift",target) and total < game._xp_to_level("sift",target+1),
				"通常戦の基準回数と全専用戦では上限の3レベル手前に届く: %d" % ordinal)
	_expect(total < game._xp_to_level("sift",50),"解除前の報酬だけでは上限50に届かない基準を維持する")
	for row: Dictionary in config.campaign.rematch_index.values():
		total += int(row.xp_bonus)
	var capstone_xp := 0
	for route in config.campaign.exterior:
		# 解放前の4区画を一通り探索したXPから、再戦と隠し区画を上積みする。
		capstone_xp += int(route.boss.xp_bonus)
	_expect(total >= game._xp_to_level("sift",40) and total + capstone_xp < game._xp_to_level("sift",50),
		"再戦で最終戦の育成目安に届き、Lv50は任意の長期目標に残す")


# REQ-051-S06, REQ-007-S03
func _check_progression_and_drop_floor(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	game._furthest_block = 4
	var previous := 0
	for level in range(1,50):
		var next := game._xp_needed(level)
		_expect(next > previous,"次レベルへの必要経験値は上限まで増え続ける: %d" % level)
		previous = next
	var normal_xp := int(config.campaign.early_progression.legacy_xp_per_win)
	_expect(ceili(float(game._xp_to_level("sift",5))/normal_xp) >= 25,"開始位置周辺の通常戦だけでLv5に達するには25勝以上が必要")
	var probabilities := [config.module_drops]
	for block in config.campaign.blocks:
		for phase in ["normal","released"]:
			probabilities.append(block[phase].get("module_drops",config.module_drops))
	_expect(probabilities.all(func(rate): return int(rate.one_percent)+int(rate.two_percent) <= 8 and int(rate.two_percent) <= 1),
		"通常戦のモジュールドロップは8%以下、2個は1%以下")
	var drops := [0,0,0]
	game.position = Vector2i(2,1)
	for _trial in 2000:
		game._roll_module_drops(2)
		drops[game.loot.size()] += 1
		game.loot.clear()
	_expect(drops[1]+drops[2] < 160 and drops[2] < drops[1],"開始位置周辺でドロップなしが大半を占める")
	print("序盤の育成と戦闘ドロップ: "+JSON.stringify({"lv5_xp":game._xp_to_level("sift",5),"xp_per_win":normal_xp,"sample":drops}))


# REQ-051-S07
func _check_field_protection(config: Dictionary) -> void:
	var result := []
	for mode in ["cutter","archive_bullet","shock","delay"]:
		var rounds := 0
		var hp := 0
		var wins := 0
		var plated_hits := 0
		for seed in range(7419,7479):
			var game := Session.new(config,seed)
			if mode == "archive_bullet":
				var archive := Vector2i(5,5)
				game._arrive(archive,game.tile_at(archive),false)
				if not _expect(game.loot.size() == 1 and config.items[game.loot[0]].weapon.attribute == "bullet",
						"序盤のアーカイブで貫通武器を確保できる"):
					return
				var options := game.inventory.size()
				if not _expect(game.confirm_loot([true]) and game.return_to_base() and game.inventory.size() == options+1,
						"候補から取得し、接続済みノードへ帰還する"):
					return
				var counter: int = game.inventory.back().id
				var starting: Array = game.inventory.filter(func(item): return item.owner == "sift" and item.key == "cutter")
				if not _expect(not starting.is_empty() and game.unequip(starting[0].id),"比較条件を揃えるため初期武器を外す"):
					return
				if not _expect(game.equip(counter,"sift") and game.set_line("sift",0,"enemy","gear:%d" % counter),
						"通常取得した武器を採用しプロトコルに設定する"):
					return
			game.position = Vector2i(7,1)
			game.start_battle(["drone"],false)
			var match_battle := game.combat
			if mode in ["shock","delay"]:
				var target: Dictionary = match_battle.enemies[0]
				match_battle._apply_status(match_battle.allies[0],target,mode,0,{})
			for _step in 200:
				if not match_battle.result.is_empty():
					break
				var event := match_battle.step()
				plated_hits += int(event.get("field_protected",false))
			rounds += match_battle.round_number
			hp += int(match_battle.allies[0].hp)
			wins += int(match_battle.result == "win")
		result.append({"mode":mode,"rounds":rounds,"remaining_hp":hp,"wins":wins,"plated_hits":plated_hits})
	_expect(result[0].plated_hits > 0 and result[1].plated_hits == 0 and result[1].rounds < result[0].rounds
		and result[1].remaining_hp > result[0].remaining_hp and result[1].wins >= result[0].wins,"初期に入手できる貫通武器で通常敵の装甲を抜ける")
	_expect(result[2].plated_hits < result[0].plated_hits and result[3].plated_hits < result[0].plated_hits,
		"感電や遅延中は通常敵の装甲軽減を無効にする")
	var named := Session.new(config,7419)
	named.position = Vector2i(2,9)
	var site := named.encounter_site(named.position)
	_expect(named.start_battle(site.group,false,site) and named.combat.enemies[0].field_protection == 1.0,
		"専用戦には通常遭遇の装甲を追加しない")
	print("通常戦の装甲比較: "+JSON.stringify(result))



# REQ-051-S20
func _check_survivor_field_roles(config: Dictionary) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Tuning.CAMPAIGN_PATH))
	var expected_names: Dictionary = data.field_encounters.survivor_intros
	var catalog := {}
	var lookup := Session.new(config,7419)
	for entry: Dictionary in lookup.collection_entries("units",true):
		if entry.family == "faction":
			catalog[entry.key] = entry
	var encountered := {}
	var counts := {"weak":0,"middle":0,"strong":0,"extreme":0}
	for tier: String in counts:
		for id: String in config.field_encounters.pools[tier]:
			var enemy: Dictionary = config.enemies[id]
			if enemy.get("machine",true):
				continue
			counts[tier] += 1
			_expect(not encountered.has(id) and expected_names.has(id) and catalog.has("enemy_"+id)
				and catalog["enemy_"+id].title == enemy.name and enemy.intro == expected_names[id],
				"生存者は同じ識別子、紹介文、名前の1件として残る: "+id)
			encountered[id] = true
	_expect(encountered.size() == expected_names.size() and catalog.size() == expected_names.size()+2,
		"通常遭遇18人と既存の初期2人から図鑑の件数を増やさない")
	if not _expect(counts.weak > 0 and counts.middle > 0 and counts.strong > 0 and counts.extreme == 0,
			"生存者は弱だけでなく中と強にも現れる"):
		return
	for tier: String in ["middle","strong"]:
		var ids: Array = config.field_encounters.pools[tier].filter(func(id): return encountered.has(id))
		var probe_id: String = ids.back()
		for id: String in ids:
			var tactic: Dictionary = config.enemies[id].field_tactics
			_expect(tactic.effects.size() == (1 if tier == "middle" else 2),"強さに合う異常を使う: "+id)
			if int(tactic.actions) == 2:
				probe_id = id
		var probe := Session.new(config,7419)
		if not _expect(probe.start_battle([probe_id],false),"中・強の生存者と交戦できる: "+probe_id):
			continue
		var actor: Dictionary = probe.combat.enemies[0]
		var shape := Combat.enemy_identity_form(actor)
		var tactics: Dictionary = actor.tactics
		_expect(shape.actions == 2 and tactics.effects.all(func(key): return key in shape.offense),
			"使える状態異常と2回行動が戦闘の図柄に出る: "+probe_id)
		probe.combat._damage(probe.combat.allies[0],actor,int(actor.hp),{})
		probe.combat.result = "win"
		probe._settle_battle()
		var matching: Array = probe.collection_entries("units").filter(func(row): return row.key == "enemy_"+probe_id)
		_expect(matching.size() == 1 and matching[0].family == "faction" and matching[0].collected
			and matching[0].forms.has(shape),"撃破時は同じ生存者の図鑑に戦闘の図柄が残る: "+probe_id)

# REQ-051-S08, REQ-051-S09
func _check_field_patterns(config: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7419
	var counts := {"weak":0,"middle":0,"strong":0,"extreme":0}
	var seen := {}
	var layouts_ok := true
	for trial in 10000:
		var row := FieldEncounters.draw(config.field_encounters,rng)
		counts[row.tier] += 1
		for key: String in row.group:
			seen[key] = true
		if trial < 400:
			var sizes: Array[Vector2i] = []
			for key in row.group:
				sizes.append(Formation.enemy_size(config.enemies[key]))
			layouts_ok = layouts_ok and not Formation.enemy_layout(sizes).is_empty()
	_expect(layouts_ok and seen.size() == 70,"70個体すべてを抽選でき、サンプル編成が盤面に収まる")
	var coverage := {}
	for tier: String in ["weak","middle","strong"]:
		for id: String in config.field_encounters.pools[tier]:
			var enemy: Dictionary = config.enemies[id]
			var effects: Array = enemy.field_tactics.effects.duplicate()
			effects.sort()
			coverage["%s:%s:%s" % [enemy.attack_attribute,tier,"+".join(effects)]] = true
	var statuses := ["burn","delay","shock","virus"]
	for attribute: String in ["cut","impact","bullet","cyber"]:
		_expect(coverage.has("%s:weak:" % attribute),"各攻撃属性に状態なしの弱敵がいる: " + attribute)
		for i in statuses.size():
			_expect(coverage.has("%s:middle:%s" % [attribute,statuses[i]]),"中に各単独効果がある: " + attribute)
			for j in range(i+1,statuses.size()):
				_expect(coverage.has("%s:strong:%s+%s" % [attribute,statuses[i],statuses[j]]),
					"強に異なる2効果の全組がある: " + attribute)
	for index in FieldEncounters.TIERS.size():
		var tier: String = FieldEncounters.TIERS[index]
		_expect(absi(int(counts[tier])-100*int(config.field_encounters.weights[index])) <= 180,
			"出現割合を遭遇単位で守る: "+tier)
	var variant_check := Session.new(config,7419)
	var variant := "field_strong_17"
	_expect(config.enemies[variant].catalog_parent == "sentinel" and config.enemies[variant].name == config.enemies.sentinel.name,
		"状態違いの通常機は元の機体と名前を共有する")
	if _expect(variant_check.start_battle([variant],false),"複合効果の追加個体と交戦できる"):
		var battle := variant_check.combat
		var glyphs := battle.offensive_glyphs(battle.enemies[0])
		_expect(glyphs.has("cut") and glyphs.has("burn") and glyphs.has("delay"),
			"戦闘では追加個体の攻撃属性と両方の効果を示す")
		battle.enemies[0].hp = 0
		battle.result = "win"
		variant_check._settle_battle()
		var entries: Array = variant_check.collection_entries("units")
		_expect(entries.any(func(row): return row.key == "enemy_sentinel" and row.collected and row.variant_profile)
			and not entries.any(func(row): return row.key == "enemy_" + variant),
			"個体を撃破しても機体の共通紹介だけを解放する")
	var first_game := Session.new(config,7419)
	first_game.position = Vector2i(2,1)
	first_game._start_field_battle(["scout"],first_game.region_at(first_game.position),false)
	_expect(first_game.combat.enemies[0].key == "scout","開始地点付近の既存の弱敵は変えない")
	print("通常遭遇抽選: "+JSON.stringify(counts))

	var tuned := config.duplicate(true)
	tuned.reliability.enemy = 100
	var game := Session.new(tuned,7419)
	game.position = Vector2i(29,5)
	game.start_battle(["field_extreme_04"],false)
	var battle := game.combat
	var enemy: Dictionary = battle.enemies[0]
	enemy.tactics.chance = 100
	battle.allies[0].hp = 999
	var results := []
	for _turn in 5:
		results.append(battle._attempt(enemy))
	_expect(results[0].field_statuses.size() == 2 and results[0].field_action == "複合攻撃"
		and results[4].kind == "guard","極大は複合状態攻撃、狙い分け、防御を使う")
	game.combat = null
	game.position = Vector2i(24,2)
	var entry := game.encounter_site(game.position)
	game.start_battle(entry.group,false,entry)
	battle = game.combat
	enemy = battle.enemies[0]
	battle.allies[0].hp = 999
	enemy.hp = 30
	var energy: int = battle.maintenance
	var repairs := 0
	for _turn in 12:
		var event := battle._attempt(enemy)
		if event.kind == "heal":
			repairs += 1
	_expect(repairs == 1 and battle.maintenance == energy and int(enemy.hp) == 34,
		"居住認証AIの修復は1回で味方のエネルギーを使わない")


# REQ-051-S10
func _check_enemy_follow_ups(config: Dictionary) -> void:
	var tuned := config.duplicate(true)
	tuned.reliability.enemy = 100
	var game := Session.new(tuned,7419)
	game.position = Vector2i(20,2)
	_expect(game.start_battle(["field_strong_16","field_middle_11","field_weak_01"],false),"行動数が異なる3種類を配置する")
	var battle := game.combat
	battle.allies[0].hp = 10000
	var strong: Dictionary = battle.enemies[0]
	for enemy: Dictionary in battle.enemies:
		enemy.hp = 10000
	battle._apply_status(battle.allies[0],strong,"burn",0,{})
	var initial_turns := int(strong.statuses.burn[0].turns)
	var events: Array = []
	for _step in 20:
		if battle.round_number != 1 or not battle.result.is_empty():
			break
		var event := battle.step()
		if event.get("round") == 1:
			events.append(event)
	var counts := {}
	var ordered := true
	var reached_follow_up := false
	var burn_ticks := 0
	for event: Dictionary in events:
		if event.kind == "status":
			burn_ticks += int(event.actor_key == strong.key)
			continue
		counts[event.actor_key] = int(counts.get(event.actor_key,0))+1
		if event.has("follow_up"):
			reached_follow_up = true
			ordered = ordered and int(event.follow_up) == int(counts[event.actor_key])
		elif reached_follow_up:
			ordered = false
	_expect(counts.get("sift") == 1 and counts.get("field_weak_01") == 1
		and counts.get("field_middle_11") == 2 and counts.get("field_strong_16") == 3 and ordered,
		"通常組の初回行動後に敵だけが第2・第3行動を行う")
	_expect(burn_ticks == 1 and int(strong.statuses.burn[0].turns) == initial_turns-1,
		"行動が3回でも延焼のダメージと残りターンの消費はラウンドに1回ずつ")
	battle.enemies[0].hp = 0
	var start: int = battle.history.size()
	for _step in 15:
		if not battle.result.is_empty():
			break
		battle.step()
	_expect(not battle.history.slice(start).any(func(event): return event.actor_key == strong.key),
		"戦闘不能になった敵は予約されていた追加行動も行わない")


# REQ-054-S02, REQ-054-S03, REQ-054-S04, REQ-054-S05
func _check_developer_rules(config: Dictionary) -> void:
	var game := Session.new(_deterministic_config(config),7419)
	if not _expect(game.has_method("developer_warp"),"開発者用の移動を通常移動と分ける"):
		return
	var start := game.position
	var support: Vector2i = _recruit_node(game,"patch")
	var first_gate := _point(_staged(config.campaign.gates)[0].at)
	var options: Dictionary = game.get("developer")
	options.warp = true
	_expect(not game.call("developer_warp",support) and game.position == start,"未踏表示なしでは未発見の移動先を選べない")
	options.reveal_map = true
	_expect(not game.discovered.has(support) and not game.call("developer_warp",first_gate),"表示は未踏記録を変えず、閉じたゲートは通れない")
	var energy := game.maintenance
	_expect(game.call("developer_warp",support) and game.position == support and game.recruited.has("patch")
		and game.maintenance == energy and game.cycles == 0 and game.combat == null,"任意移動もノード到着処理を行い資源と周期を進めない")
	game.dismiss_recruitment()
	options.warp = false
	_expect(not game.call("developer_warp",start) and game.position == support,"任意移動は他の設定と独立して無効にできる")
	options.free_energy = true
	game.maintenance = 0
	game.position = start
	_expect(game.move(Vector2i.RIGHT) and game.maintenance == 0 and game.return_alert.is_empty(),"エネルギー0でも消費なしで探索を継続できる")
	game.position = start
	var boss: Dictionary = _staged(config.campaign.sites)[0]
	game.position = _point(boss.at)
	for unit in ["patch","pulse"]:
		if not game.recruited.has(unit):
			game.recruited.append(unit)
			game._init_character(unit)
		if not game.active.has(unit):
			game.active.append(unit)
	options.skip_battle = true
	_expect(game.interact() and game.combat == null and game.summary.get("developer_skip",false)
		and game.summary.get("result") == "win" and game.summary.get("defeated",[]).size() == boss.group.size()
		and game.campaign_stage == 0,"ボス戦を勝利でスキップしても報酬の確定は省略しない")
	_expect(_confirm(game) and game.feature_unlocked("travel") and not game.feature_unlocked("fusion") and not game.story_notice.get("question","").is_empty(),
		"居住の通常の精算で転送を解放し、問いを表示する")
	game.dismiss_story()
	options.protect_reserves = true
	game.grant(String(game.inventory[0].key),"")
	var stash := game.reserve_count()
	game.cycles = int(config.compute.intake_cycles)-1
	game.compute_held = 1
	game.underway = true
	_expect(game.return_to_base() and game.compute_intake.get("invested") == 1
		and int(game.compute_intake.get("goal",0)) > 1 and game.compute_held == 0
		and game.compute_intake.get("waived",false) and game.reserve_count() == stash,
		"ペナルティを免除しても期限の取込量を表示する")
	options.protect_reserves = false
	game.cycles += int(config.compute.intake_cycles)-1
	game.underway = true
	_expect(game.return_to_base() and not game.compute_intake.get("waived",false) and game.reserve_count() < stash,
		"トグルを切ると通常の取込ペナルティに戻る")


# REQ-054-S03
func _check_developer_endings(config: Dictionary) -> void:
	for ending in ["preserved","destroyed"]:
		var game := Session.new(config.duplicate(true),7419)
		game.developer.warp = true
		game.developer.reveal_map = true
		game.developer.skip_battle = true
		var energy := game.maintenance
		for unit in ["patch","pulse"]:
			if not _expect(game.developer_warp(_recruit_node(game,unit)) and game.dismiss_recruitment()
					and game.set_active(unit,true),"開発者モードも正規の加入と編成を経る: " + unit):
				return
		for site in _staged(config.campaign.sites):
			if not _expect(game.developer_warp(_point(site.at)),"任意移動で開通済みブロックの必須戦へ移動"):
				return
			if site.kind == "final" and ending == "preserved":
				_expect(game.preserve_system(),"最終選択で継承を残せる")
			else:
				if not _expect(game.interact() and game.summary.get("developer_skip",false) and _confirm(game),
						"スキップ後も必須戦の精算を通過: " + String(site.name)):
					return
				_expect(game.campaign_stage == int(site.stage) and not game.story_notice.is_empty(),"精算後に通常の進行と通知を得る")
				_expect(game.dismiss_story(),"進行の通知を閉じられる")
		_expect(game.completed and game.ending == ending and game.cycles == 0 and game.maintenance == energy,
			"任意移動とスキップで実データの全区画を経て走破する: " + ending)


# REQ-054-S04
func _check_developer_energy(config: Dictionary) -> void:
	var game := Session.new(_deterministic_config(config),7419)
	game.developer.free_energy = true
	game.maintenance = 0
	var home := game.position
	var path := _walk_to_side(game,Vector2i(5,15))
	_expect(path.x >= 0 and game.cycles == 0 and game.maintenance == 0,"無料の探索で自動帰還しない")
	game.position = Vector2i(5,15)
	_expect(not game.restore_archive(),"エネルギーが無料でも復元の解放条件は保つ")
	game.campaign_stage = 3
	_expect(game.restore_archive() and _confirm(game) and game.maintenance == 0 and game.cycles == 0,
		"無料で破損アーカイブを復元し、通常の報酬精算を行う")
	game.position = home
	var parent: Dictionary = game.inventory.filter(func(item): return item.owner == "sift")[0]
	var material := game.grant(parent.key,"")
	_expect(game.fuse_module(parent.id,material) and parent.get("fusion_count") == 1
		and game.module_instance(material).is_empty() and game.maintenance == 0,
		"無料の合成でも素材を使って強化する")
	game.hp.sift -= 9
	_expect(game._recover() == 0 and game.hp.sift == game.stats("sift").hp and game.maintenance == 0,
		"戦闘後の回復にもエネルギーを使わない")


# REQ-055-S03
func _check_labyrinth(base: Dictionary, expanded: Dictionary) -> void:
	var counts := [0,0,0,0]
	var crossings: Array[String] = []
	var starter_ok := true
	var chambers := [0,0,0,0]
	var enclosed := [0,0,0,0]
	var game := Session.new(expanded,7419)
	game.campaign_stage = 5
	for y in 50:
		for x in 50:
			var point := Vector2i(x,y)
			var block := Campaign.block_number(point)
			var cell: String = expanded.map[y][x]
			if y < base.map.size() and x < 24 and base.map[y][x] in ["B","C","G","R"]:
				starter_ok = starter_ok and cell == base.map[y][x]
			if cell == "#":
				continue
			counts[block-1] += 1
			for direction: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
				var next := point+direction
				var other := Campaign.block_number(next)
				if other > 0 and other != block and expanded.map[next.y][next.x] != "#":
					crossings.append("%d,%d>%d,%d" % [x,y,next.x,next.y])
			if Campaign.block_number(point+Vector2i(3,3)) == block and _open_square(expanded.map,point,4):
				chambers[block-1] += 1
				if _walled_room(expanded.map,point):
					enclosed[block-1] += 1
	_expect(starter_ok,"開始地点、回復地点、初期アーカイブと警備AIを維持する")
	_expect(crossings == ["24,2>25,2","38,24>38,25","24,38>25,38"],"隣のブロックへ渡れるのは進行ゲートだけ")
	_expect(counts == [313,312,312,313],"本編の歩ける1,250マスを4ブロックに均等配分する: %s" % str(counts))
	_expect(chambers == [1,1,1,1] and enclosed == chambers,"各ブロックに、壁と1マスの出入口で囲った4×4の広場を1つだけ置く")
	_expect(expanded.campaign.exterior.size() == 9 and expanded.campaign.exterior_bosses.size() == 9,"9か所の隠し区画と強敵を維持する")
	var legs: Array[int] = []
	for i in range(5):
		game.campaign_stage = i
		var goal := _point(_staged(expanded.campaign.sites)[i].at)
		legs.append(_path(game,goal).size())
		game.position = goal
	var limits := [36,48,36,28,34]
	for i in legs.size():
		_expect(legs[i] > 0 and legs[i] <= limits[i],"必須地点間の寄り道なしの経路を設定した上限以内に収める: %s" % str(legs))
	print("必須地点間の最短歩数: %s" % str(legs))
	print("本編の歩けるマス: %s / 合計 1250" % str(counts))

static func _walled_room(rows: Array, origin: Vector2i) -> bool:
	if not Rect2i(1,1,44,44).has_point(origin):
		return false
	var openings: Array[Vector2i] = []
	for y in range(-1,5):
		for x in range(-1,5):
			var edge_x := x == -1 or x == 4
			var edge_y := y == -1 or y == 4
			if not edge_x and not edge_y:
				continue
			if rows[origin.y+y][origin.x+x] == "#":
				continue
			if edge_x and edge_y:
				return false
			var point := Vector2i(x,y)
			if openings.any(func(other): return (point-other).length_squared() == 1):
				return false
			openings.append(point)
	return openings.size() >= 2 and openings.size() <= 4

static func _open_square(rows: Array, point: Vector2i, side: int) -> bool:
	for row in range(point.y,point.y+side):
		if String(rows[row]).substr(point.x,side).contains("#"):
			return false
	return true

# REQ-056-S01
func _check_freight_passage(original: Dictionary) -> void:
	var config := _deterministic_config(original)
	config.base_maintenance = original.base_maintenance
	config.capacity = 418
	var game := Session.new(config,7419)
	var origin := Vector2i(40,35)
	var destination := Vector2i(28,38)

	game.campaign_stage = 2
	game.position = origin
	game.owned_facilities[origin] = true
	_expect(game.connect_facility(origin) and game.register_base(),"出発ノードを既存の操作で接続する")
	if not _expect(game.tile_at(destination) == "F" and destination.x < int(config.campaign.freight_passage.west_x),"到着ノードは搬送帯の外側にある"):
		return
	var heavy := int(config.campaign.freight_passage.step_cost)
	var route := _compact_freight_steps(game,destination,heavy)
	if not _expect(not route.is_empty(),"搬送帯を通れる経路がある"):
		return
	var planned := 0
	var previous := origin
	for point in route:
		planned += heavy if previous.x >= 30 and previous.x <= 37 else int(config.move_cost)
		previous = point
	_expect(game.freight_passage_cost() == planned,"片道の目安に帯内と帯外の移動費のみを合計する")
	var baseline := game.capacity_budget()
	baseline.maintenance = planned-int(config.base_maintenance)-20
	baseline.facility = game.connection_capacity()+game.facility_cost(destination)
	baseline.storage = game.total_capacity()-int(baseline.maintenance)-int(baseline.facility)
	_expect(game.apply_capacity_plan(baseline),"中盤の通常配分を適用する")
	for donor in ["","storage"]:
		var budget := baseline.duplicate()
		budget.storage += game.total_capacity()-int(config.capacity)
		if donor != "":
			var extra := planned + 12 - game.maintenance_limit(baseline)
			budget.maintenance += extra
			budget[donor] -= extra
		_expect(game.apply_capacity_plan(budget),"配分を選べる: %s (%s, %s, %s)" % [donor,game.notice,str(budget),game.total_capacity()])
		game.underway = true
		_expect(game.return_to_base(),"帰還で配分後の上限まで充電する")
		var continue_route := true
		for bend: Vector2i in route:
			while game.position != bend:
				var delta := bend - game.position
				var next := Vector2i(signi(delta.x),signi(delta.y))
				var moved := game.move(next)
				if not game.story_notice.is_empty():
					game.dismiss_story()
				if not game.recruitment_notice.is_empty():
					game.dismiss_recruitment()
				if not game.loot.is_empty() or game.compute_pending > 0:
					_confirm(game)
				if not moved or not game.return_alert.is_empty():
					continue_route = false
					break
			if not continue_route:
				break
		if donor.is_empty():
			_expect(not continue_route and game.position == origin and not game.return_alert.is_empty(),"通常配分では西側へ着く前に帰還する")
			game.dismiss_return_alert()
		else:
			_expect(continue_route and game.position == destination and game.maintenance == 12,
				"%sから振ると予定の余力を残して到着する" % donor)
			if game.position == destination:
				_expect(game.connect_facility(destination) and game.fast_travel(origin),"到着後は接続して元のノードへ転送できる")
				_expect(game.disconnect_facility(destination),"再試行用に到着ノードを解除する")

# 検証側はゲームの搬送費関数を使わず、床と移動費だけで最安経路を求める。
func _compact_freight_steps(game: Session, target: Vector2i, heavy: int) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [game.position]
	var via := {game.position: game.position}
	var costs := {game.position: 0}
	while not queue.is_empty():
		queue.sort_custom(func(a,b): return int(costs[a]) > int(costs[b]))
		var at: Vector2i = queue.pop_back()
		if at == target:
			break
		for direction: Vector2i in DIRECTIONS:
			var next := at+direction
			var cost := int(costs[at])+(heavy if at.x >= 30 and at.x <= 37 else int(game.data.move_cost))
			if next.x < 25 or next.y < 25 or next.x >= 50 or next.y >= 50 or game.tile_at(next) == "#" or cost >= int(costs.get(next,2147483647)):
				continue
			costs[next] = cost
			via[next] = at
			if not queue.has(next):
				queue.append(next)
	var result: Array[Vector2i] = []
	if not via.has(target):
		return result
	var point := target
	while point != game.position:
		result.push_front(point)
		point = via[point]
	return result

# REQ-057-S01
func _check_log_locations(config: Dictionary) -> void:
	var logs: Dictionary = config.campaign.get("field_logs",{})
	var counts := [0,0,0,0]
	for key: String in logs:
		var xy := key.split(",")
		var point := Vector2i(int(xy[0]),int(xy[1]))
		counts[Campaign.block_number(point)-1] += 1
		_expect(config.map[point.y][point.x] == "." and not config.campaign.damaged_index.has(key)
			and not config.campaign.release_index.has(key) and not config.campaign.gate_index.has(key)
			and not config.campaign.exterior_gates.has(point),
			"探索ログは単独で通路に置く: " + key)
	_expect(counts == [4,4,4,4],"各ブロックに4件の探索ログがある")
	var empty_ends: Array[String] = []
	for y in config.map.size():
		for x in String(config.map[y]).length():
			if config.map[y][x] != ".":
				continue
			var key := "%d,%d" % [x,y]
			if logs.has(key) or config.campaign.damaged_index.has(key) or config.campaign.release_index.has(key) 				or config.campaign.gate_index.has(key) or config.campaign.exterior_gates.has(Vector2i(x,y)):
				continue
			var exits := 0
			for direction: Vector2i in DIRECTIONS:
				var next := Vector2i(x,y)+direction
				if Rect2i(0,0,50,50).has_point(next) and config.map[next.y][next.x] != "#":
					exits += 1
			if exits < 2:
				empty_ends.append(key)
	_expect(empty_ends.is_empty(),"本編に空の行き止まりがない: " + str(empty_ends))

# REQ-057-S02, REQ-025-S04
func _check_read_log(config: Dictionary) -> void:
	var game := Session.new(_deterministic_config(config),int(config.seed))
	_expect(config.facilities.values().all(func(node): return int(node.connection_cost) == 4),
		"起点を含む本編4ブロックの全ノードが容量4を使う")
	var logs: Dictionary = config.campaign.get("field_logs",{})
	if logs.is_empty():
		_expect(false,"探索ログ報酬が定義されている")
		return
	var key: String = logs.keys()[0]
	var xy := key.split(",")
	var at := Vector2i(int(xy[0]),int(xy[1]))
	var source := at+Vector2i.RIGHT
	var initial := game.total_capacity()
	var budget := game.capacity_budget()
	var gain := int(config.campaign.field_log_capacity)
	_expect(not game.interact() and game.total_capacity() == initial,"遠くにいる間はログが加算されない")
	game.position = source
	var energy := game.maintenance
	var walk_cost := game.move_cost()
	_expect(game.move(at-source) and game.total_capacity() == initial+gain
		and int(game.capacity_budget().storage) == int(budget.storage)+gain
		and game.maintenance == energy-walk_cost and game.story_notice.get("detail") == logs[key].body
		and game.story_notice.get("capacity_bonus") == gain,"ログを踏むだけで本文と容量を取得し、通常の移動費だけを使う")
	_expect(not game.move(source-at),"ログ表示中は続けて移動できない")
	_expect(game.dismiss_story() and game.return_to_base() and game.total_capacity() == initial+gain,
		"帰還後も獲得分は残る")
	var expanded := game.capacity_budget()
	expanded.facility += gain
	expanded.storage -= gain
	_expect(game.apply_capacity_plan(expanded) and game.capacity_budget().facility == int(budget.facility)+gain,
		"探索ログでストレージに増えた分を、帰還先でネットワークへ振り替えられる")
	game.position = source
	_expect(game.move(at-source) and game.story_notice.is_empty() and game.total_capacity() == initial+gain,
		"再訪しても表示や容量加算は起きない")
	var empty := Session.new(_deterministic_config(config),int(config.seed))
	empty.position = source
	empty.maintenance = empty.move_cost()
	_expect(empty.move(at-source) and not empty.story_notice.is_empty() and empty.return_alert.is_empty(),
		"エネルギーが尽きる移動でもログを先に表示する")
	_expect(empty.dismiss_story() and not empty.return_alert.is_empty() and empty.position == empty.registered_base,
		"ログを閉じてから自動帰還する")
	var ambush := Session.new(_deterministic_config(config),int(config.seed))
	ambush.position = source
	ambush.data.campaign.blocks[0].normal.chance = 1.0
	for region in ambush.data.regions:
		region.chance = 1.0
	_expect(ambush.move(at-source) and not ambush.story_notice.is_empty() and ambush.combat == null,
		"遭遇する移動でもログを先に表示する")
	_expect(ambush.dismiss_story() and ambush.combat != null,"ログを閉じてから通常の遭遇を表示する")

func _passive_actor(key: String, abilities := [], speed := 20, hp := 100) -> Dictionary:
	return {"key":key,"name":key,"hp":hp,"max_hp":100,"attack":10,"armor":0,"speed":speed,"cyb":0,
		"row":0,"gear_attacks":{"gear:1":10},"skills":[],"passives":abilities,
		"lines":[{"target":"enemy","action":"gear:1"}]}

func _passive_hit(battle: Combat, actor: Dictionary, target: Dictionary, attribute := "") -> Dictionary:
	var effect := {"effect":"attack","power":10,"rate":100,"cost":0,"attribute":attribute,"protocol_turn":true}
	var event := {}
	battle._apply(actor,target,effect,event)
	return event

# REQ-060-S01
# REQ-060-S02
# REQ-060-S03
func _check_unit_passives(config: Dictionary) -> void:
	config = config.duplicate(true)
	config.reliability.weapon = 100
	config.reliability.heal = 90
	config.field_heal.power = 20
	config.trigger_hp_percent = 50
	var dummy := _passive_actor("dummy",[],1)
	dummy.lines = []
	var run := _passive_actor("relay",["rush_full","rush_open"],70)
	run.lines.push_front({"target":"self","action":"guard"})
	var battle := Combat.new(config,[run],[dummy],20)
	var open := battle.step()
	_expect(open.get("damage",0) == 25 and open.get("passive_names",[]).has("先行出動"),"戦闘開始時の先制は通常威力のまま満タン補正も乗る")
	_expect(battle.step().get("kind") == "guard" and battle.round_number == 1,"先制攻撃は攻撃以外を飛ばし、通常の手番を消費しない")
	run.lines.resize(1)
	battle = Combat.new(config,[run],[dummy],20)
	_expect(battle.step().get("kind") == "guard","使える攻撃行がなければ先制の空振りを出さない")
	var warrior := _passive_actor("pulse",["burst_repeat","burst_extra"])
	battle = Combat.new(config,[warrior],[dummy],20)
	var amounts: Array = []
	for turn in 6:
		var event := battle.step()
		if event.get("actor_key") == "pulse":
			amounts.append(event.damage)
	_expect(amounts == [20,21,31],"連続処理は初撃＋6%、3回目の命中には威力50%の追撃が加わる")
	var proxy := _passive_actor("prism",["proxy_relief","proxy_neutral"])
	dummy["armor_attribute"] = "impact"
	battle = Combat.new(config,[proxy],[dummy],20)
	var disadvantage := float(config.combat_modules.disadvantage)
	var partially_relieved := disadvantage + (1.0 - disadvantage) * 0.20
	_expect(_passive_hit(battle,battle.allies[0],battle.enemies[0],"cut").damage == 20
		and _passive_hit(battle,battle.allies[0],battle.enemies[0],"cut").damage == roundi(20 * partially_relieved),"不利属性を等倍にするのは最初だけ、次から減衰を2割緩和")
	dummy.erase("armor_attribute")
	var fork := _passive_actor("drift",["fork_relay"])
	var other := _passive_actor("other")
	battle = Combat.new(config,[fork,other],[dummy],20)
	_expect(_passive_hit(battle,battle.allies[0],battle.enemies[0]).damage == 20
		and _passive_hit(battle,battle.allies[1],battle.enemies[0]).damage == 25
		and _passive_hit(battle,battle.allies[1],battle.enemies[0]).damage == 20,"攻撃中継は別の味方の次の命中だけ")
	var vault := _passive_actor("bulwark",["vault_layers","vault_cover"])
	battle = Combat.new(config,[vault,other],[dummy],20)
	var cover := {}
	battle._apply(battle.allies[0],battle.allies[0],{"effect":"guard","cost":0},cover)
	battle.allies[0].guard = false
	_expect(_passive_hit(battle,battle.enemies[0],battle.allies[1]).damage == 17
		and _passive_hit(battle,battle.enemies[0],battle.allies[1]).damage == 20,"備蓄開放はほかの味方を一度だけ守る")
	_expect(_passive_hit(battle,battle.enemies[0],battle.allies[0]).damage == 20
		and _passive_hit(battle,battle.enemies[0],battle.allies[0]).damage == 18,"多重隔壁は同じラウンドの2回目から")
	var gate := _passive_actor("null",["gate_relief","gate_screen"])
	battle = Combat.new(config,[gate,other],[dummy],20)
	for target: Dictionary in battle.allies:
		battle._apply_status(battle.enemies[0],target,"shock",0,{})
		_expect(target.statuses.is_empty(),"隔離線は各味方の最初の状態異常を無効化")
		battle._apply_status(battle.enemies[0],target,"shock",0,{})
	_expect(is_equal_approx(float(battle.allies[0].statuses.shock[0].amount),float(config.combat_modules.statuses.shock.amount)/2.0)
		and int(battle.allies[0].statuses.shock[0].turns) == 5
		and int(battle.allies[1].statuses.shock[0].amount) == int(config.combat_modules.statuses.shock.amount),"検問はGATEに通った最初の状態異常だけを半減し、ターンを変えない")
	var triage := _passive_actor("patch",["triage_heal","triage_revive"])
	other.hp = 25
	battle = Combat.new(config,[triage,other],[dummy],20)
	var healed := {}
	battle._apply(battle.allies[0],battle.allies[1],{"effect":"heal","power":20,"rate":100,"cost":0},healed)
	_expect(int(healed.heal) == 23,"選別反転はHP30%未満の回復を15%強化する")
	battle._damage(battle.enemies[0],battle.allies[1],100,{})
	_expect(battle.step().get("heal",0) == 25 and battle.allies[1].hp == 25,"救命介入は最初の戦闘不能を25%で蘇生")
	battle._damage(battle.enemies[0],battle.allies[1],100,{})
	battle.step()
	_expect(battle.allies[1].hp == 0,"救命介入は同じ戦闘で再発動しない")
	var sync := _passive_actor("echo",["sync_chance","sync_copy"])
	sync.triggers = [{"condition":Combat.LOW_HP_TRIGGER,"action":"heal"}]
	var secondary := _passive_actor("other2",[],20,30)
	battle = Combat.new(config,[sync,other,secondary],[dummy],20)
	battle._queue_hp_trigger(battle.allies[1],75)
	var trigger := battle.step()
	_expect(trigger.get("success_percent",0) == 100 and trigger.get("heal",0) == 30 and battle.allies[2].hp == 40
		and trigger.get("spend",0) == int(config.field_heal.cost)+1,"待機短縮と並列同期が働き、追加回復は半分でエネルギーを消費しない")
	config.reliability.weapon = 90
	var glitch := _passive_actor("sift",["glitch_switch","glitch_retry"])
	battle = Combat.new(config,[glitch],[dummy],20)
	battle.allies[0].passive_state.previous_action = "guard"
	var effect := {"effect":"attack","power":10,"rate":90,"cost":0,"protocol_turn":true}
	_expect(battle._action_chance(battle.allies[0],battle.enemies[0],effect) == 98,"逐次検証は異なる種類の通常行動の成功率を8ポイント上げる")
	var retry := {}
	effect.rate = 0
	battle.allies[0].passive_state.previous_action = "attack"
	battle._apply(battle.allies[0],battle.enemies[0],effect,retry)
	_expect(retry.get("passive_names",[]).has("手動復旧") and battle.allies[0].passive_state.retried,"手動復旧は最初の失敗時にだけ再抽選する")
	var no_retry := {}
	battle._apply(battle.allies[0],battle.enemies[0],effect,no_retry)
	_expect(not no_retry.has("passive_names"),"手動復旧は同じ戦闘で再発動しない")
	var game := Session.new(config,0)
	game.recruited.append("drift")
	game._init_character("drift")
	game.active.append("drift")
	game._levels.drift = 20
	game.maintenance = 10
	for index in 9:
		game._count_walk(Vector2i(300+index,0),2)
	_expect(game.maintenance == 10,"迂回経路は未踏9歩では発動しない")
	game._count_walk(Vector2i(300,0),2)
	_expect(game.maintenance == 10,"迂回経路は再訪を歩数に加えない")
	game._count_walk(Vector2i(309,0),2)
	for index in range(10,22):
		game._count_walk(Vector2i(300+index,0),2)
	_expect(game.maintenance == 12,"迂回経路は未踏10歩で2回復し、1周期に1回")


# REQ-061-S01
# REQ-061-S04
func _check_weapon_families(config: Dictionary) -> void:
	var families: Dictionary = config.get("weapon_families",{})
	var weapons: Array = config.items.values().filter(func(item): return item.has("weapon"))
	_expect(families.size() == 16 and weapons.size() == 240,"4属性16分類の武器を15点ずつ定義する")
	var by_cost := {}
	var accuracy: Array = []
	for key: String in families:
		var definition: Dictionary = families[key]
		var variants := weapons.filter(func(item): return item.catalog_family == key)
		_expect(variants.size() == 15 and variants.all(func(item):
			return not item.weapon.has("reach") and item.weapon.attribute == definition.attribute and item.weapon.pattern == definition.pattern and item.weapon.hits == definition.hits),
			"分類の属性、範囲と回数が共通し射程を使わない: "+key)
		var rates: Dictionary = config.campaign.get("weapon_capacity_basis",{})
		if not _expect(rates.has("damage_per_capacity"),"武器の期待ダメージの換算係数を定義する"):
			continue
		for effect: String in ["","burn","shock","virus","delay"]:
			var group := variants.filter(func(item): return item.effect == effect)
			if not _expect(group.size() == 3,"各分類で同じ効果の武器を3点にする: "+key+" "+effect):
				continue
			group.sort_custom(func(a,b): return a.variant_index < b.variant_index)
			var standard: Dictionary = group[0]
			var wild: Dictionary = group[1]
			var hunger: Dictionary = group[2]
			var base_rate := int(standard.weapon.get("rate",config.combat_modules.weapon_rates[key]))
			var wild_rate := int(wild.weapon.get("rate",config.combat_modules.weapon_rates[key]))
			var hunger_rate := int(hunger.weapon.get("rate",config.combat_modules.weapon_rates[key]))
			_expect(group.map(func(variant): return variant.weapon_model) == ["standard","wild","hunger"],
				"同じ効果の標準、狂、喰はこの順で並ぶ: "+key+" "+effect)
			_expect(wild.value > standard.value and wild.cost == standard.cost and wild_rate < base_rate,
				"狂は同容量で攻撃を上げ、成功率を下げる: "+key+" "+effect)
			_expect(hunger.value > standard.value and hunger.cost > standard.cost and hunger_rate == base_rate,
				"喰は成功率を保ったまま攻撃と容量を上げる: "+key+" "+effect)
		for item: Dictionary in variants:
			var on_hit := maxf(0.0,float(item.value)+float(rates.attack_margin))*float(definition.hits)
			var rate := int(item.weapon.get("rate",config.combat_modules.weapon_rates[key]))
			accuracy.append(rate)
			var likelihood := float(rate)/100.0
			var targets := 1.0 if definition.pattern.is_empty() else float(rates.strip_targets)
			var expected := on_hit*likelihood*targets
			var effect_cost := int({"":0,"virus":1,"burn":2,"shock":2,"delay":2}[item.effect])
			var quality_cost := int(rates.base)+ceili(expected/float(rates.damage_per_capacity))+effect_cost
			var capacity := quality_cost + (0 if definition.pattern.is_empty() else int(rates.strip_surcharge))
			_expect(int(item.cost) == capacity,"個別の成功率と見込み対象数を含めた基礎容量: "+String(item.name))
			by_cost.get_or_add(quality_cost,[]).append(expected+effect_cost*float(rates.damage_per_capacity))
	if not accuracy.is_empty():
		_expect(int(accuracy.max()) == 90 and int(accuracy.min()) == 60,"本編の武器基礎成功率は60〜90%")
	if not by_cost.is_empty():
		for capacity in by_cost:
			var equivalent: Array = by_cost[capacity]
			_expect(float(equivalent.max())-float(equivalent.min()) <= float(config.campaign.weapon_capacity_basis.damage_per_capacity),
				"同じ容量の期待性能は容量1段階の幅に収まる: "+str(capacity))


# REQ-007-S01
# REQ-032-S01
func _check_repeatable_archives(config: Dictionary) -> void:
	var test_config := _deterministic_config(config)
	test_config.compute.chest_drop_percent = 100
	var game := Session.new(test_config,7419)
	game.developer.free_energy = true
	var a := Vector2i(3,1)
	var b := Vector2i(3,3)
	game._arrive(a,"C",false)
	var initial := game.loot.duplicate()
	_expect(initial.size() == 2 and game.compute_pending > 0 and _confirm(game),
		"初回の同じ位置で報酬数を保ち、演算資源を抽選する")
	game._arrive(b,"C",false)
	_expect(game.loot.size() == 1 and _confirm(game),"別のアーカイブも開封できる")
	game._arrive(a,"C",false)
	_expect(game.loot.is_empty() and game.compute_pending == 0,"同じ周期では開け直さない")
	if not _expect(game.return_to_base() and game.emptied_chests.is_empty(),"帰還一度で両方のアーカイブを補充する"):
		return
	game._arrive(a,"C",false)
	_expect(game.loot.size() == 2 and game.compute_pending == 0 and _confirm(game),
		"補充後はモジュールだけ抽選する")
	game._arrive(b,"C",false)
	_expect(game.loot.size() == 1 and game.compute_pending == 0 and _confirm(game),
		"別のアーカイブも再回収でき、演算資源は再抽選しない")
	var site_trials := {str(initial):true}
	var first_compute := game.compute_held
	var intake_cycle := int(config.compute.intake_cycles)
	while game.cycles < intake_cycle:
		if not _expect(game.return_to_base(),"補充のたびに探索周期を進める"):
			return
		if game.cycles < intake_cycle:
			game._arrive(a,"C",false)
			site_trials[str(game.loot)] = true
			_expect(game.compute_pending == 0 and _confirm(game),"同じアーカイブから演算資源を再取得しない")
	_expect(site_trials.size() > 1,"同じアーカイブの内容は初回に固定せず抽選する")
	_expect(game.compute_intake.invested == first_compute and game.compute_intake.invested < game.compute_intake.goal,
		"同じアーカイブの回収だけを続けても定期取込に不足する")


# REQ-007-S03
func _check_reward_sampling(config: Dictionary) -> void:
	var sample := _deterministic_config(config)
	sample.campaign.reward_sampling.block_1_low_percent = 100
	sample.campaign.reward_sampling.battle_any_group_percent = 100
	var game := Session.new(sample,7419)
	var replay := Session.new(sample,7419)
	var choices := {}
	var low_cap := int(sample.campaign.reward_sampling.block_1_low_capacity)
	var early_ok := true
	for trial in 2000:
		game.position = Vector2i(3,1)
		replay.position = game.position
		game._open_archive(["cutter"])
		replay._open_archive(["cutter"])
		var item: Dictionary = sample.items[game.loot[0]]
		early_ok = early_ok and game.loot == replay.loot and item.weapon.attribute == "cut" and int(item.cost) <= low_cap
		choices[game.loot[0]] = true
	_expect(early_ok and choices.size() > 1,"同シードで再現でき、序盤の低容量枠でも複数の武器を抽選する")
	game.position = Vector2i(29,5)
	sample.campaign.blocks[1].normal.module_drops.one_percent = 100
	choices.clear()
	for trial in 3000:
		game.loot.clear()
		game._roll_module_drops(1)
		if game.loot.size() == 1:
			choices[game.loot[0]] = true
	_expect(choices.size() == sample.items.size() and choices.keys().any(func(key): return int(sample.items[key].cost) > low_cap),
		"第2ブロックの全分類枠は高容量を含む全モジュールから抽選する")


# REQ-058-S03
# REQ-061-S01
func _check_module_copy(config: Dictionary) -> void:
	var names := {}
	var descriptions := {}
	for key: String in config.items:
		var item: Dictionary = config.items[key]
		var title: String = item.name
		var description: String = item.get("description","")
		_expect(not title.is_empty() and not names.has(title) and not title.contains("#"),
			"仮の連番と重複のない固有名: " + key)
		_expect(not description.is_empty() and not descriptions.has(description) and not description.contains("。")
			and not description.contains("\n"),"固有の短文を改行と句点なしで定義: " + key)
		names[title] = true
		descriptions[description] = true
	var status_series := {"burn":"残華","shock":"紫紋","virus":"蝕痕","delay":"琥珀"}
	for key: String in config.items:
		var item: Dictionary = config.items[key]
		if item.has("weapon"):
			continue
		var title: String = item.name
		_expect(title.get_slice(" - ",0).length() in [3,4],"基本名は和名3字または4字: " + key)
		if item.has("resistance"):
			var mark: String = status_series[item.resistance] + ("・喰" if item.get("armor_model") == "hunger" else "")
			_expect(title.ends_with(" - %s -" % mark),"耐性に対応する系列名: " + key)
	_expect(config.items.cutter.name == "絶断刀" and config.items.mesh.name == "断刃織 - 残華 -"
		and config.items.armor_cut_heavy.name == "断刃織 - 喰 -" and config.items.actions.name == "即応拡張",
		"武器、防具、トリガー拡張の名称を区別する")
	_expect(config.items.flux_core.name == "増力芯 - 喰 -" and config.items.focus_core.name == "照準核 - 喰 -"
		and config.items.repair_cache.name == "修復符 - 喰 -","サポートの同用途・高容量版は喰に統一する")
	var action_names := {"burn":"延焼解除","shock":"感電解除","virus":"感染解除","delay":"遅延解除"}
	for status: String in status_series:
		var key := "purge_" + status
		_expect(config.items[key].name == ("解除符 - %s -" % status_series[status])
			and Combat.action_name("skill:" + key,config) == action_names[status],
			"専用解除モジュールの系列とトリガー行動を対応させる: " + status)
	_expect(not config.items.has("sanitize_code") and not config.skills.has("sanitize")
		and Combat.action_name("skill:restart",config) == "蘇生","汎用解除は廃止し、蘇生は維持する")


# REQ-058-S07
func _check_module_series_order(config: Dictionary) -> void:
	var ids := {}
	for row: Dictionary in Collections.modules(config,{},true):
		ids.get_or_add(row.family,[]).append(row.key)
	_expect(ids.armor_impact == ["armor_impact_light","armor_impact_heavy","armor_impact_burn","armor_impact_hunger_burn","reinforced_mesh","armor_impact_hunger_shock","armor_impact_virus","armor_impact_hunger_virus","armor_impact_delay","armor_impact_hunger_delay"],
		"衝撃防具は無銘、残華、紫紋、蝕痕、琥珀の順に標準と喰を並べる")
	_expect(ids.armor_bullet == ["armor_bullet_light","armor_bullet_heavy","armor_bullet_burn","armor_bullet_hunger_burn","armor_bullet_shock","armor_bullet_hunger_shock","armor_bullet_virus","armor_bullet_hunger_virus","armor_bullet_delay","armor_bullet_hunger_delay"],
		"貫通防具は各系列の標準に喰が続く")
	_expect(not ids.has("amplifier") and not ids.has("stabilizer")
		and ids.interference == ["attack_uplink","attack_uplink_hunger","spd_uplink","spd_uplink_hunger","cyb_uplink","cyb_uplink_hunger","focus_lens","focus_core","defense_disruptor","defense_disruptor_hunger","spd_disruptor","spd_disruptor_hunger","cyb_disruptor","cyb_disruptor_hunger","hate_beacon","hate_beacon_hunger","hate_veil","hate_veil_hunger"],
		"増幅、照準補正、弱体とヘイト操作を干渉器1分類にまとめる")
	_expect(ids.cleanse == ["purge_burn","purge_burn_hunger","purge_shock","purge_shock_hunger","purge_virus","purge_virus_hunger","purge_delay","purge_delay_hunger"],
		"状態解除は専用品だけを残華、紫紋、蝕痕、琥珀の順で並べる")
	_expect(ids.blade.slice(0,6) == ["cutter","blade_wild_plain","blade_6","blade_2","blade_wild_burn","blade_7"],
		"武器の無銘と残華は、それぞれ標準、狂、喰の順")


# REQ-058-S07
func _check_support_pairs(config: Dictionary) -> void:
	var positions := Collections.module_positions(config)
	var pairs := {"force":"flux_core","clock":"clock_hunger","cells":"cells_hunger","focus_lens":"focus_core",
		"patch_kit":"repair_cache","restart_code":"restart_code_hunger","attack_uplink":"attack_uplink_hunger",
		"defense_disruptor":"defense_disruptor_hunger","spd_uplink":"spd_uplink_hunger","spd_disruptor":"spd_disruptor_hunger",
		"cyb_uplink":"cyb_uplink_hunger","cyb_disruptor":"cyb_disruptor_hunger","hate_beacon":"hate_beacon_hunger","hate_veil":"hate_veil_hunger",
		"purge_burn":"purge_burn_hunger","purge_shock":"purge_shock_hunger","purge_virus":"purge_virus_hunger","purge_delay":"purge_delay_hunger"}
	for base: String in pairs:
		var variant: String = pairs[base]
		if _expect(config.items.has(variant),"喰を収集できる: " + base):
			_expect(positions[variant] == positions[base]+1 and config.items[variant].cost > config.items[base].cost
				and config.reward_pools.by_item[variant] == config.reward_pools.by_item[base],
				"標準の直後は同用途の高容量派生: " + base)
	_expect(positions.clock == positions.force+2,"駆動系は増力芯、増力芯 - 喰 -、加速芯の順")

# REQ-012-S08
func _check_board_distance(config: Dictionary) -> void:
	var shooter := _passive_actor("sift")
	shooter.formation_cell = Vector2i.ZERO
	shooter.weapon_profiles = {"gear:1":{"rate":100,"attribute":"bullet","reach":1}}
	shooter.lines = [{"target":"enemy","action":"gear:1"}]
	var lower := _passive_actor("lower",[],1)
	lower.formation_cell = Vector2i(0,4)
	var upper := _passive_actor("upper",[],1)
	upper.formation_cell = Vector2i(2,0)
	_expect(Combat.new(config,[shooter],[lower,upper],10).step().target == "upper",
		"近い敵は出現順ではなく盤面上の距離で選ぶ")
	shooter.lines[0].target = "enemy_far"
	_expect(Combat.new(config,[shooter],[lower,upper],10).step().target == "lower",
		"遠い敵も盤面上の距離で選び、射程で除外しない")
	shooter.lines[0].target = "enemy"
	shooter.formation_cell = Vector2i(0,4)
	_expect(Combat.new(config,[shooter],[lower,upper],10).step().target == "lower",
		"味方の配置を動かすと近い敵が入れ替わる")
	shooter.formation_cell = Vector2i.ZERO
	lower.formation_cell = Vector2i(0,2)
	lower.formation_size = Vector2i(6,2)
	_expect(Combat.new(config,[shooter],[upper,lower],10).step().target == "lower",
		"大型の敵は中心でなく一番近い占有マスを使う")
	lower.formation_cell = Vector2i(0,3)
	_expect(Combat.new(config,[shooter],[upper,lower],10).step().target == "upper",
		"同じ距離では既存の並び順を優先する")

	var attacker := _passive_actor("attacker",[],80)
	attacker.lines = [{"target":"enemy","action":Combat.ENEMY_ATTACK}]
	attacker.attack_power = 4
	attacker.formation_cell = Vector2i.ZERO
	var a := _passive_actor("a")
	a.formation_cell = Vector2i(0,2)
	var b := _passive_actor("b")
	b.formation_cell = Vector2i(1,0)
	_expect(Combat.new(config,[a,b],[attacker],10).step().target == "b",
		"敵の通常攻撃も両盤面を並べた距離で味方を選ぶ")
	a.formation_cell = Vector2i(1,0)
	b.formation_cell = Vector2i(0,2)
	_expect(Combat.new(config,[a,b],[attacker],10).step().target == "a",
		"味方の位置を入れ替えると敵の通常攻撃の対象も入れ替わる")


# REQ-037-S03
func _check_ally_ranks(config: Dictionary) -> void:
	var front := _passive_actor("front")
	front.formation_cell = Vector2i(1,0)
	var rear := _passive_actor("rear")
	rear.formation_cell = Vector2i(0,2)
	var enemy := _passive_actor("enemy")
	enemy.formation_cell = Vector2i.ZERO
	var battle := Combat.new(config,[front,rear],[enemy],10)
	var weapon := {"effect":"attack","rate_key":"weapon","power":30,"rate":100}
	var enemy_attack := {"effect":"attack","rate_key":"enemy","power":30,"rate":100}
	var hit := {}
	battle._apply(battle.allies[0],battle.enemies[0],weapon,hit)
	_expect(hit.damage == 40,"前衛の武器ダメージは補正しない")
	hit = {}
	battle._apply(battle.allies[1],battle.enemies[0],weapon,hit)
	_expect(hit.damage == 38 and hit.success_percent == 100,"後衛の武器ダメージだけを5%下げる")
	hit = {}
	battle._apply(battle.enemies[0],battle.allies[0],enemy_attack,hit)
	_expect(hit.damage == 40,"前衛の被ダメージは補正しない")
	hit = {}
	battle._apply(battle.enemies[0],battle.allies[1],enemy_attack,hit)
	_expect(hit.damage == 34,"生存する前衛がいれば後衛の単体被ダメージを15%下げる")
	hit = {}
	battle.allies[0].hp = 0
	battle.allies[1].hp = 100
	battle._apply(battle.enemies[0],battle.allies[1],enemy_attack,hit)
	_expect(hit.damage == 40,"前衛が戦闘不能になると軽減は即座に消える")
	hit = {}
	battle.enemies[0].hp = 100
	battle._apply(battle.allies[1],battle.enemies[0],weapon,hit)
	_expect(hit.damage == 38,"前衛がいなくても後衛の武器ダメージは変わらない")
	hit = {}
	battle.allies[0].hp = 40
	battle.allies[1].hp = 100
	battle._apply(battle.enemies[0],battle.allies[1],enemy_attack.merged({"pattern":"row"}),hit)
	_expect(hit.damage == 40,"列攻撃には単体被ダメージ軽減を適用しない")
	hit = {}
	battle._apply(battle.enemies[0],battle.allies[1],enemy_attack,hit)
	_expect(hit.damage == 34,"前衛が復帰したら後衛の軽減も再開する")
	hit = {}
	battle.enemies[0].hp = 100
	battle._apply(battle.allies[1],battle.enemies[0],weapon.merged({"hits":2}),hit)
	_expect(hit.damage == 76,"連撃は各ヒットに後衛の補正を適用する")


# REQ-061-S02
# REQ-061-S03
func _check_weapon_scope_and_fusion(config: Dictionary) -> void:
	var shooter := _passive_actor("sift")
	shooter.weapon_profiles = {"gear:1":{"rate":100,"attribute":"bullet","pattern":"row","hits":1,"reach":1}}
	shooter.lines = [{"target":"enemy_hp_min","action":"gear:1"}]
	var far := _passive_actor("far",[],1,30)
	var paired := _passive_actor("paired",[],1,80)
	var separate := _passive_actor("separate",[],1,50)
	far.row = 3
	far.formation_cell = Vector2i(4,0)
	paired.formation_cell = Vector2i(0,0)
	separate.formation_cell = Vector2i(4,3)
	var battle := Combat.new(config,[shooter],[far,paired,separate],10)
	var strike := battle.step()
	_expect(int(strike.get("target_count",0)) == 2 and battle.enemies[0].hp < 30
		and battle.enemies[1].hp < 80 and battle.enemies[2].hp == 50,
		"本編の横列武器は距離で除外せず、選んだ敵の列だけに命中する")
	shooter.weapon_profiles["gear:1"].pattern = ""
	battle = Combat.new(config,[shooter],[far,paired,separate],10)
	_expect(battle.step().target == "far" and battle.enemies[1].hp == 80,"射程なしでも単体武器は相手を1体だけ選ぶ")
	var game := Session.new(config,7419)
	game.campaign_stage = 2
	game.maintenance = 100
	var parent := game.module_instance(1)
	for count in 3:
		var before := game.module_values(parent).duplicate()
		var cost := game.fusion_cost(parent)
		var reserve := game.maintenance
		var id := game.grant("cutter")
		_expect(game.fuse_module(parent.id,id) and game.maintenance == reserve-cost,"最終合成も同種の素材とエネルギーを消費する")
		var after := game.module_values(parent)
		if count == 2:
			_expect(after.effect in config.weapon_families.blade.fusion_effects and after.value == before.value
				and after.cost == before.cost and game.weapon_rate(after) == game.weapon_rate(before),"効果なし武器の+3は攻撃と容量を変えず効果を付与する")
		else:
			_expect(after.effect == "" and after.value > before.value,"+1と+2では通常の強化のみ")
	var with_effect := game.module_instance(game.grant("precision_edge"))
	with_effect["fusion_count"] = 2
	_expect(game.fusion_effect_options(with_effect).is_empty(),"既存の効果付き武器の効果は上書きしない")
	var defense := game.module_instance(game.grant("mesh"))
	defense["fusion_count"] = 2
	_expect(game.fusion_effect_options(defense).is_empty(),"防具に武器の効果は付与しない")


# REQ-061-S06
func _check_paid_weapon_accuracy(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	var starter := game.inventory.filter(func(item): return item.owner == "sift" and item.key == "cutter")[0] as Dictionary
	var armor := game.inventory.filter(func(item): return item.owner == "sift" and item.key == "mesh")[0] as Dictionary
	var lens := game.grant("focus_core")
	var cost := Capacity.total(game.module_usage())
	_expect(game.equip(lens,"sift") and game.module_instance(armor.id).owner == "sift",
		"容量を払って武器・防具・照準補正を同時に採用できる")
	_expect(Capacity.total(game.module_usage()) == cost + int(config.items.focus_core.cost),
		"照準補正の容量を採用時に消費する")
	var action := "gear:%d" % starter.id
	var base := game.weapon_rate(config.items.cutter)
	game.position = Vector2i(2,1)
	game.start_battle(["scout"],false)
	var battle := game.combat
	var source: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	var effect := battle._effect(source,action)
	_expect(int(effect.rate) == base and battle._action_chance(source,target,effect) == 100,
		"図鑑の90%は変えずに戦闘中の採用補正で上げ、100%で止める")
	effect.rate = 60
	_expect(battle._action_chance(source,target,effect) == 75,
		"低成功率の武器も15ポイントだけ底上げする")
	var control: Dictionary = config.cyb_rules
	var status_before := battle._status_chance(source,target,"burn")
	source.accuracy = 0
	_expect(battle._action_chance(source,target,effect) == 60 and battle._status_chance(source,target,"burn") == status_before
		and status_before == roundi(Combat.cyb_effect_chance(control,int(source.cyb),"status_base") * 0.5),
		"外すと元の成功率に戻り、追加効果の抽選には影響しない")


# REQ-061-S05
func _check_weapon_success(config: Dictionary) -> void:
	var game := Session.new(config,7419)
	for key: String in ["cutter","precision_edge","scatter"]:
		var item: Dictionary = config.items[key]
		_expect(not item.weapon.has("rate") and game.weapon_rate(item) == int(config.combat_modules.weapon_rates[item.catalog_family]),
			"個別成功率がない既存武器には分類値を使う: "+key)
	var ids := [game.grant("blade_3"),game.grant("blade_wild_shock")]
	var profiles := []
	for id: int in ids:
		var instance := game.module_instance(id)
		instance.owner = "sift"
		instance["fusion_gains"] = {"value":1}
		instance["fusion_count"] = 1
		var profile: Dictionary = game.stats("sift").weapon_profiles["gear:"+str(id)]
		var expected := int(config.items[instance.key].weapon.get("rate",-1))
		_expect(expected >= 0 and profile.rate == expected,"装備と合成後も個別の基礎成功率を使う")
		profiles.append(profile)
	_expect(profiles[0].rate > profiles[1].rate,"同分類の武器の実戦成功率が異なる")
	var differing := false
	for seed in range(100,132):
		var results := []
		for profile: Dictionary in profiles:
			var attack := _passive_actor("attacker")
			attack.weapon_profiles = {"gear:1":profile}
			var target := _passive_actor("target",[],1)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed
			var fight := Combat.new(config,[attack],[target],10,{},rng)
			var event := fight.step()
			_expect(event.get("success_percent") == profile.rate,"戦闘判定が個別武器の成功率を使う")
			results.append(not event.failed)
		if results == [true,false]:
			differing = true
			break
	_expect(differing,"同じ乱数でも安定型は当たり低成功率型は失敗する場合がある")


# REQ-059-S06
# REQ-059-S07
# REQ-059-S08
func _check_defense_and_support(config: Dictionary) -> void:
	var families := {"cut":"armor_cut","impact":"armor_impact","bullet":"armor_bullet","cyber":"armor_cyber"}
	var order := {}
	for row: Dictionary in Collections.modules(config,{},true):
		order.get_or_add(row.family,[]).append(row.key)
	var series := ["","burn","shock","virus","delay"]
	var names := ["","残華","紫紋","蝕痕","琥珀"]
	var heavy := {"cut":"armor_cut_heavy","impact":"armor_impact_heavy","bullet":"armor_bullet_heavy","cyber":"armor_cyber_heavy"}
	for attribute: String in families:
		var ids: Array = order[families[attribute]]
		var reward_pool: Array = config.reward_pools.groups["armor:"+attribute].all
		_expect(reward_pool.size() == ids.size() and ids.all(func(id): return id in reward_pool),
			"全装甲が従来の属性別報酬候補に入る: "+attribute)
		if not _expect(ids.size() == 10 and ids.all(func(id): return config.items[id].armor_attribute == attribute),
				"各装甲系統の無銘と4耐性は各2点: "+attribute):
			continue
		var base_name: String = config.items[ids[0]].name
		_expect(not base_name.contains(" - ") and ids[1] == heavy[attribute],"無銘の直後に喰、既存のIDを保持: "+attribute)
		for index in series.size():
			var left: Dictionary = config.items[ids[index*2]]
			var right: Dictionary = config.items[ids[index*2+1]]
			var status: String = series[index]
			var name: String = names[index]
			_expect(left.get("resistance","") == status and right.get("resistance","") == status,
				"標準と喰は同系列で耐性が同じ: %s %s" % [attribute,status])
			_expect(left.name == (base_name if name.is_empty() else "%s - %s -" % [base_name,name])
				and right.name == ("%s - 喰 -" % base_name if name.is_empty() else "%s - %s・喰 -" % [base_name,name]),
				"名称で標準と喰を区別する: %s %s" % [attribute,status])
			_expect(right.value > left.value and right.cost > left.cost,"喰は高防御・高容量: %s %s" % [attribute,status])
			if status == "burn":
				_expect(left.cost == 4,"標準の残華の容量は4: "+attribute)
	var pools := []
	for block: Dictionary in config.campaign.blocks:
		pools.append_array(block.normal.drops)
		pools.append_array(block.released.drops)
	for key: String in ["armor_cut_heavy","armor_cut_shock","armor_impact_light","armor_impact_delay","armor_bullet_light",
		"armor_bullet_heavy","armor_bullet_burn","armor_cyber_heavy","armor_cyber_virus",
		"spd_uplink","spd_disruptor","cyb_uplink","cyb_disruptor","purge_burn","purge_shock","purge_virus","purge_delay"]:
		_expect(config.items.has(key) and key in pools,"追加モジュールが通常の報酬候補に入る: "+key)
	for key: String in ["attack_uplink","spd_uplink","cyb_uplink","defense_disruptor","spd_disruptor","cyb_disruptor"]:
		var id := key + "_hunger"
		if not _expect(config.items.has(id),"干渉器の高容量版がある: " + key):
			continue
		var base: Dictionary = config.items[key]
		var variant: Dictionary = config.items[id]
		_expect(variant.name == base.name + " - 喰 -" and variant.support == base.support and variant.cost > base.cost
			and signi(variant.amount) == signi(base.amount) and absi(variant.amount) > absi(base.amount),
			"喰は同じ対象・効果・期間で効果量と容量が大きい: " + key)
		_expect(id in config.reward_pools.groups.support.all,"喰は従来のサポート報酬から取得できる: " + key)
	for key: String in ["spd_uplink","spd_disruptor","cyb_uplink","cyb_disruptor"]:
		if not _expect(config.items.has(key),"SPD/CYBのサポートを採用できる: "+key):
			continue
		var item: Dictionary = config.items[key]
		var actor := _passive_actor("operator",[],25)
		var ally := _passive_actor("ally",[],15)
		var enemy := _passive_actor("enemy",[],17)
		var battle := Combat.new(config,[actor,ally],[enemy],8)
		var effect: Dictionary = item.support.duplicate()
		effect.merge({"effect":"support","amount":item.amount})
		var gain: bool = item.amount > 0
		var target: Dictionary = battle.allies[1] if gain else battle.enemies[0]
		var other: Dictionary = battle.enemies[0] if gain else battle.allies[1]
		target.cyb = 20
		var stat: String = effect.stat
		var base := battle._stat(target,stat)
		var chance_before := battle._status_chance(target,other,"burn")
		_expect(not battle._cannot_act(battle.allies[0],other,"","support:1",effect).is_empty(),"逆陣営に同じサポートを使えない")
		battle._apply(battle.allies[0],target,effect,{},true)
		_expect(battle._stat(target,stat) == base+item.amount,"対象の能力を一時的に変える")
		if stat == "speed":
			_expect(battle._order.find(battle.allies[1]) < battle._order.find(battle.enemies[0]),"SPD変更を直後の行動順に反映する")
		else:
			_expect((battle._status_chance(target,other,"burn")-chance_before)*item.amount > 0,"CYB補正は状態付与率に反映する")
		battle.round_number += int(effect.duration)
		_expect(battle._stat(target,stat) == base,"期間終了で基礎値に戻る")
	for kind: String in ["burn","shock","virus","delay"]:
		var skill := "purge_"+kind
		if not _expect(config.skills.has(skill),"状態専用の解除を用意する: "+kind):
			continue
		var condition := "ally_status_"+kind
		var other := "shock" if kind == "burn" else "burn"
		_expect(Combat.trigger_actions_for(config,[skill,"purge_"+other],condition) == ["skill:"+skill],
			"対応する専用品だけを選べる")
		var healer := _passive_actor("healer")
		healer.skills = [skill]
		healer.triggers = [{"condition":condition,"action":"skill:"+skill}]
		var battle := Combat.new(config,[healer,_passive_actor("ally")],[_passive_actor("enemy")],8)
		var target: Dictionary = battle.allies[1]
		battle._apply_status(battle.enemies[0],target,other,0,{})
		for count in 2:
			battle._apply_status(battle.enemies[0],target,kind,0,{},false)
		var event := battle.step()
		_expect(event.get("source") == "trigger" and event.get("spend") == 2 and not target.statuses.has(kind)
			and target.statuses.has(other),"選んだ状態の全層だけを即時解除する: "+kind)


# REQ-032-S07, REQ-032-S08, REQ-032-S09
func _check_revisit_compute(config: Dictionary) -> void:
	var scenario := config.duplicate(true)
	for b: Dictionary in scenario.campaign.blocks:
		b.released.chance = 1.0
		b.released.patrol_chance = 0.0
		b.released.compute.enemy_drop_percent = 0
		b.released.compute.chest_drop_percent = 0
	var rule: Dictionary = scenario.campaign.released_revisit
	var game := Session.new(scenario,7419)
	var start := Vector2i(9,34)
	var neighbor := Vector2i(10,34)
	game.position = start
	game._walked_tiles[neighbor] = true
	game.campaign_stage = 4
	var found := 0
	var paid := 0
	for i in range(82):
		game.maintenance = 500
		var destination := neighbor if i % 2 == 0 else start
		_expect(game.move(destination-game.position),"解除後の通路を往復")
		if game.combat == null:
			_expect(i >= 2,"解除後の初回2マスは減衰しない")
			continue
		var repeat := i >= 2
		found += int(repeat)
		var count := game.combat.enemies.size()
		for enemy: Dictionary in game.combat.enemies:
			enemy.hp = 0
		game.combat.result = "win"
		game._settle_battle()
		if repeat and game.compute_pending == count*int(rule.enemy_compute):
			paid += 1
		if not repeat:
			_expect(game.compute_pending == 0,"初回通過で遭遇した戦闘は通常の演算資源抽選")
		var ignore: Array = []
		ignore.resize(game.loot.size())
		ignore.fill(false)
		game.confirm_loot(ignore)
	_expect(found >= 20 and found <= 60 and paid == found,"再訪抽選を減らし、再訪戦の撃破報酬を必ず付与")
	var save := preload("res://game/save_slot.gd")
	var save_path := "user://sift-test-released-visits-%d.dat" % OS.get_process_id()
	var saved := save.write(game,save_path)
	var reloaded := save.read(scenario,save_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_expect(saved == OK and reloaded.has("game") and reloaded.game.get("_released_walked_tiles") == {start:true,neighbor:true},"解除後の徒歩履歴を復元")
	game._open_archive(["mesh"])
	_expect(game.compute_pending == int(rule.archive_compute),"解除後の初回アーカイブには確定報酬")
	_expect(_confirm(game) and game.return_to_base(),"初回取得を精算して帰還する")
	game.position = start
	game._open_archive(["mesh"])
	_expect(game.compute_pending == 0 and not game.loot.is_empty(),"帰還で復活したアーカイブはモジュールだけ受け取る")
	var patrol_config := scenario.duplicate(true)
	patrol_config.campaign.blocks[3].released.chance = 0.00001
	patrol_config.campaign.blocks[3].released.patrol_chance = 1.0
	var patrols := 0
	for test_seed in range(80):
		var trial := Session.new(patrol_config,7419+test_seed)
		trial.campaign_stage = 4
		trial.position = start
		trial._released_walked_tiles[neighbor] = true
		if trial.move(neighbor-start) and trial.combat != null:
			patrols += 1
	_expect(patrols >= 20 and patrols <= 60,"再訪では巡回の抽選率も下がる")

# REQ-075-S01
func _check_signal_walk(config: Dictionary) -> void:
	var game := Session.new(_deterministic_config(config),214)
	game.developer.free_energy = true
	game.developer.skip_battle = true
	var direction := Vector2i.ZERO
	for candidate in DIRECTIONS:
		if game.tile_at(game.position+candidate) == ".":
			direction = candidate
			break
	if not _expect(direction != Vector2i.ZERO,"信号の歩数を測れる通路がある"):
		return
	for index in 9:
		_expect(game.move(direction if index % 2 == 0 else -direction),"往復の移動を数える")
	_expect(game.take_signal_route().is_empty(),"9歩では信号が出ない")
	_expect(not game.move(Vector2i.ZERO) and game.take_signal_route().is_empty(),"移動失敗を数えない")
	_expect(game.move(-direction) and game.take_signal_route().size() > 1,"10歩目で信号が出る")
	_expect(game.take_signal_route().is_empty(),"信号は1回だけ出る")

# REQ-075-S02
func _check_signal_shortest(config: Dictionary) -> void:
	var game := Session.new(config,215)
	var target: Dictionary = _staged(config.campaign.sites)[0]
	var goal := Vector2i(target.at[0],target.at[1])
	var before := game.discovered.duplicate()
	var route := game.signal_route()
	_expect(not route.is_empty() and route.front() == game.position and route.back() == goal,"現在地から必須地点までの経路を得る")
	_expect(game.discovered == before,"経路を計算しても未探索マスを開示しない")
	var distance := _path(game,goal).size()
	var adjacent := not route.is_empty()
	for index in range(1,route.size()):
		var step := route[index] - route[index-1]
		adjacent = adjacent and step in DIRECTIONS and game.tile_at(route[index]) not in ["#","L"]
	_expect(route.size()-1 == distance,"歩ける最短経路に沿う")
	_expect(adjacent,"信号は壁や閉じたゲートを通過しない")
	game.completed = true
	_expect(game.signal_route().is_empty(),"走破後は信号を描かない")

# REQ-075-S03
func _check_nearby_ai_signal(config: Dictionary) -> void:
	var game := Session.new(config,217)
	var main := game.signal_route()
	if not _expect(main.size() > 1,"比較用に必須地点の経路を取る"):
		return
	var block := game.sector_number(game.position)
	var before := game.discovered.duplicate()
	var expected := {}
	for site: Dictionary in config.campaign.sites:
		var point := Vector2i(site.at[0],site.at[1])
		if site.kind == "optional" and game.sector_number(point) == block:
			var fixture_route := _path(game,point)
			if not fixture_route.is_empty():
				expected[point] = fixture_route.size()
	var echoes := game.nearby_ai_signal_routes(main.back())
	var found := {}
	for path: Array[Vector2i] in echoes:
		found[path.back()] = path.size()-1
		_expect(path.front() == game.position
			and path.all(func(point: Vector2i): return game.sector_number(point) == block),"各応答は同じブロックを通って受信地点につながる")
	if not _expect(expected.size() > 1 and found == expected and game.discovered == before and game.signal_route() == main,
			"歩いて行ける任意のAI全員を最短経路で選ぶ。開示と本信号は変えない"):
		return
	var first_source: Vector2i = echoes.front().back()
	game._cleared_sites[first_source] = true
	echoes = game.nearby_ai_signal_routes(main.back())
	_expect(echoes.size() == expected.size()-1 and not echoes.any(func(path: Array): return path.back() == first_source),
		"撃破済みのAIだけを候補から除外する")
	for point in expected:
		game._cleared_sites[point] = true
	_expect(game.nearby_ai_signal_routes(main.back()).is_empty(),"同じブロックに候補がなければ弱い信号は出ない")

	var former_boss: Vector2i = main.back()
	game._cleared_sites[former_boss] = true
	_expect(game.nearby_ai_signal_routes(Vector2i(-1,-1)).is_empty(),"進行中の必須AIや未解放の再戦は赤い信号を返さない")
	game.campaign_stage = 4
	echoes = game.nearby_ai_signal_routes(Vector2i(-1,-1))
	_expect(echoes.any(func(path: Array): return path.back() == former_boss),"解放後は任意の再戦AIを候補に戻す")
	game._cleared_rematches[former_boss] = true
	var after := game.nearby_ai_signal_routes(Vector2i(-1,-1))
	_expect(after.size() == echoes.size()-1 and not after.any(func(path: Array): return path.back() == former_boss),
		"攻略済みの再戦AIだけを候補から除外する")

# REQ-082-S01
func _check_status_shields(config: Dictionary) -> void:
	var fixture := config.duplicate(true)
	fixture.cyb_rules.support_base = 100
	fixture.cyb_rules.status_base = 100
	var kinds := ["burn","shock","virus","delay"]
	for kind: String in kinds:
		var key := "shield:"+kind
		var item_key := "shield_"+kind
		var action := "skill:"+item_key
		var game := Session.new(fixture,375)
		var id := game.grant(item_key)
		_expect(item_key in fixture.reward_pools.groups["skill:shield"].all and game.equip(id,"sift")
			and action in game.available_actions("sift") and game.set_line("sift",0,"self",action),
			"通常報酬に含まれ、採用した遮断符をプロトコルで使える: "+kind)
		var caster := _passive_actor("caster",[],80)
		caster.skills = [item_key]
		caster.lines = [{"target":"low:90","action":action}]
		var enemy := _passive_actor("enemy",[],10)
		var battle := Combat.new(fixture,[caster,_passive_actor("ally",[],20,80)],[enemy],8)
		var ally: Dictionary = battle.allies[1]
		battle._apply_status(battle.enemies[0],ally,kind,0,{})
		var previous: Array = ally.statuses[kind].duplicate(true)
		var use := battle.step()
		_expect(use.kind == "shield" and not use.failed and use.spend == 1 and ally.modifiers.has(key)
			and ally.statuses[kind] == previous,"遮断符はここから有効で既存の状態は消さない: "+kind)
		var attack := {"effect":"attack","power":10,"rate":100,"cost":0,"attribute":"cut","status":kind}
		var hit := {"damage":0}
		var other: String = kinds[(kinds.find(kind)+1)%kinds.size()]
		attack.field_effects = [kind,other]
		attack.field_chance = 100
		battle._apply(battle.enemies[0],ally,attack,hit,true)
		_expect(int(hit.damage) > 0 and hit.get("shield_blocked",false) and ally.statuses[kind] == previous
			and ally.statuses.has(other) and not hit.field_statuses.any(func(entry): return entry.get("shield_blocked",false)),
			"攻撃ダメージと他の状態は通し、重複した直接付与は一度だけ遮断する: "+kind)
		attack.status = ""
		var field_hit := {"damage":0}
		battle._apply(battle.enemies[0],ally,attack,field_hit,true)
		_expect(int(field_hit.damage) > 0 and ally.statuses[kind] == previous
			and field_hit.field_statuses.any(func(entry): return entry.get("shield_blocked",false)),
			"複合攻撃の効果も対応するものだけ遮断する: "+kind)
		if kind == "burn":
			var tick := battle._tick_damage(ally)
			_expect(tick.damage > 0,"付与済みの延焼ダメージを遮断しない")
		battle.round_number += 1
		battle._start_round()
		battle._apply_status(battle.enemies[0],ally,kind,0,{})
		_expect(not ally.modifiers.has(key) and ally.statuses[kind].size() == previous.size()+1,
			"次のラウンドには同じ状態が通常どおり付与される: "+kind)

# REQ-037-S04
func _check_ai_rear_positions(config: Dictionary) -> void:
	for seed in [1,42,7419,7420]:
		var game := Session.new(config,seed)
		game.campaign_stage = 4
		for catalogue: Dictionary in [config.campaign.site_index,config.campaign.rematch_index,config.campaign.exterior_bosses]:
			for key: String in catalogue:
				var xy := key.split(",")
				game.position = Vector2i(int(xy[0]),int(xy[1]))
				var site: Dictionary = catalogue[key]
				if not _expect(game.start_battle(site.group,site.get("kind") == "final",site),"本編の専用戦を開始: "+site.name):
					continue
				var enemies: Array = game.combat.enemies
				var chief := Rect2i(enemies[0].formation_cell,enemies[0].formation_size)
				var board := Rect2i(Vector2i.ZERO,Vector2i(8,6))
				_expect(board.encloses(chief) and chief.end.x == 8 and enemies.slice(1).all(func(enemy: Dictionary) -> bool:
					var rect := Rect2i(enemy.formation_cell,enemy.formation_size)
					return board.encloses(rect) and rect.end.x <= chief.position.x
				),"主敵が右端、護衛が完全に手前: "+site.name)
				if site.get("kind") == "final":
					_expect(game.combat._best_strip(enemies,"row").size() == 2 and game.combat._best_strip(enemies,"column").is_empty()
						and game.combat._target_distance(game.combat.allies[0],enemies[0]) > game.combat._target_distance(game.combat.allies[0],enemies[1]),
						"継承システムの実距離と列攻撃は後ろの占有位置を参照する")
				game.combat = null
		game.campaign_stage = 0
		game.position = Vector2i(4,3)
		_expect(game.start_battle(["guard"],false,{},true)
			and game.combat.enemies[0].formation_cell.x == 4,"高出力警備AIの初戦も右端に置く")
		game.combat = null
		var snapshot := RandomNumberGenerator.new()
		snapshot.state = game._formation_rng.state
		var sizes: Array[Vector2i] = [Vector2i(3,2),Vector2i(3,3)]
		var expected := Formation.enemy_layout(sizes,snapshot)
		_expect(game.start_battle(["runner","drone"],false)
			and game.combat.enemies.map(func(enemy: Dictionary): return enemy.formation_cell) == expected
			and game._formation_rng.state == snapshot.state,"通常遭遇は従来と同じ配置と抽選を使う")

# REQ-084-S04
func _check_hate_archives(config: Dictionary) -> void:
	for seed in [1,42,7419,7420]:
		var game := Session.new(_deterministic_config(config),seed)
		for index in 2:
			var at: Vector2i = [Vector2i(2,7),Vector2i(30,17)][index]
			var expected: String = ["hate_beacon","hate_veil"][index]
			game.campaign_stage = index
			game.position = at
			var tile := game.tile_at(at)
			_expect(tile == "C","既存のアーカイブを利用する")
			game._arrive(at,tile,false)
			var symbols := game.loot.filter(func(key): return String(key).begins_with("hate_"))
			_expect(game.loot.size() == 2 and symbols.size() == 1 and symbols[0] in [expected,expected+"_hunger"],
				"序盤の既存報酬を維持して対応するヘイト符を1件追加する")
			game.loot.clear()
			game.compute_pending = 0
