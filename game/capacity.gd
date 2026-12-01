extends RefCounted
## 総容量の種別と配分を、調整データの検証とセッションで共有する。

# 中・外周の時計回りと、凡例・内訳で使う順序。
const GROUPS := {"hardware":["maintenance","components","storage","facility"],"software":["skill","tactical"]}
const ELEMENTS := {
	"maintenance":["maintenance"],"components":["stat","gear"],"storage":["storage"],"facility":["facility"],
	"skill":["skill"],"tactical":["slots","triggers"],
}
const KINDS := ["maintenance","stat","gear","storage","facility","skill","slots","triggers"]
const GEAR_SLOTS := 2
const LABELS := {
	"hardware":"HW","software":"SW","components":"コンポーネント","tactical":"タクティカル",
	"maintenance":"エネルギー","stat":"ステータス","gear":"ギア","slots":"プロトコル",
	"triggers":"トリガー","storage":"ストレージ","facility":"ベース","skill":"スキル",
}

## 走破開始時の二つの共通配分を返す。
static func initial(data: Dictionary) -> Dictionary:
	return {"maintenance":int(data.initial_maintenance_allocation),"storage":int(data.initial_storage_allocation)}

## 出撃義体、装備と共通配分と施設接続から、8種類それぞれの総容量負担を返す。
static func distribute(data: Dictionary, active: Array, inventory: Array, shared: Dictionary, facility_cost: int) -> Dictionary:
	var amounts := {}
	for kind in KINDS:
		amounts[kind] = int(shared.get(kind,0))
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

## エネルギーとストレージの投入が取り得る形か返す。
static func shared_valid(shared: Dictionary, limit: int) -> bool:
	return shared.size() == 2 and _valid_amount(shared.get("maintenance"),limit) and _valid_amount(shared.get("storage"),limit)

## 実際の投入先 kind に対応するカテゴリを返す。
static func category_for(kind: String) -> String:
	match kind:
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
	filled.hardware = int(filled.hardware) + maxi(0,limit-int(filled.hardware)-int(filled.software))
	filled.components = int(filled.components) + maxi(0,int(filled.hardware)-_category_budget_sum(filled,"hardware"))
	filled.tactical = int(filled.tactical) + maxi(0,int(filled.software)-_category_budget_sum(filled,"software"))
	return filled

## 初期設定の予算を独立した辞書で返す。予算のない設定は投入を収めてから残りを割り当てる。
static func initial_budget(data: Dictionary, amounts: Dictionary) -> Dictionary:
	if data.has("initial_budgets"):
		return data.initial_budgets.duplicate()
	return complete_legacy_budget(minimum_budget(amounts),int(data.capacity))

## 全額配分と投入の上限を満たすなら空文字、それ以外は理由を返す。
static func budget_issue(limit: int, budget: Dictionary, amounts: Dictionary) -> String:
	if budget.size() != GROUPS.size() + ELEMENTS.size():
		return "HW、SWと全カテゴリの予算を指定する。"
	for key in GROUPS.keys() + ELEMENTS.keys():
		if not _valid_amount(budget.get(key),limit):
			return "%s予算は0〜%dの整数で指定する。" % [LABELS[key],limit]
	var split_issue := _split_issue("総容量",int(budget.hardware)+int(budget.software),limit)
	if not split_issue.is_empty():
		return split_issue
	for group in GROUPS:
		split_issue = _split_issue(LABELS[group]+"予算",_category_budget_sum(budget,group),int(budget[group]))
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
		return "%sに %d 未配分。配分 %d / %d。" % [title,limit-assigned,assigned,limit]
	if assigned > limit:
		return "%sを %d 超過。配分 %d / %d。" % [title,assigned-limit,assigned,limit]
	return ""


## カテゴリ内に追加の投入 extra が収まるなら空文字、それ以外は理由を返す。
static func category_issue(budget: Dictionary, amounts: Dictionary, category: String, extra := 0) -> String:
	var needed := category_total(amounts,category) + extra
	var available := int(budget[category])
	return _shortage(LABELS[category]+"予算",needed,available) if needed > available else ""

static func _valid_amount(value: Variant, limit: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= limit and value == floor(value)

static func _shortage(title: String, needed: int, available: int) -> String:
	return "%sが %d 不足。必要 %d / 予算 %d。" % [title,needed-available,needed,available]

## 基礎と保管への容量配分から、保管できる個体数を返す。
static func storage_limit(data: Dictionary, allocation: int) -> int:
	return int(data.base_storage) + allocation * int(data.storage_per_capacity)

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
