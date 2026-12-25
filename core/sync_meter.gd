class_name SyncMeter
extends RefCounted
## 싱크 맞추기 계산. 메트로놈에 맞춰 누른 시각들에서 "박보다 얼마나 늦게 눌렀는지"를 구한다. 상태가 없다.

const SKIP := 4                      # 처음 몇 번은 박자를 익히는 동안이라 세지 않는다
const COUNT := 16                    # 세는 횟수
const EARLY_MS := 120.0              # 이보다 더 일찍 누른 것은 앞 박을 늦게 누른 것으로 본다 (소리는 늦게 들릴 수는 있어도 일찍 들릴 수는 없다. 무선 이어폰은 0.2초 넘게 늦기도 한다)
const STRAY_MS := 70.0               # 가운데에서 이만큼 벗어난 것은 잘못 누른 것으로 보고 뺀다 (GREAT 폭)
const MIN_KEPT := 12                 # 남은 것이 이보다 적으면 정하지 않는다
const MAX_SPREAD_MS := 40.0          # 흩어진 정도(표준편차)가 이보다 크면 정하지 않는다

## lates = 누른 시각 - 0번째 박 (ms, 몇 번째 박인지는 상관없다), beat_ms = 박 길이.
## 돌려주는 값: ok, late_ms(평균, 늦음 = +), spread_ms, lates(누른 것마다 가장 가까운 박에서 벗어난 정도), kept(그중 센 것인지)
static func measure(lates: Array[float], beat_ms: float) -> Dictionary:
	var out := {"ok": false, "late_ms": 0.0, "spread_ms": 0.0, "lates": [] as Array[float], "kept": [] as Array[bool]}
	if lates.is_empty():
		return out
	# 박 하나를 원 한 바퀴로 보고 가운데를 찾는다 (누른 때가 박과 박 사이에 걸쳐 있어도 둘로 갈라지지 않게)
	var sum := Vector2.ZERO
	for t in lates:
		sum += Vector2.from_angle(t / beat_ms * TAU)
	var center: float = near(sum.angle() / TAU * beat_ms, beat_ms)
	var all: Array[float] = []
	for t in lates:
		all.append(center + wrapf(t - center, -beat_ms * 0.5, beat_ms * 0.5))
	var sorted: Array[float] = all.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	var mid: float = (sorted[(sorted.size() - 1) / 2] + sorted[sorted.size() / 2]) * 0.5
	var kept: Array[bool] = []
	var n: int = 0
	var mean: float = 0.0
	for t in all:
		var keep: bool = absf(t - mid) <= STRAY_MS
		kept.append(keep)
		if keep:
			n += 1
			mean += t
	mean /= maxi(n, 1)
	var spread: float = 0.0
	for i in all.size():
		if kept[i]:
			spread += (all[i] - mean) * (all[i] - mean)
	spread = sqrt(spread / maxi(n, 1))
	out["ok"] = n >= MIN_KEPT and spread <= MAX_SPREAD_MS
	out["late_ms"] = mean
	out["spread_ms"] = spread
	out["lates"] = all
	out["kept"] = kept
	return out

## 가장 가까운 박에서 벗어난 정도 (-EARLY_MS ~ 박 길이 - EARLY_MS)
static func near(ms: float, beat_ms: float) -> float:
	return fposmod(ms + EARLY_MS, beat_ms) - EARLY_MS

## 이만큼 늦게 누르는 사람에게 맞는 오프셋. late_ms 는 오프셋이 0 일 때의 값이다
static func offset_for(late_ms: float) -> float:
	return clampf(roundf(-late_ms), -GameConst.OFFSET_MAX_MS, GameConst.OFFSET_MAX_MS)
