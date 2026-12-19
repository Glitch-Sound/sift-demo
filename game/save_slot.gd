extends RefCounted
## 走破の状態を、探索中にだけ使えるローカルの手動保存枠へ読み書きする。

const Session := preload("res://game/session.gd")
const Formation := preload("res://game/battle_formation.gd")
const Modules := preload("res://game/combat_modules.gd")
const Capacity := preload("res://game/capacity.gd")
const Targets := preload("res://game/protocol_targets.gd")

const PATH := "user://sift-save-v5.dat"
const _FORMAT := "SIFT"
const _VERSION := 5
const _MAX_BYTES := 1024 * 1024 * 4
const _COACH_KEYS := ["map","compute","capacity","resources","nodes","node_arrival","loadout","tactical","battle_allies","battle","retreat"]
const _COUNTERS := ["cycles","maintenance","compute_held","campaign_stage","_fork_steps",
	"_fork_reward_cycle","_protocol_battles","_protocol_wins","_furthest_block","_id","_signal_steps"]
const _TILES := ["_walked_tiles","_released_walked_tiles","_read_field_logs","_cleared_sites","_cleared_rematches","owned_facilities",
	"connected_facilities","discovered","opened","emptied_chests","_archive_compute_rolls","_defeated_guard_posts","_attempted_ai_sites","_attempted_ai_rematches"]
const _COLLECTIONS := ["unlocked_capstones","_collected_modules","_collected_enemies",
	"_collected_protocols","_collected_triggers","_read_block_intros"]
const _FIELDS := _COUNTERS + _TILES + _COLLECTIONS + ["seed","position","registered_base","underway",
	"compute_intake","_compute_window","inventory","_budgets","recruited","active","_ally_layout","hp","_levels","_experience","protocols","triggers","_metrics_assisted","_maintenance_refill_locked","_cluster_index","_cluster_slots","_defeated_forms"]
const _OPTIONAL := ["position","registered_base","underway","maintenance","compute_held","compute_intake","_compute_window",
	"_walked_tiles","_released_walked_tiles","discovered","opened","emptied_chests","_archive_compute_rolls","_read_block_intros",
	"_budgets","active","_ally_layout","hp","protocols","triggers","_metrics_assisted","_maintenance_refill_locked","_signal_steps","_cluster_index","_cluster_slots","_protocol_battles","_defeated_forms","_attempted_ai_sites","_attempted_ai_rematches"]

const _RNGS := ["_encounter_rng","_field_enemy_rng","_intrusion_rng","_patrol_rng","_retreat_rng","_formation_rng","_loot_rng","_archive_reward_rng",
	"_battle_reward_rng","_combat_rng","_compute_drop_rng","_compute_loss_rng","_fusion_rng","_protocol_event_rng"]

## 保存可能な探索中か返す。画面だけのモーダルは呼び出し元で扱う。
static func can_save(game: Session) -> bool:
	return game != null and game._can_explore() and game.compute_pending == 0 \
		and game._pending_site.is_empty() and game._battle_site.is_empty() and game.ending.is_empty()

## 手動保存枠のファイルが存在するか返す。内容の検証は読込時に行う。
static func exists(path := PATH) -> bool:
	return FileAccess.file_exists(path)

## 探索状態と乱数の全状態を比較する署名。表示上の履歴や案内は除く。
static func signature(game: Session) -> String:
	if game == null:
		return ""
	return _digest([_state(game),_random_states(game)])

## 探索中の走破を上書きする。新しいファイルの書込に失敗しても直前の保存を残す。
## coach_seen は読込時に引き継ぐ表示済み案内の補助情報。
static func write(game: Session, path := PATH, coach_seen := {}) -> Error:
	if not can_save(game):
		return ERR_BUSY
	var core := _state(game)
	var optional := {}
	for key in _OPTIONAL:
		optional[key] = core[key]
		core.erase(key)
	optional.coach_seen = _coach_flags(coach_seen)
	var payload := {"format":_FORMAT,"version":_VERSION,"core":core,"optional":optional,"rng":_random_states(game)}
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({"payload":payload,"checksum":_digest(payload)},false)
	file.flush()
	var error := file.get_error()
	if error == OK and file.get_position() > _MAX_BYTES:
		error = ERR_OUT_OF_MEMORY
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary,path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error

