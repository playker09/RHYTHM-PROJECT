class_name SoftShade
extends TextureRect
## 3D 무대 위 글자가 읽히도록 뒤에 까는 어두운 그늘. 가장자리가 없어서 상자로 보이지 않는다.
## linear = false: 가운데가 진한 타원 / true: 왼쪽(또는 flip 이면 오른쪽)이 진하고 반대쪽으로 사라진다.
## hold = 진한 채로 이어지는 폭의 비율 (글자가 넓게 놓인 곳. 0 이면 바로 옅어지기 시작한다)

func _init(strength: float = 0.7, linear: bool = false, flip: bool = false, hold: float = 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g.offsets = PackedFloat32Array([0.0, maxf(hold, 0.45), 1.0])
	var ink := Color(0.012, 0.01, 0.03)
	g.colors = PackedColorArray([Color(ink, strength), Color(ink, strength * (0.6 if hold <= 0.0 else 0.92)), Color(ink, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 4 if linear else 256
	if linear:
		t.fill_from = Vector2(1.0, 0.0) if flip else Vector2.ZERO
		t.fill_to = Vector2.ZERO if flip else Vector2(1.0, 0.0)
	else:
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
	texture = t

## 화면 아래에서 위로 옅어지는 그늘
static func from_bottom(strength: float) -> SoftShade:
	var s := SoftShade.new(strength, true)
	var t := s.texture as GradientTexture2D
	t.width = 4
	t.height = 256
	t.fill_from = Vector2(0.0, 1.0)
	t.fill_to = Vector2.ZERO
	return s
