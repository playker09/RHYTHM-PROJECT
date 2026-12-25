class_name FieldView
extends MeshInstance3D
## Field 노트 하나의 3D 표현. 보이는 구간(판정선~시야 끝)만 ImmediateMesh로 매 프레임 다시 그린다.
## 공중에 뜬 유리 띠 + 양쪽 레일 아래로 떨어지는 빛 커튼.

const COLOR_NORMAL := Color(0.28, 0.66, 1.0)
const COLOR_OUTSIDE := Color(1.0, 0.2, 0.24)
const EDGE_NORMAL := Color(0.72, 0.95, 1.0)
const EDGE_OUTSIDE := Color(1.0, 0.5, 0.5)
const CAP_LENGTH := 0.08
const CURTAIN_DROP := 0.5               # 커튼이 아래로 내려오는 길이 (m)
const SHADER := preload("res://gameplay/shaders/field_ribbon.gdshader")
const TEAR_SHADER := preload("res://gameplay/shaders/field_tear.gdshader")
const CURTAIN_SHADER := preload("res://gameplay/shaders/field_curtain.gdshader")

var _mesh := ImmediateMesh.new()
var _mat: ShaderMaterial
var _curtain_mat: ShaderMaterial
var _ghost_mat: ShaderMaterial          # 지직거리는 필드에서 실제 판정 폭을 흐리게 남긴다
var _tear_mat: ShaderMaterial
var _left := PackedVector3Array()
var _right := PackedVector3Array()

func _init() -> void:
	mesh = _mesh
	_mat = Highway.fx_mat(SHADER, Highway.ORDER_AIR, {"air_z": GameConst.AIR_Z})
	_ghost_mat = Highway.fx_mat(SHADER, Highway.ORDER_AIR, {"air_z": GameConst.AIR_Z, "gain": 0.3})
	_tear_mat = Highway.fx_mat(TEAR_SHADER, Highway.ORDER_AIR, {"air_z": GameConst.AIR_Z})
	_curtain_mat = Highway.fx_mat(CURTAIN_SHADER, Highway.ORDER_AIR - 1, {"air_z": GameConst.AIR_Z})
	position.y = GameConst.AIR_Y
	# 메시가 매 프레임 바뀌므로 컬링으로 사라지지 않게 넉넉히
	custom_aabb = AABB(Vector3(-12.0, -1.0, -GameConst.VIEW_DEPTH - 4.0), Vector3(24.0, 2.0, GameConst.VIEW_DEPTH + 10.0))

## pulse = GlitchPulse.at() (지직거리는 필드가 박자를 타게)
func draw(note: NoteData, now: float, speed_per_ms: float, lookahead_ms: float, red: bool, pulse := Vector3.ZERO) -> void:
	_mesh.clear_surfaces()
	var t0: float = maxf(note.time, now)
	var t1: float = minf(note.end_time, now + lookahead_ms)
	if t1 <= t0:
		return
	var times: Array[float] = [t0]
	for k in note.keys:
		var kt: float = float(k["time"])
		if kt > t0 and kt < t1:
			times.append(kt)
	times.append(t1)

	_left.clear()
	_right.clear()
	for t in times:
		var a: Dictionary = JudgeLogic.field_interp(note.keys, t)
		var c: float = float(a["center"])
		var w: float = float(a["width"])
		var z: float = -(t - now) * speed_per_ms + GameConst.AIR_Z
		_left.append(Vector3((c - w * 0.5 - 0.5) * GameConst.FIELD_WIDTH, 0.0, z))
		_right.append(Vector3((c + w * 0.5 - 0.5) * GameConst.FIELD_WIDTH, 0.0, z))
	var last: int = _left.size() - 1

	var col: Color = COLOR_OUTSIDE if red else COLOR_NORMAL
	for m: ShaderMaterial in [_mat, _ghost_mat]:
		m.set_shader_parameter("color", col)
		m.set_shader_parameter("edge", EDGE_OUTSIDE if red else EDGE_NORMAL)
	_curtain_mat.set_shader_parameter("color", col)

	# 양쪽 레일 아래 빛 커튼
	var drop := Vector3(0.0, -CURTAIN_DROP, 0.0)
	for side: PackedVector3Array in [_left, _right]:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _curtain_mat)
		for p in side:
			_mesh.surface_set_uv(Vector2(0.0, 0.0))
			_mesh.surface_add_vertex(p)
			_mesh.surface_set_uv(Vector2(0.0, 1.0))
			_mesh.surface_add_vertex(p + drop)
		_mesh.surface_end()

	# 띠
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _ghost_mat if note.noise > 0.0 else _mat)
	for i in _left.size():
		_mesh.surface_set_uv(Vector2(0.0, 0.0))
		_mesh.surface_add_vertex(_left[i])
		_mesh.surface_set_uv(Vector2(1.0, 0.0))
		_mesh.surface_add_vertex(_right[i])
	_mesh.surface_end()

	if note.noise > 0.0 and note.noise_style == 1:
		_draw_tears_1(FieldTears.sample_1(note, t0, t1, now), now, speed_per_ms)
	elif note.noise > 0.0:
		_tear_mat.set_shader_parameter("tick", fposmod(pulse.x, 64.0))
		_tear_mat.set_shader_parameter("edge", EDGE_OUTSIDE if red else EDGE_NORMAL)
		_draw_tears(FieldTears.sample(note, t0, t1, pulse), now, speed_per_ms, col, red)

	# 시작/끝 가장자리 (UV.x = 0 이면 레일처럼 밝다)
	var start_cap: bool = t0 == note.time
	var end_cap: bool = t1 == note.end_time
	if start_cap or end_cap:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
		if start_cap:
			_add_cap(_left[0], _right[0], -CAP_LENGTH)
		if end_cap:
			_add_cap(_left[last], _right[last], CAP_LENGTH)
		_mesh.surface_end()

