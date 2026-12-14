extends Control
## Draws the race instruments in logical pixels. The route is scaled once per
## track and layout change. Driver tags are projected by the active camera.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const DARK := Color(0.11, 0.075, 0.23, 0.85)
const STROKE := Color(0.12, 0.08, 0.24, 0.97)
const LIGHT := Color("fdfaf0")

var frame: Dictionary
var driver: Dictionary
var tags: Array[Dictionary] = []
var gear := 1
var wrong := false
var reconnecting := false
var speed := 0
var distance := 0
var _laps := 1
var _path: PackedVector2Array
var _spacing := 0.0
var _jumps: Array[Dictionary] = []
var _to_lip := -1
var _target_speed := 0
var _on_pace := false
var _assisted := false
var _last_speed := 0.0
var _map := PackedVector2Array()
var _map_origin := Vector2.ZERO
var _map_zoom := 1.0
var _map_bounds: Rect2
var _notice := ""
var _notice_time := 0.0
var _notice_color := UI.HONEY
var _plate := UI.shape(DARK, 18)
var _tag := UI.shape(DARK, 9)
var _colors := {}


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	Profile.changed.connect(_layout)


func setup(track: Dictionary, count: int, players: Array[Dictionary]) -> void:
	_path = track.path
	_spacing = track.distance / _path.size()
	_jumps.clear()
	for i in track.ramps.size():
		var lip := int(track.ramps[i])
		var bank := int(track.landings[i])
		var length := _path[lip].distance_to(_path[bank])
		_jumps.append({"lip": lip, "bank": bank, "target": Drive.ramp_target(length)})
	_laps = count
	for p in players:
		_colors[p.id] = Data.PAINTS[p.paint]
	_layout()


func approach(surface: Dictionary, velocity: Vector2) -> void:
	# A takeoff impulse is visible in both local motion and prediction.
	# Keep this display-only so missing a frame cannot alter the jump.
	var current := velocity.length()
	if driver.air <= 0.0:
		_assisted = false
	elif _to_lip >= 0 and driver.fall == 0.0:
		_assisted = current - _last_speed > 0.25
	_last_speed = current
	_to_lip = -1
	if driver.air > 0 or wrong or driver.finish_ms != 0:
		return
	for jump in _jumps:
		var ahead := fposmod(jump.lip - surface.segment - surface.t, _path.size()) * _spacing
		if ahead <= 80.0:
			_to_lip = ceili(ahead)
			_target_speed = ceili((jump.target - Drive.ramp_boost_limit(driver.mass)) * 3.6)
			_on_pace = velocity.dot(surface.tangent) * 3.6 >= _target_speed
			return


func _layout() -> void:
	if _path.is_empty():
		return
	var portrait := size.y > size.x
	var side := 140.0 if portrait else 169.0
	var from_bottom := 273.0 if Profile.has_touch_controls() else 18.0
	_map_bounds = Rect2(25, size.y - from_bottom - side, side, side)
	if portrait:
		_map_bounds.position = Vector2(18, 102)
	var route := Rect2(_path[0], Vector2.ZERO)
	for p in _path:
		route = route.expand(p)
	_map_zoom = (side - 25.0) / maxf(route.size.x, route.size.y)
	_map_origin = _map_bounds.get_center() - route.get_center() * _map_zoom
	_map.clear()
	for p in _path:
		_map.append(_map_origin + p * _map_zoom)
	_map.append(_map[0])


func notify(text: String, duration := 1.4, color := UI.HONEY) -> void:
	_notice = text
	_notice_time = duration
	_notice_color = color


func _process(dt: float) -> void:
	_notice_time = maxf(0, _notice_time - dt)
	queue_redraw()


