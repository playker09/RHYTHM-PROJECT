class_name GlitchView
extends CanvasLayer
## 채보 연출 glitch(글리치 2)의 화면. 글리치 1 은 Stage.set_glitch. HUD 위에 얹혀서 콤보와 점수까지 같이 찢는다. 판정과 무관.
## 박자에 맞춰 한 번씩 크게 찢어졌다가 바로 돌아온다. 곡 시간으로만 정해져서 멈추면 같이 멈춘다.
## 화면 전체를 다시 그리지 않고 찢긴 띠와 조각만 그린다 (색 갈라짐이 화면 전체에 걸리는 것은 찢어지는 순간뿐).

const SHADER := preload("res://gameplay/shaders/glitch.gdshader")
const GRID := Vector2(64.0, 72.0)        # 튀는 네모 조각의 칸 (화면을 이만큼으로 나눈 크기)
const CHIPS := 70                        # 세기 1 일 때 조각 수

var _mat := ShaderMaterial.new()
var _tears := Control.new()              # 찢긴 띠와 조각
var _lines := Control.new()              # 찢긴 자리의 가는 빛
var _tick: float = -INF
var _cuts: Array[Vector4] = []           # 위, 아래, 밀린 거리, 색이 갈라진 거리 (화면 비율 0~1)
var _beams: Array[Vector3] = []          # 빛줄기 길이(부호 = 방향, 0 = 없음), 세기, 찢긴 선이 밝은 자리의 x
var _jolt: float = 0.0                   # 찢어지는 순간 화면 전체가 밀리는 거리
var _power: float = 0.0
var _age: float = 0.0
var _warming: bool = false

func _ready() -> void:
	_mat.shader = SHADER
	_tears.material = _mat
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lines.material = add
	for c: Control in [_tears, _lines]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_tears.draw.connect(_draw_tears)
	_lines.draw.connect(_draw_lines)
	visible = false

## 첫 글리치에서 끊기지 않게, 화면이 와이프에 가려진 동안 한 번 그려 둔다
func warm_up() -> void:
	_warming = true
	await get_tree().process_frame
	await get_tree().process_frame
	_warming = false

## strength = 세기(0~1), since = 이 글리치가 시작된 지 몇 ms, beat = TimingMap.beat_in_segment(), disc = 일식 원반
func set_state(strength: float, since: float, beat: Vector2, disc: Rect2) -> void:
	visible = strength > 0.0 or _warming
	if not visible:
		return
	var pulse: Vector3 = GlitchPulse.at(beat.x, beat.y)
	# 글리치는 박 중간에 시작해도 첫 순간에 크게 찢는다
	_age = minf(pulse.z, since)
	_power = strength * (GlitchPulse.envelope(_age) if since <= pulse.z else pulse.y)
	var size: Vector2 = _tears.size
	var c: Vector2 = disc.get_center() / size
	var r: Vector2 = disc.size * 0.5 / size
	_mat.set_shader_parameter("disc", Vector4(c.x, c.y, r.x, r.y))
	if _tick != pulse.x:
		_tick = pulse.x
		_cut(c, r)
	_tears.queue_redraw()
	_lines.queue_redraw()

## 이번 박에 찢을 자리를 정한다
func _cut(c: Vector2, r: Vector2) -> void:
	_jolt = lerpf(-0.008, 0.008, GlitchPulse.noise(0.0, _tick, 20.0))
	_cuts.clear()
	_beams.clear()
	for q in cuts(_tick, c.y, r.y):
		_cuts.append(Vector4(q[0], q[1], q[2], q[3]))
		_beams.append(Vector3(q[4], q[5], q[6]))

