class_name TutorialGuide
extends RefCounted
## 튜토리얼 수업 진행: 설명 -> 연습 -> 평가를 단계마다 되풀이한다 (guide.json 의 lessons).
## - 처음 몇 개의 노트(wait)는 판정선에서 멈추고 맞게 조작할 때까지 기다린다 (is_holding).
## - 못 따라온 단계는 이유를 알려 주고 다시 한다. REPEATS 번 되풀이한 뒤에는 그냥 넘어간다.
## - 노트는 단계를 시작할 때마다 다음 마디에 맞춰 새로 만들어 내보낸다 (notes_ready). 곡 시간은 뒤로 가지 않는다.
## 화면과 오토로드를 모른다. 매 프레임 step() 을 부르고 결과(card_*, prompt, is_holding...)를 읽어 간다.

signal notes_ready(notes: Array[NoteData])

enum Phase { LEARN, TELL, DONE }

const REPEATS := 2                    # 한 단계를 다시 하는 최대 횟수
const REPEATS_TOTAL := 4              # 통틀어 이만큼 다시 했으면 그 뒤로는 한 번씩만 다시 한다 (너무 오래 붙잡지 않게)
const CARD_CLEAR_MS := 900.0          # 첫 노트가 닿기 이만큼 전에 길 위의 설명을 걷는다
const SETTLE_MS := 350.0              # 마지막 노트가 지나고 판정이 다 나오기를 기다리는 시간
const PRAISE_MS := 1500.0             # "좋아요"만 띄울 때
const ADVICE_MS := 2800.0             # 읽을 말이 있을 때
const AGAIN_MS := 4000.0              # 다시 할 때 이유를 읽을 시간 (첫 노트까지)
const STUCK_SEC := 3.0                # 멈춘 채 이만큼 지나면 더 자세히 알려 준다
const EDGE := 0.1                     # 커서가 화면 끝에서 이 안에 들어오면 끝까지 간 것으로 본다
const NEAR_MS := 450.0                # 노트에서 이 안에 누른 헛손질만 "빠르다/늦다"로 센다
const ADVICE_DELTA_MS := 24.0         # 평균이 이만큼 치우치면 통과해도 알려 준다
const ADVICE_HITS := 6

var card_title: String = ""           # 길 위의 설명. 둘 다 비면 걷는다
var card_text: String = ""
var prompt: String = ""               # 화면 아래에 떠 있는 할 일
var is_holding: bool = false          # 노트를 세워 두고 기다리는 중
var holding_flick: bool = false       # 기다리는 것이 Flick 이다
var live: Array[NoteData] = []        # 이번 단계의 노트 (time 오름차순)
var key_cue := Vector4.ZERO           # 노트 없이 켜 둘 레인 키 (왼손 단계)
var move_cue := Vector2.ZERO          # 노트 없이 켜 둘 커서 (오른손 단계): (정도, 쪽)
var controller: bool = false
var index: int = -1

var _lessons: Array[Dictionary] = []
var _source: Array[NoteData] = []
var _bar_ms: float = 2000.0
var _phase: Phase = Phase.LEARN
var _repeat: int = 0
var _repeat_sum: int = 0
var _began: float = 0.0
var _card_until: float = 0.0
var _play_end: float = 0.0
var _tell_until: float = 0.0
var _waits: Array[Array] = []         # 멈추고 기다릴 노트 묶음 (같은 시각끼리)
var _held_sec: float = 0.0
var _reached: float = 0.0             # 지금까지 온 자리 (채보 시각). 되풀이해도 뒤로 가지 않는다
var _tapped: Array[bool] = []
var _side: int = 0                    # 오른손 단계: 0 = 왼쪽 끝으로, 1 = 오른쪽 끝으로, 2 = 끝
var _marks: Dictionary = {}           # NoteData -> Vector2(성공, 전체)
var _deltas: Array[float] = []
var _early: int = 0
var _late: int = 0
var _hold_heads_missed: int = 0