## 保存枠を検証し、新しいセッションとエラーコードを返す。不正時の game は null。
static func read(config: Dictionary, path := PATH) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null:
		return _result(FileAccess.get_open_error())
	var length := file.get_length()
	if length < 8 or length > _MAX_BYTES or file.get_32() != length - 4:
		return _result(ERR_FILE_CORRUPT)
	file.seek(0)
	var envelope: Variant = file.get_var(false)
	file.close()
	if not envelope is Dictionary or not _exact_keys(envelope,["payload","checksum"]):
		return _result(ERR_FILE_CORRUPT)
	var payload: Variant = envelope.payload
	if not payload is Dictionary or payload.get("format") != _FORMAT:
		return _result(ERR_FILE_CORRUPT)
	if payload.get("version") != _VERSION or not payload.get("version") is int:
		return _result(ERR_FILE_UNRECOGNIZED)
	if envelope.checksum != _digest(payload):
		return _result(ERR_FILE_CORRUPT)
	var sections := _sections(payload)
	var core: Dictionary = sections.core
	var optional: Dictionary = sections.optional
	for key in _FIELDS:
		if key not in _OPTIONAL and not core.has(key):
			return _result(ERR_FILE_CORRUPT)
	if not core.get("seed") is int:
		return _result(ERR_FILE_CORRUPT)
	var game := Session.new(config,core.seed)
	var original := _state(game)
	var state := {}
	for key in _FIELDS:
		state[key] = optional.get(key,{} if key in ["hp","protocols","triggers","_compute_window"] else original[key]) if key in _OPTIONAL else core[key]
	var before := _digest(state)
	_normalize_optional(config,state,original)
	if not _valid_state(config,state):
		return _result(ERR_FILE_CORRUPT)
	_normalize_clusters(config,state)
	state._defeated_forms = _restore_defeated_forms(state._defeated_forms,state._collected_enemies)
	for key in _FIELDS:
		game.set(key,state[key])
	for unit in game.recruited:
		game.hp[unit] = mini(int(game.hp[unit]),int(game.stats(unit).hp))
	for key in _RNGS:
		var random: Variant = sections.rng.get(key)
		if random is int:
			game.get(key).state = random
	var load_error := _restore_capacity(game,original.registered_base)
	if load_error != OK:
		return _result(load_error)
	if game.tile_at(game.position) in ["#","L"] or game.gate_locked(game.position):
		game.position = game.registered_base
		game.underway = false
		game._reveal()
	game.maintenance = mini(game.maintenance,game.maintenance_limit())
	return {"game":game,"error":OK,"adjusted":before != _digest(_state(game)),
		"coach_seen":_coach_flags(optional.get("coach_seen"))}

static func _sections(payload: Dictionary) -> Dictionary:
	return {"core":payload.core if payload.get("core") is Dictionary else {},
		"optional":payload.optional if payload.get("optional") is Dictionary else {},
		"rng":payload.rng if payload.get("rng") is Dictionary else {}}

static func _coach_flags(value: Variant) -> Dictionary:
	var flags := {}
	if value is Dictionary:
		for key: String in _COACH_KEYS:
			if value.get(key) is bool and value[key]:
				flags[key] = true
	return flags

