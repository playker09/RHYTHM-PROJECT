extends Node3D
## 플레이 씬 조립. 각 모듈을 만들어 연결만 한다.

const END_PADDING_MS := 1800.0
const MIN_LEAD_MS := 1000.0           # 오디오가 나오기 전 적어도 이만큼 기다린다
const TUTORIAL_END_MS := 3200.0       # 튜토리얼은 마지막 안내 문구를 읽을 시간을 더 준다
const BANNER_DELAY_MS := 350.0        # 마지막 노트 뒤 FULL COMBO 문구가 뜨기까지
const RESTART_HOLD_MS := 400           # 플레이 중에는 R 을 이만큼 누르고 있어야 다시 시작한다 (D, F 바로 위라 스치기 쉽다)
const JUDGE_TEXT_Z := 5.0             # 판정 글자를 판정선에서 안쪽으로 얼마나 띄울지 (m)

var _timing: TimingMap
var _chart_end_ms: float = 0.0
var _end_ms: float = 0.0
var _finished: bool = false
var _restart_at: int = 0              # 이때(ms)까지 R 을 누르고 있으면 다시 시작한다. 0 = 누르고 있지 않음
var _away: bool = false                # 화면이 넘어오는 동안 다른 창이 앞으로 나왔다
var _go_ms: float = 0.0               # GO 가 뜨는 곡 시각
var _main: Vector2                    # 가장 긴 BPM 구간 (시작 ms, BPM): 배경 기둥의 간격과 자리
var _banner_done: bool = false
var _lane_keys: Array[int] = []         # 지금 화면에 적용된 레인 키 (일시정지 중에 바뀌었는지 본다)
var _best_before: Dictionary = {}
var _chart_path: String = ""
var _title: String = ""
var _tutorial: bool = false           # 튜토리얼: 기록/결과 화면 없이 끝나면 메인 메뉴로
var _guides: Array[Dictionary] = []   # 곡 폴더 guide.json 의 화면 안내 문구
var _notes: Array[NoteData] = []

var stage: Stage
var conductor: Conductor
var judge: Judge
var field: FieldController
var field_renderer: FieldRenderer
var spawner: NoteSpawner
var score: ScoreManager
var hud: Hud
var pause_menu: PauseMenu
var highway: Highway
var hit_fx: HitFx
var effects: EffectTrack
var glitch: GlitchView
var air_alert: AirAlert
var air_marker: AirMarker
var spectrum: SongSpectrum
var _spectrum_amount: float = 1.0     # 결과 화면으로 갈 때 0 으로 줄인다

