class_name TutorialCue
extends RefCounted
## 튜토리얼 강조: "지금 조작할 것 하나"만 고른다. 노랗게 켜지는 것은 여기서 고른 것뿐이다.
## 상태 없음, 표시용이고 판정과 무관하다.

const LEAD_MS := 1400.0       # 노트가 이만큼 앞에 오면 켜지기 시작
const CHORD_MS := 10.0        # 이 안에 있으면 동시에 누르는 노트로 본다
const LOOK_MS := 300.0        # Field: 이만큼 앞의 영역 가운데를 보고 움직일 쪽을 정한다

## 레인별 강조 (0~1). 바로 다음에 누를 키만 노트가 다가올수록 밝아지고, Hold 는 끝날 때까지 켜져 있다. notes = time 오름차순.
static func keys(notes: Array[NoteData], now: float) -> Vector4:
	var v := Vector4.ZERO
	var first: float = INF
	for n in notes:
		if n.time > now + LEAD_MS or n.time > first + CHORD_MS:
			break
		var waiting: bool = n.type == NoteData.Type.TAP and not n.judged
		var holding: bool = n.type == NoteData.Type.HOLD and now < n.end_time
		if waiting or holding:
			first = minf(first, n.time)
			v[n.lane] = _near(n.time, now)
	return v

## 공중 커서 강조: (정도 0~1, 움직일 쪽 -1 왼쪽 ~ 1 오른쪽, 0 = 그대로 유지).
## Flick 은 화면 옆 LEFT/RIGHT 패널과 어긋나지 않게 AirAlert.sample 결과(alert)를 그대로 따른다.
static func air(notes: Array[NoteData], now: float, cursor_x: float, alert: Vector4) -> Vector2:
	for n in notes:
		if n.time > now + LEAD_MS:
			break
		if n.type == NoteData.Type.FIELD and now < n.end_time:
			var t: float = clampf(now + LOOK_MS, n.time, n.end_time)
			var gap: float = float(JudgeLogic.field_interp(n.keys, t)["center"]) - cursor_x
			return Vector2(_near(n.time, now), signf(gap) * smoothstep(0.02, 0.1, absf(gap)))
	var level: float = maxf(alert.y, alert.w)
	return Vector2(level, 0.0 if level <= 0.0 else (1.0 if alert.w >= alert.y else -1.0))

static func _near(time: float, now: float) -> float:
	return pow(clampf(1.0 - (time - now) / LEAD_MS, 0.0, 1.0), 1.5)
