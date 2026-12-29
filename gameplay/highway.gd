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
const PAD_COLOR := Color(0.66, 0.64, 0.88)
const AIR_LINE_COLOR := Color(0.82, 0.7, 1.0)
const CURSOR_COLOR := Color(0.75, 0.97, 1.0)
const CURSOR_OUT_COLOR := Color(1.0, 0.3, 0.32)
const ALERT_COLOR := Color(0.92, 0.86, 1.0)      # 스카이 알림 (공중 판정선이 밝게 깜빡인다)
const FOCUS_COLOR := Color(1.0, 0.78, 0.12)      # 튜토리얼에서 "여기를 조작하세요" 강조 (노랑)
const FOCUS_TEXT := Color(1.0, 0.86, 0.42)
const LABEL_COLOR := Color(0.82, 0.86, 1.0, 0.8)
const PAD_FONT_SIZE := 72
const PAD_PIXEL := 0.0052
const CUE_ARROW_SIZE := Vector2(3.0, 0.5)
const COVER_FAR := 16.0                 # 가림막이 덮는 거리 (m). 길이 완전히 불투명한 구간 안이어야 한다 (더 멀면 일식 테두리에서 길이 투명해진다)
const COVER_DROP := 0.04                # 가림막을 길보다 이만큼 아래에 둔다 (m)

# 그리는 순서 (반투명끼리). 작을수록 먼저 그린다.
const ORDER_FLOOR := -4
const ORDER_SIDE := -3
const ORDER_DECOR := -2
const ORDER_NOTE := 1
const ORDER_AIR := 3
const ORDER_FX := 5

const FLOOR_SHADER := preload("res://gameplay/shaders/highway_floor.gdshader")
const OCCLUDER_SHADER := preload("res://gameplay/shaders/occluder.gdshader")
const MAX_SEGMENTS := 16              # 한 화면에 그리는 BPM 구간 수. highway_floor/metal 셰이더의 배열 크기와 같은 값
const GRAIN_LOOP := 256.0 / 0.12     # 금속 결이 되풀이되는 거리 (난수표 크기 / 셰이더의 결 배율)
const METAL_SHADER := preload("res://gameplay/shaders/metal.gdshader")
const NEON_SHADER := preload("res://gameplay/shaders/neon.gdshader")
const BEAM_SHADER := preload("res://gameplay/shaders/beam.gdshader")
const RECEPTOR_SHADER := preload("res://gameplay/shaders/receptor.gdshader")
const CUE_ARROW_SHADER := preload("res://gameplay/shaders/cue_arrow.gdshader")
const CURSOR_SHADER := preload("res://gameplay/shaders/air_cursor.gdshader")
const MARKER_SHADER := preload("res://gameplay/shaders/air_marker.gdshader")
const MARKER_COUNT := 3                          # 동시에 띄울 수 있는 도착 지점 마커 수
const MARKER_SIZE := 1.0                         # 마커 한 변 (m)
const MARKER_COLOR := Color(0.28, 0.66, 1.0)     # Field 색

## true 면 메뉴 배경용: 키 패드/공중 판정선/커서를 만들지 않는다. add_child 전에 정한다.
var idle: bool = false

var _floor_mat: ShaderMaterial
var _cover: MeshInstance3D            # 길 밑의 보이지 않는 가림막 (_add_cover)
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
var key_cue := Vector4.ZERO           # 튜토리얼: 레인별 "이제 이 키" 정도 (0~1, 부드럽게 따라간 값)
var _cue_target := Vector4.ZERO
var _air_cue := Vector2.ZERO          # 튜토리얼: (커서 강조 정도, 움직일 쪽)
var _air_target := Vector2.ZERO
var _cue_arrow: MeshInstance3D
var _cue_arrow_mat: ShaderMaterial
var _alert: float = 0.0             # 스카이 알림 세기 0~1
var _markers: Array[MeshInstance3D] = []     # 스카이 도착 지점 마커 풀

