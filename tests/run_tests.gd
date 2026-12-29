extends SceneTree
## 단위 테스트 러너 (GUT 없이 실행 가능). 순수 로직(JudgeLogic, TimingMap, Judge, ScoreManager)을 검증한다.
## 실행: Godot --headless --path . -s tests/run_tests.gd

var _checks: int = 0
var _fails: int = 0

func _init() -> void:
	test_grades()
	test_miss_window()
	test_timing_map()
	test_draw_clock()
	test_go_time()
	test_chart_loader()
	test_broken_chart()
	test_effects()
	test_tap_flow()
	test_hold_flow()
	test_hold_late_head()
	test_lane_clock()
	test_score()
	test_score_rank()
	test_field_logic()
	test_field_noise()
	test_glitch_pulse()
	test_field_flow()
	test_flick_logic()
	test_flick_flow()
	test_flick_at_edge()
	test_flick_width_and_air_alert()
	test_chart_summary()
	test_lane_keys()
	test_pad_nav()
	test_slider()
	test_slider_value()
	test_sync_meter()
	print("%d checks, %d failed" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)

# --- 망가진 채보 ---
## 형식이 틀린 값은 그 항목만 버리고 나머지는 읽는다 (오류로 멈추지 않는다)
func test_broken_chart() -> void:
	for raw: Variant in [{"type": "tap", "time": null, "lane": 0}, {"type": "tap", "time": 1e9, "lane": 0}, {"type": "tap", "time": 5, "lane": []}, {"type": "hold", "time": 5, "end": {}, "lane": 1},
			{"type": "field", "keys": 3}, {"type": "field", "keys": [{"time": 1, "center": 0.5}, {"time": 2, "center": 0.5, "width": 0.3}]}, {"type": "flick", "time": "x"}]:
		_check(ChartLoader._parse_note(raw) == null, "broken note dropped: " + str(raw))
	_check(ChartLoader._parse_note({"type": "tap", "time": 5, "lane": 3}).lane == 3, "good note kept")
	var path := "res://tests/broken.json"
	var c: ChartData = ChartLoader.load_chart(path)
	_check(c != null and c.title == "" and c.offset_ms == 0.0 and c.notes.size() == 1 and c.effects.is_empty(), "broken chart: keeps the one good note")
	_check(c.timing.bpm_max() == 150.0, "broken chart: absurd BPM dropped")

# --- 싱크 맞추기 ---
## late 만큼 늦고 spread 만큼 흔들리는 사람이 박마다 한 번씩 누른다
func _sync_taps(late: float, spread: float, n: int = SyncMeter.COUNT) -> Array[float]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var out: Array[float] = []
	for i in n:
		out.append((4 + i) * 500.0 + late + rng.randfn(0.0, spread))
	return out

func test_sync_meter() -> void:
	var m: Dictionary = SyncMeter.measure(_sync_taps(31.0, 0.0), 500.0)
	_check(m["ok"] and is_equal_approx(m["late_ms"], 31.0) and SyncMeter.offset_for(m["late_ms"]) == -31.0, "late taps -> negative offset")
	m = SyncMeter.measure(_sync_taps(-40.0, 0.0), 500.0)
	_check(m["ok"] and SyncMeter.offset_for(m["late_ms"]) == 40.0, "early taps -> positive offset")
	m = SyncMeter.measure(_sync_taps(30.0, 25.0), 500.0)
	_check(m["ok"] and absf(m["late_ms"] - 30.0) < 15.0, "ordinary human spread still measures")
	_check(not SyncMeter.measure(_sync_taps(30.0, 90.0), 500.0)["ok"], "scattered taps are refused")
	_check(not SyncMeter.measure([] as Array[float], 500.0)["ok"], "no taps are refused")
	# 한두 번 잘못 누른 것은 빼고 센다
	var taps: Array[float] = _sync_taps(20.0, 0.0)
	taps[3] += 190.0
	taps[9] -= 160.0
	m = SyncMeter.measure(taps, 500.0)
	_check(m["ok"] and is_equal_approx(m["late_ms"], 20.0) and not m["kept"][3] and not m["kept"][9] and m["kept"][0], "stray taps are left out")
	# 무선 이어폰처럼 많이 늦어도 앞 박을 일찍 누른 것으로 보지 않는다. 박과 박 사이에 걸쳐도 갈라지지 않는다
	m = SyncMeter.measure(_sync_taps(250.0, 20.0), 500.0)
	_check(m["ok"] and absf(m["late_ms"] - 250.0) < 12.0 and SyncMeter.offset_for(m["late_ms"]) == -GameConst.OFFSET_MAX_MS, "very late taps clamp to the limit")
	m = SyncMeter.measure(_sync_taps(378.0, 20.0), 500.0)
	_check(m["ok"] and m["spread_ms"] < 40.0, "taps around the wrap point stay together")
	# 반 박마다 두 배로 누르면 정하지 않는다
	taps = []
	for i in SyncMeter.COUNT:
		taps.append(2000.0 + i * 250.0)
	_check(not SyncMeter.measure(taps, 500.0)["ok"], "tapping twice a beat is refused")
	_check(is_equal_approx(SyncMeter.near(2490.0, 500.0), -10.0) and is_equal_approx(SyncMeter.near(2030.0, 500.0), 30.0), "nearest beat")

# --- 레인 키 ---
func test_lane_keys() -> void:
	var def: Array[int] = LaneKeys.DEFAULT
	var dfjk: Array[int] = [KEY_D, KEY_F, KEY_J, KEY_K]
	_check(LaneKeys.current() == def, "project default keys = LaneKeys.DEFAULT")
	_check(LaneKeys.sanitize([KEY_D, KEY_F, KEY_J, KEY_K]) == dfjk, "sanitize keeps valid keys")
	_check(LaneKeys.sanitize(null) == def and LaneKeys.sanitize("x") == def and LaneKeys.sanitize([KEY_D]) == def, "sanitize: broken value -> default")
	_check(LaneKeys.sanitize([KEY_D, KEY_D, KEY_J, KEY_K]) == def, "sanitize: duplicate -> default")
	_check(LaneKeys.sanitize([KEY_R, KEY_F, KEY_J, KEY_K]) == def and LaneKeys.sanitize([KEY_D, KEY_F, KEY_J, KEY_K, KEY_L]) == def, "sanitize: blocked key / wrong count -> default")
	var keys: Array[int] = def
	for i in 4:
		keys = LaneKeys.assign(keys, i, dfjk[i])
	_check(keys == dfjk and LaneKeys.DEFAULT == [KEY_A, KEY_S, KEY_D, KEY_F], "assign in order gives D F J K")
	_check(LaneKeys.assign(def, 0, KEY_F) == [KEY_F, KEY_S, KEY_D, KEY_A], "assign swaps a key used by another lane")
	for k: int in [KEY_ESCAPE, KEY_ENTER, KEY_TAB, KEY_F11, KEY_R, KEY_1, KEY_2, KEY_SHIFT, KEY_NONE]:
		_check(not LaneKeys.is_allowed(k), "blocked key %d" % k)
	_check(LaneKeys.is_allowed(KEY_SPACE) and LaneKeys.is_allowed(KEY_SEMICOLON), "space and ; are allowed")
	_check(LaneKeys.label(KEY_SEMICOLON) == ";" and LaneKeys.label(KEY_SPACE) == "Space" and LaneKeys.label(KEY_KP_4) == "N4", "short key names")
	# 설정 파일에 저장했다가 읽어도 그대로인지
	var cfg := ConfigFile.new()
	cfg.set_value("input", "lane_keys", Array(dfjk, TYPE_NIL, "", null))
	var back := ConfigFile.new()
	back.parse(cfg.encode_to_text())
	_check(LaneKeys.sanitize(back.get_value("input", "lane_keys", null)) == dfjk, "keys survive the settings file")
	# 실제 입력과 튜토리얼 문구
	LaneKeys.apply(dfjk)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	ev.pressed = true
	_check(ev.is_action_pressed("lane_2") and not ev.is_action_pressed("lane_0"), "new key drives its lane")
	ev.physical_keycode = KEY_A
	_check(not ev.is_action_pressed("lane_0"), "old key no longer works")
	_check(LaneKeys.guide_labels("A S D F", LaneKeys.labels(LaneKeys.current())) == PackedStringArray(["D", "F", "J", "K"]), "guide shows the chosen keys")
	_check(LaneKeys.guide_labels("끝날 때까지", LaneKeys.labels(LaneKeys.current())).is_empty(), "other guide parts stay as text")
	_check(LaneKeys.guide_labels(LaneKeys.GUIDE_KEYS, PackedStringArray(LaneKeys.PAD_LABELS)) == PackedStringArray(["1", "2", "3", "4"]), "controller guide shows button numbers")
	LaneKeys.apply(def)
	_check(LaneKeys.current() == def, "keys restored")

