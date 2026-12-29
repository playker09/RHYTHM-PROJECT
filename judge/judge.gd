class_name Judge
extends Node
## 입력 이벤트 -> JudgeLogic -> 시그널.
## 키 입력은 _input 이벤트 시점의 곡 시간으로 판정한다 (프레임 폴링 아님).
## 시계가 둘이다: 박자에 맞춰 치는 것(탭/긴 노트/Flick)은 소리가 늦게 들리는 만큼 물린 시간(lane_time_fn), 따라가는 Field 는 곡 시간(time_fn).

## delta_ms: 입력 - 노트 시각 (tick은 0)
signal judged(note: NoteData, grade: int, delta_ms: float, is_tick: bool)
signal lane_changed(lane: int, pressed: bool)

const KEY_WAIT_MAX_MS := 17.0         # 화면이 끊겼을 때 키가 기다린 시간을 너무 많이 빼지 않게 (30fps 의 프레임 절반)

class TickEvent:
	var time: float
	var lane: int
	var note: NoteData
	func _init(t: float, l: int, n: NoteData) -> void:
		time = t
		lane = l
		note = n

var time_fn: Callable                 # 곡 시간(ms)을 돌려주는 함수: Field
var lane_time_fn: Callable            # 탭/긴 노트/Flick 을 판정하는 곡 시간(ms)을 돌려주는 함수
var field: FieldController            # 없으면 Field/마우스 입력은 무시
var use_slider: bool = false          # 컨트롤러 모드: 슬라이더(조이스틱 축 0)의 위치가 곧 커서 위치
var total_judgements: int = 0         # 점수 정규화용 (head + tick 총합)

var _queues: Array = []               # lane별 미판정 Tap/Hold head 큐
var _ptrs: Array[int] = []
var _pressed: Array[bool] = []
var _released_at: Array[float] = []   # lane별 마지막으로 키를 뗀 곡 시간 (Hold 떼기 유예용)
var _ticks: Array[TickEvent] = []     # Hold
var _tick_ptr: int = 0
var _air_ticks: Array[TickEvent] = []  # Field
var _air_tick_ptr: int = 0
var _polled_us: int = 0               # 지난 프레임에 시간을 본 순간
var _flicks: Array[NoteData] = []     # time 오름차순
var _flick_ptr: int = 0

func setup(chart: ChartData) -> void:
	_queues.clear()
	_ptrs.clear()
	_pressed.clear()
	_released_at.clear()
	_ticks.clear()
	_air_ticks.clear()
	_flicks.clear()
	_flick_ptr = 0
	_tick_ptr = 0
	_air_tick_ptr = 0
	total_judgements = 0
	for i in GameConst.LANE_COUNT:
		_queues.append([])
		_ptrs.append(0)
		_pressed.append(false)
		_released_at.append(-INF)
	add_notes(chart.notes, chart.timing)

## 노트를 더한다 (튜토리얼은 단계마다 곡 도중에 더한다). 이미 있는 노트보다 뒤여야 한다. notes = time 오름차순
func add_notes(notes: Array[NoteData], timing: TimingMap) -> void:
	for n in notes:
		if n.type == NoteData.Type.FLICK:
			_flicks.append(n)
			total_judgements += 1
			continue
		if n.type == NoteData.Type.FIELD:
			for t in timing.tick_times(n.time, n.end_time, GameConst.TICK_BEAT_FRACTION):
				_air_ticks.append(TickEvent.new(t, -1, n))
				total_judgements += 1
			continue
		if n.type != NoteData.Type.TAP and n.type != NoteData.Type.HOLD:
			continue
		var q: Array = _queues[n.lane]
		q.append(n)
		total_judgements += 1
		if n.type == NoteData.Type.HOLD:
			for t in timing.tick_times(n.time, n.end_time, GameConst.TICK_BEAT_FRACTION):
				_ticks.append(TickEvent.new(t, n.lane, n))
				total_judgements += 1
	for list: Array[TickEvent] in [_ticks, _air_ticks]:
		list.sort_custom(func(a: TickEvent, b: TickEvent) -> bool: return a.time < b.time)

