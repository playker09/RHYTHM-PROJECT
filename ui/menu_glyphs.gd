class_name MenuGlyphs
extends Control
## 메인 메뉴와 설정 화면의 원반 안 그림. 게임의 조작과 설정 값을 실제 모양 그대로 작게 보여 준다. 움직임은 느리다.

enum Kind { CONTROLS, SPEED, OFFSET, SENS, VOLUME, HIT, SCREEN, PAD, KEYS }

const WAIT_COLOR := Color("ffdb6b")

var kind: Kind = Kind.CONTROLS
var value: float = 1.0:              # 지금 설정 값 (SPEED 배속, OFFSET ms, SENS 배수, VOLUME/HIT 0~1, SCREEN 0/1)
	set(v):
		value = v
		queue_redraw()
var keys: Array[int] = []            # KEYS: 보여 줄 레인 키
var active: int = -1                 # KEYS: 새 키를 기다리는 레인 (-1 = 없음)
var presses := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])      # KEYS: 레인별 눌린 정도
var _t: float = 0.0
var _levels := PackedFloat32Array()  # VOLUME: 지금 나오는 소리의 크기 (오른쪽 끝이 방금)
var _next_level: float = 0.0
var _struck: float = -10.0           # HIT: 마지막으로 소리가 난 때

const LEVELS := 41
const LEVEL_STEP := 0.06            # 초

func _init(k: Kind) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys = LaneKeys.current()
	_levels.resize(LEVELS)

func _process(delta: float) -> void:
	_t += delta
	if kind == Kind.VOLUME and _t >= _next_level:
		_next_level = _t + LEVEL_STEP
		var peak: float = maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0))
		_levels.remove_at(0)
		_levels.append(clampf(db_to_linear(peak), 0.0, 1.0))
	if kind in [Kind.CONTROLS, Kind.SENS, Kind.VOLUME, Kind.HIT] and is_visible_in_tree():
		queue_redraw()

## HIT: 방금 타격음을 들려줬다
func strike() -> void:
	_struck = _t

func _draw() -> void:
	match kind:
		Kind.CONTROLS:
			_draw_controls()
		Kind.SPEED:
			_draw_dial(GameConst.HISPEED_MIN, GameConst.HISPEED_MAX, GameConst.HISPEED_STEP, 5)
			draw_string(Ui.font(true, 600), size * 0.5 + Vector2(-100.0, 22.0), "%.1f" % value, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 62, Ui.TEXT)
		Kind.VOLUME:
			_draw_dial(0.0, 1.0, 0.05, 5)
			_draw_levels()
		Kind.HIT:
			_draw_dial(0.0, 1.0, 0.05, 5)
			_draw_hit()
		Kind.OFFSET:
			_draw_offset()
		Kind.SENS:
			_draw_sens()
		Kind.SCREEN:
			_draw_screen()
		Kind.PAD:
			_draw_pad()
		Kind.KEYS:
			_draw_keys(size * 0.5 + Vector2(0.0, -size.y * 0.13), size.y * 0.5 * 1.22, presses)

func _diamond(p: Vector2, r: float, col: Color) -> void:
	Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), PackedColorArray([col]))

func _text(at: Vector2, s: String, col: Color = Ui.TEXT_2) -> void:
	draw_string(Ui.font(false, 500), at + Vector2(-60.0, 0.0), s, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, col)

## 양 끝이 어둠에 묻히는 가로선
func _axis(c: Vector2, half: float, col: Color) -> void:
	draw_polyline_colors(PackedVector2Array([c - Vector2(half, 0), c - Vector2(half * 0.6, 0), c + Vector2(half * 0.6, 0), c + Vector2(half, 0)]),
		PackedColorArray([Color(col, 0.0), col, col, Color(col, 0.0)]), 1.2, true)

## 싱크: 소리(가운데 고정)와 노트의 시간 차이. + 로 올릴수록 노트가 소리보다 앞(왼쪽)으로 간다
func _draw_offset() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5
	_axis(c, r * 0.86, Color(1, 1, 1, 0.45))
	for i in range(-4, 5):
		var x: float = c.x + i * r * 0.15
		draw_line(Vector2(x, c.y - 4.0), Vector2(x, c.y + 4.0), Color(1, 1, 1, 0.25), 1.0, true)
	draw_line(Vector2(c.x, c.y - r * 0.34), Vector2(c.x, c.y + r * 0.34), Color(1, 1, 1, 0.8), 1.4, true)
	_text(Vector2(c.x, c.y - r * 0.42), "소리")
	var p := Vector2(c.x - value / GameConst.OFFSET_MAX_MS * r * 0.6, c.y)
	if absf(p.x - c.x) > 0.5:
		draw_line(c, p, Color(NoteView.TAP_COLOR, 0.7), 2.0, true)
	_diamond(p, 8.0, NoteView.TAP_COLOR.lightened(0.4))
	_text(Vector2(p.x, c.y + r * 0.42 + 9.0), "노트", Color(NoteView.TAP_COLOR, 0.9))

