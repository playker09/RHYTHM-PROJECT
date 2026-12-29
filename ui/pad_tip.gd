class_name PadTip
extends Control
## 곡 선택: 어려운 난이도를 골랐을 때 조용히 뜨는 "컨트롤러 권장". 경고가 아니라 귀띔이라 상자, 경고색, 깜빡임을 쓰지 않는다.
## 그림 = 컨트롤러가 하는 일 그대로: 위는 노브로 오가는 공중 커서, 아래는 차례로 눌리는 버튼 네 개. 둘 다 듣고 있는 곡의 박자를 탄다(sync): 버튼은 한 박에 하나, 커서는 마디마다 한쪽 끝.

const LEVEL := 10                    # 이 레벨부터 권한다
const ICON_W := 58.0
const H := 40.0
const CELL := 12.0

var _on: bool = false
var _beat: float = 0.0               # 지금 박 번호 (4의 배수 = 마디 첫 박)
var _tween: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(ICON_W + 220.0, H)
	modulate.a = 0.0
	var words := Ui.vbox(2)
	words.position = Vector2(ICON_W + 16.0, -5.0)
	words.add_child(Ui.t("컨트롤러 권장", 16, Ui.TEXT, 600))
	words.add_child(Ui.t("버튼과 노브로 치면 더 수월합니다", 13, Ui.TEXT_2))
	add_child(words)

func show_for(level: int) -> void:
	var on: bool = level >= LEVEL
	if on == _on:
		return
	_on = on
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0 if on else 0.0, 0.45 if on else 0.12)

## 매 프레임: beat = 화면의 박 번호 (MenuWorld.beat)
func sync(beat: float) -> void:
	_beat = beat
	if modulate.a > 0.0:
		queue_redraw()

func _draw() -> void:
	# 공중 선과 커서
	var y: float = 9.0
	var mid: float = ICON_W * 0.5
	var line := Color(Ui.PRESSED, 0.7)
	draw_line(Vector2(0.0, y), Vector2(ICON_W, y), line, 1.2, true)
	for x: float in [0.0, ICON_W]:
		draw_line(Vector2(x, y - 4.0), Vector2(x, y + 4.0), line, 1.2, true)
	var c := Vector2(mid - cos(_beat * PI / 4.0) * (mid - 6.0), y)
	Ui.smooth_poly(self, PackedVector2Array([c + Vector2(0.0, -6.0), c + Vector2(6.0, 0.0), c + Vector2(0.0, 6.0), c + Vector2(-6.0, 0.0)]), PackedColorArray([Color.WHITE]))
	# 버튼 네 개
	var gap: float = (ICON_W - CELL * 4.0) / 3.0
	for i in 4:
		var press: float = clampf(1.0 - fposmod(_beat - i, 4.0) / 1.4, 0.0, 1.0)
		var r := Rect2(i * (CELL + gap), 23.0, CELL, CELL)
		draw_rect(r, Color(Ui.PRESSED, 0.34 + 0.66 * press))
