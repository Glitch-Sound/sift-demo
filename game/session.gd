extends RefCounted
## 編成、探索、戦闘の精算を1回の走破の状態として管理する。

const Locale := preload("res://game/localization.gd")
const Combat := preload("res://game/combat.gd")
const FieldEncounters := preload("res://game/field_encounters.gd")
const Formation := preload("res://game/battle_formation.gd")
const Capacity := preload("res://game/capacity.gd")
const Modules := preload("res://game/combat_modules.gd")
const Targets := preload("res://game/protocol_targets.gd")
const Collections := preload("res://game/collection_catalog.gd")
const Campaign := preload("res://game/campaign.gd")
const Rewards := preload("res://game/reward_pools.gd")
const ExpeditionProgress := preload("res://game/expedition_progress.gd")

var data: Dictionary
var seed: int
var position := Vector2i.ZERO
var registered_base := Vector2i.ZERO
var maintenance: int
var _maintenance_refill_locked := false
var compute_held := 0
var compute_pending := 0
var compute_intake := {}
var _compute_window := {}
var developer := {"reveal_map":false,"warp":false,"skip_battle":false,"free_energy":false,"protect_reserves":false,"show_collections":false}
var _metrics_assisted := false
var cycles := 0
var underway := false
var completed := false
var campaign_stage := 0
var ending := ""
const PASSIVE_LEVEL := 20
var unlocked_capstones := {}
var _walked_tiles := {}
var _expedition_progress: ExpeditionProgress
var _released_walked_tiles := {}
const SIGNAL_WALK_INTERVAL := 10
const SIGNAL_DIRECTIONS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
var _signal_steps := 0
var _signal_pending := false
var _fork_steps := 0
var _fork_reward_cycle := -1
var story_notice := {}
var _read_field_logs := {}
var _collected_modules := {}
var _collected_enemies := {}
var _defeated_forms := {}
var _collected_protocols := {}
const PROTOCOL_OPENING_BATTLES := 5
var _protocol_battles := 0
var _protocol_wins := 0
var _collected_triggers := {}
var _read_block_intros := {}
var _furthest_block := 1
var _cleared_sites := {}
var _cleared_rematches := {}
var _attempted_ai_sites := {}
var _attempted_ai_rematches := {}
var _battle_site := {}
var _battle_revisit_compute := 0
var _pending_site := {}
var owned_facilities := {}
var connected_facilities := {}
var recruitment_notice := {}
var discovered := {}
var opened := {}
var emptied_chests := {}
var _archive_compute_rolls := {}
var _defeated_guard_posts := {}
var _guard_battle := false
var inventory: Array = []
const CLUSTER_LIMIT := 3
var _cluster_index := 0
var _cluster_slots := {}
var _budgets: Dictionary
var recruited: Array = ["sift"]
var active: Array = ["sift"]
var _ally_layout := {}
var hp := {}
var _levels := {}
var _experience := {}
var protocols := {}
var triggers := {}
var loot: Array = []
var combat: Combat
var summary := {}
var return_alert := {}
var events: Array[String] = []
var notice := ""
var _id := 0
var _boss_battle := false
var _battle_pool := 0
var _finish_pending := false
var _encounter_rng := RandomNumberGenerator.new()
var _field_enemy_rng := RandomNumberGenerator.new()
var _intrusion_rng := RandomNumberGenerator.new()
var _patrol_rng := RandomNumberGenerator.new()
var _retreat_rng := RandomNumberGenerator.new()
var _formation_rng := RandomNumberGenerator.new()
var _loot_rng := RandomNumberGenerator.new()
var _archive_reward_rng := RandomNumberGenerator.new()
var _battle_reward_rng := RandomNumberGenerator.new()
var _combat_rng := RandomNumberGenerator.new()
var _compute_drop_rng := RandomNumberGenerator.new()
var _compute_loss_rng := RandomNumberGenerator.new()
var _fusion_rng := RandomNumberGenerator.new()
var _protocol_event_rng := RandomNumberGenerator.new()

## 検証済みの調整値と再現用シードから走破を初期化する。
func _init(config: Dictionary, run_seed: int) -> void:
	data = config
	for key: String in Targets.START:
		_collected_protocols[key] = true
	seed = run_seed
	_encounter_rng.seed = seed
	_field_enemy_rng.seed = seed ^ 0xE13D
	_intrusion_rng.seed = seed ^ 0x1A71
	_patrol_rng.seed = seed ^ 0x7061
	_retreat_rng.seed = seed ^ 0x3E71
	_formation_rng.seed = seed ^ 0xF04D
	_loot_rng.seed = seed ^ 0x51F7
	_archive_reward_rng.seed = seed ^ 0xA2C6
	_battle_reward_rng.seed = seed ^ 0xB6D3
	_combat_rng.seed = seed ^ 0xB477
	_compute_drop_rng.seed = seed ^ 0xC034
	_compute_loss_rng.seed = seed ^ 0x1095
	_fusion_rng.seed = seed ^ 0xF056
	_protocol_event_rng.seed = seed ^ 0x75BF
	for y in data.map.size():
		var start: int = data.map[y].find("B")
		if start >= 0:
			position = Vector2i(start,y)
			break
	registered_base = position
	owned_facilities[position] = true
	connected_facilities[position] = true
	_compute_window = {"goal":compute_target(data.compute,0.0),"peak":0,"sum":0}
	for item in data.starting_items:
		_id += 1
		inventory.append({"id":_id,"key":item.item,"owner":item.owner})
		_collected_modules[item.item] = true
	_budgets = Capacity.initial_budget(data,_capacity_commitments(),reserve_count())
	maintenance = maintenance_limit()
	_init_character("sift")
	_reveal()
	_log(Locale.text("中継ノードから探索開始。外周では他の生存者も物資を探している。"))

## 座標に対応する地図記号を返す。範囲外は壁。
func tile_at(point: Vector2i) -> String:
	var campaign: Dictionary = data.get("campaign",{})
	if point.y < 0 or point.y >= data.map.size() or point.x < 0 or point.x >= data.map[point.y].length():
		if not feature_unlocked("admin_key") or not campaign.get("exterior_tiles",{}).has(point):
			return "#"
		return "A" if campaign.exterior_bosses.has(_key(point)) else "."
	if gate_locked(point):
		return "L"
	var key := _key(point)
	if campaign.get("damaged_index",{}).has(key):
		return "P"
	if campaign_stage >= 4 and campaign.get("release_index",{}).has(key):
		return "C"
	var site: Dictionary = campaign.get("site_index",{}).get(key,{})
	if not site.is_empty() and int(site.get("min_stage",0)) > campaign_stage:
		return "."
	return data.map[point.y][point.x]

## 座標の所属ブロックを返す。従来の試験シナリオは1を返す。
func sector_number(point: Vector2i) -> int:
	return int(data.campaign.exterior_tiles.get(point,Campaign.block_number(point))) if data.has("campaign") else 1

## 到達済みの最も先のブロック番号を返す。開始地点は1とする。
func furthest_block_reached() -> int:
	return _furthest_block

## 進行で開くゲートが、現在の段階では閉じているかを返す。
func gate_locked(point: Vector2i) -> bool:
	return (admin_gate(point) and not feature_unlocked("admin_key")) or int(data.get("campaign",{}).get("gate_index",{}).get(_key(point),0)) > campaign_stage

## 現在地で残っているボスの定義を返す。
func encounter_site(point: Vector2i) -> Dictionary:
	if not completed and feature_unlocked("admin_key"):
		var rematch: Dictionary = data.campaign.rematch_index.get(_key(point),{})
		if not rematch.is_empty():
			return {} if _cleared_rematches.has(point) else rematch
	if tile_at(point) != "A" or _cleared_sites.has(point) or completed:
		return {}
	if not data.has("campaign"):
		return {"name":Locale.text("最終AI"),"kind":"final","group":data.boss_group}
	var site: Dictionary = data.campaign.site_index.get(_key(point),data.campaign.exterior_bosses.get(_key(point),{}))
	if int(site.get("min_stage",0)) > campaign_stage:
		return {}
	return site

## 対応する必須ボスの精算を終えた機能を判定する。
func feature_unlocked(feature: String) -> bool:
	if not data.has("campaign"):
		return feature == "fusion"
	return campaign_stage >= int({"travel":1,"fusion":2,"restore":3,"admin_key":4}.get(feature,99))

## 管理者キーで開く本編外への入口かを返す。
func admin_gate(point: Vector2i) -> bool:
	return data.has("campaign") and data.campaign.exterior_gates.has(point)

## 解放済みの内部入口または外部区画の転送先を返す。接続がなければ null。
func admin_link(point: Vector2i) -> Variant:
	if not feature_unlocked("admin_key"):
		return null
	return data.campaign.admin_transfers.get(point)

## 現在地から指定ノードへ転送できない理由を返す。
func travel_issue(point: Vector2i) -> String:
	if not feature_unlocked("travel"):
		return Locale.text("第1ブロックの必須ボス撃破で解放")
	if not _can_explore() or point == position or not connected_facilities.has(position) or not connected_facilities.has(point):
		return Locale.text("別の接続済みノードを選ぶ")
	return ""

## 帰還と異なり補給・周期進行なしで、接続済みノード間を転送する。
func fast_travel(point: Vector2i) -> bool:
	var issue := travel_issue(point)
	if not issue.is_empty():
		return _reject(issue)
	position = point
	_reveal()
	_log(Locale.text("%s に転送") % base_name(point))
	return true

## 未回収の破損アーカイブの定義を返す。
func damaged_archive(point: Vector2i) -> Dictionary:
	if emptied_chests.has(point):
		return {}
	return data.get("campaign",{}).get("damaged_index",{}).get(_key(point),{})

## 現地でアーカイブを復元できない理由を返す。
func restore_issue() -> String:
	if not feature_unlocked("restore"):
		return "0x??  ▒▒�▒  #?/#"
	var archive := damaged_archive(position)
	if not _can_explore() or archive.is_empty():
		return Locale.text("未回収の破損アーカイブで復元する")
	if maintenance < energy_cost(int(archive.energy)):
		return Locale.text("エネルギーが%d不足") % (int(archive.energy)-maintenance)
	return ""

## エネルギーを使い、破損アーカイブの報酬を周期に一度だけ取得候補にする。
func restore_archive() -> bool:
	var issue := restore_issue()
	if not issue.is_empty():
		return _reject(issue)
	var archive := damaged_archive(position)
	maintenance -= energy_cost(int(archive.energy))
	underway = true
	_open_archive(archive.items)
	_log(Locale.text("破損アーカイブを復元"))
	return true

## 現在の専用AIへ以前に挑戦したかを返す。通常と強化個体の履歴は分ける。
func has_ai_attempt(point: Vector2i, site: Dictionary) -> bool:
	return data.has("campaign") and not site.is_empty() and _ai_attempts(site).has(point)

func _ai_attempts(site: Dictionary) -> Dictionary:
	return _attempted_ai_rematches if site.get("kind") == "rematch" else _attempted_ai_sites

## Lv20に到達した加入ユニットの技を返す。
func level_passive(character: String) -> Dictionary:
	if not recruited.has(character) or int(_levels.get(character,0)) < PASSIVE_LEVEL:
		return {}
	return data.get("campaign",{}).get("level_passives",{}).get(character,{})

func _unit_passive_ids(character: String) -> Array:
	var ids := []
	for passive: Dictionary in [level_passive(character),capstone(character)]:
		if not passive.is_empty():
			ids.append(passive.id)
	return ids

## 解放済みの最終パッシブを返す。未解放なら空の辞書。
func capstone(character: String) -> Dictionary:
	if not unlocked_capstones.has(character):
		return {}
	return data.campaign.capstones[character]

## 探索へ戻った時点で、そのブロックの未読の導入を一度だけ返す。
func take_block_intro() -> Dictionary:
	if not data.has("campaign") or not _can_explore():
		return {}
	var index := sector_number(position)
	if index < 1 or _read_block_intros.has(index):
		return {}
	var block: Dictionary = data.campaign.blocks[index-1]
	_read_block_intros[index] = true
	return {"title":block.name,"detail":block.intro}