static func _normalize_optional(config: Dictionary, state: Dictionary, original: Dictionary) -> void:
	if not state.recruited is Array or not state.recruited.all(func(unit): return unit is String and config.characters.has(unit)) \
			or not state.cycles is int:
		return
	# 旧セーブは勝利数しか記録していないため、少なくとも勝った回数は済んだものとして扱う。
	if _range(state._protocol_wins,0,2147483647) and not _range(state._protocol_battles,state._protocol_wins,2147483647):
		state._protocol_battles = state._protocol_wins
	if not _range(state._signal_steps,0,Session.SIGNAL_WALK_INTERVAL-1):
		state._signal_steps = 0
	var start: Vector2i = original.registered_base
	var node := func(p): return _map_point(config,p) and (p == start or config.facilities.has("%d,%d" % [p.x,p.y]))
	state.owned_facilities = _filter_flags(state.owned_facilities,node)
	state.connected_facilities = _filter_flags(state.connected_facilities,func(p): return state.owned_facilities.has(p))
	if state.connected_facilities.is_empty():
		state.connected_facilities[start] = true
		state.owned_facilities[start] = true
	if not state.connected_facilities.has(state.registered_base):
		state.registered_base = state.connected_facilities.keys()[0]
	if not _map_point(config,state.position):
		state.position = state.registered_base
		state.underway = false
	if not state._metrics_assisted is bool:
		state._metrics_assisted = false
	if not state._maintenance_refill_locked is bool:
		state._maintenance_refill_locked = false
	if not state.underway is bool:
		state.underway = false
	for key in _OPTIONAL:
		if key in _TILES:
			state[key] = _filter_flags(state[key],func(p): return _map_point(config,p))
	var blocks: int = config.get("campaign",{}).get("blocks",[{}]).size()
	state._read_block_intros = _filter_flags(state._read_block_intros,func(p): return _range(p,1,blocks))
	state.maintenance = state.maintenance if _range(state.maintenance,0,2147483647) else original.maintenance
	state.compute_held = clampi(state.compute_held,0,int(config.compute.max_amount)) if state.compute_held is int else 0
	_normalize_compute_window(config,state)
	if not _valid_intake(state.compute_intake,state.cycles):
		state.compute_intake = {}
	var active: Array = []
	if state.active is Array:
		for unit in state.active:
			if unit in state.recruited and unit not in active and active.size() < int(config.max_party):
				active.append(unit)
	state.active = active if not active.is_empty() else ["sift"]
	if not state._ally_layout is Dictionary or (not state._ally_layout.is_empty() and not Formation.valid_ally_layout(state.active,state._ally_layout)):
		state._ally_layout = {}
	for key in ["hp","protocols","triggers"]:
		var old: Dictionary = state[key] if state[key] is Dictionary else {}
		state[key] = {}
		for unit in state.recruited:
			var value: Variant = old.get(unit)
			if key == "hp":
				var base_hp := 2147483647 # 未保存時は装備込みの現在の最大HPに丸める
				state[key][unit] = value if _range(value,0,2147483647) else base_hp
			else:
				var lines: Array = value if value is Array else ([{"target":"self","action":"guard"}] if key == "protocols" else [])
				state[key][unit] = lines.slice(0,1024).filter(func(line): return _valid_lines([line],"target" if key == "protocols" else "condition"))
	_retire_universal_cleanse(config,state)
	if not state._budgets is Dictionary:
		state._budgets = {}

static func _retire_universal_cleanse(config: Dictionary, state: Dictionary) -> void:
	if config.items.has("sanitize_code") or not config.items.has("purge_shock") or not state.inventory is Array:
		return
	const LEGACY := "skill:sanitize"
	const REPLACEMENTS := {"ally_status_burn":"purge_burn","ally_status_shock":"purge_shock",
		"ally_status_virus":"purge_virus","ally_status_delay":"purge_delay"}
	var assigned := {}
	for instance in state.inventory:
		if not instance is Dictionary or instance.get("key") != "sanitize_code" or not instance.get("owner") is String:
			continue
		var owner: String = instance.owner
		var replacement := "purge_shock"
		# 採用済みなら既存の発動条件を1つ引き継ぎ、予備品は放電用へ差し替える。
		for line: Dictionary in state.triggers.get(owner,[]):
			if line.action == LEGACY and REPLACEMENTS.has(line.condition):
				replacement = REPLACEMENTS[line.condition]
				break
		instance.key = replacement
		assigned[owner] = replacement
		if state._collected_modules is Dictionary:
			state._collected_modules[replacement] = true
	if state._collected_modules is Dictionary:
		state._collected_modules.erase("sanitize_code")
	for owner: String in state.triggers:
		var lines: Array = []
		for line: Dictionary in state.triggers[owner]:
			if line.action == LEGACY:
				var replacement: String = assigned.get(owner,"")
				if replacement.is_empty() or REPLACEMENTS.get(line.condition,"") != replacement:
					continue
				line.action = "skill:" + replacement
			lines.append(line)
		state.triggers[owner] = lines

