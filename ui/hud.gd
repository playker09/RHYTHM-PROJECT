class_name Hud
extends CanvasLayer
## 플레이 HUD: 진행 선, 점수/정확도, 곡 정보, 판정 수, 콤보, 판정 글자, 타이밍 오차 막대, 카운트다운.
## 패널 없이 3D 위에 글자만 올린다. 보이는 숫자는 전부 ScoreManager/채보의 실제 값이다.

signal result_action(action: String)    # "retry" | "quit"

const COMBO_SIZE := Vector2(360.0, 150.0)
const COMBO_FONT_SIZE := 70
const COMBO_TOP := 8.0
const COMBO_FIT := 0.8               # 콤보 숫자가 차지해도 되는 폭 (일식 원반 지름의 비율). 네 자리부터 줄어든다
const JUDGE_SIZE := Vector2(520.0, 96.0)
const JUDGE_FONT_SIZE := 40
const JUDGE_WEIGHT := 600
const JUDGE_SPACING := 4
const JUDGE_GLOW_LAYERS := 7         # 번지는 빛을 만드는 겹 수 (테두리 30px -> 6px)
const JUDGE_GLOW_ALPHA := 0.055      # 한 겹의 세기. 글자 가까이일수록 여러 겹이 겹쳐 진해진다
## 판정 글자 색 [글자, 테두리] (In Falsus 식: 채도 낮은 옅은 글자 + 같은 계열의 진한 테두리).
## PERFECT 분홍/자주 · GREAT 회청/파랑 · MISS 살구/빨강
const JUDGE_NEON: Array = [
	[Color("e6b4ea"), Color("a544c4")],
	[Color("a9bfe2"), Color("5474c6")],
	[Color("f2a394"), Color("d8382c")],
]
const COUNT_SIZE := Vector2(180.0, 140.0)
const COUNT_MS := 3000.0               # 카운트다운 길이
const INTRO_OUT_MS := 700.0           # 곡 소개가 사라지기 시작하는 때 (시작 전 ms)
const INTRO_TITLE_SIZE := 48
const INTRO_TITLE_WIDTH := 860.0      # 긴 제목은 이 폭에 맞춰 글자를 줄인다
const BANNER_FONT_SIZE := 40
const GUIDE_HILITE := Color("ffdb6b")    # 안내 문구에서 [대괄호]로 감싼 부분의 색
const SKY_ALERT_Y := 0.6056             # 스카이 알림 패널의 세로 위치 (화면 높이 비율)
const CARD_TITLE_SIZE := 40           # 튜토리얼 설명 (원반 아래, 길 위)
const CARD_TEXT_SIZE := 22
const GUIDE_Y := 0.92               # 안내 문구(튜토리얼)의 세로 위치 (화면 높이 비율). 키 패드 아래: 내려오는 노트를 가리지 않는 자리

var _root: Control
var _score_lead: Label
var _score: Label
var _rate: Label
var _counts: Array[Label] = []
var _combo_box: Control
var _combo: Label
var _combo_digits: int = 0
var _judge_box: Control
var _judge: Label
var _judge_sub: Label
var _speed: Label
var _progress: _ProgressLine
var _time: Label
var _jacket: Jacket
var _title: Label
var _artist: Label
var _chip_slot: HBoxContainer
var _intro: Control
var _count_box: Control
var _count: Label
var _count_ring: _CountRing
var _meter: _ErrorMeter
var _banner: Control
var _result: ResultScreen
var _song: Dictionary = {}
var _judge_time: float = 0.0
var _speed_flash: float = 0.0
var _combo_punch: float = 0.0
var _judge_punch: float = 0.0
var _shown_score: float = 0.0
var _count_shown: int = -1
var _intro_out: bool = false
var _score_mgr: ScoreManager
var _sky: Array[_SkyAlert] = []     # 스카이 알림 패널 [왼쪽, 오른쪽]
var _guide_box: Control
var _guide: HBoxContainer
var _guide_text: String = ""
var _guide_keys: Array[Label] = []    # 문구 속 A S D F 글자 (누를 키만 노랗게)
var _guide_tween: Tween
var _card: VBoxContainer             # 튜토리얼 설명: 제목 + 몇 줄
var _card_key: String = ""
var _card_tween: Tween
var _song_only: Array[Control] = []  # 곡을 칠 때만 뜻이 있는 것들 (점수, 판정 수, 재킷, 시간). 튜토리얼에서는 숨긴다

var _judge_edge: Label              # 글자 둘레의 가는 색 선
var _judge_glow: Array[Label] = []  # 뒤에서 번지는 빛 (겹쳐서 부드럽게)
var _judge_fill: ShaderMaterial     # 글자 안쪽 세로 그라데이션

func _ready() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(_root, 0.0, 0.0, 1.0, 1.0)
	add_child(_root)
	_progress = _ProgressLine.new()
	Ui.place(_progress, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 4.0)
	_root.add_child(_progress)
	_build_score()
	_build_song()
	_build_counts()
	_build_center()
	_build_intro()
	_build_countdown()
	_build_guide()
	_build_card()
	_build_sky_alert()
	_speed = Ui.caption("", Ui.TEXT_3, 13)
	Ui.place(_speed, 0.0, 1.0, 0.0, 1.0, 32.0, -42.0, 300.0, -18.0)
	_root.add_child(_speed)
	set_speed(Settings.hispeed)
	_speed_flash = 0.0

func bind(score_mgr: ScoreManager, judge: Judge) -> void:
	_score_mgr = score_mgr
	score_mgr.changed.connect(_refresh)
	judge.judged.connect(_on_judged)