## ストーリー通知を閉じ、探索ログで保留した移動の処理があれば再開する。
func dismiss_story() -> bool:
	if story_notice.is_empty():
		return false
	var resume_walk := bool(story_notice.get("resume_walk",false))
	var revisit := bool(story_notice.get("revisit",false))
	story_notice.clear()
	if resume_walk:
		_roll_encounter(revisit)
		_finish_exploration_event()
	return true

## AI撃破後の発信元で、維持と破壊を選べるか返す。
func can_decide_inheritance() -> bool:
	return data.has("campaign") and campaign_stage == 4 and _can_explore() and encounter_site(position).get("kind") == "final"

## 発信元の継承システムを残し、戦わずに走破する。
func preserve_system() -> bool:
	if not can_decide_inheritance():
		return _reject(Locale.text("信号の発信元で選択する"))
	_finish_inheritance("preserved")
	return true

func _finish_inheritance(outcome: String) -> void:
	ending = outcome
	campaign_stage = 5
	completed = true
	if outcome == "preserved":
		story_notice = {"title":Locale.text("走破完了：継承"),"detail":data.campaign.narrative.preserved}
	else:
		story_notice = {"title":Locale.text("走破完了：新しい文明"),"detail":data.campaign.narrative.destroyed}
	_log(String(story_notice.title))

func _commit_campaign_site() -> void:
	if _pending_site.is_empty():
		return
	var site := _pending_site
	_pending_site = {}
	var stage := int(site.stage)
	if stage == 0:
		if site.get("kind") == "capstone":
			_unlock_capstone(String(site.unit))
		if bool(site.get("first_ai_defeat",false)):
			_show_ai_defeat(String(site.name),String(site.get("epilogue_key",site.name)))
		return
	campaign_stage = maxi(campaign_stage,stage)
	if stage < 4:
		var next: String = data.campaign.blocks[stage].name
		var gate_detail := Locale.text("%sへの通路が開いた") % Locale.text(next)
		var feature: String = [Locale.text("ファストトラベルを解放"),Locale.text("モジュール合成を解放"),Locale.text("アーカイブ復元を解放")][stage-1]
		story_notice = {"title":Locale.text("ブロック間ゲート開通"),"detail":gate_detail+"\n"+feature,
			"gate_detail":gate_detail,"unlock":feature}
		if stage == 1:
			story_notice.unlock_analysis = Locale.text("GLITCHがプロトコル解析")
			story_notice.unlock = Locale.text("ノード間の転送を解放")
	elif stage == 4:
		story_notice = {"title":Locale.text("リミッター解除"),"detail":Locale.text("文明維持AIは停止し、管理者キーを取得した\n第1〜3ブロックの外縁にある管理者ゲートが開通\n配下の制限が外れ、旧ブロックに強化個体と新たなアーカイブが出現\n各ブロックの管理AIと高出力警備AIが再起動\nだが、廃墟の奥からの信号はまだ続いている")}
	else:
		_finish_inheritance("destroyed")
		return
	story_notice["question"] = data.campaign.blocks[stage-1].question
	_log(String(story_notice.title))

## 実績と報酬が確定したAIの初回撃破だけ、物語形式の通知を出す。
func _show_ai_defeat(ai_name: String, epilogue_key := "") -> void:
	var key := ai_name if epilogue_key.is_empty() else epilogue_key
	var detail := String(data.get("campaign",{}).get("ai_defeat_epilogues",{}).get(key,""))
	if detail.is_empty():
		return
	# 外縁戦では既存のパッシブ解放内容も同じ通知に残す。
	var receipt := story_notice
	story_notice = {"ai_defeat":true,"title":Locale.text("%s 停止") % Locale.text(ai_name),"detail":Locale.text(detail),"receipt":receipt}
	_log(String(story_notice.title))

func _unlock_capstone(unit: String) -> void:
	if unlocked_capstones.has(unit):
		return
	unlocked_capstones[unit] = true
	var passive := capstone(unit)
	story_notice = {"title":Locale.text("最終パッシブ解放"),"detail":"%s　%s" % [data.characters[unit].name,passive.name]}
	_log(String(story_notice.title))

## 未撃破の警備機の定義を返す。該当するマスでなければ空の辞書を返す。
func guard_post(point: Vector2i) -> Dictionary:
	if tile_at(point) != "G" or _defeated_guard_posts.has(point) or feature_unlocked("admin_key"):
		return {}
	return data.get("guard_posts",{}).get(_key(point),{})

## ノードの名称を返す。
func base_name(point: Vector2i) -> String:
	var site: Dictionary = data.facilities.get(_key(point), {})
	return Locale.text(site.get("name","未確保"))

## 現在地の地域データを返す。point は地図上の座標。
func region_at(point: Vector2i) -> Dictionary:
	if data.has("campaign"):
		var sector := maxi(1,sector_number(point))
		var legacy: Vector2i = data.campaign.legacy_extent
		if campaign_stage >= 4 or sector > 1 or point.x >= legacy.x or point.y >= legacy.y:
			return data.campaign.blocks[sector-1].released if campaign_stage >= 4 else data.campaign.blocks[sector-1].normal
	var region: Dictionary = data.regions[0]
	for candidate in data.regions:
		if point.x < candidate.min_x:
			break
		region = candidate
	return region

func _capacity_commitments() -> Dictionary:
	return Capacity.distribute(data,active,inventory,connection_capacity())

func capacity_breakdown(budget := {}) -> Dictionary:
	var costs := _shared_commitments()
	var plan := _budgets if budget.is_empty() else budget
	costs.maintenance = int(plan.maintenance)
	return costs

func _shared_commitments() -> Dictionary:
	var costs := _capacity_commitments()
	costs.storage = Capacity.storage_needed(data,reserve_count())
	return costs

func storage_usage(budget := {}) -> Dictionary:
	var plan := _budgets if budget.is_empty() else budget
	var equipped := Capacity.category_total(_capacity_commitments(),"modules")
	var count := reserve_count()
	var stock := Capacity.storage_needed(data,count)
	return {"modules":Capacity.module_share(int(plan.storage),equipped,stock),"stock":stock,
		"count":count,"limit":Capacity.storage_limit(data,maxi(0,int(plan.storage)-equipped))}

func resource_tree(budget := {}) -> Dictionary:
	var plan := _budgets if budget.is_empty() else budget
	return Capacity.tree(plan,[projected_maintenance(plan),maintenance_limit(plan)],
		storage_usage(plan),module_usage(),connection_capacity())

## 採用済みモジュールの費用を、現行設定と常時有効な効果に分類する。
func module_usage() -> Dictionary:
	var usage := {"slots":0,"triggers":0,"unassigned":0}
	for unit in active:
		var definition: Dictionary = data.characters[unit]
		usage.unassigned += int(definition.cost) + int(definition.skill_cost)
	for instance in inventory:
		var owner: String = instance.owner
		if owner.is_empty():
			continue
		var item: Dictionary = data.items[instance.key]
		var kind := _module_use(instance,item,owner)
		usage[kind] += int(item.cost)
	return usage

func _module_use(instance: Dictionary, item: Dictionary, owner: String) -> String:
	if item.kind in ["slots","triggers"]:
		return item.kind
	var action := ""
	if item.kind == "gear" and item.stat == "power":
		action = Combat.GEAR_PREFIX + str(instance.id)
	elif item.kind == "skill":
		action = Combat.SUPPORT_PREFIX + str(instance.id) if item.has("support") else "skill:" + str(item.value)
	if action.is_empty():
		return "unassigned"
	if protocols.get(owner,[]).any(func(line): return line.action == action):
		return "slots"
	if triggers.get(owner,[]).any(func(rule): return rule.action == action):
		return "triggers"
	return "unassigned"

## 採用品、ノードと予備品を保持できる最小の予算。
func budget_minimum() -> Dictionary:
	return Capacity.minimum_budget(_shared_commitments())

## 初期値、加入、レベルアップ、探索ログから得た共有容量を返す。
func total_capacity() -> int:
	var gained_levels := 0
	for unit in _levels:
		gained_levels += int(_levels[unit]) - 1
	var total := int(data.capacity) + gained_levels*int(data.progression.capacity_per_level)
	for unit in recruited:
		if unit != "sift":
			total += _recruit_bonus(unit)
	return total + _read_field_logs.size()*int(data.get("campaign",{}).get("field_log_capacity",0))

## 総容量の配分済みの合計を返す。
func used_capacity() -> int:
	return Capacity.total(capacity_breakdown())

## 現在選択中のクラスタ枠を0始まりで返す。
func cluster_index() -> int:
	return _cluster_index

## index の枠が初期化済みか返す。選択中の構成は現行状態にある。
func cluster_saved(index: int) -> bool:
	return index == _cluster_index or _cluster_slots.has(index)

## 精算中などを除き、探索中は現在地に関係なく切り替えられる。
func can_switch_cluster() -> bool:
	return _can_explore() and compute_pending == 0

## 現行の在庫では予備品でも、別の保存構成がその個体を採用しているか返す。
func cluster_uses_module(id: int) -> bool:
	for slot: Dictionary in _cluster_slots.values():
		if slot.owners.has(id):
			return true
	return false

func _cluster_snapshot() -> Dictionary:
	var owners := {}
	for instance in inventory:
		if not instance.owner.is_empty():
			owners[instance.id] = instance.owner
	return {
		"budget":capacity_budget(), "active":active.duplicate(), "layout":ally_formation(),
		"owners":owners, "protocols":protocols.duplicate(true), "triggers":triggers.duplicate(true)
	}

## index の構成を適用する。空欄は現行構成で開始し、適用不可なら構成を変えない。
func switch_cluster(index: int) -> bool:
	if not can_switch_cluster() or index < 0 or index >= CLUSTER_LIMIT:
		return _reject(Locale.text("ここではクラスタを切り替えられない"))
	if index == _cluster_index:
		return true
	var before := _cluster_snapshot()
	if not _cluster_slots.has(index):
		_cluster_slots[_cluster_index] = before
		_cluster_index = index
		notice = ""
		return true
	var next: Dictionary = _cluster_slots[index]
	var budget := Capacity.fill_budget(next.budget,total_capacity())
	var next_inventory := inventory.duplicate(true)
	var reserves := 0
	for instance in next_inventory:
		instance.owner = next.owners.get(instance.id,"")
		if instance.owner.is_empty():
			reserves += 1
	var commitments := Capacity.distribute(data,next.active,next_inventory,connection_capacity())
	commitments.storage = Capacity.storage_needed(data,reserves)
	var issue := Capacity.budget_issue(total_capacity(),budget,commitments)
	if not issue.is_empty():
		return _reject(issue)
	var former_limit := maintenance_limit()
	var former_remaining := maintenance
	_budgets = budget
	active = next.active.duplicate()
	_ally_layout = next.layout.duplicate()
	inventory = next_inventory
	protocols = next.protocols.duplicate(true)
	triggers = next.triggers.duplicate(true)
	for unit: String in recruited:
		if not protocols.has(unit):
			protocols[unit] = [{"target":"self","action":"guard"}]
		if not triggers.has(unit):
			triggers[unit] = []
		hp[unit] = mini(int(hp[unit]),int(stats(unit).hp))
	maintenance = mini(maintenance,maintenance_limit())
	# 小さい枠を経由して再配分しても、切り替え前の消費を取り戻せないようにする。
	_maintenance_refill_locked = _maintenance_refill_locked or former_remaining < former_limit or maintenance < former_remaining
	_cluster_slots[_cluster_index] = before
	_cluster_slots.erase(index)
	_cluster_index = index
	notice = ""
	return true

## 編集用に現在の予算を返す。変更は適用までセッションに反映しない。
func capacity_budget() -> Dictionary:
	return _budgets.duplicate()

## 予算を適用できない理由を返す。可能なら空文字。
func capacity_plan_issue(budget: Dictionary) -> String:
	if not can_edit("allocation"):
		return Locale.text("容量配分は接続済みのノードで編集する")
	return Capacity.budget_issue(total_capacity(),budget,_shared_commitments())

## ノードで予算を変更する。拒否時は予算と現在の残量を維持する。
func apply_capacity_plan(budget: Dictionary) -> bool:
	var issue := capacity_plan_issue(budget)
	if not issue.is_empty():
		return _reject(issue)
	var maximum := maintenance_limit(budget)
	var remaining := projected_maintenance(budget)
	# 縮小で消費が隠れても、次の拡張で補充できる状態には戻さない。
	_maintenance_refill_locked = _maintenance_refill_locked or (maintenance < maintenance_limit() and maximum <= maintenance)
	_budgets = budget.duplicate()
	maintenance = remaining
	_log(Locale.text("容量配分を適用。"))
	return true

