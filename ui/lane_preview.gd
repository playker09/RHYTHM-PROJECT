class_name LanePreview
extends Control
## 작은 4레인: 실제 게임과 같은 카메라 비율, 같은 속도로 노트가 내려온다 (120 BPM 기준 한 박에 하나).
## 설정 화면의 배속 미리보기와 메인 메뉴 PLAY 의 일식 원반이 쓴다.

const CAM_Y := 3.7
const CAM_Z := 7.4
const BEAT := 0.5                 # 초
const LANES := [0, 2, 1, 3, 1, 0, 3, 2]
var speed: float = 20.0          # m/s
var horizon: float = 0.0          # 길이 시작되는 높이 (0 = 맨 위, 높이의 비율)
var fit: float = 1.73             # 길의 크기 (높이의 배수)
var weight: float = 1.0           # 노트의 두께 배수 (작게 그릴 때 키운다)
var near_z: float = 0.6           # 길이 판정선을 지나 앞쪽으로 이어지는 거리 (m)
var clock := Callable()            # 있으면 이 시각(ms)에 맞춰 내려온다 (싱크 맞추기). 없으면 혼자 흐른다
var _t: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t = float(clock.call()) / 1000.0 if clock.is_valid() else fposmod(_t + delta, BEAT * LANES.size() * 100.0)
		queue_redraw()

func _at(x: float, z: float, y: float = 0.0) -> Vector2:
	# 세로에 맞추되 좁은 창에서는 폭을 넘지 않게
	var k: float = minf(size.y * fit, size.x * 0.5 * (CAM_Z - 0.6) / (GameConst.LANE_WIDTH * 2.0))
	var d: float = CAM_Z - z
	return Vector2(size.x * 0.5 + x * k / d, size.y * horizon + k * ((CAM_Y - y) / d - CAM_Y / (CAM_Z + GameConst.VIEW_DEPTH)))

func _quad(x0: float, x1: float, z0: float, z1: float, near: Color, far: Color, y0: float = 0.0, y1: float = 0.0) -> void:
	Ui.smooth_poly(self, PackedVector2Array([_at(x0, z0, y0), _at(x1, z0, y0), _at(x1, z1, y1), _at(x0, z1, y1)]), PackedColorArray([near, near, far, far]))

func _draw() -> void:
	var w: float = GameConst.LANE_WIDTH
	var half: float = w * 2.0
	var end: float = -GameConst.VIEW_DEPTH
	_quad(-half, half, near_z, end, Color(0.0, 0.0, 0.0, 0.5), Color(0.0, 0.0, 0.0, 0.1))
	# 먼 쪽 바닥에 비친 일식 빛
	_quad(-half, 0.0, -7.0, end * 0.8, Color(Ui.VIOLET, 0.0), Color(Ui.VIOLET, 0.16))
	_quad(0.0, half, -7.0, end * 0.8, Color(Ui.MAGENTA, 0.0), Color(Ui.MAGENTA, 0.16))
	for i in 5:
		var edge: bool = i == 0 or i == 4
		var col: Color = (Ui.VIOLET if i == 0 else Ui.MAGENTA).lightened(0.35) if edge else Color(0.7, 0.72, 1.0, 0.2)
		var x: float = (i - 2) * w
		draw_polyline_colors(PackedVector2Array([_at(x, near_z), _at(x, 0.0), _at(x, end * 0.45), _at(x, end)]),
			PackedColorArray([Color(col, 0.0), Color(col, col.a * 0.8), Color(col, col.a * 0.7), Color(col, 0.0)]), 1.6 if edge else 1.0, true)
	var beat: float = _t / BEAT
	# 방금 닿은 노트 자리: 레인을 따라 올라가는 얼음색 빛
	var since: float = beat - floorf(beat)
	var hx: float = (int(LANES[posmod(floori(beat), LANES.size())]) - 2) * w
	var glow: float = pow(1.0 - since, 2.5) * 0.5
	_quad(hx, hx + w, 0.0, -4.5, Color(NoteView.TAP_COLOR, glow), Color(NoteView.TAP_COLOR, 0.0))
	# 판정선: 가는 심 + 옅은 번짐 + 레인 경계의 마름모
	_quad(-half, half, 0.45, 0.0, Color(NoteView.TAP_COLOR, 0.0), Color(NoteView.TAP_COLOR, 0.2))
	_quad(-half, half, 0.0, -0.6, Color(NoteView.TAP_COLOR, 0.2), Color(NoteView.TAP_COLOR, 0.0))
	draw_line(_at(-half, 0.0), _at(half, 0.0), Ui.TEXT, 1.8, true)
	for i in 5:
		var c: Vector2 = _at((i - 2) * w, 0.0)
		Ui.smooth_poly(self, PackedVector2Array([c + Vector2(-5, 0), c + Vector2(0, -2.5), c + Vector2(5, 0), c + Vector2(0, 2.5)]), PackedColorArray([Ui.TEXT]))
	# 노트: 게임과 같은 깎인 판 (윗면 + 밝은 앞면). 먼 것부터
	var first: int = ceili(beat)
	var n: int = floori(GameConst.VIEW_DEPTH / (speed * BEAT)) + 1
	for i in range(first + n, first - 1, -1):
		var z: float = -(i - beat) * BEAT * speed
		if z < end:
			continue
		var x: float = (int(LANES[posmod(i, LANES.size())]) - 2) * w
		_note(x + w * 0.05, x + w * 0.95, z, smoothstep(0.12, 0.38, (z - end) / GameConst.VIEW_DEPTH))

func _note(x0: float, x1: float, z: float, a: float) -> void:
	var ice: Color = NoteView.TAP_COLOR
	var white: Color = ice.lerp(Color.WHITE, 0.7)
	var h: float = 0.085 * weight
	var z0: float = z + 0.2 * weight
	var z1: float = z - 0.34 * weight
	var in0: float = x0 + 0.05
	var in1: float = x1 - 0.05
	# 윗면: 안쪽은 짙고 뒤로 갈수록 밝다
	_quad(in0, in1, z0, z1, Color(ice.darkened(0.45), a), Color(ice.darkened(0.15), a), h, h)
	draw_polyline(PackedVector2Array([_at(in0, z0, h), _at(in0, z1, h), _at(in1, z1, h), _at(in1, z0, h)]), Color(white, a * 0.9), 1.0, true)
	# 앞면
	Ui.smooth_poly(self, PackedVector2Array([_at(x0, z0), _at(x1, z0), _at(in1, z0, h), _at(in0, z0, h)]),
		PackedColorArray([Color(ice.lerp(Color.WHITE, 0.45), a), Color(ice.lerp(Color.WHITE, 0.45), a), Color(white, a), Color(white, a)]))