func _ready() -> void:
	App.bgm_stop()
	_chart_path = App.current_chart()
	_tutorial = App.tutorial
	var chart: ChartData = ChartLoader.load_chart(_chart_path)
	var stream: AudioStream = ChartLoader.load_audio(chart) if chart != null else null
	if stream == null:
		push_error("곡을 열지 못해 돌아갑니다: " + _chart_path)
		_go_back()
		return

	stage = Stage.new()
	stage.set_calm(1.0)
	stage.set_eclipse_lift(Stage.PLAY_LIFT)
	add_child(stage)

	highway = Highway.new()
	add_child(highway)

	conductor = Conductor.new()
	conductor.chart_offset_ms = chart.offset_ms
	add_child(conductor)
	spectrum = SongSpectrum.new()         # 일식 빛살의 길이
	add_child(spectrum)
	conductor.set_bus(SongSpectrum.BUS)

	score = ScoreManager.new()
	add_child(score)

	judge = Judge.new()
	judge.time_fn = conductor.get_song_time_ms
	judge.lane_time_fn = conductor.get_lane_time_ms
	judge.setup(chart)
	add_child(judge)
	judge.judged.connect(score.on_judged)
	judge.judged.connect(_on_judged_sound)
	judge.lane_changed.connect(highway.set_lane_pressed)
	score.setup(judge.total_judgements)

	field = FieldController.new()
	field.sensitivity = Settings.sensitivity
	field.grace_ms = Settings.field_grace_ms
	field.setup(chart)
	add_child(field)
	judge.field = field
	judge.use_slider = Settings.controller
	_follow_slider()

	field_renderer = FieldRenderer.new()
	field_renderer.time_fn = conductor.get_draw_time_ms
	add_child(field_renderer)
	field_renderer.setup(chart, highway, field)

	spawner = NoteSpawner.new()
	spawner.time_fn = conductor.get_draw_time_ms
	add_child(spawner)
	spawner.setup(chart, highway, judge)

	hit_fx = HitFx.new()
	add_child(hit_fx)
	hit_fx.setup(judge, field)

	air_alert = AirAlert.new()
	air_alert.setup(chart.notes)
	air_marker = AirMarker.new()
	air_marker.setup(chart.notes)

	effects = EffectTrack.new()
	effects.setup(chart.effects)

	hud = Hud.new()
	add_child(hud)
	hud.bind(score, judge)
	hud.set_song({
		"title": chart.title, "artist": chart.artist, "level": chart.level,
		"diff": -1 if _tutorial else ChartLoader.diff_of_path(_chart_path),
		"jacket": ChartLoader.find_jacket(chart.base_dir),
	})
	hud.result_action.connect(_on_result_action)
	_timing = chart.timing
	_title = chart.title

	glitch = GlitchView.new()
	add_child(glitch)      # HUD 위, 일시정지 메뉴 아래

	pause_menu = PauseMenu.new()
	if _tutorial:
		pause_menu.quit_name = "메인 메뉴로"
	add_child(pause_menu)
	pause_menu.resume_requested.connect(_resume)
	pause_menu.retry_requested.connect(_restart)
	pause_menu.quit_requested.connect(_leave)
	pause_menu.settings_changed.connect(_apply_settings)

	_best_before = App.get_record(_chart_path)
	_guides = ChartLoader.load_guides(chart.base_dir)
	_notes = chart.notes
	_chart_end_ms = chart.end_time_ms()
	_main = _timing.main_segment(_chart_end_ms)
	_end_ms = _chart_end_ms + (TUTORIAL_END_MS if _tutorial else END_PADDING_MS)
	_lane_keys = Settings.play_keys().duplicate()
	App.set_playing(true)
	# 카운트다운 3초가 GO 시각에 끝나게 시작한다. 채보 offset 이 달라도 카운트는 늘 3 부터 센다
	_go_ms = chart.go_time_ms()
	hud.warm_up()
	hit_fx.warm_up()
	field_renderer.warm_up()
	glitch.warm_up()
	conductor.play(stream, 0.0, maxf(GameConst.LEAD_IN_MS - _go_ms + chart.offset_ms + Settings.offset_ms, MIN_LEAD_MS))