# --- 컨트롤러로 메뉴 움직이기 ---
func test_pad_nav() -> void:
	_check(PadNav.menu_key(KEY_A) == KEY_UP and PadNav.menu_key(KEY_S) == KEY_ESCAPE and PadNav.menu_key(KEY_D) == KEY_ENTER and PadNav.menu_key(KEY_F) == KEY_DOWN, "pad buttons: up / back / start / down")
	_check(PadNav.menu_key(KEY_UP) == KEY_NONE and PadNav.menu_key(KEY_R) == KEY_NONE, "other keys are left alone")
	var step: float = PadNav.STEP_PX
	var k := PadNav.new()
	_check(k.turn(step * 0.6, 0.0) == 0 and k.turn(step * 0.6, 16.0) == 1 and k.turn(step * 0.6, 32.0) == 0, "knob: one step per STEP_PX, the rest carries over")
	_check(k.turn(-step * 0.6, 48.0) == 0 and k.turn(-step * 0.6, 64.0) == -1, "knob: turning back starts over")
	k.reset()
	_check(k.turn(step * 0.9, 1000.0) == 0 and k.turn(step * 0.9, 1000.0 + PadNav.IDLE_MS * 2.0) == 0, "knob: a pause forgets the partial turn")
	_check(k.turn(step * 50.0, 5000.0) == PadNav.MAX_STEPS, "knob: a hard spin is capped")
	# 버튼 한 번 = 한 칸
	var b := PadNav.new()
	var down := func(_key: int) -> bool: return true
	var up := func(_key: int) -> bool: return false
	_check(b.press(KEY_F, 0.0) and not b.press(KEY_F, 0.0) and not b.press(KEY_F, 200.0), "button: repeated downs while held count once")
	_check(b.update(down, PadNav.REPEAT_DELAY_MS - 1.0).is_empty(), "button: no repeat before the delay")
	_check(b.update(down, PadNav.REPEAT_DELAY_MS) == [KEY_F] and b.update(down, PadNav.REPEAT_DELAY_MS + 1.0).is_empty(), "button: repeats one at a time while held")
	b.update(up, 1000.0)
	_check(not b.press(KEY_F, 1016.0), "button: bounce on release is ignored")
	b.update(up, 1032.0)
	_check(b.press(KEY_F, 1100.0), "button: the next real press counts")
	b.update(up, 1105.0)
	_check(not b.press(KEY_F, 1150.0), "button: bounce on press is ignored")
	_check(b.press(KEY_A, 1150.0), "button: another button counts right away")
	b.press(KEY_D, 1150.0)
	_check(b.update(down, 9000.0) == [KEY_F, KEY_A], "button: only up / down repeat")

## 슬라이더로 값 조절: 어디서 시작해도 끝까지 가고, 튀지 않는다
func test_slider_value() -> void:
	for start: Array in [[1.0, 0.5], [7.9, 0.05], [0.5, 0.97], [3.0, 0.0]]:
		var f := PadNav.Follow.new()
		var v: float = start[0]
		var x: float = start[1]
		var jump: float = 0.0
		for goal: float in [1.0, 0.0, 1.0]:
			while x != goal:
				var to: float = move_toward(x, goal, 0.002)
				var next: float = f.move(v, 0.1, 0.5, 8.0, x, to)
				if x > 0.02 and x < 0.9:
					jump = maxf(jump, absf(next - v))
				v = next
				x = to
			_check(is_equal_approx(v, 8.0 if goal > 0.5 else 0.5), "slider value: from %s reaches the end at %.0f: %.1f" % [start, goal, v])
		_check(jump < 0.45, "slider value: no jump from %s: %.2f" % [start, jump])

## 컨트롤러 슬라이더: 위치가 곧 커서 위치
func test_slider() -> void:
	_check(FieldController.slider_to_x(-1.0) == 0.0 and FieldController.slider_to_x(0.0) == 0.5 and FieldController.slider_to_x(1.0) == 1.0, "slider: ends and middle match the screen")
	var log: Array = []
	var n := NoteData.new()
	n.type = NoteData.Type.FLICK
	n.time = 1000.0
	n.x = 0.5
	n.dir = "right"
	var chart := ChartData.new()
	chart.timing = TimingMap.new([{"time": 0.0, "bpm": 120.0}])
	chart.notes.append(n)
	var j := Judge.new()
	j.field = FieldController.new()
	j.setup(chart)
	j.field.setup(chart)
	j.field.sensitivity = 2.5
	j.judged.connect(func(_n: NoteData, g: int, _d: float, _t: bool): log.append(g))
	j.field.place(0.2)
	_check(j.field.cursor_x == 0.2 and j.field.velocity() == 0.0 and log.is_empty(), "slider: placing the cursor is not a flick")
	j.place_cursor(0.45, 990.0)
	j.place_cursor(0.8, 1000.0)
	_check(is_equal_approx(j.field.cursor_x, 0.8) and log == [JudgeLogic.Grade.PERFECT], "slider: cursor lands on the slider position whatever the sensitivity, flick counts: %s" % [log])
	j.field.free()
	j.free()

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: " + msg)

# --- JudgeLogic ---
func test_grades() -> void:
	var P := JudgeLogic.Grade.PERFECT
	var G := JudgeLogic.Grade.GREAT
	var M := JudgeLogic.Grade.MISS
	_check(JudgeLogic.grade_from_delta(0.0) == P, "0ms perfect")
	_check(JudgeLogic.grade_from_delta(35.0) == P, "+35 perfect")
	_check(JudgeLogic.grade_from_delta(-35.0) == P, "-35 perfect")
	_check(JudgeLogic.grade_from_delta(36.0) == G, "36 great")
	_check(JudgeLogic.grade_from_delta(-70.0) == G, "-70 great")
	_check(JudgeLogic.grade_from_delta(71.0) == M, "71 miss")

func test_miss_window() -> void:
	_check(not JudgeLogic.is_missed(1070.0, 1000.0), "1070 not yet missed")
	_check(JudgeLogic.is_missed(1071.0, 1000.0), "1071 missed")

# --- 그리는 시계 ---
func test_draw_clock() -> void:
	# 소리 장치의 재생 위치처럼 160ms 마다 약 10.7ms 앞서갔다 물러나는 곡 시계를 60fps 로 읽는다
	var c := DrawClock.new()
	var raw_worst: float = 0.0
	var worst: float = 0.0
	var gap_sum: float = 0.0
	var last_raw: float = 0.0
	var last: float = 0.0
	var backwards: bool = false
	var between: Array[float] = []       # 프레임 사이 아무 순간이나 읽은 값의 오차 (탭/긴 노트 판정)
	for i in 600:
		var real: float = 5000.0 + i * 16.667
		var raw: float = real - 4000.0 + fposmod(real, 160.0) / 160.0 * 10.667
		var shown: float = c.step(real, raw)
		if i > 180:
			raw_worst = maxf(raw_worst, absf(raw - last_raw - 16.667))
			worst = maxf(worst, absf(shown - last - 16.667))
			gap_sum += shown - raw
			backwards = backwards or shown < last
			var later: float = fposmod(i * 7.3, 16.667)
			between.append(c.at(real + later) - (real + later - 4000.0))
		last_raw = raw
		last = shown
	_check(raw_worst > 8.0 and worst < 0.4, "draw clock steps evenly (raw %.1f -> %.2f ms)" % [raw_worst, worst])
	_check(absf(gap_sum / 419.0) < 0.5 and not backwards, "draw clock keeps the song's average time")
	_check(between.max() - between.min() < 1.0 and absf(between[0] - 5.33) < 0.6 and c.shown_ms == last, "draw clock is even between frames (%.2f..%.2f ms)" % [between.min(), between.max()])
	# 멈췄다 가면 그린 자리에서 이어지고, 크게 벌어지면(건너뛰기) 바로 맞춘다
	c.resume(20000.0)
	_check(absf(c.step(20016.0, last + 20.0) - last - 16.0) < 0.5, "draw clock resumes where it stopped")
	_check(c.step(20032.0, 90000.0) == 90000.0 and c.step(20048.0, 500.0) == 500.0, "draw clock snaps on a jump")