## depth 와 정렬 순서를 넣은 셰이더 머티리얼
static func fx_mat(shader: Shader, order: int, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = order
	m.set_shader_parameter("depth", GameConst.VIEW_DEPTH)
	m.set_shader_parameter("lattice", Lattice.texture())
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
	_add_cover(half)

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
			"size": Vector2(w, 0.84), "body": Vector2(w * 0.9, 0.62), "color": PAD_COLOR, "hot": PRESS_COLOR, "guide": FOCUS_COLOR})
		_add_plane(Vector2(w, 0.84), Vector3(x, 0.02, PAD_Z), mat)
		_pad_mats.append(mat)
		var label := Label3D.new()
		label.font = pad_font
		label.pixel_size = PAD_PIXEL
		label.outline_size = 0
		label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		label.position = Vector3(x, 0.045, PAD_Z)
		label.modulate = LABEL_COLOR
		label.render_priority = ORDER_NOTE
		add_child(label)
		_pad_labels.append(label)
		var beam := Node3D.new()
		beam.position = Vector3(x, 0.0, 0.0)
		beam.visible = false      # 첫 프레임에 네 레인이 켜진 채로 보이지 않게
		add_child(beam)
		_add_beam(beam, Vector2(w * 0.96, 10.0), Vector3(0.0, 0.06, -5.0), true, 0.3, 2.2)
		_add_beam(beam, Vector2(w * 0.96, 2.6), Vector3(0.0, 1.3, 0.0), false, 0.16, 2.4)
		_beams.append(beam)
	refresh_keys()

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
			if part[0] == 0.0 and i == pts.size() - 2:
				continue      # 레일의 바깥 옆면: 카메라에서는 등진 면인데 1픽셀도 안 되게 비쳐 점선으로 보인다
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

## 길과 옆 판 아래쪽을 따라가는 검은 가림막. 길은 반투명 재질이라 뒤의 회랑/물/하늘이 다 계산된 뒤 덮인다. 불투명한 면을 바로 밑에 깔아 그 계산을 없앤다.
## 옆 판의 바깥쪽 끝까지는 덮지 않는다: 물이 화면을 읽어 비추므로 가장자리가 물에 검게 비칠 수 있다.
func _add_cover(half: float) -> void:
	var tilt: float = deg_to_rad(SIDE_TILT_DEG)
	var along := Vector2(cos(tilt), sin(tilt))
	var fold: Vector2 = Vector2(half + RAIL_WIDTH, 0.0) + along * SIDE_WIDTH * 0.6 - Vector2(-along.y, along.x) * 0.16
	var pts: Array[Vector2] = [Vector2(-fold.x, fold.y), Vector2(-half - RAIL_WIDTH, 0.0), Vector2(half + RAIL_WIDTH, 0.0), fold]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var a: Vector2 = pts[i] - Vector2(0.0, COVER_DROP)
		var b: Vector2 = pts[i + 1] - Vector2(0.0, COVER_DROP)
		for v: Vector3 in [Vector3(a.x, a.y, 11.0), Vector3(b.x, b.y, 11.0), Vector3(b.x, b.y, -COVER_FAR), Vector3(a.x, a.y, 11.0), Vector3(b.x, b.y, -COVER_FAR), Vector3(a.x, a.y, -COVER_FAR)]:
			st.add_vertex(v)
	_cover = MeshInstance3D.new()
	_cover.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = OCCLUDER_SHADER
	mat.render_priority = -100          # 회랑보다 먼저 그려야 가린다 (Mobile 렌더러는 깊이만 미리 그리는 단계가 없다)
	_cover.material_override = mat
	add_child(_cover)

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
	# 튜토리얼: 움직일 쪽을 가리키는 꺾쇠 (평소엔 숨김)
	_cue_arrow = MeshInstance3D.new()
	var am := QuadMesh.new()
	am.size = CUE_ARROW_SIZE
	_cue_arrow.mesh = am
	_cue_arrow_mat = fx_mat(CUE_ARROW_SHADER, ORDER_FX + 1, {"size": CUE_ARROW_SIZE, "color": FOCUS_COLOR})
	_cue_arrow.material_override = _cue_arrow_mat
	_cue_arrow.visible = false
	_cursor.add_child(_cue_arrow)

## 곡 시간에 맞춰 바닥 박자선과 맥동을 움직인다. 매 프레임 호출. 맥동을 돌려준다.
## 선은 앞으로 올 BPM 까지 반영해 실제 박 시각의 자리에 놓이므로 노트와 똑같이 내려온다.
## heard_ms = 튜토리얼이 노트를 세워 둔 동안 맥동이 따라갈 소리의 시각 (평소에는 NAN: now_ms 를 따른다)
func sync(now_ms: float, timing: TimingMap, speed_per_ms: float, heard_ms: float = NAN) -> float:
	var segs: Array[Vector3] = timing.segments(now_ms, now_ms + GameConst.VIEW_DEPTH / speed_per_ms)
	var lines: Array[Vector3] = []
	for s in segs:
		lines.append(Vector3((s.x - now_ms) * speed_per_ms, s.y, s.z * speed_per_ms))
	var beat: float = segs[0].y if is_nan(heard_ms) else timing.beat_in_segment(heard_ms).x
	var pulse: float = pow(1.0 - fposmod(beat, 1.0), 3.0)
	_set_lines(lines, now_ms * speed_per_ms, pulse)
	return pulse