func _text(
	value: String, at: Vector2, pixels: int, color := LIGHT, outline := 0, bold := true
) -> void:
	var font := UI.STYLE.get_font("font", "Heading") if bold else UI.STYLE.default_font
	var origin := (at - Vector2(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5, -pixels * 0.34)).round()
	if outline:
		draw_string_outline(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, outline, STROKE)
	draw_string(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _draw_tags(center: Vector2, callout: Vector2, speed_box: Rect2) -> void:
	# Leave space for notifications and the meters even when the pack is tight.
	var reserved: Array[Rect2] = [_map_bounds, speed_box]
	if driver.air > 0.08 or driver.drifting > 0.12 or _to_lip >= 0:
		reserved.append(Rect2(callout - Vector2(154, 24), Vector2(308, 48)))
	if reconnecting or driver.finish_ms or driver.fall > 0 or wrong or _notice_time > 0:
		reserved.append(Rect2(center - Vector2(250, 36), Vector2(500, 112)))
	elif frame.time_ms < 850:
		reserved.append(Rect2(center - Vector2(110, 65), Vector2(220, 130)))
	var placed: Array[Rect2] = []
	for tag in tags:
		var p: Vector2 = tag.pos
		var width: float = UI.STYLE.default_font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 42
		var box := Rect2(p.x - width * 0.5, p.y - 16, width, 32)
		box.position.x = clampf(box.position.x, 6, size.x - width - 6)
		for attempt in 3:
			if box.position.y < 126 or reserved.any(box.intersects):
				break
			if placed.any(box.intersects):
				box.position.y -= 36
				continue
			placed.append(box.grow(2))
			draw_style_box(_tag, box)
			draw_circle(box.position + Vector2(15, 16), 5, _colors[tag.id])
			_text(tag.text, box.get_center() + Vector2(7, 0), 17, LIGHT, 0, false)
			break


func _draw() -> void:
	if driver.is_empty() or frame.is_empty():
		return
	var portrait := size.y > size.x
	var count: int = frame.cars.size()
	var mid := size.x * 0.5
	var center := Vector2(mid, size.y * 0.325)
	var callout := Vector2(mid, 270 if portrait else 151)
	var speed_box := _speed_box(portrait)
	_draw_tags(center, callout, speed_box)
	var edge := 14 if portrait else 25
	var top := 22
	var label_width := 135 if portrait else 178
	draw_style_box(_plate, Rect2(edge, top, label_width, 76))
	_text(str(int(driver.place)), Vector2(edge + 27, top + 36), 43, UI.HONEY)
	_text("/%d" % count, Vector2(edge + 60, top + 41), 23, LIGHT)
	if not portrait:
		draw_line(Vector2(edge + 84, top + 14), Vector2(edge + 84, top + 62), Color(1, 1, 1, .27), 2)
	_text("LAP", Vector2(edge + label_width - 36, top + 20), 15, UI.MINT)
	_text("%d/%d" % [driver.lap, _laps], Vector2(edge + label_width - 36, top + 47), 23)
	draw_style_box(_plate, Rect2(mid - 91, top, 182, 53))
	var time_ms := maxi(0, int(frame.time_ms)) + int(driver.penalty_ms)
	if driver.finish_ms > 0:
		time_ms = int(driver.finish_ms)
	_text(Data.format_time(time_ms), Vector2(mid, top + 26), 26)
	if driver.hits > 0:
		var bumps := "1 BUMP" if driver.hits == 1 else "%d BUMPS" % driver.hits
		_text(bumps, Vector2(edge + 72, top + (223 if portrait else 96)), 19, UI.HONEY, 6)
	_draw_route()
	_draw_speed(speed_box)
	if reconnecting:
		_text("Reconnecting…", center, 34, UI.HONEY, 8)
	elif frame.phase == "countdown":
		var n := ceili(-frame.time_ms / 1000.0)
		_text(str(maxi(1, n)), center, 117, UI.HONEY, 17)
		_draw_hints()
	elif frame.time_ms < 850:
		_text("GO!", center, 82, UI.MINT, 14)
	elif driver.finish_ms > 0:
		_text("FINISHED!", center, 43, UI.HONEY, 9)
		var message := "Waiting for drivers   %ds" % ceili(frame.remaining_ms / 1000.0)
		if frame.get("resolving", false):
			message = "Rivals are finishing…"
		_text(message, center + Vector2(0, 48), 23, LIGHT, 6)
	elif driver.fall > 0:
		_text("Wipeout!", center, 44, UI.HONEY, 9)
	elif _assisted and driver.air < 0.5:
		_text("BOOST!", callout, 28, UI.MINT, 7)
	elif driver.air > 0.08:
		_text("AIR   %.1f s" % driver.air, callout, 28, UI.MINT, 7)
	elif wrong:
		_text("Wrong way!", center, 39, UI.HONEY, 9)
	elif _notice_time > 0:
		_text(_notice, center, 28 if portrait else 35, _notice_color, 8)
	elif _to_lip >= 0:
		var cue := "JUMP  %d m   ·   %d+ km/h" % [_to_lip, _target_speed]
		draw_style_box(_plate, Rect2(callout - Vector2(148, 21), Vector2(296, 42)))
		_text(cue, callout, 21, UI.MINT if _on_pace else UI.HONEY)
	elif driver.drifting > 0.12:
		_text("DRIFT   %d" % driver.drift, callout, 26, UI.MINT, 7)
	if frame.phase == "racing" and frame.remaining_ms < 30000 and driver.finish_ms == 0:
		_text("Finish in %ds" % ceili(frame.remaining_ms / 1000.0), Vector2(mid, 95), 19, UI.HONEY, 6)
	elif frame.phase == "racing" and driver.finish_ms == 0:
		var gate := "Ring %d/8" % int(driver.gate)
		if driver.gate == 0:
			gate = "Finish" if driver.lap == _laps else "Lap line"
			if driver.progress <= 0.0:
				gate = "Start"
		_text("%s   ·   %d m" % [gate, distance], Vector2(mid, 98), 19, UI.HONEY, 6)


func _draw_route() -> void:
	if _map.is_empty():
		return
	draw_polyline(_map, STROKE, 9.0, true)
	draw_polyline(_map, LIGHT, 4.0, true)
	for jump in _jumps:
		draw_line(_map[jump.lip], _map[jump.bank], UI.HONEY, 5.0, true)
		draw_circle(_map[jump.lip], 3.5, UI.HONEY)
	draw_line(_map[0] - Vector2(8,0), _map[0] + Vector2(8,0), UI.HONEY, 5)
	for i in 8:
		var p := _map[i * (_path.size() / 8)]
		var active: bool = i == driver.gate
		draw_circle(p, 8.0 if active else 3.8, STROKE)
		draw_arc(p, 5.8 if active else 2.2, 0, TAU, 20, UI.HONEY if active else UI.MINT, 3 if active else 2, true)
	for other in frame.cars:
		if other.id == driver.id or other.finish_ms != 0:
			continue
		var dot := _map_origin + Vector2(other.x, other.z) * _map_zoom
		draw_circle(dot, 7.0, STROKE)
		draw_circle(dot, 4.6, _colors.get(other.id, Color.WHITE))
	var here := _map_origin + Vector2(driver.x, driver.z) * _map_zoom
	var face := Vector2.UP.rotated(-driver.yaw)
	var right := face.orthogonal()
	for radius in [14.0, 9.0]:
		var corners := PackedVector2Array([
			here + face * radius, here + (right * .82 - face * .74) * radius,
			here - face * radius * .36, here + (-right * .82 - face * .74) * radius,
		])
		draw_colored_polygon(corners, STROKE if radius > 10 else UI.HONEY)


func _speed_box(portrait: bool) -> Rect2:
	var pos := Vector2(size.x - 120, size.y - 84)
	if Profile.has_touch_controls():
		pos = Vector2(size.x - 120, size.y - 304)
	if portrait:
		pos = Vector2(size.x - 111, 178)
	return Rect2(pos - Vector2(96, 53), Vector2(192, 106))


func _draw_speed(box: Rect2) -> void:
	var pos := box.get_center()
	draw_style_box(_plate, box)
	_text(str(speed), pos + Vector2(-27, -13), 44)
	_text("km/h", pos + Vector2(-26, 20), 16, LIGHT, 0, false)
	draw_circle(pos + Vector2(51, -3), 24, UI.HONEY)
	_text("R" if gear < 0 else str(gear), pos + Vector2(51, -4), 26, UI.INK)
	for i in 13:
		var active := speed > i * 10
		var color := UI.MINT if i < 10 else UI.HONEY
		var start := pos + Vector2(-78 + i * 12, 37)
		draw_line(start, start + Vector2(8, 0), color if active else Color(1, 1, 1, .26), 5.0)


func _draw_hints() -> void:
	if Profile.has_touch_controls():
		return
	var text := "Arrows to drive     %s to drift     %s to recover" % [
		OS.get_keycode_string(Profile.keys.drift), OS.get_keycode_string(Profile.keys.reset)]
	if not Input.get_connected_joypads().is_empty():
		text = "RT to accelerate     A to drift     Y to recover"
	if size.x > 840:
		_text(text, Vector2(size.x * 0.5, size.y - 52), 20, LIGHT, 6)