# --- TimingMap ---
func test_timing_map() -> void:
	var tm := TimingMap.new([{"time": 0, "bpm": 120}])
	var ticks: Array[float] = tm.tick_times(2000.0, 3000.0, 0.125)
	_check(ticks.size() == 16, "120bpm 1s hold = 16 ticks, got %d" % ticks.size())
	_check(is_equal_approx(ticks[0], 2062.5), "first tick 2062.5")
	_check(is_equal_approx(ticks[15], 3000.0), "last tick = end")

	var tm2 := TimingMap.new([{"time": 0, "bpm": 120}, {"time": 1000, "bpm": 60}])
	var t2: Array[float] = tm2.tick_times(0.0, 2000.0, 0.125)
	_check(t2.size() == 24, "bpm change tick count, got %d" % t2.size())
	_check(is_equal_approx(t2[t2.size() - 1], 2000.0), "bpm change last = end")

	# 바닥 선: 구간이 이어지고, 긴 구간은 마디를 새로 시작하고, 짧은 구간은 박을 잇는다
	var tm3 := TimingMap.new([{"time": 0, "bpm": 120}, {"time": 3000, "bpm": 60}, {"time": 5000, "bpm": 120}])
	var segs: Array[Vector3] = tm3.segments(1000.0, 6000.0)
	_check(segs.size() == 3, "segments in view, got %d" % segs.size())
	_check(segs[0].is_equal_approx(Vector3(1000.0, 2.0, 500.0)), "segment 0 starts now")
	_check(segs[1].is_equal_approx(Vector3(3000.0, 6.0, 1000.0)), "short segment keeps counting beats")
	_check(segs[2].is_equal_approx(Vector3(5000.0, 8.0, 500.0)), "long segment starts a bar")
	_check(tm3.segments(5500.0, 6000.0) == [Vector3(5500.0, 9.0, 500.0)], "segment after last change")
	_check(TimingMap.new([{"time": 0, "bpm": 120}, {"time": 1000, "bpm": 60}]).segments(1000.0, 1000.0)[0].y == 4.0, "last segment realigns bar")
	_check(tm3.segments(-500.0, -400.0) == [Vector3(-500.0, -1.0, 500.0)], "segment before start")
	for t: float in [-500.0, 1000.0, 3000.0, 4200.0, 5500.0]:
		_check(is_equal_approx(tm3.bar_beat_at(t), tm3.segments(t, t)[0].y), "bar_beat_at matches segments at %d" % t)
	_check(tm3.main_segment(20000.0) == Vector2(5000.0, 120.0) and tm3.main_segment(4000.0) == Vector2(0.0, 120.0), "main segment")

func test_go_time() -> void:
	var c := ChartData.new()
	_check(c.go_time_ms() == 0.0, "go time without notes")
	c.notes.assign([NoteData.make_tap(0.0, 0)])
	_check(c.go_time_ms() == -GameConst.READY_MS, "early first note moves GO earlier")
	c.notes.assign([NoteData.make_tap(2500.0, 0)])
	_check(c.go_time_ms() == 0.0, "late first note keeps GO at 0")

# --- ChartLoader ---
func test_chart_loader() -> void:
	var chart: ChartData = ChartLoader.load_chart("res://charts/sample/nm.json")
	_check(chart != null, "sample chart loads")
	if chart == null:
		return
	_check(chart.notes.size() > 50, "sample has notes")
	var sorted: bool = true
	for i in range(1, chart.notes.size()):
		if chart.notes[i].time < chart.notes[i - 1].time:
			sorted = false
	_check(sorted, "notes sorted by time")
	_check(ChartLoader.load_chart("res://nope.json") == null, "missing file -> null")

# --- 연출 (effects) ---
func test_effects() -> void:
	var fx: Array[Dictionary] = ChartLoader.parse_effects([
		{"type": "spin", "time": 4000, "duration": 1000, "turns": 1, "dir": "ccw"},
		{"type": "flash", "time": 1000, "side": "right"},
		{"type": "flash", "time": 2000, "duration": 200, "side": "both", "strength": 0.5},
		{"type": "glitch", "time": 3000},
		{"type": "nope", "time": 0}, {"type": "flash"}, 7,
	])
	_check(fx.size() == 4, "bad effects dropped, got %d" % fx.size())
	_check(fx[0]["type"] == "flash" and fx[3]["type"] == "spin", "effects sorted by time")
	_check(is_equal_approx(fx[0]["strength"], 1.0) and is_equal_approx(fx[2]["duration"], 500.0), "effect defaults filled")
	_check(ChartLoader.parse_effects([{"type": "zoom", "time": 0}]).is_empty(), "removed type zoom dropped")
	var track := EffectTrack.new()
	track.setup(fx)
	var s: Dictionary = track.sample(999.0)
	_check(s["flash_r"] == 0.0 and s["glitch"] == 0.0 and s["spin"] == 0.0, "nothing before first effect")
	var both := EffectTrack.new()
	both.setup(ChartLoader.parse_effects([{"type": "glitch1", "time": 0, "strength": 0.4}, {"type": "glitch", "time": 100, "strength": 0.8}]))
	var g: Dictionary = both.sample(50.0)
	_check(is_equal_approx(g["glitch1"], 0.4) and g["glitch"] == 0.0, "glitch 1 only")
	g = both.sample(150.0)
	_check(is_equal_approx(g["glitch1"], 0.4) and is_equal_approx(g["glitch"], 0.8) and is_equal_approx(g["glitch_t"], 50.0), "glitch 1 and 2 at the same time")
	s = track.sample(1000.0)
	_check(is_equal_approx(s["flash_r"], 1.0) and s["flash_l"] == 0.0, "flash right only")
	_check(track.sample(1200.0)["flash_r"] < 1.0 and track.sample(1500.0)["flash_r"] == 0.0, "flash fades out")
	_check(is_equal_approx(track.sample(2100.0)["flash_l"], 0.5), "flash holds for duration, both sides")
	_check(track.sample(2700.0)["flash_l"] == 0.0, "held flash returns to 0")
	_check(is_equal_approx(track.sample(3100.0)["glitch"], 0.5) and track.sample(3500.0)["glitch"] == 0.0, "glitch window")
	_check(is_equal_approx(track.sample(4500.0)["spin"], PI), "spin halfway = half turn ccw")
	_check(track.sample(5000.0)["spin"] == 0.0, "spin ends at rest")

# --- Judge (순수 입력 시뮬레이션) ---
func _make_judge(notes: Array, log: Array) -> Judge:
	var chart := ChartData.new()
	for n in notes:
		chart.notes.append(n)
	var j := Judge.new()
	j.setup(chart)
	j.judged.connect(func(_n: NoteData, g: int, _d: float, tick: bool) -> void: log.append([g, tick]))
	return j

