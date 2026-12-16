extends Control
## A tiny overhead replay, sampled from the same local recording and cuts
## as the full reel. Keep one small section of the road and no live race state.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const STAMP := 2850.
const ROAD := Color("6452a0")
const ROOF := Color("292046")

var _tape: RefCounted
var _shots: Array[Dictionary]
var _clock := 0.
var _elapsed := 0.
var _index := -1
var _center := Vector2.ZERO
var _points := PackedVector2Array()
var _cars := []
var _font := UI.STYLE.get_font("font", "Heading")
var _tile := UI.shape(UI.NIGHT, 13)
var _play := UI.icon("play")


func populate(tape: RefCounted, shots: Array[Dictionary]) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_tape = tape
	_shots = shots
	_elapsed = 0.
	_sample(0.)
	visibility_changed.connect(_update_activity)
	_update_activity()


func _update_activity() -> void:
	set_process(is_visible_in_tree() and not Profile.reduced_motion)


func _process(dt: float) -> void:
	_elapsed += dt
	if _elapsed < .05:
		return
	_sample(_clock)
	_clock = fposmod(_clock + _elapsed * 1000., STAMP * _shots.size())
	_elapsed = 0.


func _sample(ms: float) -> void:
	var index := floori(ms / STAMP)
	var shot := _shots[index]
	if index != _index:
		_index = index
		var target: Array = _tape.at(shot.ms).cars
		for s in target:
			if s.id == shot.id:
				_center = Vector2(s.x, s.z)
				break
		_points.clear()
		var path: PackedVector2Array = _tape.track.path
		var nearest := 0
		var best := INF
		for i in path.size():
			var d := _center.distance_squared_to(path[i])
			if d < best:
				best = d
				nearest = i
		for i in range(nearest - 28, nearest + 29):
			_points.append(path[posmod(i, path.size())] - _center)
	var at_ms := int(shot.ms) if Profile.reduced_motion else int(shot.ms + fposmod(ms, STAMP) - .57 * STAMP)
	_cars = _tape.at(at_ms).cars
	queue_redraw()


func _draw() -> void:
	if _index < 0 or size.x < 60.:
		return
	draw_style_box(_tile, Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * .72, size.y * .48)
	draw_set_transform(center, 0., Vector2(2., 2.))
	draw_polyline(_points, ROAD, 11., true)
	draw_polyline(_points, UI.NIGHT, 8., true)
	for i in _cars.size():
		var car: Dictionary = _cars[i]
		var at := center + (Vector2(car.x, car.z) - _center) * 2.
		if at.x < 14. or at.x > size.x - 14. or at.y < 10. or at.y > size.y - 10.:
			continue
		draw_set_transform(at, -car.yaw)
		var shade: Color = Data.PAINTS[_tape.players[i].paint]
		if car.id == _shots[_index].id:
			draw_circle(Vector2.ZERO, 11., UI.PAPER, false, 1.6, true)
		draw_rect(Rect2(-4, -7, 8, 14), shade)
		draw_rect(Rect2(-3, -4, 6, 7), ROOF)
		draw_rect(Rect2(-3, -6, 6, 1), UI.PAPER)
	draw_set_transform(Vector2.ZERO)
	draw_style_box(_tile, Rect2(0, 0, minf(154., size.x * .6), size.y))
	var stamp := Data.format_time(_shots[_index].ms)
	var y := size.y * .5
	draw_texture_rect(_play, Rect2(8., y - 23., 22., 22.), false, UI.HONEY)
	draw_string(_font, Vector2(34., y - 6.), "Highlights", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UI.PAPER)
	draw_string(_font, Vector2(10., y + 17.), stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.MINT)
