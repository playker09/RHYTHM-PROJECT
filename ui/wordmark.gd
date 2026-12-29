class_name Wordmark
extends Control
## 타이틀 글자. 폰트가 아니라 코드로 그린 전용 글자꼴이다: 굵기가 고른 획, 획이 만나는 곳의 가는 틈,
## 가로획 자리에는 판정선의 마름모(H 는 가는 선 위에). O 는 일식처럼 완전한 원. 색은 셰이더(ui/shaders/wordmark.gdshader)가 칠한다:
## 일식 빛을 받은 위쪽은 희고, 큰 원의 경계 아래는 달그림자에 잠긴다.
## GLYPHS 에 없는 글자가 있으면 can_draw() 가 false 다 (그때는 Ui.d 라벨을 쓴다).

const GLYPHS := {"R": 0.70, "H": 0.80, "Y": 0.80, "T": 0.72, "M": 1.00,
	"S": 0.64, "E": 0.62, "C": 0.84, "O": 1.00, "N": 0.82, "D": 0.84, "A": 0.92, " ": 0.60}      # 글자 폭 (높이 = 1)
const KERN := {"TA": -0.14, "AC": -0.07, "CO": -0.04, "ON": 0.02}      # 사이가 벌어지거나 붙어 보이는 짝 (높이의 배수)
const STEM := 0.118                  # 세로획
const BAR := 0.105                   # 가로획
const GAP := 0.032                   # 획이 만나는 곳의 틈
const LINE := 0.024                  # H 의 가는 선 (판정선)
const GEM := 0.112                   # H 의 마름모 (절반 크기)
const GEM_A := 0.10                  # A 의 마름모. 두 획 사이가 좁아 선 없이 마름모만 둔다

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

## 글자 전체의 폭 (px)
static func width_of(s: String, height: float, track: float) -> float:
	var w: float = track * (s.length() - 1)
	for i in s.length():
		w += float(GLYPHS[s[i]]) + float(KERN.get(s.substr(i, 2), 0.0))
	return w * height

func _draw() -> void:
	_pen = Vector2((size.x - width_of(text, cap_height, tracking)) * 0.5, 0.0)
	for i in text.length():
		_glyph(text[i])
		_pen.x += (float(GLYPHS[text[i]]) + float(KERN.get(text.substr(i, 2), 0.0)) + tracking) * cap_height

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
			_arc(Vector2(0.38, 0.30), Vector2(0.30, 0.30), -90.0, 90.0)
			_fill([Vector2(0.28, 0.60 + GAP), Vector2(0.43, 0.60 + GAP), Vector2(w, 1.0), Vector2(w - 0.15, 1.0)])

		"S":
			_rect(0.276, 0.0, w - 0.03, BAR)
			_arc(Vector2(0.276, 0.276), Vector2(0.276, 0.276), -90.0, -270.0)
			_rect(0.276, 0.5 - BAR * 0.5, w - 0.276, 0.5 + BAR * 0.5)
			_arc(Vector2(w - 0.276, 0.724), Vector2(0.276, 0.276), -90.0, 90.0)
			_rect(0.03, 1.0 - BAR, w - 0.276, 1.0)
		"E":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(STEM + GAP, 0.0, w, BAR)
			_rect(STEM + GAP, 0.5 - BAR * 0.5, w - 0.08, 0.5 + BAR * 0.5)
			_rect(STEM + GAP, 1.0 - BAR, w, 1.0)
		"C":
			_arc(Vector2(0.5, 0.5), Vector2(0.5, 0.5), -48.0, -312.0)
		"O":
			_arc(Vector2(0.5, 0.5), Vector2(0.5, 0.5), -90.0, 90.0)
			_arc(Vector2(0.5, 0.5), Vector2(0.5, 0.5), 90.0, 270.0)
		"N":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(w - STEM, 0.0, w, 1.0)
			_fill([Vector2(STEM + 0.045, 0.0), Vector2(STEM + 0.18, 0.0), Vector2(w - STEM - 0.045, 1.0), Vector2(w - STEM - 0.18, 1.0)])
		"D":
			_rect(0.0, 0.0, STEM, 1.0)
			_rect(STEM + GAP, 0.0, w - 0.5, BAR)
			_rect(STEM + GAP, 1.0 - BAR, w - 0.5, 1.0)
			_arc(Vector2(w - 0.5, 0.5), Vector2(0.5, 0.5), -90.0, 90.0)
		"A":
			_fill([Vector2(0.0, 1.0), Vector2(mid - 0.065, 0.0), Vector2(mid + 0.065, 0.0), Vector2(w, 1.0),
				Vector2(w - 0.135, 1.0), Vector2(mid, 0.178), Vector2(0.135, 1.0)])
			_fill([Vector2(mid, 0.74 - GEM_A), Vector2(mid + GEM_A, 0.74), Vector2(mid, 0.74 + GEM_A), Vector2(mid - GEM_A, 0.74)])

func _rect(x0: float, y0: float, x1: float, y1: float) -> void:
	_fill([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])

## 둥근 획 (각도는 도, 0 = 오른쪽, 90 = 아래). 옆은 세로획, 위아래는 가로획 굵기다
func _arc(c: Vector2, r: Vector2, from: float, to: float) -> void:
	const N := 40
	var pts: Array[Vector2] = []
	for i in N + 1:
		pts.append(c + Vector2.from_angle(deg_to_rad(lerpf(from, to, float(i) / N))) * r)
	for i in N + 1:
		pts.append(c + Vector2.from_angle(deg_to_rad(lerpf(to, from, float(i) / N))) * (r - Vector2(STEM, BAR)))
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
