class_name Conductor
extends Node
## 곡 시간 관리. delta 누적을 쓰지 않고 오디오 서버 기준으로 계산한다.
## lead_in 이 있으면 오디오가 시작되기 전까지 실시계(Time.get_ticks_usec)로 곡 시간을 음수 -> 0 으로 흘린다.

signal finished

const HOLD_DB := -6.0              # 곡 시간을 세워 둔 동안 노래를 이만큼 줄인다
const HOLD_CATCH_MS := 50.0        # 세우자마자 풀면 다음 박을 기다리지 않고 바로 따라잡는다

var chart_offset_ms: float = 0.0   # 채보 meta.offset

var _player: AudioStreamPlayer
var _last_ms: float = 0.0
var _playing: bool = false
var _paused: bool = false
var _from_ms: float = 0.0
var _lead_ms: float = 0.0          # > 0 이면 리드인 중
var _lead_start_us: int = 0
var _pause_us: int = 0
var _ended: bool = false           # 오디오가 끝났다. 곡 시간은 실시계로 계속 간다
var _end_ms: float = 0.0           # 끝난 순간의 곡 시간
var _end_us: int = 0
var _loop_ms: float = 0.0          # > 0 이면 곡의 앞부분 이만큼을 이음매 없이 되풀이한다. 곡 시간은 계속 앞으로 간다
var _loops: int = 0
var _holding: bool = false
var _free_at: float = NAN          # 세워 둔 것을 풀 때 (소리의 곡 시간)
var _skip_ms: float = 0.0          # 세워 둔 동안 소리만 흘러간 시간의 합
var _pos_ms: float = 0.0           # 되풀이를 알아채기 위한 지난 재생 위치
var _draw := DrawClock.new()
var _draw_frame: int = -1

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(_on_finished)

## 곡을 내보낼 오디오 버스 (기본 Master)
func set_bus(bus: StringName) -> void:
	_player.bus = bus

## 곡의 앞부분 ms 만큼을 계속 되풀이하게 한다 (튜토리얼). WAV 만 된다. 소리 자원은 다른 화면과 같이 쓰므로 복사본을 돌려준다
func looped(stream: AudioStream, ms: float) -> AudioStream:
	var wav: AudioStreamWAV = stream.duplicate() as AudioStreamWAV
	if wav == null:
		return stream
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = roundi(ms / 1000.0 * wav.mix_rate)
	_loop_ms = ms
	return wav

func play(stream: AudioStream, from_ms: float = 0.0, lead_in_ms: float = 0.0) -> void:
	_player.stream = stream
	_from_ms = from_ms
	_playing = true
	_paused = false
	_ended = false
	if lead_in_ms > 0.0:
		_lead_ms = lead_in_ms
		_lead_start_us = Time.get_ticks_usec()
		_last_ms = from_ms - lead_in_ms - 1000.0
	else:
		_lead_ms = 0.0
		_last_ms = from_ms
		_player.play(from_ms / 1000.0)
	_draw.step(Time.get_ticks_usec() / 1000.0, _raw_ms())

func stop() -> void:
	_playing = false
	_lead_ms = 0.0
	_player.stop()

func _process(_delta: float) -> void:
	# 리드인이 끝나는 순간 오디오를 시작한다. 지난 만큼은 건너뛰어 시계와 맞춘다.
	if _playing and not _paused and _lead_ms > 0.0:
		var t: float = _lead_clock_ms()
		if t >= _from_ms:
			_lead_ms = 0.0
			_player.play(t / 1000.0)

## 일시정지. 곡 시간은 멈춘 값으로 고정된다.
func pause() -> void:
	if not _playing or _paused:
		return
	get_song_time_ms()
	_paused = true
	_pause_us = Time.get_ticks_usec()
	_player.stream_paused = true

## 소리는 계속 흐르고 곡 시간만 ms 에 세워 둔다 (튜토리얼이 노트를 판정선 위에 세우고 기다릴 때).
## 프레임이 끊겨 이미 지나쳤어도 정확히 ms 로 돌아온다. 매 프레임 불러도 된다.
func hold_at(ms: float) -> void:
	if _holding:
		return
	_holding = true
	_free_at = NAN
	_last_ms = ms
	_draw.shown_ms = ms
	_draw_frame = Engine.get_process_frames()
	_fade_to(HOLD_DB)

