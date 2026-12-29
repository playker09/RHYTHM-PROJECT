extends Control
## 선곡 화면. 왼쪽 = 곡 휠, 가운데 = 일식 원반 안의 재킷, 그 오른쪽 = 곡 정보/난이도, 아래 = 그래프와 최고 기록.
## ↑↓ 곡, ←→ 난이도, 1/2 배속, Tab 설정, Enter 시작, Esc 뒤로.
## 컨트롤러 모드: 버튼 1 위, 2 뒤로, 3 시작, 4 아래, 노브 난이도 (App 이 위의 키로 바꿔 보낸다).
## 화면에 보이는 숫자는 전부 채보/기록에서 계산한 값이다.

const PREVIEW_DELAY := 0.35
const GRAPH_CAPTION_W := 52.0
const GRAPH_H := 40.0
const MARGIN := 56.0

var _songs: Array = []
var _index: int = 0
var _slot: int = 1                   # 지금 보여 주는 난이도 슬롯
var _busy: bool = false
var _preview_wait: float = -1.0

var _world: MenuWorld
var _wheel: _Wheel
var _disc: EclipseDisc
var _info: VBoxContainer             # 원반 오른쪽: 제목, 아티스트, BPM/길이, 난이도
var _info_shade: SoftShade
var _level_shade: SoftShade         # 목록 오른쪽 끝의 등급과 레벨 뒤 (돌기둥 모서리와 겹쳐 묻히던 것)
var _limb: ColorRect                # 재킷 위의 명암
var _detail_shade: SoftShade
var _detail: VBoxContainer           # 원반 아래: 노트 수, 그래프, 최고 기록
var _title: Label
var _artist: Label
var _bpm: Label
var _length: Label
var _tiles: Array[_DiffTile] = []
var _pad_tip: PadTip                # 난이도 아래: 레벨이 높으면 뜨는 컨트롤러 권장
var _notes: Label
var _combo: Label
var _types: HBoxContainer
var _wave: TimelineGraph
var _wave_row: Control
var _density: TimelineGraph
var _record_box: HBoxContainer
var _speed: Label
var _settings: SettingsPanel
var _start_button: Button

func _ready() -> void:
	App.set_playing(false)
	_songs = ChartLoader.list_songs()
	# 선곡 배경 음악은 고른 곡의 미리듣기가 안 나올 때만 튼다 (_process 참고)
	if _songs.is_empty():
		App.bgm_play("select")
	else:
		App.bgm_stop()
	_world = MenuWorld.new("select", 0.0, 0.0, false)
	add_child(_world)
	_world.stage.set_calm(0.8)
	var side := SoftShade.new(0.85, true)
	Ui.place(side, 0.0, 0.0, 0.5, 1.0)
	add_child(side)
	_level_shade = SoftShade.new(0.8)
	add_child(_level_shade)
	var ground := SoftShade.from_bottom(0.9)
	Ui.place(ground, 0.0, 0.42, 1.0, 1.0)
	add_child(ground)
	_build_disc()
	_build_header()
	_build_wheel()
	_layout()
	_build_footer()
	_settings = SettingsPanel.new()
	add_child(_settings)
	_settings.changed.connect(_refresh_speed)
	_refresh_speed()
	if _songs.is_empty():
		_title.text = "곡이 없습니다"
		_artist.text = "charts/<곡 폴더>/ 에 ez.json · nm.json · hd.json 을 넣어 주세요"
		return
	var last: int = 0
	for i in _songs.size():
		if App.selected_chart.begins_with(String(_songs[i]["dir"]) + "/"):
			last = i
	_wheel.setup(_songs)
	_select(last, false)
	_wheel.snap()

# ---------------- 구성 ----------------
func _build_header() -> void:
	var head := Ui.t("곡 선택", 30, Ui.TEXT, 700)
	Ui.place(head, 0.0, 0.0, 0.5, 0.0, MARGIN, 32.0, 0.0, 76.0)
	add_child(head)
	Ui.reveal(head, 0.05)

	var right := Ui.hbox(10)
	right.alignment = BoxContainer.ALIGNMENT_END
	Ui.place(right, 0.5, 0.0, 1.0, 0.0, 0.0, 30.0, -MARGIN, 70.0)
	add_child(right)
	right.add_child(Ui.t("배속", 15, Ui.TEXT_2))
	_speed = Ui.d("1.0", 26, Ui.TEXT, 600)
	right.add_child(_speed)
	Ui.reveal(right, 0.05)

