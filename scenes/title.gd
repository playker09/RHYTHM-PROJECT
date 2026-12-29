extends Control
## 타이틀 화면. 게임과 같은 3D 무대(일식과 검은 물) 위에 워드마크를 올린다. 글자는 물에 비친다. 아무 키나 누르면 메인 메뉴로.

const MARK_H := 96.0                 # 큰 글자 높이 (이름의 마지막 낱말)
const MARK_Y := 64.0                 # 큰 글자의 위쪽 (일식 아래에서)
const TOP_H := 34.0                  # 그 위 작은 글자 높이 (나머지 낱말)
const TRACKING := 0.24               # 글자 사이 (높이의 배수)
const TOP_TRACKING := 0.85
const NOT_START := [KEY_ESCAPE, KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT,
	KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE]      # 음량을 맞추거나 화면을 찍다가 넘어가지 않게

var _world: MenuWorld
var _logo: Control
var _mark: Wordmark
var _mirror: Wordmark
var _top: Wordmark
var _press: Control
var _press_shade: SoftShade          # 물결 줄무늬가 안내 글자를 가로지르지 않게
var _leaving: bool = false
var _t: float = 0.0

func _ready() -> void:
	App.set_playing(false)
	App.bgm_play("menu")
	_world = MenuWorld.new("title", 0.0, 0.0, false)      # 길 없이 검은 물 위에 일식과 글자만 둔다
	add_child(_world)
	_build_logo()
	_build_press()
	_build_footer()

func _build_logo() -> void:
	var words: PackedStringArray = String(ProjectSettings.get_setting("application/config/name", "")).to_upper().split(" ", false)
	var main_word: String = words[-1] if words.size() > 0 else ""
	var rest: String = " ".join(words.slice(0, -1))

	# 워드마크는 일식 바로 아래, 검은 물 위에 놓는다 (테두리 빛이 글자를 가로지르지 않게). 자리는 _process 가 일식을 따라 정한다
	_logo = Control.new()
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	var shade := SoftShade.new(0.8)
	Ui.place(shade, 0.5, 0.0, 0.5, 0.0, -620.0, -60.0, 620.0, 290.0)
	_logo.add_child(shade)
	if Wordmark.can_draw(main_word) and (rest == "" or Wordmark.can_draw(rest)):
		_mark = _add_mark(main_word, false)
		_mirror = _add_mark(main_word, true)
		_top = Wordmark.new()               # 작아서 달그림자를 칠하면 묻힌다. 흰빛 하나로 둔다
		_top.text = rest
		_top.cap_height = TOP_H
		_top.modulate = Ui.TEXT
		Ui.place(_top, 0.0, 0.0, 1.0, 0.0, 0.0, 8.0, 0.0, 8.0 + TOP_H)
		_logo.add_child(_top)
	else:
		var big := Ui.d(" ".join(words), 76, Ui.TEXT, 700, 14)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Ui.place(big, 0.0, 0.0, 1.0, 0.0, 7.0, 30.0, 7.0, 130.0)       # 자간이 마지막 글자 뒤에도 붙으므로 반만큼 민다
		_logo.add_child(big)

	# 글자가 좁게 모여 있다가 벌어진다
	_logo.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.9).set_delay(0.2)
	if _mark != null:
		for m: Wordmark in [_mark, _mirror]:
			tw.tween_property(m, "tracking", TRACKING, 1.5).from(0.06).set_delay(0.2)
		tw.tween_property(_top, "tracking", TOP_TRACKING, 1.5).from(0.4).set_delay(0.2)

## 글자 하나 벌. mirror = 물에 비친 뒤집힌 모습 (세로로 눌려 보인다)
func _add_mark(word: String, mirror: bool) -> Wordmark:
	var m := Wordmark.new()
	m.text = word
	m.cap_height = MARK_H
	m.smooth = not mirror
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/shaders/wordmark.gdshader")
	mat.set_shader_parameter("height", MARK_H)
	mat.set_shader_parameter("word", Wordmark.width_of(word, MARK_H, TRACKING))
	mat.set_shader_parameter("mirror", 1.0 if mirror else 0.0)
	m.material = mat
	m.resized.connect(func(): mat.set_shader_parameter("width", m.size.x))
	Ui.place(m, 0.0, 0.0, 1.0, 0.0, 0.0, MARK_Y, 0.0, MARK_Y + MARK_H)
	if mirror:
		m.scale.y = -0.62
		m.offset_top = MARK_Y + MARK_H * 1.62 + 5.0
		m.offset_bottom = m.offset_top + MARK_H
	_logo.add_child(m)
	return m

func _build_press() -> void:
	_press_shade = SoftShade.new(0.88, false, false, 0.5)
	Ui.place(_press_shade, 0.5, 1.0, 0.5, 1.0, -190.0, -78.0, 190.0, 12.0)
	add_child(_press_shade)
	Ui.reveal(_press_shade, 1.2, 0.9)
	_press = Ui.t("아무 버튼이나 누르세요" if Settings.controller else "아무 키나 누르세요", 18, Ui.TEXT, 500)
	(_press as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(_press, 0.0, 1.0, 1.0, 1.0, 0.0, -48.0, 0.0, -16.0)      # 아래 줄의 키 안내와 같은 높이
	add_child(_press)
	Ui.reveal(_press, 1.5, 0.6)

func _build_footer() -> void:
	var foot := Ui.hbox(0)
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 40.0, -44.0, -40.0, -18.0)
	add_child(foot)
	var ver: String = String(ProjectSettings.get_setting("application/config/version", ""))
	foot.add_child(Ui.caption(ver, Ui.TEXT_3, 12))
	foot.add_child(Ui.expander())
	foot.add_child(Ui.hints([["F11", "전체 화면"]]))
	Ui.reveal(foot, 1.8, 0.6)

func _process(delta: float) -> void:
	_t += delta
	var e: Rect2 = _world.stage.eclipse_rect()
	var x: float = e.get_center().x
	_logo.position = Vector2(x - size.x * 0.5, e.end.y + 18.0)
	_logo.size = Vector2(size.x, 160.0)
	_press.position.x = x - size.x * 0.5
	_press_shade.position.x = x - 190.0
	if _t > 2.1 and not _leaving:
		_press.modulate.a = 0.7 + 0.3 * sin(_t * 2.4)

func _input(event: InputEvent) -> void:
	if _leaving or _t < 0.5:
		return
	var go: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_F11 or k.alt_pressed:
			return
		if k.physical_keycode in NOT_START or k.keycode in NOT_START or k.ctrl_pressed:
			return
		go = true
	elif event is InputEventMouseButton and event.pressed:
		go = true
	if go:
		_leaving = true
		get_viewport().set_input_as_handled()
		App.sfx("start", 0.55)
		_press.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_property(_press, "modulate:a", 0.0, 0.08)
		tw.tween_property(_press, "modulate:a", 1.0, 0.08)
		tw.set_loops(2)
		App.goto(App.MENU_SCENE)
