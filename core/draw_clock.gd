class_name DrawClock
extends RefCounted
## 고르게 흐르는 곡 시계. 화면을 그릴 때(step)와 탭/긴 노트/Flick 을 판정할 때(at) 쓴다.
## 소리 장치가 알려 주는 재생 위치는 소리를 섞는 단위(약 10ms)마다 톱니처럼 앞서갔다 물러나서,
## 그대로 쓰면 노트가 1초에 여섯 번쯤 튀고 같은 순간에 쳐도 판정이 달라진다.
## 시간은 실시계로 흐르게 하고 곡 시간과의 차이만 천천히 따라간다.

const FOLLOW_SEC := 0.5               # 차이를 따라가는 빠르기 (시상수, 초)
const SNAP_MS := 80.0                 # 이보다 벌어지면 따라가지 않고 바로 맞춘다

var shown_ms: float = 0.0             # 마지막으로 돌려준 시각

var _gap: float = 0.0                 # 곡 시간 - 실시계
var _real: float = 0.0
var _started: bool = false

## 프레임마다 한 번. real_ms = 실시계, song_ms = 곡 시계가 알려 주는 값. 고르게 만든 곡 시각을 돌려준다.
func step(real_ms: float, song_ms: float) -> float:
	var gap: float = song_ms - real_ms
	if not _started or absf(gap - _gap) > SNAP_MS:
		_started = true
		_gap = gap
		shown_ms = song_ms
	else:
		_gap = lerpf(_gap, gap, 1.0 - exp(-(real_ms - _real) / (FOLLOW_SEC * 1000.0)))
		shown_ms = maxf(shown_ms, real_ms + _gap)
	_real = real_ms
	return shown_ms

## 프레임과 상관없이 아무 순간이나 읽는다 (그리는 시각은 바뀌지 않는다)
func at(real_ms: float) -> float:
	return real_ms + _gap

## 멈췄다가 다시 갈 때: 마지막으로 그린 자리에서 이어 간다
func resume(real_ms: float) -> void:
	_gap = shown_ms - real_ms
	_real = real_ms