## 個体採用がカテゴリ予算に収まらない理由を返す。
func part_budget_issue(key: String) -> String:
	var item: Dictionary = data.items[key]
	var commitments := _capacity_commitments()
	commitments.storage = Capacity.storage_needed(data,reserve_count()-1)
	return Capacity.category_issue(_budgets,commitments,"storage",int(item.cost))

## 配分案を適用した場合のエネルギー残量を返す。現在の残量と予算は変更しない。
func projected_maintenance(budget: Dictionary) -> int:
	var maximum := maintenance_limit(budget)
	if maintenance == maintenance_limit() and not _maintenance_refill_locked:
		return maximum
	return mini(maintenance,maximum)

## 基礎値とエネルギー配分から最大エネルギーを返す。
func maintenance_limit(budget := {}) -> int:
	var plan := _budgets if budget.is_empty() else budget
	return int(data.base_maintenance) + int(plan.maintenance) * int(data.maintenance_per_capacity)

## 現在の取込期間で固定している演算資源の目標を返す。
func compute_goal() -> int:
	return int(_compute_window.goal)

## 基準の1件を超える平均接続数から次の目標を求める。
static func compute_target(rules: Dictionary, mean_extra: float) -> int:
	return mini(int(rules.max_amount),int(rules.initial_goal) + roundi(mean_extra*int(rules.facility_increment)))

## 次の定期取込までに必要な帰還回数を返す。
func compute_cycles_left() -> int:
	var interval: int = int(data.compute.intake_cycles)
	return interval - cycles % interval

## 現在の報酬から上限に収まる演算資源の取得量を返す。
func compute_claimable() -> int:
	return mini(compute_pending,maxi(0,int(data.compute.max_amount)-compute_held))

## 予備品の個体数を返す。
func reserve_count() -> int:
	return inventory.filter(func(item): return item.owner.is_empty()).size()

## 最大ストレージを返す。
func reserve_limit() -> int:
	return int(storage_usage().limit)

## 現在の空き枠を返す。
func reserve_free() -> int:
	return reserve_limit() - reserve_count()

## required 個の追加が収まらない場合の理由を返す。収まる場合は空文字。
func reserve_issue(required: int) -> String:
	return Locale.text("ストレージが不足（空き %d 枠 / 必要 %d 枠）") % [reserve_free(),required] if required > reserve_free() else ""

func _storage_release_issue(added: int, released: int) -> String:
	var remaining_modules := Capacity.category_total(_capacity_commitments(),"modules")-released
	var limit := Capacity.storage_limit(data,maxi(0,int(_budgets.storage)-remaining_modules))
	var free := limit-reserve_count()
	return Locale.text("ストレージが不足（空き %d 枠 / 必要 %d 枠）") % [free,added] if added > free else ""

## id で指定した予備品1個を破棄する。採用品は対象外。
func discard_reserve(id: int) -> bool:
	return discard_reserves([id])

## ids の予備品を一括で破棄する。空、存在しない個体、採用品、Clusterで使う個体は変更せず拒否する。
func discard_reserves(ids: Array[int]) -> bool:
	if combat != null or completed or not return_alert.is_empty() or not recruitment_notice.is_empty():
		return _reject(Locale.text("現在は予備品を整理できない"))
	var selected := {}
	for id in ids:
		if cluster_uses_module(id):
			return _reject(Locale.text("別のClusterで使用中"))
		selected[id] = true
	var targets: Array[int] = []
	for index in inventory.size():
		var item: Dictionary = inventory[index]
		if selected.has(item.id) and item.owner.is_empty():
			targets.append(index)
	if targets.is_empty() or targets.size() != selected.size():
		return _reject(Locale.text("指定した予備品が見つからない"))
	targets.reverse()
	for index in targets:
		_log(Locale.text("%s を破棄。") % module_name(inventory[index]))
		inventory.remove_at(index)
	return true

## ノードの接続容量を返す。ノードがないマスは0。
func facility_cost(point: Vector2i) -> int:
	return int(data.facilities.get(_key(point),{}).get("connection_cost",0))

## 接続済みのノードが占める総容量を返す。
func connection_capacity() -> int:
	var used := 0
	for point: Vector2i in connected_facilities:
		used += facility_cost(point)
	return used

## 接続できない理由を返す。操作可能なら空文字。
func connection_issue(point: Vector2i) -> String:
	if not _can_explore() or position != point or not owned_facilities.has(point):
		return Locale.text("確保済みノードの現地で接続する")
	if connected_facilities.has(point):
		return Locale.text("すでに接続済み")
	var free := int(_budgets.facility) - connection_capacity()
	var cost := facility_cost(point)
	if cost > free:
		return Locale.text("%s予算の容量が %d 不足（必要 %d / 空き %d）") % [Locale.text(Capacity.LABELS.facility),cost-free,cost,free]
	return ""

## 接続済みのノードを解除できない理由を返す。操作可能なら空文字。
func disconnection_issue(point: Vector2i) -> String:
	if not _can_explore() or not owned_facilities.has(position):
		return Locale.text("確保済みのノード上で解除する")
	if not connected_facilities.has(point):
		return Locale.text("接続済みのノードを選ぶ")
	if connected_facilities.size() <= 1:
		return Locale.text("最後の接続は解除できない")
	if point == registered_base:
		return Locale.text("帰還先に登録中のため、接続解除の前に帰還先を変更する")
	if point == position:
		return Locale.text("現在地のノードは解除できない")
	return ""

## 現地の確保済みノードに容量を割いて接続する。
func connect_facility(point: Vector2i) -> bool:
	var issue := connection_issue(point)
	if not issue.is_empty():
		return _reject(issue)
	connected_facilities[point] = true
	_record_compute_peak()
	_log(Locale.text("%s に接続。容量 +%d。") % [base_name(point),facility_cost(point)])
	return true

## 確保済みのノードで他のノードの接続を解除し、共有容量を返す。
func disconnect_facility(point: Vector2i) -> bool:
	var issue := disconnection_issue(point)
	if not issue.is_empty():
		return _reject(issue)
	connected_facilities.erase(point)
	_log(Locale.text("%s の接続を解除。空き容量 +%d。") % [base_name(point),facility_cost(point)])
	return true

## point にある未確保ノードの定義を返す。対象ノードがなければ空の辞書を返す。
func facility_offer(point: Vector2i) -> Dictionary:
	if tile_at(point) != "F" or owned_facilities.has(point):
		return {}
	return data.facilities[_key(point)]

## 開発者モードの免除を反映したエネルギー消費を返す。
func energy_cost(amount: int) -> int:
	return 0 if developer.free_energy else amount

## 現在地から1歩進む場合の実際のエネルギー費を返す。
func move_cost() -> int:
	return move_cost_at(position)

## point から1歩進むときの費用を、区間の移動費と消費免除を含めて返す。
func move_cost_at(point: Vector2i) -> int:
	var passage: Dictionary = data.get("campaign",{}).get("freight_passage",{})
	var freight := Campaign.freight_step_cost(passage,point)
	return energy_cost(freight if freight > 0 else int(region_at(point).get("move_cost",data.move_cost)))

## 長距離搬送路の出発ノードにいる場合のみ、片道移動の目安を返す。
func freight_passage_cost() -> int:
	var passage: Dictionary = data.get("campaign",{}).get("freight_passage",{})
	if passage.get("origin",Vector2i(-1,-1)) != position:
		return -1
	return energy_cost(int(passage.released_cost if campaign_stage >= 4 else passage.normal_cost))

## ユニットの実効能力、プロトコルとトリガーの枠数、使用できるギア攻撃とスキルを返す。
func stats(character: String) -> Dictionary:
	var definition: Dictionary = data.characters[character]
	var level := int(_levels.get(character,1))
	var values := {"name":definition.name,"level":level,"xp":int(_experience.get(character,0)),
		"xp_next":_xp_needed(level),"gear_attacks":{},"weapon_profiles":{},"support_actions":{},"skill_power_bonus":{},"armor_attribute":"","resistances":[],
		"accuracy":0,"attack_hit_penalty":0,"slots":int(data.base_slots),"triggers":int(data.base_trigger_slots),"skills":[]}
	for stat in Combat.UNIT_STAT_KEYS:
		values[stat] = Combat.grown_unit_stat(definition,stat,level)
	if not definition.skill.is_empty():
		values.skills.append(definition.skill)
	var best_armor := -1
	var best_armor_id := 2147483647
	for instance in inventory:
		if instance.owner != character:
			continue
		var item := module_values(instance)
		if item.kind != "skill":
			values.attack_hit_penalty += int(item.get("attack_hit_penalty",0))
		match item.kind:
			"gear":
				if item.stat == "power":
					var action := Combat.GEAR_PREFIX + str(instance.id)
					values.gear_attacks[action] = int(item.value)
					var profile: Dictionary = item.get("weapon",{}).duplicate()
					profile.status = item.get("effect","")
					profile.status_bonus = int(item.get("effect_bonus",0))
					profile.rate = weapon_rate(item)
					values.weapon_profiles[action] = profile
				else:
					var amount := int(item.value)
					values[item.stat] += amount
					if item.stat == "armor":
						if item.has("armor_attribute") and (amount > best_armor or (amount == best_armor and int(instance.id) < best_armor_id)):
							best_armor = amount
							best_armor_id = int(instance.id)
							values.armor_attribute = item.armor_attribute
						var resistance: String = item.get("resistance","")
						if not resistance.is_empty() and resistance not in values.resistances:
							values.resistances.append(resistance)
			"skill":
				if item.has("support"):
					var action := Combat.SUPPORT_PREFIX + str(instance.id)
					var profile: Dictionary = item.support.duplicate()
					profile.amount = item.amount
					if item.has("attack_hit_penalty"):
						profile.attack_hit_penalty = item.attack_hit_penalty
					values.support_actions[action] = profile
					continue
				if not values.skills.has(item.value):
					values.skills.append(item.value)
				var boost := int(item.get("skill_power_bonus",0))
				values.skill_power_bonus[item.value] = maxi(boost,int(values.skill_power_bonus.get(item.value,0)))
			_:
				values[item.stat] += int(item.value)
	for stat: String in Combat.UNIT_STAT_KEYS:
		values[stat] = mini(int(values[stat]),Combat.UNIT_STAT_MAX)
	values.accuracy = mini(int(values.accuracy),Combat.WEAPON_ACCURACY_BONUS_MAX)
	values["trigger_only_skills"] = values.skills.filter(func(key): return data.skills[key].effect == "cleanse")
	return values

## ユニットの行に設定できる基礎行動、ギア攻撃と採用スキルを返す。
func available_actions(character: String) -> Array:
	return actions_from_stats(stats(character))

## 同じ能力値を参照する処理に、候補となる行動を表示順で返す。
static func actions_from_stats(values: Dictionary) -> Array:
	var actions: Array = values.gear_attacks.keys() + values.get("support_actions",{}).keys() + Combat.ACTIONS.keys()
	for skill in values.skills:
		if skill not in values.get("trigger_only_skills",[]):
			actions.append("skill:" + skill)
	return actions

## 装備や図鑑に使う武器の基礎成功率を返す。
func weapon_rate(item: Dictionary) -> int:
	return Modules.weapon_rate(data,item)

## 戦闘前の装備だけを加味した武器の命中率を表示用に返す。
static func weapon_loadout_rate(base: int, values: Dictionary) -> int:
	return clampi(base+int(values.accuracy)-int(values.attack_hit_penalty),0,100)

## 行動の表記を返す。攻撃とサポートは通し番号を除いたモジュール名を表示する。
func action_name(action: String, tactical := false) -> String:
	if action.begins_with(Combat.SUPPORT_PREFIX):
		var id := int(action.trim_prefix(Combat.SUPPORT_PREFIX))
		var item := module_instance(id)
		return Locale.text("サポート") if item.is_empty() else module_name(item)
	if action.begins_with(Combat.GEAR_PREFIX) and action != Combat.GEAR_PREFIX:
		var id := int(action.trim_prefix(Combat.GEAR_PREFIX))
		for instance in inventory:
			if instance.id == id:
				var name := module_name(instance)
				return Locale.text("攻撃：%s") % name if tactical else Locale.text("%sで攻撃") % name
		return Locale.text("攻撃：ギア") if tactical else Locale.text("ギアで攻撃")
	return Combat.action_name(action,data)

