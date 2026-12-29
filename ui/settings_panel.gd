class_name SettingsPanel
extends CanvasLayer
## 설정 화면. 어느 화면에서나 그 위에 뜬다. 왼쪽 = 항목, 오른쪽 = 고른 항목의 값과 설명, 일식 원반 안에 그 값이 하는 일을 보여 준다. 값은 즉시 저장된다.
## ↑↓ 항목, ←→ 값, Esc 닫기, 마우스 드래그 가능. 싱크 오프셋은 Enter 로 싱크 맞추기(SyncPanel)를 연다. 키 설정은 Enter 로 시작해 왼쪽 레인부터 새 키를 누른다(네 개를 다 정해야 저장).

signal changed
signal closed

const ROWS := [
	{"key": "section", "name": "플레이"},
	{"key": "speed", "name": "배속", "lo": GameConst.HISPEED_MIN, "hi": GameConst.HISPEED_MAX, "step": GameConst.HISPEED_STEP, "fmt": "%.1f",
		"help": "노트가 내려오는 속도입니다. 플레이 중에도 1, 2 키로 바꿀 수 있습니다."},
	{"key": "offset", "name": "싱크 오프셋", "lo": -GameConst.OFFSET_MAX_MS, "hi": GameConst.OFFSET_MAX_MS, "step": 1.0, "fmt": "ms", "opens": true,
		"help": "노트가 소리보다 늦게 느껴지면 + 쪽으로 올리세요.\nEnter: 소리에 맞춰 키를 눌러서 정하기"},
	{"key": "sens", "name": "마우스 감도", "lo": 0.2, "hi": 3.0, "step": 0.05, "fmt": "%.2f",
		"help": "공중 커서가 마우스 이동에 반응하는 정도입니다."},
	{"key": "keys", "name": "키 설정", "action": true,
		"help": "바닥 노트를 치는 키입니다.\nEnter 또는 클릭: 왼쪽부터 차례로 바꾸기"},
	{"key": "controller", "name": "컨트롤러 사용", "toggle": true,
		"help": "켜면 메뉴도 버튼 네 개와 노브로 움직이고, 조작 안내가 컨트롤러 기준으로 바뀝니다. 마우스 커서는 숨깁니다."},
	{"key": "section", "name": "소리와 화면"},
	{"key": "volume", "name": "전체 음량", "lo": 0.0, "hi": 1.0, "step": 0.05, "fmt": "pct",
		"help": "게임 전체 음량입니다."},
	{"key": "hit", "name": "타격음", "lo": 0.0, "hi": 1.0, "step": 0.05, "fmt": "pct",
		"help": "노트를 맞혔을 때 나는 소리의 크기입니다. 0% 로 두면 꺼집니다."},
	{"key": "fullscreen", "name": "전체 화면", "toggle": true,
		"help": "F11 또는 Alt+Enter 로도 전환할 수 있습니다."},
]

## 컨트롤러 모드일 때 대신 보여 줄 설명
const PAD_HELP := {
	"offset": "노트가 소리보다 늦게 느껴지면 + 쪽으로 올리세요.\n3번 버튼: 소리에 맞춰 버튼을 눌러서 정하기",
	"sens": "공중 커서가 마우스 이동에 반응하는 정도입니다. 슬라이더 노브는 위치를 그대로 따라가므로 영향을 받지 않습니다.",
	"keys": "컨트롤러를 쓰는 동안에는 버튼 네 개로 고정됩니다.",
	"controller": "3번 버튼을 누르면 꺼지고 키보드와 마우스 조작으로 돌아갑니다."}

const BACK := Color(0.012, 0.01, 0.026)      # 바탕. 여닫는 동안만 뒤 화면이 비친다
const BIG_SIZE := 72                # 오른쪽 큰 값의 글자 크기와 넘지 않을 폭
const BIG_WIDTH := 480.0
const GLOW_SPAN := 1.75             # 빛이 그려지는 사각형 (원반 반지름의 배수)

const GLYPHS := {
	"offset": MenuGlyphs.Kind.OFFSET, "sens": MenuGlyphs.Kind.SENS, "controller": MenuGlyphs.Kind.PAD, "keys": MenuGlyphs.Kind.KEYS,
	"volume": MenuGlyphs.Kind.VOLUME, "hit": MenuGlyphs.Kind.HIT, "fullscreen": MenuGlyphs.Kind.SCREEN}