static func _normalize_compute_window(config: Dictionary, state: Dictionary) -> void:
	var rules: Dictionary = config.compute
	var elapsed := int(state.cycles) % int(rules.intake_cycles)
	var connected: int = state.connected_facilities.size()-1
	var maximum_extra: int = config.facilities.size()
	var saved: Variant = state._compute_window
	# 旧版のセーブには接続履歴がないため、保存時の接続数で経過分を補う。
	if not saved is Dictionary or not _exact_keys(saved,["goal","peak","sum"]):
		state._compute_window = {"goal":Session.compute_target(rules,float(connected)),"peak":connected,"sum":elapsed*connected}
		return
	state._compute_window = {
		"goal":clampi(int(saved.goal),int(rules.initial_goal),int(rules.max_amount)) if saved.goal is int
			else Session.compute_target(rules,float(connected)),
		"peak":clampi(int(saved.peak),connected,maximum_extra) if saved.peak is int else connected,
		"sum":clampi(int(saved.sum),0,elapsed*maximum_extra) if saved.sum is int else elapsed*connected
	}

static func _filter_flags(value: Variant, valid: Callable) -> Dictionary:
	var kept := {}
	if value is Dictionary:
		for key in value:
			if value[key] is bool and value[key] and valid.call(key):
				kept[key] = true
	return kept

# 調整値の変更時も所持品は保持する。現在の総量で保護できない場合は読込を拒否する。
static func _restore_capacity(game: Session,start: Vector2i) -> Error:
	var total := game.total_capacity()
	var commitments := game._shared_commitments()
	if Capacity.budget_issue(total,game._budgets,commitments).is_empty():
		return OK
	var minimum: Dictionary
	if Capacity.total(commitments) > total:
		for i in range(game.inventory.size()-1,-1,-1):
			if not game.inventory[i].owner.is_empty():
				game.inventory[i].owner = ""
				if Capacity.total(game._shared_commitments()) <= total:
					break
	if Capacity.total(game._capacity_commitments()) > total:
		game.active = ["sift"]
		game._ally_layout = {}
		game.owned_facilities[start] = true
		game.connected_facilities = {start:true}
		game.registered_base = start
		game.position = start
		game.underway = false
		game._reveal()
	commitments = game._shared_commitments()
	if Capacity.total(commitments) > total:
		return ERR_FILE_UNRECOGNIZED
	minimum = Capacity.minimum_budget(commitments)
	var free := total - Capacity.total(commitments)
	for category in ["storage","maintenance","facility"]:
		var old: Variant = game._budgets.get(category,game.data.get("initial_budgets",{}).get(category,0))
		var requested := int(old) if _range(old,0,2147483647) else 0
		if category == "storage":
			requested = maxi(requested,Capacity.storage_needed(game.data,game.reserve_count()))
		var extra := mini(free,maxi(0,requested-int(minimum[category])))
		minimum[category] += extra
		free -= extra
	minimum.storage += free
	game._budgets = minimum
	for unit in game.recruited:
		game._normalize(unit)
	return OK