func _build_wheel() -> void:
	_wheel = _Wheel.new()
	add_child(_wheel)
	_wheel.picked.connect(func(i: int):
		if i != _index:
			_select(i))
	_wheel.confirmed.connect(_start)
	Ui.reveal(_wheel, 0.1)

func _build_disc() -> void:
	_disc = EclipseDisc.new()
	add_child(_disc)

	# --- 원반 오른쪽 ---
	_info_shade = SoftShade.new(0.85)
	add_child(_info_shade)
	_info = Ui.vbox(0)
	_info.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_info)
	_title = Ui.song("", 34)
	Ui.ellipsis(_title)
	_info.add_child(_title)
	_artist = Ui.t("", 16, Ui.TEXT_2)
	Ui.ellipsis(_artist)
	_info.add_child(_artist)
	_info.add_child(Ui.gap(14.0))
	var meta := Ui.hbox(28)
	_info.add_child(meta)
	_bpm = _pair(meta, "BPM", 22)
	_length = _pair(meta, "길이", 22)
	_info.add_child(Ui.gap(22.0))
	var tiles := Ui.hbox(6)
	_info.add_child(tiles)
	for i in ChartLoader.DIFFS.size():
		var tile := _DiffTile.new()
		tile.setup(i)
		tile.pressed.connect(_set_slot.bind(i))
		tiles.add_child(tile)
		_tiles.append(tile)
	_pad_tip = PadTip.new()
	add_child(_pad_tip)

	# --- 원반 아래 ---
	_detail_shade = SoftShade.new(0.92)
	add_child(_detail_shade)
	_detail = Ui.vbox(0)
	add_child(_detail)
	var stats := Ui.hbox(28)
	_detail.add_child(stats)
	_notes = _pair(stats, "노트", 22)
	_combo = _pair(stats, "최대 콤보", 22)
	stats.add_child(Ui.expander())
	_types = Ui.hbox(16)
	stats.add_child(_types)
	_detail.add_child(Ui.gap(10.0))
	# 그래프: 위 = 소리 파형, 아래 = 노트 밀도 (시간축 동일)
	_wave = TimelineGraph.new()
	_wave.silhouette = true
	_wave_row = _graph_row("소리", _wave, GRAPH_H)
	_detail.add_child(_wave_row)
	_detail.add_child(Ui.gap(4.0))
	_density = TimelineGraph.new()
	_detail.add_child(_graph_row("노트", _density, GRAPH_H))
	_detail.add_child(Ui.gap(16.0))
	_record_box = Ui.hbox(28)
	_record_box.custom_minimum_size = Vector2(0.0, 50.0)
	_detail.add_child(_record_box)
	Ui.reveal(_disc, 0.15, 0.5)
	Ui.reveal(_info, 0.25, 0.5)
	Ui.reveal(_detail, 0.35, 0.5)

## 작은 설명 + 값을 한 줄로 붙인 묶음. 값 라벨을 돌려준다.
func _pair(parent: Control, cap: String, value_size: int, value: String = "-", color: Color = Ui.TEXT) -> Label:
	var h := Ui.hbox(8)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(h)
	h.add_child(Ui.caption(cap, Ui.TEXT_2))
	var v := Ui.d(value, value_size, color, 600)
	h.add_child(v)
	return v

## 화면 비율이 달라도 글자가 일식을 따라가도록 원반 자리에서 배치를 계산한다
func _layout() -> void:
	_disc.follow(_world.stage.eclipse_rect())
	var c: Vector2 = _disc.center
	var r: float = _disc.radius
	_wheel.position = Vector2(0.0, 92.0)
	_wheel.size = Vector2(c.x - r - 34.0, size.y - 92.0 - 84.0)
	_level_shade.position = Vector2(_wheel.size.x - 280.0, size.y * 0.12)
	_level_shade.size = Vector2(334.0, size.y * 0.86)
	var x: float = c.x + r + 40.0
	_info.position = Vector2(x, c.y - r)
	_info.size = Vector2(size.x - MARGIN - x, r * 2.0)
	_info_shade.position = _info.position + Vector2(-30.0, 0.0)
	_info_shade.size = _info.size + Vector2(MARGIN + 60.0, 0.0)
	for t in _tiles:
		t.custom_minimum_size.x = minf(112.0, (size.x - MARGIN - x - 12.0) / 3.0)
	_pad_tip.position = _tiles[0].global_position - global_position + Vector2(0.0, _tiles[0].size.y + 20.0)
	var left: float = c.x - r
	_detail.size = Vector2(size.x - MARGIN - left, 0.0)
	_detail.position = Vector2(left, size.y - 96.0 - _detail.size.y)
	_detail_shade.position = _detail.position - Vector2(120.0, 60.0)
	_detail_shade.size = _detail.size + Vector2(240.0, 120.0)

