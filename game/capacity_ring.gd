extends Control
## 総量、用途、使用の内訳とモジュールの内訳を描く。

const Locale := preload("res://game/localization.gd")
const Capacity := preload("res://game/capacity.gd")
enum Layer { INNER, MIDDLE, OUTER, MODULES }

const RADIUS_RATIOS := [0.673,0.742,0.811,0.88]
const STROKE_RATIO := 0.046
const SECTOR_GAP := 3.0
const CENTER_TEXT_WIDTH := 106.0
const PALETTES := [
	{"total":Color("#4c5055")},
	{"maintenance":Color("#a4b87c"),"storage":Color("#74ad98"),"facility":Color("#b9a56a")},
	{"remaining":Color("#d9ef9e"),"modules":Color("#a795ca"),"stored":Color("#78deb4"),"connected":Color("#e9cd79")},
	{"slots":Color("#ffc782"),"triggers":Color("#c0b6f4"),"unassigned":Color("#e8aedd")},
]

var _layers: Array = []
var _show_hover_hints: bool
var _reading: Label

func _init(tree: Dictionary, show_hover_hints := true) -> void:
	_show_hover_hints = show_hover_hints
	custom_minimum_size = Vector2(230,226)
	mouse_filter = Control.MOUSE_FILTER_PASS
	if _show_hover_hints:
		tooltip_text = Locale.text("内周: 総容量　中周: 用途別の配分\n外周: 使用状況とモジュールの内訳")
	_layers = _build_layers(tree)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation",2)
	center.add_child(lines)
	_add_center_label(lines,"CapacityTitle",Locale.text("リソース総量"),15,Color("#e9f2f0"))
	_reading = _add_center_label(lines,"CapacityReading",str(tree.value),31,Color("#e9f2f0"))
	resized.connect(queue_redraw)

func _build_layers(tree: Dictionary) -> Array:
	var layers := [[],[],[],[]]
	if float(tree.units) > 0.0:
		_add_branch(layers,tree,0,0.0,float(tree.units))
	return layers

func _add_branch(layers: Array, branch: Dictionary, depth: int, start: float, total: float) -> void:
	var finish := start+float(branch.units)
	if finish <= start:
		return
	var reading: String = branch.reading
	if reading.is_empty() and int(branch.value) >= 0:
		reading = str(branch.value)
	var hint: String = branch.title if reading.is_empty() else "%s %s" % [branch.title,reading]
	# サンキーでは「消費」と示す区間も、円では従来どおり着色しない。
	var kind: String = "empty" if branch.kind == "spent" else branch.kind
	layers[depth].append({"kind":kind,"id":branch.id,"start":start/total,"end":finish/total,"hint":hint})
	var next := start
	for child in branch.children:
		_add_branch(layers,child,depth+1,next,total)
		next += float(child.units)

func _add_center_label(parent: Control, key: String, text: String, preferred: int, color: Color) -> Label:
	var label := Label.new()
	label.name = key
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	_fit_center_label(label,text,preferred)
	return label

func _fit_center_label(label: Label, text: String, preferred: int) -> void:
	label.text = text
	var font := label.get_theme_font("font")
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,preferred).x
	var fitted := mini(preferred,maxi(1,floori(preferred * CENTER_TEXT_WIDTH / maxf(width,1.0))))
	label.add_theme_font_size_override("font_size",fitted)

## 枠を作り直さず編集中の予算、投入、最大量を描画へ反映する。
func refresh(tree: Dictionary) -> void:
	_layers = _build_layers(tree)
	_fit_center_label(_reading,str(tree.value),31)
	queue_redraw()

## 各層の扇を、1周を1とする区間で返す。
func sectors() -> Array:
	return _layers

func _get_tooltip(at_position: Vector2) -> String:
	if not _show_hover_hints:
		return ""
	var point := at_position - size * 0.5
	var radius := minf(size.x,size.y) * 0.5
	var turn := fposmod(point.angle() + PI * 0.5,TAU) / TAU
	for index in _layers.size():
		if absf(point.length() - radius * float(RADIUS_RATIOS[index])) > radius * 0.045:
			continue
		for sector in _layers[index]:
			if turn >= sector.start and turn < sector.end:
				return sector.hint
	return tooltip_text

func _draw() -> void:
	var radius := minf(size.x,size.y)*0.5
	var width := radius * STROKE_RATIO
	if radius <= 0.0:
		return
	for index in _layers.size():
		var ring_radius := radius * float(RADIUS_RATIOS[index])
		for sector in _layers[index]:
			if sector.kind == "empty":
				continue
			var color: Color = PALETTES[index][sector.kind]
			var span: float = sector.end - sector.start
			var gap := minf(SECTOR_GAP / (2.0 * TAU * ring_radius),span * 0.2) if span < 1.0 else 0.0
			var start: float = sector.start + gap
			var end: float = sector.end - gap
			_paint(start,end,ring_radius,width,color)

func _paint(start: float, end: float, radius: float, width: float, color: Color) -> void:
	if end <= start:
		return
	draw_arc(size*0.5,radius,TAU*start-PI*0.5,TAU*end-PI*0.5,
		maxi(2,ceili(144*(end-start))),color,width,true)