## song = {title, artist, level, diff(슬롯 번호), jacket(경로)}
func set_song(song: Dictionary) -> void:
	_song = song
	_title.text = String(song["title"])
	_artist.text = String(song["artist"])
	_jacket.set_song(String(song["title"]), String(song.get("jacket", "")))
	var slot: int = int(song.get("diff", -1))
	if slot >= 0:
		_chip_slot.add_child(Ui.diff_chip(slot, int(song.get("level", 0)), false, 13))
	_fill_intro()

## 글자는 처음 그리는 순간 모양을 만드느라 한 프레임이 길어진다. 화면이 와이프에 가려진 동안 판정/콤보 글자를 한 번 그려 둔다
func warm_up() -> void:
	for l: Label in [_judge, _judge_edge] + _judge_glow:
		l.text = "PERFECT GREAT MISS"
	_judge_sub.text = "FAST SLOW +-0123456789"
	_judge_box.modulate.a = 1.0
	_combo.text = "0123456789"
	_combo_box.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	_combo.text = "0000"                # 네 자리 콤보의 작은 글자도 미리
	_fit_combo()
	_combo.text = "0123456789"
	await get_tree().process_frame
	_combo_digits = 0
	_judge_box.modulate.a = 0.0
	_refresh()

## 콤보 숫자를 이 화면 지점(일식 원반 중심)에 놓는다.
func set_combo_anchor(center: Vector2) -> void:
	_combo_box.position = center - COMBO_SIZE * 0.5 + Vector2(0.0, 6.0)

## 판정 글자를 화면의 이 지점(픽셀)을 중심으로 표시한다.
func set_judge_anchor(center: Vector2) -> void:
	_judge_box.position = center - JUDGE_SIZE * 0.5

## 곡 진행도 0~1 과 현재/전체 시각
func set_progress(now_ms: float, end_ms: float) -> void:
	_progress.value = clampf(now_ms / maxf(end_ms, 1.0), 0.0, 1.0)
	_time.text = "%s / %s" % [Ui.fmt_time(clampf(now_ms, 0.0, end_ms)), Ui.fmt_time(end_ms)]

func set_speed(v: float) -> void:
	_speed.text = "배속 %.1f" % v
	_speed_flash = 1.0

## 일식 원반 자리(화면 px, Stage.eclipse_rect()). 카운트다운은 원반 안과 둘레에, 곡 소개는 원반 아래 빈 길 위에 놓는다. 매 프레임 호출.
func set_disc(rect: Rect2) -> void:
	_count_box.position = rect.get_center() - COUNT_SIZE * 0.5
	_count_ring.rect = rect
	_intro.position.y = rect.end.y + 30.0
	_card.position.y = rect.end.y + 26.0

## 곡 시작 전 카운트다운. now_ms = GO 를 0 으로 본 시각. 음수인 동안 3·2·1, 0 을 지나면 GO 를 잠깐 보여 준다.
func set_countdown(now_ms: float) -> void:
	var n: int = ceili(-now_ms / 1000.0) if now_ms < 0.0 else 0
	if now_ms < -COUNT_MS or now_ms > 700.0 or (n == 0 and _combo_box.visible):      # 첫 노트가 이르면 콤보에 자리를 내준다
		_count_box.visible = false
		_count_ring.visible = false
		return
	if n != _count_shown:
		_count_shown = n
		_count_box.visible = true
		_count.text = str(n) if n > 0 else "GO"
		_count.add_theme_font_size_override("font_size", 84 if n > 0 else 58)
		Ui.set_color(_count, Ui.TEXT if n > 0 else Ui.CYAN)
		_count_box.scale = Vector2.ONE * 1.35
		_count_box.modulate.a = 1.0
		App.sfx("count" if n > 0 else "go", 0.45)
	if now_ms > -INTRO_OUT_MS and not _intro_out:      # 길 위의 곡 소개는 첫 노트가 지나가기 전에 걷는다
		_intro_out = true
		create_tween().tween_property(_intro, "modulate:a", 0.0, 0.4)
	# 원반을 두르는 호가 시작 순간에 닫힌다
	_count_ring.visible = true
	_count_ring.value = clampf(1.0 + now_ms / COUNT_MS, 0.0, 1.0)
	if n == 0:
		_count_box.modulate.a = clampf(1.0 - now_ms / 600.0, 0.0, 1.0)
		_count_ring.modulate.a = _count_box.modulate.a

## 스카이 알림: 곧 공중 노트가 나온다. v = AirAlert.sample() = (왼쪽 깜빡임, 왼쪽 떠 있는 정도, 오른쪽 깜빡임, 오른쪽 떠 있는 정도).
## 왼쪽 플릭 = LEFT 패널(파랑), 오른쪽 플릭 = RIGHT 패널(자홍). 한 번 떴다가 노트 시각에 사라진다. 매 프레임 호출.
func set_air_alert(v: Vector4) -> void:
	for i in 2:
		var blink: float = v.x if i == 0 else v.z
		var level: float = v.y if i == 0 else v.w
		_sky[i].visible = level > 0.01
		_sky[i].modulate.a = level
		_sky[i].show_at(blink, 1.0 - sqrt(blink))      # 번쩍임 = (1 - 진행)^2
		_sky[i].position.x = (_root.size.x - _SkyAlert.W if i == 1 else 0.0) + (1.0 - level) * (18.0 if i == 1 else -18.0)
		# 4:3 처럼 좁은 창에서는 공중 판정선 끝 눈금을 가리지 않게 줄인다
		_sky[i].pivot_offset = Vector2(_SkyAlert.W if i == 1 else 0.0, _SkyAlert.H * 0.5)
		_sky[i].scale = Vector2.ONE * clampf(_root.size.x / _root.size.y / 1.6, 0.8, 1.0)