func is_pressed(lane: int) -> bool:
	return _pressed[lane]

func _process(_delta: float) -> void:
	advance(time_fn.call(), lane_time_fn.call())
	_polled_us = Time.get_ticks_usec()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# screen_relative: 창 크기/스트레치와 무관한 실제 픽셀 이동량
		move_cursor((event as InputEventMouseMotion).screen_relative.x, time_fn.call(), lane_time_fn.call())
		return
	if event is InputEventJoypadMotion:
		var j := event as InputEventJoypadMotion
		if use_slider and j.axis == JOY_AXIS_LEFT_X:
			place_cursor(FieldController.slider_to_x(j.axis_value), time_fn.call(), lane_time_fn.call())
		return
	for i in GameConst.LANE_COUNT:
		var action: String = "lane_%d" % i
		if event.is_action_pressed(action):
			press(i, _key_time_ms())
		elif event.is_action_released(action):
			release(i, _key_time_ms())

## 키를 실제로 누른(뗀) 시각. 키 신호는 프레임마다 모아서 들어오므로, 지난 프레임과 지금의 가운데로 본다.
func _key_time_ms() -> float:
	return lane_time_fn.call() - key_wait_ms(_polled_us)

## 키 신호가 프레임을 기다린 시간의 어림값 (ms). frame_us = 지난 프레임의 시각. 싱크 맞추기도 같은 값을 쓴다.
static func key_wait_ms(frame_us: int) -> float:
	return minf(float(Time.get_ticks_usec() - frame_us) / 1000.0 * 0.5, KEY_WAIT_MAX_MS)

## 시간 경과 처리: 놓친 노트 MISS, 지나간 tick 판정. lane_ms = 탭/긴 노트/Flick 의 시각
func advance(now_ms: float, lane_ms: float = now_ms) -> void:
	if field != null:
		field.update(now_ms)
	_advance_air_ticks(now_ms)
	_expire_flicks(lane_ms)
	_advance_ticks(lane_ms)
	for i in GameConst.LANE_COUNT:
		_expire(i, lane_ms)

func press(lane: int, now_ms: float) -> void:
	_advance_ticks(now_ms)       # 누르기 직전까지의 tick은 '안 눌린 상태'로 판정
	_pressed[lane] = true
	lane_changed.emit(lane, true)
	_expire(lane, now_ms)
	var q: Array = _queues[lane]
	var p: int = _ptrs[lane]
	if p >= q.size():
		return
	var note: NoteData = q[p]
	var delta: float = now_ms - note.time
	var grade: int = JudgeLogic.grade_from_delta(delta)
	if grade == JudgeLogic.Grade.MISS:
		return                   # 너무 이른 입력은 무시
	note.judged = true
	note.head_hit = true
	_ptrs[lane] = p + 1
	judged.emit(note, grade, delta, false)
	_settle_waiting(note, JudgeLogic.Grade.PERFECT)

## 마우스 이동(픽셀) 처리: Field tick 정산 -> 커서 이동 -> Flick 통과 검사. lane_ms = Flick 의 시각
func move_cursor(dx_pixels: float, now_ms: float, lane_ms: float = now_ms) -> void:
	if field != null:
		place_cursor(field.motion_target(dx_pixels), now_ms, lane_ms)

## 커서를 x(0~1) 자리로 옮긴다. 지나온 길의 Flick 도 검사한다.
func place_cursor(x: float, now_ms: float, lane_ms: float = now_ms) -> void:
	if field == null:
		return
	_advance_air_ticks(now_ms)   # 커서가 움직이기 직전까지의 tick은 이전 위치로 판정
	var prev_x: float = field.cursor_x
	field.set_cursor(x, now_ms)
	_check_flicks(prev_x, field.reach_x, field.velocity(), lane_ms)

