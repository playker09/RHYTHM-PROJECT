class_name SongSpectrum
extends Node
## 재생 중인 곡의 소리 크기를 낮은 소리부터 높은 소리까지 BARS 칸으로 나눠 준다(일식 빛살의 길이용, 판정과 무관).
## 곡만 분석하도록 전용 버스를 쓴다 -> 타격음에는 반응하지 않는다. 지금까지의 최고 크기를 기준으로 맞추므로 곡의 음량이 달라도 비슷하게 움직인다.

const BUS := &"Song"
const BARS := 28                     # atmosphere_map.gdshader 의 SPECTRUM_BARS 와 같은 값
const LOW_HZ := 45.0
const HIGH_HZ := 11000.0
const RANGE_DB := 34.0               # 기준보다 이만큼 작으면 0
const RISE := 11.0                   # 커질 때 따라가는 빠르기
const FALL := 1.3                    # 줄어드는 속도 (1초에)
const FLOOR_DB := -55.0              # 이보다 조용한 소리에는 기준을 낮추지 않는다

var levels := PackedFloat32Array()   # 0~1
var _peak_db: float = -30.0

func _init() -> void:
	levels.resize(BARS)
	ensure_bus()

static func ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	var i: int = AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, &"Master")
	var fx := AudioEffectSpectrumAnalyzer.new()
	fx.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
	AudioServer.add_bus_effect(i, fx)

func _process(delta: float) -> void:
	var an := AudioServer.get_bus_effect_instance(AudioServer.get_bus_index(BUS), 0) as AudioEffectSpectrumAnalyzerInstance
	if an == null:
		return
	var raw := PackedFloat32Array()
	raw.resize(BARS)
	var top: float = -200.0
	for i in BARS:
		var f0: float = LOW_HZ * pow(HIGH_HZ / LOW_HZ, float(i) / BARS)
		var f1: float = LOW_HZ * pow(HIGH_HZ / LOW_HZ, float(i + 1) / BARS)
		var m: Vector2 = an.get_magnitude_for_frequency_range(f0, f1)
		# 높은 소리는 원래 작으므로 옥타브마다 조금 올려 준다
		raw[i] = linear_to_db(maxf((m.x + m.y) * 0.5, 0.000001)) + 2.5 * log(f0 / LOW_HZ) / log(2.0)
		top = maxf(top, raw[i])
	_peak_db = maxf(maxf(_peak_db - 2.0 * delta, top), FLOOR_DB)
	for i in BARS:
		var v: float = pow(clampf((raw[i] - _peak_db) / RANGE_DB + 1.0, 0.0, 1.0), 1.6)
		if v > levels[i]:
			levels[i] = lerpf(levels[i], v, 1.0 - exp(-RISE * delta))      # 빛이 튀지 않고 뻗어 나가게
		else:
			levels[i] = maxf(v, levels[i] - FALL * delta)