## 화면 가운데 아래의 안내 문구(튜토리얼). "" 이면 사라진다. 같은 문구를 매 프레임 넘겨도 된다.
func set_guide(text: String) -> void:
	if text == _guide_text:
		return
	_guide_text = text
	if _guide_tween != null and _guide_tween.is_valid():
		_guide_tween.kill()
	_guide_tween = create_tween()
	_guide_tween.tween_property(_guide_box, "modulate:a", 0.0, 0.18)
	if text != "":
		_guide_tween.tween_callback(_fill_guide.bind(text))
		_guide_tween.tween_property(_guide_box, "modulate:a", 1.0, 0.25)

## 튜토리얼: 점수처럼 곡을 칠 때만 필요한 것을 숨긴다
func set_tutorial() -> void:
	for c in _song_only:
		c.visible = false
	_title.text = ""
	_artist.text = ""

## 튜토리얼: 오른쪽 위에 지금 단계
func set_lesson(number: int, total: int, title: String) -> void:
	_title.text = title
	_artist.text = "%d / %d" % [number, total] if number > 0 else ""

## 튜토리얼 설명을 길 위(원반 아래)에 띄운다. 둘 다 "" 이면 사라진다. 같은 것을 매 프레임 넘겨도 된다.
func set_card(title: String, text: String) -> void:
	var key: String = title + "\n" + text
	if key == _card_key:
		return
	_card_key = key
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_property(_card, "modulate:a", 0.0, 0.16)
	if title + text != "":
		_card_tween.tween_callback(_fill_card.bind(title, text))
		_card_tween.tween_property(_card, "modulate:a", 1.0, 0.3)

func _fill_card(title: String, text: String) -> void:
	for i in range(_card.get_child_count() - 1, 0, -1):      # 0 = 그늘
		var c: Node = _card.get_child(i)
		_card.remove_child(c)
		c.queue_free()
	var t := Ui.t(title, CARD_TITLE_SIZE, Ui.TEXT, 700)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(t)
	if text == "":
		return
	_card.add_child(Ui.gap(4.0))
	for line in text.split("\n"):
		var row := Ui.hbox(0)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_card.add_child(row)
		_fill_line(row, line, CARD_TEXT_SIZE, [])

## 문구 속 A S D F 중 지금 누를 키의 글자만 노랗게. levels = 레인별 0~1. 매 프레임 불러도 된다.
func set_guide_keys(levels: Vector4) -> void:
	for i in mini(_guide_keys.size(), 4):
		_guide_keys[i].modulate = Ui.TEXT.lerp(GUIDE_HILITE, minf(levels[i] * 2.0, 1.0))

## 설정에서 키를 바꿨을 때 떠 있는 문구의 키 이름을 다시 쓴다
func refresh_keys() -> void:
	var names: PackedStringArray = Settings.key_labels()
	for i in mini(_guide_keys.size(), names.size()):
		_guide_keys[i].text = names[i]

## 문구를 조각 라벨로 나눠 넣는다. [대괄호] 안은 노란색 굵은 글씨(해야 할 동작).
## [A S D F] 는 레인 키 자리다: 설정에서 고른 키 이름으로 바꾸고 글자마다 따로 켠다(set_guide_keys).
func _fill_guide(text: String) -> void:
	for c in _guide.get_children():
		c.queue_free()
	_guide_keys.clear()
	_fill_line(_guide, text, 23, _guide_keys)

func _fill_line(row: HBoxContainer, text: String, px: int, keys: Array) -> void:
	var parts: PackedStringArray = text.replace("]", "[").split("[")
	for i in parts.size():
		if parts[i] == "":
			continue
		var hot: bool = i % 2 == 1
		var names: PackedStringArray = LaneKeys.guide_labels(parts[i], Settings.key_labels()) if hot else PackedStringArray()
		if not names.is_empty():
			for k in names.size():
				var key := Ui.t(names[k], px, Color.WHITE, 700)
				row.add_child(key)
				keys.append(key)
				if k < names.size() - 1:
					row.add_child(Ui.t(" ", px, Ui.TEXT, 700))
			continue
		row.add_child(Ui.t(parts[i], px, GUIDE_HILITE if hot else Ui.TEXT, 700 if hot else 500))