var _back: Control                   # 바탕 (먼저 덮인다)
var _root: Control                   # 내용
var _glass: ColorRect                # 여닫는 동안의 바탕: 뒤 화면이 흐리게 비친다
var _solid: ColorRect                # 다 열린 뒤의 바탕
var _rows: Array[_Row] = []
var _index: int = 0
var _name: Label
var _big: Label
var _help: Label
var _area: Control                  # 원반이 놓일 자리
var _glow: ColorRect                 # 원반 둘레의 빛
var _disc: EclipseDisc
var _preview: LanePreview            # 원반 안: 배속
var _glyph: MenuGlyphs               # 원반 안: 나머지 항목
var _reach: float = 0.35             # 빛살 길이 (음량 항목에서는 값)
var _preview_note: Label
var _reset_keys: Button              # 키 설정 항목에서만: 기본 키로
var _open_sync: Button               # 싱크 오프셋 항목에서만: 싱크 맞추기
var _sync_panel: SyncPanel
var _capture: int = -1               # 새 키를 기다리는 레인 (-1 = 바꾸는 중이 아님)
var _draft: Array[int] = []          # 바꾸는 중인 키
var _warn: String = ""               # 방금 누른 키를 쓸 수 없는 이유
var _is_open: bool = false
var _tween: Tween

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(App.SLIDER_GROUP)
	visible = false

	_back = Control.new()
	Ui.place(_back, 0.0, 0.0, 1.0, 1.0)
	add_child(_back)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	_glass = Ui.backdrop(5.0, Color(BACK, 0.965))
	_glass.mouse_filter = Control.MOUSE_FILTER_STOP
	_back.add_child(_glass)
	_solid = ColorRect.new()
	_solid.color = BACK
	Ui.place(_solid, 0.0, 0.0, 1.0, 1.0)
	_back.add_child(_solid)

	# --- 왼쪽: 항목 ---
	var v := Ui.vbox(0)
	Ui.place(v, 0.0, 0.0, 0.5, 1.0, 56.0, 32.0, 0.0, -80.0)
	_root.add_child(v)
	v.add_child(Ui.t("설정", 30, Ui.TEXT, 700))
	for spec in ROWS:
		if String(spec["key"]) == "section":
			v.add_child(Ui.gap(18.0))
			var head := Ui.t(String(spec["name"]), 14, Ui.TEXT_2, 500)
			v.add_child(head)
			v.add_child(Ui.gap(8.0))
			continue
		var row := _Row.new()
		row.setup(spec)
		row.hovered.connect(_select_row.bind(_rows.size()))
		row.value_set.connect(_on_row_value.bind(String(spec["key"])))
		row.activated.connect(_on_row_activated.bind(String(spec["key"])))
		_rows.append(row)
		v.add_child(row)

	# --- 오른쪽: 고른 항목 ---
	var right := Ui.vbox(0)
	Ui.place(right, 0.5, 0.0, 1.0, 1.0, 96.0, 84.0, -56.0, -80.0)
	_root.add_child(right)
	_name = Ui.t("", 17, Ui.TEXT_2, 500)
	right.add_child(_name)
	_big = Ui.d("", BIG_SIZE, Ui.TEXT, 600)
	_big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_big.custom_minimum_size.y = Ui.font(true, 600).get_height(BIG_SIZE)      # 글자를 줄여도 아래가 밀리지 않게
	right.add_child(_big)
	right.add_child(Ui.gap(4.0))
	_help = Ui.t("", 16, Ui.TEXT_2)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(0.0, 52.0)
	right.add_child(_help)
	_area = Ui.expander()
	right.add_child(_area)
	_reset_keys = Ui.button("기본 키로")
	_reset_keys.custom_minimum_size = Vector2(130.0, 38.0)
	_reset_keys.position = Vector2(4.0, 6.0)
	_reset_keys.pressed.connect(_restore_keys)
	_area.add_child(_reset_keys)
	_open_sync = Ui.button("싱크 맞추기")
	_open_sync.custom_minimum_size = _reset_keys.custom_minimum_size
	_open_sync.position = _reset_keys.position
	_open_sync.pressed.connect(_on_row_activated.bind("offset"))
	_area.add_child(_open_sync)
	_sync_panel = SyncPanel.new()
	add_child(_sync_panel)
	_sync_panel.closed.connect(func():
		_sync()
		changed.emit())
	_glow = ColorRect.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ui/shaders/eclipse_2d.gdshader")
	mat.set_shader_parameter("disc", 1.0 / GLOW_SPAN)
	_glow.material = mat
	_root.add_child(_glow)
	_disc = EclipseDisc.new()
	_root.add_child(_disc)
	_preview_note = Ui.t("", 14, Ui.TEXT_2)
	_preview_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_preview_note)

	# --- 아래 ---
	var foot := Ui.hbox(0)
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, 56.0, -68.0, -56.0, -22.0)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN      # 컨트롤러 안내는 두 줄이라 위로 자란다
	_root.add_child(foot)
	var hints := Ui.hints([["↑↓", "항목"], ["←→", "값 조절"], ["Esc", "닫기"]],
		[["1", "위"], ["2", "닫기"], ["3", "켜기 / 열기"], ["4", "아래"], [PadCap.KNOB, "값 조절"]])
	foot.add_child(hints)
	foot.add_child(Ui.expander())
	var done := Ui.button("닫기", true)
	done.pressed.connect(close)
	done.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(done)

