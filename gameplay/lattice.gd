class_name Lattice
extends RefCounted
## atmosphere.gdshaderinc 의 난수표. 셰이더의 atmo_hash 와 같은 값을 정수 좌표 256 x 256 칸에 미리 계산해 둔다.
## 픽셀마다 난수 네 개를 계산하던 것을 텍스처 한 번 읽기로 바꾼다 (내장 그래픽에서 차이가 크다).

const SIZE := 256                    # atmosphere.gdshaderinc 의 LATTICE_SIZE 와 같은 값
const LOW := -45                     # 표가 담는 좌표: LOW ~ LOW + SIZE - 1. 이 밖은 되풀이된다

static var _tex: ImageTexture

static func texture() -> ImageTexture:
	if _tex == null:
		_tex = ImageTexture.create_from_image(_bake())
	return _tex

static func _bake() -> Image:
	var data := PackedFloat32Array()
	data.resize(SIZE * SIZE)
	for y in range(LOW, LOW + SIZE):
		var hy: int = ((y & 0xFFFFFFFF) * 3812015801) & 0xFFFFFFFF
		var row: int = posmod(y, SIZE) * SIZE
		for x in range(LOW, LOW + SIZE):
			var h: int = (((x & 0xFFFFFFFF) * 1597334677) & 0xFFFFFFFF) ^ hy
			h = ((h ^ (h >> 15)) * 2246822519) & 0xFFFFFFFF
			h = ((h ^ (h >> 13)) * 3266489917) & 0xFFFFFFFF
			data[row + posmod(x, SIZE)] = float((h ^ (h >> 16)) >> 8) / 16777215.0
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, data.to_byte_array())
	img.convert(Image.FORMAT_RH)
	return img