## 곡이 끝났을 때 잠깐 띄우는 문구 (FULL COMBO 등)
func show_banner(text: String, color: Color) -> void:
	# 어두운 유리 사선 슬랩이 가운데에서 좌우로 천천히 열리고, 그 위에 흰 글자가 떠오른다 (플레이 화면이라 흰 바탕은 쓰지 않는다)
	var slab := _BannerSlab.new()
	_banner = slab
	Ui.place(slab, 0.0, 0.5, 1.0, 0.5, 0.0, -64.0, 0.0, 24.0)
	_root.add_child(slab)
	var font: Font = Ui.face("supreme", 700, 2)
	slab.text_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, BANNER_FONT_SIZE).x
	slab.accent = color
	var l := Ui.f(text, BANNER_FONT_SIZE, Ui.TEXT, "supreme", 700, 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Ui.place(l, 0.0, 0.0, 1.0, 1.0)
	l.modulate.a = 0.0
	slab.add_child(l)
	slab.modulate.a = 0.0
	l.position.y += 10.0
	var tw := create_tween().set_parallel()
	tw.tween_property(slab, "modulate:a", 1.0, 0.45)
	tw.tween_property(slab, "open", 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(slab, "flash", 0.0, 1.1).set_delay(0.5)
	tw.tween_property(l, "modulate:a", 1.0, 0.5).set_delay(0.35)
	tw.tween_property(l, "position:y", l.position.y - 10.0, 0.6).set_delay(0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	App.sfx("clear", 0.5)

func _process(delta: float) -> void:
	if _score_mgr != null:
		_shown_score = lerpf(_shown_score, float(_score_mgr.score), 1.0 - exp(-delta * 18.0))
		var parts: PackedStringArray = Ui.fmt_score7(roundi(_shown_score))
		_score_lead.text = parts[0]
		_score.text = parts[1]
	if _judge_time > 0.0:
		_judge_time -= delta
		_judge_box.modulate.a = clampf(_judge_time / 0.14, 0.0, 1.0)
		_judge_punch = lerpf(_judge_punch, 0.0, 1.0 - exp(-delta * 22.0))
		_judge_box.scale = Vector2.ONE * (1.0 + _judge_punch)
	_combo_punch = lerpf(_combo_punch, 0.0, 1.0 - exp(-delta * 18.0))
	_combo_box.scale = Vector2.ONE * (1.0 + _combo_punch)
	_count_box.scale = _count_box.scale.lerp(Vector2.ONE, 1.0 - exp(-delta * 14.0))
	_speed_flash = maxf(_speed_flash - delta * 0.8, 0.0)
	Ui.set_color(_speed, Ui.TEXT_3.lerp(Ui.CYAN, _speed_flash))

func _refresh() -> void:
	var c: int = _score_mgr.combo
	_rate.text = "%.2f%%" % _score_mgr.accuracy()
	for i in 3:
		_counts[i].text = str(_score_mgr.counts[i])
	if c > 1:
		if _combo.text != str(c):
			_combo_punch = 0.12
		_combo.text = str(c)
		if _combo.text.length() != _combo_digits:
			_fit_combo()
		_combo_box.visible = true
	else:
		_combo.text = ""
		_combo_box.visible = false

## 콤보 숫자가 일식 원반 밖으로 나가지 않게 자릿수에 맞춰 크기를 정한다. 숫자마다 폭이 달라도 크기가 바뀌지 않게 가장 넓은 숫자로 잰다
func _fit_combo() -> void:
	_combo_digits = _combo.text.length()
	var font: Font = _combo.get_theme_font("font")
	var room: float = _count_ring.rect.size.x * COMBO_FIT
	var px: int = LaneKeys.fit(font, "0".repeat(_combo_digits), COMBO_FONT_SIZE, room) if room > 0.0 else COMBO_FONT_SIZE
	_combo.add_theme_font_size_override("font_size", px)
	_combo.offset_top = COMBO_TOP + (font.get_height(COMBO_FONT_SIZE) - font.get_height(px)) * 0.5      # 줄어도 세로 가운데는 그대로

func _on_judged(_note: NoteData, grade: int, delta_ms: float, is_tick: bool) -> void:
	if not is_tick and grade != JudgeLogic.Grade.MISS:
		_meter.push(delta_ms, Ui.GRADE_COLORS[grade])
	if is_tick and grade != JudgeLogic.Grade.MISS:
		return
	_judge.text = JudgeLogic.grade_name(grade)
	_judge_edge.text = _judge.text
	# 네온 관: 위가 조금 더 밝은 옅은 색 글자 + 가는 색 선 + 뒤에서 부드럽게 번지는 같은 색 빛
	var fill: Color = JUDGE_NEON[grade][0]
	var edge: Color = JUDGE_NEON[grade][1]
	_judge_fill.set_shader_parameter("top", fill.lerp(Color.WHITE, 0.4))
	_judge_fill.set_shader_parameter("bottom", fill)
	_judge_edge.add_theme_color_override("font_outline_color", Color(edge.r, edge.g, edge.b, 0.9))
	for g in _judge_glow:
		g.text = _judge.text
		g.add_theme_color_override("font_outline_color", Color(edge.r, edge.g, edge.b, JUDGE_GLOW_ALPHA))
	_judge_sub.text = ""
	if grade == JudgeLogic.Grade.GREAT:
		_judge_sub.text = "FAST  %d" % roundi(delta_ms) if delta_ms < 0.0 else "SLOW  +%d" % roundi(delta_ms)
		Ui.set_color(_judge_sub, Ui.VIOLET.lerp(Color.WHITE, 0.4) if delta_ms < 0.0 else Ui.MAGENTA.lerp(Color.WHITE, 0.4))
	_judge_time = 0.45
	_judge_punch = 0.2 if not is_tick else 0.0
	_judge_box.modulate.a = 1.0

# --- 결과 화면 ---
func show_result(score_mgr: ScoreManager, new_record: bool, best: Dictionary, stage: Stage) -> void:
	hide_result()
	create_tween().tween_property(_root, "modulate:a", 0.0, 0.3)
	_result = ResultScreen.new()
	add_child(_result)
	_result.build(score_mgr, _song, new_record, best, stage)
	_result.action.connect(func(id: String): result_action.emit(id))

func hide_result() -> void:
	if _result != null:
		_result.queue_free()
		_result = null

func is_result_open() -> bool:
	return _result != null

## 결과 화면의 키 안내가 나와서 키를 받아도 되는가
func is_result_ready() -> bool:
	return _result != null and _result.is_ready_for_input()

# --- 빌더 ---
func _build_score() -> void:
	var shade := _CornerShade.new()
	Ui.place(shade, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 520.0, 150.0)
	_root.add_child(shade)
	var v := Ui.vbox(-6)
	Ui.place(v, 0.0, 0.0, 0.0, 0.0, 32.0, 18.0, 460.0, 120.0)
	_root.add_child(v)
	_song_only.append_array([shade, v])
	var row := Ui.hbox(0)
	v.add_child(row)
	_score_lead = Ui.d("000000", 44, Color(1, 1, 1, 0.22), 600, 1)
	row.add_child(_score_lead)
	_score = Ui.d("0", 44, Ui.TEXT, 600, 1)
	Ui.shadow(_score, 0.5, 6)
	row.add_child(_score)
	var sub := Ui.hbox(10)
	v.add_child(sub)
	_rate = Ui.d("0.00%", 18, Ui.CYAN, 600, 1)
	sub.add_child(_rate)

func _build_song() -> void:
	var shade := _CornerShade.new()
	shade.flip = true
	Ui.place(shade, 1.0, 0.0, 1.0, 0.0, -520.0, 0.0, 0.0, 150.0)
	_root.add_child(shade)
	var h := Ui.hbox(14)
	Ui.place(h, 1.0, 0.0, 1.0, 0.0, -496.0, 24.0, -32.0, 96.0)      # 긴 제목이 원반에 닿지 않는 폭
	h.alignment = BoxContainer.ALIGNMENT_END
	_root.add_child(h)
	var v := Ui.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_title = Ui.song("", 20)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Ui.ellipsis(_title)
	v.add_child(_title)
	_artist = Ui.t("", 13, Ui.TEXT_2)
	_artist.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Ui.ellipsis(_artist)
	v.add_child(_artist)
	v.add_child(Ui.gap(3.0))
	_chip_slot = Ui.hbox(10)
	_chip_slot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(_chip_slot)
	_time = Ui.d("", 13, Ui.TEXT_3, 500, 1)
	_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chip_slot.add_child(_time)
	var frame := PanelContainer.new()
	_song_only.append_array([_chip_slot, frame])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(3.0)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(frame)
	_jacket = Jacket.new()
	_jacket.custom_minimum_size = Vector2(66.0, 66.0)
	frame.add_child(_jacket)

## 오른쪽 아래: 지금까지의 판정 수
func _build_counts() -> void:
	var v := Ui.vbox(0)
	Ui.place(v, 1.0, 1.0, 1.0, 1.0, -210.0, -98.0, -32.0, -16.0)
	v.alignment = BoxContainer.ALIGNMENT_END
	_root.add_child(v)
	_song_only.append(v)
	for i in 3:
		var row := Ui.hbox(10)
		row.alignment = BoxContainer.ALIGNMENT_END
		v.add_child(row)
		row.add_child(Ui.d(JudgeLogic.grade_name(i), 12, Color(Ui.GRADE_COLORS[i], 0.85), 600, 1))
		var n := Ui.d("0", 17, Ui.TEXT, 600, 1)
		n.custom_minimum_size = Vector2(46.0, 0.0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(n)
		_counts.append(n)
	_meter = _ErrorMeter.new()
	Ui.place(_meter, 0.5, 1.0, 0.5, 1.0, -170.0, -30.0, 170.0, -10.0)
	_root.add_child(_meter)
	_song_only.append(_meter)

func _build_center() -> void:
	_combo_box = Control.new()
	_combo_box.size = COMBO_SIZE
	_combo_box.pivot_offset = COMBO_SIZE * 0.5
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.visible = false
	_root.add_child(_combo_box)
	_combo = Ui.f("", COMBO_FONT_SIZE, Color(1, 1, 1, 0.96), "oxanium", 600)
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(_combo, 0.0, 0.0, 1.0, 0.0, 0.0, COMBO_TOP, 0.0, 100.0)
	_combo_box.add_child(_combo)
	var cap := Ui.f("COMBO", 12, Color(1, 1, 1, 0.7), "oxanium", 600, 4)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(cap, 0.0, 0.0, 1.0, 0.0, 0.0, 96.0, 0.0, 116.0)
	_combo_box.add_child(cap)

	_judge_box = Control.new()
	_judge_box.size = JUDGE_SIZE
	_judge_box.pivot_offset = JUDGE_SIZE * 0.5
	_judge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_judge_box.modulate.a = 0.0
	_root.add_child(_judge_box)
	# 뒤쪽 빛(글자는 투명, 넓은 옅은 테두리만) -> 그 위에 글자
	# 아래부터: 번지는 빛(테두리 크기를 조금씩 키워 겹친 것, 더하기 합성) -> 가는 색 선 -> 글자
	var layers: Array[Label] = []
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for i in JUDGE_GLOW_LAYERS:
		var g := Ui.f("", JUDGE_FONT_SIZE, Color(1, 1, 1, 0), "oxanium", JUDGE_WEIGHT, JUDGE_SPACING)
		g.add_theme_constant_override("outline_size", 30 - i * 4)
		g.material = add
		_judge_glow.append(g)
		layers.append(g)
	_judge_edge = Ui.f("", JUDGE_FONT_SIZE, Color(1, 1, 1, 0), "oxanium", JUDGE_WEIGHT, JUDGE_SPACING)
	_judge_edge.add_theme_constant_override("outline_size", 3)
	layers.append(_judge_edge)
	_judge = Ui.f("", JUDGE_FONT_SIZE, Ui.TEXT, "oxanium", JUDGE_WEIGHT, JUDGE_SPACING)
	_judge_fill = ShaderMaterial.new()
	_judge_fill.shader = Ui.GRADIENT_SHADER
	_judge_fill.set_shader_parameter("span", float(JUDGE_FONT_SIZE) * 1.15)
	_judge.material = _judge_fill
	layers.append(_judge)
	for l: Label in layers:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Ui.place(l, 0.0, 0.0, 1.0, 0.0, 0.0, 10.0, 0.0, 64.0)
		_judge_box.add_child(l)
	_judge_sub = Ui.f("", 14, Ui.TEXT_2, "exo", 600, 2)
	_judge_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.place(_judge_sub, 0.0, 0.0, 1.0, 0.0, 0.0, 62.0, 0.0, 86.0)
	_judge_box.add_child(_judge_sub)

## 곡 시작 전 화면 가운데 위에 보이는 곡 카드
func _build_intro() -> void:
	_intro = Ui.vbox(0)
	Ui.place(_intro, 0.0, 0.5, 1.0, 0.5, 0.0, -275.0, 0.0, -135.0)
	_root.add_child(_intro)
	# 길의 선 위에서도 읽히도록 뒤에 까는 그늘 (글자 자체에는 효과 없음)
	var shade := SoftShade.new(0.95)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.add_child(holder)
	Ui.place(shade, 0.5, 0.0, 0.5, 0.0, -400.0, -40.0, 400.0, 190.0)
	holder.add_child(shade)

func _fill_intro() -> void:
	# 머리글(양옆 가는 선) / 제목 / 보라→자홍 짧은 선 / 아티스트 / 난이도 칩. 테두리·번짐 없음
	var head := Ui.hbox(12)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	_intro.add_child(head)
	head.add_child(_intro_line(26.0, true))
	head.add_child(Ui.f("NOW PLAYING", 10, Color(1, 1, 1, 0.6), "exo", 600, 5))
	head.add_child(_intro_line(26.0, false))
	_intro.add_child(Ui.gap(2.0))
	var px: int = LaneKeys.fit(Ui.face("supreme", 700, 0), String(_song["title"]), INTRO_TITLE_SIZE, INTRO_TITLE_WIDTH)
	var t := Ui.f(String(_song["title"]), px, Ui.TEXT, "supreme", 700, 0)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 위는 흰색, 아래로 갈수록 무대 빛과 같은 연보라 (글자 아랫부분에서만 색이 돈다)
	Ui.gradient(t, Color(1, 1, 1), Color(0.66, 0.56, 1.0), px * 0.54)
	(t.material as ShaderMaterial).set_shader_parameter("start", px * 0.58)
	_intro.add_child(t)
	_intro.add_child(Ui.gap(4.0))
	var rule := _intro_line(0.0, false)
	(rule as _IntroLine).accent = true
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_intro.add_child(rule)
	_intro.add_child(Ui.gap(7.0))
	var a := Ui.f(String(_song["artist"]), 14, Color(1, 1, 1, 0.72), "exo", 500, 2)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro.add_child(a)
	var slot: int = int(_song.get("diff", -1))
	if slot >= 0:
		_intro.add_child(Ui.gap(9.0))
		var chips := Ui.hbox(0)
		chips.alignment = BoxContainer.ALIGNMENT_CENTER
		_intro.add_child(chips)
		chips.add_child(Ui.diff_chip(slot, int(_song.get("level", 0)), false, 12))
	# 차례로 나타난다: 머리글 -> 제목 -> 선이 가운데에서 자라남 -> 아티스트/난이도
	var order: Array = _intro.get_children()
	for i in order.size():
		if order[i] is CanvasItem and order[i] != rule and i > 0:
			Ui.reveal(order[i], 0.15 + 0.12 * minf(float(i), 4.0), 0.5)
	var tw := create_tween()
	tw.tween_property(rule, "custom_minimum_size:x", 64.0, 0.7).set_delay(0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _intro_line(w: float, fade_left: bool) -> Control:
	var l := _IntroLine.new()
	l.fade_left = fade_left
	l.custom_minimum_size = Vector2(w, 2.0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

## 곡 소개의 가는 선: 한쪽 끝이 사라지는 흰 선, accent 면 보라→자홍
class _IntroLine extends Control:
	var fade_left: bool = true
	var accent: bool = false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var l: Color = Ui.VIOLET if accent else Color(1, 1, 1, 0.0 if fade_left else 0.6)
		var r: Color = Ui.MAGENTA if accent else Color(1, 1, 1, 0.6 if fade_left else 0.0)
		var h: float = 2.0 if accent else 1.0
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, h), Vector2(0.0, h)]),
			PackedColorArray([l, r, r, l]))

func _build_countdown() -> void:
	_count_box = Control.new()
	_count_box.size = COUNT_SIZE
	_count_box.pivot_offset = COUNT_SIZE * 0.5
	_count_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_box.visible = false
	_root.add_child(_count_box)
	_count_ring = _CountRing.new()
	_count_ring.visible = false
	_root.add_child(_count_ring)
	_count = Ui.d("", 84, Ui.TEXT, 600, 0)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Ui.place(_count, 0.0, 0.0, 1.0, 1.0)
	_count_box.add_child(_count)

## 스카이 알림: 화면 양옆 끝 (왼쪽 LEFT 파랑, 오른쪽 RIGHT 자홍). 세로 가운데 = 공중 판정선
func _build_sky_alert() -> void:
	for i in 2:
		var p := _SkyAlert.new()
		p.right = i == 1
		p.visible = false
		if i == 0:
			Ui.place(p, 0.0, SKY_ALERT_Y, 0.0, SKY_ALERT_Y, 0.0, -_SkyAlert.H * 0.5, _SkyAlert.W, _SkyAlert.H * 0.5)
		else:
			Ui.place(p, 1.0, SKY_ALERT_Y, 1.0, SKY_ALERT_Y, -_SkyAlert.W, -_SkyAlert.H * 0.5, 0.0, _SkyAlert.H * 0.5)
		_root.add_child(p)
		_sky.append(p)

## 손이 갈 쪽의 화면 끝에서 새어 나오는 초승달 빛 + LEFT/RIGHT + 공중 판정선 위의 꺾쇠. 상자는 없다.
## 밝은 초승달은 노트가 다가오는 동안 양 끝에서 가운데로 모이고, 다 모이는 순간이 튕길 때다 (카운트다운/일시정지의 가는 호와 같은 언어).
class _SkyAlert extends Control:
	const W := 270.0
	const H := 320.0
	const LEFT_COLOR := Color("4a8dff")
	const RIGHT_COLOR := Color("ff4f9e")
	const INK := Color(0.012, 0.01, 0.03)
	const REACH := 236.0          # 호의 가장 안쪽이 화면 끝에서 떨어진 거리
	const R := 226.0              # 호의 반지름
	const SPAN := 0.64            # 호의 절반 각도 (라디안)
	const STEPS := 40
	const TEXT_D := 112.0          # 글자와 꺾쇠의 가운데가 화면 끝에서 떨어진 거리
	var right: bool = false
	var shine: float = 0.0        # 나타나는 순간 1 -> 0
	var progress: float = 0.0     # 0 = 막 떴다, 1 = 노트 시각

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var word := Ui.f("RIGHT" if right else "LEFT", 42, Ui.TEXT, "oxanium", 600, 5)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var c: float = W - TEXT_D if right else TEXT_D
		Ui.place(word, 0.0, 0.5, 0.0, 0.5, c - 110.0, -64.0, c + 115.0, -10.0)
		add_child(word)

	func show_at(p_shine: float, p_progress: float) -> void:
		shine = p_shine
		progress = p_progress
		queue_redraw()

	## 화면 끝에서 안쪽으로 잰 거리 d, 가운데에서 잰 높이 y -> 그리는 좌표 (오른쪽은 좌우를 뒤집는다)
	func _at(d: float, y: float) -> Vector2:
		return Vector2(W - d if right else d, H * 0.5 + y)

	## 호를 따라가는 띠. 안쪽 반지름 r0 의 색 c0 에서 바깥 r1 의 색 c1 로 변하고, 양 끝(|각도| = half)으로 갈수록 가늘고 옅어진다.
	func _band(r0: float, c0: Color, r1: float, c1: Color, half: float, taper: bool) -> void:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var mid: float = (r0 + r1) * 0.5
		for i in STEPS + 1:
			var u: float = float(i) / STEPS * 2.0 - 1.0
			var k: float = cos(u * PI * 0.5)
			var dir := Vector2.from_angle(u * half)
			for e in 2:
				var r: float = r0 if e == 0 else r1
				if taper:
					r = lerpf(mid, r, k)
				pts.append(_at(REACH - R + dir.x * r, dir.y * r))
				var c: Color = c0 if e == 0 else c1
				cols.append(Color(c, c.a * (minf(k * 2.0, 1.0) if taper else k * k)))
			if i < STEPS:
				var b: int = i * 2
				idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)

	func _draw() -> void:
		var col: Color = RIGHT_COLOR if right else LEFT_COLOR
		var core: Color = col.lerp(Color.WHITE, 0.55 + 0.25 * shine)
		# 글자 뒤 그늘: 호 안쪽만 어둡고 가장자리가 없다
		_band(0.0, Color(INK, 0.9), R, Color(INK, 0.62), SPAN * 1.5, false)
		# 호 안쪽으로 스미는 빛, 바깥으로 살짝 번지는 빛
		var glow: float = 0.4 + 0.2 * shine
		_band(R - 110.0, Color(col, 0.0), R, Color(col, glow), SPAN * 1.15, false)
		_band(R, Color(col, glow * 0.8), R + 22.0, Color(col, 0.0), SPAN * 1.15, false)
		# 가는 바탕 호 + 가운데로 모이는 초승달
		_band(R - 1.0, Color(col, 0.6), R, Color(col, 0.6), SPAN, false)
		var half: float = SPAN * lerpf(1.0, 0.08, progress)
		_band(R - 7.0, Color(core, 1.0), R + 0.5, Color(core, 1.0), half, true)
		# 공중 판정선 위에서 바깥으로 흘러가는 꺾쇠
		for i in 3:
			var u: float = (i + fposmod(progress * 2.0, 1.0)) / 3.0
			var tip: float = TEXT_D + 42.0 - u * 96.0
			draw_polyline(PackedVector2Array([_at(tip + 12.0, 26.0 - 13.0), _at(tip, 26.0), _at(tip + 12.0, 26.0 + 13.0)]),
				Color(core, sin(u * PI)), 3.0, true)

## 안내 문구: 가장자리 없는 그늘 + 문구
func _build_guide() -> void:
	_guide_box = Control.new()
	_guide_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_box.modulate.a = 0.0
	Ui.place(_guide_box, 0.0, GUIDE_Y, 1.0, GUIDE_Y, 0.0, -27.0, 0.0, 27.0)
	_root.add_child(_guide_box)
	var shade := SoftShade.new(0.95)
	Ui.place(shade, 0.5, 0.5, 0.5, 0.5, -480.0, -44.0, 480.0, 44.0)
	_guide_box.add_child(shade)
	_guide = Ui.hbox(0)
	_guide.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.place(_guide, 0.0, 0.0, 1.0, 1.0)
	_guide_box.add_child(_guide)

func _build_card() -> void:
	_card = Ui.vbox(2)
	_card.modulate.a = 0.0
	Ui.place(_card, 0.0, 0.5, 1.0, 0.5, 0.0, -240.0, 0.0, -100.0)
	_root.add_child(_card)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(holder)
	var shade := SoftShade.new(0.95)
	Ui.place(shade, 0.5, 0.0, 0.5, 0.0, -460.0, -50.0, 460.0, 190.0)
	holder.add_child(shade)

## 끝났을 때의 문구 뒤 슬랩: 가운데에서 좌우로 열리는 어두운 평행사변형 + 위아래 가는 선 + 양옆 보라→자홍 줄
class _BannerSlab extends Control:
	const H := 68.0
	const PAD := 46.0
	var text_w: float = 0.0
	var accent: Color = Color.WHITE
	var open: float = 0.0:
		set(v):
			open = v
			queue_redraw()
	var flash: float = 1.0:       # 위아래 선 색: 1 = 강조색, 0 = 흰색
		set(v):
			flash = v
			queue_redraw()
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var half: float = (text_w * 0.5 + PAD) * open
		if half < 1.0:
			return
		var y0: float = c.y - H * 0.5
		var y1: float = c.y + H * 0.5
		var skew: float = H * Ui.SLANT
		var x0: float = c.x - half - skew * 0.5
		var x1: float = c.x + half - skew * 0.5
		Ui.smooth_poly(self, PackedVector2Array([
			Vector2(x0 + skew, y0), Vector2(x1 + skew, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([Color(0.03, 0.025, 0.07, 0.8)]))
		var edge_col := Color(Ui.TEXT.lerp(accent, flash), 0.75)
		draw_rect(Rect2(x0 + skew, y0, x1 - x0, 1.5), edge_col)
		draw_rect(Rect2(x0, y1 - 1.5, x1 - x0, 1.5), edge_col)
		var cols := PackedColorArray([Ui.VIOLET, Ui.VIOLET, Ui.MAGENTA, Ui.MAGENTA])
		# 오른쪽: 굵은 줄 + 가는 줄, 왼쪽: 거울상
		for side: float in [1.0, -1.0]:
			var edge: float = x1 if side > 0.0 else x0
			for bar: Vector2 in [Vector2(8.0, 14.0), Vector2(30.0, 5.0)]:
				var a: float = edge + side * bar.x if side > 0.0 else edge - bar.x - bar.y
				Ui.smooth_poly(self, PackedVector2Array([
					Vector2(a + skew, y0), Vector2(a + bar.y + skew, y0), Vector2(a + bar.y, y1), Vector2(a, y1)]), cols)

## 화면 맨 위 진행 선
class _ProgressLine extends Control:
	var value: float = 0.0:
		set(v):
			value = v
			queue_redraw()
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_rect(Rect2(0.0, 0.0, size.x, 2.0), Color(1, 1, 1, 0.1))
		var w: float = size.x * value
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0.0), Vector2(w, 2.0), Vector2(0.0, 2.0)]),
			PackedColorArray([Ui.VIOLET, Ui.MAGENTA, Ui.MAGENTA, Ui.VIOLET]))
		# 머리 표시
		draw_rect(Rect2(w - 1.5, 0.0, 3.0, size.y), Ui.TEXT)

