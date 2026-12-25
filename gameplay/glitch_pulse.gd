class_name GlitchPulse
extends RefCounted
## 글리치가 박자를 타게 하는 계산. 상태 없음. 화면 글리치(GlitchView)와 지직거리는 필드(FieldTears)가 같이 쓴다.
## 패턴 툴 core.js 의 glitchPulse 와 같은 식이다.

const STEP_MS := 140.0                   # 한 번 찢어지고 다음에 찢어질 때까지의 최대 간격

## Vector3(몇 번째 찢어짐, 세기 0~1, 찢어진 지 몇 ms). beat = BPM 구간이 시작된 뒤 지난 박 수, beat_ms = 박 길이.
## 정박이 가장 세고, 찢어진 직후에 가장 컸다가 바로 돌아온다.
static func at(beat: float, beat_ms: float) -> Vector3:
	var div: float = 1.0
	while beat_ms / div >= STEP_MS:
		div *= 2.0
	var tick: float = floorf(beat * div)
	var age: float = (beat * div - tick) * beat_ms / div
	return Vector3(tick, _accent(tick, div) * envelope(age), age)

static func envelope(age: float) -> float:
	return 1.0 if age < 40.0 else (0.6 if age < 72.0 else 0.32)

static func _accent(tick: float, div: float) -> float:
	var phase: float = fposmod(tick, div) / div
	if phase == 0.0:
		return 1.0
	if phase == 0.5:
		return 0.85
	var h: float = noise(tick, 11.0, 1.0)
	return 0.1 if h < 0.2 else 0.5 + (h - 0.2) * 0.3

static func noise(a: float, b: float, c: float) -> float:
	var v: float = sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
	return v - floorf(v)
