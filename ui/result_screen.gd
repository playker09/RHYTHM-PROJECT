class_name ResultScreen
extends Control
## 결과 화면. 곡이 끝나면 카메라가 일식으로 다가가고(Stage 의 "result" 구도) 등급이 원반 안에서 드러난다.
## 등급이 높을수록 달이 많이 비켜나 해가 드러나고 회랑이 새벽빛으로 바뀐다. 원반을 두르는 가는 호 = 정확도. 오른쪽 = 판정 수, 콤보, 타이밍 분포.
## 숫자는 전부 ScoreManager 와 기록(user://records.cfg)의 실제 값이다.

signal action(id: String)    # "retry" | "quit"

const MARGIN := 56.0
const CAMERA_TIME := 1.5             # 카메라가 일식으로 다가가는 시간 (초). 등급은 도착한 뒤에 드러난다
const RING := 1.25                   # 정확도 호의 반지름 (원반의 배수). 드러난 해보다 바깥
const DAWN := {"AP": 1.0, "S": 0.72, "A": 0.45, "B": 0.24, "C": 0.1, "D": 0.0}      # 등급마다 해가 드러나는 정도

var _stage: Stage
var _disc: EclipseDisc
var _ring: _Ring
var _score_box: VBoxContainer
var _score_shade: SoftShade
var _score_lead: Label
var _score_label: Label
var _bars: Array[_Bar] = []
var _foot: Control