## モジュール名に合成段階だけを添えて返す。
func module_name(instance: Dictionary) -> String:
	var definition: Dictionary = data.items[instance.key]
	var name := Locale.text(definition.name)
	var count := int(instance.get("fusion_count",0))
	return name if count == 0 else "%s +%d" % [name,count]

## 調整データに個体の強化分を加えた性能を返す。
func module_values(instance: Dictionary) -> Dictionary:
	var base: Dictionary = data.items[instance.key]
	var gains: Dictionary = instance.get("fusion_gains",{})
	if gains.is_empty() and not instance.has("fusion_effect"):
		return base
	var result := base.duplicate()
	for field in gains:
		result[field] = int(result.get(field,0)) + int(gains[field])
	if instance.has("fusion_effect"):
		result["effect"] = instance.fusion_effect
	result["fusion_count"] = int(instance.fusion_count)
	return result

## 個体IDを引き、現存しない個体は空の辞書を返す。
func module_instance(id: int) -> Dictionary:
	for item in inventory:
		if item.id == id:
			return item
	return {}

## 親と別個体の同種予備品を取得順で返す。
func fusion_materials(parent: Dictionary) -> Array:
	return inventory.filter(func(item): return item.id != parent.id and item.key == parent.key and item.owner.is_empty() and not cluster_uses_module(item.id))

## 最も強化回数が少ない同種の予備品を返す。同数なら最小IDを使う。
func preferred_fusion_material(parent: Dictionary) -> Dictionary:
	if parent.is_empty():
		return {}
	var preferred := {}
	for material in fusion_materials(parent):
		var count := int(material.get("fusion_count",0))
		if preferred.is_empty() or count < int(preferred.get("fusion_count",0)) \
				or (count == int(preferred.get("fusion_count",0)) and int(material.id) < int(preferred.id)):
			preferred = material
	return preferred

## 親の次の合成費用を返す。設定がないか上限なら0を返す。
func fusion_cost(parent: Dictionary) -> int:
	if parent.get("key") == "focus_core":
		return 0
	var costs: Array = data.get("fusion",{}).get("energy_costs",[])
	var item: Dictionary = data.items.get(parent.get("key",""),{})
	if item.get("kind") == "skill" and data.skills.get(item.get("value",""),{}).get("effect") == "shield":
		return 0
	var count := int(parent.get("fusion_count",0))
	return int(costs[count]) if count < costs.size() else 0

## 合成を確定できない理由を返す。可能な場合は空文字を返す。
func fusion_issue(parent: Dictionary, material: Dictionary) -> String:
	if not feature_unlocked("fusion"):
		return Locale.text("第2ブロックの必須ボス撃破で合成を解放")
	if not _can_explore() or not connected_facilities.has(position) or compute_pending != 0:
		return Locale.text("接続済みのノードで合成する")
	if parent.is_empty() or fusion_cost(parent) == 0:
		return Locale.text("合成できる親を選ぶ")
	if material.is_empty() or material.id == parent.id or material.key != parent.key or not material.owner.is_empty():
		return Locale.text("同種の予備品を素材に選ぶ")
	if cluster_uses_module(material.id):
		return Locale.text("別のClusterで使用中")
	if maintenance < energy_cost(fusion_cost(parent)):
		return Locale.text("エネルギーが%d不足") % (fusion_cost(parent)-maintenance)
	return ""

## 最終合成で効果を付与する武器なら、候補を返す。
func fusion_effect_options(parent: Dictionary) -> Array:
	if parent.is_empty() or int(parent.get("fusion_count",0))+1 != data.get("fusion",{}).get("energy_costs",[]).size():
		return []
	var item := module_values(parent)
	if not item.has("weapon") or not String(item.get("effect","")).is_empty():
		return []
	return data.get("weapon_families",{}).get(item.catalog_family,{}).get("fusion_effects",[])

## 調整済みの同種2個体を合成し、消費と親の強化を同時に確定する。
func fuse_module(parent_id: int, material_id: int) -> bool:
	var parent := module_instance(parent_id)
	var material := module_instance(material_id)
	var issue := fusion_issue(parent,material)
	if not issue.is_empty():
		return _reject(issue)
	var item := module_values(parent)
	var fields: Array[String] = ["value"]
	var amount := int(data.fusion.power_step)
	if item.kind == "skill":
		fields[0] = "amount" if item.has("support") else "skill_power_bonus"
		if item.has("support") and int(item.amount) < 0:
			amount = -amount
	elif item.stat == "power" and item.get("effect","") in ["burn","virus","shock"]:
		fields.append("effect_bonus")
	var effects := fusion_effect_options(parent)
	var gains: Dictionary = parent.get("fusion_gains",{})
	maintenance -= energy_cost(fusion_cost(parent))
	underway = true
	inventory.erase(material)
	if effects.is_empty():
		var field := fields[_fusion_rng.randi_range(0,fields.size()-1)]
		gains[field] = int(gains.get(field,0)) + amount
	else:
		parent["fusion_effect"] = effects[_fusion_rng.randi_range(0,effects.size()-1)]
	parent["fusion_gains"] = gains
	parent["fusion_count"] = int(parent.get("fusion_count",0)) + 1
	_log(Locale.text("%s に合成") % module_name(parent))
	return true

## 現在の場所と状態でカテゴリを編集できるか返す。
func can_edit(kind: String) -> bool:
	return (combat == null and summary.is_empty() and loot.is_empty() and not completed
		and return_alert.is_empty() and recruitment_notice.is_empty() and story_notice.is_empty() and (kind in ["skill","line","trigger","party_add","formation"] or connected_facilities.has(position)))

## モジュール定義 key から個体を作成して返す。owner が空なら予備品となる。
func grant(key: String, owner := "") -> int:
	if owner.is_empty() and reserve_free() < 1:
		_reject(reserve_issue(1))
		return -1
	_id += 1
	inventory.append({"id":_id,"key":key,"owner":owner})
	_collected_modules[key] = true
	return _id

## ストレージ予算内で予備の個体を採用する。不可時は理由を通知する。
func equip(id: int, owner: String) -> bool:
	for instance in inventory:
		if instance.id != id:
			continue
		var item: Dictionary = data.items[instance.key]
		if not can_edit(item.kind):
			return _reject(Locale.text("このモジュールは接続済みのノードで編集する") if combat == null else Locale.text("戦闘中は変更できない"))
		if not instance.owner.is_empty():
			return _reject(Locale.text("使用中の個体は取り外してから採用する"))
		if not active.has(owner):
			return _reject(Locale.text("編成中のキャラを選ぶ"))
		var issue := part_budget_issue(instance.key)
		if not issue.is_empty():
			return _reject(issue)
		instance.owner = owner
		_log(Locale.text("%s を採用。") % module_name(instance))
		return true
	return _reject(Locale.text("個体が見つからない"))

## 採用中の個体を外して予備に戻す。
func unequip(id: int) -> bool:
	for instance in inventory:
		if instance.id != id or instance.owner.is_empty():
			continue
		var item: Dictionary = data.items[instance.key]
		if not can_edit(item.kind):
			return _reject(Locale.text("このモジュールは現在取り外せない"))
		var issue := _storage_release_issue(1,int(item.cost))
		if not issue.is_empty():
			return _reject(issue)
		var owner: String = instance.owner
		instance.owner = ""
		_normalize(owner)
		_log(Locale.text("%s を予備へ戻した。") % module_name(instance))
		return true
	return _reject(Locale.text("採用品が見つからない"))

## 加入済みのユニットを編成に追加できない理由を返す。可能なら空文字。
func party_add_issue(character: String) -> String:
	if not can_edit("party_add") or not recruited.has(character) or active.has(character):
		return Locale.text("ここでは編成を変更できない")
	if active.size() >= int(data.max_party):
		return Locale.text("クラスタは最大%dユニット") % int(data.max_party)
	var amounts := Capacity.distribute(data,active + [character],inventory,connection_capacity())
	amounts.storage = Capacity.storage_needed(data,reserve_count())
	return Capacity.budget_issue(total_capacity(),_budgets,amounts)

## 仲間を出撃または待機に切り替える。待機にすると所持モジュールは予備に戻る。
func set_active(character: String, enabled: bool) -> bool:
	var prior_layout := ally_formation()
	if enabled:
		var issue := party_add_issue(character)
		if not issue.is_empty():
			return _reject(issue)
		active.append(character)
	else:
		if not can_edit("party") or not active.has(character):
			return _reject(Locale.text("ここでは編成を変更できない"))
		if active.size() == 1:
			return _reject(Locale.text("稼働するユニットが最低1体必要"))
		var equipment := inventory.filter(func(item): return item.owner == character)
		var definition: Dictionary = data.characters[character]
		var freed := int(definition.cost)+int(definition.skill_cost)
		for instance in equipment:
			freed += int(data.items[instance.key].cost)
		var issue := _storage_release_issue(equipment.size(),freed)
		if not issue.is_empty():
			return _reject(issue)
		active.erase(character)
		for instance in inventory:
			if instance.owner == character:
				instance.owner = ""
		_ally_layout = Formation.ally_layout(active,prior_layout)
	_normalize(character)
	_log(Locale.text("%s を%s。") % [data.characters[character].name, Locale.text("クラスタに追加") if enabled else Locale.text("待機に変更")])
	return true

## 現在出撃するユニットの表示用位置を、ユニットキーと枠の左上の組で返す。
func ally_formation() -> Dictionary:
	return Formation.ally_layout(active,_ally_layout)

## 盤面内に収まる全出撃ユニットの位置を確定する。不正な配置や戦闘中の変更は受け付けない。
func apply_ally_formation(layout: Dictionary) -> bool:
	if not can_edit("formation") or not Formation.valid_ally_layout(active,layout):
		return false
	_ally_layout = layout.duplicate()
	return true

## 末尾追加または既存行更新を行う。index は0始まり。
func set_line(character: String, index: int, target: String, action: String) -> bool:
	if not can_edit("line") or not recruited.has(character):
		return _reject(Locale.text("ここではプロトコルを変更できない"))
	var lines: Array = protocols[character]
	if index < 0 or index > lines.size():
		return _reject(Locale.text("プロトコルの行数上限に達した"))
	var values := stats(character)
	if index >= values.slots:
		return _reject(Locale.text("プロトコルの行数上限に達した"))
	var unchanged_action: bool = index < lines.size() and lines[index].action == action
	var target_key := Targets.key_for(target)
	if not protocol_target_visible(target_key) or (not unchanged_action and not actions_from_stats(values).has(action)) \
			or (not developer.show_collections and not _target_action_valid(target,action,values)):
		return _reject(Locale.text("対象または行動を設定できない"))
	var line := {"target":target,"action":action}
	if index == lines.size():
		lines.append(line)
	else:
		lines[index] = line
	notice = ""
	return true

## 取得済みか、全件表示で有効な対象条件を判定する。
func protocol_target_visible(target: String) -> bool:
	var key := Targets.key_for(target)
	return Targets.definitions().has(key) and (developer.show_collections or _collected_protocols.has(key))

## 取得と採用状態を考慮し、対象を使える行動を選ぶ。
func protocol_action_for(character: String, target: String, preferred: String) -> String:
	var key := Targets.key_for(target)
	if not protocol_target_visible(key):
		return ""
	if not Targets.SPECIAL.has(key) and key != "weapon_weak":
		return preferred
	var values := stats(character)
	if _target_action_valid(target,preferred,values):
		return preferred
	for action: String in actions_from_stats(values):
		if _target_action_valid(target,action,values):
			return action
	return preferred if developer.show_collections else ""

