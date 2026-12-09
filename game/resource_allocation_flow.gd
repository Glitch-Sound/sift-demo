extends Control
## 総容量、用途、内訳の間で同じ容量を比較できるサンキー図を表示する。

const Capacity := preload("res://game/capacity.gd")
const CapacityRing := preload("res://game/capacity_ring.gd")
const Locale := preload("res://game/localization.gd")

const DETAIL := {
	"remaining": "残量",
	"slots": "プロトコル",
	"triggers": "トリガー",
	"addon": "アドオン",
	"unassigned": "未配分",
	"stored": "保管",
	"connected": "接続分",
	"free": "空き",
}
const FREE_LABELS := {
	"maintenance": "エネ未充填",
	"modules": "モジュール",
	"storage": "ストレージ",
	"facility": "ネットワーク",
}
const UNIT_SCALE := 10
const DISPLAY_SCALE := 0.88
const TEXT_SCALE := 0.93
const FLOW_HEIGHT := 26.0
const CHART_HEIGHT := 218.0
const LABEL_SIZE := 14
const PORTRAIT_SCALE := 2.6
const TOTAL_COLOR := Color("#aeb4bc")
const FREE_COLOR := Color("#292d33")
const FREE_INK := Color("#a3aab3")
const CURVE_STEPS := 64

var _caption: Label
var _reading: Label
var _free_grid := GridContainer.new()
var _free_readings := {}
var _category_labels := {}
var _detail_labels := {}
var _courses := {}
var _detail_totals := {}
var _total := 0
var _scale := DISPLAY_SCALE
var _bands: Array[Dictionary] = []
var _nodes: Array[Dictionary] = []
var _mesh := ArrayMesh.new()

func _init() -> void:
	name = "BudgetAllocationFlow"
	custom_minimum_size.y = CHART_HEIGHT*_scale
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = _add_label("AllocationCaption",Locale.text("リソース総量"),TOTAL_COLOR)
	_reading = _add_label("AllocationTotal","",TOTAL_COLOR)
	for key: String in Capacity.CATEGORIES:
		_category_labels[key] = _label_pair("Allocation",key,Locale.text(Capacity.LABELS[key]),_category_color(key))
	for key: String in DETAIL:
		var ink := FREE_INK if key == "free" else _detail_color(key)
		_detail_labels[key] = _label_pair("Detail",key,Locale.text(DETAIL[key]),ink)
	_free_grid.name = "AllocationFreeReadings"
	_free_grid.columns = 2
	_free_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_free_grid)
	for key: String in Capacity.CATEGORIES:
		_free_readings[key] = _add_label("FreeReading_"+key,"",FREE_INK,_free_grid)
	_free_grid.minimum_size_changed.connect(_layout)
	resized.connect(_layout)

## 縦画面の縮小を補い、図の高さと文字を拡大する。
func fit_portrait(portrait: bool) -> void:
	var orientation_scale := PORTRAIT_SCALE if portrait else 1.0
	_scale = DISPLAY_SCALE*orientation_scale
	custom_minimum_size.y = CHART_HEIGHT*_scale
	_free_grid.add_theme_constant_override("h_separation",roundi(16.0*_scale))
	_free_grid.add_theme_constant_override("v_separation",roundi(2.0*_scale))
	for label in find_children("*","Label",true,false):
		var preferred := 24 if label == _reading else LABEL_SIZE
		label.add_theme_font_size_override("font_size",roundi(preferred*TEXT_SCALE*orientation_scale))
	_layout()

## 配分案の帯と、適用前の実際の残量・使用数を表示する。
func set_allocation(budget: Dictionary, total: int, energy: Array, storage: Array, modules: Dictionary,
		connected: int, actual_energy: int) -> void:
	_total = total*UNIT_SCALE
	_courses = {
		"maintenance": {"remaining":_usage_units(int(budget.maintenance),energy)},
		"modules": {},
		"storage": {"stored":_usage_units(int(budget.storage),storage)},
		"facility": {"connected":connected*UNIT_SCALE},
	}
	for key: String in Capacity.MODULE_USES:
		_courses.modules[key] = int(modules[key])*UNIT_SCALE
	_detail_totals.clear()
	for key: String in DETAIL:
		_detail_totals[key] = 0
	for key: String in Capacity.CATEGORIES:
		var portion := int(budget[key])*UNIT_SCALE
		_courses[key].free = portion-Capacity.total(_courses[key])
		for branch: String in _courses[key]:
			_detail_totals[branch] += int(_courses[key][branch])
		var values: Array = _category_labels[key]
		values[1].text = str(int(budget[key]))
	var actual := modules.merged({"remaining":actual_energy,"stored":int(storage[0]),"connected":connected})
	for key: String in DETAIL:
		var values: Array = _detail_labels[key]
		values[1].text = str(int(actual[key])) if actual.has(key) else ""
	var free := {
		"maintenance": int(energy[1])-int(energy[0]),
		"modules": int(budget.modules)-Capacity.total(modules),
		"storage": int(storage[1])-int(storage[0]),
		"facility": int(budget.facility)-connected,
	}
	for key: String in Capacity.CATEGORIES:
		_free_readings[key].text = "%s %d" % [Locale.text(FREE_LABELS[key]),maxi(0,int(free[key]))]
	_reading.text = str(total)
	_layout()

