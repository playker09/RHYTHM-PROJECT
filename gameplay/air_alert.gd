class_name AirAlert
extends RefCounted
## 스카이 알림: Flick 이 나오기 직전에, 손을 다음에 어느 쪽으로 움직여야 하는지 화면 옆 패널(왼쪽 = LEFT, 오른쪽 = RIGHT)로 알린다.
## Field 는 알리지 않는다. 판정과 무관하고 오토로드를 참조하지 않는다.
##
## 쪽 정하기:
## - 커서가 노트 폭 밖이면 노트가 있는 쪽(거기까지 가야 한다), 폭 안이면 튕길 방향(그 자리에서 튕기면 된다).
## - 한 번 폭 안에 들어오면 튕길 방향으로 고정한다. 튕긴 뒤 커서가 노트를 지나쳐도 반대쪽으로 뒤집히지 않는다.
## - 그 전에 따라가야 할 Field 가 있으면 지금 커서 대신 Field 가 데려다 놓을 자리에서 본다(가는 동안 쪽이 뒤집히지 않게).
## - 판정이 끝난 노트는 바로 내린다.
##
## 겹치지 않는다: 알림은 늘 하나뿐이다. LEAD_MS 전에 뜨되, 앞 Flick 이 아직 안 지났으면 그 시각까지 기다렸다가 뜬다.

const LEAD_MS := 1500.0       # 노트 시각보다 이만큼 먼저 알리기 시작 (앞 Flick 과 붙어 있으면 그만큼 늦게)
const IN_MS := 140.0          # 나타나고 사라지는 시간. 짧게 뜨는 알림에서는 같이 줄어든다
const OUT_MS := 80.0
const RUN_FLOOR := 0.55       # 같은 쪽 알림이 바로 이어질 때 다시 나타나기 시작하는 정도 (깜빡이지 않게)

class _Entry:
	var time: float
	var start: float          # 이때부터 알린다
	var prev: _Entry          # 알림이 바로 이어지는 앞 Flick (떨어져 있으면 null)
	var x: float
	var half: float           # 노트 폭의 절반
	var led_until: float = -INF  # 이때까지는 커서가 Field 를 따라가는 중이다
	var led_x: float = 0.0    # Field 가 데려다 놓을 자리
	var dir: float            # 튕길 방향 -1 / 1
	var side: float = 0.0     # 알리는 쪽 -1 / 1. 0 = 아직 안 정함
	var arrived: bool = false # 커서가 노트 폭 안에 들어왔다 -> side = dir 로 고정
	var note: NoteData

var _entries: Array[_Entry] = []    # 시각 오름차순

## notes = ChartData.notes (time 오름차순)
func setup(notes: Array) -> void:
	_entries.clear()
	for n: NoteData in notes:
		if n.type == NoteData.Type.FLICK:
			var e := _Entry.new()
			e.note = n
			e.time = n.time
			e.x = n.x
			e.half = n.width * 0.5
			e.dir = -1.0 if n.dir == "left" else 1.0
			e.start = e.time - LEAD_MS
			for i in range(_entries.size() - 1, -1, -1):
				if _entries[i].time < e.time:      # 동시에 나오는 Flick 은 한 번만 알리므로 건너뛴다
					if _entries[i].time > e.start:
						e.start = _entries[i].time
						e.prev = _entries[i]
					break
			for f: NoteData in notes:
				if f.time > e.time:
					break
				if f.type == NoteData.Type.FIELD and f.end_time > e.start and not f.keys.is_empty():
					e.led_until = minf(f.end_time, e.time)
					e.led_x = float(JudgeLogic.field_interp(f.keys, e.led_until)["center"])
			_entries.append(e)

func entry_times() -> Array[float]:
	var out: Array[float] = []
	for e in _entries:
		out.append(e.time)
	return out

## cursor_x = 지금 커서 위치 0~1. 매 프레임 호출.
## (왼쪽 번쩍임, 왼쪽 떠 있는 정도, 오른쪽 번쩍임, 오른쪽 떠 있는 정도) 전부 0~1. 알릴 것이 없으면 0. 두 쪽이 같이 뜨지 않는다.
## 한 번만 뜬다: 떠 있는 정도 = 빠르게 나타나 노트 시각에 사라지는 값, 번쩍임 = 나타나는 순간 1 에서 0 으로 가라앉는 값.
func sample(now_ms: float, cursor_x: float) -> Vector4:
	for e in _entries:
		if now_ms < e.start:
			break
		if now_ms >= e.time or e.note.judged:
			continue
		if not e.arrived:
			var from: float = e.led_x if now_ms < e.led_until else cursor_x
			e.arrived = absf(e.x - from) <= e.half
			e.side = e.dir if e.arrived else signf(e.x - from)
		var span: float = e.time - e.start
		var past: float = now_ms - e.start
		var floor_level: float = RUN_FLOOR if e.prev != null and e.prev.side == e.side else 0.0
		var level: float = lerpf(floor_level, 1.0, smoothstep(0.0, minf(IN_MS, span * 0.3), past)) \
			* (1.0 - smoothstep(span - minf(OUT_MS, span * 0.2), span, past))
		var blink: float = pow(1.0 - past / span, 2.0)
		return Vector4(blink, level, 0.0, 0.0) if e.side < 0.0 else Vector4(0.0, 0.0, blink, level)
	return Vector4.ZERO
