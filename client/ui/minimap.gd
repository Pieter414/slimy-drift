extends Node2D
## Record the route once per layout. Moving a marker only changes its transform,
## so a gyro sample or a new race time never rebuilds hundreds of line segments.
const UI := preload("res://client/ui/widgets.gd")
const STROKE := Color(UI.NIGHT, .96)
const LIGHT := Color("fdfaf0")

var _route := PackedVector2Array()
var _jumps: Array[Dictionary] = []
var _shortcuts: Array = []
var _zoom := 1.0
var _target := Node2D.new()
var _dots: Dictionary[int, Node2D] = {}
var _arrow := Node2D.new()
var _mark := Node2D.new()


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_target.draw.connect(_draw_target)
	add_child(_target)
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	_mark.hide()
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)


func layout(bounds: Rect2, path: PackedVector2Array, jumps: Array[Dictionary], shortcuts := []) -> void:
	var area := Rect2(path[0], Vector2.ZERO)
	for p in path:
		area = area.expand(p)
	_zoom = (bounds.size.x - 25.0) / maxf(area.size.x, area.size.y)
	position = bounds.get_center() - area.get_center() * _zoom
	_route.clear()
	for p in path:
		_route.append(p * _zoom)
	_route.append(_route[0])
	_jumps = jumps
	_shortcuts = shortcuts
	queue_redraw()


func clear_drivers() -> void:
	for dot in _dots.values():
		dot.queue_free()
	_dots.clear()


func sync(driver: Dictionary, cars: Array, colors: Dictionary, target_id := -1) -> void:
	# Only the assigned driver gets this hint. Keep the route and names
	# separate and move the ring by transform like the other markers.
	_mark.hide()
	if target_id < 0:
		target_id = driver.get("_mission", 0) if driver.has("_target_name") else 0
	_target.position = _route[posmod(-int(driver.gate) if driver.get("opposite", false) else int(driver.gate), 8) * ((_route.size() - 1) / 8)]
	_arrow.position = Vector2(driver.x, driver.z) * _zoom
	_arrow.rotation = -driver.yaw
	if _dots.has(driver.id):
		_dots[driver.id].hide()
	for car in cars:
		if car.id == driver.id:
			continue
		if not _dots.has(car.id):
			var dot := Node2D.new()
			dot.draw.connect(_draw_dot.bind(dot, colors[car.id]))
			add_child(dot)
			move_child(_arrow, -1)
			_dots[car.id] = dot
		var marker := _dots[car.id]
		marker.visible = car.finish_ms == 0 and not car.get("_invisible", false)
		marker.position = Vector2(car.x, car.z) * _zoom
		if car.id == target_id and marker.visible:
			_mark.position = marker.position
			_mark.show()


func _draw_mark() -> void:
	_mark.draw_arc(Vector2.ZERO, 11., 0., TAU, 16, STROKE, 6.)
	_mark.draw_arc(Vector2.ZERO, 11., 0., TAU, 16, UI.HONEY, 3.)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(i * PI * .5)
		_mark.draw_line(axis * 9., axis * 16., UI.HONEY, 3.)


func _draw() -> void:
	if _route.is_empty():
		return
	draw_polyline(_route, Color(UI.NIGHT, .26), 13.0, true)
	draw_polyline(_route, STROKE, 9.0, true)
	for cut: Dictionary in _shortcuts:
		var a := _route[int(cut.from)]
		var b := _route[int(cut.to)]
		draw_line(a, b, STROKE, 6.0, true)
		draw_dashed_line(a, b, UI.MINT, 2.8, 4.0)
	draw_polyline(_route, LIGHT, 4.0, true)
	for jump in _jumps:
		draw_line(_route[jump.lip], _route[jump.bank], UI.HONEY, 5.0, true)
		draw_circle(_route[jump.lip], 3.5, UI.HONEY)
	draw_line(_route[0] - Vector2(8, 0), _route[0] + Vector2(8, 0), UI.HONEY, 5)
	for i in 8:
		var point := _route[i * ((_route.size() - 1) / 8)]
		draw_circle(point, 3.8, STROKE)
		draw_arc(point, 2.2, 0, TAU, 20, UI.MINT, 2, true)


func _draw_target() -> void:
	_target.draw_circle(Vector2.ZERO, 10.0, STROKE)
	_target.draw_arc(Vector2.ZERO, 7., 0, TAU, 24, UI.HONEY, 3.5, true)


func _draw_dot(dot: Node2D, color: Color) -> void:
	dot.draw_circle(Vector2.ZERO, 7.0, STROKE, true, -1., true)
	dot.draw_circle(Vector2.ZERO, 4.8, color, true, -1., true)


func _draw_arrow() -> void:
	for radius: float in [14.0, 9.0]:
		var corners := PackedVector2Array([
			Vector2.UP * radius, Vector2(-0.82, 0.74) * radius,
			Vector2.DOWN * 0.36 * radius, Vector2(0.82, 0.74) * radius,
		])
		_arrow.draw_colored_polygon(corners, STROKE if radius > 10 else UI.HONEY)