## 음량: 지금 스피커로 나가는 소리의 크기가 왼쪽으로 흘러간다 (음량을 줄이면 같이 낮아진다)
func _draw_levels() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5
	var gap: float = r * 1.2 / (LEVELS - 1)
	for i in LEVELS:
		var k: float = float(i) / (LEVELS - 1)
		var h: float = maxf(_levels[i] * r * 0.75, 0.7)
		var x: float = c.x + (i - (LEVELS - 1) * 0.5) * gap
		var col := Color(Ui.VIOLET.lerp(Ui.MAGENTA, k).lightened(0.25), smoothstep(0.0, 0.3, k) * (1.0 - 0.6 * smoothstep(0.92, 1.0, k)))
		draw_line(Vector2(x, c.y - h), Vector2(x, c.y + h), col, 1.6, true)

## 타격음: 판정선에 놓인 노트에서 소리가 퍼져 나간다. 클수록 멀리 간다. 값을 바꿀 때마다(= 소리가 날 때마다) 한 번 울린다
func _draw_hit() -> void:
	var r: float = size.y * 0.5
	var c: Vector2 = size * 0.5 + Vector2(0.0, r * 0.12)
	var since: float = _t - _struck
	var ring: float = exp(-since * 3.0)
	_axis(c, r * 0.78, Color(1, 1, 1, 0.5))
	for i in 4:
		var far: float = (i + 1) / 4.0
		var a: float = clampf((value - far + 0.25) * 4.0, 0.0, 1.0)
		if a <= 0.0:
			break
		var wave: float = exp(-pow((since * 1.6 - far) * 5.0, 2.0)) if since < 2.0 else 0.0
		var col: Color = Ui.GOLD.lerp(Color.WHITE, wave * 0.5)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var w: float = r * (0.2 + far * 0.38)
		for j in 33:
			var t: float = j / 32.0 * PI
			pts.append(c + Vector2(-cos(t) * w, -sin(t) * w * 0.78))
			cols.append(Color(col, a * pow(sin(t), 1.2) * (0.62 - far * 0.32 + wave * 0.6)))
		draw_polyline_colors(pts, cols, 1.6, true)
	var half: float = r * 0.17
	var lift: float = r * 0.045
	var tap: Color = NoteView.TAP_COLOR.lerp(Color.WHITE, 0.35 + ring * 0.65)
	Ui.smooth_poly(self, PackedVector2Array([c + Vector2(-half * 0.88, -lift * 2.2), c + Vector2(half * 0.88, -lift * 2.2), c + Vector2(half, lift), c + Vector2(-half, lift)]),
		PackedColorArray([Color(tap, 0.55), Color(tap, 0.55), tap, tap]))

## 감도: 같은 마우스 움직임(위)에 커서(아래)가 얼마나 움직이는지
func _draw_sens() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5
	var move: float = sin(_t * 1.1) * r * 0.2
	var top := c - Vector2(0.0, r * 0.22)
	var low_ := c + Vector2(0.0, r * 0.3)
	_axis(top, r * 0.5, Color(1, 1, 1, 0.35))
	draw_circle(top + Vector2(move, 0.0), 5.0, Color(1, 1, 1, 0.8), true, -1.0, true)
	_text(top - Vector2(0.0, 16.0), "마우스")
	_axis(low_, r * 0.8, Color(0.82, 0.74, 1.0, 0.8))
	_diamond(low_ + Vector2(clampf(move * value, -r * 0.62, r * 0.62), 0.0), 8.0, Color(0.92, 1.0, 1.0))
	_text(low_ + Vector2(0.0, 28.0), "커서")

## 화면: 모니터 안에서 게임이 차지하는 자리
func _draw_screen() -> void:
	var c: Vector2 = size * 0.5
	var half := Vector2(size.y * 0.27, size.y * 0.27 * 9.0 / 16.0)
	draw_rect(Rect2(c - half, half * 2.0), Color(1, 1, 1, 0.5), false, 1.2, true)
	var k: float = 0.94 if value > 0.5 else 0.56
	var a: Vector2 = c - half * k
	var b: Vector2 = c + half * k
	draw_polygon(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]),
		PackedColorArray([Color(Ui.VIOLET, 0.75), Color(Ui.MAGENTA, 0.75), Color(Ui.MAGENTA, 0.3), Color(Ui.VIOLET, 0.3)]))

