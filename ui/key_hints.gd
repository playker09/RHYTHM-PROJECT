class_name KeyHints
extends HBoxContainer
## 화면 아래의 조작 안내. 평소에는 키캡, 컨트롤러 모드에서는 버튼과 노브 그림. 설정에서 모드를 바꾸면 바로 바뀐다.
## 만들 때는 Ui.hints 를 쓴다.

var _keys: Array = []                # [["Enter", "시작"], ...]
var _pad: Array = []                 # [["1", "위"], ...]. 왼쪽 버튼부터 1 2 3 4 를 다 적고, 안 쓰는 버튼은 설명을 "" 로. 비어 있으면 늘 키캡

func _init(keys: Array, pad: Array) -> void:
	_keys = keys
	_pad = pad
	grow_vertical = Control.GROW_DIRECTION_BEGIN      # 두 줄이 되면 위로 자란다
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	Settings.controller_changed.connect(_fill)
	_fill()

func _fill() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var pad: bool = Settings.controller and not _pad.is_empty()
	add_theme_constant_override("separation", 20 if pad else 22)
	size_flags_vertical = Control.SIZE_SHRINK_END if pad else Control.SIZE_SHRINK_CENTER      # 두 줄이면 옆 버튼과 아래를 맞춘다
	# 위(1)와 아래(4)는 하는 일 그대로 위아래로 쌓고, 나머지는 그 옆 가운데 높이에 놓는다
	var updown: VBoxContainer = Ui.vbox(4) if pad else null
	if pad:
		add_child(updown)
	for p: Array in (_pad if pad else _keys):
		var one := Ui.hbox(8)
		var text: String = String(p[1])
		if pad:
			one.add_child(PadCap.new(String(p[0]), text != ""))
		else:
			# "1 2"처럼 띄어 쓴 키는 키캡을 따로 그린다
			var caps := Ui.hbox(4)
			for key in String(p[0]).split(" ", false):
				caps.add_child(_key_cap(key))
			one.add_child(caps)
		if text != "":
			one.add_child(Ui.t(text, 14 if pad else 13, Ui.TEXT_2))
		one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		(updown if pad and String(p[0]) in ["1", "4"] else self).add_child(one)

func _key_cap(key: String) -> PanelContainer:
	var cap := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.07)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 1.0
	cap.add_theme_stylebox_override("panel", sb)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_child(Ui.d(key, 13, Ui.TEXT, 600))
	return cap
