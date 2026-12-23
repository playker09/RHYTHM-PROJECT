class_name PauseMenu
extends CanvasLayer
## 일시정지 메뉴. 설정은 SettingsPanel 을 띄운다.

signal resume_requested
signal retry_requested
signal quit_requested
signal settings_changed

var quit_name: String = "곡 선택으로"      # 나가면 어디로 가는지. add_child 전에 정한다

var _root: Control
var _list: MenuList
var _where: Label                    # 멈춘 곡
var _dial: _Dial                     # 일식 원반: 멈춘 위치
var _settings: SettingsPanel

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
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

	_dial = _Dial.new()
	_root.add_child(_dial)

	var head := Ui.vbox(0)
	Ui.place(head, 0.0, 0.5, 1.0, 0.5, 72.0, -222.0, 0.0, -124.0)
	_root.add_child(head)
	head.add_child(Ui.t("일시정지", 40, Ui.TEXT, 700))
	_where = Ui.t("", 15, Ui.TEXT_2)
	head.add_child(_where)

	_list = MenuList.new()
	_list.setup([
		{"id": "resume", "name": "계속하기", "sub": "Esc"},
		{"id": "retry", "name": "다시 시작", "sub": "R"},
		{"id": "settings", "name": "설정"},
		{"id": "quit", "name": quit_name},
	], 32, 58.0, false)
	Ui.place(_list, 0.0, 0.5, 1.0, 0.5, 0.0, -116.0, 0.0, 116.0)
	_root.add_child(_list)
	_list.activated.connect(_on_activated)

	var foot := Ui.hints([["↑↓", "선택"], ["Enter", "확인"], ["Esc", "계속하기"]])
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 72.0, -60.0, 0.0, -28.0)
	_root.add_child(foot)

	_settings = SettingsPanel.new()
	add_child(_settings)
	_settings.changed.connect(func(): settings_changed.emit())

func _input(event: InputEvent) -> void:
	if not visible or _settings.is_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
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

## title = 멈춘 곡, now_ms / end_ms = 멈춘 위치와 곡 길이, disc = 일식 원반 자리(화면 px, Stage.eclipse_rect())
func open_pause(title: String, now_ms: float, end_ms: float, disc: Rect2) -> void:
	_where.text = title
	_dial.setup(now_ms, end_ms, disc)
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

## 원반 안의 멈춘 시각 + 원반을 두르는 가는 호(곡의 어디쯤인지). 결과 화면의 정확도 호와 같은 선.
class _Dial extends Control:
	const RING := 1.14
	var _now: float = 0.0
	var _end: float = 1.0
	var _rect := Rect2()

	func setup(now_ms: float, end_ms: float, disc: Rect2) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_now = now_ms
		_end = maxf(end_ms, 1.0)
		_rect = disc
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
