class_name SyncPanel
extends CanvasLayer
## 싱크 맞추기. 메트로놈을 듣고 레인 키(또는 Space)를 누르면 소리와 판정이 어긋난 만큼을 재서 싱크 오프셋을 정한다.
## 처음 켰을 때(시연용 초기화 뒤)는 튜토리얼 다음에 뜨고, 그 뒤에는 설정의 "싱크 오프셋"에서 연다.
## 재는 동안에는 박자를 눈으로 보여 주지 않는다 (소리에만 맞추게). 다 재면 원반 안에서 노트가 새 오프셋으로 내려오고, 눌러서 확인하거나 1ms 씩 고칠 수 있다.
## 시계와 키 시각은 플레이와 같은 것을 쓴다 (Conductor.get_lane_time_ms, Judge.key_wait_ms).

signal closed

const SONG := "res://charts/tutorial/song.wav"      # 120 BPM. 박이 0초부터 정확히 놓여 있다
const BEAT_MS := LanePreview.BEAT * 1000.0
const LEAD_MS := 900.0               # 열리고 첫 박까지
const TOTAL := SyncMeter.SKIP + SyncMeter.COUNT
const IDLE_MS := 3000.0              # 이만큼 안 누르면 처음부터 다시 센다
const SETTLE_MS := 1200              # 다 재고 이만큼 지나야 컨트롤러 버튼으로 고를 수 있다
const CHECKS := 16                 # 확인할 때 평균을 내는 최근 횟수
const RING := 1.14                   # 진행 고리의 크기 (원반 반지름의 배수)
const TEXT_X := 72.0

var _back: Control                   # 바탕 (먼저 덮인다)
var _root: Control                   # 내용
var _glass: ColorRect                # 여닫는 동안의 바탕
var _solid: ColorRect                # 다 열린 뒤의 바탕
var _glow: ColorRect
var _ring: _Ring
var _disc: EclipseDisc
var _note: Label                     # 원반 아래 한 줄
var _ask: VBoxContainer              # 왼쪽: 재는 동안
var _ask_body: Label
var _done: Control                   # 왼쪽: 다 잰 뒤
var _value: Label
var _done_body: Label
var _axis: _Axis
var _list: MenuList
var _foot: HBoxContainer
var _pads: MenuGlyphs                # 원반 안: 키 네 개
var _left: Label                     # 원반 안: 남은 횟수
var _press := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

var _conductor: Conductor
var _is_open: bool = false
var _first_run: bool = false
var _measured: bool = false          # 다 쟀다 (확인하는 중)
var _taps: Array[float] = []         # 누른 시각 (ms, 오프셋 0 기준)
var _last_tap: int = 0
var _polled_us: int = 0
var _pending: float = 0.0            # 새 오프셋
var _tween: Tween
var _was_flat: bool = false          # 열기 전에 3D 가 이미 꺼져 있었는지 (설정 화면 위에 뜬 경우)

func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func is_open() -> bool:
	return _is_open

## first_run = 튜토리얼 다음에 저절로 뜬 것. instant = 화면이 가려진 동안 연다 (서서히 나타나지 않는다)
func open(first_run: bool = false, instant: bool = false) -> void:
	if _is_open:
		return
	_is_open = true
	_first_run = first_run
	if _root == null:
		_build()
	_was_flat = get_viewport().disable_3d
	App.hush_music(true)
	if is_instance_valid(_conductor):      # 닫히는 도중에 다시 열었다
		_conductor.queue_free()
	_conductor = Conductor.new()
	add_child(_conductor)
	_conductor.finished.connect(_play)
	visible = true
	_begin(false)
	if instant:
		_back.modulate.a = 1.0
		_root.modulate.a = 1.0
		_cover(true)
	else:
		App.sfx("confirm")
		_fade(true)

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	if _first_run:
		Settings.sync_asked = true
		Settings.save_settings()
	_conductor.fade_out(0.15)
	App.hush_music(false)
	_fade(false)
	_tween.chain().tween_callback(func():
		visible = false
		_conductor.queue_free())
	closed.emit()

func _exit_tree() -> void:
	if _is_open:      # 연 채로 화면이 넘어갔다 (시연용 초기화)
		get_viewport().disable_3d = false
		App.hush_music(false)

