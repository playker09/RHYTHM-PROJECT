class_name AirMarker
extends RefCounted
## 스카이 도착 지점 마커: 스카이 롱노트(Field)가 시작하기 전에 공중 판정선 위, 시작할 x 에 작은 일식을 띄운다 (air_marker.gdshader).
## Flick 에는 쓰지 않는다(LEFT/RIGHT 알림이 맡는다). 노트 시각에 사라진다.
## 상태 없이 곡 시간에서 바로 계산한다(판정과 무관, 오토로드 참조 없음).

const LEAD_MS := 1000.0       # 노트 시각보다 이만큼 먼저 띄운다

var _entries: Array[Vector2] = []    # (노트 시각 ms, x 0~1), 시각 오름차순

## notes = ChartData.notes (time 오름차순)
func setup(notes: Array) -> void:
	_entries.clear()
	for n: NoteData in notes:
		if n.type == NoteData.Type.FIELD and not n.keys.is_empty():
			_entries.append(Vector2(n.time, float(n.keys[0]["center"])))

## 지금 떠 있는 마커들: Vector3(x 0~1, 떠 있는 정도 0~1, 다가온 정도 0~1). 가까운 노트부터, 최대 max_count 개.
## 떠 있는 정도 = 빠르게 나타났다가 노트 시각 직전에 사라지는 값, 다가온 정도 = 나타난 순간 0 -> 노트 시각 1.
func sample(now_ms: float, max_count: int = 3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in _entries:
		if now_ms < e.x - LEAD_MS:
			break
		if now_ms >= e.x:
			continue
		var u: float = (now_ms - (e.x - LEAD_MS)) / LEAD_MS
		var level: float = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.9, 1.0, u))
		out.append(Vector3(e.y, level, u))
		if out.size() >= max_count:
			break
	return out
