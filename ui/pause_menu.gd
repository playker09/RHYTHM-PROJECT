class_name PauseMenu
extends CanvasLayer
## 일시정지 메뉴. 왼쪽 = 메뉴, 오른쪽 = 배속(←→, 1 2, 마우스). 설정은 SettingsPanel 을 띄운다.

signal resume_requested
signal retry_requested
signal quit_requested
signal settings_changed

var quit_name: String = "곡 선택으로"      # 나가면 어디로 가는지. add_child 전에 정한다

var _root: Control
var _list: MenuList
var _where: Label                    # 멈춘 곡
var _dial: _Dial                     # 일식 원반: 멈춘 위치
var _speed: _Speed                   # 배속: 바꾸면 뒤에 멈춰 있는 노트의 간격이 바로 바뀐다
var _settings: SettingsPanel

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(App.SLIDER_GROUP)
	visible = false

	_root = Control.new()
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	# 멈춘 노트의 자리가 그대로 보이게 어둡게만 덮고(HUD 글자는 Game 이 숨긴다), 글자가 있는 왼쪽만 짙게 한다
	var veil := Ui.backdrop(0.0, Color(0.012, 0.01, 0.026, 0.52))
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(veil)
	var side := SoftShade.new(0.9, true)
	Ui.place(side, 0.0, 0.0, 0.62, 1.0)
	_root.add_child(side)
	var right := SoftShade.new(0.85, true, true)
	Ui.place(right, 0.62, 0.0, 1.0, 1.0)
	_root.add_child(right)

	_dial = _Dial.new()
	_root.add_child(_dial)

	var head := Ui.vbox(0)
	Ui.place(head, 0.0, 0.5, 0.36, 0.5, 72.0, -222.0, 0.0, -124.0)      # 긴 제목이 원반을 가로지르지 않게
	_root.add_child(head)
	head.add_child(Ui.t("일시정지", 40, Ui.TEXT, 700))
	_where = Ui.t("", 15, Ui.TEXT_2)
	Ui.ellipsis(_where)
	head.add_child(_where)

	_list = MenuList.new()
	_list.setup([
		{"id": "resume", "name": "계속하기"},
		{"id": "retry", "name": "다시 시작"},
		{"id": "settings", "name": "설정"},
		{"id": "quit", "name": quit_name},
	], 32, 58.0, false)
	Ui.place(_list, 0.0, 0.5, 0.45, 0.5, 0.0, -116.0, 0.0, 116.0)      # 왼쪽만: 배속 근처를 눌러도 메뉴가 골라지지 않게
	_root.add_child(_list)
	_list.activated.connect(_on_activated)
	_name_keys()
	Settings.controller_changed.connect(_name_keys)

	_speed = _Speed.new()
	Ui.place(_speed, 1.0, 0.5, 1.0, 0.5, -72.0 - _Speed.W, -116.0, -72.0, 64.0)
	_root.add_child(_speed)
	_speed.changed.connect(func(): settings_changed.emit())

	var foot := Ui.hints([["↑↓", "선택"], ["Enter", "확인"], ["←→", "배속"], ["Esc", "계속하기"]],
		[["A", "위"], ["S", "계속하기"], ["D", "확인"], ["F", "아래"], [PadCap.KNOB, "배속"]])
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 72.0, -60.0, 0.0, -28.0)
	_root.add_child(foot)

	_settings = SettingsPanel.new()
	add_child(_settings)
	_settings.changed.connect(func():
		_speed.refresh()
		settings_changed.emit())

## 메뉴 이름 옆의 단축키 (컨트롤러에는 다시 시작 버튼이 따로 없다)
func _name_keys() -> void:
	_list.set_sub(0, "S" if Settings.controller else "Esc")
	_list.set_sub(1, "" if Settings.controller else "R")

