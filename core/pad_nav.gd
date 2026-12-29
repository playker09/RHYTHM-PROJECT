class_name PadNav
extends RefCounted
## 전용 컨트롤러(버튼 네 개 = A S D F, 노브 = 마우스 좌우)로 메뉴를 움직이는 규칙.
## 버튼은 메뉴가 이미 아는 키(↑ Esc Enter ↓)로, 노브는 ←→ 로 바꾼다. 실제로 바꿔 보내는 것은 App 이 한다.
## 플레이 중에는 쓰지 않는다 (버튼 = 레인, 노브 = 공중 커서).

const KEYS := {KEY_A: KEY_UP, KEY_S: KEY_ESCAPE, KEY_D: KEY_ENTER, KEY_F: KEY_DOWN}
const STEP_PX := 80.0                # 노브가 이만큼(마우스 픽셀 x 감도) 돌면 한 칸. 작을수록 조금만 돌려도 넘어간다
const IDLE_MS := 300.0               # 이만큼 멈췄다 돌리면 처음부터 다시 센다 (조금씩 흔들린 것이 쌓이지 않게)
const MAX_STEPS := 3                 # 한 번에 넘어가는 최대 칸 수

# 버튼 한 번 = 한 칸. 접점이 튕기거나(한 번 눌렀는데 두 번 눌린 것으로 들어옴) 같은 입력이 겹쳐 와도 한 번만 센다.
const BOUNCE_MS := 20.0              # 뗀 뒤 이만큼 안에 다시 눌린 것은 튕긴 것
const PRESS_GAP_MS := 80.0           # 앞의 누름에서 이만큼 안에 다시 눌린 것도 튕긴 것 (화면이 잠깐 밀리면 뗀 시각이 늦게 보인다)
const REPEAT_KEYS := [KEY_A, KEY_F]  # 누르고 있으면 계속 넘어가는 버튼 (위, 아래)
const REPEAT_DELAY_MS := 500.0       # 이만큼 누르고 있어야 연속으로 넘어가기 시작한다 (Windows 의 키 반복 설정과 무관)
const REPEAT_MS := 110.0

var _turned: float = 0.0
var _last_ms: float = -INF
var _held: Dictionary = {}           # 누르고 있는 버튼 -> 다음에 연속으로 넘어갈 시각
var _down_ms: Dictionary = {}        # 버튼 -> 마지막으로 센 누름
var _up_ms: Dictionary = {}          # 버튼 -> 마지막으로 뗀 시각

## 버튼이 메뉴에서 하는 일(키). 컨트롤러 버튼이 아니면 KEY_NONE
static func menu_key(key: int) -> int:
	return KEYS.get(key, KEY_NONE)

## 버튼이 눌렸다. 새로 누른 것으로 셀지 돌려준다.
func press(key: int, now_ms: float) -> bool:
	if _held.has(key):
		return false
	_held[key] = now_ms + REPEAT_DELAY_MS
	if now_ms - float(_up_ms.get(key, -INF)) < BOUNCE_MS or now_ms - float(_down_ms.get(key, -INF)) < PRESS_GAP_MS:
		return false
	_down_ms[key] = now_ms
	return true

## 매 프레임: 뗀 버튼을 정리하고, 계속 누르고 있어서 한 칸 더 넘어갈 버튼들을 돌려준다. is_down = 키가 지금 눌려 있는지
func update(is_down: Callable, now_ms: float) -> Array[int]:
	var again: Array[int] = []
	for key: int in _held.keys():
		if not is_down.call(key):
			_held.erase(key)
			_up_ms[key] = now_ms
		elif REPEAT_KEYS.has(key) and now_ms >= float(_held[key]):
			_held[key] = now_ms + REPEAT_MS
			again.append(key)
	return again

## 노브를 dx 만큼 돌렸다. 넘어갈 칸 수(부호 = 방향, + 오른쪽)를 돌려준다.
func turn(dx: float, now_ms: float) -> int:
	if now_ms - _last_ms > IDLE_MS or dx * _turned < 0.0:
		_turned = 0.0
	_last_ms = now_ms
	_turned += dx
	var steps: int = int(_turned / STEP_PX)
	_turned -= steps * STEP_PX
	return clampi(steps, -MAX_STEPS, MAX_STEPS)

func reset() -> void:
	_turned = 0.0

## 슬라이더로 값 하나(배속, 음량...)를 조절한다. 지금 값에서 이어서 움직이고, 슬라이더가 끝에 닿으면 값도 끝에 닿는다.
class Follow:
	var _exact: float = INF           # 한 칸이 안 되는 움직임까지 담은 값

	## 슬라이더가 from 에서 to 로(0~1) 움직였을 때의 새 값. 남은 슬라이더 길이에 남은 값의 폭을 맞춘다.
	func move(value: float, step: float, lo: float, hi: float, from: float, to: float) -> float:
		if absf(_exact - value) > step * 0.51:
			_exact = value               # 다른 곳에서 값이 바뀌었다
		if to > from:
			_exact += (hi - _exact) * (to - from) / (1.0 - from)
		elif to < from:
			_exact += (lo - _exact) * (from - to) / from
		return clampf(snappedf(_exact, step), lo, hi)
