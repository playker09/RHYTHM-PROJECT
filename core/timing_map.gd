class_name TimingMap
extends RefCounted
## BPM 변화(타이밍 포인트) 관리. 시간 단위는 ms.

var _times: Array[float] = []
var _bpms: Array[float] = []
var _shift: Array[float] = []          # 구간마다 beat_at 에 더해 마디를 맞추는 박 수

## points: [{"time": ms, "bpm": float}, ...]
func _init(points: Array = []) -> void:
	var sorted: Array = points.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["time"]) < float(b["time"]))
	for p in sorted:
		var d: Dictionary = p
		_times.append(float(d["time"]))
		_bpms.append(float(d["bpm"]))
	if _times.is_empty():
		_times.append(0.0)
		_bpms.append(120.0)
	# 새 구간은 그 자리에서 마디가 새로 시작한다(패턴 툴의 마디선과 같다). 한 마디가 안 되는 짧은 구간은 빨라지거나 느려지는 중이므로 박을 그대로 잇는다
	_shift.append(0.0)
	for i in range(1, _times.size()):
		var at: float = beat_at(_times[i]) + _shift[i - 1]
		var long: bool = i + 1 >= _times.size() or (_times[i + 1] - _times[i]) * _bpms[i] / 60000.0 >= 3.95
		_shift.append(_shift[i - 1] + (ceilf((at - 0.05) / 4.0) * 4.0 - at if long else 0.0))

func bpm_at(t: float) -> float:
	var bpm: float = _bpms[0]
	for i in _times.size():
		if _times[i] <= t:
			bpm = _bpms[i]
		else:
			break
	return bpm

func bpm_min() -> float:
	return _bpms.min()

func bpm_max() -> float:
	return _bpms.max()

func beat_ms_at(t: float) -> float:
	return 60000.0 / bpm_at(t)

## 지금 BPM 구간이 시작된 뒤 지난 박 수와 박 길이(ms)
func beat_in_segment(t: float) -> Vector2:
	var from: int = 0
	for i in _times.size():
		if _times[i] <= t:
			from = i
	return Vector2((t - _times[from]) * _bpms[from] / 60000.0, 60000.0 / _bpms[from])

## 시각 t 까지 지난 박 수 (BPM 변화 반영). 첫 포인트 이전은 첫 BPM으로 외삽한다.
func beat_at(t: float) -> float:
	var beats: float = 0.0
	for i in range(1, _times.size()):
		if _times[i] >= t:
			break
		beats += (_times[i] - _times[i - 1]) * _bpms[i - 1] / 60000.0
	var from: int = 0
	for i in _times.size():
		if _times[i] < t:
			from = i
	return beats + (t - _times[from]) * _bpms[from] / 60000.0

## 시각 t 의 박 번호. 4의 배수인 곳이 마디 첫 박 (segments 와 같은 규칙)
func bar_beat_at(t: float) -> float:
	var from: int = 0
	for i in _times.size():
		if _times[i] <= t:
			from = i
	return beat_at(t) + _shift[from]

## [from, to] 에 걸친 BPM 구간들: Vector3(시작 ms, 시작할 때의 박 번호, 박 길이 ms). 박 번호가 4의 배수인 곳이 마디 첫 박.
func segments(from: float, to: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in _times.size():
		if i + 1 < _times.size() and _times[i + 1] <= from:
			continue
		if i > 0 and _times[i] > to:
			break
		var start: float = from if out.is_empty() else _times[i]
		var origin: float = 0.0 if i == 0 else beat_at(_times[i])
		out.append(Vector3(start, origin + _shift[i] + (start - _times[i]) * _bpms[i] / 60000.0, 60000.0 / _bpms[i]))
	return out

## end 까지에서 가장 오래 이어지는 구간: (시작 ms, BPM)
func main_segment(end: float) -> Vector2:
	var best: int = 0
	var longest: float = -1.0
	for i in _times.size():
		var span: float = (minf(_times[i + 1], end) if i + 1 < _times.size() else end) - _times[i]
		if span > longest:
			longest = span
			best = i
	return Vector2(_times[best], _bpms[best])

## (start, end] 구간의 tick 시각. 마지막 tick은 항상 end.
func tick_times(start: float, end: float, beat_fraction: float) -> Array[float]:
	var result: Array[float] = []
	var t: float = start
	while true:
		t += beat_ms_at(t) * beat_fraction
		if t >= end - 0.5:
			break
		result.append(t)
	result.append(end)
	return result
