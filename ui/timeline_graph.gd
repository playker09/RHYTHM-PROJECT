class_name TimelineGraph
extends Control
## 곡 전체를 가로축으로 하는 그래프. 기본은 막대(노트 밀도), silhouette 이면 이어진 면(파형).
## 선택이 바뀌면 높이가 부드럽게 바뀐다.

const SILHOUETTE_DONE := Color(0.82, 0.84, 0.9)
const SILHOUETTE_REST := Color(0.5, 0.51, 0.57)

var silhouette: bool = false
var color_a: Color = Ui.VIOLET
var color_b: Color = Ui.MAGENTA
var playhead: float = -1.0     # 0~1, 음수면 숨김
var _target := PackedFloat32Array()
var _shown := PackedFloat32Array()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_data(values: PackedFloat32Array) -> void:
	_target = values
	if _shown.size() != values.size():
		_shown = PackedFloat32Array()
		_shown.resize(values.size())

func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-delta * 12.0)
	for i in _shown.size():
		_shown[i] = lerpf(_shown[i], _target[i], k)
	queue_redraw()

func _draw() -> void:
	var n: int = _shown.size()
	if n == 0:
		return
	if silhouette:
		_draw_silhouette(n)
	else:
		_draw_bars(n)
	draw_line(Vector2(0.0, size.y), Vector2(size.x, size.y), Color(1, 1, 1, 0.16), 1.0)
	if playhead >= 0.0:
		var x: float = playhead * size.x
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), Ui.TEXT, 1.2, true)

## 가는 기둥. 위 끝만 또렷하고 아래로 갈수록 어둠에 묻힌다
func _draw_bars(n: int) -> void:
	var w: float = size.x / n
	for i in n:
		var u: float = float(i) / maxf(n - 1, 1)
		var col: Color = color_a.lerp(color_b, u)
		col.a = 1.0 if playhead < 0.0 or u <= playhead else 0.45
		var h: float = maxf(_shown[i] * size.y, 1.0)
		var x0: float = i * w + w * 0.2
		var x1: float = (i + 1) * w - w * 0.2
		_column(x0, x1, h, h, Color(col, col.a * 0.75), Color(col, col.a * 0.08))
		draw_line(Vector2(x0, size.y - h), Vector2(x1, size.y - h), col.lightened(0.25), 1.5, true)

## 산등성이처럼 이어진 면. 값과 값 사이를 곧은 선으로 잇는다
func _draw_silhouette(n: int) -> void:
	if n < 2:
		return
	var w: float = size.x / (n - 1)
	var line := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n:
		var u: float = float(i) / (n - 1)
		var col: Color = SILHOUETTE_DONE if playhead < 0.0 or u <= playhead else SILHOUETTE_REST
		var h: float = maxf(_shown[i] * size.y, 1.0)
		line.append(Vector2(i * w, size.y - h))
		cols.append(Color(col, 0.9))
		if i > 0:
			# 진하기가 높이에만 비례해야 이웃한 조각 사이에 줄무늬가 안 생긴다
			var h0: float = size.y - line[i - 1].y
			draw_polygon(PackedVector2Array([line[i - 1], line[i], Vector2(i * w, size.y), Vector2((i - 1) * w, size.y)]),
				PackedColorArray([Color(col, 0.42 * h0 / size.y), Color(col, 0.42 * h / size.y), Color(col, 0.0), Color(col, 0.0)]))
	draw_polyline_colors(line, cols, 1.2, true)

func _column(x0: float, x1: float, h0: float, h1: float, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(x0, size.y - h0), Vector2(x1, size.y - h1), Vector2(x1, size.y), Vector2(x0, size.y)]),
		PackedColorArray([top, top, bottom, bottom]))