func test_tap_flow() -> void:
	var P := JudgeLogic.Grade.PERFECT
	var G := JudgeLogic.Grade.GREAT
	var M := JudgeLogic.Grade.MISS

	var log: Array = []
	var j := _make_judge([NoteData.make_tap(1000.0, 0)], log)
	j.press(0, 1010.0)
	_check(log.size() == 1 and log[0][0] == P, "tap perfect")
	j.free()

	log = []
	j = _make_judge([NoteData.make_tap(1000.0, 0)], log)
	j.press(0, 1050.0)
	_check(log.size() == 1 and log[0][0] == G, "tap great")
	j.free()

	log = []
	j = _make_judge([NoteData.make_tap(1000.0, 0)], log)
	j.press(0, 900.0)
	_check(log.size() == 0, "too-early press ignored")
	j.release(0, 950.0)
	j.press(0, 1000.0)
	_check(log.size() == 1 and log[0][0] == P, "note still hittable after early press")
	j.free()

	log = []
	j = _make_judge([NoteData.make_tap(1000.0, 0)], log)
	j.advance(1070.0)
	_check(log.size() == 0, "not missed at 1070")
	j.advance(1071.0)
	_check(log.size() == 1 and log[0][0] == M, "missed at 1071")
	j.free()

	log = []
	j = _make_judge([NoteData.make_tap(1000.0, 0)], log)
	j.press(1, 1000.0)
	_check(log.size() == 0, "wrong lane ignored")
	j.free()

func test_hold_flow() -> void:
	var log: Array = []
	var j := _make_judge([NoteData.make_hold(2000.0, 3000.0, 1)], log)
	_check(j.total_judgements == 17, "hold total = head + 16 ticks, got %d" % j.total_judgements)
	j.press(1, 2000.0)
	j.advance(2500.0)
	j.release(1, 2500.0)       # 2500 tick까지는 눌린 상태로 판정
	j.advance(2750.0)          # 2562.5, 2625 : 떼기 유예(150ms) 안이라 OK / 2687.5, 2750 : MISS
	j.press(1, 2750.0)
	j.advance(2950.0)
	j.release(1, 2950.0)       # 끝(3000)보다 50ms 일찍 뗌 -> 유예 안이라 마지막 tick 도 OK
	j.advance(3001.0)          # 2812.5 ~ 3000 : 4 tick OK
	var ok_ticks: int = 0
	var miss_ticks: int = 0
	var heads: int = 0
	for e in log:
		if not e[1]:
			heads += 1
		elif e[0] == JudgeLogic.Grade.PERFECT:
			ok_ticks += 1
		else:
			miss_ticks += 1
	_check(heads == 1, "one head judgement")
	_check(ok_ticks == 14, "14 ticks ok (release grace), got %d" % ok_ticks)
	_check(miss_ticks == 2, "2 ticks missed after grace, got %d" % miss_ticks)
	j.free()

## 긴 노트를 GREAT 안에서 늦게 누르면 그 전에 지나간 tick 도 이어진다 (120bpm: 첫 tick = +62.5)
func test_hold_late_head() -> void:
	var P := JudgeLogic.Grade.PERFECT
	var G := JudgeLogic.Grade.GREAT
	var M := JudgeLogic.Grade.MISS

	var log: Array = []
	var j := _make_judge([NoteData.make_hold(1000.0, 1500.0, 0)], log)
	j.advance(1065.0)
	_check(log.is_empty(), "tick waits while the head can still be hit: %s" % [log])
	j.press(0, 1068.0)
	_check(log == [[G, false], [P, true]], "late GREAT head keeps the passed tick: %s" % [log])
	j.advance(1501.0)
	_check(log.size() == j.total_judgements and not log.any(func(e: Array) -> bool: return e[0] == M), "rest of the hold is unchanged")
	j.free()

	log = []
	j = _make_judge([NoteData.make_hold(1000.0, 1500.0, 0)], log)
	j.advance(1070.0)
	_check(log.is_empty(), "nothing judged at +70")
	j.advance(1071.0)
	_check(log == [[M, false], [M, true]], "missed head -> the waiting tick is a miss too: %s" % [log])
	j.press(0, 1100.0)
	j.advance(1501.0)
	_check(log.size() == j.total_judgements and log.count([M, true]) == 1 and log.count([P, true]) == 7, "pressing after the miss still earns the later ticks: %s" % [log])
	j.free()

	log = []
	j = _make_judge([NoteData.make_hold(1000.0, 1500.0, 0)], log)
	j.press(0, 1100.0)          # 화면이 끊겨서 첫 tick 과 머리 만료가 한꺼번에 정산될 때
	_check(log == [[M, false], [M, true]], "late press after a hitch: %s" % [log])
	j.free()

	log = []
	j = _make_judge([NoteData.make_hold(1000.0, 1500.0, 0)], log)
	j.press(0, 900.0)           # 너무 일찍 눌러서 머리로 안 쳐진 채 계속 누르고 있음: 예전과 같다
	j.advance(1063.0)
	_check(log == [[P, true]], "held key: tick does not wait: %s" % [log])
	j.advance(1071.0)
	_check(log == [[P, true], [M, false]], "early press still misses the head: %s" % [log])
	j.free()

## 시계가 둘: 탭/긴 노트/Flick 은 뒤로 물린 시각으로, Field 는 곡 시각으로 따로 정산한다
func test_lane_clock() -> void:
	var chart := ChartData.new()
	var field := NoteData.new()
	field.type = NoteData.Type.FIELD
	field.keys = [{"time": 1000.0, "center": 0.5, "width": 0.2}, {"time": 2000.0, "center": 0.5, "width": 0.2}]
	field.time = 1000.0
	field.end_time = 2000.0
	for n: NoteData in [NoteData.make_hold(1000.0, 2000.0, 0), field, NoteData.make_tap(3000.0, 1), _make_flick(3000.0, 0.5, "left")]:
		chart.notes.append(n)
	var fc := FieldController.new()
	fc.setup(chart)
	var count := {}                     # 노트 종류 * 10 + 등급 -> 개수
	var j := Judge.new()
	j.field = fc
	j.setup(chart)
	j.judged.connect(func(n: NoteData, g: int, _d: float, _t: bool) -> void: count[n.type * 10 + g] = count.get(n.type * 10 + g, 0) + 1)
	var hold: int = NoteData.Type.HOLD * 10
	var air: int = NoteData.Type.FIELD * 10
	j.press(0, 1000.0)
	j.advance(1500.0, 1475.0)
	_check(count.get(hold, 0) == 1 + 7 and count.get(air, 0) == 8, "hold ticks use the lane clock, field ticks the song clock: %s" % count)
	j.release(0, 1500.0)
	_check(count.get(hold, 0) == 1 + 8 and count.get(air, 0) == 8, "release settles hold ticks only")
	j.move_cursor(0.0, 1562.5)
	_check(count.get(hold, 0) == 1 + 8 and count.get(air, 0) == 9, "cursor settles field ticks only")
	count.clear()
	j.advance(3095.0, 3070.0)
	_check(not count.has(NoteData.Type.TAP * 10 + JudgeLogic.Grade.MISS), "tap still open at +70 on the lane clock")
	j.advance(3096.0, 3071.0)
	_check(count.get(NoteData.Type.TAP * 10 + JudgeLogic.Grade.MISS, 0) == 1, "tap missed at +71 on the lane clock")
	j.advance(3155.0, 3130.0)
	_check(not count.has(NoteData.Type.FLICK * 10 + JudgeLogic.Grade.MISS), "flick still open at +130 on the lane clock")
	j.advance(3156.0, 3131.0)
	_check(count.get(NoteData.Type.FLICK * 10 + JudgeLogic.Grade.MISS, 0) == 1, "flick missed at +131 on the lane clock")
	# 키는 프레임을 기다렸다 들어온다: 기다린 시간의 절반을 빼고, 화면이 오래 끊겼으면 정해진 만큼만 뺀다
	j.lane_time_fn = func() -> float: return 5000.0
	j._polled_us = Time.get_ticks_usec() - 10000
	_check(absf(j._key_time_ms() - 4995.0) < 0.5, "key time = middle of the frame")
	j._polled_us = Time.get_ticks_usec() - 1000000
	_check(j._key_time_ms() == 5000.0 - Judge.KEY_WAIT_MAX_MS, "key wait is capped")
	j.free()
	fc.free()