func _process(_delta: float) -> void:
	if conductor == null:
		return
	var cam: Camera3D = stage.camera
	# 콤보 = 소실점(일식 원반) 가운데, 판정 글자 = 판정선 조금 안쪽 (화면 좌표로 투영)
	hud.set_combo_anchor(cam.unproject_position(cam.global_position + Vector3(0.0, Stage.PLAY_LIFT * 100.0, -100.0)))
	hud.set_disc(stage.eclipse_rect())
	hud.set_judge_anchor(cam.unproject_position(Vector3(0.0, 0.3, -JUDGE_TEXT_Z)))
	highway.set_cursor(field.cursor_x, field.is_outside)
	var now: float = conductor.get_draw_time_ms()      # 그리는 시계 (판정은 Judge 가 따로 한다)
	var speed: float = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed / 1000.0
	var pulse: float = highway.sync(now, _timing, speed)
	# 배경은 노트와 같은 속도로 고르게 흐른다 (BPM 이 바뀌어도 튀지 않게 시간으로만 움직인다)
	stage.sync((now - _main.x) * speed, 240000.0 / _main.y * speed, pulse)
	# 채보 연출: 곡 시간에서 바로 계산해 넘긴다 (판정과 무관). 회전은 하이웨이와 타격 이펙트만 돈다
	var fx: Dictionary = effects.sample(now)
	stage.set_fx(fx["flash_l"], fx["flash_r"])
	stage.set_glitch(0.0 if _finished else fx["glitch1"])
	glitch.set_state(0.0 if _finished else fx["glitch"], fx["glitch_t"], _timing.beat_in_segment(now), stage.eclipse_rect())
	highway.set_flash(fx["flash_l"], fx["flash_r"])
	var alert: Vector4 = air_alert.sample(now, field.cursor_x)    # 스카이 알림 (판정과 무관): 커서에서 본 다음 Flick 의 쪽
	highway.set_air_alert(maxf(alert.x * alert.y, alert.z * alert.w))
	hud.set_air_alert(alert)
	highway.set_air_markers(air_marker.sample(now))    # 스카이 롱노트 시작 지점 마커 (판정과 무관)
	highway.rotation.z = fx["spin"]
	hit_fx.rotation.z = fx["spin"]
	stage.set_spectrum(spectrum.levels, _spectrum_amount)
	if _finished:
		return
	if _away and not App.is_busy():
		_away = false
		_pause()
		return
	if _restart_at > 0:
		if not Input.is_physical_key_pressed(KEY_R):
			_restart_at = 0
		elif Time.get_ticks_msec() >= _restart_at:
			_restart_at = 0
			_restart()
	hud.set_countdown(now - _go_ms)
	if not _guides.is_empty():
		hud.set_guide(ChartLoader.guide_at(_guides, now, Settings.controller))
		highway.set_cue(TutorialCue.keys(_notes, now), TutorialCue.air(_notes, now, field.cursor_x, alert))
		hud.set_guide_keys(highway.key_cue)
	hud.set_progress(now, _chart_end_ms)
	if not _banner_done and now > _chart_end_ms + BANNER_DELAY_MS:
		_banner_done = true
		if _tutorial:
			hud.show_banner("TUTORIAL CLEAR", Ui.CYAN)
		elif score.rank() == "AP":
			hud.show_banner("ALL PERFECT", Ui.GOLD)
		elif score.is_full_combo():
			hud.show_banner("FULL COMBO", Ui.CYAN)
	if now > _end_ms and not App.is_busy():
		_finished = true
		App.set_playing(false)
		if _tutorial:
			_leave()
			return
		var is_new: bool = App.submit_record(_chart_path, score.score, score.rank(), score.max_combo, score.accuracy(), score.is_full_combo())
		_open_result(is_new)

## 결과 화면: 길이 물속으로 가라앉고 카메라가 일식으로 다가간다
func _open_result(is_new: bool) -> void:
	stage.set_view("result", ResultScreen.CAMERA_TIME)
	stage.set_calm(0.6)
	stage.hide_shards(0.9)
	hit_fx.visible = false
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(highway, "position:y", Stage.ABYSS_Y - 2.0, 0.9)
	tw.tween_callback(highway.hide)
	create_tween().tween_property(self, "_spectrum_amount", 0.0, 0.4)
	hud.show_result(score, is_new, _best_before, stage)

func _input(event: InputEvent) -> void:
	if _finished and not hud.is_result_ready():
		return    # 결과 화면은 키 안내가 뜬 뒤부터 키를 받는다
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_ESCAPE:
				if pause_menu != null and pause_menu.visible:
					pass    # 메뉴가 자체 처리
				elif _finished:
					_leave()
				else:
					_pause()
			KEY_R:
				if _finished:
					_restart()
				else:
					_restart_at = Time.get_ticks_msec() + RESTART_HOLD_MS
			KEY_1:
				_change_speed(-GameConst.HISPEED_STEP)
			KEY_2:
				_change_speed(GameConst.HISPEED_STEP)