func open() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	_sync()
	_select_row(0)
	App.sfx("confirm")
	_fade(true)

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_capture = -1
	App.sfx("back")
	_fade(false)
	_tween.chain().tween_callback(func():
		visible = false
		closed.emit())

func _fade(on: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_cover(false)
	_tween = create_tween()
	Ui.fade_sheet(_tween, _back, _root, on)
	if on:
		_tween.chain().tween_callback(_cover.bind(true))

## 다 열리면 뒤 화면이 보이지 않으므로 3D 무대를 그리지 않는다 (내장그래픽에서 가장 무거운 화면이던 것이 가장 가벼워진다)
func _cover(on: bool) -> void:
	_solid.visible = on
	_glass.visible = not on
	get_viewport().disable_3d = on

func _exit_tree() -> void:
	get_viewport().disable_3d = false      # 설정을 연 채로 화면이 넘어가도(시연용 초기화) 다음 화면은 그려야 한다

func is_open() -> bool:
	return _is_open

func _input(event: InputEvent) -> void:
	if not _is_open or _sync_panel.is_open():
		return
	if _capture >= 0 and event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()      # 바꾸는 중에 누르면 취소
		_stop_capture()
		return
	if event is InputEventKey and event.pressed:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_F11 or (k.alt_pressed and k.physical_keycode == KEY_ENTER):
			_sync.call_deferred()
			return
		if App.is_reset_combo(k) or App.is_pad_key(k):      # 컨트롤러 버튼은 App 이 메뉴 키로 바꿔 다시 보낸다
			return
		get_viewport().set_input_as_handled()
		if _capture >= 0:
			if not k.echo:
				_capture_key(k.physical_keycode)
			return
		match k.physical_keycode:
			KEY_ESCAPE, KEY_TAB:
				if not k.echo:
					close()
			KEY_UP:
				_select_row(posmod(_index - 1, _rows.size()), true)
			KEY_DOWN:
				_select_row(posmod(_index + 1, _rows.size()), true)
			KEY_LEFT, KEY_RIGHT:
				# 노브를 돌리는 동안 켬/끔이 계속 뒤집히지 않게, 컨트롤러 모드의 켬/끔은 3번 버튼(D)으로만 바꾼다
				if not (Settings.controller and _rows[_index].is_toggle()):
					_rows[_index].nudge(-1 if k.physical_keycode == KEY_LEFT else 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo:
					_rows[_index].press()
			KEY_BACKSPACE:
				if not k.echo and _rows[_index].key == "keys" and not Settings.controller:
					_restore_keys()

## 컨트롤러 슬라이더가 from 에서 to 로 움직였다 (App). 싱크 오프셋은 1ms 씩 맞추는 값이라 예전처럼 ←→ 로 받는다.
func take_slider(from: float, to: float) -> bool:
	if not _is_open or _sync_panel.is_open() or _rows[_index].key == "offset":
		return false
	_rows[_index].slide(from, to)
	return true

func _on_row_activated(key: String) -> void:
	match key:
		"keys":
			if not Settings.controller:
				_start_capture()
		"offset":
			_sync_panel.open()

# --- 키 설정 ---
func _start_capture() -> void:
	_capture = 0
	_draft = Settings.lane_keys.duplicate()
	_warn = ""
	App.sfx("confirm")
	_refresh_detail()

func _stop_capture() -> void:
	_capture = -1
	App.sfx("back")
	_refresh_detail()

## 바꾸는 중에 누른 키. Esc = 취소, Enter = 이 레인은 그대로
func _capture_key(key: int) -> void:
	if key == KEY_ESCAPE:
		_stop_capture()
		return
	if key == KEY_ENTER or key == KEY_KP_ENTER:
		key = _draft[_capture]
	if not LaneKeys.is_allowed(key):
		_warn = "그 키는 게임이 다른 데 써서 고를 수 없습니다."
	elif _draft.slice(0, _capture).has(key):
		_warn = "%s 키는 이미 골랐습니다." % LaneKeys.label(key)
	else:
		_warn = ""
		_draft = LaneKeys.assign(_draft, _capture, key)
		_capture += 1
	if _warn != "":
		App.sfx("back")
	elif _capture < GameConst.LANE_COUNT:
		App.sfx("tab", 0.3)
	else:
		_capture = -1
		_save_keys(_draft)
		return
	_refresh_detail()

func _restore_keys() -> void:
	_save_keys(LaneKeys.DEFAULT)

func _save_keys(keys: Array[int]) -> void:
	Settings.set_lane_keys(keys)
	App.sfx("confirm")
	_sync()
	changed.emit()

func _process(delta: float) -> void:
	if not visible:
		return
	var r: float = minf(_area.size.y * 0.5 - 32.0, _area.size.x * 0.3)
	var c: Vector2 = _area.global_position + _area.size * 0.5
	_disc.follow(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	_glow.size = Vector2(r, r) * 2.0 * GLOW_SPAN
	_glow.position = c - _glow.size * 0.5
	_preview_note.position = Vector2(c.x - 240.0, c.y + r + 24.0)
	_preview_note.size = Vector2(480.0, 0.0)
	var key: String = _rows[_index].key
	var want: float = _read(key) if key in ["volume", "hit"] else 0.35
	_reach = lerpf(_reach, want, 1.0 - exp(-delta * 9.0))
	(_glow.material as ShaderMaterial).set_shader_parameter("reach", _reach)

## 원반 안을 고른 항목의 그림으로 채운다
func _fill_disc(key: String) -> void:
	_preview = null
	_glyph = null
	if key == "speed":
		_preview = LanePreview.new()
		_preview.horizon = 0.12
		_preview.fit = 1.5
		_preview.weight = 2.0
		_preview.near_z = 2.6
		Ui.place(_preview, 0.0, 0.0, 1.0, 1.0)
		_disc.content.add_child(_preview)
	else:
		_glyph = MenuGlyphs.new(GLYPHS[key])
		Ui.place(_glyph, 0.0, 0.0, 1.0, 1.0)
		_disc.content.add_child(_glyph)
	_refresh_detail()

func _select_row(i: int, with_sound: bool = false) -> void:
	if _capture >= 0:
		return      # 키를 바꾸는 중에는 마우스가 스쳐도 그대로 둔다
	if i != _index or _disc.content.get_child_count() == 0:
		_disc.swap(_fill_disc.bind(_rows[i].key), with_sound or i != _index)
	_index = i
	for k in _rows.size():
		_rows[k].set_selected(k == i)
	_refresh_detail()
	if with_sound:
		App.sfx("move")

func _sync() -> void:
	for r in _rows:
		r.set_value(_read(r.key))
	_refresh_detail()

func _refresh_detail() -> void:
	var r: _Row = _rows[_index]
	_name.text = r.label()
	var is_keys: bool = r.key == "keys"
	var keys: Array[int] = _draft if _capture >= 0 else Settings.play_keys()
	_big.text = " ".join(Settings.key_labels() if Settings.controller else LaneKeys.labels(keys)) if is_keys else r.value_text()
	_big.add_theme_font_size_override("font_size", LaneKeys.fit(Ui.font(true, 600), _big.text, BIG_SIZE, BIG_WIDTH))
	_help.text = PAD_HELP.get(r.key, r.help) if Settings.controller else r.help
	if _capture >= 0:
		_help.text = (_warn if _warn != "" else "왼쪽에서 %d번째 레인의 새 키를 누르세요." % (_capture + 1)) + "\nEnter 그대로 두기, Esc 취소"
	_open_sync.visible = r.key == "offset"
	_reset_keys.visible = is_keys and _capture < 0 and not Settings.controller and Settings.lane_keys != LaneKeys.DEFAULT
	var speed: float = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed
	_preview_note.text = "노트가 나타나서 판정선에 닿기까지 %.2f초" % (GameConst.VIEW_DEPTH / speed) if r.key == "speed" else ""
	if is_instance_valid(_preview):
		_preview.speed = speed
	if is_instance_valid(_glyph):
		_glyph.keys = keys
		_glyph.active = _capture
		_glyph.value = _read(r.key)

func _read(key: String) -> float:
	match key:
		"speed":
			return Settings.hispeed
		"offset":
			return Settings.offset_ms
		"sens":
			return Settings.sensitivity
		"volume":
			return Settings.volume
		"hit":
			return Settings.hit_volume
		"fullscreen":
			return 1.0 if Settings.fullscreen else 0.0
		"controller":
			return 1.0 if Settings.controller else 0.0
	return 0.0

func _on_row_value(v: float, key: String) -> void:
	match key:
		"speed":
			Settings.hispeed = v
		"offset":
			Settings.offset_ms = v
		"sens":
			Settings.sensitivity = v
		"volume":
			Settings.volume = v
			Settings.apply_audio()
		"hit":
			Settings.hit_volume = v
			App.sfx("hit_tap", v)
			if is_instance_valid(_glyph):
				_glyph.strike()
		"controller":
			Settings.set_controller(v > 0.5)
			_sync()      # 키 설정 줄도 같이 바뀐다
		"fullscreen":
			Settings.fullscreen = v > 0.5
			Settings.apply_window()
	Settings.save_settings()
	if key != "hit":
		App.sfx("tab", 0.3)
	_refresh_detail()
	changed.emit()

## 설정 한 줄: 이름 + 값 + 슬라이더(또는 토글)
class _Row extends Control:
	signal hovered
	signal value_set(v: float)
	signal activated

	const H := 54.0

	var key: String = ""
	var help: String = ""
	var _spec: Dictionary = {}
	var _value: float = 0.0
	var _selected: bool = false
	var _name: Label
	var _val: Label
	var _drag: bool = false
	var _glow: float = 0.0
	var _follow := PadNav.Follow.new()

	func setup(spec: Dictionary) -> void:
		_spec = spec
		key = String(spec["key"])
		help = String(spec.get("help", ""))
		custom_minimum_size = Vector2(0.0, H)
		_name = Ui.t(String(spec["name"]), 17, Ui.TEXT_2, 500)
		Ui.place(_name, 0.0, 0.0, 0.6, 0.0, 0.0, 6.0, 0.0, 34.0)
		add_child(_name)
		_val = Ui.d("", 19, Ui.TEXT, 600, 1)
		_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Ui.place(_val, 0.4, 0.0, 1.0, 0.0, 0.0, 5.0, -24.0, 34.0)
		add_child(_val)
		if is_toggle() or is_action():      # 슬라이더가 없는 줄: 글자를 줄 가운데에
			for l: Label in [_name, _val]:
				Ui.place(l, l.anchor_left, 0.0, l.anchor_right, 1.0, l.offset_left, 0.0, l.offset_right, -2.0)
				l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mouse_entered.connect(func():
			if not Settings.controller:      # 숨긴 커서가 줄을 고르지 않게
				hovered.emit())

	func label() -> String:
		return _name.text

	func value_text() -> String:
		return _val.text

	func is_toggle() -> bool:
		return bool(_spec.get("toggle", false))

	## 값 대신 Enter/클릭으로 여는 줄 (키 설정)
	func is_action() -> bool:
		return bool(_spec.get("action", false))

	## Enter 로 다른 화면을 여는 줄 (키 설정, 싱크 오프셋)
	func press() -> void:
		if is_action() or bool(_spec.get("opens", false)):
			activated.emit()
		else:
			nudge(1)

	func set_selected(on: bool) -> void:
		_selected = on
		Ui.set_color(_name, Ui.INK if on else Ui.TEXT_2)
		_color_value()

	func set_value(v: float) -> void:
		_value = v
		if is_action():
			_val.text = " ".join(Settings.key_labels())
		elif is_toggle():
			_val.text = "켬" if v > 0.5 else "끔"
		elif String(_spec["fmt"]) == "pct":
			_val.text = "%d%%" % roundi(v * 100.0)
		elif String(_spec["fmt"]) == "ms":
			_val.text = Ui.signed_ms(v)
		else:
			_val.text = String(_spec["fmt"]) % v
		_color_value()

	func _color_value() -> void:
		var off: bool = is_toggle() and _value < 0.5
		Ui.set_color(_val, Color(Ui.INK, 0.55 if off else 1.0) if _selected else (Ui.TEXT_3 if off else Ui.TEXT_2))
		queue_redraw()

	func nudge(dir: int) -> void:
		if is_action():
			return
		if is_toggle():
			_commit(0.0 if _value > 0.5 else 1.0)
		else:
			_commit(_value + float(_spec["step"]) * dir)

	func slide(from: float, to: float) -> void:
		if not is_toggle() and not is_action():
			_commit(_follow.move(_value, float(_spec["step"]), float(_spec["lo"]), float(_spec["hi"]), from, to))

	func _commit(v: float) -> void:
		if not is_toggle():
			v = clampf(snappedf(v, float(_spec["step"])), float(_spec["lo"]), float(_spec["hi"]))
		if is_equal_approx(v, _value):
			return
		set_value(v)
		_glow = 1.0
		value_set.emit(v)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if is_toggle() or is_action():
				if mb.pressed:
					press()
				return
			_drag = mb.pressed
			if _drag:
				_set_from_x(mb.position.x)
		elif event is InputEventMouseMotion and _drag:
			_set_from_x((event as InputEventMouseMotion).position.x)

	func _set_from_x(x: float) -> void:
		var u: float = clampf(x / maxf(size.x - 24.0, 1.0), 0.0, 1.0)
		_commit(lerpf(float(_spec["lo"]), float(_spec["hi"]), u))

	func _process(delta: float) -> void:
		if _glow > 0.0:
			_glow = maxf(_glow - delta * 3.0, 0.0)
			queue_redraw()

	func _draw() -> void:
		var ink: Color = Ui.INK if _selected else Ui.TEXT
		if _selected:
			# 화면 왼쪽 끝에서 뻗는 흰 슬랩 (메뉴의 선택 표시와 같은 모양)
			Ui.draw_slab(self, -56.0, size.x - 18.0, 1.0, size.y - 1.0, Ui.TEXT)
		if is_action():
			return
		if is_toggle():
			# 짧은 선 위의 마름모: 왼쪽 = 끔, 오른쪽 = 켬
			var on: bool = _value > 0.5
			var x1: float = size.x - 66.0
			var mid: float = size.y * 0.5
			draw_line(Vector2(x1 - 34.0, mid), Vector2(x1, mid), Color(ink, 0.3), 2.0, true)
			_diamond(Vector2(x1 if on else x1 - 34.0, mid), 6.0, Color(ink, 1.0 if on else 0.55))
			return
		var w: float = size.x - 24.0
		var y: float = size.y - 13.0
		var lo: float = float(_spec["lo"])
		var hi: float = float(_spec["hi"])
		var x: float = w * inverse_lerp(lo, hi, _value)
		var zero: float = w * inverse_lerp(lo, hi, 0.0) if lo < 0.0 else 0.0      # 0 이 가운데인 항목(오프셋)은 가운데부터 채운다
		draw_line(Vector2(0.0, y), Vector2(w, y), Color(ink, 0.16), 2.0)
		if absf(x - zero) > 0.5:
			if _selected:
				draw_polyline_colors(PackedVector2Array([Vector2(zero, y), Vector2(x, y)]), PackedColorArray([Ui.VIOLET, Ui.MAGENTA]), 3.0)
			else:
				draw_line(Vector2(zero, y), Vector2(x, y), Color(ink, 0.5), 2.0)
		if lo < 0.0:
			draw_line(Vector2(zero, y - 5.0), Vector2(zero, y + 5.0), Color(ink, 0.45), 1.0)
		_diamond(Vector2(x, y), 6.5 if _selected else 4.0, ink.lerp(Ui.MAGENTA, _glow) if _selected else Color(0.72, 0.72, 0.78))

	func _diamond(c: Vector2, r: float, col: Color) -> void:
		Ui.smooth_poly(self, PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0)]), PackedColorArray([col]))