func _target_action_valid(target: String, action: String, values: Dictionary) -> bool:
	var key := Targets.key_for(target)
	var special: String = Targets.SPECIAL.get(key,"")
	if action.begins_with("skill:") and data.skills.get(action.trim_prefix("skill:"),{}).get("effect") == "cleanse":
		return false
	if special == "revive":
		var skill := action.trim_prefix("skill:")
		return action.begins_with("skill:") and skill in values.skills and data.skills[skill].effect == "revive"
	if action.begins_with("skill:") and action.trim_prefix("skill:") in values.skills and data.skills[action.trim_prefix("skill:")].effect == "revive":
		return false
	if not special.is_empty():
		return values.weapon_profiles.get(action,{}).get("pattern","") == special
	if key == "weapon_weak":
		if values.weapon_profiles.has(action):
			return Modules.ATTRIBUTES.has(values.weapon_profiles[action].get("attribute",""))
		var skill := action.trim_prefix("skill:")
		return action.begins_with("skill:") and skill in values.skills and data.skills[skill].effect == "attack" and Modules.ATTRIBUTES.has(data.skills[skill].get("attribute",""))
	return true

func _unlock_protocol_on_victory() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed,"protocol_basic",_protocol_wins])
	if rng.randi_range(1,100) > int(data.protocol_basic_drop_percent):
		return ""
	for key: String in Targets.reward_order():
		if not _collected_protocols.has(key):
			_collected_protocols[key] = true
			return Combat.target_name(key,data)
	return ""

func _roll_knockout_protocols(knockouts: Dictionary) -> Array[String]:
	var unlocked: Array[String] = []
	for key: String in Targets.SPECIAL:
		if knockouts.has(key) and not _collected_protocols.has(key) and _protocol_event_rng.randi_range(1,100) <= int(data.protocol_special_drop_percent):
			_collected_protocols[key] = true
			unlocked.append(key)
	return unlocked

func _roll_protocol_analysis() -> String:
	var pending: Array[String] = []
	for key: String in Targets.definitions():
		var family := Targets.analysis_family(key)
		if not family.is_empty() and not _collected_protocols.has(key) and _collected_protocols.has(Targets.analysis_first(family)):
			pending.append(key)
	if pending.is_empty():
		return ""
	# 探索、戦闘、通常ドロップの乱数を消費せず、セーブから同じ結果を再現する。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed,"protocol_analysis",_protocol_wins])
	if rng.randi_range(1,100) > int(data.protocol_analysis_drop_percent):
		return ""
	var key := pending[rng.randi_range(0,pending.size()-1)]
	_collected_protocols[key] = true
	return Combat.target_name(key,data)

func _analyze_protocol_observations(observed: Dictionary) -> Array[String]:
	var analyzed: Array[String] = []
	for family: String in observed:
		var key := Targets.analysis_first(family)
		if key.is_empty() or _collected_protocols.has(key):
			continue
		# 初回解析を他の報酬や他系統の乱数消費から分離する。
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed,"protocol_observation",_protocol_battles,family])
		if rng.randi_range(1,100) <= int(data.protocol_analysis_drop_percent):
			_collected_protocols[key] = true
			analyzed.append(family)
	analyzed.sort()
	return analyzed

## 指定行を削除する。
func remove_line(character: String, index: int) -> bool:
	if not can_edit("line") or not recruited.has(character) or index < 0 or index >= protocols[character].size():
		return _reject(Locale.text("削除できる行がない"))
	protocols[character].remove_at(index)
	return true

## 指定行を相対位置 direction に移す。
func move_line(character: String, index: int, direction: int) -> bool:
	if not can_edit("line") or not recruited.has(character):
		return _reject(Locale.text("ここではプロトコルを変更できない"))
	var lines: Array = protocols[character]
	var destination := index + direction
	if index < 0 or index >= lines.size() or destination < 0 or destination >= lines.size():
		return _reject(Locale.text("行を移動できない"))
	var line: Dictionary = lines[index]
	lines.remove_at(index)
	lines.insert(destination,line)
	return true

## トリガーを末尾に追加するか、指定した設定を更新する。
func set_trigger(character: String, index: int, condition: String, action: String) -> bool:
	if not can_edit("trigger") or not active.has(character):
		return _reject(Locale.text("ここではトリガーを変更できない"))
	var rules: Array = triggers[character]
	if index < 0 or index > rules.size() or index >= stats(character).triggers:
		return _reject(Locale.text("トリガーの設定枠が足りない"))
	if action not in trigger_actions(character,condition):
		return _reject(Locale.text("この条件と行動の組は設定できない"))
	for other in rules.size():
		if other != index and Combat.trigger_family(rules[other].condition) == Combat.trigger_family(condition):
			return _reject(Locale.text("同じ条件はユニットごとに1つまで設定できる"))
	_collected_triggers[Combat.trigger_family(condition)] = true
	var rule := {"condition":condition,"action":action}
	if index == rules.size():
		rules.append(rule)
	else:
		rules[index] = rule
	notice = ""
	return true

## 採用済みのモジュールで、条件に対応する即時行動を返す。
func trigger_actions(character: String, condition: String) -> Array:
	return Combat.trigger_actions_for(data,stats(character).skills,condition)

## 指定したトリガーを外す。
func remove_trigger(character: String, index: int) -> bool:
	if not can_edit("trigger") or not active.has(character) or index < 0 or index >= triggers[character].size():
		return _reject(Locale.text("削除できるトリガーがない"))
	triggers[character].remove_at(index)
	notice = ""
	return true

## 上下左右へ1歩移動し、アーカイブ、ノードや遭遇の到着処理を行う。
func move(direction: Vector2i) -> bool:
	if not _can_explore():
		return false
	if absi(direction.x) + absi(direction.y) != 1:
		return _reject(Locale.text("上下左右に1マスずつ進める"))
	var next := position + direction
	var tile := tile_at(next)
	if tile == "#":
		return _reject(Locale.text("壁は通れない"))
	if tile == "L":
		return _reject(Locale.text("管理者キーが必要") if admin_gate(next) else Locale.text("ゲートを開くには、先に必須のAI戦を突破する"))
	if tile in ["X","D"] and not opened.has(next):
		return _reject(Locale.text("隣の障害物・扉を開通させる"))
	var cost := move_cost()
	if not _spend(cost, Locale.text("移動")):
		return false
	var revisit := false
	if data.has("campaign") and feature_unlocked("admin_key"):
		revisit = _released_walked_tiles.has(next)
		_released_walked_tiles[next] = true
	_count_signal_walk()
	_count_walk(next,cost)
	var linked: Variant = admin_link(next)
	if linked != null:
		discovered[next] = true
		return _cross_admin_link(linked)
	return _arrive(next,tile,true,revisit)

func _count_signal_walk() -> void:
	if not data.has("campaign"):
		return
	_signal_steps = (_signal_steps+1) % SIGNAL_WALK_INTERVAL
	if _signal_steps == 0:
		queue_signal_reception()

## 次に探索を操作できる状態になった時点で受信する。歩数は変えない。
func queue_signal_reception() -> void:
	_signal_pending = true

## 受信が予約されていれば、探索に戻ったときに案内を一度だけ返す。
func take_signal_route() -> Array[Vector2i]:
	if not _signal_pending or not _can_explore():
		return []
	_signal_pending = false
	return signal_route()

## 現在地から次の必須地点までの最短歩行経路を返す。
func signal_route() -> Array[Vector2i]:
	if not data.has("campaign") or completed:
		return []
	for site: Dictionary in data.campaign.sites:
		if int(site.get("stage",0)) != campaign_stage+1:
			continue
		var target := Vector2i(int(site.at[0]),int(site.at[1]))
		return _signal_shortest_path(target)
	return []

## 同じブロック内で歩いて行ける未撃破の任意AIすべてへの最短経路を返す。
func nearby_ai_signal_routes(primary_source: Vector2i) -> Array[Array]:
	if not data.has("campaign") or not _can_explore():
		return []
	var block := sector_number(position)
	var candidates := {}
	for sites: Dictionary in [data.campaign.site_index,data.campaign.rematch_index,data.campaign.exterior_bosses]:
		for key: String in sites:
			var coordinates := key.split(",")
			var point := Vector2i(int(coordinates[0]),int(coordinates[1]))
			if point == position or point == primary_source or sector_number(point) != block:
				continue
			var site := encounter_site(point)
			if site.get("kind") in ["optional","rematch","capstone"]:
				candidates[point] = true
	var routes: Array[Array] = []
	if candidates.is_empty():
		return routes
	var visit: Array[Vector2i] = [position]
	var previous := {position:position}
	var index := 0
	while index < visit.size() and not candidates.is_empty():
		var point := visit[index]
		index += 1
		if candidates.erase(point):
			var result: Array[Vector2i] = [point]
			while result.back() != position:
				result.append(previous[result.back()])
			result.reverse()
			routes.append(result)
		for direction: Vector2i in SIGNAL_DIRECTIONS:
			var next := point+direction
			if previous.has(next) or sector_number(next) != block:
				continue
			var tile := tile_at(next)
			if tile in ["#","L"] or (tile in ["X","D"] and not opened.has(next)) or admin_link(next) != null:
				continue
			previous[next] = point
			visit.append(next)
	return routes

func _signal_shortest_path(target: Vector2i) -> Array[Vector2i]:
	if position == target:
		return []
	var visit: Array[Vector2i] = [target]
	var closer := {target:target}
	var index := 0
	while index < visit.size() and not closer.has(position):
		var point := visit[index]
		index += 1
		for direction: Vector2i in SIGNAL_DIRECTIONS:
			var next := point+direction
			if closer.has(next):
				continue
			var tile := tile_at(next)
			if tile in ["#","L"] or (tile in ["X","D"] and not opened.has(next)):
				continue
			if next != position and admin_link(next) != null:
				continue
			closer[next] = point
			visit.append(next)
	if not closer.has(position):
		return []
	var result: Array[Vector2i] = [position]
	while result.back() != target:
		result.append(closer[result.back()])
	return result

func _count_walk(next: Vector2i, cost: int) -> void:
	_walked_tiles[position] = true
	var fresh := not _walked_tiles.has(next)
	_walked_tiles[next] = true
	if not fresh or cost <= 0 or not active.has("drift") or int(hp.get("drift",0)) <= 0 \
			or level_passive("drift").is_empty() or _fork_reward_cycle == cycles:
		return
	_fork_steps += 1
	if _fork_steps >= 10:
		maintenance = mini(maintenance_limit(),maintenance+2)
		_fork_reward_cycle = cycles
		_log(Locale.text("FORK　迂回経路　エネルギー +2"))

func _cross_admin_link(destination: Vector2i) -> bool:
	_arrive(destination,tile_at(destination),false)
	_finish_exploration_event()
	return true

## 全体表示または探索で、地図上に表示してよい座標かを返す。
func map_visible(point: Vector2i) -> bool:
	return developer.reveal_map or discovered.has(point)

## 開発者用の移動先として選べるマスかを返す。
func developer_destination(point: Vector2i) -> bool:
	if not developer.warp or point == position or not map_visible(point):
		return false
	if data.has("campaign") and sector_number(point) > mini(4,campaign_stage+1):
		return false
	var tile := tile_at(point)
	return tile not in ["#","L"] and (tile not in ["X","D"] or opened.has(point))

## 開発者用の任意移動。エネルギー、ランダム遭遇、周期を進めない。
func developer_warp(point: Vector2i) -> bool:
	if not _can_explore() or not developer_destination(point):
		return _reject(Locale.text("表示済みの進入可能なマスを選ぶ"))
	return _arrive(point,tile_at(point),false)

func _arrive(point: Vector2i, tile: String, walking: bool, revisit := false) -> bool:
	underway = true
	position = point
	_furthest_block = maxi(_furthest_block,sector_number(position))
	_reveal()
	var record := field_log(point)
	if not record.is_empty():
		_collect_field_log(record,walking,revisit)
		return true
	match tile:
		"C":
			if not emptied_chests.has(position):
				var key := _key(position)
				var archive: Array = data.chests.get(key,data.get("campaign",{}).get("release_index",{}).get(key,[]))
				_open_archive(archive)
				_log(Locale.text("アーカイブに%d個のモジュール") % loot.size())
		"F":
			var site := facility_offer(position)
			if not site.is_empty():
				_secure_facility(site)
		"G":
			if walking and guard_post(position).is_empty() and encounter_site(position).is_empty():
				_roll_encounter(revisit)
		".","R","X","D":
			if walking:
				_roll_encounter(revisit)
	if walking:
		_finish_exploration_event()
	return true

