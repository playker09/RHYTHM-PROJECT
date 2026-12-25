class_name FieldTears
extends RefCounted
## 지직거리는 Field(NoteData.noise)의 찢어진 모양 계산. 상태 없음, 판정과 무관.
## 모양 2(sample): 필드를 길이가 제각각인 조각으로 잘라, 박자마다 몇 개를 옆으로 밀었다가 돌려놓는다. 패턴 툴 core.js 의 fieldTears 와 같은 식이다.
## 모양 1(sample_1): 박자와 상관없이 잘게 떨린다. core.js 의 fieldTears1 과 같은 식이다.

const CELL_MS := 30.0                    # 가장 짧은 조각
const BLOCK := 4                         # 이만큼을 한 덩이로 보고 CUTS 중 하나로 자른다
const CUTS: Array[Array] = [[4], [3, 1], [1, 3], [2, 2], [2, 1, 1], [1, 2, 1]]
const REACH := 0.3                       # 세기 1 에서 조각이 밀리는 최대 거리 (0~1 좌표)
const REST := 0.3                        # 박과 박 사이에도 남는 세기

const SLICE_MS := 20.0                   # 모양 1: 조각 하나의 길이
const REFRESH_MS := 70.0                 # 모양 1: 모양이 바뀌는 간격 (너무 짧으면 번쩍거린다)
const REACH_1 := 0.32                    # 모양 1: 세기 1 에서 가장자리가 밀리는 최대 거리

## [시작 ms, 끝 ms, 시작 왼쪽, 시작 오른쪽, 끝 왼쪽, 끝 오른쪽(0~1 좌표), 밀린 거리, 조각 안에서의 시작/끝 위치(0~1), 새어 나온 빛줄기 길이]
## pulse = GlitchPulse.at() (몇 번째, 세기)
static func sample(note: NoteData, t0: float, t1: float, pulse: Vector3) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	var tick: float = pulse.x
	var power: float = note.noise * maxf(pulse.y, REST)
	var span: float = CELL_MS * BLOCK
	for b in range(int(floorf((t0 - note.time) / span)), int(ceilf((t1 - note.time) / span))):
		var k: int = b * BLOCK
		for n: int in CUTS[int(GlitchPulse.noise(b, tick, 1.0) * CUTS.size())]:
			var from: float = note.time + k * CELL_MS
			var to: float = from + n * CELL_MS
			var id: float = k
			k += n
			if minf(to, t1) <= maxf(from, t0):
				continue
			var luck: float = GlitchPulse.noise(id, tick, 2.0)
			if luck < 0.1 * note.noise:
				continue                                     # 빠진 조각
			var shift: float = 0.0
			var grow: float = 0.0
			var streak: float = 0.0
			if luck < 0.25 + 0.6 * note.noise:
				shift = (0.25 + 0.75 * GlitchPulse.noise(id, tick, 4.0)) * REACH * power
				if n == 1:                                   # 얇은 조각은 더 멀리 튀고 넓어지며 빛줄기가 새어 나온다
					grow = GlitchPulse.noise(id, tick, 5.0) * 0.12 * power
					shift *= 1.35
					streak = (0.3 + 0.7 * GlitchPulse.noise(id, tick, 6.0)) * 0.45 * power
				if GlitchPulse.noise(id, tick, 3.0) < 0.5:
					shift = -shift
			_add(out, note, maxf(from, t0), minf(to, t1), from, to, shift, grow, streak)
	return out

## 조각 하나. 안에 키프레임이 있으면 거기서 꺾이도록 나눠 넣는다
static func _add(out: Array[PackedFloat32Array], note: NoteData, a: float, b: float, from: float, to: float, shift: float, grow: float, streak: float) -> void:
	var t: float = a
	for i in note.keys.size() + 1:
		var next: float = float(note.keys[i]["time"]) if i < note.keys.size() else b
		if next <= t or next > b:
			continue
		var p: Dictionary = JudgeLogic.field_interp(note.keys, t)
		var q: Dictionary = JudgeLogic.field_interp(note.keys, next)
		var hp: float = float(p["width"]) * 0.5 + grow
		var hq: float = float(q["width"]) * 0.5 + grow
		var cp: float = float(p["center"]) + shift
		var cq: float = float(q["center"]) + shift
		out.append(PackedFloat32Array([t, next, cp - hp, cp + hp, cq - hq, cq + hq, shift, (t - from) / (to - from), (next - from) / (to - from), streak]))
		t = next

## 모양 1: [시작 ms, 끝 ms, 시작 왼쪽, 시작 오른쪽, 끝 왼쪽, 끝 오른쪽](0~1 좌표). 찢어진 조각은 옆으로 밀리거나 아예 빠진다.
static func sample_1(note: NoteData, t0: float, t1: float, now: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for i in range(int(floorf((t0 - note.time) / SLICE_MS)), int(ceilf((t1 - note.time) / SLICE_MS))):
		var a: float = maxf(t0, note.time + i * SLICE_MS)
		var b: float = minf(t1, note.time + (i + 1) * SLICE_MS)
		if b <= a:
			continue
		var k: float = i - (1 if GlitchPulse.noise(i, 0.0, 1.0) < 0.4 else 0)     # 앞 조각과 같이 움직여 길이가 들쭉날쭉해진다
		var step: float = floorf(now / REFRESH_MS + GlitchPulse.noise(k, 0.0, 2.0))
		var luck: float = GlitchPulse.noise(k, step, 3.0)
		if luck < 0.12 * note.noise:
			continue
		if luck > 0.3 + 0.45 * note.noise:                              # 멀쩡한 조각
			var p: Dictionary = JudgeLogic.field_interp(note.keys, a)
			var q: Dictionary = JudgeLogic.field_interp(note.keys, b)
			out.append(PackedFloat32Array([a, b, p["center"] - p["width"] * 0.5, p["center"] + p["width"] * 0.5, q["center"] - q["width"] * 0.5, q["center"] + q["width"] * 0.5]))
			continue
		var at: Dictionary = JudgeLogic.field_interp(note.keys, (a + b) * 0.5)
		var reach: float = REACH_1 * note.noise * (1.0 if GlitchPulse.noise(k, step, 4.0) > 0.75 else 0.4)
		var half: float = float(at["width"]) * 0.5
		var l: float = float(at["center"]) - half + (GlitchPulse.noise(k, step, 5.0) * 2.0 - 1.2) * reach
		var r: float = maxf(l + 0.03, float(at["center"]) + half - (GlitchPulse.noise(k, step, 6.0) * 2.0 - 1.2) * reach)
		out.append(PackedFloat32Array([a, b, l, r, l, r]))
	return out
