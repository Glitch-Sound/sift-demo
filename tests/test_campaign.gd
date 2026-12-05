extends SceneTree

const Tuning := preload("res://game/tuning.gd")
const Session := preload("res://game/session.gd")
const Campaign := preload("res://game/campaign.gd")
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
	_check_invalid_config(original.data)
	_expect(not original.data.has("campaign") and original.data.progression.level_cap == 10,"従来の読み込みは従来の区画と上限を維持する")
	var dimensions_valid: bool = config.map.size() == 100 and config.map.all(func(row): return row.length() == 100)
	if not _expect(dimensions_valid and campaign.blocks.size() == 4,"50×50の4ブロックを100×100の地図として読み込む"):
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
	config = _deterministic_config(config)
	var game := Session.new(config,int(config.seed))
	_expect(game.sector_number(Vector2i(49,49)) == 1 and game.sector_number(Vector2i(50,49)) == 2
		and game.sector_number(Vector2i(50,50)) == 3 and game.sector_number(Vector2i(49,50)) == 4,
		"継ぎ目の前後で4ブロックを区別する")
	_check_route(game,required,gates,optional)
	_check_preserve(config,required.back())
	print("4ブロック検証: %s (%d件、失敗%d件)" % ["成功" if failures == 0 else "失敗",checks,failures])
	quit(0 if failures == 0 else 1)

## 専用戦闘とゲートを確実に検証するための調整。通常の勝率や攻略時の資源量は測らない。
func _deterministic_config(original: Dictionary) -> Dictionary:
	var config := original.duplicate(true)
	config.base_maintenance = 10000
	config.retreat = {"base_percent":100,"luk_percent_per_point":0}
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
		config.characters[key].luck = 10000
	for block in config.campaign.blocks:
		for phase in ["normal","released"]:
			block[phase].chance = 0
			block[phase].patrol_chance = 0
			block[phase].module_drops = {"one_percent":0,"two_percent":0}
			block[phase].compute = {"enemy_drop_percent":0,"chest_drop_percent":100,"chest_amount":1 if phase == "normal" else 7}
	return config

func _check_invalid_config(base: Dictionary) -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(Tuning.CAMPAIGN_PATH))
	if not _expect(layout is Dictionary,"生のブロック定義を読み直せる"):
		return
	var broken: Dictionary = layout.duplicate(true)
	broken.sites.pop_back()
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"各ブロックの専用戦闘数が不足すると拒否する")
	broken = layout.duplicate(true)
	broken.sites[0].group = ["unknown_enemy"]
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"不明なボス編成を拒否する")
	broken = layout.duplicate(true)
	broken.gates[0].stage = 2
	_expect(not Campaign.compose(base,broken).get("error","").is_empty(),"初期段階で次の必須戦闘に到達できないデータを拒否する")

# REQ-048-S01 / REQ-048-S02
func _check_route(game: Session, required: Array, gates: Array, optional: Array) -> void:
	# 既存の加入とアーカイブへ、実際に地図を移動する。
	var old_chest := Vector2i(3,1)
	var old_node := _recruit_node(game,"pulse")
	var first_door := Vector2i(4,1)
	if _walk_to_side(game,old_chest).x < 0 or not _step(game,old_chest,true) or not _step(game,first_door):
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
			if not _check_wipe(game,goal,gate) or not _walk(game,goal):
				return
		if not _expect(game.interact(),"専用戦闘を開始できる: %d" % stage):
			return
		if not _resolve(game,goal,stage):
			return
		if stage == 4:
			if not _check_release(game,locked_optional,old_chest,old_node,first_door,released_archive,old_loot):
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
	for module in guaranteed_rewards:
		_expect(game.loot.has(module),"追加強敵は定義済みの報酬候補を出す: " + String(module))
	var reserve_before := game.reserve_count()
	if not _expect(_confirm(game,not guaranteed_rewards.is_empty()) and game.campaign_stage == next_stage,"結果を確定して進行を更新する: %d" % next_stage):
		return false
	_expect(game.encounter_site(site).is_empty(),"撃破確定後の専用戦闘は再出現しない")
	_expect(game.completed == (next_stage == 5),"継承システム以外の勝利では走破しない")
	if next_stage == 5:
		_expect(game.ending == "destroyed" and game.story_notice.title == "走破完了：新しい文明" and String(game.story_notice.detail).contains("自分たちの手で新しい文明"),"破壊の結末を表示する")
	if not guaranteed_rewards.is_empty():
		_expect(game.reserve_count() == reserve_before + 1,"任意の強敵の報酬を確定すると予備に入る")
	_expect(game.story_notice.is_empty() == (before == next_stage),"進行が変わる勝利でだけ物語を通知する")
	if not game.story_notice.is_empty():
		_expect(not game.move(Vector2i.RIGHT),"進行の通知を閉じるまで移動しない")
		_expect(game.dismiss_story() and game.story_notice.is_empty(),"進行の通知を閉じられる")
	return true

# REQ-048-S02
func _check_release(game: Session, optional: Array, old_chest: Vector2i, old_node: Vector2i, old_door: Vector2i, archive: Vector2i, old_loot: Dictionary) -> bool:
	_expect(game.emptied_chests.has(old_chest) and game.owned_facilities.has(old_node)
		and game.connected_facilities.has(old_node) and game.inventory.has(old_loot)
		and game.opened.has(old_door) and game.discovered.has(old_chest) and game.recruited.has("patch"),
		"監査後も既存の地図・開通・確保・取得・加入を保持する")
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
		and game.compute_held == compute_before + 7,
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
