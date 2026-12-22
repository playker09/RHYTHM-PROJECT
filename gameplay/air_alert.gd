class_name AirAlert
extends RefCounted
## 스카이 알림: Flick 이 나오기 직전에, 손을 다음에 어느 쪽으로 움직여야 하는지 화면 옆 패널(왼쪽 = LEFT, 오른쪽 = RIGHT)로 알린다.
## Field 는 알리지 않는다. 판정과 무관하고 오토로드를 참조하지 않는다.
##
## 쪽 정하기:
## - 커서가 노트 폭 밖이면 노트가 있는 쪽(거기까지 가야 한다), 폭 안이면 튕길 방향(그 자리에서 튕기면 된다).
## - 한 번 폭 안에 들어오면 튕길 방향으로 고정한다. 튕긴 뒤 커서가 노트를 지나쳐도 반대쪽으로 뒤집히지 않는다.
## - 앞에 다른 Flick 이 남아 있으면 지금 커서 대신 그 노트 자리에서 본다(그때 커서가 있을 곳).
## - 판정이 끝난 노트는 바로 내린다.

const LEAD_MS := 1000.0       # 노트 시각보다 이만큼 먼저 알리기 시작

class _Entry:
	var time: float
	var x: float
	var half: float           # 노트 폭의 절반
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
			_entries.append(e)

func entry_times() -> Array[float]:
	var out: Array[float] = []
	for e in _entries:
		out.append(e.time)
	return out

## cursor_x = 지금 커서 위치 0~1. 매 프레임 호출.
## (왼쪽 번쩍임, 왼쪽 떠 있는 정도, 오른쪽 번쩍임, 오른쪽 떠 있는 정도) 전부 0~1. 알릴 것이 없으면 0.
## 한 번만 뜬다: 떠 있는 정도 = 빠르게 나타나 노트 시각에 사라지는 값, 번쩍임 = 나타나는 순간 1 에서 0 으로 가라앉는 값.
func sample(now_ms: float, cursor_x: float) -> Vector4:
	var out := Vector4.ZERO
	var from: float = cursor_x
	var first: bool = true
	for e in _entries:
		if now_ms < e.time - LEAD_MS:
			break
		if now_ms >= e.time or e.note.judged:
			continue
		if not e.arrived and (first or e.side == 0.0):
			e.arrived = absf(e.x - from) <= e.half
			e.side = e.dir if e.arrived else signf(e.x - from)
		first = false
		from = e.x
		var u: float = (now_ms - (e.time - LEAD_MS)) / LEAD_MS
		var blink: float = pow(1.0 - u, 2.0)
		var level: float = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.93, 1.0, u))
		if e.side < 0.0 and level >= out.y:
			out.x = blink
			out.y = level
		if e.side > 0.0 and level >= out.w:
			out.z = blink
			out.w = level
	return out
