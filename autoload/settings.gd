extends Node
## 전역 설정. user://settings.cfg 에 저장된다.

signal controller_changed            # 컨트롤러 모드를 켜거나 껐다 (키 안내와 마우스가 따라 바뀐다)

const PATH := "user://settings.cfg"

var offset_ms: float = 0.0          # 오디오/시각 보정 (양수 = 판정 기준 시각을 앞당김)
var sensitivity: float = 1.0        # 마우스 감도
var hispeed: float = 1.0
var field_grace_ms: float = 150.0   # Field 이탈 후 판정 면제 시간
var volume: float = 1.0             # 전체 음량 0~1
var hit_volume: float = 0.6         # 타격음 음량 0~1 (0 = 끔)
var fullscreen: bool = false
var controller: bool = false       # 컨트롤러 모드: 버튼 네 개(A S D F)와 노브(마우스)로 메뉴까지 움직인다 (PadNav. 바꿀 때는 set_controller)
var lane_keys: Array[int] = LaneKeys.DEFAULT.duplicate()   # 사용자가 정한 레인 키 (바꿀 때는 set_lane_keys, 지금 쓰는 키는 play_keys)
var tutorial_asked: bool = false   # 첫 실행 때 "튜토리얼을 하시겠어요?"를 이미 물었는지
var sync_asked: bool = false       # 첫 실행 때 튜토리얼 다음의 싱크 맞추기를 이미 띄웠는지

func _ready() -> void:
	load_settings()
	LaneKeys.apply(play_keys())
	apply_audio()
	apply_window()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	offset_ms = _read(cfg, "sync", "offset_ms", offset_ms, -GameConst.OFFSET_MAX_MS, GameConst.OFFSET_MAX_MS)
	sensitivity = _read(cfg, "input", "sensitivity", sensitivity, 0.2, 3.0)
	hispeed = _read(cfg, "play", "hispeed", hispeed, GameConst.HISPEED_MIN, GameConst.HISPEED_MAX)
	field_grace_ms = _read(cfg, "play", "field_grace_ms", field_grace_ms, 0.0, 1000.0)
	volume = _read(cfg, "audio", "volume", volume, 0.0, 1.0)
	hit_volume = _read(cfg, "audio", "hit_volume", hit_volume, 0.0, 1.0)
	fullscreen = _read(cfg, "display", "fullscreen", fullscreen)
	controller = _read(cfg, "input", "controller", controller)
	lane_keys = LaneKeys.sanitize(cfg.get_value("input", "lane_keys", []))
	tutorial_asked = _read(cfg, "play", "tutorial_asked", tutorial_asked)
	sync_asked = _read(cfg, "play", "sync_asked", tutorial_asked)      # 이 값이 없던 때부터 하던 사람에게는 띄우지 않는다

## 저장된 값. 종류가 다르면(파일이 망가졌으면) 지금 값 그대로, 숫자는 범위 안으로
static func _read(cfg: ConfigFile, section: String, key: String, now: Variant, lo: float = -INF, hi: float = INF) -> Variant:
	var v: Variant = cfg.get_value(section, key, now)
	if now is bool:
		return v if v is bool else now
	return clampf(float(v), lo, hi) if (v is float or v is int) else now

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sync", "offset_ms", offset_ms)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("play", "hispeed", hispeed)
	cfg.set_value("play", "field_grace_ms", field_grace_ms)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "hit_volume", hit_volume)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("input", "controller", controller)
	cfg.set_value("input", "lane_keys", Array(lane_keys, TYPE_NIL, "", null))
	cfg.set_value("play", "tutorial_asked", tutorial_asked)
	cfg.set_value("play", "sync_asked", sync_asked)
	cfg.save(PATH)

## 시연용 초기화: 음량/전체 화면/컨트롤러 모드는 그대로 두고 플레이 설정만 기본값으로. 튜토리얼 질문과 싱크 맞추기도 다시 뜬다.
func reset_demo() -> void:
	offset_ms = 0.0
	sensitivity = 1.0
	hispeed = 1.0
	field_grace_ms = 150.0
	tutorial_asked = false
	sync_asked = false
	set_lane_keys(LaneKeys.DEFAULT)      # 저장까지 한다

func set_controller(on: bool) -> void:
	if on == controller:
		return
	controller = on
	LaneKeys.apply(play_keys())
	save_settings()
	controller_changed.emit()

## 지금 레인에 쓰는 키. 컨트롤러의 버튼은 늘 A S D F 를 보내므로, 따로 정해 둔 키는 컨트롤러 모드를 끄면 돌아온다.
func play_keys() -> Array[int]:
	return LaneKeys.DEFAULT if controller else lane_keys

## 화면에 쓰는 레인 키 이름 네 개. 컨트롤러는 버튼 번호
func key_labels() -> PackedStringArray:
	return PackedStringArray(LaneKeys.PAD_LABELS) if controller else LaneKeys.labels(lane_keys)

## 배속을 한 칸 단위로 맞춰 바꾸고 저장한다. 실제로 바뀌었으면 true
func set_hispeed(v: float) -> bool:
	v = clampf(snappedf(v, GameConst.HISPEED_STEP), GameConst.HISPEED_MIN, GameConst.HISPEED_MAX)
	if is_equal_approx(v, hispeed):
		return false
	hispeed = v
	save_settings()
	return true

## 레인 키를 바꾸고 바로 적용, 저장한다
func set_lane_keys(keys: Array[int]) -> void:
	lane_keys = LaneKeys.sanitize(keys)
	LaneKeys.apply(play_keys())
	save_settings()

func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

func apply_window() -> void:
	var mode: int = DisplayServer.window_get_mode()
	var is_full: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen and not is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
