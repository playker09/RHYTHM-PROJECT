extends Control
## 메인 메뉴. 왼쪽 = 메뉴(사선 슬랩), 오른쪽 = 일식 원반. 고른 항목의 내용(노트가 내려오는 길, 지금 설정 값 등)이 원반 안과 아래에 뜬다.
## 화면의 숫자는 설정에서 읽은 실제 값이다.

var _world: MenuWorld
var _list: MenuList
var _settings: SettingsPanel
var _ask: ConfirmDialog
var _sync: SyncPanel
var _disc: EclipseDisc
var _info: VBoxContainer             # 원반 아래 설명
var _info_shade: SoftShade
var _foot: Control
var _shown: String = ""              # 지금 원반에 띄운 항목
var _info_tween: Tween

func _ready() -> void:
	App.set_playing(false)
	App.bgm_play("menu")
	_world = MenuWorld.new("menu")
	add_child(_world)
	var shade := SoftShade.new(0.8, true)
	Ui.place(shade, 0.0, 0.0, 0.55, 1.0)
	add_child(shade)
	_build_disc()
	_build_menu()
	_build_footer()

	_settings = SettingsPanel.new()
	add_child(_settings)
	_settings.closed.connect(func(): _show(_list.current_id()))

	# 첫 실행(또는 시연용 초기화 뒤): 튜토리얼을 할지 한 번 묻고, 튜토리얼이 끝나면(또는 안 한다고 하면) 싱크를 맞춘다
	_ask = ConfirmDialog.new()
	add_child(_ask)
	_ask.answered.connect(_on_tutorial_answer)
	if not Settings.tutorial_asked:
		_ask.open("튜토리얼을 진행하시겠어요?", "약 3분 동안 하나씩 따라 하며 익힙니다. 메인 메뉴에서 언제든 다시 할 수 있습니다.")
	_sync = SyncPanel.new()
	add_child(_sync)
	if Settings.tutorial_asked and not Settings.sync_asked:
		_sync.open(true, true)

## 종료 항목은 두지 않는다 (시연 중 손님이 게임을 끄지 않게. 끌 때는 Alt+F4)
func _build_menu() -> void:
	_list = MenuList.new()
	_list.setup([
		{"id": "play", "name": "PLAY", "sub": "곡 선택"},
		{"id": "tutorial", "name": "TUTORIAL", "sub": "조작 연습"},
		{"id": "settings", "name": "SETTINGS", "sub": "설정"},
	], 54, 88.0)
	Ui.place(_list, 0.0, 0.5, 0.5, 0.5, 0.0, -146.0, 0.0, 118.0)
	add_child(_list)
	_list.activated.connect(_on_activated)
	_list.highlighted.connect(_show)
	Ui.slide_in(_list, -80.0, 0.12)

func _build_disc() -> void:
	_disc = EclipseDisc.new()
	add_child(_disc)
	_info_shade = SoftShade.new(0.8)
	add_child(_info_shade)
	_info = Ui.vbox(2)
	add_child(_info)
	_show("play", false)
	Ui.reveal(_disc, 0.25, 0.6)
	Ui.reveal(_info, 0.45, 0.5)

func _process(_delta: float) -> void:
	# 질문이나 싱크 맞추기가 떠 있는 동안: 메뉴 글자는 비우고, 질문이면 원반에 튜토리얼 그림만 남긴다
	var want: String = "tutorial" if _ask.is_open() else _list.current_id()
	if want != _shown:
		_show(want)
	var covered: bool = _ask.is_open() or _sync.visible
	if covered == _list.visible:
		for c: CanvasItem in [_list, _info, _info_shade, _foot]:
			c.visible = not covered
		if not covered:
			Ui.reveal(_list, 0.0, 0.25)
			Ui.reveal(_foot, 0.0, 0.25)
	_disc.follow(_world.stage.eclipse_rect())
	var top: float = _disc.center.y + _disc.radius + 22.0
	_info.position = Vector2(_disc.center.x - 240.0, top)
	_info.size = Vector2(480.0, 0.0)
	_info_shade.position = Vector2(_disc.center.x - 330.0, top - 40.0)
	_info_shade.size = Vector2(660.0, _info.size.y + 80.0)