## 모양 1 의 조각들: 필드와 같은 띠를 잘게 끊어 놓는다
func _draw_tears_1(list: Array[PackedFloat32Array], now: float, speed_per_ms: float) -> void:
	if list.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for s in list:
		var z0: float = -(s[0] - now) * speed_per_ms + GameConst.AIR_Z
		var z1: float = -(s[1] - now) * speed_per_ms + GameConst.AIR_Z
		var p: Array[Vector3] = [Vector3(_x(s[2]), 0.0, z0), Vector3(_x(s[3]), 0.0, z0), Vector3(_x(s[4]), 0.0, z1), Vector3(_x(s[5]), 0.0, z1)]
		for i: int in [0, 1, 2, 2, 1, 3]:
			_mesh.surface_set_uv(Vector2(float(i % 2), 0.0))
			_mesh.surface_add_vertex(p[i])
	_mesh.surface_end()

## 모양 2 의 조각들: 밀린 조각은 뒤에 보라(왼쪽)/자홍(오른쪽)이 갈라져 보이고, 얇은 것은 밀린 쪽으로 빛줄기가 샌다
func _draw_tears(list: Array[PackedFloat32Array], now: float, speed_per_ms: float, col: Color, red: bool) -> void:
	if list.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _tear_mat)
	for s in list:
		var z0: float = -(s[0] - now) * speed_per_ms + GameConst.AIR_Z
		var z1: float = -(s[1] - now) * speed_per_ms + GameConst.AIR_Z
		if s[6] != 0.0:
			var gap: float = 0.012 + absf(s[6]) * 0.22
			for side: float in [-1.0, 1.0]:
				var tint: Color = EDGE_OUTSIDE if red else (Ui.VIOLET if side < 0.0 else Ui.MAGENTA)
				_tear_quad(s, z0, z1, side * gap, Color(tint, 0.75), 1.0)
		_tear_quad(s, z0, z1, 0.0, col, 0.0)
		if s[9] > 0.0:
			var way: float = signf(s[6])
			var x0: float = _x(maxf(s[3], s[5]) if way > 0.0 else minf(s[2], s[4]))
			var x1: float = x0 + way * s[9] * GameConst.FIELD_WIDTH
			var zm: float = lerpf(z0, z1, 0.35)
			var ze: float = lerpf(z0, z1, 0.6)
			var on := Color(EDGE_OUTSIDE if red else EDGE_NORMAL, 0.9)
			_tear_tris([Vector3(x0, 0.0, zm), Vector3(x1, 0.0, zm), Vector3(x0, 0.0, ze), Vector3(x1, 0.0, ze)],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [on, Color(on, 0.0), on, Color(on, 0.0)], 2.0)
	_mesh.surface_end()

func _tear_quad(s: PackedFloat32Array, z0: float, z1: float, off: float, c: Color, kind: float) -> void:
	_tear_tris([Vector3(_x(s[2] + off), 0.0, z0), Vector3(_x(s[3] + off), 0.0, z0), Vector3(_x(s[4] + off), 0.0, z1), Vector3(_x(s[5] + off), 0.0, z1)],
		[Vector2(0.0, s[7]), Vector2(1.0, s[7]), Vector2(0.0, s[8]), Vector2(1.0, s[8])], [c, c, c, c], kind)

func _tear_tris(p: Array[Vector3], uv: Array[Vector2], c: Array[Color], kind: float) -> void:
	for i: int in [0, 1, 2, 2, 1, 3]:
		_mesh.surface_set_color(c[i].srgb_to_linear())      # 꼭짓점 색은 그대로 넘어가므로 여기서 바꾼다
		_mesh.surface_set_uv(uv[i])
		_mesh.surface_set_uv2(Vector2(kind, 0.0))
		_mesh.surface_add_vertex(p[i])

static func _x(v: float) -> float:
	return (v - 0.5) * GameConst.FIELD_WIDTH

func _add_cap(l: Vector3, r: Vector3, dz: float) -> void:
	var off := Vector3(0.0, 0.0, dz)
	_mesh.surface_set_uv(Vector2.ZERO)
	for p: Vector3 in [l, r, l + off, l + off, r, r + off]:
		_mesh.surface_add_vertex(p)