static func _digest(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

static func _result(error: Error, game: Session = null) -> Dictionary:
	return {"game":game,"error":error}

static func _state(game: Session) -> Dictionary:
	var state := {}
	for key in _FIELDS:
		state[key] = game.get(key)
	return state

static func _random_states(game: Session) -> Dictionary:
	var states := {}
	for key in _RNGS:
		states[key] = game.get(key).state
	return states

static func _exact_keys(value: Dictionary, keys: Array) -> bool:
	return value.size() == keys.size() and value.has_all(keys)

static func _strings(value: Array, limit: int) -> bool:
	return value.size() <= limit and value.all(func(entry): return entry is String and entry.length() <= 4096)

static func _range(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high

static func _flag_set(value: Variant, valid_key: Callable) -> bool:
	if not value is Dictionary:
		return false
	for key in value:
		if not value[key] is bool or not value[key] or not valid_key.call(key):
			return false
	return true

static func _map_point(config: Dictionary, point: Variant) -> bool:
	if not point is Vector2i:
		return false
	return (point.y >= 0 and point.y < config.map.size() and point.x >= 0 \
		and point.x < config.map[point.y].length()) or config.get("campaign",{}).get("exterior_tiles",{}).has(point)

static func _valid_state(config: Dictionary, state: Dictionary) -> bool:
	var blocks: int = config.get("campaign",{}).get("blocks",[{}]).size()
	var max_level := 9999 # セーブの型制約。今の区画のレベル上限とは別。
	for key in _COUNTERS:
		if not _range(state[key],0 if key != "_fork_reward_cycle" else -1,2147483647):
			return false
	if not state.seed is int or not state.underway is bool \
			or not _range(state.campaign_stage,0,4) or not _range(state._furthest_block,1,blocks) \
			or not _range(state.compute_held,0,int(config.compute.max_amount)) or state._fork_reward_cycle > state.cycles:
		return false
	if not _map_point(config,state.position) or not _map_point(config,state.registered_base):
		return false
	var coordinate := func(point): return point is Vector2i
	for key in _TILES:
		if not _flag_set(state[key],coordinate):
			return false
	for key in _COLLECTIONS:
		if key == "_read_block_intros":
			if not _flag_set(state[key],func(index): return _range(index,1,blocks)):
				return false
		elif not _flag_set(state[key],func(entry): return entry is String and not entry.is_empty() and entry.length() <= 128):
			return false
	if not _valid_roster(config,state,max_level):
		return false
	if not state._ally_layout is Dictionary or (not state._ally_layout.is_empty() \
			and not Formation.valid_ally_layout(state.active,state._ally_layout)):
		return false
	if not _valid_inventory(config,state) or not _valid_intake(state.compute_intake,state.cycles):
		return false
	return true

static func _restore_defeated_forms(raw: Variant, defeated: Dictionary) -> Dictionary:
	var records := {}
	if not raw is Dictionary:
		return records
	var attributes: Array = Modules.ATTRIBUTES.keys() + Modules.STATUS_NAMES.keys()
	for key in raw:
		if not defeated.has(key) or not raw[key] is Array:
			continue
		var forms: Array = []
		for form in raw[key]:
			if not form is Dictionary:
				continue
			var shape: Dictionary = form.duplicate()
			shape.erase("active") # 旧版で保存した被付与状態は形の識別には使わない。
			var intrusion: Variant = shape.get("intrusion",false)
			shape.erase("intrusion")
			if not intrusion is bool or not _exact_keys(shape,["offense","defense","armored","actions","firmware","limit"]):
				continue
			if not form.armored is bool or not form.firmware is bool or not form.limit is bool or not _range(form.actions,1,3):
				continue
			if not _ordered_form_glyphs(form.offense,attributes) or not _ordered_form_glyphs(form.defense,attributes):
				continue
			if intrusion:
				shape.intrusion = true
			if not forms.has(shape):
				forms.append(shape)
		if not forms.is_empty():
			records[key] = forms
	return records

static func _ordered_form_glyphs(glyphs: Variant, allowed: Array) -> bool:
	if not glyphs is Array or glyphs.size() > allowed.size():
		return false
	var previous := -1
	for glyph in glyphs:
		var index := allowed.find(glyph)
		if index <= previous:
			return false
		previous = index
	return true

static func _normalize_clusters(config: Dictionary, state: Dictionary) -> void:
	if not _range(state._cluster_index,0,Session.CLUSTER_LIMIT-1):
		state._cluster_index = 0
	var slots := {}
	if state._cluster_slots is Dictionary:
		var inventory_ids := {}
		for instance in state.inventory:
			inventory_ids[instance.id] = true
		for index in state._cluster_slots:
			var slot: Variant = state._cluster_slots[index]
			if _range(index,0,Session.CLUSTER_LIMIT-1) and index != state._cluster_index \
					and _valid_cluster(config,state.recruited,inventory_ids,slot):
				slots[index] = slot
	state._cluster_slots = slots

static func _valid_cluster(config: Dictionary, roster: Array, ids: Dictionary, slot: Variant) -> bool:
	if not slot is Dictionary or not _exact_keys(slot,["budget","active","layout","owners","protocols","triggers"]):
		return false
	if not slot.budget is Dictionary or not _exact_keys(slot.budget,Capacity.CATEGORIES) \
			or not slot.budget.values().all(func(value): return _range(value,0,2147483647)):
		return false
	if not slot.active is Array or slot.active.is_empty() or slot.active.size() > int(config.max_party) \
			or not slot.active.all(func(unit): return unit is String and unit in roster):
		return false
	if not slot.layout is Dictionary or not Formation.valid_ally_layout(slot.active,slot.layout) or not slot.owners is Dictionary:
		return false
	for id in slot.owners:
		if not _range(id,1,2147483647) or not ids.has(id) or slot.owners[id] not in slot.active:
			return false
	for field in ["protocols","triggers"]:
		if not slot[field] is Dictionary:
			return false
		for unit in slot[field]:
			if unit not in roster or not _valid_lines(slot[field][unit],"target" if field == "protocols" else "condition"):
				return false
	return true

static func _valid_roster(config: Dictionary, state: Dictionary, max_level: int) -> bool:
	if not state.recruited is Array or not state.active is Array or state.recruited.is_empty() or state.active.is_empty():
		return false
	if state.active.size() > int(config.max_party) or not state.recruited.has("sift"):
		return false
	var seen := {}
	for key in state.recruited:
		if not key is String or not config.characters.has(key) or seen.has(key):
			return false
		seen[key] = true
	seen.clear()
	for key in state.active:
		if not key is String or not state.recruited.has(key) or seen.has(key):
			return false
		seen[key] = true
	for field in ["hp","_levels","_experience","protocols","triggers"]:
		if not state[field] is Dictionary or not _exact_keys(state[field],state.recruited):
			return false
	for key in state.recruited:
		if not _range(state.hp[key],0,2147483647) or not _range(state._levels[key],1,max_level) \
				or not _range(state._experience[key],0,2147483647):
			return false
		if not _valid_lines(state.protocols[key],"target") or not _valid_lines(state.triggers[key],"condition"):
			return false
	return true

static func _valid_lines(lines: Variant, subject: String) -> bool:
	if not lines is Array or lines.size() > 1024:
		return false
	for line in lines:
		if not line is Dictionary or not _exact_keys(line,[subject,"action"]):
			return false
		for entry in line.values():
			if not entry is String or entry.is_empty() or entry.length() > 128:
				return false
		if subject == "target" and not Targets.definitions().has(Targets.key_for(line.target)):
			return false
	return true

static func _valid_inventory(config: Dictionary, state: Dictionary) -> bool:
	if not state.inventory is Array:
		return false
	var seen := {}
	var valid_fields := ["id","key","owner","fusion_count","fusion_effect","fusion_gains"]
	for instance in state.inventory:
		if not instance is Dictionary or not instance.has_all(["id","key","owner"]) \
				or instance.keys().any(func(key): return key not in valid_fields):
			return false
		if not _range(instance.id,1,state._id) or seen.has(instance.id) \
				or not instance.key is String or not config.items.has(instance.key) or not instance.owner is String:
			return false
		seen[instance.id] = true
		if not instance.owner.is_empty() and instance.owner not in state.recruited:
			return false
		if instance.has("fusion_count"):
			var cap: int = config.get("fusion",{}).get("energy_costs",[]).size()
			if not _range(instance.fusion_count,1,cap) or not instance.get("fusion_gains") is Dictionary:
				return false
			for key in instance.fusion_gains:
				if key not in ["value","amount","skill_power_bonus","effect_bonus"] \
						or not _range(instance.fusion_gains[key],-2147483647,2147483647):
					return false
			if instance.has("fusion_effect") and (not instance.fusion_effect is String or instance.fusion_effect.length() > 128):
				return false
		elif instance.has("fusion_effect") or instance.has("fusion_gains"):
			return false
	return true

static func _valid_intake(intake: Variant, cycles: int) -> bool:
	if not intake is Dictionary:
		return false
	if intake.is_empty():
		return true
	var keys := ["cycle","invested","goal","lost"]
	if intake.has("waived"):
		keys.append("waived")
		if not intake.waived is bool:
			return false
	return _exact_keys(intake,keys) and _range(intake.cycle,1,cycles) \
		and _range(intake.invested,0,2147483647) and _range(intake.goal,1,2147483647) \
		and intake.lost is Array and _strings(intake.lost,1024)