## 박 수를 직접 받는 버전 (메뉴 배경용)
func sync_beats(beats: float, beat_len: float, pulse: float) -> void:
	_set_lines([Vector3(0.0, beats, beat_len)], beats * beat_len, pulse)

## lines: 구간마다 (판정선에서 시작까지 거리 m, 그 자리의 박 번호, 박 길이 m). travelled = 지금까지 지나온 거리 (금속 결)
func _set_lines(lines: Array[Vector3], travelled: float, pulse: float) -> void:
	var beats := PackedVector4Array()
	var bars := PackedVector4Array()
	beats.resize(MAX_SEGMENTS)
	bars.resize(MAX_SEGMENTS)
	var count: int = mini(lines.size(), MAX_SEGMENTS)
	for i in count:
		var s: Vector3 = lines[i]
		var bar: float = ceilf(s.y / 4.0)
		var next_bar: float = s.x + (bar * 4.0 - s.y) * s.z
		beats[i] = Vector4(s.x, s.x + (ceilf(s.y) - s.y) * s.z, s.z, next_bar)
		bars[i] = Vector4(s.x, next_bar, s.z * 4.0, fposmod(bar, 64.0))
	_floor_mat.set_shader_parameter("segments", beats)
	_floor_mat.set_shader_parameter("segment_count", count)
	_floor_mat.set_shader_parameter("pulse", pulse)
	for m in _side_mats:
		m.set_shader_parameter("segments", bars)
		m.set_shader_parameter("segment_count", count)
		m.set_shader_parameter("travel", fposmod(travelled, GRAIN_LOOP))
		m.set_shader_parameter("pulse", pulse)
	_hit_mat.set_shader_parameter("energy", 2.2 + pulse * 1.4)

func _process(delta: float) -> void:
	_cover.visible = is_zero_approx(rotation.z)      # 연출로 길이 돌 때는 투명해지는 자리가 달라진다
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
	_update_cue(delta)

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

## 튜토리얼 강조 (TutorialCue 결과). keys = 레인별 정도, air = (정도, 움직일 쪽). 매 프레임 넘긴다.
func set_cue(keys: Vector4, air: Vector2) -> void:
	_cue_target = keys
	_air_target = air

func _update_cue(delta: float) -> void:
	for m in _air_mats:
		m.set_shader_parameter("color", AIR_LINE_COLOR.lerp(ALERT_COLOR, _alert * 0.7))
		m.set_shader_parameter("energy", 1.8 + 1.5 * _alert)
	if _cursor_mat == null or _pad_mats.is_empty():
		return      # 메뉴의 길에는 키 패드와 커서가 없다
	key_cue = key_cue.lerp(_cue_target, 1.0 - exp(-delta * 18.0))
	_air_cue = _air_cue.lerp(_air_target, 1.0 - exp(-delta * 10.0))
	for i in _pad_mats.size():
		_pad_mats[i].set_shader_parameter("cue", key_cue[i])
		var base: Color = LABEL_COLOR.lerp(FOCUS_TEXT, minf(key_cue[i] * 2.0, 1.0))
		_pad_labels[i].modulate = base.lerp(Color.WHITE, _press_target[i])
	_cue_arrow.visible = _air_cue.x * absf(_air_cue.y) > 0.01
	_cue_arrow_mat.set_shader_parameter("level", _air_cue.x)
	_cue_arrow_mat.set_shader_parameter("dir", _air_cue.y)
	if not _cursor_out:
		var c: Color = CURSOR_COLOR.lerp(FOCUS_COLOR, _air_cue.x)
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
		_pad_labels[lane].modulate = Color.WHITE if pressed else LABEL_COLOR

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

## 긴 키 이름(Space)은 패드 폭에 맞춰 줄인다
func _set_pad_text(label: Label3D, text: String) -> void:
	label.text = text
	label.font_size = LaneKeys.fit(label.font, text, PAD_FONT_SIZE, GameConst.LANE_WIDTH * 0.72 / PAD_PIXEL)

## 패드의 글자를 지금 키로 쓴다 (컨트롤러 모드에서는 버튼 번호 1 2 3 4)
func refresh_keys() -> void:
	var key_names: PackedStringArray = Settings.key_labels()
	for i in _pad_labels.size():
		_set_pad_text(_pad_labels[i], key_names[i])