# --- Field ---
const KEYS := [{"time": 4000, "center": 0.3, "width": 0.25}, {"time": 6000, "center": 0.7, "width": 0.15}]

func test_field_logic() -> void:
	var mid: Dictionary = JudgeLogic.field_interp(KEYS, 5000.0)
	_check(is_equal_approx(mid["center"], 0.5) and is_equal_approx(mid["width"], 0.2), "field interp midpoint")
	var before: Dictionary = JudgeLogic.field_interp(KEYS, 3000.0)
	_check(is_equal_approx(before["center"], 0.3), "field clamp before start")
	var after: Dictionary = JudgeLogic.field_interp(KEYS, 7000.0)
	_check(is_equal_approx(after["width"], 0.15), "field clamp after end")
	_check(JudgeLogic.field_inside(0.55, 0.5, 0.2), "inside")
	_check(JudgeLogic.field_inside(0.6, 0.5, 0.2), "edge counts as inside")
	_check(not JudgeLogic.field_inside(0.61, 0.5, 0.2), "outside")
	_check(JudgeLogic.field_tick_result(true, 0.0, 150.0) == JudgeLogic.Grade.PERFECT, "tick inside")
	_check(JudgeLogic.field_tick_result(false, 150.0, 150.0) == JudgeLogic.GRADE_SKIP, "grace edge skip")
	_check(JudgeLogic.field_tick_result(false, 151.0, 150.0) == JudgeLogic.Grade.MISS, "past grace miss")

func test_field_noise() -> void:
	var raw := {"type": "field", "keys": KEYS, "noise": 0.7}
	var f: NoteData = ChartLoader._parse_note(raw)
	_check(is_equal_approx(f.noise, 0.7), "field noise parsed")
	raw["noise"] = 5
	_check(is_equal_approx(ChartLoader._parse_note(raw).noise, 1.0), "field noise clamped")
	raw["noise"] = "x"
	_check(ChartLoader._parse_note(raw).noise == 0.0, "field noise bad value = 0")
	raw.erase("noise")
	_check(ChartLoader._parse_note(raw).noise == 0.0, "field noise default 0")
	var a := FieldTears.sample(f, 4100.0, 5900.0, GlitchPulse.at(8.2, 500.0))
	var good := a.size() > 15
	for p in a:
		good = good and p[0] >= 4100.0 and p[1] <= 5900.0 and p[1] > p[0] and p[3] > p[2] and p[5] > p[4]
	_check(good, "field tears stay inside time range")
	_check(a == FieldTears.sample(f, 4100.0, 5900.0, GlitchPulse.at(8.2, 500.0)) and a != FieldTears.sample(f, 4100.0, 5900.0, GlitchPulse.at(8.8, 500.0)), "field tears depend on song time only")

func test_glitch_pulse() -> void:
	var map := TimingMap.new([{"time": 0, "bpm": 120}, {"time": 4000, "bpm": 200}])
	var at := func(t: float) -> Vector3:
		var b: Vector2 = map.beat_in_segment(t)
		return GlitchPulse.at(b.x, b.y)
	_check(at.call(500.0).x == 4.0 and at.call(500.0).y == 1.0, "glitch strongest on the beat")
	_check(is_equal_approx(at.call(550.0).y, 0.6) and is_equal_approx(at.call(600.0).y, 0.32), "glitch settles after the hit")
	_check(is_equal_approx(at.call(750.0).y, 0.85), "glitch off-beat weaker")
	_check(at.call(4000.0).x == 0.0 and at.call(4000.0).y == 1.0, "glitch restarts at a new BPM segment")

func test_field_flow() -> void:
	var chart := ChartData.new()
	var f := NoteData.new()
	f.type = NoteData.Type.FIELD
	f.keys = [{"time": 1000.0, "center": 0.5, "width": 0.2}, {"time": 2000.0, "center": 0.5, "width": 0.2}]
	f.time = 1000.0
	f.end_time = 2000.0
	chart.notes.append(f)
	var fc := FieldController.new()
	fc.setup(chart)
	var log: Array = []
	var j := Judge.new()
	j.field = fc
	j.setup(chart)
	j.judged.connect(func(_n: NoteData, g: int, _d: float, _t: bool) -> void: log.append(g))
	_check(j.total_judgements == 16, "field total 16 ticks, got %d" % j.total_judgements)

	j.advance(1500.0)                 # 안에 있음: tick 8개 PERFECT
	fc.set_cursor(0.9, 1500.0)        # 이탈
	j.advance(1600.0)                 # 1562.5: 유예 -> SKIP
	j.advance(1700.0)                 # 1625 SKIP, 1687.5 MISS
	j.advance(1750.0)                 # 1750 MISS
	_check(fc.is_outside, "controller reports outside")
	fc.set_cursor(0.5, 1750.0)        # 복귀
	_check(not fc.is_outside, "controller reports inside after return")
	j.advance(2001.0)                 # 4 tick PERFECT
	var ok: int = log.count(JudgeLogic.Grade.PERFECT)
	var miss: int = log.count(JudgeLogic.Grade.MISS)
	_check(ok == 12, "field 12 ok, got %d" % ok)
	_check(miss == 2, "field 2 miss, got %d" % miss)
	_check(log.size() == 14, "2 ticks skipped without judgement, got %d" % log.size())

	# 마우스 이동량 -> 커서 (감도 2.0, 250px = 0.5)
	fc.sensitivity = 2.0
	fc.set_cursor(0.0, 3000.0)
	fc.apply_motion(250.0, 3000.0)
	_check(is_equal_approx(fc.cursor_x, 0.5), "motion maps to cursor with sensitivity")
	fc.apply_motion(5000.0, 3000.0)
	_check(fc.cursor_x == 1.0, "cursor clamps at 1.0")
	j.free()
	fc.free()

# --- Flick ---
func test_flick_logic() -> void:
	_check(JudgeLogic.flick_crossed(0.4, 0.6, 0.5, "right"), "cross right")
	_check(not JudgeLogic.flick_crossed(0.6, 0.4, 0.5, "right"), "wrong way for right")
	_check(JudgeLogic.flick_crossed(0.6, 0.4, 0.5, "left"), "cross left")
	_check(not JudgeLogic.flick_crossed(0.4, 0.45, 0.5, "right"), "did not reach note")
	_check(JudgeLogic.flick_crossed(0.9, 1.0, 1.0, "right"), "reaching clamped edge counts")
	_check(JudgeLogic.flick_speed_ok(2.0, "right", 1.5), "fast enough right")
	_check(not JudgeLogic.flick_speed_ok(1.0, "right", 1.5), "too slow")
	_check(not JudgeLogic.flick_speed_ok(-2.0, "right", 1.5), "wrong sign speed")
	_check(JudgeLogic.flick_speed_ok(-2.0, "left", 1.5), "fast enough left")
	_check(JudgeLogic.flick_grade(35.0) == JudgeLogic.Grade.PERFECT, "flick perfect")
	_check(JudgeLogic.flick_grade(-130.0) == JudgeLogic.Grade.GREAT, "flick great at window edge")
	_check(JudgeLogic.flick_grade(131.0) == JudgeLogic.Grade.MISS, "flick miss outside window")

func _make_flick(t: float, x: float, dir: String) -> NoteData:
	var n := NoteData.new()
	n.type = NoteData.Type.FLICK
	n.time = t
	n.end_time = t
	n.x = x
	n.dir = dir
	return n

func _flick_rig(notes: Array, log: Array) -> Array:
	var chart := ChartData.new()
	for n in notes:
		chart.notes.append(n)
	var fc := FieldController.new()
	fc.sensitivity = 1.0
	fc.setup(chart)
	var j := Judge.new()
	j.field = fc
	j.setup(chart)
	j.judged.connect(func(_n: NoteData, g: int, _d: float, _t: bool) -> void: log.append(g))
	return [j, fc]

