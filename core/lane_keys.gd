class_name LaneKeys
extends RefCounted
## 레인 네 개의 키. 자판의 위치(physical keycode)로 다뤄서 한/영 상태나 자판 배열과 상관없다.
## 값은 Settings 가 저장하고, 실제 입력은 InputMap 의 lane_0 ~ lane_3 을 거친다. 여기에는 상태가 없다.

const DEFAULT: Array[int] = [KEY_A, KEY_S, KEY_D, KEY_F]
const GUIDE_KEYS := "A S D F"          # 튜토리얼 문구에 이렇게 적으면 지금 키로 바꿔 보여 준다
const PAD_LABELS: Array[String] = ["1", "2", "3", "4"]      # 컨트롤러 버튼의 이름 (왼쪽부터). 버튼에는 글자가 없어서 A S D F 라고 쓰면 알 수 없다

## 레인에 쓸 수 없는 키: 게임이 이미 쓰는 키 + 창/자판 상태를 바꾸는 키 (Shift 는 연타하면 Windows 고정 키 창이 뜬다)
const BLOCKED: Array[int] = [
	KEY_NONE, KEY_UNKNOWN, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_R, KEY_1, KEY_2, KEY_F11,
	KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_MENU, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT, KEY_PAUSE]

const SHORT := {
	KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
	KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_MINUS: "-", KEY_EQUAL: "=", KEY_QUOTELEFT: "`",
	KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_BACKSPACE: "Back",
	KEY_INSERT: "Ins", KEY_DELETE: "Del", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn",
	KEY_KP_MULTIPLY: "N*", KEY_KP_DIVIDE: "N/", KEY_KP_SUBTRACT: "N-", KEY_KP_ADD: "N+", KEY_KP_PERIOD: "N."}

static func is_allowed(key: int) -> bool:
	return not BLOCKED.has(key)

## 저장돼 있던 값을 검사한다. 하나라도 이상하면(개수, 막힌 키, 겹침) 기본 키.
static func sanitize(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array or raw is PackedInt32Array or raw is PackedInt64Array:
		for k: Variant in raw:
			if (k is int) and is_allowed(k) and not out.has(k) and OS.get_keycode_string(k) != "":
				out.append(k)
		if out.size() == GameConst.LANE_COUNT and raw.size() == GameConst.LANE_COUNT:
			return out
	return DEFAULT.duplicate()

## lane 의 키를 key 로 바꾼 새 목록. 다른 레인이 쓰던 키면 서로 바꾼다.
static func assign(keys: Array[int], lane: int, key: int) -> Array[int]:
	var out: Array[int] = keys.duplicate()
	var other: int = out.find(key)
	if other >= 0:
		out[other] = out[lane]
	out[lane] = key
	return out

static func apply(keys: Array[int]) -> void:
	for i in keys.size():
		var action: String = "lane_%d" % i
		InputMap.action_erase_events(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[i] as Key
		InputMap.action_add_event(action, ev)

static func current() -> Array[int]:
	var out: Array[int] = []
	for i in GameConst.LANE_COUNT:
		var key: int = DEFAULT[i]
		for ev in InputMap.action_get_events("lane_%d" % i):
			if ev is InputEventKey:
				key = (ev as InputEventKey).physical_keycode
				break
		out.append(key)
	return out

## 화면에 쓰는 짧은 이름
static func label(key: int) -> String:
	if SHORT.has(key):
		return SHORT[key]
	if key >= KEY_KP_0 and key <= KEY_KP_9:
		return "N%d" % (key - KEY_KP_0)
	return OS.get_keycode_string(key)

static func labels(keys: Array[int]) -> PackedStringArray:
	var out := PackedStringArray()
	for k in keys:
		out.append(label(k))
	return out

## 튜토리얼 문구의 [대괄호] 조각이 레인 키면 names(지금 키 이름들), 아니면 빈 목록
static func guide_labels(part: String, names: PackedStringArray) -> PackedStringArray:
	return names if part == GUIDE_KEYS else PackedStringArray()

## text 가 max_width 를 넘지 않는 글자 크기 (긴 키 이름을 키 패드에 맞춘다)
static func fit(f: Font, text: String, font_size: int, max_width: float) -> int:
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	return font_size if w <= max_width else maxi(1, floori(font_size * max_width / w))