## 글자 뒤 구석을 살짝 어둡게 (패널 대신)
class _CornerShade extends Control:
	var flip: bool = false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var strong := Color(0.02, 0.015, 0.05, 0.66)
		var clear := Color(0.02, 0.015, 0.05, 0.0)
		var a: Color = clear if flip else strong
		var b: Color = strong if flip else clear
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]),
			PackedColorArray([a, b, clear, clear]))

## 일식 원반을 두르는 가는 호 (일시정지, 결과 화면과 같은 선). value 0 -> 1 로 닫힌다.
class _CountRing extends Control:
	const RING := 1.14
	var rect := Rect2()
	var value: float = 0.0:
		set(v):
			value = v
			queue_redraw()
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r: float = rect.size.y * 0.5 * RING
		draw_set_transform(rect.get_center(), 0.0, Vector2(rect.size.x / maxf(rect.size.y, 1.0), 1.0))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 128, Color(1, 1, 1, 0.14), 1.0, true)
		var a: float = -PI * 0.5 + TAU * value
		if value > 0.002:
			draw_arc(Vector2.ZERO, r, -PI * 0.5, a, 128, Color(Ui.TEXT, 0.9), 1.6, true)
		var p := Vector2.from_angle(a) * r
		Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), PackedColorArray([Ui.TEXT]))