func setup(chart: ChartData, lessons: Array[Dictionary]) -> void:
	_lessons = lessons
	_source = chart.notes
	_bar_ms = chart.timing.beat_ms_at(0.0) * 4.0

func count() -> int:
	return _lessons.size()

func is_done() -> bool:
	return _phase == Phase.DONE

func title() -> String:
	return "" if index < 0 else String(_lessons[index]["title"])

## 지금 조작할 것을 노랗게 켜는 단계인가
func cues() -> bool:
	return index >= 0 and _phase == Phase.LEARN and bool(_lessons[index]["cue"])

## 막힘 없이 했을 때를 기준으로 지금까지 온 자리와 끝 (ms)
func position_ms() -> float:
	return _reached

func length_ms() -> float:
	return 0.0 if _lessons.is_empty() else float(_lessons[-1]["to"])

## 기다리는 노트의 시각 (is_holding 일 때만 뜻이 있다)
func hold_ms() -> float:
	return (_waits[0][0] as NoteData).time

## 화면 옆 LEFT/RIGHT 알림을 읽을 시각. 기다리는 동안에는 알림이 사라지지 않게 노트 직전에서 멈춘다.
func alert_time(now: float) -> float:
	if _waits.is_empty():
		return now
	return minf(now, (_waits[0][0] as NoteData).time - AirAlert.OUT_MS - 1.0)

## 매 프레임. now = 곡 시간(ms). 카운트다운이 끝난 뒤(0 이상)부터 시작한다
func step(now: float, cursor_x: float, delta: float) -> void:
	if now < 0.0 or _phase == Phase.DONE or _lessons.is_empty():
		return
	if index < 0:
		_start(0, now)
	if _phase == Phase.TELL:
		if now >= _tell_until:
			_start(index + 1, now)
		return
	var part: float = 0.0
	match String(_lessons[index]["kind"]):
		"keys":
			part = _step_keys(now)
		"move":
			part = _step_move(now, cursor_x)
		_:
			part = _step_notes(now, cursor_x, delta)
	var l: Dictionary = _lessons[index]
	_reached = maxf(_reached, lerpf(l["from"], l["to"], clampf(part, 0.0, 1.0)))

func _step_keys(now: float) -> float:
	var next: int = _tapped.find(false)
	key_cue = Vector4.ZERO
	if next < 0:
		_tell(now, "좋아요", "", PRAISE_MS)
		return 1.0
	key_cue[next] = 1.0
	return float(_tapped.count(true)) / _tapped.size()

func _step_move(now: float, cursor_x: float) -> float:
	if _side == 0 and cursor_x <= EDGE:
		_side = 1
	elif _side == 1 and cursor_x >= 1.0 - EDGE:
		_side = 2
	move_cue = Vector2.ZERO if _side == 2 else Vector2(1.0, -1.0 if _side == 0 else 1.0)
	if _side == 2:
		_tell(now, "좋아요", "", PRAISE_MS)
	return _side * 0.5

func _step_notes(now: float, cursor_x: float, delta: float) -> float:
	if now >= _card_until:
		card_title = ""
		card_text = ""
	while not _waits.is_empty() and not _is_pending(_waits[0], cursor_x, now):
		_waits.pop_front()
	is_holding = not _waits.is_empty() and now >= (_waits[0][0] as NoteData).time
	_held_sec = _held_sec + delta if is_holding else 0.0
	holding_flick = is_holding and (_waits[0][0] as NoteData).type == NoteData.Type.FLICK
	prompt = _stuck_text((_waits[0][0] as NoteData).type) if _held_sec > STUCK_SEC else _text("do")
	if now > _play_end + SETTLE_MS:
		_grade(now)
	return (now - _began) / maxf(_play_end - _began, 1.0)