## 描画順、用途と内訳、容量の十分の一単位、太さと端点色を持つ帯を返す。
func bands() -> Array[Dictionary]:
	return _bands

func _usage_units(budget: int, reading: Array) -> int:
	var allocation := budget*UNIT_SCALE
	var maximum := int(reading[1])
	var current := clampi(int(reading[0]),0,maximum)
	if allocation <= 0 or current <= 0:
		return 0
	if current == maximum:
		return allocation
	return clampi(roundi(float(allocation)*current/maximum),1,allocation-1)

func _category_color(key: String) -> Color:
	return CapacityRing.PALETTES[CapacityRing.Layer.MIDDLE][key]

func _detail_color(key: String) -> Color:
	if key == "free":
		return FREE_COLOR
	var palette: Dictionary = CapacityRing.PALETTES[CapacityRing.Layer.OUTER]
	match key:
		"remaining": return palette.maintenance
		"stored": return palette.storage
		"connected": return palette.facility
	return palette[key]

func _label_pair(prefix: String, key: String, title: String, ink: Color) -> Array:
	var value := _add_label(prefix+"Value_"+key,"",ink)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return [_add_label(prefix+"Name_"+key,title,ink),value]

func _add_label(id: String, text: String, ink: Color, parent: Control = null) -> Label:
	var label := Label.new()
	label.name = id
	label.text = text
	label.add_theme_font_size_override("font_size",roundi(LABEL_SIZE*TEXT_SCALE))
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var host := parent if parent != null else self
	host.add_child(label)
	return label

func _column_size(labels: Dictionary) -> Vector3:
	var metrics := Vector3.ZERO
	for pair: Array in labels.values():
		var title: Vector2 = pair[0].get_minimum_size()
		var value: Vector2 = pair[1].get_minimum_size()
		metrics.x = maxf(metrics.x,title.x)
		metrics.y = maxf(metrics.y,value.x)
		metrics.z = maxf(metrics.z,maxf(title.y,value.y))
	return metrics

func _position_pair(pair: Array, at: Vector2, metrics: Vector3, gap: float) -> void:
	pair[0].position = at
	pair[0].size = Vector2(metrics.x,metrics.z)
	pair[1].position = at+Vector2(metrics.x+gap,0.0)
	pair[1].size = Vector2(metrics.y,metrics.z)

