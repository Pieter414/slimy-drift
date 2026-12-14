extends Control
## Draws the race instruments in logical pixels. The route is scaled once per
## track and layout change. Driver tags are projected by the active camera.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Balance := preload("res://client/driving/balance.gd")
const Crew := preload("res://client/game/crew.gd")
const TouchLayout := preload("res://client/driving/touch_layout.gd")
const Minimap := preload("res://client/ui/minimap.gd")
const DARK := Color(0.11, 0.075, 0.23, 0.85)
const STROKE := Minimap.STROKE
const LIGHT := Minimap.LIGHT

## Each label follows its car by position. Only the name changing (such as
## a disconnect) requires new text and rounded-panel geometry.
class NameTag extends Node2D:
	var tint: Color
	var width := 0.0
	var plate := UI.shape(DARK, 9)
	var title := "":
		set(value):
			if title != value:
				title = value
				width = UI.STYLE.default_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 42
				queue_redraw()

	func _draw() -> void:
		draw_style_box(plate, Rect2(0, 0, width, 32))
		draw_circle(Vector2(15, 16), 5, tint)
		draw_string(UI.STYLE.default_font, Vector2(28, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, LIGHT)


var frame: Dictionary
var driver: Dictionary
var tags: Array[Dictionary] = []
var gear := 1
var wrong := false
var online := false
var shared := false
var actions := 0
var ping_ms := -1
var reconnecting := false
var mirror: Texture2D
var show_mirror := false:
	set(value):
		if show_mirror != value:
			show_mirror = value
			_dials.queue_redraw()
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
var _map := Minimap.new()
var _dials := Node2D.new()
var _map_bounds: Rect2
var _notice := ""
var _notice_time := 0.0
var _notice_color := UI.HONEY
var _plate := UI.shape(DARK, 18)
var _labels: Dictionary[int, NameTag] = {}
var _colors := {}
var _glass := PackedVector2Array()
var _uv := PackedVector2Array()
var _bezel := UI.shape(STROKE, 18)
var _mirror_bounds: Rect2
var _clock: Rect2
var _link: Rect2
var _roles: Rect2
var _pace: Rect2
var _rank: Rect2
var _speed: Rect2
var _compact := false


func set_ping(ms: int) -> void:
	ping_ms = ms


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_dials.show_behind_parent = true
	_dials.draw.connect(_draw_dials)
	add_child(_dials)
	_map.show_behind_parent = true
	add_child(_map)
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
		var label := NameTag.new()
		label.tint = _colors[p.id]
		label.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		label.show_behind_parent = true
		label.hide()
		add_child(label)
		_labels[p.id] = label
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
	var touch := Profile.has_touch_controls()
	var safe := Profile.safe_insets(self)
	var padding := 12.0 if touch else 4.0
	var left := safe.x + padding
	var right := size.x - safe.z - padding
	var top := safe.y + padding
	_compact = right - left < 1070.0
	_rank = Rect2(left, top, 162 if _compact else 178, 76)
	_clock = Rect2(_rank.end.x + 12, top, 146 if _compact else 158, 53)
	_pace = Rect2(_clock.position.x, _clock.end.y + 8, _clock.size.x, 34)
	var tools := %Tools as HBoxContainer
	var tool_width := 150.0 if touch else 128.0
	tools.offset_right = right - size.x
	tools.offset_left = tools.offset_right - tool_width
	tools.offset_top = top
	tools.offset_bottom = top + (70 if touch else 56)
	var link_width := 145.0 if _compact else 190.0
	_link = Rect2(right - tool_width - link_width - 12, top, link_width, 56)
	var mid := size.x * 0.5
	var room := minf(mid - _clock.end.x, _link.position.x - mid)
	var width := clampf((room - 16.0) * 2.0, 156.0, 338.0)
	var height := roundf(width / 3.6)
	_layout_mirror(Rect2(mid - width * 0.5, top, width, height))
	var bottom := size.y - safe.w - padding
	_roles = Rect2(mid - 180, bottom - 59, 360, 46)
	var map_bottom := bottom
	var speed_bottom := bottom
	if touch:
		var thumbs := TouchLayout.touch_bounds(size, safe, Profile.mobile_control, Profile.touch_inset)
		map_bottom = thumbs[0].position.y - 16
		speed_bottom = thumbs[1].position.y - 16
		_roles.position.y = thumbs[0].end.y - 46
	var side := clampf(map_bottom - _rank.end.y - 52, 96, 169)
	_map_bounds = Rect2(left, map_bottom - side, side, side)
	_speed = Rect2(right - 192, speed_bottom - 106, 192, 106)
	_map.layout(_map_bounds, _path, _jumps)
	_dials.queue_redraw()


func _layout_mirror(rect: Rect2) -> void:
	_mirror_bounds = rect
	_glass.clear()
	_uv.clear()
	var radius := minf(rect.size.y * 0.22, 13.0)
	for corner in 4:
		var origin := rect.position + Vector2(
			radius if corner in [0, 3] else rect.size.x - radius,
			radius if corner < 2 else rect.size.y - radius
		)
		for step in 6:
			var angle := PI + (corner + step / 5.0) * PI * 0.5
			var point := origin + Vector2.from_angle(angle) * radius
			var uv := (point - rect.position) / rect.size
			_glass.append(point)
			_uv.append(Vector2(1.0 - uv.x, uv.y))


func notify(text: String, duration := 1.4, color := UI.HONEY) -> void:
	_notice = text
	_notice_time = duration
	_notice_color = color


func _process(dt: float) -> void:
	_notice_time = maxf(0, _notice_time - dt)
	if not driver.is_empty() and not frame.is_empty():
		_map.sync(driver, frame.cars, _colors)
		_place_tags()
	queue_redraw()


func _text(
	value: String, at: Vector2, pixels: int, color := LIGHT, outline := 0, bold := true
) -> void:
	var font := UI.STYLE.get_font("font", "Heading") if bold else UI.STYLE.default_font
	var origin := (at - Vector2(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * 0.5, -pixels * 0.34)).round()
	if outline:
		draw_string_outline(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, outline, STROKE)
	draw_string(font, origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _message_center() -> Vector2:
	return Vector2(size.x * 0.5, maxf(size.y * 0.325, _ring_y() + 80.0))


func _callout_center() -> Vector2:
	return Vector2(size.x * 0.5, _ring_y() + 43)


func _place_tags() -> void:
	# Leave space for notifications and the meters even when the pack is tight.
	var reserved: Array[Rect2] = [_map_bounds, _speed, _rank.grow_side(SIDE_BOTTOM, 46.0)]
	if show_mirror:
		reserved.append(_mirror_bounds.grow(9))
	if online:
		reserved.append(_link)
	if shared:
		reserved.append(_roles)
	reserved.append(_clock)
	reserved.append(_pace)
	reserved.append(Rect2(size.x * 0.5 - 112, _ring_y() - 14, 224, 28))
	if driver.air > 0.08 or driver.drifting > 0.12 or _to_lip >= 0:
		reserved.append(Rect2(_callout_center() - Vector2(154, 24), Vector2(308, 48)))
	if reconnecting or driver.finish_ms or driver.fall > 0 or wrong or _notice_time > 0:
		reserved.append(Rect2(_message_center() - Vector2(250, 36), Vector2(500, 112)))
	elif frame.time_ms < 850:
		reserved.append(Rect2(_message_center() - Vector2(110, 65), Vector2(220, 130)))
	var placed: Array[Rect2] = []
	var shown: Array[int] = []
	for tag in tags:
		var label := _labels[tag.id]
		label.title = tag.text
		var p: Vector2 = tag.pos
		var width := label.width
		var box := Rect2(p.x - width * 0.5, p.y - 16, width, 32)
		box.position.x = clampf(box.position.x, 6, size.x - width - 6)
		for attempt in 3:
			if box.position.y < 126 or reserved.any(box.intersects):
				break
			if placed.any(box.intersects):
				box.position.y -= 36
				continue
			placed.append(box.grow(2))
			label.position = box.position.round()
			shown.append(tag.id)
			break
	for id in _labels:
		_labels[id].visible = id in shown


## Keep instrument panels and the mirror mesh independent from the live text.
## The viewport texture updates in place as the rear camera moves.
func _draw_dials() -> void:
	if _path.is_empty():
		return
	_dials.draw_style_box(_plate, _rank)
	_dials.draw_style_box(_plate, _clock)
	_dials.draw_style_box(_plate, _speed)
	_dials.draw_circle(_speed.get_center() + Vector2(51, -3), 24, UI.HONEY)
	if show_mirror and mirror:
		_dials.draw_style_box(_bezel, _mirror_bounds.grow(6))
		_dials.draw_colored_polygon(_glass, Color.WHITE, _uv, mirror)
	if online:
		_dials.draw_style_box(_plate, _link)
	if Profile.show_fps:
		_dials.draw_style_box(_plate, Rect2(_rank.position.x, _rank.end.y + 8, 100, 34))


func _draw() -> void:
	if driver.is_empty() or frame.is_empty():
		return
	var count: int = frame.cars.size()
	var mid := size.x * 0.5
	var center := _message_center()
	var callout := _callout_center()
	var edge := _rank.position.x
	var top := _rank.position.y
	var label_width := _rank.size.x
	_text(str(int(driver.place)), Vector2(edge + 27, top + 36), 43, UI.HONEY)
	_text("/%d" % count, Vector2(edge + 60, top + 41), 23, LIGHT)
	draw_line(Vector2(edge + 84, top + 14), Vector2(edge + 84, top + 62), Color(1, 1, 1, .27), 2)
	_text("LAP", Vector2(edge + label_width - 36, top + 20), 15, UI.MINT)
	_text("%d/%d" % [driver.lap, _laps], Vector2(edge + label_width - 36, top + 47), 23)
	var time_ms := maxi(0, int(frame.time_ms)) + int(driver.penalty_ms)
	if driver.finish_ms > 0:
		time_ms = int(driver.finish_ms)
	_text(Data.format_time(time_ms), _clock.get_center(), 23 if _compact else 25)
	if online:
		_draw_connection()
	if shared and actions != 0 and driver.finish_ms == 0:
		_draw_assignments()
	var change := roundi(Balance.strength(driver.get("assist", 0.0)) * 14.0)
	if change != 0 and driver.finish_ms == 0:
		draw_style_box(_plate, _pace)
		_text("Top speed %+d%%" % change, _pace.get_center(), 16, UI.MINT if change > 0 else UI.HONEY)
	if Profile.show_fps:
		var fps_box := Rect2(edge, _rank.end.y + 8, 100, 34)
		_text("%d FPS" % Engine.get_frames_per_second(), fps_box.get_center(), 18, UI.MINT)
	if driver.hits > 0:
		var bumps := "1 BUMP" if driver.hits == 1 else "%d BUMPS" % driver.hits
		var x := edge + 147 if Profile.show_fps else edge + 76
		_text(bumps, Vector2(x, top + 101), 15 if Profile.show_fps else 19, UI.HONEY, 5)
	_draw_speed(_speed)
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
		_text(_notice, center, 35, _notice_color, 8)
	elif _to_lip >= 0:
		var cue := "JUMP  %d m   ·   %d+ km/h" % [_to_lip, _target_speed]
		draw_style_box(_plate, Rect2(callout - Vector2(148, 21), Vector2(296, 42)))
		_text(cue, callout, 21, UI.MINT if _on_pace else UI.HONEY)
	elif driver.drifting > 0.12:
		_text("DRIFT   %d" % driver.drift, callout, 26, UI.MINT, 7)
	if frame.phase == "racing" and frame.remaining_ms < 30000 and driver.finish_ms == 0:
		_text("Finish in %ds" % ceili(frame.remaining_ms / 1000.0), Vector2(mid, _ring_y()), 18, UI.HONEY, 6)
	elif frame.phase == "racing" and driver.finish_ms == 0:
		var gate := "Ring %d/8" % int(driver.gate)
		if driver.gate == 0:
			gate = "Finish" if driver.lap == _laps else "Lap line"
			if driver.progress <= 0.0:
				gate = "Start"
		_text("%s   ·   %d m" % [gate, distance], Vector2(mid, _ring_y()), 18, UI.HONEY, 6)


func _ring_y() -> float:
	return _mirror_bounds.end.y + 26.0 if show_mirror else _clock.get_center().y


func _draw_connection() -> void:
	var center := _link.get_center()
	var level := 4 if ping_ms <= 80 else (3 if ping_ms <= 150 else (2 if ping_ms <= 250 else 1))
	if ping_ms < 0 or reconnecting:
		level = 0
	var tint := UI.MINT if level >= 3 else UI.HONEY
	if level == 1 or reconnecting:
		tint = Color("ff9677")
	var start := Vector2(_link.position.x + 15, center.y + 10)
	for i in 4:
		var height := 5.0 + 5.0 * i
		var rect := Rect2(start + Vector2(i * 7, -height), Vector2(4, height))
		draw_rect(rect, tint if i < level else Color(1, 1, 1, 0.33))
	var status := "Retrying" if reconnecting else "Measuring"
	if level > 0:
		status = "%d ms" % ping_ms if _compact else "Online   %d ms" % ping_ms
	_text(status, center + Vector2(17, 0), 16 if _compact else 18, tint)


func _draw_assignments() -> void:
	var text := "All controls" if actions == Crew.ALL else Crew.label(actions)
	var pixels := 19
	var font := UI.STYLE.get_font("font", "Heading")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var rect := _roles
	rect.size.x = width + 92
	rect.position.x = (size.x - rect.size.x) * 0.5
	draw_style_box(_plate, rect)
	_text("YOU", Vector2(rect.position.x + 37, rect.get_center().y), 16, UI.MINT)
	_text(text, rect.get_center() + Vector2(26, 0), pixels)


func _draw_speed(box: Rect2) -> void:
	var pos := box.get_center()
	_text(str(speed), pos + Vector2(-27, -13), 44)
	_text("km/h", pos + Vector2(-26, 20), 16, LIGHT, 0, false)
	_text("R" if gear < 0 else str(gear), pos + Vector2(51, -4), 26, UI.INK)
	for i in 13:
		var active := speed > i * 10
		var color := UI.MINT if i < 10 else UI.HONEY
		var start := pos + Vector2(-78 + i * 12, 37)
		draw_line(start, start + Vector2(8, 0), color if active else Color(1, 1, 1, .26), 5.0)


func _draw_hints() -> void:
	if Profile.has_touch_controls() or shared:
		return
	var text := "Arrows to drive     %s to drift     %s to recover" % [
		OS.get_keycode_string(Profile.keys.drift), OS.get_keycode_string(Profile.keys.reset)]
	if not Input.get_connected_joypads().is_empty():
		text = "RT to accelerate     A to drift     Y to recover"
	if size.x > 840:
		_text(text, Vector2(size.x * 0.5, size.y - 52), 20, LIGHT, 6)
