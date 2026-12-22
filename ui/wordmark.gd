class_name Wordmark
extends Control
## 타이틀 글자. 폰트가 아니라 코드로 그린 전용 글자꼴이다: 끝이 벌어지는 칼날 같은 세로획 + 실처럼 가는 가로획(회랑의 기둥과 아치),
## R 의 고리는 초승달(일식). 위의 일식에서 빛을 받아 위는 밝고 아래로 갈수록 왼쪽 보라 / 오른쪽 자홍으로 물든다.
## GLYPHS 에 없는 글자가 있으면 can_draw() 가 false 다 (그때는 Ui.d 라벨을 쓴다).

const GLYPHS := {"R": 0.74, "H": 0.80, "Y": 0.80, "T": 0.76, "M": 1.02}      # 글자 폭 (높이 = 1)
const STEM := 0.115                  # 굵은 획
const HAIR := 0.034                  # 가는 획
const FLARE := 0.055                 # 획 끝이 벌어지는 정도

var smooth: bool = true              # 가장자리를 다듬는다. 반투명하게 쓸 때(물에 비친 글자)는 겹쳐 보이므로 끈다
var text: String = ""
var cap_height: float = 100.0
var tracking: float = 0.3:           # 글자 사이 (높이의 배수)
	set(v):
		tracking = v
		queue_redraw()

var _pen: Vector2                    # 지금 그리는 글자의 왼쪽 위

static func can_draw(s: String) -> bool:
	for c in s:
		if not GLYPHS.has(c):
			return false
	return s != ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var w: float = tracking * (text.length() - 1)
	for c in text:
		w += float(GLYPHS[c])
	_pen = Vector2((size.x - w * cap_height) * 0.5, 0.0)
	for c in text:
		_glyph(c)
		_pen.x += (float(GLYPHS[c]) + tracking) * cap_height

func _glyph(c: String) -> void:
	match c:
		"H":
			_stroke(Vector2(0.12, 0.0), Vector2(0.12, 1.0), STEM)
			_stroke(Vector2(0.68, 0.0), Vector2(0.68, 1.0), STEM)
			_bar(0.12, 0.68, 0.47)
		"T":
			_stroke(Vector2(0.38, 0.0), Vector2(0.38, 1.0), STEM)
			_bar(0.03, 0.73, HAIR * 0.5)
			# 가로획 양 끝에서 아래로 떨어지는 쐐기
			_fill([Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.018, 0.2)])
			_fill([Vector2(0.76, 0.0), Vector2(0.67, 0.0), Vector2(0.742, 0.2)])
		"Y":
			_stroke(Vector2(0.10, 0.0), Vector2(0.41, 0.56), STEM, 1.0, 0.0)
			_stroke(Vector2(0.72, 0.0), Vector2(0.42, 0.56), HAIR, 1.0, 0.0)
			_stroke(Vector2(0.41, 0.5), Vector2(0.41, 1.0), STEM, 0.0, 1.0)
		"M":
			_stroke(Vector2(0.10, 0.0), Vector2(0.10, 1.0), HAIR)
			_stroke(Vector2(0.13, 0.0), Vector2(0.50, 0.9), STEM, 0.0, 0.0)
			_stroke(Vector2(0.86, 0.0), Vector2(0.50, 0.9), HAIR, 0.0, 0.0)
			_stroke(Vector2(0.88, 0.0), Vector2(0.88, 1.0), STEM)
		"R":
			_stroke(Vector2(0.12, 0.0), Vector2(0.12, 1.0), STEM)
			_crescent(Vector2(0.14, 0.275), Vector2(0.45, 0.275), Vector2(0.315, 0.245))
			_stroke(Vector2(0.30, 0.53), Vector2(0.64, 1.0), STEM, 0.0, 1.0)

## 획 하나. 양 끝은 수평으로 잘리고 flare 만큼 벌어진다 (0 = 안 벌어짐)
func _stroke(a: Vector2, b: Vector2, width: float, flare_a: float = 1.0, flare_b: float = 1.0) -> void:
	const N := 14
	var left: Array[Vector2] = []
	var right: Array[Vector2] = []
	for i in N + 1:
		var t: float = float(i) / N
		var k: float = pow(maxf(1.0 - t * 2.0, 0.0), 3.5) * flare_a + pow(maxf(t * 2.0 - 1.0, 0.0), 3.5) * flare_b
		var half: float = width * 0.5 + FLARE * k
		var c: Vector2 = a.lerp(b, t)
		left.append(c - Vector2(half, 0.0))
		right.append(c + Vector2(half, 0.0))
	right.reverse()
	left.append_array(right)
	_fill(left)

func _bar(x0: float, x1: float, y: float) -> void:
	_fill([Vector2(x0, y - HAIR * 0.5), Vector2(x1, y - HAIR * 0.5), Vector2(x1, y + HAIR * 0.5), Vector2(x0, y + HAIR * 0.5)])

func _crescent(c: Vector2, outer: Vector2, inner: Vector2) -> void:
	const N := 32
	var pts: Array[Vector2] = []
	for i in N + 1:
		var a: float = -PI * 0.5 + PI * i / N
		pts.append(c + Vector2(cos(a), sin(a)) * outer)
	for i in N + 1:
		var a: float = PI * 0.5 - PI * i / N
		pts.append(c + Vector2(cos(a), sin(a)) * inner)
	_fill(pts)

func _fill(unit: Array[Vector2]) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for p in unit:
		var q: Vector2 = _pen + p * cap_height
		pts.append(q)
		cols.append(_light(q))
	draw_polygon(pts, cols)
	if not smooth:
		return
	# 폴리곤은 가장자리가 계단져 보이므로 같은 색의 부드러운 선을 덧그린다
	pts.append(pts[0])
	cols.append(cols[0])
	draw_polyline_colors(pts, cols, 1.0, true)

func _light(p: Vector2) -> Color:
	var side: Color = Color(0.56, 0.50, 1.0).lerp(Color(1.0, 0.45, 0.72), clampf((p.x / maxf(size.x, 1.0) - 0.5) * 2.2 + 0.5, 0.0, 1.0))
	var top: Color = Color(1.0, 0.96, 1.0).lerp(side, 0.12)
	return top.lerp(side.darkened(0.12), smoothstep(0.1, 1.0, p.y / cap_height))
