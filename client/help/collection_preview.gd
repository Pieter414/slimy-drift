extends Control
## One turntable or one course at a time. Reuse the showroom's camera and
## meshes and cache the simplified route between animation frames.
const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")
const GOLD := Color("ffd95a")
const INK := Color("23183f")
const MINT := Color("62f9c5")
const PINK := Color("ff859f")
const SKY := Color("a8caff")
const LABELS := ["Speed", "Launch", "Steering", "Grip", "Mass"]
const STATS := ["speed", "accel", "turn", "grip", "mass"]
var _heading := UI.STYLE.get_font("font", "Heading")
var _turntable: Control
var _image := TextureRect.new()
var _route := PackedVector2Array()
var _gates := PackedVector2Array()
var _ramps := PackedVector2Array()
var _model: Dictionary
var _cursor := 0.
var _paused := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_image.size = Vector2(270., 172.)
	_image.position = Vector2(8., 8.)
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_image)
	visibility_changed.connect(_sync)
	_sync()


func _sync() -> void:
	var active := is_visible_in_tree() and not _paused
	set_process(active and _model.is_empty())
	if _turntable:
		_turntable.set_process(active and not _model.is_empty())


func pause(value: bool) -> void:
	_paused = value
	_sync()


func select(key: String) -> void:
	var id := key.get_slice("/", 1)
	_cursor = 0.
	_model = Data.cars[id] if key.begins_with("car/") else {}
	_image.texture = null
	_image.visible = _model.is_empty()
	if _turntable:
		_turntable.visible = not _model.is_empty()
	if _model.is_empty():
		_image.texture = Data.preview(id)
		_trace(Data.tracks[id])
	else:
		if not _turntable:
			_turntable = load("res://client/ui/showroom.gd").new()
			_turntable.position = Vector2(2., 1.)
			_turntable.size = Vector2(249., 186.)
			add_child(_turntable)
		_turntable.display(true, {"car": id, "paint": int(_model.paint)})
	_sync()
	queue_redraw()


func _trace(course: Dictionary) -> void:
	_route.clear()
	_gates.clear()
	_ramps.clear()
	var path: PackedVector2Array = course.path
	var area := Rect2(path[0], Vector2.ZERO)
	for p in path:
		area = area.expand(p)
	var zoom := minf(152. / area.size.x, 129. / area.size.y)
	var offset := Vector2(372, 81) - area.get_center() * zoom
	for i in range(0, path.size(), maxi(1, path.size() / 200)):
		_route.append(path[i] * zoom + offset)
	_route.append(_route[0])
	for i in 8:
		_gates.append(path[i * path.size() / 8] * zoom + offset)
	for lip in course.ramps:
		_ramps.append(path[int(lip)] * zoom + offset)


func _process(delta: float) -> void:
	_cursor = fmod(_cursor + delta * .075, 1.)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if not _model.is_empty():
		_stats()
	elif _route.size() > 1:
		draw_polyline(_route, Color("6756aa"), 5., true)
		draw_polyline(_route, Color.WHITE, 1.8, true)
		for v in _gates:
			draw_circle(v, 3.7, MINT, true, -1, true)
		for v in _ramps:
			draw_circle(v, 3.7, PINK, true, -1, true)
		var step := _cursor * (_route.size() - 1)
		var pos := _route[int(step)].lerp(_route[int(step) + 1], fmod(step, 1.))
		draw_circle(pos, 7., INK, true, -1, true)
		draw_circle(pos, 5., GOLD, true, -1, true)
		draw_string(_heading, Vector2(302, 173), "● Ring", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MINT)
		draw_string(_heading, Vector2(378, 173), "● Ramp", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PINK)


func _stats() -> void:
	var values := ["%d km/h" % roundi(_model.speed * 3.6), "%.2f m/s²" % _model.accel,
		"%.2f" % _model.turn, "%.2f" % _model.grip, "%d kg" % roundi(_model.mass * 1000.)]
	for i in STATS.size():
		var y := 24. + i * 34.
		var ratio: float = _model[STATS[i]] / Data.maxima[STATS[i]]
		draw_string(_heading, Vector2(256., y), LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SKY)
		draw_string(_heading, Vector2(361., y), values[i], HORIZONTAL_ALIGNMENT_RIGHT, 87, 15, Color.WHITE)
		draw_rect(Rect2(256., y + 6., 192., 4.), Color("534575"))
		draw_rect(Rect2(256., y + 6., 192. * ratio, 4.), GOLD if i == 0 else MINT)
