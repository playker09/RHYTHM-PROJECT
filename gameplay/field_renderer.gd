class_name FieldRenderer
extends Node
## 보이는 Field 노트에 FieldView를 배정한다. 뷰는 재사용한다.

var time_fn: Callable
var timing: TimingMap                # 지직거리는 필드가 박자를 타게

var _fields: Array[NoteData] = []
var _first: int = 0
var _controller: FieldController
var _parent: Node3D
var _views: Dictionary = {}          # NoteData -> FieldView
var _free: Array[FieldView] = []

func setup(chart: ChartData, parent: Node3D, controller: FieldController) -> void:
	timing = chart.timing
	_parent = parent
	_controller = controller
	add_notes(chart.notes)

func add_notes(notes: Array[NoteData]) -> void:
	for n in notes:
		if n.type == NoteData.Type.FIELD:
			_fields.append(n)

## 첫 Field 가 나타나는 순간 끊기지 않게, 화면이 와이프에 가려진 동안 뷰를 만들어 한 번 그려 둔다. notes = 앞으로 나올 노트
func warm_up(notes: Array[NoteData]) -> void:
	var n: NoteData = null
	for f in notes:
		if f.type == NoteData.Type.FIELD and (n == null or f.noise > 0.0):
			n = f
			if f.noise > 0.0:                # 지직거리는 필드는 쓰는 셰이더가 하나 더 많다
				break
	if n == null:
		return
	var v: FieldView = _acquire()
	v.draw(n, n.time, GameConst.SCROLL_UNITS_PER_SEC / 1000.0, 2000.0, false)
	await get_tree().process_frame
	await get_tree().process_frame
	v.visible = false
	_free.append(v)

func _process(_delta: float) -> void:
	var now: float = time_fn.call()
	var speed: float = GameConst.SCROLL_UNITS_PER_SEC * Settings.hispeed / 1000.0
	var lookahead: float = GameConst.VIEW_DEPTH / speed
	var beat: Vector2 = timing.beat_in_segment(now)
	var pulse: Vector3 = GlitchPulse.at(beat.x, beat.y)
	while _first < _fields.size() and _fields[_first].end_time < now:
		_release(_fields[_first])
		_first += 1
	for i in range(_first, _fields.size()):
		var n: NoteData = _fields[i]
		if n.time - now > lookahead:
			for far: NoteData in _views.keys():      # 배속을 올려 다시 멀어진 뷰가 제자리에 얼어붙지 않게
				if far.time - now > lookahead:
					_release(far)
			break                     # 시간순 정렬이므로 이후는 모두 아직 먼 노트
		var view: FieldView = _views.get(n) as FieldView
		if view == null:
			view = _acquire()
			_views[n] = view
		var active: bool = n.time <= now
		view.draw(n, now, speed, lookahead, active and _controller.is_outside, pulse)

func _acquire() -> FieldView:
	var v: FieldView = _free.pop_back() if not _free.is_empty() else _make()
	v.visible = true
	return v

func _make() -> FieldView:
	var v := FieldView.new()
	_parent.add_child(v)
	return v

func _release(n: NoteData) -> void:
	var v: FieldView = _views.get(n)
	if v == null:
		return
	v.visible = false
	_views.erase(n)
	_free.append(v)