## song = {title, artist, level, diff, jacket}, best = 이번 플레이 전의 최고 기록 (없으면 빈 Dictionary)
func build(score: ScoreManager, song: Dictionary, new_record: bool, best: Dictionary, stage: Stage) -> void:
	_stage = stage
	Ui.place(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rank: String = score.rank()
	var total: int = score.counts[0] + score.counts[1] + score.counts[2]
	var side := SoftShade.new(0.9, true, true, 0.68)      # 글자가 시작하는 곳(0.57)까지는 돌 무늬가 비치지 않게
	Ui.place(side, 0.4, 0.0, 1.0, 1.0)
	add_child(side)

	# --- 일식: 등급과 정확도 ---
	_disc = EclipseDisc.new()
	add_child(_disc)
	_ring = _Ring.new()
	_ring.color = Ui.RANK_COLORS[rank]
	add_child(_ring)

	# --- 원반 아래: 점수 ---
	_score_shade = SoftShade.new(0.9, false, false, 0.62)      # 물결 줄무늬가 작은 글자를 가로지르지 않게
	add_child(_score_shade)
	_score_box = Ui.vbox(0)
	add_child(_score_box)
	var score_row := _center_row(_score_box, 0)
	_score_lead = Ui.d("", 58, Color(1, 1, 1, 0.22), 600, 1)
	score_row.add_child(_score_lead)
	_score_label = Ui.d("0", 58, Ui.TEXT, 600, 1)
	score_row.add_child(_score_label)
	var acc := _center_row(_score_box, 12)
	_pair(acc, "정확도", "%.2f%%" % score.accuracy())
	if new_record:
		acc.add_child(Ui.chip("신기록", Ui.MAGENTA, true, 13))
	if rank == "AP":
		acc.add_child(Ui.chip("ALL PERFECT", Ui.GOLD, true, 13))
	elif score.is_full_combo():
		acc.add_child(Ui.chip("FULL COMBO", Ui.CYAN, true, 13))
	var best_text: String = "이 난이도의 첫 기록입니다"
	if not best.is_empty():
		var diff: int = score.score - int(best["score"])
		best_text = "이전 최고 %s (%s%s)" % [Ui.fmt_int(int(best["score"])), "+" if diff >= 0 else "-", Ui.fmt_int(absi(diff))]
	var best_l := Ui.t(best_text, 14, Ui.TEXT_2)
	best_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_box.add_child(best_l)

	# --- 오른쪽: 곡, 판정, 콤보, 타이밍 ---
	var right := Ui.vbox(0)
	Ui.place(right, 0.57, 0.0, 1.0, 1.0, 0.0, 44.0, -MARGIN, -108.0)
	add_child(right)
	var song_row := Ui.hbox(16)
	right.add_child(song_row)
	var jacket := Jacket.new()
	jacket.custom_minimum_size = Vector2(72.0, 72.0)
	jacket.set_song(String(song["title"]), String(song.get("jacket", "")))
	song_row.add_child(jacket)
	var names := Ui.vbox(0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	song_row.add_child(names)
	var title := Ui.song(String(song["title"]), 28)
	Ui.ellipsis(title)
	names.add_child(title)
	var artist := Ui.t(String(song["artist"]), 14, Ui.TEXT_2)
	Ui.ellipsis(artist)      # 줄이지 않으면 긴 이름이 오른쪽 판정 수를 화면 밖으로 민다
	names.add_child(artist)
	var slot: int = int(song.get("diff", -1))
	if slot >= 0:
		var chip := Ui.diff_chip(slot, int(song.get("level", 0)), true, 13)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		song_row.add_child(chip)
	right.add_child(Ui.gap(34.0))
	_add_bar(right, "PERFECT", score.counts[0], total, Ui.GOLD)
	right.add_child(Ui.gap(14.0))
	_add_bar(right, "GREAT", score.counts[1], total, Ui.CYAN)
	right.add_child(Ui.gap(14.0))
	_add_bar(right, "MISS", score.counts[2], total, Ui.RED)
	right.add_child(Ui.gap(26.0))
	var combo := Ui.hbox(0)
	right.add_child(combo)
	_pair(combo, "최대 콤보", "%s / %s" % [Ui.fmt_int(score.max_combo), Ui.fmt_int(score.total())])
	right.add_child(Ui.gap(26.0))
	var head := Ui.hbox(0)
	right.add_child(head)
	head.add_child(Ui.t("타이밍", 15, Ui.TEXT_2))
	head.add_child(Ui.expander())
	head.add_child(Ui.t(_timing_summary(score.deltas), 14, Ui.TEXT_2))
	right.add_child(Ui.gap(8.0))
	var hist := _Histogram.new()
	hist.set_deltas(score.deltas, score.fast, score.slow)
	hist.custom_minimum_size = Vector2(0.0, 90.0)
	hist.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(hist)

	# --- 하단 ---
	var floor_shade := SoftShade.from_bottom(0.92)
	Ui.place(floor_shade, 0.0, 1.0, 1.0, 1.0, 0.0, -120.0)
	add_child(floor_shade)
	var foot := Ui.hbox(14)
	_foot = foot
	Ui.place(foot, 0.0, 1.0, 1.0, 1.0, MARGIN, -68.0, -MARGIN, -22.0)
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN      # 컨트롤러 안내는 두 줄이라 위로 자란다
	add_child(foot)
	var hints := Ui.hints([["R", "다시 하기"], ["Esc", "곡 선택"]], [["1", "다시 하기"], ["2", ""], ["3", "곡 선택"], ["4", ""]])
	foot.add_child(hints)
	foot.add_child(Ui.expander())
	var retry := Ui.button("다시 하기")
	retry.pressed.connect(_press.bind("retry"))
	retry.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(retry)
	var quit := Ui.button("곡 선택   3" if Settings.controller else "곡 선택   Enter", true)
	quit.pressed.connect(_press.bind("quit"))
	quit.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(quit)

	_animate(score, rank, side, right, foot)

## 키 안내와 버튼이 나왔는가. 그 전에는 키와 클릭을 받지 않는다: 곡 끝에 연달아 누른 키가 결과를 건너뛰지 않게 한다
func is_ready_for_input() -> bool:
	return _foot.modulate.a > 0.5

## Enter = 흰 버튼. R 과 Esc 는 Game 이 받는다 (같은 조건)
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and is_ready_for_input():
		var k := event as InputEventKey
		if k.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and not k.alt_pressed:
			get_viewport().set_input_as_handled()
			action.emit("quit")
		elif k.physical_keycode == KEY_UP and Settings.controller:      # 컨트롤러의 1번 버튼(A)
			get_viewport().set_input_as_handled()
			action.emit("retry")

func _press(id: String) -> void:
	if is_ready_for_input():
		action.emit(id)

func _process(_delta: float) -> void:
	if _stage == null:
		return
	_disc.follow(_stage.eclipse_rect())
	var c: Vector2 = _disc.center
	_ring.center = c
	# 좁은 창에서는 호가 화면 왼쪽 끝에 닿지 않게 줄인다
	_ring.radius = minf(_disc.radius * RING, (c.x - 20.0) * _disc.size.y / maxf(_disc.size.x, 1.0))
	_ring.stretch = _disc.size.x / maxf(_disc.size.y, 1.0)
	_ring.queue_redraw()
	var top: float = c.y + _disc.radius * RING + 8.0
	_score_box.position = Vector2(c.x - 260.0, top)
	_score_box.size = Vector2(520.0, 0.0)
	_score_shade.position = Vector2(c.x - 340.0, top - 40.0)
	_score_shade.size = Vector2(680.0, _score_box.size.y + 80.0)

func _center_row(parent: Control, sep: int) -> HBoxContainer:
	var row := Ui.hbox(sep)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row

func _pair(parent: Control, cap: String, value: String) -> void:
	var c := Ui.t(cap, 15, Ui.TEXT_2)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(c)
	if parent.get_theme_constant("separation") < 8:
		parent.add_child(Ui.expander())
	parent.add_child(Ui.d(value, 24, Ui.TEXT, 600))

func _fill_rank(rank: String) -> void:
	var px: int = roundi(_disc.radius * (1.2 if rank.length() == 1 else 0.88))
	var l := Ui.d(rank, px, Ui.TEXT, 700)
	Ui.gradient(l, Ui.TEXT, Ui.RANK_COLORS[rank], _disc.size.y * 0.8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Ui.place(l, 0.0, 0.0, 1.0, 1.0)
	_disc.content.add_child(l)

## 타이밍 분포 요약: 평균 오차(부호 있음). 타격이 없으면 "-"
func _timing_summary(deltas: Array[float]) -> String:
	if deltas.is_empty():
		return "타격 없음"
	var sum: float = 0.0
	for v in deltas:
		sum += v
	var mean: float = sum / deltas.size()
	return "평균 %+.1f ms  (%s)" % [mean, "빠름" if mean < -0.05 else ("느림" if mean > 0.05 else "정확")]

func _add_bar(parent: Control, caption: String, count: int, total: int, color: Color) -> void:
	var v := Ui.vbox(4)
	parent.add_child(v)
	var top := Ui.hbox(0)
	v.add_child(top)
	top.add_child(Ui.d(caption, 17, color, 600, 1))
	top.add_child(Ui.expander())
	top.add_child(Ui.d(Ui.fmt_int(count), 26, Ui.TEXT, 600))
	var bar := _Bar.new()
	bar.custom_minimum_size = Vector2(0.0, 2.0)
	bar.color = color
	bar.target = float(count) / maxf(total, 1)
	v.add_child(bar)
	_bars.append(bar)

func _set_score(v: float) -> void:
	var parts: PackedStringArray = Ui.fmt_score7(roundi(v))
	_score_lead.text = parts[0]
	_score_label.text = parts[1]

func _animate(score: ScoreManager, rank: String, side: Control, right: Control, foot: Control) -> void:
	for c: Control in [side, right, foot, _score_box, _score_shade, _ring]:
		c.modulate.a = 0.0
	_set_score(0.0)
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(CAMERA_TIME * 0.6)
	tw.tween_property(side, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_property(right, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_property(_score_box, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_property(_score_shade, "modulate:a", 1.0, 0.3)
	tw.parallel().tween_property(_ring, "modulate:a", 1.0, 0.3)
	# 점수와 정확도 호가 같이 차오르고, 다 차면 그림자가 비켜나며 등급이 드러난다
	tw.tween_method(_set_score, 0.0, float(score.score), 0.9)
	tw.parallel().tween_property(_ring, "shown", score.accuracy() / 100.0, 0.9)
	for b in _bars:
		tw.parallel().tween_property(b, "shown", b.target, 0.9)
	tw.tween_callback(func():
		_disc.swap(_fill_rank.bind(rank))
		create_tween().tween_method(_stage.set_reveal, 0.0, float(DAWN[rank]), 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		App.sfx("result", 0.5)
		# 등급 효과음이 지나간 뒤 결과 배경 음악 (연출 순서를 밀지 않게 따로 센다. 화면이 닫히면 같이 취소된다)
		create_tween().tween_callback(func(): App.bgm_play("result")).set_delay(0.9))
	tw.tween_property(foot, "modulate:a", 1.0, 0.3)

class _Bar extends Control:
	var color: Color = Color.WHITE
	var target: float = 0.0
	var shown: float = 0.0:
		set(v):
			shown = v
			queue_redraw()
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.09))
		draw_rect(Rect2(0.0, 0.0, size.x * shown, size.y), color)

## 일식을 두르는 정확도 호: 위에서 시작해 시계 방향, 한 바퀴 = 100%
class _Ring extends Control:
	var color: Color = Color.WHITE
	var center: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	var stretch: float = 1.0         # 일식이 옆으로 늘어난 비율
	var shown: float = 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_set_transform(center, 0.0, Vector2(stretch, 1.0))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 160, Color(1, 1, 1, 0.1), 1.0, true)
		if shown > 0.001:
			var end: float = -PI * 0.5 + TAU * shown
			draw_arc(Vector2.ZERO, radius, -PI * 0.5, end, 160, Color(color, 0.9), 1.6, true)
			# 100% 자리의 눈금과 지금 자리의 마름모
			draw_line(Vector2(0.0, -radius - 6.0), Vector2(0.0, -radius + 6.0), Color(1, 1, 1, 0.5), 1.0, true)
			var p := Vector2.from_angle(end) * radius
			Ui.smooth_poly(self, PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), PackedColorArray([color]))

## 타이밍 오차 분포 (빠름 <- 0 -> 느림). 타격(머리/플릭)의 실제 오차를 5ms 칸으로 센다.
class _Histogram extends Control:
	const BIN_MS := 5.0
	var _bins := PackedInt32Array()
	var _top: int = 1
	var _fast: String = ""
	var _slow: String = ""
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_deltas(deltas: Array[float], fast: int, slow: int) -> void:
		_fast = "FAST %d" % fast
		_slow = "SLOW %d" % slow
		var half: int = ceili(GameConst.GREAT_MS / BIN_MS)
		_bins.resize(half * 2)
		_bins.fill(0)
		for d in deltas:
			var i: int = clampi(floori(d / BIN_MS) + half, 0, half * 2 - 1)
			_bins[i] += 1
		_top = 1
		for v in _bins:
			_top = maxi(_top, v)
		queue_redraw()
	func _draw() -> void:
		var n: int = _bins.size()
		if n == 0:
			return
		var base: float = size.y - 22.0
		var w: float = size.x / n
		var f: Font = Ui.font(true, 500, 1)
		draw_rect(Rect2(0.0, base, size.x, 1.0), Ui.LINE)
		for i in n:
			var ms: float = (i - n * 0.5 + 0.5) * BIN_MS
			var col: Color = Ui.GOLD if absf(ms) <= GameConst.PERFECT_MS else Ui.CYAN
			var h: float = base * float(_bins[i]) / float(_top)
			if h > 0.0:
				# 꼭대기만 밝고 아래로 옅어지는 기둥
				var x0: float = i * w + 2.0
				var x1: float = (i + 1) * w - 2.0
				draw_polygon(PackedVector2Array([Vector2(x0, base - h), Vector2(x1, base - h), Vector2(x1, base), Vector2(x0, base)]),
					PackedColorArray([Color(col, 0.75), Color(col, 0.75), Color(col, 0.12), Color(col, 0.12)]))
				draw_rect(Rect2(x0, base - h, x1 - x0, 2.0), col)
		draw_rect(Rect2(size.x * 0.5 - 0.5, 0.0, 1.0, base), Color(1, 1, 1, 0.3))
		draw_string(f, Vector2(0.0, size.y - 2.0), _fast, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Ui.TEXT_2)
		draw_string(f, Vector2(0.0, size.y - 2.0), "0", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Ui.TEXT_2)
		draw_string(f, Vector2(0.0, size.y - 2.0), _slow, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 13, Ui.TEXT_2)