func _input(event: InputEvent) -> void:
	if not visible or _settings.is_open() or App.is_busy():      # 다시 시작/나가기를 고른 뒤 화면이 넘어가는 동안은 받지 않는다
		return
	if event is InputEventKey and event.pressed:
		var k := event as InputEventKey
		if k.physical_keycode in [KEY_LEFT, KEY_1, KEY_RIGHT, KEY_2]:      # 누르고 있으면 계속 바뀐다
			get_viewport().set_input_as_handled()
			_speed.nudge(-1 if k.physical_keycode in [KEY_LEFT, KEY_1] else 1)
			return
		if k.echo:
			return
		if k.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			App.sfx("back")
			resume_requested.emit()
		elif k.physical_keycode == KEY_R:
			get_viewport().set_input_as_handled()
			retry_requested.emit()
		elif _list.handle_key(k) and is_inside_tree():
			# "다시 시작"을 고르면 씬이 바로 다시 로드돼 이 노드가 트리에서 빠진다
			get_viewport().set_input_as_handled()

## 컨트롤러 슬라이더가 from 에서 to 로 움직였다 (App)
func take_slider(from: float, to: float) -> bool:
	if not visible or _settings.is_open():
		return false
	_speed.slide(from, to)
	return true

## title = 멈춘 곡, now_ms / end_ms = 멈춘 위치와 곡 길이, disc = 일식 원반 자리를 주는 함수 (Stage.eclipse_rect. 멈춘 동안 창 크기가 바뀌어도 따라간다)
func open_pause(title: String, now_ms: float, end_ms: float, disc: Callable) -> void:
	_where.text = title
	_dial.setup(now_ms, end_ms, disc)
	_speed.refresh()
	visible = true
	_list.select(0, false)
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.14)

func close() -> void:
	visible = false

func _on_activated(id: String) -> void:
	match id:
		"resume":
			App.sfx("confirm")
			resume_requested.emit()
		"retry":
			App.sfx("confirm")
			retry_requested.emit()
		"settings":
			_settings.open()
		"quit":
			App.sfx("back")
			quit_requested.emit()

## 배속: 값, 좌우 꺾쇠, 선 위의 마름모(설정 화면의 슬라이더와 같은 모양). 꺾쇠를 누르거나 선을 끌어 바꾼다.
class _Speed extends Control:
	signal changed

	const W := 228.0
	const VALUE_Y := 66.0            # 값과 꺾쇠의 가운데 높이
	const LINE_Y := 126.0
	const LINE_GRAB := 100.0         # 이 아래를 누르면 선을 잡은 것

	var _value: Label
	var _note: Label
	var _drag: bool = false
	var _hover: int = 0              # 마우스가 올라간 꺾쇠 (-1 왼쪽, 1 오른쪽)
	var _glow: float = 0.0
	var _follow := PadNav.Follow.new()

	func _ready() -> void:
		var cap := Ui.t("배속", 15, Ui.TEXT_2, 500)
		Ui.place(cap, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 24.0)
		_value = Ui.d("", 56, Ui.TEXT, 600)
		Ui.place(_value, 0.0, 0.0, 1.0, 0.0, 0.0, VALUE_Y - 36.0, 0.0, VALUE_Y + 36.0)
		_note = Ui.t("", 14, Ui.TEXT_2)
		Ui.place(_note, 0.0, 0.0, 1.0, 0.0, 0.0, LINE_Y + 20.0, 0.0, LINE_Y + 44.0)
		for l: Label in [cap, _value, _note]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			add_child(l)
		mouse_exited.connect(_set_hover.bind(0))
		refresh()

	func refresh() -> void:
		_drag = false
		_show()

	func nudge(dir: int) -> void:
		_apply(Settings.hispeed + GameConst.HISPEED_STEP * dir)

	func slide(from: float, to: float) -> void:
		_apply(_follow.move(Settings.hispeed, GameConst.HISPEED_STEP, GameConst.HISPEED_MIN, GameConst.HISPEED_MAX, from, to))

	func _apply(v: float) -> void:
		if not Settings.set_hispeed(v):
			return
		App.sfx("tab", 0.3)
		_glow = 1.0
		_show()
		changed.emit()

	func _show() -> void:
		_value.text = "%.1f" % Settings.hispeed
		_note.text = "판정선에 닿기까지 %.2f초" % (GameConst.VIEW_DEPTH / (GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed))
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			_drag = mb.pressed and mb.position.y >= LINE_GRAB
			if _drag:
				_from_x(mb.position.x)
			elif mb.pressed and _side(mb.position) != 0:
				nudge(_side(mb.position))
		elif event is InputEventMouseMotion:
			var p: Vector2 = (event as InputEventMouseMotion).position
			if _drag:
				_from_x(p.x)
			else:
				_set_hover(_side(p))

	func _side(p: Vector2) -> int:
		if p.y >= LINE_GRAB or absf(p.x - W * 0.5) < W * 0.22:
			return 0
		return -1 if p.x < W * 0.5 else 1

	func _set_hover(side: int) -> void:
		if side != _hover:
			_hover = side
			queue_redraw()

	func _from_x(x: float) -> void:
		_apply(lerpf(GameConst.HISPEED_MIN, GameConst.HISPEED_MAX, clampf(x / W, 0.0, 1.0)))

	func _process(delta: float) -> void:
		if _glow > 0.0:
			_glow = maxf(_glow - delta * 3.0, 0.0)
			queue_redraw()

	func _draw() -> void:
		var u: float = inverse_lerp(GameConst.HISPEED_MIN, GameConst.HISPEED_MAX, Settings.hispeed)
		for side: int in [-1, 1]:
			var at_end: bool = u <= 0.001 if side < 0 else u >= 0.999
			var a: float = 0.2 if at_end else (1.0 if side == _hover else 0.6)
			var c := Vector2(W * 0.5 + side * W * 0.4, VALUE_Y)
			draw_polyline(PackedVector2Array([c + Vector2(-5.0 * side, -11.0), c + Vector2(6.0 * side, 0.0), c + Vector2(-5.0 * side, 11.0)]), Color(Ui.TEXT, a), 2.4, true)
		var x: float = W * u
		draw_line(Vector2(0.0, LINE_Y), Vector2(W, LINE_Y), Color(Ui.TEXT, 0.2), 2.0)
		if x > 0.5:
			draw_polyline_colors(PackedVector2Array([Vector2(0.0, LINE_Y), Vector2(x, LINE_Y)]), PackedColorArray([Ui.VIOLET, Ui.MAGENTA]), 3.0)
		var p := Vector2(x, LINE_Y)
		Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)]), PackedColorArray([Ui.TEXT.lerp(Ui.MAGENTA, _glow)]))