func _layout() -> void:
	if _courses.is_empty():
		return
	var gap := 7.0*_scale
	var plot_height := CHART_HEIGHT*_scale
	_free_grid.reset_size()
	_free_grid.position = Vector2(maxf(0.0,size.x-_free_grid.size.x),plot_height+gap)
	custom_minimum_size.y = _free_grid.position.y+_free_grid.size.y
	_caption.reset_size()
	_reading.reset_size()
	_caption.position = Vector2(0,(plot_height-_caption.size.y-_reading.size.y)*0.5)
	_reading.position = Vector2(0,_caption.position.y+_caption.size.y)
	var source := maxf(_caption.size.x,_reading.size.x)+gap*1.5

	var middle := _column_size(_category_labels)
	var detail := _column_size(_detail_labels)
	var right_label := size.x-detail.x-detail.y-gap
	var right := right_label-gap
	var middle_width := middle.x+middle.y+gap
	var middle_left := lerpf(source,right,0.48)-middle_width*0.5
	var middle_right := middle_left+middle_width

	var available := maxf(0.0,plot_height-2.0*_scale)
	# 文字を縮めて空いた高さは行間に残し、帯の太さを増やさない。
	var spare := available-(detail.z+_scale)*DETAIL.size()
	var span := clampf(spare,0.0,FLOW_HEIGHT*_scale)
	var row := (available-span)/DETAIL.size()
	var unit := span/maxi(1,_total)
	var source_y := (plot_height-span)*0.5
	var middle_gap := (plot_height-span)/Capacity.CATEGORIES.size()
	var middle_y := middle_gap
	var detail_y := _scale
	var destinations := {}
	_bands.clear()
	_nodes.clear()
	var source_color: Color = CapacityRing.PALETTES[CapacityRing.Layer.INNER].total
	if span > 0.0 and _total > 0:
		_nodes.append(_band("total","total",_total,unit,Vector2(source-3.0*_scale,source_y),
			Vector2(source,source_y),source_color,source_color))

	for key: String in DETAIL:
		var thickness := int(_detail_totals[key])*unit
		var center_y := detail_y+(row+thickness)*0.5
		destinations[key] = center_y-thickness*0.5
		_position_pair(_detail_labels[key],Vector2(right_label,center_y-detail.z*0.5),detail,gap)
		detail_y += row+thickness

	var used: Array[Dictionary] = []
	var free: Array[Dictionary] = []
	for key: String in Capacity.CATEGORIES:
		var units := Capacity.total(_courses[key])
		var color := _category_color(key)
		_position_pair(_category_labels[key],Vector2(middle_left,middle_y-middle.z-gap*0.5),middle,gap)
		if units > 0 and span > 0.0:
			var width := units*unit
			_bands.append(_band("total",key,units,unit,Vector2(source,source_y),Vector2(middle_left,middle_y),source_color,color))
			_nodes.append(_band(key,key,units,unit,Vector2(middle_left,middle_y),Vector2(middle_right,middle_y),color,color))
			_split_category(key,unit,Vector2(middle_right,middle_y),right,destinations,free,used)
			source_y += width
		middle_y += units*unit+middle_gap
	_bands = free+_bands+used
	_build_mesh()
	queue_redraw()

func _split_category(key: String, unit: float, source: Vector2, right: float, destinations: Dictionary,
		free: Array[Dictionary], used: Array[Dictionary]) -> void:
	var cursor := source
	for branch: String in _courses[key]:
		var units := int(_courses[key][branch])
		if units <= 0:
			continue
		var endpoint := Vector2(right,destinations[branch])
		var target := free if branch == "free" else used
		target.append(_band(key,branch,units,unit,cursor,endpoint,_category_color(key),_detail_color(branch)))
		cursor.y += units*unit
		destinations[branch] += units*unit

func _band(from: String, to: String, units: int, unit: float, start: Vector2, finish: Vector2,
		from_color: Color, to_color: Color) -> Dictionary:
	return {"from":from,"to":to,"units":units,"thickness":units*unit,"start":start,"finish":finish,
		"from_color":from_color,"to_color":to_color}

func _build_mesh() -> void:
	_mesh.clear_surfaces()
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for band: Dictionary in _bands:
		if band.finish.x > band.start.x:
			_tessellate(band,vertices,colors,indices)
	for node: Dictionary in _nodes:
		_tessellate(node,vertices,colors,indices,1)
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)

func _tessellate(band: Dictionary, vertices: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array, steps := CURVE_STEPS) -> void:
	var edge := 0.8*_scale
	var width := float(band.thickness)
	var origin := vertices.size()
	for step in range(steps+1):
		var t := float(step)/steps
		var x := lerpf(band.start.x,band.finish.x,t)
		var center := lerpf(band.start.y,band.finish.y,smoothstep(0.0,1.0,t))
		var blend := smoothstep(0.0,0.62,t) if band.to == "free" else t
		var color: Color = band.from_color.lerp(band.to_color,blend)
		var clear := Color(color,0.0)
		vertices.append_array(PackedVector2Array([Vector2(x,center-edge),Vector2(x,center),
			Vector2(x,center+width),Vector2(x,center+width+edge)]))
		colors.append_array(PackedColorArray([clear,color,color,clear]))
		if step == 0:
			continue
		var offset := origin+(step-1)*4
		for lane in range(3):
			var base := offset+lane
			indices.append_array(PackedInt32Array([base,base+4,base+1,base+1,base+4,base+5]))

func _draw() -> void:
	if _mesh.get_surface_count() > 0:
		draw_mesh(_mesh,null)
