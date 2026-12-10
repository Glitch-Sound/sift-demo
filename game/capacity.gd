extends RefCounted
## 総容量の種別と配分を、調整データの検証とセッションで共有する。

# 中・外周の時計回りと、凡例・内訳で使う順序。
const Locale := preload("res://game/localization.gd")
const CATEGORIES := ["maintenance","storage","facility"]
const MODULE_KINDS := ["stat","gear","skill","slots","triggers"]
const MODULE_USES := ["slots","triggers","unassigned"]
const KINDS := ["maintenance","stat","gear","storage","facility","skill","slots","triggers"]
const GEAR_SLOTS := 2
const LABELS := {
	"maintenance":"エネルギー","modules":"モジュール","stat":"ステータス","gear":"ギア","slots":"プロトコル",
	"triggers":"トリガー","storage":"ストレージ","facility":"ネットワーク","skill":"スキル",
	"unassigned":"未配分","stored":"保管","remaining":"残量","spent":"消費","connected":"接続","empty":"空き",
}

## 出撃中のユニット、装備とノード接続から、8種類それぞれの総容量負担を返す。
static func distribute(data: Dictionary, active: Array, inventory: Array, facility_cost: int) -> Dictionary:
	var amounts := {}
	for kind in KINDS:
		amounts[kind] = 0
	amounts.facility = facility_cost
	for key in active:
		var character: Dictionary = data.characters[key]
		amounts.stat += int(character.cost)
		amounts.skill += int(character.skill_cost)
	for instance in inventory:
		if not instance.owner.is_empty():
			var item: Dictionary = data.items[instance.key]
			amounts[item.kind] += int(item.cost)
	return amounts

## 種別の配分合計を返す。
static func total(amounts: Dictionary) -> int:
	var used := 0
	for amount in amounts.values():
		used += int(amount)
	return used

## 現在の容量負担を用途別に合計する。
static func category_total(amounts: Dictionary, category: String) -> int:
	if category != "modules":
		return int(amounts.get(category,0))
	var used := 0
	for kind in MODULE_KINDS:
		used += int(amounts.get(kind,0))
	return used

## 現在の投入を収める用途別の最小配分を返す。
static func minimum_budget(amounts: Dictionary) -> Dictionary:
	var budget := {}
	for category in CATEGORIES:
		budget[category] = category_total(amounts,category)
	budget.storage += category_total(amounts,"modules")
	return budget

## 必須の配分を保ったまま、未割当分をストレージへ割り当てる。
static func fill_budget(budget: Dictionary, limit: int) -> Dictionary:
	var filled := budget.duplicate()
	filled.storage += maxi(0,limit-total(filled))
	return filled

## 初期配分を返す。古い設定では装備と予備品を収める配分を作る。
static func initial_budget(data: Dictionary, amounts: Dictionary, reserves: int) -> Dictionary:
	if data.has("initial_budgets"):
		return data.initial_budgets.duplicate()
	var required := amounts.duplicate()
	required.maintenance += int(data.get("initial_maintenance_allocation",0))
	required.storage = maxi(storage_needed(data,reserves),int(data.get("initial_storage_allocation",0)))
	return fill_budget(minimum_budget(required),int(data.capacity))

## 全額配分と用途別の下限を満たすなら空文字、それ以外は理由を返す。
static func budget_issue(limit: int, budget: Dictionary, amounts: Dictionary) -> String:
	if budget.size() != CATEGORIES.size():
		return Locale.text("3用途の配分を指定する")
	for key in CATEGORIES:
		if not _valid_amount(budget.get(key),limit):
			return Locale.text("%s予算は0〜%dの整数で指定する") % [Locale.text(LABELS[key]),limit]
	var split_issue := _split_issue(Locale.text("総容量"),total(budget),limit)
	if not split_issue.is_empty():
		return split_issue
	for category in CATEGORIES:
		var issue := category_issue(budget,amounts,category)
		if not issue.is_empty():
			return issue
	return ""

static func _split_issue(title: String, assigned: int, limit: int) -> String:
	if assigned < limit:
		return Locale.text("%sに %d 未配分（配分 %d / %d）") % [title,limit-assigned,assigned,limit]
	if assigned > limit:
		return Locale.text("%sを %d 超過（配分 %d / %d）") % [title,assigned-limit,assigned,limit]
	return ""


