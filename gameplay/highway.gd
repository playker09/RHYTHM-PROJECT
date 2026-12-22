class_name Highway
extends Node3D
## 3D 하이웨이: 유리 바닥, 검은 금속 레일과 기운 옆 판, 판정선, 키 패드/입력 빔, 공중 판정선/커서.
## 판정 로직과 무관한 순수 비주얼. 곡 시간은 sync() 로 받아 박자에 맞춰 움직인다.
## 주변 무대(하늘/기둥/아치)는 Stage 가 담당한다.

const PAD_Z := 0.92
const IDLE_DEPTH := 150.0               # 메뉴에서는 길이 일식까지 이어진다
const SIDE_WIDTH := 2.1                 # 옆 판 경사면 길이 (m)
const RAIL_WIDTH := 0.15                # 레일 폭 (m). 레인 바깥쪽에 놓인다
const SIDE_TILT_DEG := 40.0             # 바닥 기준 기울기
const LEFT_EDGE := Color(0.56, 0.48, 1.0)
const RIGHT_EDGE := Color(1.0, 0.31, 0.62)
const HIT_COLOR := Color(0.82, 0.96, 1.0)
const PRESS_COLOR := Color(0.5, 0.9, 1.0)
const PAD_COLOR := Color(0.5, 0.52, 0.95)
const AIR_LINE_COLOR := Color(0.82, 0.7, 1.0)
const CURSOR_COLOR := Color(0.75, 0.97, 1.0)
const CURSOR_OUT_COLOR := Color(1.0, 0.3, 0.32)
const ALERT_COLOR := Color(0.92, 0.86, 1.0)      # 스카이 알림 (공중 판정선이 밝게 깜빡인다)
const FOCUS_COLOR := Color(1.0, 0.78, 0.12)      # 튜토리얼에서 "여기를 조작하세요" 강조 (노랑)

# 그리는 순서 (반투명끼리). 작을수록 먼저 그린다.
const ORDER_FLOOR := -4
const ORDER_SIDE := -3
const ORDER_DECOR := -2
const ORDER_NOTE := 1
const ORDER_AIR := 3
const ORDER_FX := 5

const FLOOR_SHADER := preload("res://gameplay/shaders/highway_floor.gdshader")
const METAL_SHADER := preload("res://gameplay/shaders/metal.gdshader")
const NEON_SHADER := preload("res://gameplay/shaders/neon.gdshader")
const BEAM_SHADER := preload("res://gameplay/shaders/beam.gdshader")
const RECEPTOR_SHADER := preload("res://gameplay/shaders/receptor.gdshader")
const CURSOR_SHADER := preload("res://gameplay/shaders/air_cursor.gdshader")
const MARKER_SHADER := preload("res://gameplay/shaders/air_marker.gdshader")
const MARKER_COUNT := 3                          # 동시에 띄울 수 있는 도착 지점 마커 수
const MARKER_SIZE := 0.62                        # 마커 한 변 (m)
const MARKER_COLOR := Color(0.28, 0.66, 1.0)     # Field 색

## true 면 메뉴 배경용: 키 패드/공중 판정선/커서를 만들지 않는다. add_child 전에 정한다.
var idle: bool = false

var _floor_mat: ShaderMaterial
var _side_mats: Array[ShaderMaterial] = []
var _pad_mats: Array[ShaderMaterial] = []
var _pad_labels: Array[Label3D] = []
var _beams: Array[Node3D] = []
var _beam_mats: Array[ShaderMaterial] = []
var _hit_mat: ShaderMaterial
var _press: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _press_target: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _cursor: Node3D
var _cursor_mat: ShaderMaterial
var _cursor_pole: ShaderMaterial
var _cursor_x: float = 0.0
var _cursor_out: bool = false
var _air_mats: Array[ShaderMaterial] = []
var _focus: String = ""             # "" | "keys" | "air"
var _focus_keys: float = 0.0        # 0~1 로 부드럽게 따라간다
var _focus_air: float = 0.0
var _focus_t: float = 0.0
var _key_frame: Node3D
var _key_frame_mat: ShaderMaterial
var _alert: float = 0.0             # 스카이 알림 세기 0~1
var _markers: Array[MeshInstance3D] = []     # 스카이 도착 지점 마커 풀