## 원반 안의 멈춘 시각 + 원반을 두르는 가는 호(곡의 어디쯤인지). 결과 화면의 정확도 호와 같은 선.
class _Dial extends Control:
	const RING := 1.14
	var _now: float = 0.0
	var _end: float = 1.0
	var _rect := Rect2()
	var _disc := Callable()

	func setup(now_ms: float, end_ms: float, disc: Callable) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_now = now_ms
		_end = maxf(end_ms, 1.0)
		_disc = disc
		_rect = disc.call()
		queue_redraw()

	func _process(_delta: float) -> void:
		if is_visible_in_tree() and _disc.is_valid():
			var r: Rect2 = _disc.call()
			if not r.is_equal_approx(_rect):
				_rect = r
				queue_redraw()

	func _draw() -> void:
		var c: Vector2 = _rect.get_center()
		var r: float = _rect.size.y * 0.5
		draw_set_transform(c, 0.0, Vector2(_rect.size.x / maxf(_rect.size.y, 1.0), 1.0))
		draw_circle(Vector2.ZERO, r * 0.985, Color(0.004, 0.003, 0.008), true, -1.0, true)
		draw_arc(Vector2.ZERO, r * RING, 0.0, TAU, 128, Color(1, 1, 1, 0.16), 1.0, true)
		var a: float = -PI * 0.5 + TAU * clampf(_now / _end, 0.0, 1.0)
		if a > -PI * 0.5 + 0.01:
			draw_arc(Vector2.ZERO, r * RING, -PI * 0.5, a, 128, Color(Ui.TEXT, 0.9), 1.6, true)
		var p := Vector2.from_angle(a) * r * RING
		Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), PackedColorArray([Ui.TEXT]))
		var f: Font = Ui.font(true, 600)
		draw_string(f, Vector2(-r, 10.0), Ui.fmt_time(_now), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 46, Ui.TEXT)
		draw_string(f, Vector2(-r, 36.0), Ui.fmt_time(_end), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 16, Ui.TEXT_2)
