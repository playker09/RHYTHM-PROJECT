class_name Stage
extends Node3D
## 무대(세계): 하늘/일식, 글로우 환경, 카메라, 석조 회랑(기둥/아치/바깥 탑), 검은 수면, 떠다니는 결정, 화면 마무리.
## 회랑의 빛은 조명 노드가 아니라 stone 셰이더가 일식 하나를 광원으로 계산한다(역광 + 대기 원근).
## 게임과 메뉴가 같은 무대를 쓴다. 판정 로직과 무관한 순수 비주얼이고 sync() 로 박자를 받는다.

const MAP_SHADER := preload("res://gameplay/shaders/atmosphere_map.gdshader")
const SKY_SHADER := preload("res://gameplay/shaders/sky.gdshader")
const SKY_PLAY_SHADER := preload("res://gameplay/shaders/sky_play.gdshader")
const ABYSS_SHADER := preload("res://gameplay/shaders/abyss.gdshader")
const ABYSS_PLAY_SHADER := preload("res://gameplay/shaders/abyss_play.gdshader")
const STONE_SHADER := preload("res://gameplay/shaders/stone.gdshader")
const STONE_TEX := preload("res://assets/textures/stone.png")
const WATER_TEX := preload("res://assets/textures/water.png")
const SHARD_SHADER := preload("res://gameplay/shaders/shard.gdshader")
const POST_SHADER := preload("res://gameplay/shaders/post.gdshader")
const POST_PLAY_SHADER := preload("res://gameplay/shaders/post_play.gdshader")
const POST_BLUR_SHADER := preload("res://gameplay/shaders/post_blur.gdshader")

const LEFT := Color(0.56, 0.48, 1.0)
const RIGHT := Color(1.0, 0.31, 0.62)
const FAR := 150.0                  # 기둥/아치가 보이기 시작하는 거리 (m)
const BAY_COUNT := 14               # 회랑 칸 수 (칸 간격 11~22m, FAR 까지 채운다)
const INNER_X := 9.8                # 안쪽 기둥 중심
const OUTER_X := 23.5               # 바깥 탑 중심
const SPRING_Y := 8.0               # 아치가 시작되는 높이
const CROWN_Y := 19.5               # 아치 꼭대기
const ABYSS_Y := -10.0

const MAP_SIZE := Vector2i(1024, 256)  # 대기 지도 크기. 세로는 atmosphere.gdshaderinc 의 MAP_ROWS 와 같은 값
const ECLIPSE_R := 0.1                # 일식 반지름 (라디안). atmosphere.gdshaderinc 와 같은 값
const PLAY_LIFT := 0.015             # 플레이 화면에서 일식을 올리는 각도: 노트가 나타나는 길 끝이 테두리 바로 아래에 오게 한다
## 카메라 구도. 게임 구도는 판정 가독성 기준이라 바꾸지 않는다.
const VIEWS := {
	"game": {"pos": Vector3(0.0, 3.7, 7.4), "at": Vector3(0.0, 0.4, -6.0), "fov": 46.0},
	# 메뉴는 망원 렌즈로 일식을 크게 잡는다. 일식 자리: 타이틀 = 가운데 위, 메인 = 오른쪽, 선곡 = 가운데 오른쪽, 결과 = 왼쪽
	"title": {"pos": Vector3(0.0, 3.4, 9.5), "at": Vector3(0.0, 0.64, -30.0), "fov": 28.0},
	"menu": {"pos": Vector3(0.6, 3.2, 9.0), "at": Vector3(-5.98, 1.67, -23.3), "fov": 32.0},
	"select": {"pos": Vector3(0.0, 3.2, 9.0), "at": Vector3(-1.27, 0.08, -24.0), "fov": 31.0},
	"result": {"pos": Vector3(0.0, 3.7, 7.4), "at": Vector3(7.93, 2.6, -24.6), "fov": 27.0},
}

var camera: Camera3D
var sun_dir := Vector2(0.58, 0.81)  # 햇빛이 새어 나오는 방향 (원반 중심에서, 위가 +). UI 가 읽어 쓴다