## depth 와 정렬 순서를 넣은 셰이더 머티리얼
static func fx_mat(shader: Shader, order: int, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = order
	m.set_shader_parameter("depth", GameConst.VIEW_DEPTH)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func lane_x(lane: int) -> float:
	return (lane - (GameConst.LANE_COUNT - 1) * 0.5) * GameConst.LANE_WIDTH

func _ready() -> void:
	var w: float = GameConst.LANE_WIDTH
	var count: int = GameConst.LANE_COUNT
	var depth: float = IDLE_DEPTH if idle else GameConst.VIEW_DEPTH
	var ends := {"depth": depth, "rim_end": 1.0, "lift": 0.0 if idle else Stage.PLAY_LIFT}      # 길 방향으로 뻗는 것들은 일식 테두리를 덮지 않고 그 곡선에서 끝난다
	var length: float = depth + 14.0      # 카메라 아래까지 덮는다
	var center_z: float = 11.0 - length * 0.5
	var half: float = count * w * 0.5

	# 바닥
	_floor_mat = fx_mat(FLOOR_SHADER, ORDER_FLOOR, {"lane_w": w, "half_w": half, "tone_left": LEFT_EDGE, "tone_right": RIGHT_EDGE}.merged(ends))
	_add_plane(Vector2(w * count, length), Vector3(0.0, 0.0, center_z), _floor_mat)

	# 양쪽 레일과 옆 판 (검은 금속)
	for side: float in [-1.0, 1.0]:
		_add_side(side, half, length, center_z, ends)

	_hit_mat = fx_mat(NEON_SHADER, ORDER_DECOR, {"color": HIT_COLOR, "energy": 2.6})
	if idle:
		return      # 메뉴의 길에는 판정선이 없다 (화면 아래 끝에 조각이 걸린다)

	# 판정선: 굵은 선 + 앞뒤 가는 선 + 레인 경계의 마름모
	_add_plane(Vector2(w * count + 0.12, 0.07), Vector3(0.0, 0.02, 0.0), _hit_mat)
	var thin := fx_mat(NEON_SHADER, ORDER_DECOR, {"color": HIT_COLOR, "energy": 1.0, "alpha": 0.4})
	_add_plane(Vector2(w * count, 0.014), Vector3(0.0, 0.02, -0.2), thin)
	_add_plane(Vector2(w * count, 0.014), Vector3(0.0, 0.02, 0.2), thin)
	var gem := fx_mat(NEON_SHADER, ORDER_DECOR + 1, {"color": Color(1.0, 1.0, 1.0), "energy": 3.0})
	for i in count + 1:
		var d := _add_plane(Vector2(0.15, 0.15), Vector3((i - count * 0.5) * w, 0.03, 0.0), gem)
		d.rotation.y = PI * 0.25

	# 키 패드 + 라벨 + 입력 빔
	var pad_font: Font = Ui.font(true, 600)
	for i in count:
		var x: float = lane_x(i)
		var mat := fx_mat(RECEPTOR_SHADER, ORDER_DECOR, {
			"size": Vector2(w, 0.84), "body": Vector2(w * 0.9, 0.62), "color": PAD_COLOR, "hot": PRESS_COLOR})
		_add_plane(Vector2(w, 0.84), Vector3(x, 0.02, PAD_Z), mat)
		_pad_mats.append(mat)
		var label := Label3D.new()
		label.text = _key_name(i)
		label.font = pad_font
		label.font_size = 72
		label.pixel_size = 0.0052
		label.outline_size = 0
		label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		label.position = Vector3(x, 0.045, PAD_Z)
		label.modulate = Color(0.82, 0.86, 1.0, 0.8)
		label.render_priority = ORDER_NOTE
		add_child(label)
		_pad_labels.append(label)
		var beam := Node3D.new()
		beam.position = Vector3(x, 0.0, 0.0)
		add_child(beam)
		_add_beam(beam, Vector2(w * 0.96, 10.0), Vector3(0.0, 0.06, -5.0), true, 0.3, 2.2)
		_add_beam(beam, Vector2(w * 0.96, 2.6), Vector3(0.0, 1.3, 0.0), false, 0.16, 2.4)
		_beams.append(beam)

	# 튜토리얼 강조용: 키 패드 줄을 두르는 노란 테두리 (평소엔 숨김)
	_key_frame = Node3D.new()
	_key_frame.visible = false
	add_child(_key_frame)
	_key_frame_mat = fx_mat(NEON_SHADER, ORDER_FX, {"color": FOCUS_COLOR, "energy": 1.6})
	var fw2: float = w * count + 0.3
	for dz: float in [-0.56, 0.56]:
		var bar := _add_plane(Vector2(fw2, 0.045), Vector3(0.0, 0.05, PAD_Z + dz), _key_frame_mat)
		bar.reparent(_key_frame)
	for dx: float in [-0.5, 0.5]:
		var post := _add_plane(Vector2(0.045, 1.12), Vector3(dx * fw2, 0.05, PAD_Z), _key_frame_mat)
		post.reparent(_key_frame)

	_build_air()

## 옆 구조물: 단면(레일 -> 기운 판 -> 바깥 테)을 길 방향으로 뽑은 금속
func _add_side(side: float, half: float, length: float, center_z: float, ends: Dictionary) -> void:
	var rim: Color = LEFT_EDGE if side < 0.0 else RIGHT_EDGE
	var mat := fx_mat(METAL_SHADER, ORDER_SIDE, {"rim": rim}.merged(ends))
	_side_mats.append(mat)
	var tilt: float = deg_to_rad(SIDE_TILT_DEG)
	var along := Vector2(cos(tilt), sin(tilt))
	var up := Vector2(-along.y, along.x)
	var foot := Vector2(RAIL_WIDTH, 0.0)
	var top: Vector2 = foot + along * SIDE_WIDTH
	var fold: Vector2 = foot + along * SIDE_WIDTH * 0.6 - up * 0.16      # 가운데서 한 번 접힌다: 아래는 눕고 위는 선다
	# [부위(셰이더 COLOR.r), 단면 꺾은선]. 먼저 넣은 것이 뒤에 그려진 것에 덮인다
	var parts := [
		[1.0, [top - along * 0.05 + up * 0.03, top + up * 0.045, top + along * 0.05 + up * 0.02]],
		[0.5, [foot, fold, top]],
		[0.0, [Vector2(0.0, 0.0), Vector2(0.04, 0.06), Vector2(RAIL_WIDTH - 0.03, 0.065), Vector2(RAIL_WIDTH, 0.0)]],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var pts: Array = part[1]
		var total: float = 0.0
		for i in pts.size() - 1:
			total += (pts[i + 1] as Vector2).distance_to(pts[i])
		var run: float = 0.0
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var t: Vector2 = (b - a).normalized()
			var n := Vector3(-t.y * side, t.x, 0.0)
			var ua: float = run / total
			run += a.distance_to(b)
			var ub: float = run / total
			for c: Vector3 in [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)]:
				var p: Vector2 = b if c.x > 0.5 else a
				st.set_color(Color(part[0], 0.0, 0.0))
				st.set_normal(n)
				st.set_uv(Vector2(ub if c.x > 0.5 else ua, c.y))
				st.add_vertex(Vector3(side * (half + p.x), p.y, (c.y - 0.5) * length))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position.z = center_z
	add_child(mi)

## 공중 판정선과 커서
func _build_air() -> void:
	var fw: float = GameConst.FIELD_WIDTH
	var y: float = GameConst.AIR_Y
	var z: float = GameConst.AIR_Z
	var air_mat := fx_mat(NEON_SHADER, ORDER_AIR, {"color": AIR_LINE_COLOR, "energy": 1.8, "x_fade": fw * 0.5 + 2.2})
	_add_plane(Vector2(fw + 4.4, 0.03), Vector3(0.0, y, z), air_mat)
	_air_mats.append(air_mat)
	# 커서가 움직일 수 있는 양 끝 표시 (세로 꺾쇠)
	for sd: float in [-1.0, 1.0]:
		var tick := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.03, 0.4)
		tick.mesh = qm
		tick.material_override = fx_mat(NEON_SHADER, ORDER_AIR, {"color": AIR_LINE_COLOR, "energy": 1.8})
		_air_mats.append(tick.material_override)
		tick.position = Vector3(sd * fw * 0.5, y, z)
		add_child(tick)

	# 스카이 도착 지점 마커 (커서보다 먼저 그려 커서가 위에 보이게)
	for i in MARKER_COUNT:
		var mk := MeshInstance3D.new()
		var mq := QuadMesh.new()
		mq.size = Vector2(MARKER_SIZE, MARKER_SIZE)
		mk.mesh = mq
		mk.material_override = fx_mat(MARKER_SHADER, ORDER_FX)
		mk.extra_cull_margin = 2.0
		mk.position = Vector3(0.0, y, z)
		mk.visible = false
		add_child(mk)
		_markers.append(mk)

	_cursor = Node3D.new()
	_cursor.position = Vector3(0.0, y, z)
	add_child(_cursor)
	# 커서에서 바닥까지 내려오는 옅은 빛
	var pole := MeshInstance3D.new()
	var pqm := QuadMesh.new()
	pqm.size = Vector2(0.03, y)
	pole.mesh = pqm
	pole.position = Vector3(0.0, -y * 0.5, 0.0)
	_cursor_pole = fx_mat(NEON_SHADER, ORDER_AIR, {"color": CURSOR_COLOR, "energy": 1.0, "alpha": 0.3})
	pole.material_override = _cursor_pole
	_cursor.add_child(pole)
	var dot := MeshInstance3D.new()
	var dm := QuadMesh.new()
	dm.size = Vector2(0.86, 0.86)
	dot.mesh = dm
	_cursor_mat = fx_mat(CURSOR_SHADER, ORDER_FX + 1, {"color": CURSOR_COLOR})
	dot.material_override = _cursor_mat
	dot.extra_cull_margin = 2.0
	_cursor.add_child(dot)