## 現在地に隣接する障害物または扉を開通する。
func clear_tile(point: Vector2i) -> bool:
	if not _can_explore() or absi(point.x - position.x) + absi(point.y - position.y) != 1:
		return _reject(Locale.text("隣接する障害物・扉を選ぶ"))
	var tile := tile_at(point)
	if tile not in ["X","D"] or opened.has(point):
		return _reject(Locale.text("ここはすでに通行可能"))
	var cost := energy_cost(int(data.debris_cost if tile == "X" else data.door_cost))
	var action := Locale.text("障害物除去") if tile == "X" else Locale.text("扉のハック")
	if not _spend(cost, action):
		return false
	underway = true
	opened[point] = true
	discovered[point] = true
	_log(Locale.text("%s。通路が開いた。エネルギー −%d。") % [action,cost])
	_finish_exploration_event()
	return true

func _secure_facility(site: Dictionary) -> void:
	owned_facilities[position] = true
	var character: String = site.recruit
	if character.is_empty() or recruited.has(character):
		_log(Locale.text("%s を確保。") % site.name)
		return
	recruited.append(character)
	var bonus := _recruit_bonus(character)
	_grow_capacity_budget(bonus)
	var starter: String = data.characters[character].get("starting_weapon","")
	if not starter.is_empty():
		grant(starter,character)
	_init_character(character)
	recruitment_notice = {"name":site.name,"recruit":character,"capacity_bonus":bonus}
	_log(Locale.text("%s を確保。%s が合流。") % [site.name,data.characters[character].name])

func _recruit_bonus(unit: String) -> int:
	var campaign: Dictionary = data.get("campaign",{})
	return int(campaign.extra_recruit_capacity) if campaign.get("new_units",{}).has(unit) else int(data.recruit_capacity_bonus)

func _grow_capacity_budget(bonus: int) -> void:
	_budgets.storage += bonus

## 最終 AI との交戦に必要な稼働数が足りない理由を返す。足りる場合は空文字。
func boss_party_issue() -> String:
	var site := encounter_site(position)
	if int(site.get("stage",0)) > campaign_stage+1:
		return Locale.text("旧区画の認証を先に進める")
	var fallback := 1 if site.get("kind") == "optional" else int(data.get("boss_min_party",1))
	var required := int(site.get("min_party",fallback))
	return Locale.text("稼働中のユニットが%d体必要") % required if active.size() < required else ""

## 既存の走破履歴で探索と図鑑の全体達成率を返す。
func expedition_progress() -> Dictionary:
	if _expedition_progress == null:
		_expedition_progress = ExpeditionProgress.new(data)
	return _expedition_progress.summary({
		"cells":_walked_tiles,"nodes":owned_facilities,"logs":_read_field_logs,
		"archives":_archive_compute_rolls,"admin":{"access":true} if feature_unlocked("admin_key") else {},
		"units":recruited,"modules":_collected_modules,"enemies":_collected_enemies,
		"protocols":_collected_protocols,"triggers":_collected_triggers,
	})

## 種別ごとの閲覧用項目と取得状況を返す。装備や設定を外しても履歴は維持する。
func collection_entries(category: String, preview := false) -> Array[Dictionary]:
	match category:
		"modules":
			return Collections.modules(data,_collected_modules,preview)
		"units":
			return Collections.units(data,recruited,_collected_enemies,unlocked_capstones,preview,_levels,_defeated_forms)
		"protocols":
			return Collections.protocols(data,_collected_protocols,preview)
		"triggers":
			return Collections.triggers(data,_collected_triggers,preview)
		"logs":
			return Collections.logs(data,_read_field_logs,preview)
	return []

## 地点に未読の探索ログがあれば返す。
func field_log(point: Vector2i) -> Dictionary:
	if _read_field_logs.has(point):
		return {}
	return data.get("campaign",{}).get("field_logs",{}).get(_key(point),{})

func _collect_field_log(record: Dictionary, walking: bool, revisit: bool) -> void:
	var gain: int = int(data.campaign.field_log_capacity)
	_read_field_logs[position] = true
	_grow_capacity_budget(gain)
	story_notice = {"title":record.title,"detail":record.body,"capacity_bonus":gain,"resume_walk":walking,"revisit":revisit}
	_log(Locale.text("探索ログを取得　総容量 +%d") % gain)

## 現在地の管理者転送を使うか、警備AIまたは固定AIとの交戦を開始する。
func interact() -> bool:
	if not _can_explore():
		return false
	var linked: Variant = admin_link(position)
	if linked != null:
		return _spend(move_cost(),Locale.text("移動")) and _cross_admin_link(linked)
	var site := encounter_site(position)
	if not site.is_empty():
		var issue := boss_party_issue()
		if not issue.is_empty():
			return _reject(issue)
		if start_battle(site.group,site.kind == "final",site):
			return true
	var post := guard_post(position)
	if not post.is_empty() and start_battle([post.enemy],false,{},true):
		return true
	return _reject(Locale.text("現在地に調べるものがない"))

## 初回加入の通知を閉じ、エネルギーが尽きている場合は登録先へ帰還する。
func dismiss_recruitment() -> bool:
	if recruitment_notice.is_empty():
		return false
	recruitment_notice.clear()
	_finish_exploration_event()
	return true

## 戦闘またはアーカイブの候補をすべて確定する。候補がなければ何もしない。
func confirm_all_loot() -> bool:
	if loot.is_empty():
		return false
	var decisions: Array[bool] = []
	decisions.resize(loot.size())
	decisions.fill(true)
	return confirm_loot(decisions)

## 候補順の decisions で予備品を確定し、戦闘結果を閉じる。
## 不正な選択や処理済みの候補には何もせず false を返す。
func confirm_loot(decisions: Array) -> bool:
	if (loot.is_empty() and summary.is_empty() and compute_pending == 0) or decisions.size() != loot.size():
		return false
	if decisions.any(func(keep): return not keep is bool):
		return false
	var issue := reserve_issue(decisions.count(true))
	if not issue.is_empty():
		return _reject(issue)
	for index in loot.size():
		var key: String = loot[index]
		var name := Locale.text(data.items[key].name)
		if decisions[index]:
			grant(key)
			_log(Locale.text("%s を予備に保管。") % name)
		else:
			_log(Locale.text("%s を見送った。") % name)
	var received := compute_claimable()
	compute_held += received
	compute_pending = 0
	if received > 0:
		_log(Locale.text("演算資源 +%d。") % received)
	var recovery_shortfall := bool(summary.get("recovery_shortfall",false))
	loot.clear()
	summary.clear()
	_finish_exploration_event(recovery_shortfall)
	return true

## 現在地が接続済みなら、帰還先に登録する。
func register_base() -> bool:
	if not _can_explore() or not connected_facilities.has(position):
		return _reject(Locale.text("接続済みのノードで登録する"))
	if registered_base == position:
		return _reject(Locale.text("このノードは帰還先に登録済み"))
	registered_base = position
	_log(Locale.text("%s を帰還先に登録。") % base_name(position))
	return true

## 自動帰還の通知を閉じ、探索操作を再開する。
func dismiss_return_alert() -> bool:
	if return_alert.is_empty():
		return false
	return_alert = {}
	return true

## 同じ探索周期を閉じ、登録済みのノードへ帰還する。
func return_to_base() -> bool:
	if not _can_explore() or not underway:
		return _reject(Locale.text("帰還できる探索がない"))
	_return(false)
	return true

## 低・中の目安を滑らかにつなぎ、上限では追加補正しない。
static func _ai_favored_level_factor(average: float, cap: float, curve: Array) -> float:
	var gap := clampf(cap-average,0.0,5.0)
	if gap <= 2.5:
		return lerpf(1.0,float(curve[0]),gap/2.5)
	return lerpf(float(curve[0]),float(curve[1]),(gap-2.5)/2.5)