## 타격음: 머리/플릭을 맞힌 순간에만 (tick 과 MISS 는 소리 없음)
func _on_judged_sound(note: NoteData, grade: int, _delta_ms: float, is_tick: bool) -> void:
	if is_tick or grade == JudgeLogic.Grade.MISS:
		return
	App.sfx("hit_flick" if note.type == NoteData.Type.FLICK else "hit_tap", Settings.hit_volume)

func _pause() -> void:
	if conductor == null or get_tree().paused or App.is_busy():
		return
	conductor.pause()
	_restart_at = 0
	get_tree().paused = true
	App.set_playing(false)
	hud.visible = false      # 점수/판정 글자와 얼어붙은 타격 빛이 메뉴 뒤에 비치지 않게
	hit_fx.visible = false
	glitch.visible = false
	stage.set_glitch(0.0)
	pause_menu.open_pause(_title, clampf(conductor.get_song_time_ms(), 0.0, _chart_end_ms), _chart_end_ms, stage.eclipse_rect)

## 다른 창이 앞으로 나오면 곡이 혼자 흘러가지 않게 멈춘다
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _finished:
		_away = App.is_busy()      # 화면이 넘어오는 중이면 다 넘어온 뒤에 멈춘다
		_pause()

func _resume() -> void:
	pause_menu.close()
	hud.visible = true
	hit_fx.visible = true
	conductor.resume()
	for i in GameConst.LANE_COUNT:      # 멈춘 동안 뗀 키는 뗀 신호가 오지 않아 눌린 채로 남는다
		if judge.is_pressed(i) and not Input.is_action_pressed("lane_%d" % i):
			judge.release(i, conductor.get_lane_time_ms())
	_follow_slider()
	get_tree().paused = false
	App.set_playing(true)

## 커서를 슬라이더의 지금 자리에 놓는다 (시작할 때, 멈춘 동안 움직였을 때). 놓기만 하고 Flick 으로 치지 않는다.
func _follow_slider() -> void:
	if Settings.controller and App.slider_x() >= 0.0:
		field.place(App.slider_x())

## 플레이를 떠난다: 곡 선택으로, 튜토리얼이면 메인 메뉴로
func _leave() -> void:
	_go(App.MENU_SCENE if _tutorial else App.SELECT_SCENE)

func _restart() -> void:
	_go(App.GAME_SCENE)

func _go(scene: String) -> void:
	if App.is_busy():
		return
	if conductor != null:
		conductor.fade_out(App.WIPE_SEC)
	App.goto(scene)

## 곡을 열지 못했다: 들어오는 전환이 끝나는 대로 나간다
func _go_back() -> void:
	while App.is_busy():
		await get_tree().process_frame
	_leave()

## 일시정지 중에 바뀐 설정을 적용한다
func _apply_settings() -> void:
	field.sensitivity = Settings.sensitivity
	judge.use_slider = Settings.controller
	hud.set_speed(Settings.hispeed)
	# 멈춰 있는 노트와 박자선을 새 배속의 간격으로 다시 놓는다 (곡 시간은 멈춘 그대로)
	highway.sync(conductor.get_draw_time_ms(), _timing, GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed / 1000.0)
	spawner._process(0.0)
	field_renderer._process(0.0)
	if Settings.play_keys() != _lane_keys:
		_lane_keys = Settings.play_keys().duplicate()
		highway.refresh_keys()
		hud.refresh_keys()
		for i in GameConst.LANE_COUNT:      # 예전 키를 누른 채 멈췄으면 뗀 신호가 오지 않는다
			if judge.is_pressed(i):
				judge.release(i, conductor.get_lane_time_ms())

func _on_result_action(action: String) -> void:
	match action:
		"retry":
			_restart()
		"quit":
			_leave()

func _change_speed(step: float) -> void:
	Settings.set_hispeed(Settings.hispeed + step)
	if hud != null:
		hud.set_speed(Settings.hispeed)
