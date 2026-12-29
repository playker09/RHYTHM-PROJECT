class_name ConfirmDialog
extends CanvasLayer
## 예/아니오 확인 창. 화면을 가리고 가운데 왼쪽에 질문과 선택지를 띄운다(일시정지 메뉴와 같은 생김새).
## ↑↓ 선택, Enter 확인, Esc = 아니오.

signal answered(yes: bool)            # 창은 소유자가 close() 로 닫는다 (화면이 바로 넘어가면 닫지 않아도 된다)

var _root: Control
var _title: Label
var _body: Label
var _list: MenuList
var _is_open: bool = false

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_root = Control.new()
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	# 뒤 화면은 어둡게만 한다. 겹치는 글자는 소유자가 숨긴다 (MainMenu._process)
	var veil := Ui.backdrop(0.0, Color(0.012, 0.01, 0.026, 0.45))
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(veil)
	var side := SoftShade.new(0.9, true)
	Ui.place(side, 0.0, 0.0, 0.8, 1.0)
	_root.add_child(side)

	var head := Ui.vbox(10)
	Ui.place(head, 0.0, 0.5, 1.0, 0.5, 72.0, -170.0, -72.0, -50.0)
	_root.add_child(head)
	_title = Ui.t("", 40, Ui.TEXT, 700)
	head.add_child(_title)
	_body = Ui.t("", 16, Ui.TEXT_2)
	head.add_child(_body)

	_list = MenuList.new()
	_list.setup([
		{"id": "yes", "name": "예"},
		{"id": "no", "name": "아니오"},
	], 32, 58.0, false)
	Ui.place(_list, 0.0, 0.5, 1.0, 0.5, 0.0, -24.0, 0.0, 92.0)
	_root.add_child(_list)
	_list.activated.connect(func(id: String): _answer(id == "yes"))

	var foot := Ui.hints([["↑↓", "선택"], ["Enter", "확인"], ["Esc", "아니오"]],
		[["A", "위"], ["S", "아니오"], ["D", "확인"], ["F", "아래"]])
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 72.0, -60.0, 0.0, -28.0)
	_root.add_child(foot)

func open(title: String, body: String = "") -> void:
	_title.text = title
	_body.text = body
	_is_open = true
	visible = true
	_list.select(0, false)
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.2)

func is_open() -> bool:
	return _is_open

func _input(event: InputEvent) -> void:
	if not _is_open or App.is_busy():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_answer(false)
		elif _list.handle_key(k):
			get_viewport().set_input_as_handled()

func close() -> void:
	_is_open = false
	visible = false

func _answer(yes: bool) -> void:
	if not _is_open or App.is_busy():
		return
	App.sfx("confirm" if yes else "back")
	answered.emit(yes)