var _lift: float = 0.0
var _drift: float = 0.0             # 흐른 시간 (초)
var _env: Environment
var _map_mat: ShaderMaterial        # 일식 둘레의 빛을 담은 지도. 하늘/회랑/수면/결정이 읽는다
var _air_mats: Array[ShaderMaterial] = []      # 대기 값(일식 높이, 새벽 정도, 햇빛 점)을 같이 받는 머티리얼 전부
var _sky_mat: ShaderMaterial
var _abyss_mat: ShaderMaterial
var _stone_mat: ShaderMaterial
var _shard_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _light: bool = false            # 플레이 구도: 가벼운 하늘/수면/마무리 셰이더를 쓴다
var _glitch: float = 0.0            # 연출 글리치 1
var _blur: float = 0.0              # 지금 화면 흐림 (mip 단계)
var _bays: Array[Node3D] = []       # 기둥 + 아치 한 칸 (물에 비친 복사본 포함)
var _towers: Array[Node3D] = []     # 바깥 탑 (반 칸 어긋남)
var _view_pos := Vector3(0.0, 3.7, 7.4)
var _view_at := Vector3(0.0, 0.4, -6.0)
var _view_fov: float = 46.0
var _view_tween: Tween
var _post_tween: Tween

func _init() -> void:
	_build_environment()
	_build_abyss()
	_build_colonnade()
	_build_shards()
	_build_post()
	_build_map()
	_air_mats = [_map_mat, _sky_mat, _abyss_mat, _stone_mat, _shard_mat]
	for m in _air_mats:
		m.set_shader_parameter("lattice", Lattice.texture())
	set_view("game")

# --- 외부 인터페이스 ---
## 카메라 구도를 바꾼다. duration > 0 이면 부드럽게 이동.
func set_view(view: String, duration: float = 0.0) -> void:
	var v: Dictionary = VIEWS[view]
	_light = view == "game"
	_abyss_mat.shader = ABYSS_PLAY_SHADER if _light else ABYSS_SHADER
	_sky_mat.shader = SKY_PLAY_SHADER if _light else SKY_SHADER
	_pick_post()
	if _view_tween != null:
		_view_tween.kill()
	if duration <= 0.0 or not is_inside_tree():
		_view_pos = v["pos"]
		_view_at = v["at"]
		_view_fov = v["fov"]
		_apply_camera()
		return
	_view_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_property(self, "_view_pos", v["pos"], duration)
	_view_tween.tween_property(self, "_view_at", v["at"], duration)
	_view_tween.tween_property(self, "_view_fov", v["fov"], duration)

## 일식 원반이 화면에서 차지하는 자리 (px). 비스듬히 보는 구도에서는 원근 때문에 조금 납작한 타원이라 사각형으로 준다.
func eclipse_rect() -> Rect2:
	var dir := Vector3(0.0, _lift, -1.0).normalized()
	var from: Vector3 = camera.global_position
	var edge := func(axis: Vector3, angle: float) -> Vector2:
		return camera.unproject_position(from + dir.rotated(axis, angle) * 100.0)
	var left: float = edge.call(Vector3.UP, ECLIPSE_R).x
	var right: float = edge.call(Vector3.UP, -ECLIPSE_R).x
	var top: float = edge.call(Vector3.RIGHT, ECLIPSE_R).y
	var bottom: float = edge.call(Vector3.RIGHT, -ECLIPSE_R).y
	return Rect2(left, top, right - left, bottom - top)

## 일식의 빛살 길이를 바꾸는 소리. levels = SongSpectrum.levels (낮은 소리 -> 높은 소리, 0~1), amount = 전체 세기 (0 = 끔)
func set_spectrum(levels: PackedFloat32Array, amount: float) -> void:
	_map_mat.set_shader_parameter("spectrum", levels)
	_map_mat.set_shader_parameter("spectrum_amount", amount)

## 결과 화면: 달이 비켜나 해가 드러나는 정도 (0 = 개기식 그대로, 1 = 가장 많이). 회랑과 물의 빛도 새벽으로 바뀐다
func set_reveal(v: float) -> void:
	for m in _air_mats:
		m.set_shader_parameter("reveal", v)

## 떠다니는 결정을 거둔다 (글자와 그래프 뒤에 겹치지 않게)
func hide_shards(time: float) -> void:
	create_tween().tween_method(func(v: float): _shard_mat.set_shader_parameter("amount", v), 1.0, 0.0, time)

## 플레이 중에는 1: 회랑의 빛을 줄여 노트가 배경보다 먼저 보이게 한다. 메뉴는 0.
func set_calm(v: float) -> void:
	for m: ShaderMaterial in [_stone_mat, _shard_mat]:
		m.set_shader_parameter("calm", v)