func _graph_row(caption: String, graph: TimelineGraph, height: float) -> HBoxContainer:
	var row := Ui.hbox(0)
	var cap := Ui.caption(caption, Ui.TEXT_2)
	cap.custom_minimum_size = Vector2(GRAPH_CAPTION_W, 0.0)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cap)
	graph.custom_minimum_size = Vector2(0.0, height)
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(graph)
	return row

func _build_footer() -> void:
	var foot := Ui.hbox(0)
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, MARGIN, -68.0, -MARGIN, -22.0)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN      # 컨트롤러 안내는 두 줄이라 위로 자란다
	add_child(foot)
	var hints := Ui.hints([["↑↓", "곡"], ["←→", "난이도"], ["1 2", "배속"], ["Tab", "설정"], ["Esc", "뒤로"]],
		[["1", "위"], ["2", "뒤로"], ["3", "시작"], ["4", "아래"], [PadCap.KNOB, "난이도"]])
	foot.add_child(hints)
	foot.add_child(Ui.expander())
	_start_button = Ui.button("", true)
	_start_button.custom_minimum_size = Vector2(220.0, 46.0)
	_start_button.pressed.connect(_start)
	_start_button.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(_start_button)
	_name_start()
	Settings.controller_changed.connect(_name_start)
	Ui.reveal(foot, 0.3)

func _name_start() -> void:
	_start_button.text = "시작   3" if Settings.controller else "시작   Enter"

# ---------------- 동작 ----------------
func _process(delta: float) -> void:
	_layout()
	if _preview_wait >= 0.0:
		_preview_wait = maxf(_preview_wait - delta, 0.0)
		# 화면이 넘어가는 중에는 틀지 않는다 (곡을 넘기자마자 나가면 다음 화면까지 미리듣기가 따라갔다)
		if _preview_wait == 0.0 and not App.is_busy():
			_preview_wait = -1.0
			var s: Dictionary = _songs[_index]
			if App.preview_play(String(s["audio"]), float(s["duration_ms"]) * 0.3):
				App.bgm_stop()
			else:
				App.bgm_play("select")
	# 미리듣기 재생 위치를 그래프에 표시
	var head: float = -1.0
	if not _songs.is_empty():
		var pos: float = App.preview_position_ms()
		var dur: float = float(_songs[_index]["duration_ms"])
		if pos >= 0.0 and dur > 0.0 and pos <= dur:
			head = pos / dur
	_wave.playhead = head
	_density.playhead = head
	_wheel.pulse = _world.pulse
	_pad_tip.sync(_world.beat)
	if is_instance_valid(_limb):
		(_limb.material as ShaderMaterial).set_shader_parameter("sun", _world.stage.sun_dir)

func _input(event: InputEvent) -> void:
	if _busy or _settings.is_open() or App.is_busy():
		return
	if event is InputEventKey and event.pressed:
		var k := event as InputEventKey
		var handled: bool = true
		match k.physical_keycode:
			KEY_UP:
				_move(-1)
			KEY_DOWN:
				_move(1)
			KEY_LEFT:
				_move_slot(-1)
			KEY_RIGHT:
				_move_slot(1)
			KEY_1:
				_change_speed(-GameConst.HISPEED_STEP)
			KEY_2:
				_change_speed(GameConst.HISPEED_STEP)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo and not k.alt_pressed:
					_start()
				else:
					handled = false
			KEY_TAB:
				if not k.echo:
					_settings.open()
			KEY_ESCAPE:
				if not k.echo:
					App.sfx("back")
					App.goto(App.MENU_SCENE)
			_:
				handled = false
		if handled:
			get_viewport().set_input_as_handled()

func _move(step: int) -> void:
	if _songs.size() > 1:
		_select(posmod(_index + step, _songs.size()))

