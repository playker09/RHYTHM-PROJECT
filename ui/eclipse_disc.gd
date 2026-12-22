class_name EclipseDisc
extends Control
## 메뉴 뒤 3D 무대의 일식 원반 위에 겹쳐 놓는 둥근 창. 화면마다 가장 중요한 것(재킷, 값, 등급)을 여기에 담는다.
## swap() 으로 내용을 바꾸면 그림자가 원반을 지나가며 식(蝕)처럼 가렸다가 드러난다.

const INSET := 0.985                 # 무대의 밝은 테두리가 보이도록 원반보다 조금 작게
const PASS := 2.15                   # 그림자가 완전히 비켜나는 거리 (반지름의 배수)

var content: Control                 # 여기에 넣은 것은 원 안에서만 보인다
var radius: float = 0.0              # 원반 반지름 (px)
var center: Vector2 = Vector2.ZERO   # 원반 중심 (화면 px)

var _mask: _Circle
var _shadow: _Circle
var _tween: Tween
var _pass: float = PASS:
	set(v):
		_pass = v
		_place_shadow()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask = _Circle.new()
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	Ui.place(_mask, 0.0, 0.0, 1.0, 1.0)
	add_child(_mask)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(content, 0.0, 0.0, 1.0, 1.0)
	_mask.add_child(content)
	_shadow = _Circle.new()
	_mask.add_child(_shadow)

## 무대의 일식 자리(Stage.eclipse_rect())에 맞춘다. 매 프레임 호출.
func follow(r: Rect2) -> void:
	center = r.get_center()
	radius = r.size.y * 0.5
	size = r.size * INSET
	position = center - size * 0.5
	_place_shadow()

func _place_shadow() -> void:
	_shadow.size = size
	_shadow.position = Vector2(size.x * 0.5 * _pass, 0.0)
	_shadow.visible = absf(_pass) < PASS

## 내용 바꾸기. fill 은 content 가 비워진 뒤 불린다.
func swap(fill: Callable, animated: bool = true) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animated:
		_refill(fill)
		_pass = PASS
		return
	if absf(_pass) >= PASS:
		_pass = -PASS
	_tween = create_tween()
	_tween.tween_property(self, "_pass", 0.0, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_refill.bind(fill))
	_tween.tween_property(self, "_pass", PASS, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _refill(fill: Callable) -> void:
	for c in content.get_children():
		c.queue_free()
	fill.call()

class _Circle extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
	func _draw() -> void:
		draw_set_transform(size * 0.5, 0.0, Vector2(size.x / maxf(size.y, 1.0), 1.0))      # 타원
		draw_circle(Vector2.ZERO, size.y * 0.5, Color(0.004, 0.003, 0.008), true, -1.0, true)