func test_flick_flow() -> void:
	var P := JudgeLogic.Grade.PERFECT
	var M := JudgeLogic.Grade.MISS

	# 빠르게 오른쪽으로 가로지름 -> PERFECT
	var log: Array = []
	var rig: Array = _flick_rig([_make_flick(3000.0, 0.5, "right")], log)
	var j: Judge = rig[0]
	var fc: FieldController = rig[1]
	_check(j.total_judgements == 1, "flick counts as one judgement")
	fc.set_cursor(0.3, 2950.0)
	j.move_cursor(300.0, 2970.0)          # 0.3 -> 0.6, 속도 15/s
	_check(log.size() == 1 and log[0] == P, "fast right flick perfect")
	j.free()
	fc.free()

	# 느리게 지나감 -> 무시되고 윈도우 뒤에 MISS
	log = []
	rig = _flick_rig([_make_flick(3000.0, 0.5, "right")], log)
	j = rig[0]
	fc = rig[1]
	fc.set_cursor(0.45, 2990.0)
	for i in range(1, 11):
		j.move_cursor(5.0, 2990.0 + i * 10.0)    # 0.005씩 -> 속도 0.5/s
	_check(log.size() == 0, "slow drift ignored")
	j.advance(3131.0)
	_check(log.size() == 1 and log[0] == M, "slow drift -> miss after window")
	j.free()
	fc.free()

	# 반대 방향 -> 무시
	log = []
	rig = _flick_rig([_make_flick(3000.0, 0.5, "right")], log)
	j = rig[0]
	fc = rig[1]
	fc.set_cursor(0.7, 2950.0)
	j.move_cursor(-300.0, 2970.0)
	_check(log.size() == 0, "wrong direction ignored")
	j.free()
	fc.free()

	# 왼쪽 플릭 성공
	log = []
	rig = _flick_rig([_make_flick(3000.0, 0.5, "left")], log)
	j = rig[0]
	fc = rig[1]
	fc.set_cursor(0.7, 2950.0)
	j.move_cursor(-300.0, 2970.0)
	_check(log.size() == 1 and log[0] == P, "left flick perfect")
	j.free()
	fc.free()

	# 윈도우 밖(너무 이름) -> 무시, 이후 MISS 한 번만
	log = []
	rig = _flick_rig([_make_flick(3000.0, 0.5, "right")], log)
	j = rig[0]
	fc = rig[1]
	fc.set_cursor(0.3, 2800.0)
	j.move_cursor(300.0, 2820.0)
	_check(log.size() == 0, "too-early crossing ignored")
	j.advance(3101.0)
	j.advance(3200.0)
	_check(log.size() == 1 and log[0] == M, "single miss judgement")
	j.free()
	fc.free()

	# Flick 의 시각은 따로 받는다 (노래가 늦게 들리는 만큼 물린 시각)
	log = []
	rig = _flick_rig([_make_flick(3000.0, 0.5, "right")], log)
	j = rig[0]
	fc = rig[1]
	fc.set_cursor(0.3, 3030.0)
	j.move_cursor(300.0, 3050.0, 3030.0)
	_check(log == [P], "flick is graded on its own clock: %s" % [log])
	j.free()
	fc.free()

## 커서가 화면 끝에 있어도 그쪽으로 더 튕기면 Flick 이 된다 (마우스를 들어 옮기며 같은 쪽을 이어 치는 사람)
func test_flick_at_edge() -> void:
	var P: int = JudgeLogic.Grade.PERFECT
	for right: bool in [true, false]:
		var way: float = 1.0 if right else -1.0
		var edge: float = 1.0 if right else 0.0
		var dir: String = "right" if right else "left"
		var log: Array = []
		var rig: Array = _flick_rig([_make_flick(3000.0, 0.5 + way * 0.25, dir), _make_flick(4000.0, 0.5, dir)], log)
		var j: Judge = rig[0]
		var fc: FieldController = rig[1]
		fc.set_cursor(edge, 2000.0)
		for i in 5:
			j.move_cursor(way * 2.0, 2950.0 + i * 10.0)
		_check(log.is_empty(), "slow push at the edge is not a flick (%s)" % dir)
		for i in 3:
			j.move_cursor(way * 40.0, 3000.0 + i * 7.0)
		_check(log == [P] and fc.cursor_x == edge, "push past the edge counts (%s): %s" % [dir, log])
		for i in 3:
			j.move_cursor(way * 40.0, 4000.0 + i * 7.0)
		_check(log == [P], "cursor outside the flick width still does not count (%s)" % dir)
		# 끝을 밀다가 바로 돌아오면 민 거리는 속도에 남지 않는다
		j.move_cursor(-way * 30.0, 4020.0)
		_check(fc.velocity() * way < 0.0, "turning back forgets the push (%s): %f" % [dir, fc.velocity()])
		j.free()
		fc.free()

# --- ScoreManager ---
func test_score() -> void:
	var s := ScoreManager.new()
	s.setup(2)
	s.on_judged(null, JudgeLogic.Grade.PERFECT, 0.0, false)
	s.on_judged(null, JudgeLogic.Grade.GREAT, 0.0, false)
	_check(s.score == 850000, "score 850000, got %d" % s.score)
	_check(s.combo == 2 and s.max_combo == 2, "combo 2")
	s.on_judged(null, JudgeLogic.Grade.MISS, 0.0, false)
	_check(s.combo == 0 and s.max_combo == 2, "combo reset keeps max")
	s.free()

func test_score_rank() -> void:
	var s := ScoreManager.new()
	s.setup(3)
	s.on_judged(null, JudgeLogic.Grade.PERFECT, 0.0, false)
	s.on_judged(null, JudgeLogic.Grade.PERFECT, 0.0, false)
	s.on_judged(null, JudgeLogic.Grade.PERFECT, 0.0, false)
	_check(s.rank() == "AP" and s.is_full_combo(), "all perfect -> AP")
	s.setup(3)
	s.on_judged(null, JudgeLogic.Grade.GREAT, -20.0, false)
	s.on_judged(null, JudgeLogic.Grade.GREAT, 20.0, false)
	s.on_judged(null, JudgeLogic.Grade.GREAT, 10.0, true)
	_check(s.fast == 1 and s.slow == 1, "fast/slow counted for non-tick GREAT only")
	_check(s.rank() == "C" and s.is_full_combo(), "70%% score -> C full combo, got %s" % s.rank())
	s.on_judged(null, JudgeLogic.Grade.MISS, 0.0, false)
	_check(not s.is_full_combo(), "miss breaks full combo")
	s.free()

