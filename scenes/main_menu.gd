extends Control
## 메인 메뉴. 왼쪽 = 메뉴(사선 슬랩), 오른쪽 = 일식 원반. 고른 항목의 내용(최근 곡, 지금 설정 값 등)이 원반 안과 아래에 뜬다.
## 화면의 숫자는 채보/기록/설정에서 읽은 실제 값이다.

var _world: MenuWorld
var _list: MenuList
var _settings: SettingsPanel
var _ask: ConfirmDialog
var _disc: EclipseDisc
var _info: VBoxContainer             # 원반 아래 설명
var _info_shade: SoftShade
var _info_tween: Tween
var _song: Dictionary = {}           # 최근 고른 곡 (없으면 첫 곡)

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	App.bgm_play("menu")
	_world = MenuWorld.new("menu")
	add_child(_world)
	var shade := SoftShade.new(0.8, true)
	Ui.place(shade, 0.0, 0.0, 0.55, 1.0)
	add_child(shade)
	_song = _last_song()
	_build_disc()
	_build_menu()
	_build_footer()

	_settings = SettingsPanel.new()
	add_child(_settings)
	_settings.closed.connect(func(): _show(_list.current_id()))

	# 첫 실행(또는 시연용 초기화 뒤): 튜토리얼을 할지 한 번 묻는다
	_ask = ConfirmDialog.new()
	add_child(_ask)
	_ask.answered.connect(_on_tutorial_answer)
	if not Settings.tutorial_asked:
		_ask.open("튜토리얼을 진행하시겠어요?", "약 40초 동안 기본 조작을 연습합니다. 메인 메뉴에서 언제든 다시 할 수 있습니다.")

func _build_menu() -> void:
	_list = MenuList.new()
	_list.setup([
		{"id": "play", "name": "PLAY", "sub": "곡 선택"},
		{"id": "tutorial", "name": "TUTORIAL", "sub": "조작 연습"},
		{"id": "settings", "name": "SETTINGS", "sub": "설정"},
		{"id": "quit", "name": "QUIT", "sub": "게임 종료"},
	], 54, 88.0)
	Ui.place(_list, 0.0, 0.5, 0.5, 0.5, 0.0, -190.0, 0.0, 162.0)
	add_child(_list)
	_list.activated.connect(_on_activated)
	_list.highlighted.connect(_show)
	Ui.slide_in(_list, -80.0, 0.12)

## 최근 고른 곡, 없으면 첫 곡
func _last_song() -> Dictionary:
	var songs: Array = ChartLoader.list_songs()
	for s: Dictionary in songs:
		if App.selected_chart.begins_with(String(s["dir"]) + "/"):
			return s
	return songs[0] if not songs.is_empty() else {}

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
	_disc.follow(_world.stage.eclipse_on_screen())
	var top: float = _disc.center.y + _disc.radius + 22.0
	_info.position = Vector2(_disc.center.x - 240.0, top)
	_info.size = Vector2(480.0, 0.0)
	_info_shade.position = Vector2(_disc.center.x - 330.0, top - 40.0)
	_info_shade.size = Vector2(660.0, _info.size.y + 80.0)

## 고른 메뉴 항목의 내용을 원반에 띄운다
func _show(id: String, animated: bool = true) -> void:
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
			if not _song.is_empty():
				var jacket := Jacket.new()
				jacket.set_song(String(_song["title"]), String(_song["jacket"]))
				Ui.place(jacket, 0.0, 0.0, 1.0, 1.0)
				_disc.content.add_child(jacket)
		"tutorial":
			_disc_text(Ui.d("A S D F", 38, Ui.TEXT, 600), "")
		"settings":
			_disc_text(Ui.d("%.1f" % Settings.hispeed, 62, Ui.TEXT, 600), "배속")

## 원반 한가운데의 큰 글자 + 위쪽 작은 설명
func _disc_text(big: Label, cap: String) -> void:
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Ui.place(big, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(big)
	if cap != "":
		var c := Ui.t(cap, 15, Ui.TEXT_2)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Ui.place(c, 0.0, 0.5, 1.0, 0.5, 0.0, -66.0, 0.0, -42.0)
		_disc.content.add_child(c)

func _fill_info(id: String) -> void:
	for c in _info.get_children():
		_info.remove_child(c)
		c.queue_free()
	match id:
		"play":
			_fill_song_info()
		"tutorial":
			_line(Ui.t("기본 조작을 약 40초 동안 연습합니다", 17, Ui.TEXT, 500))
		"settings":
			_line(Ui.t("싱크 오프셋 %+.0f ms" % Settings.offset_ms, 17, Ui.TEXT, 500))
			_line(Ui.t("전체 음량 %d%%" % roundi(Settings.volume * 100.0), 15, Ui.TEXT_2))
		"quit":
			_line(Ui.t("게임을 끝내고 바탕 화면으로 나갑니다", 17, Ui.TEXT, 500))

func _line(l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_child(l)

func _fill_song_info() -> void:
	if _song.is_empty():
		_line(Ui.t("곡이 없습니다. charts 폴더에 곡을 넣어 주세요", 17, Ui.TEXT, 500))
		return
	var slot: int = ChartLoader.nearest_diff(_song["diffs"], App.selected_diff)
	var diff: Dictionary = _song["diffs"][slot]
	var rec: Dictionary = App.get_record(String(diff["path"]))
	var title := Ui.song(String(_song["title"]), 28)
	Ui.ellipsis(title)
	_line(title)
	_line(Ui.t(String(_song["artist"]), 14, Ui.TEXT_2))
	_info.add_child(Ui.gap(6.0))
	var row := Ui.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_info.add_child(row)
	row.add_child(Ui.diff_chip(slot, int(diff["level"]), true, 13))
	if rec.is_empty():
		row.add_child(Ui.t("아직 기록이 없습니다", 14, Ui.TEXT_2))
	else:
		row.add_child(Ui.d(String(rec["rank"]), 20, Ui.RANK_COLORS.get(String(rec["rank"]), Ui.TEXT), 700))
		row.add_child(Ui.d(Ui.fmt_int(int(rec["score"])), 20, Ui.TEXT, 600))

func _build_footer() -> void:
	var foot := Ui.hints([["↑↓", "선택"], ["Enter", "확인"], ["Esc", "타이틀"], ["F11", "전체 화면"]])
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 72.0, -62.0, -72.0, -30.0)
	add_child(foot)
	Ui.reveal(foot, 0.4)

func _input(event: InputEvent) -> void:
	if _settings.is_open() or _ask.is_open() or App.is_busy():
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
		"quit":
			App.sfx("back")
			get_tree().quit()

func _on_tutorial_answer(yes: bool) -> void:
	Settings.tutorial_asked = true
	Settings.save_settings()
	if yes:
		App.start_tutorial()