## 敵の種別リストを現在地での戦闘に変える。is_boss は走破の決着戦を示す。
func start_battle(group: Array, is_boss: bool, site := {}, is_guard := false, intrusion_index := -1) -> bool:
	if not _can_explore() or group.is_empty() or group.size() > Formation.ENEMY_LIMIT:
		return false
	var sizes: Array[Vector2i] = []
	for key in group:
		if not data.enemies.has(key):
			return false
		sizes.append(Formation.enemy_size(data.enemies[key]))
	var ai_rear: bool = data.has("campaign") and (is_boss or is_guard or not site.is_empty())
	var positions := Formation.enemy_layout(sizes,_formation_rng,ai_rear)
	if positions.is_empty():
		return false
	var allies: Array = []
	var gear_names := {}
	var ally_positions := ally_formation()
	var stage := int(site.get("stage",0))
	var campaign: Dictionary = data.get("campaign",{})
	var rules: Dictionary = campaign.get("required_ai_balance",{})
	var ai_balance: Dictionary = rules if stage in [1,2,3,4,5] else {}
	var balance_index := stage-1
	var body_matchup: Array = [] if ai_balance.is_empty() else ai_balance.matchups[balance_index]
	var optional_ai := false
	if site.get("kind") == "optional" and site.has_all(["at","matchup"]) and not campaign.get("optional_ai_balance",{}).is_empty():
		ai_balance = campaign.optional_ai_balance
		optional_ai = true
		balance_index = Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1])))-1
		body_matchup = site.matchup
	var favored_level_damage_factor := 1.0
	var favored_level_accuracy_factor := 1.0
	var favored_level_status_factor := 1.0
	if not ai_balance.is_empty() and stage != 5 and (site.has("favored_level_curve") or site.has("favored_level_accuracy_curve") or site.has("favored_level_status_curve")):
		var total := 0.0
		for member: String in active:
			total += float(_levels.get(member,1))
		var block := Campaign.block_number(Vector2i(int(site.at[0]),int(site.at[1])))
		var average := total / maxf(1.0,active.size())
		var cap := float(campaign.blocks[block-1].level_cap)
		favored_level_damage_factor = _ai_favored_level_factor(average,cap,site.get("favored_level_curve",[1.0,1.0]))
		favored_level_accuracy_factor = _ai_favored_level_factor(average,cap,site.get("favored_level_accuracy_curve",[1.0,1.0]))
		favored_level_status_factor = _ai_favored_level_factor(average,cap,site.get("favored_level_status_curve",[1.0,1.0]))
	for index in active.size():
		var character: String = active[index]
		var values := stats(character)
		var exploration_max := int(values.hp)
		var exploration_hp := int(hp[character])
		if not ai_balance.is_empty():
			var reference := int(ai_balance.reference_levels[balance_index])
			var definition: Dictionary = data.characters[character]
			# Scale only the level-derived part. Module and protocol bonuses retain their full values.
			for stat: String in Combat.UNIT_STAT_KEYS:
				var actual := Combat.grown_unit_stat(definition,stat,int(values.level))
				var center := Combat.grown_unit_stat(definition,stat,reference)
				values[stat] += roundi(lerpf(float(center),float(actual),float(ai_balance.level_factors[balance_index])))-actual
		for action in values.gear_attacks:
			gear_names[action] = action_name(action)
		for action in values.support_actions:
			gear_names[action] = action_name(action)
		var battle_hp := exploration_hp
		if not ai_balance.is_empty() and exploration_hp > 0:
			battle_hp = clampi(roundi(float(exploration_hp)*int(values.hp)/exploration_max),1,int(values.hp))
		allies.append({
			"key":character,"name":values.name,"hp":battle_hp,"max_hp":values.hp,"row":index,
			"exploration_hp":exploration_hp,"exploration_max_hp":exploration_max,"entry_battle_hp":battle_hp,

			"formation_cell":ally_positions[character],
			"attack":values.attack,"armor":values.armor,"speed":values.speed,"gear_attacks":values.gear_attacks,
			"skills":values.skills,"passives":_unit_passive_ids(character),"lines":_combat_protocols(character),"triggers":triggers[character],
			"cyb":values.cyb,"accuracy":values.accuracy,"attack_hit_penalty":values.attack_hit_penalty,"weapon_profiles":values.weapon_profiles,"support_actions":values.support_actions,
			"skill_power_bonus":values.skill_power_bonus,"armor_attribute":values.armor_attribute,"resistances":values.resistances,
		})
	var opponents: Array = []
	var region := region_at(position)
	var scale := float(site.get("enemy_scale",region.get("enemy_scale",1.0)))
	# 道中のHPと攻撃の地域補正は、専用戦や高出力警備AIには適用しない。
	var field_encounter := site.is_empty() and not is_guard
	var attack_bonus := int(region.get("enemy_attack_bonus",0)) if field_encounter else 0
	var hp_bonus := int(region.get("enemy_hp_bonus",0)) if field_encounter else 0
	var pressure: Dictionary = campaign.get("enemy_attack_pressure",{})
	var attack_percent := int(pressure.get("fixed_percent",0)) if int(site.get("stage",0)) == 0 else 0
	if field_encounter:
		var route: Dictionary = campaign.get("main_route_tiles",{})
		attack_percent = int(pressure.get("route_percent" if route.has(position) else "field_percent",0))
	var opening: Dictionary = {}
	var protection: Dictionary = data.get("campaign",{}).get("field_protection",{}) if field_encounter else {}
	if data.has("campaign") and campaign_stage < 4 and site.is_empty() and not is_guard and region == data.regions[0]:
		opening = data.campaign.early_progression.get("opening_enemies",{})
	for index in group.size():
		var key: String = group[index]
		var def: Dictionary = data.enemies[key]
		var title: String = def.name
		if index == 0 and not site.is_empty() and data.has("campaign"):
			title = site.get("name",title)
		elif group.count(key) > 1:
			title = "%s %02d" % [title,index+1]
		var primary: Dictionary = site.get("primary",{}) if index == 0 else {}
		var values := Combat.enemy_stats(def,primary,scale,data.has("campaign"))
		var tactics: Dictionary = def.get("field_tactics",{}) if site.is_empty() else {}
		if index == 0 and not site.is_empty() and data.has("field_encounters"):
			tactics = FieldEncounters.named(site,sector_number(position))
		elif index == 0 and is_guard and data.get("campaign",{}).has("guard_firmware"):
			tactics = {"moves":["strike"],"effects":[],"chance":0,"firmware":data.campaign.guard_firmware}
		var opening_enemy: Dictionary = opening.get(key,{})
		var maximum := int(opening_enemy.get("hp",int(values.hp)+hp_bonus))
		var attack := int(values.attack)+int(opening_enemy.get("attack_bonus",attack_bonus))
		if attack_percent > 0:
			attack += maxi(1,roundi(attack*attack_percent/100.0))
		var attack_attribute: String = def.get("attack_attribute","")
		if index == 0:
			attack_attribute = site.get("attack_attribute",attack_attribute)
		opponents.append({
			"key":key,"name":title,
			"hp":maximum,"max_hp":maximum,"row":index,"formation_cell":positions[index],"formation_size":sizes[index],
			"attack":attack,"armor":values.armor,"speed":values.speed,
			"attack_power":roundi(float(def.attack_power)*scale),"gear_attacks":{},
			"attack_attribute":attack_attribute,"attack_status":str(site.get("attack_status","")) if index == 0 else "",
			"named_ai":index == 0 and (not site.is_empty() or is_guard or is_boss),
			"disadvantage_damage_factor": float(rules.disadvantage_damage_factor) if index == 0 and not ai_balance.is_empty() else 1.0,
			"advantage_damage_factor": float(rules.enemy_advantage_damage_factor) if index == 0 and not ai_balance.is_empty() else 1.0,
			"required_ai_matchup": body_matchup if index == 0 else [],
			"neutral_damage_factor": float(site.get("neutral_damage_factor",1.0)) if index == 0 and not ai_balance.is_empty() else 1.0,
			"neutral_status_chance_factor": float(site.get("neutral_status_chance_factor",1.0)) if index == 0 and not ai_balance.is_empty() else 1.0,
			"favored_unexposed_damage_factor": float(site.get("favored_unexposed_damage_factor",1.0)) if index == 0 and not ai_balance.is_empty() else 1.0,
			"favored_level_damage_factor": favored_level_damage_factor if index == 0 else 1.0,
			"favored_level_accuracy_factor": favored_level_accuracy_factor if index == 0 else 1.0,
			"favored_level_status_factor": favored_level_status_factor if index == 0 else 1.0,
			"status_effect_factors": rules.status_effect_factors if index == 0 and not body_matchup.is_empty() else {},
			"guard_limit_visual":index == 0 and key == "guard" and site.get("kind") == "rematch",
			"rematch_limit_visual":index == 0 and site.get("kind") == "rematch",
			"required_ai_visual":index == 0 and (int(site.get("stage",0)) in [1,2,3,4]
				or (site.get("kind") == "rematch" and key != "guard")),
			"armor_attribute":def.get("armor_attribute",""),
			"resistances":site.get("resistances",[]) if index == 0 else [],
			"field_protection":float(protection.get(def.get("field_base",key),1.0)) if opening_enemy.is_empty() else 1.0,
			"field_tier":def.get("field_tier",""),"tactics":tactics,"repairs_left":int(tactics.get("repairs",0)),"enemy_turn":0,
			"machine":def.get("machine",true),
			"cyb":values.cyb,"skills":[],"lines":[{"target":"enemy","action":Combat.ENEMY_ATTACK}],
		})
		if index == 0 and not ai_balance.is_empty() and site.has("status_chance_factor"):
			opponents.back()["status_chance_factor"] = float(site.status_chance_factor)
		elif optional_ai and index == 0:
			opponents.back()["status_chance_factor"] = ai_balance.status_chance_factor
		if field_encounter and not is_boss and index == intrusion_index and sector_number(position) in FieldEncounters.INTRUSION_CHANCE:
			FieldEncounters.intrusion_stats(opponents.back())
		if index == 0 and not site.is_empty() and data.has("campaign"):
			opponents.back()["crest_key"] = Collections.site_unit_key(_key(position),str(site.get("kind","")))
	_battle_pool = maintenance
	_boss_battle = is_boss
	_battle_site = site if data.has("campaign") else {}
	_guard_battle = is_guard
	combat = Combat.new(data,allies,opponents,maintenance,gear_names,_combat_rng,developer.free_energy)
	if not _battle_site.is_empty() or (is_guard and data.has("campaign")):
		# 警備戦の進行処理は変えず、再挑戦用の交戦履歴だけを残す。
		_ai_attempts(site)[position] = true
	_log(Locale.text("%sと交戦") % site.name if not _battle_site.is_empty() else (Locale.text("最終 AI と交戦。") if is_boss else Locale.text("%sで敵に遭遇。") % region_at(position).name))
	if developer.skip_battle:
		combat.skip_as_victory()
		_settle_battle()
		summary["developer_skip"] = true
	return true

## 追加コストなしで逃走を試す。成功時だけ現在の戦闘を精算する。
func try_retreat() -> bool:
	if combat == null or not combat.can_retreat() or not combat.try_retreat(_retreat_rng.randf() * 100.0):
		return false
	maintenance = combat.maintenance
	_settle_battle()
	return true

## 戦闘を1刻み進めてログを返す。settle が偽なら決着時の精算を次の呼び出しまで待つ。
func step_battle(settle := true) -> Dictionary:
	if combat == null:
		return {}
	var event: Dictionary = combat.step() if combat.result.is_empty() else {}
	maintenance = combat.maintenance
	if settle and not combat.result.is_empty():
		_settle_battle()
	return event

func _combat_protocols(character: String) -> Array:
	# 行番号を変えず、管理者用の未取得行だけを不成立にする。
	return protocols[character].map(func(line: Dictionary) -> Dictionary:
		return line if protocol_target_visible(line.target) else {"target":"","action":line.action})

func _init_character(character: String) -> void:
	_levels[character] = 1
	_experience[character] = 0
	var values := stats(character)
	var action := {"target":"self","action":"guard"}
	if not values.gear_attacks.is_empty():
		action = {"target":"enemy","action":values.gear_attacks.keys()[0]}
	protocols[character] = [action]
	triggers[character] = []
	hp[character] = values.hp

func _normalize(character: String) -> void:
	var values := stats(character)
	hp[character] = mini(int(hp[character]), int(values.hp))
	var lines: Array = protocols[character]
	var actions := actions_from_stats(values)
	protocols[character] = lines.filter(func(line): return actions.has(line.action) or str(line.action).begins_with(Combat.GEAR_PREFIX)).slice(0,int(values.slots))

	triggers[character] = triggers[character].slice(0,int(values.triggers))

func _key(point: Vector2i) -> String:
	return "%d,%d" % [point.x,point.y]

func _reveal() -> void:
	var radius := int(data.reveal_radius)
	for dy in range(-radius,radius + 1):
		for dx in range(-radius,radius + 1):
			var point := position + Vector2i(dx,dy)
			if point.x >= 0 and point.y >= 0 and point.y < data.map.size() and point.x < data.map[point.y].length():
				discovered[point] = true
			elif feature_unlocked("admin_key") and data.campaign.exterior_tiles.has(point):
				discovered[point] = true

func _can_explore() -> bool:
	return (combat == null and summary.is_empty() and loot.is_empty() and return_alert.is_empty()
		and recruitment_notice.is_empty() and story_notice.is_empty() and not completed and not _finish_pending)

func _reject(reason: String) -> bool:
	notice = reason
	return false

func _log(message: String) -> void:
	notice = ""
	events.append(message)
	if events.size() > 40:
		events.pop_front()

func _spend(cost: int, title: String) -> bool:
	if maintenance < cost:
		_auto_return(Locale.text("%sに必要なエネルギーが足りない") % title,cost)
		return false
	maintenance -= cost
	notice = ""
	return true

func _roll_encounter(revisit := false) -> void:
	if data.get("campaign",{}).get("safe_approaches",[]).has(_key(position)):
		return
	var region := region_at(position)
	var tuning: Dictionary = data.get("campaign",{}).get("released_revisit",{}) if revisit else {}
	var factor := float(tuning.get("encounter_factor",1.0))
	var bounty := int(tuning.get("enemy_compute",0))
	if _encounter_rng.randf() < float(region.chance)*factor:
		var groups: Array = region.groups
		_start_field_battle(groups[_encounter_rng.randi_range(0,groups.size()-1)],region,false,bounty)
	elif float(region.chance) > 0 and region.has("patrol_group") and _patrol_rng.randf() < float(region.patrol_chance)*factor:
		_start_field_battle(region.patrol_group,region,true,bounty)

func _start_field_battle(fallback: Array, region: Dictionary, patrol: bool, bounty := 0) -> void:
	var variants: Dictionary = data.get("field_encounters",{})
	if variants.is_empty() or (campaign_stage < 4 and region == data.regions[0]):
		if start_battle(fallback,false):
			_battle_revisit_compute = bounty
			if patrol:
				combat.opening_seconds = float(data.get("patrol_opening_seconds",4.0))
		return
	# 加入前に極大との逃走を強制しない。3体揃うと基準の分布へ移る。
	var starter_weights := [50,45,5,0] if campaign_stage == 0 and active.size() < 3 else []
	var sampled := FieldEncounters.draw(variants,_field_enemy_rng,starter_weights)
	var intrusion := FieldEncounters.intrusion_index(sector_number(position),sampled.group.size(),_intrusion_rng) if sampled.tier != "extreme" else -1
	if start_battle(sampled.group,false,{},false,intrusion):
		_battle_revisit_compute = bounty
		if sampled.tier in ["strong","extreme"]:
			combat.opening_seconds = float(data.get("patrol_opening_seconds",4.0))

func _auto_return(reason: String, needed := 0) -> void:
	return_alert = {"reason":reason,"destination":registered_base,"needed":needed,"available":maintenance}
	_return(false)

func _return(wipe: bool) -> void:
	position = registered_base
	maintenance = maintenance_limit()
	_maintenance_refill_locked = false
	underway = false
	cycles += 1
	if data.has("campaign"):
		emptied_chests.clear()
	_fork_steps = 0
	for character in recruited:
		hp[character] = stats(character).hp
	if wipe:
		compute_held = 0
	_close_compute_cycle()
	_log(Locale.text("%s へ帰還。HPとエネルギーが全回復。探索 %d 周期終了。") % [base_name(registered_base),cycles])

func _open_archive(hints: Array) -> void:
	emptied_chests[position] = true
	loot = hints.map(func(hint: String): return _pick_module_reward(hint,_archive_reward_rng))
	compute_pending = 0
	if not _archive_compute_rolls.has(position):
		var tuning: Dictionary = data.get("campaign",{}).get("released_revisit",{})
		compute_pending = int(tuning.archive_compute) if feature_unlocked("admin_key") and not tuning.is_empty() else _roll_compute("chest")
	_archive_compute_rolls[position] = true