## 찢긴 띠들 [위, 아래, 밀린 거리, 색이 갈라진 거리, 빛줄기 길이, 빛줄기 세기, 찢긴 선이 밝은 자리의 x](화면 비율).
## cy, ry = 원반(콤보)의 가운데 높이와 세로 반지름. 곡의 같은 자리에서는 늘 같다. 패턴 툴 core.js 의 glitchCuts 와 같은 식이다.
static func cuts(tick: float, cy: float, ry: float) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	for i in 8:
		var n := func(k: float, lo: float, hi: float) -> float: return lerpf(lo, hi, GlitchPulse.noise(i * 10.0 + k, tick, 21.0))
		var way: float = 1.0 if GlitchPulse.noise(1.0, tick, 20.0) < 0.5 else -1.0
		if i % 2 == 1:
			way = -way
		var y: float
		var h: float
		var dx: float
		var split: float
		var beam: float = 0.0
		if i == 0:            # 일식(콤보)을 두세 토막으로: 큰 조각 하나와 얇은 조각들. 얇은 조각에서 테두리의 빛이 옆으로 찢어져 나온다
			y = cy + ry * n.call(0.0, -0.35, 0.35)
			h = ry * n.call(1.0, 0.3, 0.6)
			dx = n.call(2.0, 0.02, 0.045)
			split = 0.006
		elif i <= 4:
			y = cy + ry * n.call(0.0, -0.9, 0.9)
			h = n.call(1.0, 0.004, 0.013)
			dx = n.call(2.0, 0.015, 0.07)
			split = n.call(3.0, 0.006, 0.016)
			beam = way * n.call(4.0, 0.18, 0.48)
		elif i == 5:          # 길 위: 노트가 읽히게 판정선에 가까울수록 조금만 민다
			y = n.call(0.0, 0.33, 0.5)
			h = n.call(1.0, 0.015, 0.06)
			dx = n.call(2.0, 0.018, 0.04)
			split = 0.009
		elif i == 6:
			y = n.call(0.0, 0.5, 0.8)
			h = n.call(1.0, 0.005, 0.018)
			dx = n.call(2.0, 0.008, 0.016)
			split = 0.006
		else:
			y = n.call(0.0, 0.83, 0.97)
			h = n.call(1.0, 0.015, 0.05)
			dx = n.call(2.0, 0.02, 0.06)
			split = 0.012
		out.append(PackedFloat64Array([y - h * 0.5, y + h * 0.5, way * dx, split, beam, n.call(5.0, 0.8, 1.0), n.call(6.0, 0.25, 0.75)]))
	return out

func _draw_tears() -> void:
	var size: Vector2 = _tears.size
	if _warming:
		_tears.draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, -1.0))
		return
	if _age < 40.0:
		_tears.draw_rect(Rect2(Vector2.ZERO, size), Color(_jolt * _power, 0.0035 * _power, 0.0, -1.0))
	var beam: float = 0.45 + 0.55 * GlitchPulse.envelope(_age)
	for i in _cuts.size():
		var q: Vector4 = _cuts[i]
		_tears.draw_rect(Rect2(0.0, q.x * size.y, size.x, (q.y - q.x) * size.y),
			Color(q.z * _power, q.w * _power, _beams[i].x * beam, _beams[i].y * minf(_power * 1.6, 1.0)))
	# 찢긴 선을 따라 튀는 네모 조각
	var cell: Vector2 = size / GRID
	var salt: float = 30.0 + floorf(_age / 40.0)
	for i in int(CHIPS * _power):
		var n := func(k: float) -> float: return GlitchPulse.noise(i * 10.0 + k, _tick, salt)
		var q: Vector4 = _cuts[int(n.call(0.0) * _cuts.size())]
		var y: float = floorf((q.x if n.call(1.0) < 0.5 else q.y) * GRID.y) + floorf(n.call(2.0) * 3.0) - 1.0
		_tears.draw_rect(Rect2(floorf(n.call(3.0) * GRID.x) * cell.x, y * cell.y, (1.0 + floorf(n.call(4.0) * 6.0)) * cell.x, cell.y),
			Color(lerpf(-0.07, 0.07, n.call(5.0)), 0.008, 0.0, 0.0))

## 찢긴 자리의 가는 빛: 왼쪽은 보라, 오른쪽은 자홍
func _draw_lines() -> void:
	if _warming:
		return
	var size: Vector2 = _lines.size
	for i in _cuts.size():
		var x: float = _beams[i].z
		var mid := Color(Ui.VIOLET.lerp(Ui.MAGENTA, smoothstep(0.2, 0.8, x)), 0.55)
		var none := Color(mid, 0.0)
		for y: float in [_cuts[i].x * size.y, _cuts[i].y * size.y]:
			var l: float = (x - 0.3) * size.x
			var m: float = x * size.x
			var r: float = (x + 0.3) * size.x
			_lines.draw_polygon([Vector2(l, y), Vector2(m, y), Vector2(r, y), Vector2(r, y + 1.0), Vector2(m, y + 1.0), Vector2(l, y + 1.0)], [none, mid, none, none, mid, none])
