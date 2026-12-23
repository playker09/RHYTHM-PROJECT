class_name HitFx
extends Node3D
## 판정 성공 이펙트. 풀로 재사용하고 판정 로직에는 관여하지 않는다.
## 레인 노트 = 판정선에서 앞뒤로 퍼지는 파문 + 작은 불티 + 낮은 빛기둥, 플릭 = 튕긴 방향으로 지나가는 빛, tick = 작은 반짝임.

const BURST_POOL := 32
const SPARK_POOL := 10
const COLUMN_POOL := 8
const LIFE := 0.34
const FLICK_LIFE := 0.42
const TICK_LIFE := 0.2
const COLUMN_LIFE := 0.24
enum Shape { LANE, FLICK, TICK }
const AIR_TILT := 1.15                # 공중 이펙트를 세우는 각도 (rad)
const COLUMN_H := 2.0
const TICK_COLOR := Color(0.55, 0.9, 1.0)
const BURST_SHADER := preload("res://gameplay/shaders/hit_burst.gdshader")
const BEAM_SHADER := preload("res://gameplay/shaders/beam.gdshader")

var _field: FieldController
var _bursts: Array[Dictionary] = []
var _next_burst: int = 0
var _sparks: Array[GPUParticles3D] = []
var _next_spark: int = 0
var _columns: Array[Dictionary] = []
var _next_column: int = 0

func setup(judge: Judge, field: FieldController) -> void:
	_field = field
	judge.judged.connect(_on_judged)
	for i in BURST_POOL:
		var mi := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(1.0, 1.0)
		mi.mesh = q
		var m := Highway.fx_mat(BURST_SHADER, Highway.ORDER_FX)
		m.set_shader_parameter("lane_w", GameConst.LANE_WIDTH)
		mi.material_override = m
		mi.visible = false
		add_child(mi)
		_bursts.append({"node": mi, "mat": m, "t": 0.0, "life": 1.0})
	for i in SPARK_POOL:
		_sparks.append(_make_sparks())
	for i in COLUMN_POOL:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(GameConst.LANE_WIDTH * 0.86, COLUMN_H)
		mi.mesh = qm
		var m := Highway.fx_mat(BEAM_SHADER, Highway.ORDER_FX, {"intensity": 0.55, "power": 2.2})
		mi.material_override = m
		mi.visible = false
		add_child(mi)
		_columns.append({"node": mi, "mat": m, "t": 0.0})

## 첫 타격 때 끊기지 않게, 화면이 와이프에 가려진 동안 이펙트를 종류마다 한 번 그려 둔다
func warm_up() -> void:
	_burst(Vector3.ZERO, Shape.LANE, Vector2.ONE, Color.WHITE, LIFE, 1.0)
	_column(Vector3.ZERO, Color.WHITE)
	for p in _sparks:
		_spark(Vector3.ZERO, Color.WHITE, p.amount, Vector3.UP)
	await get_tree().process_frame
	await get_tree().process_frame
	for it: Dictionary in _bursts + _columns:
		(it["node"] as MeshInstance3D).visible = false
	for p in _sparks:
		p.visible = false

func _make_sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 12
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.interpolate = false
	p.fract_delta = false
	p.local_coords = true
	p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	p.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 6.0, 8.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.1)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(GameConst.LANE_WIDTH * 0.32, 0.02, 0.05)
	pm.spread = 26.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.0, -1.5, 0.0)
	pm.damping_min = 4.0
	pm.damping_max = 8.0
	pm.scale_min = 0.35
	pm.scale_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.125, 0.125)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.6, 1.6, 1.6)
	m.albedo_texture = _ember_texture()
	m.no_depth_test = true
	m.render_priority = Highway.ORDER_FX
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	return p

static var _ember: GradientTexture2D
## 불티 하나: 가운데가 또렷하고 둘레가 부드러운 점
static func _ember_texture() -> GradientTexture2D:
	if _ember == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.22, 0.45, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
		_ember = GradientTexture2D.new()
		_ember.gradient = g
		_ember.width = 48
		_ember.height = 48
		_ember.fill = GradientTexture2D.FILL_RADIAL
		_ember.fill_from = Vector2(0.5, 0.5)
		_ember.fill_to = Vector2(1.0, 0.5)
	return _ember