func _fade(on: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_cover(false)
	_tween = create_tween()
	Ui.fade_sheet(_tween, _back, _root, on)
	if on:
		_tween.chain().tween_callback(_cover.bind(true))

## 다 열리면 뒤가 보이지 않으므로 3D 무대를 그리지 않는다
func _cover(on: bool) -> void:
	_solid.visible = on
	_glass.visible = not on
	get_viewport().disable_3d = on or _was_flat

# --- 화면 ---
func _build() -> void:
	_back = Control.new()
	Ui.place(_back, 0.0, 0.0, 1.0, 1.0)
	add_child(_back)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	_glass = Ui.backdrop(5.0, Color(SettingsPanel.BACK, 0.965))
	_glass.mouse_filter = Control.MOUSE_FILTER_STOP
	_back.add_child(_glass)
	_solid = ColorRect.new()
	_solid.color = SettingsPanel.BACK
	Ui.place(_solid, 0.0, 0.0, 1.0, 1.0)
	_back.add_child(_solid)

	# --- 왼쪽: 재는 동안 ---
	_ask = Ui.vbox(14)
	Ui.place(_ask, 0.0, 0.5, 0.5, 0.5, TEXT_X, -112.0, 0.0, 80.0)
	_root.add_child(_ask)
	_ask.add_child(Ui.t("소리에 맞춰 누르세요", 40, Ui.TEXT, 700))
	_ask_body = Ui.t("", 17, Ui.TEXT_2)
	_ask_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask_body.add_theme_constant_override("line_spacing", 6)
	_ask.add_child(_ask_body)

	# --- 왼쪽: 다 잰 뒤 ---
	_done = Control.new()
	_done.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(_done, 0.0, 0.0, 0.5, 1.0)
	_root.add_child(_done)
	var head := Ui.vbox(0)
	Ui.place(head, 0.0, 0.5, 1.0, 0.5, TEXT_X, -232.0, 0.0, -60.0)
	_done.add_child(head)
	head.add_child(Ui.t("새 싱크 오프셋", 17, Ui.TEXT_2, 500))
	_value = Ui.d("", 72, Ui.TEXT, 600)
	head.add_child(_value)
	_done_body = Ui.t("", 16, Ui.TEXT_2)
	head.add_child(_done_body)
	_axis = _Axis.new()
	Ui.place(_axis, 0.0, 0.5, 1.0, 0.5, TEXT_X, -44.0, -40.0, 36.0)
	_done.add_child(_axis)
	_list = MenuList.new()
	_list.setup([{"id": "apply", "name": "적용"}, {"id": "again", "name": "다시 재기"}], 32, 58.0, false)
	Ui.place(_list, 0.0, 0.5, 0.8, 0.5, 0.0, 72.0, 0.0, 188.0)
	_done.add_child(_list)
	_list.activated.connect(_on_activated)

	# --- 오른쪽: 원반 ---
	_glow = ColorRect.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/shaders/eclipse_2d.gdshader")
	mat.set_shader_parameter("disc", 1.0 / SettingsPanel.GLOW_SPAN)
	_glow.material = mat
	_root.add_child(_glow)
	_disc = EclipseDisc.new()
	_root.add_child(_disc)
	_ring = _Ring.new()
	_root.add_child(_ring)
	_note = Ui.t("", 15, Ui.TEXT_2)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_note)
	_foot = Ui.hbox(0)
	Ui.place(_foot, 0.0, 1.0, 1.0, 1.0, TEXT_X, -68.0, -56.0, -22.0)
	_foot.grow_vertical = Control.GROW_DIRECTION_BEGIN      # 컨트롤러 안내는 두 줄이라 위로 자란다
	_root.add_child(_foot)

func _fill_foot(pairs: Array, pad: Array = []) -> void:
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	var hints := Ui.hints(pairs, pad)
	_foot.add_child(hints)
	_foot.add_child(Ui.expander())
	var skip := Ui.button(_leave_name())
	skip.pressed.connect(_cancel)
	skip.size_flags_vertical = Control.SIZE_SHRINK_END
	_foot.add_child(skip)

func _leave_name() -> String:
	return "건너뛰기" if _first_run else "취소"

