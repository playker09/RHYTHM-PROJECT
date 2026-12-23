class_name SettingsPanel
extends CanvasLayer
## 설정 화면. 어느 화면에서나 그 위에 뜬다. 왼쪽 = 항목, 오른쪽 = 고른 항목의 값과 설명, 일식 원반 안에 그 값이 하는 일을 보여 준다. 값은 즉시 저장된다.
## ↑↓ 항목, ←→ 값, Esc 닫기, 마우스 드래그 가능.

signal changed
signal closed

const ROWS := [
	{"key": "section", "name": "플레이"},
	{"key": "speed", "name": "배속", "lo": 0.5, "hi": 4.0, "step": 0.1, "fmt": "%.1f",
		"help": "노트가 내려오는 속도입니다. 플레이 중에도 1, 2 키로 바꿀 수 있습니다."},
	{"key": "offset", "name": "싱크 오프셋", "lo": -200.0, "hi": 200.0, "step": 1.0, "fmt": "%+.0f ms",
		"help": "노트가 소리보다 늦게 느껴지면 + 쪽으로 올리세요."},
	{"key": "sens", "name": "마우스 감도", "lo": 0.2, "hi": 3.0, "step": 0.05, "fmt": "%.2f",
		"help": "공중 커서가 마우스 이동에 반응하는 정도입니다."},
	{"key": "controller", "name": "컨트롤러 사용", "toggle": true,
		"help": "켜면 튜토리얼의 조작 안내가 컨트롤러 기준으로 나옵니다."},
	{"key": "section", "name": "소리와 화면"},
	{"key": "volume", "name": "전체 음량", "lo": 0.0, "hi": 1.0, "step": 0.05, "fmt": "pct",
		"help": "게임 전체 음량입니다."},
	{"key": "hit", "name": "타격음", "lo": 0.0, "hi": 1.0, "step": 0.05, "fmt": "pct",
		"help": "노트를 맞혔을 때 나는 소리의 크기입니다. 0% 로 두면 꺼집니다."},
	{"key": "fullscreen", "name": "전체 화면", "toggle": true,
		"help": "F11 또는 Alt+Enter 로도 전환할 수 있습니다."},
]

const GLOW_SPAN := 1.75             # 빛이 그려지는 사각형 (원반 반지름의 배수)

const GLYPHS := {
	"offset": MenuGlyphs.Kind.OFFSET, "sens": MenuGlyphs.Kind.SENS, "controller": MenuGlyphs.Kind.PAD,
	"volume": MenuGlyphs.Kind.LEVEL, "hit": MenuGlyphs.Kind.LEVEL, "fullscreen": MenuGlyphs.Kind.SCREEN}

var _root: Control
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
var _is_open: bool = false
var _tween: Tween

func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_root = Control.new()
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	var bg := Ui.backdrop(5.0, Color(0.012, 0.01, 0.026, 0.965))
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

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
		_rows.append(row)
		v.add_child(row)

	# --- 오른쪽: 고른 항목 ---
	var right := Ui.vbox(0)
	Ui.place(right, 0.5, 0.0, 1.0, 1.0, 96.0, 84.0, -56.0, -80.0)
	_root.add_child(right)
	_name = Ui.t("", 17, Ui.TEXT_2, 500)
	right.add_child(_name)
	_big = Ui.d("", 72, Ui.TEXT, 600)
	right.add_child(_big)
	right.add_child(Ui.gap(4.0))
	_help = Ui.t("", 16, Ui.TEXT_2)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(0.0, 52.0)
	right.add_child(_help)
	_area = Ui.expander()
	right.add_child(_area)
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
	_root.add_child(foot)
	var hints := Ui.hints([["↑↓", "항목"], ["←→", "값 조절"], ["Esc", "닫기"]])
	hints.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(hints)
	foot.add_child(Ui.expander())
	var done := Ui.button("닫기", true)
	done.pressed.connect(close)
	foot.add_child(done)

func open() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	_sync()
	_select_row(0)
	App.sfx("confirm")
	_fade(1.0, 0.18)

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	App.sfx("back")
	_fade(0.0, 0.12)
	_tween.tween_callback(func():
		visible = false
		closed.emit())

func _fade(to: float, time: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if to > 0.5:
		_root.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", to, time)

func is_open() -> bool:
	return _is_open

func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventKey and event.pressed:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_F11 or (k.alt_pressed and k.physical_keycode == KEY_ENTER):
			_sync.call_deferred()
			return
		if App.is_reset_combo(k):
			return
		get_viewport().set_input_as_handled()
		match k.physical_keycode:
			KEY_ESCAPE, KEY_TAB:
				if not k.echo:
					close()
			KEY_UP:
				_select_row(posmod(_index - 1, _rows.size()), true)
			KEY_DOWN:
				_select_row(posmod(_index + 1, _rows.size()), true)
			KEY_LEFT:
				_rows[_index].nudge(-1)
			KEY_RIGHT:
				_rows[_index].nudge(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo:
					_rows[_index].nudge(1)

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
	_big.text = r.value_text()
	_help.text = r.help
	var speed: float = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed
	_preview_note.text = "노트가 나타나서 판정선에 닿기까지 %.2f초" % (GameConst.VIEW_DEPTH / speed) if r.key == "speed" else ""
	if is_instance_valid(_preview):
		_preview.speed = speed
	if is_instance_valid(_glyph):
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
		"controller":
			Settings.controller = v > 0.5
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
		mouse_entered.connect(func(): hovered.emit())

	func label() -> String:
		return _name.text

	func value_text() -> String:
		return _val.text

	func is_toggle() -> bool:
		return bool(_spec.get("toggle", false))

	func set_selected(on: bool) -> void:
		_selected = on
		Ui.set_color(_name, Ui.INK if on else Ui.TEXT_2)
		_color_value()

	func set_value(v: float) -> void:
		_value = v
		if is_toggle():
			_val.text = "켬" if v > 0.5 else "끔"
		elif String(_spec["fmt"]) == "pct":
			_val.text = "%d%%" % roundi(v * 100.0)
		else:
			_val.text = String(_spec["fmt"]) % v
		_color_value()

	func _color_value() -> void:
		var off: bool = is_toggle() and _value < 0.5
		Ui.set_color(_val, Color(Ui.INK, 0.55 if off else 1.0) if _selected else (Ui.TEXT_3 if off else Ui.TEXT_2))
		queue_redraw()

	func nudge(dir: int) -> void:
		if is_toggle():
			_commit(0.0 if _value > 0.5 else 1.0)
		else:
			_commit(_value + float(_spec["step"]) * dir)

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
			if is_toggle():
				if mb.pressed:
					nudge(1)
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
		if is_toggle():
			# 짧은 선 위의 마름모: 왼쪽 = 끔, 오른쪽 = 켬
			var on: bool = _value > 0.5
			var x1: float = size.x - 66.0
			draw_line(Vector2(x1 - 34.0, 19.0), Vector2(x1, 19.0), Color(ink, 0.3), 2.0, true)
			_diamond(Vector2(x1 if on else x1 - 34.0, 19.0), 6.0, Color(ink, 1.0 if on else 0.55))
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