## 곡 시간에 맞춰 바닥 박자선과 맥동을 움직인다. 매 프레임 호출. [박 수, 박 길이(m), 맥동] 을 돌려준다.
func sync(now_ms: float, timing: TimingMap, speed_per_ms: float) -> Array[float]:
	var beats: float = timing.beat_at(now_ms)
	var beat_len: float = timing.beat_ms_at(now_ms) * speed_per_ms
	var pulse: float = pow(1.0 - fposmod(beats, 1.0), 3.0)
	sync_beats(beats, beat_len, pulse)
	return [beats, beat_len, pulse]

## 박 수를 직접 받는 버전 (메뉴 배경용)
func sync_beats(beats: float, beat_len: float, pulse: float) -> void:
	var next_beat: float = (1.0 - fposmod(beats, 1.0)) * beat_len
	var next_bar: float = (4.0 - fposmod(beats, 4.0)) * beat_len
	_floor_mat.set_shader_parameter("next_beat", next_beat)
	_floor_mat.set_shader_parameter("beat_len", beat_len)
	_floor_mat.set_shader_parameter("next_bar", next_bar)
	_floor_mat.set_shader_parameter("pulse", pulse)
	for m in _side_mats:
		m.set_shader_parameter("scroll", next_bar)
		m.set_shader_parameter("spacing", beat_len * 4.0)
		m.set_shader_parameter("pulse", pulse)
	_hit_mat.set_shader_parameter("energy", 2.2 + pulse * 1.4)

