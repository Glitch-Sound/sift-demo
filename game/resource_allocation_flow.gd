extends Control
## 総容量、用途、内訳の間で同じ容量を比較できるサンキー図を表示する。

const CapacityRing := preload("res://game/capacity_ring.gd")
const Locale := preload("res://game/localization.gd")

const DISPLAY_SCALE := 0.88
const TEXT_SCALE := 0.93
const FLOW_HEIGHT := 26.0
const CHART_HEIGHT := 218.0
const LABEL_SIZE := 14
const PORTRAIT_SCALE := 2.6
const TOTAL_COLOR := Color("#aeb4bc")
const FREE_INK := Color("#a3aab3")
const FREE_BAND := Color("#30343d")
const SHARED_FREE := "shared_free"
const CURVE_STEPS := 64

var _caption: Label
var _reading: Label
var _labels := {}
var _tree := {}
var _scale := DISPLAY_SCALE
var _bands: Array[Dictionary] = []
var _mesh := ArrayMesh.new()

func _init() -> void:
	name = "BudgetAllocationFlow"
	custom_minimum_size.y = CHART_HEIGHT*_scale
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = _add_label("AllocationCaption",Locale.text("リソース総量"),TOTAL_COLOR)
	_reading = _add_label("AllocationTotal","",TOTAL_COLOR)
	_reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	resized.connect(_layout)

## 縦画面の縮小を補い、図の高さと文字を拡大する。
func fit_portrait(portrait: bool) -> void:
	var orientation_scale := PORTRAIT_SCALE if portrait else 1.0
	_scale = DISPLAY_SCALE*orientation_scale
	custom_minimum_size.y = (CHART_HEIGHT+36.0 if portrait else CHART_HEIGHT)*_scale
	for label in get_children():
		var preferred := 24 if label == _reading else LABEL_SIZE
		label.add_theme_font_size_override("font_size",roundi(preferred*TEXT_SCALE*orientation_scale))
	_layout()

## 帯は配分容量で描き、ラベルにはゲーム内の整数の実値を表示する。
func set_allocation(tree: Dictionary) -> void:
	_tree = tree
	_reading.text = str(tree.value)
	_update_labels(tree,0)
	if not _labels.has(SHARED_FREE):
		_labels[SHARED_FREE] = _label_pair("Detail",SHARED_FREE,Locale.text("空き"),FREE_INK)
	_layout()

func _update_labels(branch: Dictionary, depth: int) -> void:
	if depth > 0 and branch.kind != "empty":
		var id: String = branch.id
		if not _labels.has(id):
			_labels[id] = _label_pair("Allocation" if depth == 1 else "Detail",id,branch.title,_color(branch,depth))
		var pair: Array = _labels[id]
		pair[1].text = str(branch.value) if int(branch.value) >= 0 else ""
		for label in pair:
			label.visible = branch.kind != "empty" or float(branch.units) > 0.0
	for child in branch.children:
		_update_labels(child,depth+1)

func bands() -> Array[Dictionary]:
	return _bands

func _color(branch: Dictionary, depth: int) -> Color:
	return FREE_INK if branch.kind == "empty" else CapacityRing.PALETTES[depth][branch.kind]

func _label_pair(prefix: String, key: String, title: String, ink: Color) -> Array:
	var value := _add_label(prefix+"Value_"+key,"",ink)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return [_add_label(prefix+"Name_"+key,title,ink),value]

func _add_label(id: String, text: String, ink: Color) -> Label:
	var label := Label.new()
	label.name = id
	label.text = text
	label.add_theme_font_size_override("font_size",roundi(LABEL_SIZE*TEXT_SCALE*_scale/DISPLAY_SCALE))
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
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

func _position_pair(pair: Array, at: Vector2, metrics: Vector3, gap: float, stacked: bool) -> void:
	if stacked:
		var width := maxf(metrics.x,metrics.y)
		pair[0].position = at-Vector2(0,metrics.z*0.5)
		pair[0].size = Vector2(width,metrics.z)
		pair[1].position = at+Vector2(0,metrics.z*0.5)
		pair[1].size = Vector2(width,metrics.z)
		return
	pair[0].position = at
	pair[0].size = Vector2(metrics.x,metrics.z)
	pair[1].position = at+Vector2(metrics.x+gap,0.0)
	pair[1].size = Vector2(metrics.y,metrics.z)

