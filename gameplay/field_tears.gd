class_name FieldTears
extends RefCounted
## 지직거리는 Field(NoteData.noise)의 찢어진 모양 계산. 상태 없음, 판정과 무관.

const SLICE_MS := 20.0                   # 찢어진 조각 하나의 길이
const REFRESH_MS := 70.0           # 모양이 바뀌는 간격 (너무 짧으면 번쩍거린다)
const REACH := 0.32                # 세기 1 에서 가장자리가 밀리는 최대 거리 (0~1 좌표)

## 지직거리는 필드를 이루는 조각들: [시작 ms, 끝 ms, 시작 왼쪽, 시작 오른쪽, 끝 왼쪽, 끝 오른쪽](0~1 좌표).
## 찢어진 조각은 옆으로 밀리거나 아예 빠진다. 곡 시간으로만 정해져서 멈추면 같이 멈춘다.
## 패턴 툴 core.js 의 fieldTears 와 같은 식이다.
static func sample(note: NoteData, t0: float, t1: float, now: float) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for i in range(int(floorf((t0 - note.time) / SLICE_MS)), int(ceilf((t1 - note.time) / SLICE_MS))):
		var a: float = maxf(t0, note.time + i * SLICE_MS)
		var b: float = minf(t1, note.time + (i + 1) * SLICE_MS)
		if b <= a:
			continue
		var k: float = i - (1 if _hash(i, 0.0, 1.0) < 0.4 else 0)     # 앞 조각과 같이 움직여 길이가 들쭉날쭉해진다
		var step: float = floorf(now / REFRESH_MS + _hash(k, 0.0, 2.0))
		var luck: float = _hash(k, step, 3.0)
		if luck < 0.12 * note.noise:
			continue
		if luck > 0.3 + 0.45 * note.noise:                              # 멀쩡한 조각
			var p: Dictionary = JudgeLogic.field_interp(note.keys, a)
			var q: Dictionary = JudgeLogic.field_interp(note.keys, b)
			out.append(PackedFloat32Array([a, b, p["center"] - p["width"] * 0.5, p["center"] + p["width"] * 0.5, q["center"] - q["width"] * 0.5, q["center"] + q["width"] * 0.5]))
			continue
		var at: Dictionary = JudgeLogic.field_interp(note.keys, (a + b) * 0.5)
		var reach: float = REACH * note.noise * (1.0 if _hash(k, step, 4.0) > 0.75 else 0.4)
		var half: float = float(at["width"]) * 0.5
		var l: float = float(at["center"]) - half + (_hash(k, step, 5.0) * 2.0 - 1.2) * reach
		var r: float = maxf(l + 0.03, float(at["center"]) + half - (_hash(k, step, 6.0) * 2.0 - 1.2) * reach)
		out.append(PackedFloat32Array([a, b, l, r, l, r]))
	return out

static func _hash(a: float, b: float, c: float) -> float:
	var v: float = sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
	return v - floorf(v)
