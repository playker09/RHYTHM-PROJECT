class_name PauseMenu
extends CanvasLayer
## 일시정지 메뉴. 설정은 SettingsPanel 을 띄운다.

signal resume_requested
signal retry_requested
signal quit_requested
signal settings_changed

var _root: Control
var _list: MenuList
var _where: Label                    # 멈춘 곡과 위치
var _settings: SettingsPanel

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_root = Control.new()
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	# 멈춘 플레이 화면이 비쳐 보이게 가볍게 덮고, 글자가 있는 왼쪽만 짙게 한다
	var veil := Ui.backdrop(1.6, Color(0.02, 0.016, 0.045, 0.5))
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(veil)
	var side := SoftShade.new(0.9, true)
	Ui.place(side, 0.0, 0.0, 0.62, 1.0)
	_root.add_child(side)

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
		{"id": "quit", "name": "곡 선택으로"},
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

## where = 제목 아래에 보여 줄 곡과 위치 ("곡 이름   0:12 / 0:32")
func open_pause(where: String = "") -> void:
	_where.text = where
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