## 일식을 소실점에서 이만큼 올린다 (라디안)
func set_eclipse_lift(v: float) -> void:
	_lift = v
	for m in _air_mats:
		m.set_shader_parameter("lift", v)

## 화면 마무리 값. dim = 어둡게(0~1), blur = 흐림(mip 단계).
func set_post(dim: float, blur: float, duration: float = 0.0) -> void:
	if _post_tween != null:
		_post_tween.kill()
	if duration <= 0.0 or not is_inside_tree():
		_post_mat.set_shader_parameter("dim", dim)
		_set_blur(blur)
		return
	var d0: float = _post_mat.get_shader_parameter("dim")
	var b0: float = _blur
	_post_tween = create_tween().set_parallel()
	_post_tween.tween_method(func(v: float): _post_mat.set_shader_parameter("dim", v), d0, dim, duration)
	if b0 != blur:
		_post_tween.tween_method(_set_blur, b0, blur, duration)

## 흐릴 때만 밉맵을 쓰는 셰이더로 바꾼다 (밉맵 만들기가 무겁다)
func _set_blur(v: float) -> void:
	_blur = v
	_pick_post()
	if v > 0.0:
		_post_mat.set_shader_parameter("blur", v)

func _pick_post() -> void:
	if _blur > 0.0:
		_post_mat.shader = POST_BLUR_SHADER
	else:
		_post_mat.shader = POST_PLAY_SHADER if _light and _glitch <= 0.0 else POST_SHADER

## 채보 연출 값. flash = 왼쪽/오른쪽 발광(0~1, 기둥 + 화면 가장자리 빛). 0 이면 원래 화면 그대로다.
func set_fx(flash_left: float, flash_right: float) -> void:
	_stone_mat.set_shader_parameter("flash", Vector2(flash_left, flash_right))
	_post_mat.set_shader_parameter("flash", Vector2(flash_left, flash_right))

## 연출 글리치 1: 3D 화면만 가로 띠로 밀리고 빨강/파랑이 갈라진다 (0~1). HUD 까지 찢는 글리치 2 는 GlitchView 가 그린다.
func set_glitch(v: float) -> void:
	if v == _glitch:
		return
	var swap: bool = (v > 0.0) != (_glitch > 0.0)
	_glitch = v
	if swap:
		_pick_post()
	_post_mat.set_shader_parameter("glitch", v)

## 하늘 전체 밝기 (1 = 기본)
func set_sky_energy(v: float) -> void:
	_sky_mat.set_shader_parameter("energy", v)

## 무대를 움직인다. travelled = 지금까지 지나온 거리(m), bar_len = 마디 하나의 길이(m), pulse = 박 직후 1 -> 0.
## travelled 는 끊김 없이 이어지고 bar_len 은 곡 안에서 바뀌지 않아야 한다. 아니면 기둥이 순간이동한다.
func sync(travelled: float, bar_len: float, pulse: float) -> void:
	_map_mat.set_shader_parameter("pulse", pulse)
	_sky_mat.set_shader_parameter("pulse", pulse)
	_abyss_mat.set_shader_parameter("scroll", fposmod(travelled, 64.0))
	_abyss_mat.set_shader_parameter("pulse", pulse)
	_shard_mat.set_shader_parameter("scroll", fposmod(travelled * 0.35, 180.0))
	_stone_mat.set_shader_parameter("pulse", pulse)
	# 회랑: 마디 간격(너무 촘촘하거나 성기면 2배씩 조정)으로 흘러온다
	var spacing: float = bar_len
	while spacing < 11.0:
		spacing *= 2.0
	while spacing > 22.0:
		spacing *= 0.5
	var z0: float = fposmod(travelled, spacing) + spacing
	for i in BAY_COUNT:
		_place(_bays[i], z0 - float(i) * spacing)
		_place(_towers[i], z0 - (float(i) + 0.5) * spacing)

## 대기색에 완전히 묻힌 먼 칸은 하늘과 같은 색이라 그리지 않는다 (stone 셰이더의 fog 가 1 이 되는 거리 + 메시 두께)
func _place(node: Node3D, z: float) -> void:
	node.position.z = z
	node.visible = z > -(FAR * 0.95 + 3.0)