## 고른 메뉴 항목의 내용을 원반에 띄운다
func _show(id: String, animated: bool = true) -> void:
	_shown = id
	_disc.swap(_fill_disc.bind(id), animated)
	if _info_tween != null and _info_tween.is_valid():
		_info_tween.kill()
	if not animated:
		_fill_info(id)
		return
	_info_tween = create_tween()
	_info_tween.tween_property(_info, "modulate:a", 0.0, 0.1)
	_info_tween.tween_callback(_fill_info.bind(id))
	_info_tween.tween_property(_info, "modulate:a", 1.0, 0.25)

func _fill_disc(id: String) -> void:
	match id:
		"play":
			# 일식 안에서 노트가 내려온다. 속도는 지금 설정한 배속 그대로
			var road := LanePreview.new()
			road.horizon = 0.12
			road.fit = 1.5
			road.weight = 2.2
			road.near_z = 2.6
			road.speed = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed
			Ui.place(road, 0.0, 0.0, 1.0, 1.0)
			_disc.content.add_child(road)
		"tutorial":
			_disc_glyph(MenuGlyphs.new(MenuGlyphs.Kind.CONTROLS))
		"settings":
			var dial := MenuGlyphs.new(MenuGlyphs.Kind.SPEED)
			dial.value = Settings.hispeed
			_disc_glyph(dial)
			_disc_caption("배속")

func _disc_glyph(g: MenuGlyphs) -> void:
	Ui.place(g, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(g)

## 원반 안 위쪽의 작은 설명
func _disc_caption(cap: String) -> void:
	var c := Ui.t(cap, 15, Ui.TEXT_2)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(c, 0.0, 0.5, 1.0, 0.5, 0.0, -62.0, 0.0, -38.0)
	_disc.content.add_child(c)

func _fill_info(id: String) -> void:
	for c in _info.get_children():
		_info.remove_child(c)
		c.queue_free()
	match id:
		"play":
			_line(Ui.t("곡과 난이도를 골라 플레이합니다", 17, Ui.TEXT, 500))
		"tutorial":
			_line(Ui.t("하나씩 따라 하며 조작을 익힙니다 (약 3분)", 17, Ui.TEXT, 500))
		"settings":
			_line(Ui.t("싱크 오프셋 " + Ui.signed_ms(Settings.offset_ms), 17, Ui.TEXT, 500))
			_line(Ui.t("전체 음량 %d%%" % roundi(Settings.volume * 100.0), 15, Ui.TEXT_2))

func _line(l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_child(l)

func _build_footer() -> void:
	var foot := Ui.hints([["↑↓", "선택"], ["Enter", "확인"], ["Esc", "타이틀"], ["F11", "전체 화면"]],
		[["1", "위"], ["2", "타이틀"], ["3", "확인"], ["4", "아래"]])
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 72.0, -62.0, -72.0, -30.0)
	add_child(foot)
	_foot = foot
	Ui.reveal(foot, 0.4)

func _input(event: InputEvent) -> void:
	if _settings.is_open() or _ask.is_open() or _sync.is_open() or App.is_busy():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			App.sfx("back")
			App.goto(App.TITLE_SCENE)
		elif k.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			_settings.open()
		elif _list.handle_key(k):
			get_viewport().set_input_as_handled()

func _on_activated(id: String) -> void:
	match id:
		"play":
			App.sfx("confirm")
			App.goto(App.SELECT_SCENE)
		"tutorial":
			App.sfx("confirm")
			App.start_tutorial()
		"settings":
			_settings.open()

func _on_tutorial_answer(yes: bool) -> void:
	Settings.tutorial_asked = true
	Settings.save_settings()
	if yes:
		App.start_tutorial()      # 질문은 화면이 넘어갈 때까지 둔다 (닫으면 메뉴가 잠깐 비친다)
	else:
		_ask.close()
		if not Settings.sync_asked:
			_sync.open(true)