# --- 선곡 화면용 요약 ---
func test_flick_width_and_air_alert() -> void:
	# 폭 0 = 한 줄을 가로질러야 한다. 폭이 있으면 그 안에서 움직이기만 해도 된다
	_check(not JudgeLogic.flick_crossed(0.20, 0.30, 0.5, "right"), "flick width 0: moving left of the line does not count")
	_check(JudgeLogic.flick_crossed(0.20, 0.30, 0.5, "right", 0.6), "flick width: movement inside the span counts")
	_check(not JudgeLogic.flick_crossed(0.05, 0.10, 0.5, "right", 0.6), "flick width: movement outside the span does not count")
	_check(not JudgeLogic.flick_crossed(0.30, 0.20, 0.5, "right", 0.6), "flick width: wrong direction does not count")
	var n: NoteData = ChartLoader._parse_note({"type": "flick", "time": 0, "x": 0.5, "dir": "left"})
	_check(is_equal_approx(n.width, GameConst.FLICK_DEFAULT_WIDTH), "flick without width uses the default")
	n = ChartLoader._parse_note({"type": "flick", "time": 0, "x": 0.5, "dir": "left", "width": 0.3})
	_check(is_equal_approx(n.width, 0.3), "flick width is read")
	n = ChartLoader._parse_note({"type": "flick", "time": 0, "x": 0.5, "dir": "left", "width": 0.0})
	_check(is_equal_approx(n.width, GameConst.FLICK_MIN_WIDTH), "flick width is clamped")
	# 스카이 알림: 모든 Flick 을 커서에서 본 쪽(LEFT/RIGHT)으로 알린다. Field 는 알리지 않는다
	var mk_flick := func(time: float, dir: String, x: float = 0.5, width: float = 0.2) -> NoteData:
		var an := NoteData.new()
		an.type = NoteData.Type.FLICK
		an.time = time
		an.end_time = time
		an.dir = dir
		an.x = x
		an.width = width
		return an
	var mk_field := func(t0: float, t1: float, center: float) -> NoteData:
		var an := NoteData.new()
		an.type = NoteData.Type.FIELD
		an.keys = [{"time": t0, "center": center, "width": 0.3}, {"time": t1, "center": 0.5, "width": 0.3}]
		an.time = t0
		an.end_time = t1
		return an
	var half: float = AirAlert.LEAD_MS * 0.5
	var notes: Array = [NoteData.make_tap(1000.0, 0), mk_flick.call(5000.0, "right", 0.2), mk_flick.call(8000.0, "left", 0.8),
		mk_field.call(10000.0, 12000.0, 0.7), mk_flick.call(14500.0, "right", 0.5)]
	var alert := AirAlert.new()
	alert.setup(notes)
	_check(alert.entry_times() == [5000.0, 8000.0, 14500.0], "air alert: every flick, no fields")
	_check(alert.sample(3000.0, 0.5) == Vector4.ZERO and alert.sample(8001.0, 0.5) == Vector4.ZERO, "air alert is off outside the lead-in")
	_check(alert.sample(10000.0 - half, 0.5) == Vector4.ZERO, "fields do not raise the alert")
	var mid: Vector4 = alert.sample(5000.0 - half, 0.5)
	_check(mid.y == 1.0 and mid.w == 0.0, "flick left of the cursor -> LEFT, whatever its direction")
	_check(alert.sample(5000.0 - half * 1.8, 0.5).x > mid.x and mid.x > alert.sample(5000.0 - half * 0.2, 0.5).x, "air alert flashes once, then settles")
	mid = alert.sample(5000.0 - half, 0.18)
	_check(mid.y == 0.0 and mid.w == 1.0, "cursor on the note -> the direction to flick")
	mid = alert.sample(5000.0 - half * 0.4, 0.6)
	_check(mid.y == 0.0 and mid.w > 0.0, "flicking past the note does not turn the alert around")
	mid = alert.sample(8000.0 - half, 0.5)
	_check(mid.y == 0.0 and mid.w == 1.0, "flick right of the cursor -> RIGHT, whatever its direction")
	(notes[2] as NoteData).judged = true
	_check(alert.sample(8000.0 - half, 0.5) == Vector4.ZERO, "a judged flick is not announced any more")
	# 붙어 있는 Flick: 앞 것이 지나야 다음 것이 뜬다. 어느 순간에도 한쪽만
	alert.setup([mk_flick.call(5000.0, "left", 0.2), mk_flick.call(5400.0, "right", 0.8), mk_flick.call(5400.0, "right", 0.9), mk_flick.call(5550.0, "left", 0.3)])
	mid = alert.sample(4900.0, 0.5)
	_check(mid.y > 0.0 and mid.w == 0.0, "the next flick waits for the one before it")
	mid = alert.sample(5200.0, 0.5)
	_check(mid.y == 0.0 and mid.w == 1.0, "the next flick is announced right after")
	var both: bool = false
	for t in range(3400, 5600, 5):
		mid = alert.sample(t, 0.5)
		both = both or (mid.y > 0.0 and mid.w > 0.0)
	_check(not both, "LEFT and RIGHT are never up together")
	# Field 를 따라가는 중: 커서(0.1)가 아니라 Field 가 끝나는 자리(0.5)에서 본다
	alert.setup([mk_field.call(4000.0, 4800.0, 0.1), mk_flick.call(5000.0, "left", 0.5)])
	mid = alert.sample(4200.0, 0.1)
	_check(mid.y == 1.0 and mid.w == 0.0, "during a field the alert looks from where the field leads")
	# 스카이 도착 지점 마커: Field 의 첫 키프레임 center 에만, 노트 시각 전 LEAD_MS 동안만
	var marker := AirMarker.new()
	marker.setup([NoteData.make_tap(1000.0, 0), mk_flick.call(5000.0, "left", 0.2), mk_field.call(5300.0, 6000.0, 0.7)])
	_check(marker.sample(3000.0).is_empty() and marker.sample(5301.0).is_empty(), "air marker is off outside the lead-in")
	var ms: Array[Vector3] = marker.sample(4800.0)
	_check(ms.size() == 1 and is_equal_approx(ms[0].x, 0.7), "air marker: only the field, at its first center")