## 아직 조작하지 않아서 기다려야 하는가. 따라가는 노트는 커서가 영역에 들어오면 된다
func _is_pending(group: Array, cursor_x: float, now: float) -> bool:
	for n: NoteData in group:
		if n.type == NoteData.Type.FIELD:
			var a: Dictionary = n.keys[0]
			if now < n.time or not JudgeLogic.field_inside(cursor_x, float(a["center"]), float(a["width"])):
				return true
		elif not n.judged:
			return true
	return false

## 단계를 시작한다. again = 다시 하는 이유 (비었으면 처음)
func _start(i: int, now: float, again: String = "") -> void:
	if i >= _lessons.size():
		_phase = Phase.DONE
		_reached = length_ms()
		prompt = ""
		card_title = ""
		card_text = ""
		return
	if i != index:
		_repeat = 0
	index = i
	_phase = Phase.LEARN
	_began = now
	var l: Dictionary = _lessons[i]
	card_title = String(l["title"]) if again == "" else "한 번 더 해 볼까요"
	card_text = _text("text") if again == "" else again
	prompt = _text("do")
	live = []
	_waits.clear()
	_marks.clear()
	_deltas.clear()
	_early = 0
	_late = 0
	_hold_heads_missed = 0
	_tapped = [false, false, false, false]
	_side = 0
	key_cue = Vector4.ZERO
	move_cue = Vector2.ZERO
	if String(l["kind"]) != "notes":
		return
	var read: float = float(l["notes"]) - float(l["from"]) if again == "" else AGAIN_MS
	var shift: float = ceilf((now + read) / _bar_ms) * _bar_ms - float(l["notes"])
	for n in _source:
		if n.time >= float(l["notes"]) and n.time <= float(l["to"]):
			live.append(_moved(n, shift))
	for n in live:
		if not _waits.is_empty() and (_waits[-1][0] as NoteData).time == n.time:
			_waits[-1].append(n)
		elif _waits.size() < int(l["wait"]):
			_waits.append([n])
		else:
			break
	_card_until = live[0].time - CARD_CLEAR_MS if not live.is_empty() else now
	_play_end = float(l["to"]) + shift
	notes_ready.emit(live)

static func _moved(n: NoteData, shift: float) -> NoteData:
	var m := NoteData.new()
	m.type = n.type
	m.time = n.time + shift
	m.end_time = n.end_time + shift
	m.lane = n.lane
	m.x = n.x
	m.dir = n.dir
	m.width = n.width
	for k: Dictionary in n.keys:
		var c: Dictionary = k.duplicate()
		c["time"] = float(k["time"]) + shift
		m.keys.append(c)
	return m

func _tell(now: float, head: String, text: String, length: float) -> void:
	_phase = Phase.TELL
	_tell_until = now + length
	card_title = head
	card_text = text
	prompt = ""
	key_cue = Vector4.ZERO
	move_cue = Vector2.ZERO
	is_holding = false
	holding_flick = false

# --- 평가 ---

## Judge.judged 에 연결한다
func on_judged(note: NoteData, grade: int, delta_ms: float, is_tick: bool) -> void:
	if not live.has(note):
		return
	var hit: bool = grade != JudgeLogic.Grade.MISS
	_marks[note] = (_marks.get(note, Vector2.ZERO) as Vector2) + Vector2(1.0 if hit else 0.0, 1.0)
	if is_tick or note.type == NoteData.Type.FLICK:
		return
	if hit:
		_deltas.append(delta_ms)
	elif note.type == NoteData.Type.HOLD:
		_hold_heads_missed += 1

## 레인 키를 눌렀다. now = 판정에 쓰는 시각. 헛손질이 노트보다 빨랐는지 늦었는지 센다
func on_key(lane: int, now: float) -> void:
	if not _tapped.is_empty():
		_tapped[lane] = true
	for n in live:
		if n.type != NoteData.Type.TAP and n.type != NoteData.Type.HOLD or n.lane != lane:
			continue
		var gap: float = now - n.time
		if not n.judged and gap < -GameConst.GREAT_MS and gap > -NEAR_MS:
			_early += 1
			return
		if n.judged and not n.head_hit and gap > GameConst.GREAT_MS and gap < NEAR_MS:
			_late += 1
			return

