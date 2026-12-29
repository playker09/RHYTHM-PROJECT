class_name PadCap
extends Control
## 전용 컨트롤러의 버튼/노브 그림. 버튼 = 검은 사각 테두리 + 투명한 덮개 테 + 흰 면 (실물과 같은 모양). 키 안내와 설정 화면의 원반이 같이 쓴다.

const KNOB := "KNOB"                 # what 에 버튼 글자 대신 쓴다
const SIZE := 32.0

const HOUSING := Color("0c0c12")
const HOUSING_EDGE := Color(1.0, 1.0, 1.0, 0.3)
const RIM := Color("5d6072")         # 투명 덮개의 옆면
const RIM_EDGE := Color("c9cde0")
const FACE_TOP := Color("ffffff")
const FACE_LOW := Color("d5d8f0")

var _what: String = ""
var _lit: bool = true

## lit = false: 이 화면에서 쓰지 않는 버튼 (자리만 보여 준다)
func _init(what: String, lit: bool = true) -> void:
	_what = what
	_lit = lit
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(SIZE + (22.0 if what == KNOB else 0.0), SIZE)

func _draw() -> void:
	if _what == KNOB:
		draw_knob(self, size * 0.5, SIZE * 0.45)
	else:
		draw_button(self, Rect2((size - Vector2(SIZE, SIZE)) * 0.5, Vector2(SIZE, SIZE)), _what, _lit)

static func draw_button(ci: CanvasItem, r: Rect2, letter: String, lit: bool = true) -> void:
	var u: float = r.size.x / SIZE
	var dim: float = 1.0 if lit else 0.0
	_box(ci, r, HOUSING, Color(HOUSING_EDGE, lerpf(0.16, HOUSING_EDGE.a, dim)), 3.0 * u)
	_box(ci, r.grow(-3.5 * u), RIM.lerp(HOUSING, 0.0 if lit else 0.75), RIM_EDGE.lerp(HOUSING, 0.0 if lit else 0.75), 2.0 * u)
	var f: Rect2 = r.grow(-6.0 * u)
	var top: Color = FACE_TOP.lerp(HOUSING, 0.0 if lit else 0.78)
	var low: Color = FACE_LOW.lerp(HOUSING, 0.0 if lit else 0.84)
	ci.draw_polygon(PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)]), PackedColorArray([top, top, low, low]))
	var font: Font = Ui.font(true, 700)
	var px: int = roundi(16.0 * u)
	ci.draw_string(font, Vector2(r.position.x, r.get_center().y + px * 0.36), letter, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, Ui.INK if lit else Ui.TEXT_3)

## 위에서 본 노브 + 양쪽 꺾쇠 (좌우로 돌린다)
static func draw_knob(ci: CanvasItem, c: Vector2, r: float, lit: bool = true) -> void:
	var a: float = 1.0 if lit else 0.35
	ci.draw_circle(c, r, HOUSING, true, -1.0, true)
	ci.draw_arc(c, r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.45 * a), maxf(r * 0.07, 1.0), true)
	ci.draw_arc(c, r * 0.68, 0.0, TAU, 48, Color(RIM_EDGE, 0.55 * a), maxf(r * 0.06, 1.0), true)
	var d := Vector2.from_angle(-PI * 0.5 + 0.5)
	ci.draw_line(c + d * r * 0.2, c + d * r * 0.86, Color(FACE_TOP, a), maxf(r * 0.16, 2.0), true)
	for side: float in [-1.0, 1.0]:
		var p := c + Vector2(side * r * 1.5, 0.0)
		ci.draw_polyline(PackedVector2Array([p + Vector2(-side, -1.6) * r * 0.2, p + Vector2(side * r * 0.12, 0.0), p + Vector2(-side, 1.6) * r * 0.2]), Color(Ui.TEXT, 0.85 * a), maxf(r * 0.11, 1.5), true)

static func _box(ci: CanvasItem, r: Rect2, fill: Color, edge: Color, corner: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(maxi(1, roundi(r.size.x / 40.0)))
	sb.set_corner_radius_all(roundi(corner))
	ci.draw_style_box(sb, r)