func _select(i: int, with_sound: bool = true) -> void:
	_index = i
	if with_sound:
		App.sfx("move")
	var s: Dictionary = _songs[i]
	_slot = ChartLoader.nearest_diff(s["diffs"], App.selected_diff)
	_wheel.select(i)
	_title.text = String(s["title"])
	_artist.text = String(s["artist"])
	_disc.swap(_fill_disc.bind(s), with_sound)
	var lo: float = float(s["bpm"])
	var hi: float = float(s["bpm_hi"])
	_bpm.text = "%d" % roundi(lo) if is_equal_approx(lo, hi) else "%d-%d" % [roundi(lo), roundi(hi)]
	_length.text = Ui.fmt_time(float(s["duration_ms"]))
	var wave: PackedFloat32Array = s["waveform"]
	_wave.set_data(wave)
	# waveform.json 이 없는 곡: 빈 줄을 두지 않고 노트 그래프를 그만큼 키운다
	_wave_row.visible = not wave.is_empty()
	_density.custom_minimum_size.y = GRAPH_H if _wave_row.visible else GRAPH_H * 2.0
	for t in _tiles.size():
		var d: Dictionary = s["diffs"][t]
		_tiles[t].set_level(-1 if d.is_empty() else int(d["level"]))
	_refresh_diff()
	App.preview_stop()
	_preview_wait = PREVIEW_DELAY