## カテゴリ内に追加の投入 extra が収まるなら空文字、それ以外は理由を返す。
static func category_issue(budget: Dictionary, amounts: Dictionary, category: String, extra := 0) -> String:
	var needed := category_total(amounts,category) + extra
	if category == "storage":
		needed += category_total(amounts,"modules")
	var available := int(budget[category])
	return _shortage(Locale.text("%s予算") % Locale.text(LABELS[category]),needed,available) if needed > available else ""

static func _valid_amount(value: Variant, limit: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= limit and value == floor(value)

static func _shortage(title: String, needed: int, available: int) -> String:
	return Locale.text("%sが %d 不足（必要 %d / 予算 %d）") % [title,needed-available,needed,available]

## ストレージ予算に対応する保管枠数を返す。
static func storage_limit(data: Dictionary, budget: int) -> int:
	return int(data.base_storage) + budget * int(data.storage_per_capacity)

## 現在の予備品を保持するのに必要な最小のストレージ予算を返す。
static func storage_needed(data: Dictionary, reserves: int) -> int:
	return maxi(0,ceili(float(reserves-int(data.base_storage))/int(data.storage_per_capacity)))

## 空き容量を共有し、既存の採用と保管を優先して表示用の境界を決める。
static func module_share(storage: int, equipped: int, stored: int) -> int:
	return clampi(floori(storage*0.5),equipped,maxi(equipped,storage-stored))

## 実数ラベルとは別に、用途ごとに親と子の図形面積を容量単位で揃える。
static func tree(budget: Dictionary, energy: Array, storage: Dictionary, modules: Dictionary, connected: int) -> Dictionary:
	var energy_budget := int(budget.maintenance)
	var energy_remaining := energy_budget * clampf(float(energy[0])/int(energy[1]),0.0,1.0) if int(energy[1]) > 0 else 0.0
	var energy_spent := clampi(int(energy[1])-int(energy[0]),0,maxi(0,int(energy[1])))
	var storage_budget := int(budget.storage)
	var module_budget := int(storage.modules)
	var stock := int(storage.stock)
	var facility_budget := int(budget.facility)
	var module_branches := []
	for kind in MODULE_USES:
		var amount := int(modules.get(kind,0))
		module_branches.append(_branch(kind,amount,amount))
	module_branches.append(_branch("module_free",module_budget-total(modules)))
	return _branch("total",total(budget),total(budget),[
		_branch("maintenance",energy_budget,energy_budget,[
			_branch("remaining",energy_remaining,int(energy[0]),[],"%d / %d" % energy),
			_branch("spent",energy_budget-energy_remaining,energy_spent),
		]),
		_branch("storage",storage_budget,storage_budget,[
			_branch("modules",module_budget,total(modules),module_branches,"%d / %d" % [total(modules),module_budget]),
			_branch("stored",stock,int(storage.count),[],"%d / %d" % [storage.count,storage.limit]),
			_branch("storage_free",storage_budget-module_budget-stock),
		]),
		_branch("facility",facility_budget,facility_budget,[
			_branch("connected",connected,connected,[],"%d / %d" % [connected,facility_budget]),
			_branch("facility_free",facility_budget-connected),
		]),
	])

static func _branch(id: String, units: float, value := -1, children := [], reading := "") -> Dictionary:
	var kind := "empty" if id.ends_with("_free") else id
	return {"id":id,"kind":kind,"units":units,"value":value,"children":children,
		"title":Locale.text(LABELS.get(kind,"リソース総量")),"reading":reading}

## 総容量の先頭から中周の境界までの整数容量。
static func boundary_offset(budget: Dictionary, index: int) -> int:
	var offset := 0
	for category_index in range(index+1):
		offset += int(budget[CATEGORIES[category_index]])
	return offset

## 予算と下限を保ち、境界の両側の用途間で整数容量を振り替える。
static func move_boundary(budget: Dictionary, minimum: Dictionary, index: int, target: int) -> void:
	var left: String = CATEGORIES[index]
	var right: String = CATEGORIES[index+1]
	var requested := target-boundary_offset(budget,index)
	var change := clampi(requested,int(minimum[left])-int(budget[left]),int(budget[right])-int(minimum[right]))
	budget[left] += change
	budget[right] -= change