## 종류마다 노트별 성공 비율의 평균을 내고, 가장 낮은 종류로 통과를 정한다
func _grade(now: float) -> void:
	var sums: Dictionary = {}
	for n: NoteData in _marks:
		var m: Vector2 = _marks[n]
		sums[n.type] = (sums.get(n.type, Vector2.ZERO) as Vector2) + Vector2(m.x / m.y, 1.0)
	var worst: int = -1
	var lowest: float = INF
	for type: int in sums:
		var rate: float = sums[type].x / sums[type].y
		if rate < lowest:
			lowest = rate
			worst = type
	if worst >= 0 and lowest < float(_lessons[index]["need"]):
		if _repeat < (REPEATS if _repeat_sum < REPEATS_TOTAL else 1):
			_repeat += 1
			_repeat_sum += 1
			_start(index, now, _reason(worst))
		else:
			_tell(now, "괜찮아요", "하다 보면 금방 익숙해집니다. 다음으로 넘어갈게요", ADVICE_MS)
		return
	var advice: String = _advice()
	if index == _lessons.size() - 1:
		_start(index + 1, now)
	elif advice != "":
		_tell(now, "좋아요", advice, ADVICE_MS)
	else:
		_tell(now, "좋아요", "", PRAISE_MS)

## 통과했지만 한쪽으로 치우쳐 치고 있으면 알려 준다
func _advice() -> String:
	if _deltas.size() < ADVICE_HITS:
		return ""
	var mean: float = 0.0
	for d in _deltas:
		mean += d / _deltas.size()
	if mean < -ADVICE_DELTA_MS:
		return "조금 빨라요. 아주 살짝만 [늦게] 누르면 더 정확해집니다"
	if mean > ADVICE_DELTA_MS:
		return "조금 늦어요. 아주 살짝만 [빨리] 누르면 더 정확해집니다"
	return ""

func _reason(type: int) -> String:
	match type:
		NoteData.Type.FIELD:
			return "커서가 파란 영역 밖으로 나갔어요\n영역이 [휘는 쪽으로] 천천히 따라가 보세요"
		NoteData.Type.FLICK:
			return _pick("화살표가 판정선에 닿을 때\n마우스를 그쪽으로 [짧고 빠르게] 밀어 보세요",
				"화살표가 판정선에 닿을 때\n노브를 그쪽으로 [짧고 빠르게] 돌려 보세요")
		NoteData.Type.HOLD when _hold_heads_missed == 0:
			return _pick("키를 조금 일찍 뗐어요\n노트가 [다 지나갈 때까지] 누르고 계세요",
				"버튼을 조금 일찍 뗐어요\n노트가 [다 지나갈 때까지] 누르고 계세요")
	if _early > _late:
		return "조금 빨리 눌렀어요\n노트가 판정선에 [닿을 때까지] 기다렸다가 누르세요"
	if _late > _early:
		return "조금 늦게 눌렀어요\n노트가 판정선에 [닿는 순간] 바로 누르세요"
	return _pick("노트가 내려오는 줄의 [노랗게 켜진 키]를 보고 누르세요",
		"노트가 내려오는 줄의 [노랗게 켜진 버튼]을 보고 누르세요")

func _stuck_text(type: int) -> String:
	match type:
		NoteData.Type.FIELD:
			return "커서를 [화살표 쪽으로] 옮겨 파란 영역에 넣으면 이어집니다"
		NoteData.Type.FLICK:
			return "가운데로 돌아와서 화살표 쪽으로 [더 빠르게] 움직여 보세요"
	return _pick("[A S D F]   켜진 키를 누르면 이어집니다", "[A S D F]   켜진 버튼을 누르면 이어집니다")

func _pick(text: String, pad: String) -> String:
	return pad if controller else text

func _text(key: String) -> String:
	var l: Dictionary = _lessons[index]
	return String(l[key + "_pad"]) if controller else String(l[key])