## 컨트롤러: 스틱 두 개와 버튼 (켜져 있을 때만 밝다)
func _draw_pad() -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5
	var col := Color(1, 1, 1, 0.85 if value > 0.5 else 0.3)
	draw_arc(c + Vector2(-r * 0.4, 0.0), r * 0.19, 0.0, TAU, 48, col, 1.4, true)
	draw_circle(c + Vector2(-r * 0.4, 0.0), r * 0.09, Color(col, col.a * 0.6), true, -1.0, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_arc(c + Vector2(r * 0.4, 0.0) + d * r * 0.16, r * 0.065, 0.0, TAU, 24, col, 1.4, true)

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
	_diamond(p, 8.0, Color(0.92, 1.0, 1.0))
	var step: float = fposmod(_t * 0.8, 4.0)
	var presses := PackedFloat32Array()
	for i in 4:
		presses.append(clampf(1.0 - (step - i) * 1.4, 0.0, 1.0) if step >= i else 0.0)
	_draw_keys(c + Vector2(0.0, r * 0.12), r, presses)

## 키 패드 네 개: 게임처럼 위가 좁은 사다리꼴. c = 윗변 가운데, r = 크기 기준, presses = 레인별 눌린 정도
func _draw_keys(c: Vector2, r: float, presses: PackedFloat32Array) -> void:
	var f: Font = Ui.font(true, 600)
	var names: PackedStringArray = LaneKeys.labels(keys)
	var y0: float = c.y
	var y1: float = c.y + r * 0.34
	for i in 4:
		var press: float = presses[i]
		var a0: float = (i - 2) * r * 0.29 + 3.0
		var a1: float = (i - 1) * r * 0.29 - 3.0
		var quad := PackedVector2Array([Vector2(c.x + a0, y0), Vector2(c.x + a1, y0), Vector2(c.x + a1 * 1.22, y1), Vector2(c.x + a0 * 1.22, y1)])
		var ice := Color(0.55, 0.9, 1.0)
		var top: Color = Color(0.2, 0.2, 0.46, 0.75).lerp(Color(ice, 0.75), press)
		var edge: Color = Color(0.62, 0.62, 1.0, 0.85).lerp(Color.WHITE, press)
		var ink: Color = Color(0.9, 0.92, 1.0, 0.85).lerp(Color.WHITE, press)
		if i == active:      # 지금 조작할 것 하나만 노랑 (튜토리얼과 같은 규칙)
			top = Color(WAIT_COLOR, 0.42)
			edge = WAIT_COLOR
			ink = Color.WHITE
		var low_c := Color(top, top.a * 0.25)
		Ui.smooth_poly(self, quad, PackedColorArray([top, top, low_c, low_c]))
		draw_line(quad[0], quad[1], edge, 1.4, true)
		var mid: Vector2 = (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
		var px: int = LaneKeys.fit(f, names[i], 21, r * 0.25)
		draw_string(f, mid + Vector2(-60.0, px * 0.38), names[i], HORIZONTAL_ALIGNMENT_CENTER, 120.0, px, ink)

## 원반 가장자리의 눈금 + 지금 값까지 가는 호
func _draw_dial(lo: float, hi: float, unit: float, long_every: int) -> void:
	var c: Vector2 = size * 0.5
	var r: float = size.y * 0.5 * 0.82
	var from: float = PI * 0.75
	var sweep: float = PI * 1.5
	var ticks: int = roundi((hi - lo) / unit)
	for i in ticks + 1:
		var d := Vector2.from_angle(from + sweep * float(i) / ticks)
		var big: bool = i % long_every == 0
		draw_line(c + d * r, c + d * (r - (9.0 if big else 5.0)), Color(1, 1, 1, 0.5 if big else 0.22), 1.0, true)
	var k: float = clampf((value - lo) / (hi - lo), 0.0, 1.0)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 49:
		var t: float = k * i / 48.0
		pts.append(c + Vector2.from_angle(from + sweep * t) * (r + 5.0))
		cols.append(Ui.VIOLET.lerp(Ui.MAGENTA, t))
	if k > 0.001:
		draw_polyline_colors(pts, cols, 2.0, true)
	_diamond(pts[pts.size() - 1], 5.0, Ui.TEXT)