func _process(delta: float) -> void:
	_drift += delta
	# 새어 나오는 햇빛: 오른쪽 위를 중심으로 테두리를 따라 느리게 오가고 숨 쉬듯 밝아진다 (주기가 다른 파동을 겹쳐 되풀이로 보이지 않게)
	var a: float = 0.62 + 0.42 * sin(_drift * 0.13) + 0.16 * sin(_drift * 0.31 + 1.3)      # 꼭대기에서 시계 방향으로 잰 각
	var power: float = 1.0 + 0.16 * sin(_drift * 0.71) + 0.09 * sin(_drift * 1.63 + 0.7)
	sun_dir = Vector2(sin(a), cos(a))
	for m in _air_mats:
		m.set_shader_parameter("bead", sun_dir)
	_map_mat.set_shader_parameter("bead_power", power)
	_map_mat.set_shader_parameter("drift", _drift)
	_abyss_mat.set_shader_parameter("drift", _drift)
	_apply_camera()

func _apply_camera() -> void:
	var pos: Vector3 = _view_pos
	# 16:9 보다 좁은 창에서는 옆으로 비껴 보는 정도를 줄여 일식이 화면 밖으로 나가지 않게 한다 (정면을 보는 게임/타이틀 구도는 그대로)
	var at: Vector3 = _view_at
	if is_inside_tree():
		var view: Vector2 = get_viewport().get_visible_rect().size
		at.x = _view_pos.x + (at.x - _view_pos.x) * minf(view.x / maxf(view.y, 1.0) / (16.0 / 9.0), 1.0)
	camera.fov = _view_fov
	camera.transform = Transform3D(Basis.looking_at(at - pos, Vector3.UP), pos)

# --- 구성 ---
## 대기 지도: 일식 둘레의 빛을 작은 그림으로 프레임마다 한 번만 그린다. 픽셀마다 다시 계산하지 않아 내장그래픽에서 가볍다
func _build_map() -> void:
	var vp := SubViewport.new()
	vp.size = MAP_SIZE
	vp.disable_3d = true
	vp.use_hdr_2d = true                # 1 을 넘는 빛(테두리)과 아주 어두운 색을 그대로 담는다
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_map_mat = ShaderMaterial.new()
	_map_mat.shader = MAP_SHADER
	var r := ColorRect.new()
	r.material = _map_mat
	r.size = Vector2(MAP_SIZE)
	vp.add_child(r)
	add_child(vp)
	for m: ShaderMaterial in [_sky_mat, _abyss_mat, _stone_mat, _shard_mat]:
		m.set_shader_parameter("atmo_map", vp.get_texture())

func _build_environment() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 5.0
	_env.tonemap_exposure = 1.1
	_env.glow_enabled = true
	_env.glow_intensity = 0.62
	_env.glow_bloom = 0.02
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.glow_hdr_threshold = 1.0
	_env.glow_hdr_scale = 1.4
	_env.set_glow_level(0, 0.0)
	_env.set_glow_level(1, 1.0)
	_env.set_glow_level(2, 0.9)
	_env.set_glow_level(3, 0.6)
	_env.set_glow_level(4, 0.4)
	_env.set_glow_level(5, 0.25)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	camera = Camera3D.new()
	camera.fov = 46.0
	camera.far = 400.0
	add_child(camera)