func _pick_module_reward(hint: String, rng: RandomNumberGenerator, regional_drop := false) -> String:
	if not data.has("reward_pools"):
		return hint
	var rules: Dictionary = data.campaign.reward_sampling
	var first_block := sector_number(position) == 1
	var cheap := first_block and rng.randi_range(1,100) <= int(rules.block_1_low_percent)
	var any_group := regional_drop and rng.randi_range(1,100) <= int(rules.battle_any_group_percent)
	var definition: Dictionary = data.items[hint]
	# 対策武器の探索先を残し、必須AIへの火力が抽選だけでなくなるのを防ぐ。
	if first_block and not regional_drop and definition.has("weapon") and int(definition.cost) > int(rules.block_1_low_capacity):
		var minimum := maxi(1,int(definition.value)-int(rules.block_1_placed_power_margin))
		return Rewards.pick_weapon_power(data.reward_pools,hint,data.items,minimum,rng)
	return Rewards.pick(data.reward_pools,hint,cheap,any_group,rng)

func _roll_compute(source: String) -> int:
	var local: Dictionary = region_at(position).get("compute",{})
	var amount := source + "_amount"
	var chance := source + "_drop_percent"
	return int(local.get(amount,data.compute[amount])) if _compute_drop_rng.randi_range(1,100) <= int(local.get(chance,data.compute[chance])) else 0

func _record_compute_peak() -> void:
	_compute_window.peak = maxi(int(_compute_window.peak),connected_facilities.size()-1)

func _close_compute_cycle() -> void:
	_record_compute_peak()
	_compute_window.sum += int(_compute_window.peak)
	_compute_window.peak = maxi(0,connected_facilities.size()-1)
	var period := int(data.compute.intake_cycles)
	if cycles % period == 0:
		_settle_compute_intake()
		_compute_window.goal = compute_target(data.compute,float(_compute_window.sum)/period)
		_compute_window.sum = 0

func _settle_compute_intake() -> void:
	var goal := compute_goal()
	var invested := compute_held
	compute_held = 0
	var shortfall := maxi(0,goal-invested)
	var reserve_loss := int(data.compute.max_reserve_loss)
	var lost: Array[String] = []
	if shortfall > 0 and not developer.protect_reserves:
		var candidates: Array = inventory.filter(func(item): return item.owner.is_empty() and not cluster_uses_module(item.id))
		var count := mini(ceili(float(shortfall)*reserve_loss/goal),candidates.size())
		for index in count:
			var picked := _compute_loss_rng.randi_range(0,candidates.size()-1)
			var item: Dictionary = candidates.pop_at(picked)
			lost.append(data.items[item.key].name)
			inventory.erase(item)
	compute_intake = {"cycle":cycles,"invested":invested,"goal":goal,"lost":lost}
	if shortfall > 0 and developer.protect_reserves:
		compute_intake["waived"] = true
	_log(Locale.text("演算資源を%d取込（目標%d）。予備品を%d個喪失。") % [invested,goal,lost.size()])

func _finish_exploration_event(recovery_shortfall := false) -> void:
	if combat != null or not summary.is_empty() or not loot.is_empty() or not recruitment_notice.is_empty():
		return
	if recovery_shortfall:
		_auto_return(Locale.text("戦闘後の回復に必要なエネルギーが足りない"))
	elif maintenance <= 0 and underway and not developer.free_energy:
		_auto_return(Locale.text("エネルギーを使い切った"))
	_commit_campaign_site()
	if _finish_pending:
		completed = true
		_finish_pending = false
		_log(Locale.text("旧人類 AI を停止。走破完了。"))

func _xp_needed(level: int) -> int:
	var base_cap := int(data.progression.level_cap)
	var cap: int = int(data.campaign.blocks[_furthest_block-1].level_cap) if data.has("campaign") else base_cap
	if level >= cap:
		return 0
	if level >= base_cap:
		return int(data.campaign.xp_after_10[level-base_cap])
	var early: Array = data.get("campaign",{}).get("early_progression",{}).get("xp_before_10",data.progression.xp_by_level)
	return int(early[level-1])

func _sweep_target(site: Dictionary) -> int:
	if not data.has("campaign") or site.get("kind") not in ["relay","optional"]:
		return 0
	var block := sector_number(position)
	if block < 1 or block > 3:
		return 0
	for candidate in data.campaign.sites:
		var point := Vector2i(int(candidate.at[0]),int(candidate.at[1]))
		if sector_number(point) == block and point != position and not _cleared_sites.has(point):
			return 0
	return int(data.campaign.blocks[block-1].level_cap)-int(data.campaign.early_progression.sweep_gap)

func _xp_to_level(unit: String, target: int) -> int:
	var need := -int(_experience[unit])
	for level in range(int(_levels[unit]),target):
		need += _xp_needed(level)
	return maxi(0,need)

func _award_victory(battle: Combat, site: Dictionary) -> Dictionary:
	var awards := {}
	var levels: Array = []
	var capacity_gained := 0
	var target := _sweep_target(site)
	for actor in battle.allies:
		var key: String = actor.key
		if _xp_needed(_levels[key]) == 0:
			continue
		var default_xp := int(data.get("campaign",{}).get("early_progression",{}).get("legacy_xp_per_win",data.progression.xp_per_win))
		var normal := int(region_at(position).get("xp_per_win",default_xp))
		var amount := maxi(normal+int(site.get("xp_bonus",0)),_xp_to_level(key,target))
		awards[key] = {"name":actor.name,"xp":amount}
		var before := stats(key)
		_experience[key] += amount
		var required := _xp_needed(_levels[key])
		while required > 0 and _experience[key] >= required:
			_experience[key] -= required
			_levels[key] += 1
			var bonus := int(data.progression.capacity_per_level)
			_grow_capacity_budget(bonus)
			capacity_gained += bonus
			required = _xp_needed(_levels[key])
		if required == 0:
			_experience[key] = 0
		if _levels[key] > before.level:
			var after := stats(key)
			if hp[key] > 0:
				hp[key] += after.hp - before.hp
			var entry := {"key":key,"name":actor.name,"level":after.level}
			if int(before.level) < PASSIVE_LEVEL and int(after.level) >= PASSIVE_LEVEL:
				var passive := level_passive(key)
				if not passive.is_empty():
					entry.learned_passive = passive.name
			levels.append(entry)
	return {"xp_awards":awards,"level_ups":levels,"capacity_gained":capacity_gained}

## 撃破がある戦闘でだけ、地域のモジュール候補数を一度抽選する。
func _roll_module_drops(defeated_count: int) -> void:
	if defeated_count == 0:
		return
	var settings: Dictionary = region_at(position).get("module_drops",data.module_drops)
	var roll := _loot_rng.randi_range(1,100)
	var two := int(settings.two_percent)
	var amount := 2 if roll <= two else (1 if roll <= two + int(settings.one_percent) else 0)
	var drops: Array = region_at(position).drops
	for index in mini(amount,defeated_count):
		var hint: String = drops[_loot_rng.randi_range(0,drops.size()-1)]
		loot.append(_pick_module_reward(hint,_battle_reward_rng,true))

func _settle_battle() -> void:
	var battle := combat
	var site := _battle_site
	var real_battle: bool = not developer.skip_battle
	var first_guard_defeat := _guard_battle and not _defeated_guard_posts.has(position)
	if real_battle:
		_protocol_battles += 1
		if battle.result == "win":
			_protocol_wins += 1
	var protocol_rewards := real_battle and _protocol_battles > PROTOCOL_OPENING_BATTLES
	_battle_site = {}
	var defeated: Array = []
	if not developer.skip_battle:
		for enemy in battle.enemies:
			if int(enemy.hp) <= 0:
				var definition: Dictionary = data.enemies.get(enemy.key,{})
				var key := "enemy_" + str(definition.get("catalog_parent",enemy.key))
				if int(enemy.row) == 0 and not site.is_empty():
					key = Collections.site_unit_key(_key(position),str(site.kind))
				_collected_enemies[key] = true
				if enemy.has("defeated_form"):
					var forms: Array = _defeated_forms.get_or_add(key,[])
					if enemy.defeated_form not in forms:
						forms.append(enemy.defeated_form)
	var unlocked := ""
	var analyzed: Array[String] = []
	var special: Array[String] = []
	var analysis_drop := ""
	var after_spend := 0
	var recovery_shortfall := false
	var growth := {"xp_awards":{},"level_ups":[],"capacity_gained":0}
	combat = null
	for actor in battle.allies:
		hp[actor.key] = actor.hp
		if int(actor.hp) > 0 and int(actor.get("exploration_max_hp",actor.max_hp)) != int(actor.max_hp):
			var delta := roundi(float(int(actor.hp)-int(actor.entry_battle_hp))*int(actor.exploration_max_hp)/int(actor.max_hp))
			hp[actor.key] = clampi(int(actor.exploration_hp)+delta,1,int(actor.exploration_max_hp))
			if int(actor.hp) == int(actor.max_hp) and int(actor.hp) != int(actor.entry_battle_hp):
				hp[actor.key] = int(actor.exploration_max_hp)
	if battle.result == "win":
		if _guard_battle:
			_defeated_guard_posts[position] = true
		growth = _award_victory(battle,site)
		if protocol_rewards:
			unlocked = _unlock_protocol_on_victory()
			analysis_drop = _roll_protocol_analysis()
	if protocol_rewards:
		analyzed = _analyze_protocol_observations(battle.protocol_observations)
		special = _roll_knockout_protocols(battle.protocol_knockouts)
	_guard_battle = false
	if battle.result == "wipe":
		_return(true)
	else:
		for enemy in battle.enemies:
			if int(enemy.hp) == 0:
				defeated.append(enemy.key)
				compute_pending += _battle_revisit_compute if _battle_revisit_compute > 0 else _roll_compute("enemy")
		_roll_module_drops(defeated.size())
		after_spend = _recover()
		recovery_shortfall = active.any(func(character: String) -> bool: return hp[character] < stats(character).hp)
	_battle_revisit_compute = 0
	if battle.result == "win":
		if not site.is_empty():
			var clears := _cleared_rematches if site.get("kind") == "rematch" else _cleared_sites
			var first_clear := not clears.has(position)
			clears[position] = true
			_pending_site = site.duplicate()
			_pending_site["first_ai_defeat"] = real_battle and first_clear
			for hint: String in site.get("reward",[]):
				loot.append(_pick_module_reward(hint,_battle_reward_rng))
		elif first_guard_defeat and real_battle:
			_pending_site = {"stage":0,"name":data.enemies.guard.name,"first_ai_defeat":true}
		elif _boss_battle:
			_finish_pending = true
	var battle_spend := _battle_pool - battle.maintenance
	summary = {"result":battle.result,"boss":_boss_battle,"campaign_kind":site.get("kind",""),"campaign_name":site.get("name",""),"round":battle.round_number,"defeated":defeated,
		"battle_spend":battle_spend,"after_spend":after_spend,"recovery_shortfall":recovery_shortfall,
		"protocol_unlocked":unlocked,"protocol_analysis":analyzed,"protocol_special":special,"protocol_analysis_drop":analysis_drop,
		"starting_maintenance":_battle_pool,"xp_awards":growth.xp_awards,"level_ups":growth.level_ups,
		"capacity_gained":growth.capacity_gained,
		"total_spend":battle_spend + after_spend,"metrics":battle.metrics,"executed":battle.executed,
		"triggered":battle.triggered,"passed":battle.passed,"ranked_actions":battle.action_rankings(),
		"last_action":{} if battle.history.is_empty() else battle.history.back()}
	_log(Locale.text("戦闘終了 | %s · 撃破 %d · 候補 %d · エネルギー −%d。") % [Locale.text(Combat.RESULTS[battle.result]),defeated.size(),loot.size(),summary.total_spend])

func _recover() -> int:
	var cost := energy_cost(int(data.recovery_cost))
	var heal := int(data.recovery_hp)
	var before := maintenance
	for character in active:
		var maximum: int = stats(character).hp
		while hp[character] < maximum and maintenance >= cost:
			hp[character] = mini(maximum,int(hp[character]) + heal)
			maintenance -= cost
	return before - maintenance
