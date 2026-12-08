extends RefCounted
## 総容量の種別と配分を、調整データの検証とセッションで共有する。

# 中・外周の時計回りと、凡例・内訳で使う順序。
const Locale := preload("res://game/localization.gd")
const GROUPS := {"hardware":["maintenance","components","storage","facility"],"software":["skill","tactical","addon"]}
const ELEMENTS := {
	"maintenance":["maintenance"],"components":["stat","gear"],"storage":["storage"],"facility":["facility"],
	"skill":["skill"],"tactical":["slots","triggers"],"addon":["addon"],
}
const KINDS := ["maintenance","stat","gear","storage","facility","skill","slots","triggers","addon"]
const GEAR_SLOTS := 2
const LABELS := {
	"hardware":"HW","software":"SW","components":"コンポーネント","tactical":"タクティカル",
	"maintenance":"エネルギー","stat":"ステータス","gear":"ギア","slots":"プロトコル",
	"triggers":"トリガー","storage":"ストレージ","facility":"ネットワーク","skill":"スキル","addon":"アドオン",
}

## 出撃中のユニット、装備とノード接続から、種別ごとの総容量負担を返す。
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
			var kind: String = "addon" if item.kind == "maintenance" else item.kind
			amounts[kind] += int(item.cost)
	return amounts

## 種別の配分合計を返す。
static func total(amounts: Dictionary) -> int:
	var used := 0
	for amount in amounts.values():
		used += int(amount)
	return used

## 実際の投入先 kind に対応するカテゴリを返す。
static func category_for(kind: String) -> String:
	match kind:
		"maintenance":
			return "addon"
		"stat","gear":
			return "components"
		"slots","triggers":
			return "tactical"
	return kind

## 1カテゴリの要素に投入した容量の合計を返す。
static func category_total(amounts: Dictionary, category: String) -> int:
	var used := 0
	for kind in ELEMENTS[category]:
		used += int(amounts[kind])
	return used

## 現在の投入だけを収める最小予算を返す。旧設定の開始時にも使う。
static func minimum_budget(amounts: Dictionary) -> Dictionary:
	var budget := {}
	for group in GROUPS:
		budget[group] = 0
		for category in GROUPS[group]:
			budget[category] = category_total(amounts,category)
			budget[group] += budget[category]
	return budget

## 旧設定の空きをコンポーネントとタクティカルに割り当てる。
static func complete_legacy_budget(budget: Dictionary, limit: int) -> Dictionary:
	var filled := budget.duplicate()
	filled.addon = int(filled.get("addon",0))
	filled.hardware = int(filled.hardware) + maxi(0,limit-int(filled.hardware)-int(filled.software))
	filled.components = int(filled.components) + maxi(0,int(filled.hardware)-_category_budget_sum(filled,"hardware"))
	filled.tactical = int(filled.tactical) + maxi(0,int(filled.software)-_category_budget_sum(filled,"software"))
	return filled

## 初期予算のない旧ファイルでは、既存装備と予備品が収まる予算を作る。
static func initial_budget(data: Dictionary, amounts: Dictionary, reserves: int) -> Dictionary:
	if data.has("initial_budgets"):
		var budget: Dictionary = data.initial_budgets.duplicate()
		if not budget.has("addon"):
			budget.addon = 0
		return budget
	var required := amounts.duplicate()
	required.maintenance += int(data.get("initial_maintenance_allocation",0))
	required.storage = maxi(storage_needed(data,reserves),int(data.get("initial_storage_allocation",0)))
	return complete_legacy_budget(minimum_budget(required),int(data.capacity))

## 全額配分と投入の上限を満たすなら空文字、それ以外は理由を返す。
static func budget_issue(limit: int, budget: Dictionary, amounts: Dictionary) -> String:
	if budget.size() != GROUPS.size() + ELEMENTS.size():
		return Locale.text("HW、SWと全カテゴリの予算を指定する")
	for key in GROUPS.keys() + ELEMENTS.keys():
		if not _valid_amount(budget.get(key),limit):
			return Locale.text("%s予算は0〜%dの整数で指定する") % [Locale.text(LABELS[key]),limit]
	var split_issue := _split_issue(Locale.text("総容量"),int(budget.hardware)+int(budget.software),limit)
	if not split_issue.is_empty():
		return split_issue
	for group in GROUPS:
		split_issue = _split_issue(LABELS[group]+Locale.text("予算"),_category_budget_sum(budget,group),int(budget[group]))
		if not split_issue.is_empty():
			return split_issue
	for category in ELEMENTS:
		var issue := category_issue(budget,amounts,category)
		if not issue.is_empty():
			return issue
	return ""

static func _category_budget_sum(budget: Dictionary, group: String) -> int:
	var sum := 0
	for category in GROUPS[group]:
		sum += int(budget[category])
	return sum

static func _split_issue(title: String, assigned: int, limit: int) -> String:
	if assigned < limit:
		return Locale.text("%sに %d 未配分（配分 %d / %d）") % [title,limit-assigned,assigned,limit]
	if assigned > limit:
		return Locale.text("%sを %d 超過（配分 %d / %d）") % [title,assigned-limit,assigned,limit]
	return ""


## カテゴリ内に追加の投入 extra が収まるなら空文字、それ以外は理由を返す。
static func category_issue(budget: Dictionary, amounts: Dictionary, category: String, extra := 0) -> String:
	var needed := category_total(amounts,category) + extra
	var available := int(budget[category])
	return _shortage(Locale.text(LABELS[category])+Locale.text("予算"),needed,available) if needed > available else ""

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

## アドオンへ移す前と同じ最大エネルギー増分を返す。
static func energy_cell_bonus(data: Dictionary, item: Dictionary) -> int:
	return int(item.value) - int(item.cost) * int(data.maintenance_per_capacity)

## 総容量の先頭から境界までの整数容量。空の group は内円のHW/SW境界。
static func boundary_offset(budget: Dictionary, group: String, index: int) -> int:
	if group.is_empty():
		return int(budget.hardware)
	var offset := int(budget.hardware) if group == "software" else 0
	for category_index in range(index+1):
		offset += int(budget[GROUPS[group][category_index]])
	return offset

## 境界を limit 内で動かす。budget は編集案、minimum は要素投入に必要な最小容量。
static func move_boundary(budget: Dictionary, minimum: Dictionary, limit: int, group: String, index: int, target: int) -> void:
	if group.is_empty():
		var hardware := clampi(target,int(minimum.hardware),limit-int(minimum.software))
		_resize_parent(budget,minimum,"hardware",hardware,"components")
		_resize_parent(budget,minimum,"software",limit-hardware,"tactical")
		return
	var left: String = GROUPS[group][index]
	var right: String = GROUPS[group][index+1]
	var requested := target-boundary_offset(budget,group,index)
	var change := clampi(requested,int(minimum[left])-int(budget[left]),int(budget[right])-int(minimum[right]))
	budget[left] = int(budget[left])+change
	budget[right] = int(budget[right])-change

static func _resize_parent(budget: Dictionary, minimum: Dictionary, group: String, target: int, fallback: String) -> void:
	var old_free := int(budget[group])-int(minimum[group])
	var new_free := target-int(minimum[group])
	budget[group] = target
	if old_free == 0:
		budget[fallback] = int(budget[fallback])+new_free
		return
	var accumulated := 0
	var previous := 0
	for category in GROUPS[group]:
		accumulated += int(budget[category])-int(minimum[category])
		var assigned := roundi(float(accumulated)*new_free/old_free)
		budget[category] = int(minimum[category])+assigned-previous
		previous = assigned