func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-delta * 30.0)
	var v := Vector4.ZERO
	for i in 4:
		_press[i] = lerpf(_press[i], _press_target[i], k)
		v[i] = _press[i]
		if i < _pad_mats.size():
			_pad_mats[i].set_shader_parameter("press", _press[i])
			_beams[i].visible = _press[i] > 0.02
			for m: ShaderMaterial in _beam_mats.slice(i * 2, i * 2 + 2):
				m.set_shader_parameter("gain", _press[i])
	_floor_mat.set_shader_parameter("press", v)
	if _cursor != null:
		_cursor.position.x = lerpf(_cursor.position.x, _cursor_x, 1.0 - exp(-delta * 60.0))
	_update_focus(delta)

## 스카이 알림: 곧 공중 노트가 나온다. strength 0~1 만큼 공중 판정선이 밝아진다 (옆 패널은 Hud 가 그린다). 매 프레임 호출.
func set_air_alert(strength: float) -> void:
	_alert = strength

## 스카이 도착 지점 마커: AirMarker.sample() 결과(Vector3(x 0~1, 떠 있는 정도, 다가온 정도))를 그대로 넘긴다. 매 프레임 호출.
func set_air_markers(list: Array[Vector3]) -> void:
	for i in _markers.size():
		var mk: MeshInstance3D = _markers[i]
		if i >= list.size():
			mk.visible = false
			continue
		var m: Vector3 = list[i]
		mk.visible = m.y > 0.001
		mk.position.x = (m.x - 0.5) * GameConst.FIELD_WIDTH
		var mat := mk.material_override as ShaderMaterial
		mat.set_shader_parameter("color", MARKER_COLOR)
		mat.set_shader_parameter("level", m.y)
		mat.set_shader_parameter("approach", m.z)

