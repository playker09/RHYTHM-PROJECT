class_name MenuGlyphs
extends Control
## 메인 메뉴 원반 안의 그림. 게임의 조작과 설정을 실제 모양 그대로 작게 보여 준다. 움직임은 느리다.

enum Kind { CONTROLS, SPEED }

var kind: Kind = Kind.CONTROLS
var value: float = 1.0               # SPEED: 지금 배속
var low: float = 0.5                 # 설정에서 고를 수 있는 범위 (SettingsPanel 의 "speed")
var high: float = 4.0
var _t: float = 0.0
var _keys: Array[String] = []

func _init(k: Kind) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in GameConst.LANE_COUNT:
		var name_: String = str(i + 1)
		for ev in InputMap.action_get_events("lane_%d" % i):
			if ev is InputEventKey:
				name_ = (ev as InputEventKey).as_text_physical_keycode()
				break
		_keys.append(name_)

func _process(delta: float) -> void:
	_t += delta
	if kind == Kind.CONTROLS and is_visible_in_tree():
		queue_redraw()

func _draw() -> void:
	if kind == Kind.CONTROLS:
		_draw_controls()
	else:
		_draw_speed()

## 왼손 = 키 네 개가 차례로 눌린다 / 오른손 = 공중 선 위를 커서가 천천히 오간다
func _draw_controls() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5
	var air_y: float = c.y - r * 0.3
	var reach: float = r * 0.6
	var line := Color(0.82, 0.74, 1.0)
	draw_polyline_colors(PackedVector2Array([Vector2(c.x - r * 0.86, air_y), Vector2(c.x - reach * 0.5, air_y), Vector2(c.x + reach * 0.5, air_y), Vector2(c.x + r * 0.86, air_y)]),
		PackedColorArray([Color(line, 0.0), Color(line, 0.8), Color(line, 0.8), Color(line, 0.0)]), 1.2, true)
	for sd: float in [-1.0, 1.0]:
		draw_line(Vector2(c.x + sd * reach, air_y - 7.0), Vector2(c.x + sd * reach, air_y + 7.0), Color(line, 0.8), 1.2, true)
	var p := Vector2(c.x + sin(_t * 0.9) * reach * 0.8, air_y)
	for i in 6:
		draw_circle(p, 6.0 + i * 3.6, Color(0.6, 0.95, 1.0, 0.045), true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0)]), Color(0.92, 1.0, 1.0))
	# 키 패드: 게임처럼 위가 좁은 사다리꼴
	var f: Font = Ui.font(true, 600)
	var y0: float = c.y + r * 0.12
	var y1: float = c.y + r * 0.46
	var step: float = fposmod(_t * 0.8, 4.0)
	for i in 4:
		var press: float = clampf(1.0 - (step - i) * 1.4, 0.0, 1.0) if step >= i else 0.0
		var a0: float = (i - 2) * r * 0.29 + 3.0
		var a1: float = (i - 1) * r * 0.29 - 3.0
		var quad := PackedVector2Array([Vector2(c.x + a0, y0), Vector2(c.x + a1, y0), Vector2(c.x + a1 * 1.22, y1), Vector2(c.x + a0 * 1.22, y1)])
		var ice := Color(0.55, 0.9, 1.0)
		var top: Color = Color(0.2, 0.2, 0.46, 0.75).lerp(Color(ice, 0.75), press)
		var low_c := Color(top, top.a * 0.25)
		draw_polygon(quad, PackedColorArray([top, top, low_c, low_c]))
		draw_line(quad[0], quad[1], Color(0.62, 0.62, 1.0, 0.85).lerp(Color.WHITE, press), 1.4, true)
		var mid: Vector2 = (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
		draw_string(f, mid + Vector2(-30.0, 8.0), _keys[i], HORIZONTAL_ALIGNMENT_CENTER, 60.0, 21, Color(0.9, 0.92, 1.0, 0.85).lerp(Color.WHITE, press))

## 배속: 원반 가장자리의 눈금에서 지금 값까지 가는 호
func _draw_speed() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5 * 0.82
	var from: float = PI * 0.75
	var sweep: float = PI * 1.5
	var ticks: int = roundi((high - low) / 0.1)      # 눈금 하나 = 0.1, 긴 눈금 = 0.5
	for i in ticks + 1:
		var t: float = float(i) / ticks
		var d := Vector2.from_angle(from + sweep * t)
		var big: bool = i % 5 == 0
		draw_line(c + d * r, c + d * (r - (9.0 if big else 5.0)), Color(1, 1, 1, 0.5 if big else 0.22), 1.0, true)
	var k: float = clampf((value - low) / (high - low), 0.0, 1.0)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 49:
		var t: float = k * i / 48.0
		pts.append(c + Vector2.from_angle(from + sweep * t) * (r + 5.0))
		cols.append(Ui.VIOLET.lerp(Ui.MAGENTA, t))
	draw_polyline_colors(pts, cols, 2.0, true)
	var p: Vector2 = pts[pts.size() - 1]
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), Ui.TEXT)
	var f: Font = Ui.font(true, 600)
	draw_string(f, c + Vector2(-100.0, 22.0), "%.1f" % value, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 62, Ui.TEXT)
