class_name AirMarker
extends RefCounted
## 스카이 도착 지점 마커 (아르케아 식): 공중 노트가 오기 전에 공중 판정선 위, 노트가 도착할 x 에 마름모를 띄운다.
## Flick = 노트 x, Field = 첫 키프레임의 center. 노트 시각에 사라진다.
## 상태 없이 곡 시간에서 바로 계산한다(판정과 무관, 오토로드 참조 없음).

const LEAD_MS := 1000.0       # 노트 시각보다 이만큼 먼저 띄운다 (스카이 알림과 같다)
const KIND_FLICK_LEFT := 0
const KIND_FLICK_RIGHT := 1
const KIND_FIELD := 2

var _entries: Array[Vector3] = []    # (노트 시각 ms, x 0~1, 종류 KIND_*), 시각 오름차순

## notes = ChartData.notes (time 오름차순)
func setup(notes: Array) -> void:
	_entries.clear()
	for n: NoteData in notes:
		if n.type == NoteData.Type.FLICK:
			_entries.append(Vector3(n.time, n.x, KIND_FLICK_LEFT if n.dir == "left" else KIND_FLICK_RIGHT))
		elif n.type == NoteData.Type.FIELD and not n.keys.is_empty():
			_entries.append(Vector3(n.time, float(n.keys[0]["center"]), KIND_FIELD))
	_entries.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)

## 지금 떠 있는 마커들: Vector4(x 0~1, 종류 KIND_*, 떠 있는 정도 0~1, 다가온 정도 0~1). 가까운 노트부터, 최대 max_count 개.
## 떠 있는 정도 = 빠르게 나타났다가 노트 시각 직전에 사라지는 값, 다가온 정도 = 나타난 순간 0 -> 노트 시각 1.
func sample(now_ms: float, max_count: int = 6) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for e in _entries:
		if now_ms < e.x - LEAD_MS:
			break
		if now_ms >= e.x:
			continue
		var u: float = (now_ms - (e.x - LEAD_MS)) / LEAD_MS
		var level: float = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.9, 1.0, u))
		out.append(Vector4(e.y, e.z, level, u))
		if out.size() >= max_count:
			break
	return out