## 타이밍 오차 막대: 가운데 = 정확, 왼쪽 = 빠름, 오른쪽 = 느림. 최근 타격이 눈금으로 남았다 사라진다.
class _ErrorMeter extends Control:
	const KEEP := 24
	const LIFE := 2.4
	var _hits: Array[Vector3] = []       # (delta_ms, 남은 시간, 등급 색 인덱스)
	var _colors: Array[Color] = []
	var _avg: float = 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func push(delta_ms: float, color: Color) -> void:
		_hits.append(Vector3(delta_ms, LIFE, 0.0))
		_colors.append(color)
		if _hits.size() > KEEP:
			_hits.pop_front()
			_colors.pop_front()
		_avg = lerpf(_avg, delta_ms, 0.25)
	func _process(delta: float) -> void:
		for i in _hits.size():
			_hits[i].y = maxf(_hits[i].y - delta, 0.0)
		queue_redraw()
	func _draw() -> void:
		var mid: float = size.x * 0.5
		var cy: float = size.y * 0.5
		var span: float = GameConst.GREAT_MS
		var px: float = (size.x * 0.5) / span
		# 구간 바탕: GREAT 폭 전체, PERFECT 폭은 조금 더 밝게
		draw_rect(Rect2(0.0, cy - 1.0, size.x, 2.0), Color(1, 1, 1, 0.12))
		var pw: float = GameConst.PERFECT_MS * px
		draw_rect(Rect2(mid - pw, cy - 1.0, pw * 2.0, 2.0), Color(Ui.GOLD, 0.4))
		draw_rect(Rect2(mid - 0.75, cy - 8.0, 1.5, 16.0), Color(1, 1, 1, 0.7))
		for i in _hits.size():
			var h: Vector3 = _hits[i]
			if h.y <= 0.0:
				continue
			var x: float = mid + clampf(h.x, -span, span) * px
			draw_rect(Rect2(x - 1.0, cy - 6.0, 2.0, 12.0), Color(_colors[i], clampf(h.y / LIFE, 0.0, 1.0) * 0.9))
		# 최근 평균 위치
		var ax: float = mid + clampf(_avg, -span, span) * px
		Ui.smooth_poly(self, PackedVector2Array([Vector2(ax - 4.0, cy - 10.0), Vector2(ax + 4.0, cy - 10.0), Vector2(ax, cy - 5.0)]), PackedColorArray([Ui.TEXT]))
