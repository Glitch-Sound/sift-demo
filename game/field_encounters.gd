extends RefCounted
## 本編の通常遭遇を脅威度と編成で抽選し、個体の行動を組み立てる。

const Modules := preload("res://game/combat_modules.gd")
const Locale := preload("res://game/localization.gd")
const Formation := preload("res://game/battle_formation.gd")
const INTRUSION_CHANCE := {2:10,3:15,4:20}
const TIERS := ["weak","middle","strong","extreme"]
const TITLES := {"weak":"弱","middle":"中","strong":"強","extreme":"極大"}
const STATUS_RATES := {"weak":18,"middle":26,"strong":38,"extreme":52}
const BASES := {"weak":["scout","runner"],"middle":["drone","scout","runner"],
	"strong":["warden","sentinel","patrol","scout","runner"],"extreme":["patrol"]}

static func configure(data: Dictionary, options: Variant) -> bool:
	if not options is Dictionary:
		return false
	var weights: Variant = options.get("weights")
	var rows: Variant = options.get("enemies")
	var patterns: Variant = options.get("patterns")
	var shared: Variant = options.get("shared_profiles",[])
	var stories: Variant = options.get("survivor_intros",{})
	if not shared is Array or not stories is Dictionary:
		return false
	if not weights is Array or weights.size() != TIERS.size() or not rows is Dictionary or not patterns is Dictionary:
		return false
	var total := 0
	for weight: Variant in weights:
		if not _integer(weight,1,100):
			return false
		total += int(weight)
	if total != 100:
		return false
	var profiles := {}
	var used_aliases := {}
	var pools := {}
	var max_sizes := {}
	for tier: String in TIERS:
		var entries: Variant = rows.get(tier)
		if not entries is Array or entries.is_empty():
			return false
		var pool := []
		var largest := Vector2i.ZERO
		for row: Variant in entries:
			if not row is Array or row.size() != 8:
				return false
			var key: Variant = row[0]
			var name: Variant = row[1]
			var base: Variant = row[2]
			var effects: Variant = row[5]
			var attack_bonus: Variant = row[6]
			var actions: Variant = row[7]
			if not key is String or not key.begins_with("field_") or data.enemies.has(key) \
					or not name is String or name.is_empty() or base not in BASES[tier] or not data.enemies.has(base) \
					or not Modules.ATTRIBUTES.has(row[3]) or not Modules.ATTRIBUTES.has(row[4]) \
					or not effects is Array or effects.size() > 2 or not effects.all(func(value): return Modules.EFFECTS.has(value)) \
					or effects.size() != ([0,1,2,2][TIERS.find(tier)]) or (effects.size() == 2 and effects[0] == effects[1]) \
					or not _integer(attack_bonus,-4,4) or not _integer(actions,1,([1,2,3,3][TIERS.find(tier)])):
				return false
			var enemy: Dictionary = data.enemies[base].duplicate(true)
			enemy.merge({"name":name,"field_base":base,"field_tier":tier,"attack_attribute":row[3],
				"armor_attribute":row[4],"attack":maxi(1,int(enemy.attack)+int(attack_bonus)),
				"field_tactics":_tactics(tier,effects,int(actions),int(attack_bonus)),"intro":Locale.text("廃墟をうろつく敵対個体") if enemy.get("machine",true) else options.get("survivor_intros",{}).get(key,enemy.intro),
				"trait":Locale.text(TITLES[tier])},true)
			if key in shared:
				if not enemy.get("machine",true):
					return false
				enemy.catalog_parent = base
				enemy.name = data.enemies[base].name
				used_aliases[key] = true
				profiles[base] = true
			if tier == "extreme":
				enemy.footprint = [6,5]
				enemy.hp = int(enemy.hp)*3
				enemy.attack += 10
				enemy.armor += 6
			data.enemies[key] = enemy
			pool.append(key)
			largest = largest.max(Formation.enemy_size(enemy))
		pools[tier] = pool
		max_sizes[tier] = largest
	if not shared.all(func(id): return id is String and used_aliases.has(id)):
		return false
	for profile: String in profiles:
		data.enemies[profile].catalog_has_variants = true
	for tier: String in TIERS:
		var choices: Variant = patterns.get(tier)
		if not choices is Array or choices.is_empty():
			return false
		for pattern: Variant in choices:
			if not pattern is Array or pattern.is_empty() or pattern.size() > (1 if tier == "extreme" else 2) or not pattern.has(tier):
				return false
			var footprint: Array[Vector2i] = []
			for band: Variant in pattern:
				if not band in TIERS or TIERS.find(band) > TIERS.find(tier):
					return false
				footprint.append(max_sizes[band])
			if Formation.enemy_layout(footprint).is_empty():
				return false
	data.field_encounters = {"weights":weights.duplicate(),"pools":pools,"patterns":patterns.duplicate(true)}
	return true

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and float(value) == floorf(float(value)) and value >= low and value <= high