func _fill_pads() -> void:
	_pads = MenuGlyphs.new(MenuGlyphs.Kind.KEYS)
	Ui.place(_pads, 0.0, 0.14, 1.0, 1.14)
	_disc.content.add_child(_pads)
	_left = Ui.d("", 64, Ui.TEXT, 600)
	_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(_left, 0.0, 0.5, 1.0, 0.5, 0.0, -118.0, 0.0, -38.0)
	_disc.content.add_child(_left)
	_show_left()

func _fill_road() -> void:
	_pads = null
	_left = null
	var road := LanePreview.new()
	road.horizon = 0.12
	road.fit = 1.5
	road.weight = 2.0
	road.near_z = 2.6
	road.speed = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed
	road.clock = func() -> float: return _conductor.get_draw_time_ms() - Settings.offset_ms + _pending if is_instance_valid(_conductor) else 0.0
	Ui.place(road, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(road)

func _show_left() -> void:
	if is_instance_valid(_left):
		_left.text = str(TOTAL - _taps.size())
	_ring.value = float(_taps.size()) / TOTAL

# --- 재기 ---
func _play() -> void:
	_conductor.play(load(SONG), 0.0, LEAD_MS)

## 처음부터 잰다. failed = 방금 누른 것이 고르지 않아서 다시
func _begin(failed: bool) -> void:
	_measured = false
	_taps.clear()
	_ask.visible = true
	_done.visible = false
	_ring.visible = true
	_note.text = ""
	var keys: String = " ".join(LaneKeys.labels(Settings.lane_keys))
	var space: String = "" if KEY_SPACE in Settings.lane_keys else " Space 도 됩니다."
	if Settings.controller and not failed:
		_ask_body.text = "'쿵' 소리마다 버튼 네 개 중 아무거나 한 번씩 누르세요.\n%d번 누르면 소리와 판정이 어긋난 만큼을 재서 맞춥니다." % TOTAL
	elif failed:
		_ask_body.text = "누른 박자가 고르지 않아서 정하지 못했습니다.\n소리를 몇 번 들어 보고, 한 박에 한 번씩 다시 눌러 보세요."
	else:
		_ask_body.text = "'쿵' 소리마다 %s 중 아무 키나 한 번씩 누르세요.%s\n%d번 누르면 소리와 판정이 어긋난 만큼을 재서 맞춥니다." % [keys, space, TOTAL]
	if _first_run:
		_ask_body.text += "\n\n설정의 싱크 오프셋에서 언제든 다시 할 수 있습니다."
	_fill_foot([["Esc", _leave_name()]])
	if not failed:
		_play()
		_disc.swap(_fill_pads, _root.modulate.a > 0.5 and visible and _disc.content.get_child_count() > 0)
	_show_left()

func _finish() -> void:
	var m: Dictionary = SyncMeter.measure(_taps.slice(SyncMeter.SKIP), BEAT_MS)
	if not m["ok"]:
		App.sfx("back")
		_begin(true)
		return
	_measured = true
	var late: float = roundf(m["late_ms"] + Settings.offset_ms)      # 지금 설정으로 플레이할 때
	_pending = SyncMeter.offset_for(m["late_ms"])
	_axis.setup(m["lates"], m["kept"])
	if absf(late) < 3.0:
		_done_body.text = "지금 설정(%s)이 이미 잘 맞습니다." % Ui.signed_ms(Settings.offset_ms)
	else:
		_done_body.text = "지금 설정(%s)으로는 평균 %.0f ms %s 누릅니다." % [Ui.signed_ms(Settings.offset_ms), absf(late), "늦게" if late > 0.0 else "빨리"]
	_ask.visible = false
	_done.visible = true
	_ring.visible = false
	_list.select(0, false)
	# 컨트롤러는 버튼 네 개가 메뉴를 고르는 데 쓰이므로 눌러 보는 대신 보고 듣고 확인한다
	_note.text = "소리와 노트가 맞는지 확인해 보세요" if Settings.controller else "노트에 맞춰 눌러서 확인해 보세요"
	var by_tab: bool = KEY_UP in Settings.play_keys() or KEY_DOWN in Settings.play_keys()
	var hints: Array = [["Tab" if by_tab else "↑↓", "선택"], ["Enter", "확인"], ["Esc", _leave_name()]]
	if not (KEY_LEFT in Settings.play_keys() or KEY_RIGHT in Settings.play_keys()):      # 레인에 쓰는 화살표는 노트를 치는 키다
		hints.insert(2, ["←→", "1 ms 씩 고치기"])
	_fill_foot(hints, [["1", "위"], ["2", _leave_name()], ["3", "확인"], ["4", "아래"], [PadCap.KNOB, "1 ms 씩"]])
	_disc.swap(_fill_road)
	_show_pending()
	App.sfx("confirm")

func _show_pending() -> void:
	_value.text = Ui.signed_ms(_pending)
	_axis.offset = _pending

func _nudge(step: float) -> void:
	var v: float = clampf(_pending + step, -GameConst.OFFSET_MAX_MS, GameConst.OFFSET_MAX_MS)
	if v == _pending:
		return
	_pending = v
	App.sfx("tab", 0.3)
	_show_pending()
	_show_checks()

func _tap(lane: int) -> void:
	for i in 4:
		if lane == i or lane < 0:
			_press[i] = 1.0
	var at: float = _conductor.get_lane_time_ms() - Judge.key_wait_ms(_polled_us) - Settings.offset_ms
	if at < -BEAT_MS * 0.5:
		return      # 첫 박이 나오기 전
	if _measured:
		App.sfx("hit_tap", Settings.hit_volume)      # 확인할 때는 플레이와 같은 소리가 난다
		_axis.push(SyncMeter.near(at, BEAT_MS))
		_show_checks()
		return
	_last_tap = Time.get_ticks_msec()
	_taps.append(at)
	_show_left()
	if _taps.size() >= TOTAL:
		_finish()

func _show_checks() -> void:
	if _axis.checks.is_empty():
		return
	var sum: float = 0.0
	for v in _axis.checks:
		sum += v
	_note.text = "방금 누른 %d번의 평균 %+.0f ms" % [_axis.checks.size(), sum / _axis.checks.size() + _pending]

func _on_activated(id: String) -> void:
	if not _is_open:
		return
	if id == "apply":
		Settings.offset_ms = _pending
		Settings.save_settings()
		App.sfx("confirm")
		close()
	else:
		App.sfx("confirm")
		_begin(false)

func _cancel() -> void:
	App.sfx("back")
	close()

func _process(delta: float) -> void:
	if not visible:
		return
	if is_instance_valid(_conductor):
		_conductor.get_draw_time_ms()      # 고른 시계를 프레임마다 흘린다
	_polled_us = Time.get_ticks_usec()
	if not _measured and not _taps.is_empty() and Time.get_ticks_msec() - _last_tap > IDLE_MS:
		_taps.clear()
		_show_left()
	for i in 4:
		_press[i] = maxf(_press[i] - delta * 5.0, 0.0)
	if is_instance_valid(_pads):
		_pads.presses = _press
		_pads.queue_redraw()
	var view: Vector2 = _root.size
	var r: float = minf(view.y * 0.27, view.x * 0.17)
	var c := Vector2(view.x * 0.735, view.y * 0.46)
	_disc.follow(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	_ring.place(c, r * RING)
	_glow.size = Vector2(r, r) * 2.0 * SettingsPanel.GLOW_SPAN
	_glow.position = c - _glow.size * 0.5
	_note.position = Vector2(c.x - 240.0, c.y + r * RING + 18.0)
	_note.size = Vector2(480.0, 0.0)

func _input(event: InputEvent) -> void:
	if not _is_open or App.is_busy():
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.physical_keycode == KEY_F11 or (k.alt_pressed and k.physical_keycode == KEY_ENTER) or App.is_reset_combo(k):
		return      # 전체 화면 / 시연용 초기화 (App)
	# 다 잰 뒤의 컨트롤러 버튼은 메뉴 조작이다 (App 이 바꿔 보낸다). 박자를 세느라 더 누른 것은 버린다
	if _measured and App.is_pad_key(k) and Time.get_ticks_msec() - _last_tap > SETTLE_MS:
		return
	get_viewport().set_input_as_handled()
	if not k.pressed:
		return
	if not k.echo:
		for i in GameConst.LANE_COUNT:
			if k.is_action_pressed("lane_%d" % i):
				_tap(i)
				return
	match k.physical_keycode:
		KEY_SPACE:
			if not k.echo:
				_tap(-1)
		KEY_ESCAPE:
			if not k.echo:
				_cancel()
		KEY_TAB:      # ↑↓ 를 레인에 쓰는 사람도 고를 수 있게
			if _measured and not k.echo:
				_list.step(1)
		KEY_LEFT, KEY_RIGHT:      # 누르고 있으면 계속 바뀐다
			if _measured:
				_nudge(-1.0 if k.physical_keycode == KEY_LEFT else 1.0)
		_:
			if _measured and not k.echo:
				_list.handle_key(k)

## 원반을 두르는 고리: 얼마나 눌렀는지
class _Ring extends Control:
	var value: float = 0.0:
		set(v):
			value = v
			queue_redraw()
	var _c := Vector2.ZERO
	var _r: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func place(c: Vector2, r: float) -> void:
		if c != _c or r != _r:
			_c = c
			_r = r
			queue_redraw()

	func _draw() -> void:
		draw_arc(_c, _r, 0.0, TAU, 128, Color(1, 1, 1, 0.16), 1.0, true)
		var a: float = -PI * 0.5 + TAU * value
		if value > 0.002:
			draw_arc(_c, _r, -PI * 0.5, a, 128, Color(Ui.TEXT, 0.9), 1.6, true)
		var p := _c + Vector2.from_angle(a) * _r
		Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), PackedColorArray([Ui.TEXT]))