## 다시 흐르게 한다. 노트와 소리의 박이 어긋나지 않게 소리가 다음 박에 닿는 순간에 이어지므로, 풀릴 때까지 매 프레임 부른다.
func let_go(beat_ms: float) -> void:
	if not _holding or _paused:
		return
	var heard: float = _raw_ms()
	if is_nan(_free_at):
		_free_at = _last_ms + maxf(ceilf((heard - _last_ms - HOLD_CATCH_MS) / beat_ms), 0.0) * beat_ms
	if heard < _free_at:
		return
	_holding = false
	_skip_ms += _free_at - _last_ms
	_draw.resume(Time.get_ticks_usec() / 1000.0)
	_fade_to(0.0)

func is_holding() -> bool:
	return _holding

## 지금 들리는 소리의 곡 시간. 세워 둔 동안에도 흐른다 (배경의 맥동용)
func heard_ms() -> float:
	return _raw_ms() if _holding and not _paused else get_draw_time_ms()

func _fade_to(db: float) -> void:
	create_tween().tween_property(_player, "volume_db", db, 0.25)

## 재개. 오프셋이 바뀌었을 수 있으므로 단조 보정 기준을 새로 잡는다.
func resume() -> void:
	if not _paused:
		return
	_paused = false
	_lead_start_us += Time.get_ticks_usec() - _pause_us
	_end_us += Time.get_ticks_usec() - _pause_us
	_player.stream_paused = false
	if _holding:
		return
	_last_ms = _raw_ms()
	_draw.resume(Time.get_ticks_usec() / 1000.0)

## 화면이 넘어갈 때 곡 소리를 줄인다. 곡 시간은 그대로 흐른다.
func fade_out(sec: float) -> void:
	create_tween().tween_property(_player, "volume_db", -40.0, sec)

func is_paused() -> bool:
	return _paused

func is_playing() -> bool:
	return _playing

## 오디오가 아직 시작되지 않았는가 (카운트다운 중)
func in_lead_in() -> bool:
	return _playing and _lead_ms > 0.0

## 현재 곡 시간(ms). 전역 오프셋이 반영된 값. Field 를 판정한다.
func get_song_time_ms() -> float:
	if not _playing or _paused or _holding:
		return _last_ms
	# mix 경계에서 값이 살짝 뒤로 튀는 것을 방지 (단조 증가)
	_last_ms = maxf(_last_ms, _raw_ms())
	return _last_ms

## 탭/긴 노트/Flick 을 판정하는 곡 시간(ms). 고른 시계를 지금 이 순간으로 읽고, 소리가 늦게 들리는 만큼 뒤로 물린다.
func get_lane_time_ms() -> float:
	var t: float = _draw.at(Time.get_ticks_usec() / 1000.0) if _playing and not _paused and not _holding else get_draw_time_ms()
	return t - GameConst.LANE_LATE_MS

## 화면에 그릴 때 쓰는 곡 시간(ms). 같은 프레임 안에서는 늘 같은 값이다. 판정에는 쓰지 않는다.
func get_draw_time_ms() -> float:
	if not _playing:
		return _last_ms
	var frame: int = Engine.get_process_frames()
	if not _paused and not _holding and frame != _draw_frame:
		_draw_frame = frame
		_draw.step(Time.get_ticks_usec() / 1000.0, _raw_ms())
	return _draw.shown_ms

func _lead_clock_ms() -> float:
	return _from_ms - _lead_ms + float(Time.get_ticks_usec() - _lead_start_us) / 1000.0

func _raw_ms() -> float:
	if _ended:
		return _end_ms + float(Time.get_ticks_usec() - _end_us) / 1000.0
	var offset: float = Settings.offset_ms + chart_offset_ms
	if _lead_ms > 0.0:
		return _lead_clock_ms() + offset
	if not _player.playing:
		return _last_ms      # 노래가 끝나고 finished 신호가 오기 전 한 프레임은 재생 위치가 0 으로 돌아가 있다 (그대로 쓰면 화면이 튄다)
	var pos: float = _player.get_playback_position()
	if _loop_ms > 0.0:
		if pos * 1000.0 < _pos_ms - _loop_ms * 0.5:
			_loops += 1
		_pos_ms = pos * 1000.0
	var t: float = pos + _loops * _loop_ms / 1000.0 \
		+ AudioServer.get_time_since_last_mix() \
		- AudioServer.get_output_latency()
	return t * 1000.0 + offset - _skip_ms

## 마지막 노트나 결과 화면이 오디오보다 늦을 수 있으므로 시계는 멈추지 않는다
func _on_finished() -> void:
	_ended = true
	_end_ms = _last_ms
	_end_us = Time.get_ticks_usec()
	finished.emit()