func _check_flicks(prev_x: float, new_x: float, velocity: float, now_ms: float) -> void:
	if prev_x == new_x:
		return
	for i in range(_flick_ptr, _flicks.size()):
		var n: NoteData = _flicks[i]
		if n.time - now_ms > GameConst.FLICK_WINDOW_MS:
			break                # 정렬되어 있으므로 이후 노트는 아직 멀다
		if n.judged:
			continue
		if not JudgeLogic.flick_crossed(prev_x, new_x, n.x, n.dir, n.width):
			continue
		if not JudgeLogic.flick_speed_ok(velocity, n.dir, GameConst.FLICK_MIN_SPEED):
			continue
		var delta: float = now_ms - n.time
		var grade: int = JudgeLogic.flick_grade(delta)
		if grade == JudgeLogic.Grade.MISS:
			continue             # 윈도우 밖 (너무 이른 통과)
		n.judged = true
		n.head_hit = true
		judged.emit(n, grade, delta, false)

func _expire_flicks(now_ms: float) -> void:
	while _flick_ptr < _flicks.size():
		var n: NoteData = _flicks[_flick_ptr]
		if n.judged:
			_flick_ptr += 1
		elif JudgeLogic.flick_missed(now_ms, n.time):
			n.judged = true
			_flick_ptr += 1
			judged.emit(n, JudgeLogic.Grade.MISS, 0.0, false)
		else:
			break

func release(lane: int, now_ms: float) -> void:
	_advance_ticks(now_ms)       # 놓기 직전까지의 tick은 '눌린 상태'로 판정
	_pressed[lane] = false
	_released_at[lane] = now_ms
	lane_changed.emit(lane, false)

func _expire(lane: int, now_ms: float) -> void:
	var q: Array = _queues[lane]
	var p: int = _ptrs[lane]
	while p < q.size():
		var note: NoteData = q[p]
		if not JudgeLogic.is_missed(now_ms, note.time):
			break
		note.judged = true
		p += 1
		judged.emit(note, JudgeLogic.Grade.MISS, 0.0, false)
		_settle_waiting(note, JudgeLogic.Grade.MISS)
	_ptrs[lane] = p

## Hold tick
func _advance_ticks(now_ms: float) -> void:
	while _tick_ptr < _ticks.size() and _ticks[_tick_ptr].time <= now_ms:
		var e: TickEvent = _ticks[_tick_ptr]
		_tick_ptr += 1
		# 뗀 직후 유예 시간 안의 tick 은 눌린 것으로 친다 (tick 시각 기준이라 늦게 정산해도 결과가 같다)
		var held: bool = _pressed[e.lane] or e.time - _released_at[e.lane] <= GameConst.HOLD_RELEASE_GRACE_MS
		# 머리를 아직 누를 수 있으면 머리 판정을 기다린다 (빠른 곡은 GREAT 안에 눌러도 첫 tick 이 먼저 지나간다)
		if not held and not e.note.judged:
			e.note.waiting_ticks += 1
			continue
		judged.emit(e.note, JudgeLogic.Grade.PERFECT if held else JudgeLogic.Grade.MISS, 0.0, true)

## 머리를 기다리던 tick 정산: 머리를 맞히면 눌린 것으로, 놓치면 MISS 로 친다
func _settle_waiting(note: NoteData, grade: int) -> void:
	while note.waiting_ticks > 0:
		note.waiting_ticks -= 1
		judged.emit(note, grade, 0.0, true)

## Field tick
func _advance_air_ticks(now_ms: float) -> void:
	while _air_tick_ptr < _air_ticks.size() and _air_ticks[_air_tick_ptr].time <= now_ms:
		var e: TickEvent = _air_ticks[_air_tick_ptr]
		_air_tick_ptr += 1
		var grade: int = field.evaluate_tick(e.note, e.time) if field != null else JudgeLogic.Grade.MISS
		if grade != JudgeLogic.GRADE_SKIP:      # 이탈 유예 중: 판정 없음 (콤보/점수 모두 변화 없음)
			judged.emit(e.note, grade, 0.0, true)