func _fill_disc(s: Dictionary) -> void:
	var jacket := Jacket.new()
	jacket.set_song(String(s["title"]), String(s["jacket"]))
	Ui.place(jacket, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(jacket)
	_limb = ColorRect.new()
	_limb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/shaders/disc_limb.gdshader")
	_limb.material = mat
	Ui.place(_limb, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(_limb)

func _move_slot(step: int) -> void:
	if _songs.is_empty():
		return
	var diffs: Array = _songs[_index]["diffs"]
	var i: int = _slot + step
	while i >= 0 and i < diffs.size():
		if not (diffs[i] as Dictionary).is_empty():
			_set_slot(i)
			return
		i += step

func _set_slot(i: int) -> void:
	if _songs.is_empty() or i == _slot or (_songs[_index]["diffs"][i] as Dictionary).is_empty():
		return
	_slot = i
	App.selected_diff = i
	App.sfx("tab", 0.4)
	_wheel.refresh_levels()
	_refresh_diff()

## 고른 난이도의 수치/밀도/기록을 채운다
func _refresh_diff() -> void:
	for t in _tiles.size():
		_tiles[t].set_selected(t == _slot)
	_pad_tip.show_for(-1 if _slot < 0 else int(_songs[_index]["diffs"][_slot]["level"]))
	if _slot < 0:
		return
	var d: Dictionary = _songs[_index]["diffs"][_slot]
	App.preview_set_timing(d["timing"], float(d["offset_ms"]))
	var col: Color = Ui.DIFF_COLORS[_slot]
	_notes.text = Ui.fmt_int(int(d["notes"]))
	_combo.text = Ui.fmt_int(int(d["total"]))
	var c: Dictionary = d["types"]
	for old in _types.get_children():
		_types.remove_child(old)
		old.queue_free()
	for t: Array in [["탭", "tap", NoteView.TAP_COLOR], ["홀드", "hold", NoteView.HOLD_COLOR], ["필드", "field", FieldView.COLOR_NORMAL.lightened(0.2)], ["플릭", "flick", NoteView.FLICK_RIGHT_COLOR]]:
		_pair(_types, String(t[0]), 15, str(int(c[t[1]])), t[2])
	_density.color_a = col.lerp(Ui.VIOLET, 0.4)
	_density.color_b = col
	_density.set_data(d["density"])
	_fill_record(App.get_record(String(d["path"])))

func _fill_record(rec: Dictionary) -> void:
	for c in _record_box.get_children():
		_record_box.remove_child(c)
		c.queue_free()
	if rec.is_empty():
		var none := Ui.t("이 난이도는 아직 기록이 없습니다", 15, Ui.TEXT_2)
		none.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_record_box.add_child(none)
		return
	var rank: String = String(rec["rank"])
	var rank_l := Ui.d(rank, 46, Ui.RANK_COLORS.get(rank, Ui.TEXT), 700)
	rank_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_record_box.add_child(rank_l)
	var best := Ui.d(Ui.fmt_int(int(rec["score"])), 32, Ui.TEXT, 600)
	best.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_record_box.add_child(best)
	_pair(_record_box, "정확도", 19, "%.2f%%" % float(rec["rate"]))
	_pair(_record_box, "콤보", 19, Ui.fmt_int(int(rec["max_combo"])))
	_pair(_record_box, "플레이", 19, "%d" % int(rec["plays"]))
	_record_box.add_child(Ui.expander())
	if rank == "AP":
		_record_box.add_child(Ui.chip("ALL PERFECT", Ui.GOLD, true, 12))
	elif bool(rec["full_combo"]):
		_record_box.add_child(Ui.chip("FULL COMBO", Ui.CYAN, true, 12))

func _start() -> void:
	if _busy or _songs.is_empty() or _slot < 0 or App.is_busy():
		return
	_busy = true
	App.sfx("start", 0.55)
	App.start_game(String(_songs[_index]["diffs"][_slot]["path"]))

func _change_speed(step: float) -> void:
	Settings.set_hispeed(Settings.hispeed + step)
	App.sfx("tab", 0.3)
	_refresh_speed()

func _refresh_speed() -> void:
	_speed.text = "%.1f" % Settings.hispeed

# ---------------- 난이도 타일 ----------------
## 사선 타일 하나: 난이도 이름 + 레벨. 채보가 없으면 "-" 로 흐리게.
class _DiffTile extends Control:
	signal pressed

	var _slot: int = 0
	var _level: int = -1
	var _selected: bool = false
	var _name: Label
	var _lv: Label
	var _k: float = 0.0

	func setup(slot: int) -> void:
		_slot = slot
		custom_minimum_size = Vector2(112.0, 56.0)
		_name = Ui.d(Ui.DIFF_LONG[slot], 12, Ui.TEXT_2, 600, 1)
		Ui.place(_name, 0.0, 0.0, 1.0, 0.0, 20.0, 7.0, 0.0, 24.0)
		add_child(_name)
		_lv = Ui.d("-", 30, Ui.TEXT, 600, 0)
		Ui.place(_lv, 0.0, 0.0, 1.0, 1.0, 16.0, 18.0, 0.0, 0.0)
		add_child(_lv)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_level(level: int) -> void:
		_level = level
		_lv.text = str(level) if level >= 0 else "-"
		_refresh()

	func set_selected(on: bool) -> void:
		_selected = on
		_refresh()

	func _refresh() -> void:
		var col: Color = Ui.DIFF_COLORS[_slot]
		if _level < 0:
			Ui.set_color(_name, Ui.TEXT_3)
			Ui.set_color(_lv, Ui.TEXT_3)
		elif _selected:
			Ui.set_color(_name, Color(Ui.INK, 0.75))
			Ui.set_color(_lv, Ui.INK)
		else:
			Ui.set_color(_name, col)
			Ui.set_color(_lv, Ui.TEXT)
		queue_redraw()

	func _process(delta: float) -> void:
		var target: float = 1.0 if _selected and _level >= 0 else 0.0
		if not is_equal_approx(_k, target):
			_k = lerpf(_k, target, 1.0 - exp(-delta * 22.0))
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()

	func _draw() -> void:
		var col: Color = Ui.DIFF_COLORS[_slot]
		var skew: float = size.y * Ui.SLANT
		var pts := PackedVector2Array([Vector2(skew, 0.0), Vector2(size.x, 0.0), Vector2(size.x - skew, size.y), Vector2(0.0, size.y)])
		if _level < 0:
			draw_line(pts[3], pts[2], Color(1, 1, 1, 0.16), 1.0, true)
			return
		# 고르지 않은 난이도는 어두운 판 + 아래 가는 선, 고른 난이도만 색으로 찬다
		var hover: float = 0.12 if get_global_rect().has_point(get_global_mouse_position()) else 0.0
		var top: Color = Color(0.02, 0.015, 0.04, 0.55).lerp(col.lightened(0.12), _k)
		var low: Color = Color(col, 0.2 + hover).lerp(col, _k)
		Ui.smooth_poly(self, pts, PackedColorArray([top, top, low, low]))
		draw_line(pts[3], pts[2], Color(col, 0.95).lerp(Color.WHITE, _k), 2.0, true)

# ---------------- 곡 휠 ----------------
## 세로 곡 목록. 고른 곡이 가운데 흰 사선 슬랩 위에 오고 위아래 곡은 멀어질수록 흐려진다.
class _Wheel extends Control:
	signal picked(index: int)
	signal confirmed

	const ROW_H := 78.0
	const LEFT := 44.0
	const TAIL := 46.0                 # 슬랩 오른쪽 사선 꼬리 자리

	var pulse: float = 0.0
	var _songs: Array = []
	var _rows: Array[Dictionary] = []
	var _index: int = 0
	var _scroll: float = 0.0

	func _ready() -> void:
		clip_contents = true

	func setup(songs: Array) -> void:
		_songs = songs
		for s: Dictionary in songs:
			var row := Control.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.size = Vector2(520.0, ROW_H)
			add_child(row)
			var jacket := Jacket.new()
			jacket.position = Vector2(0.0, 14.0)
			jacket.size = Vector2(50.0, 50.0)
			jacket.set_song(String(s["title"]), String(s["jacket"]))
			row.add_child(jacket)
			var title := Ui.song(String(s["title"]), 21)
			title.position = Vector2(66.0, 12.0)
			Ui.ellipsis(title)
			row.add_child(title)
			var artist := Ui.t(String(s["artist"]), 13, Ui.TEXT_2)
			artist.position = Vector2(66.0, 42.0)
			Ui.ellipsis(artist)
			row.add_child(artist)
			var rank := Ui.d("", 20, Ui.TEXT, 700)
			rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(rank)
			var level := Ui.d("", 26, Ui.TEXT, 600)
			level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(level)
			_rows.append({"root": row, "title": title, "artist": artist, "rank": rank, "level": level})
		refresh_levels()

	func select(i: int) -> void:
		_index = i
		refresh_levels()

	func snap() -> void:
		_scroll = float(_index)
		_layout()

	## 고른 난이도(없으면 가까운 난이도)의 레벨과 그 채보의 최고 등급을 줄마다 다시 쓴다
	func refresh_levels() -> void:
		for i in _rows.size():
			var s: Dictionary = _songs[i]
			var slot: int = ChartLoader.nearest_diff(s["diffs"], App.selected_diff)
			var sel: bool = i == _index
			var r: Dictionary = _rows[i]
			var level: Label = r["level"]
			var rank: Label = r["rank"]
			Ui.set_color(r["title"], Ui.INK if sel else Ui.TEXT)
			Ui.set_color(r["artist"], Color(Ui.INK, 0.62) if sel else Ui.TEXT_2)
			if slot < 0:
				level.text = "-"
				rank.text = ""
				continue
			var d: Dictionary = s["diffs"][slot]
			level.text = str(int(d["level"]))
			var col: Color = Ui.DIFF_COLORS[slot]
			Ui.set_color(level, col.darkened(0.45) if sel else col)
			var rec: Dictionary = App.get_record(String(d["path"]))
			rank.text = String(rec["rank"]) if not rec.is_empty() else ""
			Ui.set_color(rank, Color(Ui.INK, 0.7) if sel else Ui.RANK_COLORS.get(rank.text, Ui.TEXT))

	func _process(delta: float) -> void:
		_scroll = lerpf(_scroll, float(_index), 1.0 - exp(-delta * 16.0))
		_layout()
		queue_redraw()

	func _layout() -> void:
		var cy: float = size.y * 0.5
		var w: float = size.x - TAIL - LEFT - 40.0        # 줄 안에서 쓸 수 있는 폭 (슬랩 안쪽)
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			(r["level"] as Label).position = Vector2(w - 44.0, 0.0)
			(r["level"] as Label).size = Vector2(44.0, ROW_H)
			(r["rank"] as Label).position = Vector2(w - 92.0, 0.0)
			(r["rank"] as Label).size = Vector2(42.0, ROW_H)
			(r["title"] as Label).size = Vector2(w - 66.0 - 98.0, 30.0)
			(r["artist"] as Label).size = Vector2(w - 66.0 - 98.0, 22.0)
			var d: float = float(i) - _scroll
			var root: Control = _rows[i]["root"]
			var near: float = clampf(1.0 - absf(d), 0.0, 1.0)
			root.position = Vector2(LEFT + near * 12.0, cy + d * ROW_H - ROW_H * 0.5)
			root.modulate.a = clampf(1.0 - absf(d) * 0.24, 0.0, 1.0)

	func _draw() -> void:
		var cy: float = size.y * 0.5
		if _rows.is_empty():
			return
		var grow: float = pulse * 3.0
		Ui.draw_slab(self, 0.0, size.x - TAIL + grow - 16.0, cy - ROW_H * 0.5 + 4.0, cy + ROW_H * 0.5 - 4.0, Ui.TEXT)

	func _gui_input(event: InputEvent) -> void:
		if not event is InputEventMouseButton or not event.pressed or _rows.is_empty():
			return
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				picked.emit(posmod(_index - 1, _rows.size()))
			MOUSE_BUTTON_WHEEL_DOWN:
				picked.emit(posmod(_index + 1, _rows.size()))
			MOUSE_BUTTON_LEFT:
				var i: int = roundi(_scroll + (mb.position.y - size.y * 0.5) / ROW_H)
				if i == _index:
					confirmed.emit()
				elif i >= 0 and i < _rows.size():
					picked.emit(i)