## 누른 시각을 새 오프셋 기준으로 늘어놓은 줄: 가운데 = 정확, 왼쪽 = FAST, 오른쪽 = SLOW. 금색 = PERFECT 범위.
class _Axis extends Control:
	const SPAN_MS := 110.0
	const LIFE := 2.4                # 확인하느라 누른 눈금이 밝게 보이는 시간 (초)
	var offset: float = 0.0:
		set(v):
			offset = v
			queue_redraw()
	var checks: Array[float] = []    # 확인하느라 누른 것 (오프셋 0 기준)
	var _lates: Array[float] = []
	var _kept: Array[bool] = []
	var _age: Array[float] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(lates: Array[float], kept: Array[bool]) -> void:
		_lates = lates
		_kept = kept
		checks.clear()
		_age.clear()
		queue_redraw()

	func push(late: float) -> void:
		checks.append(late)
		_age.append(0.0)
		if checks.size() > CHECKS:
			checks.pop_front()
			_age.pop_front()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or checks.is_empty():
			return
		for i in _age.size():
			_age[i] += delta
		queue_redraw()

	func _draw() -> void:
		var y: float = size.y * 0.5
		var mid: float = size.x * 0.5
		var px: float = mid / SPAN_MS
		draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(1, 1, 1, 0.18), 1.0)
		var perfect: float = GameConst.PERFECT_MS * px
		draw_line(Vector2(mid - perfect, y), Vector2(mid + perfect, y), Color(Ui.GOLD, 0.65), 2.0)
		draw_line(Vector2(mid, y - 20.0), Vector2(mid, y + 20.0), Color(1, 1, 1, 0.8), 1.4)
		for i in _lates.size():
			_mark(mid + (_lates[i] + offset) * px, y, 9.0, Color(NoteView.TAP_COLOR, 0.75 if _kept[i] else 0.2))
		for i in checks.size():
			_mark(mid + (checks[i] + offset) * px, y, 15.0, Color(Ui.TEXT, lerpf(1.0, 0.3, clampf(_age[i] / LIFE, 0.0, 1.0))))
		var f: Font = Ui.font(true, 600)
		draw_string(f, Vector2(0.0, y + 28.0), "FAST", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Ui.TEXT_3)
		draw_string(f, Vector2(size.x - 60.0, y + 28.0), "SLOW", HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 13, Ui.TEXT_3)

	func _mark(x: float, y: float, half: float, col: Color) -> void:
		if x >= 0.0 and x <= size.x:
			draw_line(Vector2(x, y - half), Vector2(x, y + half), col, 2.0)