## 通常戦の1個体だけを侵食。元の遭遇・戦闘抽選の乱数には触れない。
static func intrusion_index(block: int, size: int, rng: RandomNumberGenerator) -> int:
	var chance := int(INTRUSION_CHANCE.get(block,0))
	if size <= 0 or chance == 0 or rng.randi_range(1,100) > chance:
		return -1
	return rng.randi_range(0,size-1)

static func intrusion_stats(actor: Dictionary) -> void:
	for key: String in ["hp","attack","armor","speed","cyb"]:
		var percent: int = {"hp":25,"attack":15,"armor":10,"speed":10,"cyb":10}[key]
		var value := int(actor[key])
		actor[key] = value + maxi(1,roundi(value*percent/100.0))
	actor.max_hp = actor.hp
	actor.intrusion = true

static func draw(index: Dictionary, rng: RandomNumberGenerator, weights := []) -> Dictionary:
	var remaining := rng.randi_range(1,100)
	var tier := "extreme"
	for position in TIERS.size():
		remaining -= int(index.weights[position] if weights.is_empty() else weights[position])
		if remaining <= 0:
			tier = TIERS[position]
			break
	var choices: Array = index.patterns[tier]
	var pattern: Array = choices[rng.randi_range(0,choices.size()-1)]
	var group := []
	for band: String in pattern:
		var options: Array = index.pools[band]
		group.append(options[rng.randi_range(0,options.size()-1)])
	return {"tier":tier,"group":group}

static func _tactics(tier: String, effects: Array, actions: int, attack_bonus: int) -> Dictionary:
	var moves: Array = {
		"weak":["strike"],
		"middle":["strike","status"],
		"strong":["strike","status","pressure","guard"],
		"extreme":["dual","pressure","status","dual","guard"],
	}[tier]
	var extras := ["status" if tier == "middle" or attack_bonus < 0 else "pressure","guard" if attack_bonus <= 0 else "status"]
	return {"moves":moves,"effects":effects.duplicate(),"chance":int(STATUS_RATES[tier]),"repairs":0,
		"actions":actions,"extras":extras}

## 名前付きAIは1〜2回だけ回復を選べる。継承システムは既存の専用戦を維持する。
static func named(site: Dictionary, block: int) -> Dictionary:
	if site.is_empty() or site.get("kind","") not in ["relay","optional","probe","rematch","capstone","final"]:
		return {}
	var firmware: Dictionary = site.get("firmware",{})
	if site.kind == "final":
		return {"moves":["strike"],"effects":[],"chance":0,"firmware":firmware} if not firmware.is_empty() else {}
	var primary: String = site.get("attack_status","")
	if primary.is_empty():
		primary = ["delay","shock","virus","burn"][clampi(block,1,4)-1]
	var secondary: String = "shock" if primary != "shock" else "delay"
	var late: bool = site.kind in ["rematch","capstone","probe"]
	if int(site.get("stage",0)) == 1:
		return {"moves":["strike","status","strike","repair","strike"],"effects":[primary],"chance":22,
			"repairs":1,"repair_self":true,"repair_power":4,"firmware":firmware}
	return {"moves":["strike","status","repair","pressure","dual","repair","guard"] if late else ["strike","status","repair","pressure","guard"],
		"effects":[primary,secondary],"chance":38 if late else 28,"repairs":2 if late else 1,
		"actions":2 if site.kind in ["rematch","capstone"] else 1,"extras":["guard"],"firmware":firmware}

static func traits(tactics: Dictionary) -> String:
	var effects: Array = tactics.get("effects",[])
	var names: Array[String] = []
	for key: String in effects:
		names.append(Locale.text(Modules.STATUS_NAMES[key]))
	if int(tactics.get("repairs",0)) > 0:
		names.append(Locale.text("回復"))
	return "・".join(names)