func _on_judged(note: NoteData, grade: int, _delta: float, is_tick: bool) -> void:
	if grade == JudgeLogic.Grade.MISS:
		return
	var pos: Vector3
	var on_lane: bool = false
	match note.type:
		NoteData.Type.TAP, NoteData.Type.HOLD:
			pos = Vector3(Highway.lane_x(note.lane), 0.08, 0.0)
			on_lane = true
		NoteData.Type.FLICK:
			pos = Vector3((note.x - 0.5) * GameConst.FIELD_WIDTH, GameConst.AIR_Y, GameConst.AIR_Z)
		_:
			pos = Vector3((_field.cursor_x - 0.5) * GameConst.FIELD_WIDTH, GameConst.AIR_Y, GameConst.AIR_Z)
	if is_tick:
		if on_lane:
			_burst(pos, Shape.LANE, Vector2(GameConst.LANE_WIDTH * 1.4, 2.0), TICK_COLOR, TICK_LIFE, 0.4)
		else:
			_burst(pos, Shape.TICK, Vector2(1.4, 1.4), TICK_COLOR, TICK_LIFE, 0.5)
		return
	var color: Color = Ui.GRADE_COLORS[grade]
	var perfect: bool = grade == JudgeLogic.Grade.PERFECT
	if on_lane:
		_burst(pos, Shape.LANE, Vector2(GameConst.LANE_WIDTH * 1.5, 2.6), color, LIFE, 1.15 if perfect else 0.8)
		_column(pos, color)
		_spark(pos, color, 12 if perfect else 6, Vector3(0.0, 1.0, 0.1))
	else:
		var way: float = -1.0 if note.dir == "left" else 1.0
		var tint: Color = NoteView.FLICK_LEFT_COLOR if way < 0.0 else NoteView.FLICK_RIGHT_COLOR
		_burst(pos + Vector3(way * 0.4, 0.3, 0.0), Shape.FLICK, Vector2(maxf(note.width * GameConst.FIELD_WIDTH, 1.6) + 2.4, 1.5), tint, FLICK_LIFE, 1.3 if perfect else 0.9, way)
		_spark(pos + Vector3(way * 0.6, 0.3, 0.0), tint, 12 if perfect else 6, Vector3(way, 0.35, 0.0))

func _burst(pos: Vector3, shape: int, size: Vector2, color: Color, life: float, power: float, way: float = 1.0) -> void:
	var it: Dictionary = _bursts[_next_burst]
	_next_burst = (_next_burst + 1) % _bursts.size()
	var mi: MeshInstance3D = it["node"]
	mi.position = pos
	# 레인 이펙트는 바닥에 눕고, 공중 이펙트는 카메라 쪽으로 세운다
	mi.rotation.x = 0.0 if shape == Shape.LANE else AIR_TILT
	mi.scale = Vector3(size.x, 1.0, size.y)
	mi.visible = true
	var m: ShaderMaterial = it["mat"]
	m.set_shader_parameter("shape", float(shape))
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("dir", way)
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("progress", 0.0)
	it["t"] = 0.0
	it["life"] = life

func _spark(pos: Vector3, color: Color, amount: int, way: Vector3) -> void:
	var p: GPUParticles3D = _sparks[_next_spark]
	_next_spark = (_next_spark + 1) % _sparks.size()
	p.position = pos
	p.amount_ratio = float(amount) / float(p.amount)
	var pm := p.process_material as ParticleProcessMaterial
	pm.color = color.lerp(Color.WHITE, 0.25)
	pm.direction = way
	p.visible = true
	p.restart()
	p.emitting = true

func _column(pos: Vector3, color: Color) -> void:
	var it: Dictionary = _columns[_next_column]
	_next_column = (_next_column + 1) % _columns.size()
	var mi: MeshInstance3D = it["node"]
	mi.position = Vector3(pos.x, COLUMN_H * 0.5, 0.0)
	mi.visible = true
	(it["mat"] as ShaderMaterial).set_shader_parameter("color", color)
	it["t"] = 0.0

func _process(delta: float) -> void:
	for it in _bursts:
		var mi: MeshInstance3D = it["node"]
		if not mi.visible:
			continue
		it["t"] = float(it["t"]) + delta
		var p: float = float(it["t"]) / float(it["life"])
		if p >= 1.0:
			mi.visible = false
		else:
			(it["mat"] as ShaderMaterial).set_shader_parameter("progress", p)
	for it in _columns:
		var mi: MeshInstance3D = it["node"]
		if not mi.visible:
			continue
		it["t"] = float(it["t"]) + delta
		var p: float = float(it["t"]) / COLUMN_LIFE
		if p >= 1.0:
			mi.visible = false
		else:
			(it["mat"] as ShaderMaterial).set_shader_parameter("gain", (1.0 - p) * (1.0 - p))