func _build_abyss() -> void:
	_abyss_mat = ShaderMaterial.new()
	_abyss_mat.shader = ABYSS_SHADER
	_abyss_mat.set_shader_parameter("ripple", WATER_TEX)
	_abyss_mat.render_priority = -8
	var pm := PlaneMesh.new()
	pm.size = Vector2(700.0, 700.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _abyss_mat
	mi.position = Vector3(0.0, ABYSS_Y, -200.0)
	add_child(mi)

func _build_colonnade() -> void:
	_stone_mat = ShaderMaterial.new()
	_stone_mat.shader = STONE_SHADER
	_stone_mat.set_shader_parameter("depth", FAR)
	_stone_mat.set_shader_parameter("surface", STONE_TEX)
	_stone_mat.set_shader_parameter("water_y", ABYSS_Y)
	_stone_mat.set_shader_parameter("rim_left", LEFT)
	_stone_mat.set_shader_parameter("rim_right", RIGHT)
	var bay: ArrayMesh = _bay_mesh()
	var tower: ArrayMesh = _tower_mesh()
	for i in BAY_COUNT:
		_bays.append(_add_mirrored(bay))
		_towers.append(_add_mirrored(tower))

## 메시와, 수면 아래로 뒤집힌 복사본(물에 비친 모습)을 한 노드에 넣는다.
func _add_mirrored(mesh: ArrayMesh) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	for flip: bool in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _stone_mat
		mi.extra_cull_margin = 24.0      # 셰이더가 일식 둘레로 꼭짓점을 옮긴다 (lens)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if flip:
			mi.scale = Vector3(1.0, -1.0, 1.0)
			mi.position.y = ABYSS_Y * 2.0
		root.add_child(mi)
	return root

## 회랑 한 칸: 좌우 기둥(받침 -> 몸통 -> 머리), 길 쪽 가는 기둥, 뾰족한 아치 두 겹, 바깥 가는 기둥까지 이어지는 옆 아치
func _bay_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sd: float in [-1.0, 1.0]:
		var x: float = sd * INNER_X
		# [높이, 반폭, 반깊이, 모서리 깎기]
		_column(st, x, 0.0, [
			[ABYSS_Y - 0.5, 1.9, 1.9, 0.25], [-6.6, 1.9, 1.9, 0.25], [-6.1, 1.45, 1.45, 0.3], [-5.4, 1.45, 1.45, 0.3],
			[-5.0, 1.0, 1.0, 0.32], [6.6, 0.86, 0.86, 0.28], [7.1, 1.2, 1.2, 0.2], [7.5, 1.2, 1.2, 0.2],
			[7.7, 1.45, 1.45, 0.16], [SPRING_Y + 0.3, 1.45, 1.45, 0.16]])
		_column(st, x - sd * 1.12, 0.0, [[-5.4, 0.2, 0.2, 0.08], [7.2, 0.2, 0.2, 0.08]])
		# 앞면의 빛 홈
		_column(st, x, 0.93, [[-4.4, 0.05, 0.1, 0.01], [6.2, 0.05, 0.02, 0.005]], Color(1.0, 0.0, 0.0))
		# 옆 회랑: 바깥 기둥과 작은 아치
		_column(st, x + sd * 8.0, 0.0, [
			[ABYSS_Y - 0.5, 1.0, 1.0, 0.2], [-6.4, 1.0, 1.0, 0.2], [-6.0, 0.6, 0.6, 0.2], [2.2, 0.55, 0.55, 0.18],
			[2.6, 0.85, 0.85, 0.14], [3.2, 0.85, 0.85, 0.14]])
		_beam(st, _arch_points(3.7, 2.8, 7.4, x + sd * 4.2), 0.32, 0.5)
	_beam(st, _arch_points(INNER_X, SPRING_Y, CROWN_Y), 0.55, 0.85)
	_beam(st, _arch_points(INNER_X - 0.85, SPRING_Y, CROWN_Y - 1.0), 0.22, 0.4)
	st.index()
	return st.commit()

func _tower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sd: float in [-1.0, 1.0]:
		var x: float = sd * OUTER_X
		_column(st, x, 0.0, [
			[ABYSS_Y - 0.5, 2.8, 2.8, 0.4], [-4.0, 2.8, 2.8, 0.4], [-3.2, 2.2, 2.2, 0.5], [11.0, 2.0, 2.0, 0.45],
			[11.6, 1.5, 1.5, 0.35], [19.0, 1.3, 1.3, 0.3], [19.5, 0.85, 0.85, 0.2], [30.0, 0.05, 0.05, 0.01]])
	st.index()
	return st.commit()

## 두 원호가 만나는 뾰족한 아치의 중심선. 높이(y1 - y0)가 half 보다 커야 뾰족하다.
func _arch_points(half: float, y0: float, y1: float, cx: float = 0.0) -> Array[Vector2]:
	var rise: float = y1 - y0
	var r: float = (half * half + rise * rise) / (2.0 * half)      # 양 끝에서 수직으로 시작하는 원호
	var end: float = asin(clampf(rise / r, 0.0, 1.0))
	var left: Array[Vector2] = []
	for i in 13:
		var a: float = end * i / 12.0
		left.append(Vector2(cx - half + r - r * cos(a), y0 + r * sin(a)))
	var out: Array[Vector2] = left.duplicate()
	for i in range(11, -1, -1):
		out.append(Vector2(2.0 * cx - left[i].x, left[i].y))
	return out

## 세로 기둥: 높이마다 모서리를 깎은 사각 단면을 쌓는다.
func _column(st: SurfaceTool, x: float, z: float, rows: Array, color: Color = Color.BLACK) -> void:
	var rings: Array = []
	var mids: Array[Vector3] = []
	for i in rows.size():
		var r: Array = rows[i]
		var prev: Array = rows[maxi(i - 1, 0)]
		# 긴 몸통은 3m 마다 나눈다 (lens 로 매끈하게 휘도록)
		var steps: int = maxi(1, ceili(absf(float(r[0]) - float(prev[0])) / 3.0))
		for k in range(1, steps + 1):
			var t: float = float(k) / steps
			var c := Vector3(x, lerpf(prev[0], r[0], t), z)
			rings.append(_ring(c, Vector3.RIGHT, Vector3.BACK, lerpf(prev[1], r[1], t), lerpf(prev[2], r[2], t), lerpf(prev[3], r[3], t)))
			mids.append(c)
	_loft(st, rings, mids, color)

## 길과 직각인 면 위의 꺾은선을 따라가는 보
func _beam(st: SurfaceTool, pts: Array[Vector2], half_t: float, half_d: float) -> void:
	var rings: Array = []
	var mids: Array[Vector3] = []
	for i in pts.size():
		var t: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var c := Vector3(pts[i].x, pts[i].y, 0.0)
		rings.append(_ring(c, Vector3(-t.y, t.x, 0.0), Vector3.BACK, half_t, half_d, half_t * 0.35))
		mids.append(c)
	_loft(st, rings, mids, Color.BLACK)

func _ring(c: Vector3, u: Vector3, v: Vector3, hu: float, hv: float, ch: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for q: Vector2 in [Vector2(hu, hv - ch), Vector2(hu - ch, hv), Vector2(ch - hu, hv), Vector2(-hu, hv - ch),
			Vector2(-hu, ch - hv), Vector2(ch - hu, -hv), Vector2(hu - ch, -hv), Vector2(hu, ch - hv)]:
		out.append(c + u * q.x + v * q.y)
	return out

func _loft(st: SurfaceTool, rings: Array, mids: Array[Vector3], color: Color) -> void:
	for i in rings.size() - 1:
		var mid: Vector3 = (mids[i] + mids[i + 1]) * 0.5
		for k in 8:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % 8]
			var c: Vector3 = rings[i + 1][(k + 1) % 8]
			var d: Vector3 = rings[i + 1][k]
			var n: Vector3 = (c - a).cross(d - b).normalized()
			if n.dot((a + b + c + d) * 0.25 - mid) < 0.0:
				n = -n
			# 앞면(바깥)이 시계 방향이 되게 감는다: 안 보이는 안쪽 면은 그리지 않는다 (stone 셰이더의 cull_back)
			var outward: bool = (b - a).cross(c - a).dot(n) < 0.0
			for p: Vector3 in ([a, b, c, a, c, d] if outward else [a, c, b, a, d, c]):
				st.set_color(color)
				st.set_normal(n)
				st.add_vertex(p)

func _build_shards() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 1.0, 0.0)
	var bottom := Vector3(0.0, -1.0, 0.0)
	var ring: Array[Vector3] = [Vector3(0.45, 0.0, 0.0), Vector3(0.0, 0.0, 0.45), Vector3(-0.45, 0.0, 0.0), Vector3(0.0, 0.0, -0.45)]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		_add_tri(st, top, b, a)
		_add_tri(st, bottom, a, b)
	var mesh: ArrayMesh = st.commit()
	_shard_mat = ShaderMaterial.new()
	_shard_mat.shader = SHARD_SHADER
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 56
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240
	for i in mm.instance_count:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var x: float = side * rng.randf_range(13.0, 60.0)
		var y: float = rng.randf_range(-6.0, 34.0)
		var z: float = rng.randf_range(-180.0, 0.0)
		var s: float = rng.randf_range(0.35, 1.9)
		var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3(s, s * rng.randf_range(1.0, 2.4), s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, y, z)))
		mm.set_instance_custom_data(i, Color(rng.randf(), 0.5 + side * 0.5 * rng.randf_range(0.4, 1.0), rng.randf(), 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _shard_mat
	mmi.custom_aabb = AABB(Vector3(-80.0, -20.0, -200.0), Vector3(160.0, 80.0, 230.0))
	add_child(mmi)

func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)

func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	var r := ColorRect.new()
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SHADER
	_post_mat.set_shader_parameter("dim", 0.0)
	r.material = _post_mat
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(r)
