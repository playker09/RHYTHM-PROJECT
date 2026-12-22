class_name Wordmark
extends Control
## 타이틀 글자. 폰트가 아니라 코드로 그린 전용 글자꼴이다: 굵기가 고른 획, 획이 만나는 곳의 가는 틈,
## H 의 가로획은 게임의 판정선처럼 가는 선 위의 마름모. 색은 셰이더(ui/shaders/wordmark.gdshader)가 칠한다:
## 일식 빛을 받은 위쪽은 희고, 큰 원의 경계 아래는 달그림자에 잠긴다.
## GLYPHS 에 없는 글자가 있으면 can_draw() 가 false 다 (그때는 Ui.d 라벨을 쓴다).

const GLYPHS := {"R": 0.70, "H": 0.80, "Y": 0.80, "T": 0.72, "M": 1.00}      # 글자 폭 (높이 = 1)
const STEM := 0.118                  # 세로획
const BAR := 0.105                   # 가로획
const GAP := 0.032                   # 획이 만나는 곳의 틈
const LINE := 0.024                  # H 의 가는 선 (판정선)
const GEM := 0.112                   # H 의 마름모 (절반 크기)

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
	var w: float = GLYPHS[c]
	var mid: float = w * 0.5
	match c:
		"H":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(w - STEM, 0.0, w, 1.0)
			_rect(STEM + GAP, 0.47 - LINE * 0.5, w - STEM - GAP, 0.47 + LINE * 0.5)
			_fill([Vector2(mid, 0.47 - GEM), Vector2(mid + GEM, 0.47), Vector2(mid, 0.47 + GEM), Vector2(mid - GEM, 0.47)])
		"T":
			_rect(0.0, 0.0, w, BAR)
			_rect(mid - STEM * 0.5, BAR + GAP, mid + STEM * 0.5, 1.0)
		"Y":
			_fill([Vector2(0.0, 0.0), Vector2(0.142, 0.0), Vector2(mid, 0.42), Vector2(w - 0.142, 0.0), Vector2(w, 0.0),
				Vector2(mid + STEM * 0.5, 0.56), Vector2(mid - STEM * 0.5, 0.56)])
			_rect(mid - STEM * 0.5, 0.56 + GAP, mid + STEM * 0.5, 1.0)
		"M":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(w - STEM, 0.0, w, 1.0)
			var a: float = STEM + 0.045
			_fill([Vector2(a, 0.0), Vector2(a + 0.12, 0.0), Vector2(mid, 0.47), Vector2(w - a - 0.12, 0.0), Vector2(w - a, 0.0), Vector2(mid, 0.70)])
		"R":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(STEM + GAP, 0.0, 0.38, BAR)
			_rect(STEM + GAP, 0.60 - BAR, 0.38, 0.60)
			_bowl(Vector2(0.38, 0.30), 0.30)
			_fill([Vector2(0.28, 0.60 + GAP), Vector2(0.43, 0.60 + GAP), Vector2(w, 1.0), Vector2(w - 0.15, 1.0)])

func _rect(x0: float, y0: float, x1: float, y1: float) -> void:
	_fill([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])

## R 의 둥근 부분 (오른쪽 반원)
func _bowl(c: Vector2, r: float) -> void:
	const N := 32
	var pts: Array[Vector2] = []
	for i in N + 1:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + PI * i / N) * r)
	for i in N + 1:
		pts.append(c + Vector2.from_angle(PI * 0.5 - PI * i / N) * Vector2(r - STEM, r - BAR))
	_fill(pts)

func _fill(unit: Array[Vector2]) -> void:
	var pts := PackedVector2Array()
	for p in unit:
		pts.append(_pen + p * cap_height)
	draw_colored_polygon(pts, Color.WHITE)
	if not smooth:
		return
	# 폴리곤은 가장자리가 계단져 보이므로 부드러운 선을 덧그린다
	pts.append(pts[0])
	draw_polyline(pts, Color.WHITE, 1.0, true)