func _layout() -> void:
	if _tree.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return
	var columns := [[],[],[],[]]
	var empty_units := _collect_column(_tree,0,columns)
	columns[3].append({"id":SHARED_FREE,"kind":"empty","units":empty_units})
	_labels[SHARED_FREE][0].visible = empty_units > 0.0
	var metrics: Array[Vector3] = [Vector3.ZERO]
	for depth in range(1,columns.size()):
		var labels := {}
		for branch in columns[depth]:
			labels[branch.id] = _labels[branch.id]
		metrics.append(_column_size(labels))
	var gap := 4.0*_scale
	_caption.reset_size()
	_reading.reset_size()
	var source := maxf(_caption.size.x,_reading.size.x)
	_reading.size.x = source
	var widths: Array[float] = [source]
	var minimum := source
	for depth in range(1,columns.size()):
		var metric := metrics[depth]
		minimum += metric.x+gap+metric.y
	var stacked := size.x-minimum < 54.0*_scale
	var sum := source
	for depth in range(1,columns.size()):
		var metric := metrics[depth]
		var width := maxf(metric.x,metric.y) if stacked else metric.x+gap+metric.y
		widths.append(width)
		sum += width
	var spacing := maxf(0.0,(size.x-sum)/3.0)
	var endpoint_gap := minf(gap,spacing*0.2)
	var span := FLOW_HEIGHT*_scale
	var unit := span/maxf(1.0,float(_tree.units))
	var left := 0.0
	var points := {}
	for depth in columns.size():
		var branches: Array = columns[depth]
		var share := 0.0
		for branch in branches:
			share += float(branch.units)
		var top := (size.y-share*unit)/branches.size()
		var cursor := top*0.5
		for branch in branches:
			var thickness := float(branch.units)*unit
			var metric := metrics[depth]
			var label_y := cursor+(thickness-metric.z)*0.5
			if depth == 0:
				_caption.position = Vector2(0,cursor-(_caption.size.y+_reading.size.y-span)*0.5)
				_reading.position = _caption.position+Vector2(0,_caption.size.y)
			else:
				_position_pair(_labels[branch.id],Vector2(left,label_y),metric,gap,stacked)
			points[branch.id] = {"left":Vector2(left-endpoint_gap,cursor),"right":Vector2(left+widths[depth]+endpoint_gap,cursor)}
			cursor += thickness+top
		left += float(widths[depth])+spacing
	_bands.clear()
	_connect_branches(_tree,0,points,unit,[0.0])
	_build_mesh()
	queue_redraw()

func _collect_column(branch: Dictionary, depth: int, columns: Array) -> float:
	if branch.kind == "empty":
		return float(branch.units)
	columns[depth].append(branch)
	var empty_units := 0.0
	for child in branch.children:
		empty_units += _collect_column(child,depth+1,columns)
	return empty_units

func _connect_branches(branch: Dictionary, depth: int, points: Dictionary, unit: float, free_offset: Array) -> void:
	var start: Vector2 = points[branch.id].right
	for child in branch.children:
		var units := float(child.units)
		var empty: bool = child.kind == "empty"
		if units > 0.0:
			var target: String = SHARED_FREE if empty else child.id
			var finish: Vector2 = points[target].left
			if empty:
				finish.y += float(free_offset[0])
				free_offset[0] += units*unit
			var from_ink := _color(branch,depth).lerp(FREE_BAND,0.62) if empty else _color(branch,depth)
			var to_ink := FREE_BAND if empty else _color(child,depth+1)
			_bands.append({"from":branch.id,"to":target,"units":units,"thickness":units*unit,"start":start,
				"finish":finish,"from_color":from_ink,"to_color":to_ink,"empty":empty})
			start.y += units*unit
		if not empty and not child.children.is_empty():
			_connect_branches(child,depth+1,points,unit,free_offset)

func _build_mesh() -> void:
	_mesh.clear_surfaces()
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for empty in [true,false]:
		for band: Dictionary in _bands:
			if band.empty == empty and band.finish.x > band.start.x:
				_tessellate(band,vertices,colors,indices)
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
	var width := float(band.thickness)
	var origin := vertices.size()
	for step in range(steps+1):
		var t := float(step)/steps
		var x := lerpf(band.start.x,band.finish.x,t)
		var center := lerpf(band.start.y,band.finish.y,smoothstep(0.0,1.0,t))
		var slope: float = (band.finish.y-band.start.y)/(band.finish.x-band.start.x)*6.0*t*(1.0-t)
		var edge := 0.8*_scale*sqrt(1.0+slope*slope)
		var color: Color = band.from_color.lerp(band.to_color,t)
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
