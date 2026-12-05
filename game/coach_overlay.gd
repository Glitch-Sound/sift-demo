extends Control
## 対象の周囲を暗くし、対象を覆わない位置に案内カードを置く。

const SHADE := Color(0.02,0.02,0.02,0.79)
const INSET := 20.0
const GAP := 18.0
const CARD_WIDTH := 452.0

var _targets: Array[Control]
var _resolve_targets: Callable
var _card_width: float
var _outline: Color
var _hole := Rect2()
var _card: Control

## 強調対象、共通の枠色と案内カードの幅を受け取る。作り直される対象は現行の取得処理を使う。
func _init(targets: Array[Control], outline: Color, card_width := CARD_WIDTH, resolve_targets := Callable()) -> void:
	_targets = targets
	_resolve_targets = resolve_targets
	_outline = outline
	_card_width = card_width
	mouse_filter = Control.MOUSE_FILTER_STOP
	name = "CoachOverlay"

## 案内カードを受け取り、強調領域のそばに配置する。
func attach_card(card: Control) -> void:
	_card = card
	_sync()

## 強調領域をグローバル座標で返す。
func highlight_rect() -> Rect2:
	return Rect2(global_position+_hole.position,_hole.size)

func _process(_delta: float) -> void:
	if is_instance_valid(_card):
		_sync()

func _sync() -> void:
	var bounds := Rect2()
	var targets: Array[Control] = _resolve_targets.call() if _resolve_targets.is_valid() else _targets
	for target in targets:
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		var rect := target.get_global_rect()
		if rect.has_area():
			bounds = bounds.merge(rect) if bounds.has_area() else rect
	var hole := Rect2(bounds.position-global_position,bounds.size).grow(7.0).intersection(Rect2(Vector2.ZERO,size)) if bounds.has_area() else Rect2()
	if hole != _hole:
		_hole = hole
		queue_redraw()
	var width := maxf(0.0,minf(_card_width,size.x-INSET*2.0))
	var desired := Vector2(width,_card.get_combined_minimum_size().y)
	_card.size = desired
	_card.position = _place_card(_card.size)

func _place_card(card_size: Vector2) -> Vector2:
	var limit := (size-card_size-Vector2.ONE*INSET).max(Vector2.ONE*INSET)
	var guide := _hole.get_center()-card_size*0.5
	var candidates := [
		Vector2(_hole.end.x+GAP,guide.y),
		Vector2(_hole.position.x-card_size.x-GAP,guide.y),
		Vector2(guide.x,_hole.end.y+GAP),
		Vector2(guide.x,_hole.position.y-card_size.y-GAP)
	]
	for candidate: Vector2 in candidates:
		var fitted := candidate.clamp(Vector2.ONE*INSET,limit)
		if not Rect2(fitted,card_size).intersects(_hole.grow(GAP-1.0)):
			return fitted.round()
	return Vector2(guide.x,limit.y).clamp(Vector2.ONE*INSET,limit).round()

func _draw() -> void:
	if not _hole.has_area():
		draw_rect(Rect2(Vector2.ZERO,size),SHADE)
		return
	var left := _hole.position.x
	var top := _hole.position.y
	var right := _hole.end.x
	var bottom := _hole.end.y
	draw_rect(Rect2(0,0,size.x,top),SHADE)
	draw_rect(Rect2(0,bottom,size.x,size.y-bottom),SHADE)
	draw_rect(Rect2(0,top,left,_hole.size.y),SHADE)
	draw_rect(Rect2(right,top,size.x-right,_hole.size.y),SHADE)
	draw_rect(_hole,_outline,false,2.0)