## 튜토리얼 강조: "keys" = 키 패드(A S D F), "air" = 공중 판정선과 커서, "" = 없음. 매 프레임 넘겨도 된다.
func set_focus(kind: String) -> void:
	_focus = kind

func _update_focus(delta: float) -> void:
	if _key_frame == null:
		return
	var k: float = 1.0 - exp(-delta * 8.0)
	_focus_keys = lerpf(_focus_keys, 1.0 if _focus == "keys" else 0.0, k)
	_focus_air = lerpf(_focus_air, 1.0 if _focus == "air" else 0.0, k)
	_focus_t += delta
	var pulse: float = 0.62 + 0.38 * sin(_focus_t * 6.0)
	# 키 패드: 패드와 글자가 노랗게 맥동하고 둘레에 테두리가 켜진다
	var a: float = _focus_keys * pulse
	for i in _pad_mats.size():
		_pad_mats[i].set_shader_parameter("color", PAD_COLOR.lerp(FOCUS_COLOR, a))
		var base: Color = Color(1.0, 1.0, 1.0) if _press_target[i] > 0.5 else Color(0.82, 0.86, 1.0, 0.8)
		_pad_labels[i].modulate = base.lerp(Color(1.0, 0.86, 0.3), _focus_keys)
	_hit_mat.set_shader_parameter("color", HIT_COLOR.lerp(FOCUS_COLOR, a * 0.85))    # 노트를 맞히는 판정선도 같이
	_key_frame.visible = _focus_keys > 0.02
	_key_frame_mat.set_shader_parameter("alpha", a)
	# 공중: 판정선과 양 끝 꺾쇠, 커서가 노랗게
	var b: float = _focus_air * pulse
	for m in _air_mats:
		m.set_shader_parameter("color", AIR_LINE_COLOR.lerp(FOCUS_COLOR, b).lerp(ALERT_COLOR, _alert * 0.7))
		m.set_shader_parameter("energy", 1.8 + 0.8 * b + 1.5 * _alert)
	if not _cursor_out:
		var c: Color = CURSOR_COLOR.lerp(FOCUS_COLOR, _focus_air * (0.5 + 0.5 * pulse))
		_cursor_mat.set_shader_parameter("color", c)
		_cursor_pole.set_shader_parameter("color", c)

## 연출 발광 (0~1). 왼쪽/오른쪽 옆 패널이 번쩍인다.
func set_flash(left: float, right: float) -> void:
	_side_mats[0].set_shader_parameter("flash", left)
	_side_mats[1].set_shader_parameter("flash", right)

func set_cursor(x: float, outside: bool) -> void:
	if _cursor == null:
		return
	_cursor_x = (x - 0.5) * GameConst.FIELD_WIDTH
	_cursor_out = outside
	var c: Color = CURSOR_OUT_COLOR if outside else CURSOR_COLOR
	_cursor_mat.set_shader_parameter("color", c)
	_cursor_pole.set_shader_parameter("color", c)

func set_lane_pressed(lane: int, pressed: bool) -> void:
	_press_target[lane] = 1.0 if pressed else 0.0
	if pressed:
		_press[lane] = 1.0      # 누르는 순간은 즉시 밝아진다
	if lane < _pad_labels.size():
		_pad_labels[lane].modulate = Color(1.0, 1.0, 1.0) if pressed else Color(0.82, 0.86, 1.0, 0.8)

# --- 헬퍼 ---
func _add_plane(size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _add_beam(parent: Node3D, size: Vector2, pos: Vector3, on_floor: bool, intensity: float, power: float) -> void:
	var mi := MeshInstance3D.new()
	if on_floor:
		var pm := PlaneMesh.new()
		pm.size = size
		mi.mesh = pm
	else:
		# QuadMesh UV.y = 0 이 위쪽이므로 그대로 쓰면 아래가 밝다
		var qm := QuadMesh.new()
		qm.size = size
		mi.mesh = qm
	var mat := fx_mat(BEAM_SHADER, ORDER_DECOR, {"color": PRESS_COLOR, "intensity": intensity, "power": power})
	_beam_mats.append(mat)
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func _key_name(lane: int) -> String:
	for ev in InputMap.action_get_events("lane_%d" % lane):
		if ev is InputEventKey:
			return (ev as InputEventKey).as_text_physical_keycode()
	return str(lane + 1)
