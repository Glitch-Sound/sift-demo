extends Control
## 既存の回路を作る折れ線の上に、細い光を描く表示専用の層。

const REDRAW_INTERVAL := 1.0/24.0
const TAIL_PARTS := 6
var paths: Array = []
var _distances: Array[PackedFloat32Array] = []
var _inks: Array = []
var _period := 6.4
var _offset := 0.0
var _elapsed := 0.0
var _initialized := false
var _tick := 0.0

func _init() -> void:
	name = "CircuitPulse"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

## 座標はこの層の内側。period は光が一本の経路を通る周期(秒)。
func set_geometry(routes: Array, colors: Array, period: float, offset: float) -> void:
	paths = routes
	_inks = colors
	_period = period
	_offset = offset
	_distances.clear()
	for path: PackedVector2Array in paths:
		var cumulative := PackedFloat32Array([0.0])
		for i in range(1,path.size()):
			cumulative.append(cumulative[-1] + path[i-1].distance_to(path[i]))
		_distances.append(cumulative)
	_initialized = true
	_elapsed = float(Time.get_ticks_msec())*0.001
	queue_redraw()

## seconds の時点で線上に描く短い区間を返す。折れ目をまたぐ区間は元の辺ごとに切る。
func segments_at(seconds: float) -> Array:
	var result := []
	for i in paths.size():
		var path: PackedVector2Array = paths[i]
		var cumulative := _distances[i]
		var total := float(cumulative[-1])
		if total < 1.0:
			continue
		var tail := clampf(total*0.16,7.0,32.0)
		var progress := fposmod(seconds/_period + _offset + float(i)*0.34,1.0)
		var head := progress*(total+tail)
		for j in TAIL_PARTS:
			var part_start := head-tail + tail*float(j)/TAIL_PARTS
			var part_end := part_start+tail/TAIL_PARTS
			var ink: Color = _inks[i]
			ink.a = pow(float(j+1)/TAIL_PARTS,1.8)*0.78
			for k in range(1,cumulative.size()):
				var p := maxf(part_start,cumulative[k-1])
				var q := minf(part_end,cumulative[k])
				if q-p < 0.01:
					continue
				var edge := cumulative[k]-cumulative[k-1]
				result.append({"from":path[k-1].lerp(path[k],(p-cumulative[k-1])/edge),
					"to":path[k-1].lerp(path[k],(q-cumulative[k-1])/edge),"ink":ink})
	return result

func _process(delta: float) -> void:
	_tick += delta
	if _initialized and _tick >= REDRAW_INTERVAL:
		_tick = fposmod(_tick,REDRAW_INTERVAL)
		# 画面を再描画するたびに光が始点へ戻らないよう、共有の実時間を使う。
		_elapsed = float(Time.get_ticks_msec())*0.001
		queue_redraw()

func _draw() -> void:
	for part: Dictionary in segments_at(_elapsed):
		var ink: Color = part.ink
		draw_line(part.from,part.to,Color(ink,ink.a*0.20),3.1,true)
		draw_line(part.from,part.to,ink,1.25,true)
