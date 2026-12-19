extends RefCounted
## 報酬欄で指定された品の分類を候補に広げ、実際の品を抽選する。

## 構成済みのモジュールから、分類別と低容量版の候補を作る。
static func build(items: Dictionary, skills: Dictionary, low_cost: int) -> Dictionary:
	var groups := {}
	var by_item := {}
	for key: String in items:
		var item: Dictionary = items[key]
		var broad := str(item.get("kind",""))
		var narrow := str(item.get("catalog_family",broad))
		if item.has("weapon"):
			broad = "weapon"
			narrow = "weapon:"+str(item.weapon.attribute)
		elif item.has("armor_attribute"):
			broad = "armor"
			narrow = "armor:"+str(item.armor_attribute)
		elif item.kind in ["slots","triggers"]:
			broad = "memory"
			narrow = broad
		elif item.has("support"):
			broad = "skill"
			narrow = "support"
			if item.support.stat == "hate":
				narrow = "support:hate_up" if int(item.amount) > 0 else "support:hate_down"
		elif item.kind == "skill":
			narrow = "skill:"+str(skills.get(item.get("value",""),{}).get("effect",""))
		var labels: Array = [broad,"all"] if narrow == broad else [narrow,broad,"all"]
		for label: String in labels:
			var pool: Dictionary = groups.get_or_add(label,{"all":[],"low":[]})
			pool.all.append(key)
			if int(item.cost) <= low_cost:
				pool.low.append(key)
		by_item[key] = [narrow,broad]
	return {"groups":groups,"by_item":by_item}

## 設定上の分類を優先し、単独候補の分類では粒度を広げる。
static func pick(pools: Dictionary, hint: String, prefer_low: bool, any_group: bool, rng: RandomNumberGenerator) -> String:
	var labels: Array = [] if any_group else pools.by_item.get(hint,[])
	for label: String in labels + ["all"]:
		var pool: Dictionary = pools.groups[label]
		if prefer_low and pool.low.size() >= 2:
			return pool.low[rng.randi_range(0,pool.low.size()-1)]
		if pool.all.size() >= 2:
			return pool.all[rng.randi_range(0,pool.all.size()-1)]
	return hint

## 序盤の戦力を補う場所では、同属性で一定の攻撃がある候補から抽選する。
static func pick_weapon_power(pools: Dictionary, hint: String, items: Dictionary, minimum: int, rng: RandomNumberGenerator) -> String:
	var group: String = pools.by_item[hint][0]
	var candidates: Array = pools.groups[group].all.filter(func(key): return int(items[key].value) >= minimum)
	if candidates.size() < 2:
		return pick(pools,hint,false,false,rng)
	return candidates[rng.randi_range(0,candidates.size()-1)]
