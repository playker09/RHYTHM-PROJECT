class_name MenuWorld
extends Node3D
## 메뉴 화면 뒤에 깔리는 3D 무대(게임과 같은 Stage + 노트 없는 하이웨이).
## 자체 박자로 천천히 흐르고, 선곡 미리듣기가 재생 중이면 그 곡의 박자, 아니면 배경 음악(App.bgm_*)의 박자에 맞춰 뛴다.

const IDLE_BPM := 84.0
const BEAT_LEN := 9.0                # 박 하나가 흘러가는 거리 (m)

var stage: Stage
var highway: Highway
# 화면의 박자는 전부 이 둘만 쓴다 (배경, 선택 줄, 컨트롤러 권장 그림)
var beat: float = 0.0                # 지금 박 번호. 4의 배수 = 마디 첫 박
var pulse: float = 0.0               # 박 직후 1 -> 0

var _beats: float = 0.0              # 지금까지 흘러온 박 수 (배경의 거리). beat 와 달리 건너뛰지 않는다

func _init(view: String = "menu", dim: float = 0.0, blur: float = 0.0, road: bool = true) -> void:
	process_priority = -1                # 박자를 읽는 화면들보다 먼저 (같은 프레임에 같은 박자)
	stage = Stage.new()
	stage.set_view(view)
	stage.set_post(dim, blur)
	add_child(stage)
	highway = Highway.new()
	highway.idle = true
	highway.visible = road
	add_child(highway)

func _process(delta: float) -> void:
	var beat_ms: float = 60000.0 / IDLE_BPM
	var heard: float = NAN               # 지금 들리는 소리의 박 번호
	var depth: float = 0.6
	var bgm_pos: float = App.bgm_position_ms()
	if App.preview_position_ms() >= 0.0:
		var now: Vector2 = App.preview_beat()
		heard = now.x
		beat_ms = now.y
		depth = 1.0
	elif bgm_pos >= 0.0:
		beat_ms = App.bgm_beat_ms()
		heard = bgm_pos / beat_ms
		depth = 0.8
	var step: float = delta * 1000.0 / beat_ms
	_beats += step
	# 재생 위치는 소리 덩어리 단위로 띄엄띄엄 오므로 스스로 흐르면서 천천히 맞춘다. 곡이 바뀌거나 되감기면 바로 옮긴다
	beat += step
	if not is_nan(heard):
		var off: float = heard - beat
		beat = heard if absf(off) > 0.5 else beat + off * minf(delta * 8.0, 1.0)
	pulse = pow(1.0 - fposmod(beat, 1.0), 3.0) * depth
	highway.sync_beats(_beats, BEAT_LEN, pulse)
	stage.sync(_beats * BEAT_LEN, BEAT_LEN * 4.0, pulse)