func test_chart_summary() -> void:
	var tm := TimingMap.new([{"time": 0, "bpm": 120}, {"time": 1000, "bpm": 60}])
	_check(is_equal_approx(tm.beat_at(500.0), 1.0), "beat_at first segment")
	_check(is_equal_approx(tm.beat_at(2000.0), 3.0), "beat_at across bpm change")
	_check(is_equal_approx(tm.beat_at(-500.0), -1.0), "beat_at extrapolates before start")
	var chart: ChartData = ChartLoader.load_chart("res://charts/sample/nm.json")
	var judge := Judge.new()
	judge.setup(chart)
	_check(chart.total_judgements() == judge.total_judgements, "chart total matches judge total")
	judge.free()
	_check(chart.difficulty == "NM", "difficulty name comes from the file slot")
	# 다른 곡이 들어 있어도 샘플로 검사한다
	var list: Array = ChartLoader.list_songs().filter(func(e: Dictionary) -> bool: return str(e["dir"]).trim_suffix("/").ends_with("/sample"))
	_check(not list.is_empty() and (list[0]["diffs"] as Array).size() == 3, "list_songs has 3 difficulty slots")
	var nm: Dictionary = list[0]["diffs"][1]
	_check(int(nm["total"]) == chart.total_judgements(), "list_songs total")
	var d: PackedFloat32Array = nm["density"]
	_check(d.size() == 64 and Array(d).max() == 1.0, "density normalized")
	_check(ChartLoader.nearest_diff([{}, {"a": 1}, {"a": 1}], 0) == 1, "nearest_diff skips empty slot")
	_check(ChartLoader.nearest_diff([{"a": 1}, {}, {"a": 1}], 1) == 0, "nearest_diff tie -> easier")
	_check(ChartLoader.nearest_diff([{}, {}, {}], 1) == -1, "nearest_diff none -> -1")
	_check(ChartLoader.diff_of_path("res://charts/x/hd.json") == 2, "diff_of_path")
	# 고르면 어색해지는 채보는 목록에서 빈 칸이 된다: 노트 0개, 읽을 수 없는 오디오
	_check(ChartLoader._is_playable(chart, "x") and ChartLoader.load_audio(chart) != null, "sample chart is playable")
	var blank := ChartData.new()
	blank.base_dir = chart.base_dir
	blank.audio = chart.audio
	_check(not ChartLoader._is_playable(blank, "x"), "chart without notes is not playable")
	blank.notes = chart.notes
	blank.audio = "nope.wav"
	_check(not ChartLoader._is_playable(blank, "nope (의도된 경고)") and ChartLoader.load_audio(blank) == null, "chart without audio is not playable")
	# 튜토리얼: 선곡 목록에는 없고, 채보와 안내 문구는 읽힌다
	var listed: bool = false
	for s: Dictionary in ChartLoader.list_songs():
		listed = listed or String(s["dir"]).ends_with("/" + ChartLoader.TUTORIAL_DIR)
	_check(not listed, "tutorial is hidden from list_songs")
	var tut: ChartData = ChartLoader.load_chart(ChartLoader.TUTORIAL_CHART)
	_check(tut != null and tut.notes.size() > 40, "tutorial chart loads")
	var lessons: Array[Dictionary] = ChartLoader.load_lessons("res://charts/tutorial")
	_check(lessons.size() == 10 and tut.end_time_ms() == lessons[-1]["to"], "tutorial lessons load")
	_check(ChartLoader.load_lessons("res://charts/sample").is_empty(), "no lessons without guide.json")
	var ordered: bool = true
	var covered: int = 0
	for i in lessons.size():
		ordered = ordered and lessons[i]["from"] < lessons[i]["to"] and (i == 0 or lessons[i]["from"] > lessons[i - 1]["to"] - 1.0)
		for n in tut.notes:
			covered += 1 if n.time >= lessons[i]["notes"] and n.time <= lessons[i]["to"] else 0
	_check(ordered and covered == tut.notes.size(), "every tutorial note belongs to one lesson")
	# 튜토리얼 강조: 지금 조작할 것 하나만
	var line: Array[NoteData] = [NoteData.make_tap(4000.0, 0), NoteData.make_tap(5500.0, 1), NoteData.make_hold(17000.0, 18000.0, 1), NoteData.make_hold(19500.0, 20500.0, 2)]
	var road := NoteData.new()
	road.type = NoteData.Type.FIELD
	road.time = 24500.0
	road.end_time = 27500.0
	road.keys = [{"time": 24500.0, "center": 0.5, "width": 0.4}, {"time": 26000.0, "center": 0.3, "width": 0.4}, {"time": 27500.0, "center": 0.7, "width": 0.4}]
	line.append(road)
	var cue: Vector4 = TutorialCue.keys(line, 3900.0)
	_check(cue.x > 0.8 and cue.y == 0.0 and cue.z == 0.0 and cue.w == 0.0, "cue lights only the next key")
	_check(TutorialCue.keys(line, 1000.0) == Vector4.ZERO, "no key cue when nothing is near")
	line[0].judged = true
	line[1].judged = true
	cue = TutorialCue.keys(line, 17900.0)
	_check(cue.y == 1.0 and cue.z == 0.0, "hold stays lit until its end")
	_check(TutorialCue.keys(line, 18000.0).y == 0.0, "hold cue ends with the hold")
	_check(TutorialCue.keys(line, 25000.0) == Vector4.ZERO, "no key cue during the mouse part")
	_check(TutorialCue.air(line, 5000.0, 0.5, Vector4.ZERO) == Vector2.ZERO, "no cursor cue during the key part")
	_check(TutorialCue.air(line, 25500.0, 0.9, Vector4.ZERO).y == -1.0 and TutorialCue.air(line, 27200.0, 0.2, Vector4.ZERO).y == 1.0, "field cue points to the area")
	_check(TutorialCue.air(line, 25700.0, 0.3, Vector4.ZERO).y == 0.0, "field cue has no arrow when already there")
	_check(TutorialCue.air(line, 32000.0, 0.5, Vector4(0.0, 0.0, 0.2, 1.0)) == Vector2(1.0, 1.0), "flick cue follows the sky alert")
	_test_tutorial_guide(tut, lessons)
	# 오디오 4초 중 채보 2초 구간만 쓰고, 그 구간 최댓값을 1로 맞춘다
	var w: PackedFloat32Array = ChartLoader.resample_peaks(PackedFloat32Array([0.5, 0.25, 1.0, 1.0]), 4000.0, 2000.0, 2)
	_check(w.size() == 2 and is_equal_approx(w[0], 1.0) and is_equal_approx(w[1], 0.5), "waveform crops to chart length")
	# 오디오가 채보보다 짧으면 뒤쪽은 0
	w = ChartLoader.resample_peaks(PackedFloat32Array([1.0, 1.0]), 1000.0, 2000.0, 2)
	_check(is_equal_approx(w[0], 1.0) and w[1] == 0.0, "waveform pads past audio end")
	_check(ChartLoader.load_waveform("res://charts/no_such_song", 1000.0).is_empty(), "missing waveform -> empty")
	w = ChartLoader.envelope(PackedFloat32Array([1.0, 0.0, 0.8]), 0.5)
	_check(is_equal_approx(w[1], 0.5) and is_equal_approx(w[2], 0.8), "envelope decays after peak, keeps higher value")

## 튜토리얼 수업을 가상으로 끝까지 진행한다. miss_from 이상인 단계의 노트는 놓친 것으로 친다
func _run_guide(chart: ChartData, lessons: Array[Dictionary], miss_from: int, delta_ms: float) -> Dictionary:
	var g := TutorialGuide.new()
	g.setup(chart, lessons)
	var log: Array[Dictionary] = []
	g.notes_ready.connect(func(notes: Array[NoteData]) -> void:
		log.append({"lesson": g.index, "text": g.card_text, "first": notes[0].time, "aligned": fposmod(notes[0].time, 2000.0) < 0.01}))
	var now: float = 0.0
	var held: int = 0
	var cursor: float = 0.5
	var told: PackedStringArray = []
	var steps: int = 0
	while not g.is_done() and steps < 60000:
		steps += 1
		g.step(now, cursor, 0.01)
		if g._phase == TutorialGuide.Phase.TELL and (told.is_empty() or told[-1] != g.card_text):
			told.append(g.card_text)
		if g.index == 0 and steps % 50 == 0:
			g.on_key((steps / 50) % 4, now)
		if g.index == 1:
			cursor = clampf(cursor + g.move_cue.y * 0.02, 0.0, 1.0)
		if g.is_holding:
			held += 1
		for n in g.live:
			if n.judged or now < n.time + (0.0 if g.is_holding else delta_ms):
				continue
			n.judged = true
			var hit: bool = g.is_holding or g.index < miss_from
			n.head_hit = hit
			cursor = 0.5
			g.on_judged(n, JudgeLogic.Grade.PERFECT if hit else JudgeLogic.Grade.MISS, delta_ms, n.type == NoteData.Type.FIELD)
		if not g.is_holding:
			now += 10.0
	return {"guide": g, "log": log, "held": held, "ms": now, "told": told}

func _test_tutorial_guide(chart: ChartData, lessons: Array[Dictionary]) -> void:
	var good: Dictionary = _run_guide(chart, lessons, 99, 0.0)
	var log: Array = good["log"]
	_check(good["guide"].is_done() and log.size() == 8, "guide: a clean run plays every lesson once")
	_check(log.all(func(e: Dictionary) -> bool: return e["aligned"]), "guide: lessons start on a bar")
	_check(good["held"] > 0 and good["ms"] < 180000.0, "guide: waits at the first notes, under 3 minutes")
	_check(good["guide"].position_ms() == good["guide"].length_ms(), "guide: progress reaches the end")
	var bad: Dictionary = _run_guide(chart, lessons, 3, 0.0)
	_check(bad["guide"].is_done(), "guide: a player who misses everything still gets through")
	var beat: Array = (bad["log"] as Array).filter(func(e: Dictionary) -> bool: return e["lesson"] == 3)
	_check(beat.size() == 1 + TutorialGuide.REPEATS and beat[1]["text"] != beat[0]["text"], "guide: repeats with a reason, then moves on")
	_check((bad["log"] as Array).filter(func(e: Dictionary) -> bool: return e["lesson"] == 9).size() == 1, "guide: the last lesson is never repeated")
	var late: Dictionary = _run_guide(chart, lessons, 99, 40.0)
	_check("|".join(late["told"]).contains("늦어요"), "guide: tells a late player")
	var early: Dictionary = _run_guide(chart, lessons, 99, -40.0)
	_check("|".join(early["told"]).contains("빨라요"), "guide: tells an early player")
	# 곡 도중에 더한 노트도 처음부터 있던 것처럼 판정한다
	var empty := ChartData.new()
	var j := Judge.new()
	j.setup(empty)
	var hits: Array = []
	j.judged.connect(func(n: NoteData, grade: int, _d: float, _t: bool) -> void: hits.append([n.time, grade]))
	j.advance(1000.0)
	var more: Array[NoteData] = [NoteData.make_tap(2000.0, 1), NoteData.make_hold(3000.0, 3500.0, 2)]
	j.add_notes(more, empty.timing)
	j.press(1, 2000.0)
	j.press(2, 3000.0)
	j.advance(4000.0)
	_check(hits.size() == j.total_judgements and hits.all(func(h: Array) -> bool: return h[1] == JudgeLogic.Grade.PERFECT), "notes added mid-song are judged")
	j.free()
