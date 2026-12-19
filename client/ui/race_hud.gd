extends Control
## Draws the race instruments in logical pixels. The route is scaled once per
## track and layout change. Driver tags are projected by the active camera.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Balance := preload("res://client/driving/balance.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const StartRules := preload("res://client/game/start_rules.gd")
const Events := preload("res://client/driving/events.gd")
const Crew := preload("res://client/game/crew.gd")
const TouchLayout := preload("res://client/driving/touch_layout.gd")
const Minimap := preload("res://client/ui/minimap.gd")
const RaceOrder := preload("res://client/ui/race_order.gd")
const Dial := preload("res://client/ui/drive_dial.gd")
const GridSignal := preload("res://client/ui/grid_signal.gd")
const Fleet := preload("res://client/driving/fleet.gd")
const ConnectionMeter := preload("res://client/ui/connection.gd")
const Blindfold := preload("res://client/ui/blindfold.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const DARK := Color(UI.NIGHT, .91)
const STROKE := Minimap.STROKE
const LIGHT := Minimap.LIGHT

## Origin is the pointer tip above the car. Geometry and text never depend on
## standings, HUD notices or where any of the other cars are.
class NameTag extends Node2D:
	var tint: Color
	var title: String
	var width: float
	var plate := UI.shape(Color(DARK, 0.96), 8)
	var _shift := 0.0
	var automatic := false:
		set(value):
			if automatic != value:
				automatic = value
				queue_redraw()
	var connected := true:
		set(value):
			if value != connected:
				connected = value
				queue_redraw()

	func _init(text: String, paint: Color) -> void:
		physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		show_behind_parent = true
		title = text
		tint = paint
		width = UI.STYLE.default_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 35
		hide()

	func pin(tip: Vector2, depth: float, screen_width: float) -> void:
		# Perspective makes a distant tag smaller and lets the nearest car
		# draw in front. Keep the pointer on the roof at screen edges too.
		var factor := lerpf(1.0, 0.72, smoothstep(12, 50, depth))
		scale = Vector2.ONE * factor
		z_index = -1 - floori(depth * 0.25)
		position = Vector2(tip.x, maxf(37 * factor, tip.y))
		var margin := width * 0.5 * factor
		var shift := roundf((clampf(tip.x, margin, screen_width - margin) - tip.x) / factor)
		if shift != _shift:
			_shift = shift
			queue_redraw()
		show()

	func _draw() -> void:
		var origin := Vector2(_shift - width * 0.5, -36)
		draw_style_box(plate, Rect2(origin, Vector2(width, 28)))
		draw_colored_polygon(PackedVector2Array([Vector2(-8, -9), Vector2(8, -9), Vector2.ZERO]), STROKE)
		draw_colored_polygon(PackedVector2Array([Vector2(-6, -9), Vector2(6, -9), Vector2(0, -2)]), tint)
		draw_circle(origin + Vector2(12, 14), 4.5, tint, true, -1., true)
		draw_string(UI.STYLE.default_font, origin + Vector2(23, 20), title, HORIZONTAL_ALIGNMENT_LEFT,
			-1, 17, LIGHT if connected else Color("bbb5d1"))
		if automatic:
			var box := origin + Vector2(width - 19, -10)
			draw_style_box(plate, Rect2(box, Vector2(29, 18)))
			draw_string(UI.STYLE.default_font, box + Vector2(0, 14), "AI", HORIZONTAL_ALIGNMENT_CENTER, 29, 13, UI.HONEY)
		elif not connected:
			draw_circle(origin + Vector2(width - 3, 3), 5, Color("ff9677"))


var preview := false
var frame: Dictionary
var driver: Dictionary
var local_id := 1
var spectating := false:
	set(value):
		if value != spectating:
			spectating = value
			_layout()
var gear := 1
var wrong := false
var online := false
var shared := false
var actions := 0
var event_id := ""
var special_role := ""
var guided := false
var is_pilot := false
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
var practice := false
var _laps := 1
var _timeline := 0
var _path: PackedVector2Array
var _spacing := 0.0
var _jumps: Array[Dictionary] = []
var _shortcuts: Array = []
var _to_lip := -1
var _target_speed := 0
var _on_pace := false
var _jump_margin := 0
var _assisted := false
var _last_speed := 0.0
var _map := Minimap.new()
var _blindfold := Blindfold.new()
var _order := RaceOrder.new()
var _order_area := Rect2()
var _roster := {}
var _dial := Dial.new()
var _lights := GridSignal.new()
var _names := {}
var _dials := Node2D.new()
var _map_bounds: Rect2
var _notice := ""
var _notice_time := 0.0
var _handoff_notice := false
var _notice_color := UI.HONEY
var _plate := UI.shape(DARK, 15)
var _position := UI.shape(UI.HONEY, 11)
var _chip := UI.shape(UI.MINT, 9)
var _labels: Dictionary[int, NameTag] = {}
var _colors := {}
var _glass := PackedVector2Array()
var _uv := PackedVector2Array()
var _bezel := UI.shape(STROKE, 18)
var _mirror_bounds: Rect2
var _clock: Rect2
var _link: Rect2
var _roles: Rect2
var mods := 0
var local_roles: Array = []
var _ghost_label := ""
var _ghost_time := ""
var _ghost_bounds := Rect2()
var _pace: Rect2
var _cue: Rect2
var _rank: Rect2
var _speed: Rect2
var _compact := false
var _mission := {}
var _goal: Label
var _goal_elapsed := 0.0


func set_mission(options: Dictionary) -> void:
	_mission = options
	_goal = UI.centered(UI.label("", 16, true, UI.PAPER))
	_goal.name = "MissionGoal"
	_goal.mouse_filter = MOUSE_FILTER_IGNORE
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.add_theme_constant_override("line_spacing", -2)
	_goal.text = preload("res://client/story/road_trip.gd").objective(options)
	add_child(_goal)


func set_ping(ms: int) -> void:
	ping_ms = ms


func set_ghost_target(driver_name: String, time_ms: int) -> void:
	# A challenge has one live driver. Use the empty standings slot for the
	# whole run so the time stays clear of the mirror, touch controls and cues.
	var font := UI.STYLE.get_font("font", "Heading")
	_ghost_label = "Chase " + driver_name.left(26)
	while font.get_string_size(_ghost_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x > 190:
		_ghost_label = _ghost_label.left(-2) + "…"
	_ghost_time = Data.format_time(time_ms)
	_dials.queue_redraw()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_blindfold)
	_dials.show_behind_parent = true
	_dials.draw.connect(_draw_dials)
	add_child(_dials)
	_map.show_behind_parent = true
	add_child(_map)
	_order.show_behind_parent = true
	add_child(_order)
	_dial.show_behind_parent = true
	add_child(_dial)
	add_child(_lights)
	resized.connect(_layout)
	Profile.changed.connect(_layout)


func setup(track: Dictionary, count: int, players: Array[Dictionary]) -> void:
	_map_bounds = Rect2()
	_path = track.path
	_timeline = int(track.get("timeline", 0))
	_spacing = track.distance / _path.size()
	_jumps.clear()
	_shortcuts = track.get("shortcuts", [])
	for i in track.ramps.size():
		var lip := int(track.ramps[i])
		var bank := int(track.landings[i])
		var length := _path[lip].distance_to(_path[bank])
		_jumps.append({"lip": lip, "bank": bank, "target": Drive.ramp_target(length)})
	_laps = count
	set_players(players)


func set_players(players: Array[Dictionary]) -> void:
	for label in _labels.values():
		label.queue_free()
	_labels.clear()
	_colors.clear()
	_roster.clear()
	_order_area = Rect2()
	_map.clear_drivers()
	_names = Crew.display_names(players, true)
	for p in players:
		_colors[p.id] = Data.PAINTS[p.paint]
		_roster[p.id] = p
		var label := NameTag.new(_names[p.id], _colors[p.id])
		add_child(label)
		move_child(label, 0)
		_labels[p.id] = label
	_layout()


func display_name(id: int) -> String:
	return _names[id]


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
	if Events.platform(event_id) or driver.air > 0 or wrong or driver.finish_ms != 0:
		return
	for jump in _jumps:
		var back: bool = driver.get("opposite", false)
		var samples: float = surface.segment + surface.t - jump.bank if back else jump.lip - surface.segment - surface.t
		var ahead := fposmod(samples, _path.size()) * _spacing
		if ahead <= 80.0:
			_to_lip = ceili(ahead)
			_target_speed = Drive.jump_kmh(jump.target, driver.mass)
			_jump_margin = floori(velocity.dot(surface.tangent) * (-3.6 if back else 3.6) - _target_speed)
			_on_pace = _jump_margin >= 0
			return


func _layout() -> void:
	# The menu can emit Profile.changed after this HUD leaves the viewport
	# but before queue_free runs. Mobile safe areas need a live canvas.
	if not is_inside_tree() or _path.is_empty():
		return
	_fit(Profile.safe_insets(self), Profile.has_touch_controls() and not spectating and not preview)


func _fit(safe: Vector4, touch: bool) -> void:
	_blindfold.layout(size)
	var padding := 12.0 if touch else 4.0
	var left := safe.x + padding
	var right := size.x - safe.z - padding
	var top := safe.y + padding
	_compact = right - left < 1070.0
	_rank = Rect2(left, top, 162 if _compact else 178, 76)
	_clock = Rect2(_rank.end.x + 12, top, 146 if _compact else 158, _rank.size.y)
	_pace = Rect2(_clock.position.x, _clock.end.y + 8, _clock.size.x, 34)
	# Reserve the lane below the mirror for the cars and their names.
	_cue = Rect2(_clock.position.x, _pace.end.y + 8, _clock.size.x, 65)
	var tool_width := 0.0 if preview else (150.0 if touch else 128.0)
	var tool_bottom := top + (70 if touch else 56)
	if not preview:
		var tools := %Tools as HBoxContainer
		tools.offset_right = right - size.x
		tools.offset_left = tools.offset_right - tool_width
		tools.offset_top = top
		tools.offset_bottom = tool_bottom
	var link_width := 145.0 if _compact else 190.0
	var details := (online and Profile.diagnostics) or not _mission.is_empty()
	_link = Rect2(right - tool_width - link_width - 12, top, link_width, 76 if details else 56)
	if _goal:
		_goal.add_theme_font_size_override("font_size", 14 if _compact else 16)
		_goal.position = _link.position + Vector2(7, 24)
		_goal.size = _link.size - Vector2(14, 30)
	var mid := size.x * 0.5
	var room := minf(mid - _clock.end.x, _link.position.x - mid)
	var width := clampf((room - 16.0) * 2.0, 104.0, 338.0)
	var height := roundf(width / 3.6)
	_layout_mirror(Rect2(mid - width * 0.5, top, width, height))
	var bottom := size.y - safe.w - padding
	_roles = Rect2(mid - 180, bottom - 59, 360, 46)
	var map_bottom := bottom
	var speed_bottom := bottom
	if touch:
		var thumbs := TouchLayout.touch_bounds(size, safe, Profile.mobile_control, Profile.touch_inset)
		_roles.position.y = thumbs[0].end.y - 46
		if not Profile.touch_layouts.is_empty():
			var zones := TouchLayout.zones(size, safe, thumbs)
			thumbs = TouchLayout.occupied(thumbs,
				TouchLayout.customized(thumbs, zones, Profile.mobile_control, Profile.touch_layouts))
		map_bottom = thumbs[0].position.y - 16
		speed_bottom = thumbs[1].position.y - 16
	if online and not spectating:
		# Crew radio and proximity voice each take one strip below notices.
		if not practice:
			_roles.position.y -= 66. if touch else 44.
		if Profile.voice_mode > 0:
			_roles.position.y -= 66. if touch else 44.
	var reserve := 92. if _timeline or mods & (Rules.WEATHER | Rules.DEATH | Rules.FUEL | Rules.WIND | Rules.DIRECTOR | Rules.NIGHT) else 52.
	var side := clampf(map_bottom - _rank.end.y - reserve, 84, 169)
	var bounds := Rect2(left, map_bottom - side, side, side)
	if bounds != _map_bounds:
		_map_bounds = bounds
		_map.layout(_map_bounds, _path, _jumps, _shortcuts)
	var extent: Vector2 = Dial.EXTENTS[Profile.hud_preset]
	var speed_area := Rect2(Vector2(right, speed_bottom) - extent, extent)
	if speed_area != _speed:
		_order_area = Rect2()
		_speed = speed_area
		_dial.layout(_speed, Profile.hud_preset)
	var order_y := maxf(tool_bottom + 12.0, _link.end.y + 6.0)
	_ghost_bounds = Rect2(right - 214, maxf(order_y, _mirror_bounds.end.y + 12), 214, 68)
	var order_area := Rect2(right - 320, order_y, 320, _speed.position.y - order_y - 10)
	if order_area != _order_area:
		_order_area = order_area
		_order.layout(order_area, _names, _colors, Profile.hud_preset == Dial.MINIMAL)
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


func notify(text: String, duration := 1.4, color := UI.HONEY, handoff := false) -> void:
	# A simultaneous lap or impact cue must not bury the new driver's role.
	if _handoff_notice and _notice_time > .5 and not handoff and not text.is_empty():
		return
	_handoff_notice = handoff
	_notice = text
	_notice_time = duration
	_notice_color = color


func blind() -> bool:
	# Exactly one active seat owns Left, even with a custom split.
	# A solo survivor keeps their view while a teammate reconnects.
	if event_id == "seek" and not spectating and driver.get("job", 0) == 1 and int(frame.get("tick", 0)) < Events.GREEN + Events.HIDE:
		return true
	if guided and shared and online:
		return (is_pilot or special_role == "Messenger") and not spectating and driver.get("finish_ms", 0) == 0
	return (online and shared and not spectating and bool(mods & Rules.BLIND_DRIVER)
		and bool(actions & Crew.LEFT) and actions != Crew.ALL and driver.get("finish_ms", 0) == 0)


func _process(dt: float) -> void:
	_notice_time = maxf(0, _notice_time - dt)
	if _goal:
		_goal_elapsed -= dt
		if _goal_elapsed <= 0.0:
			_goal_elapsed = 0.18
			# Following an opponent after the finish must not borrow their score.
			if driver.get("id") == local_id:
				_goal.text = preload("res://client/story/road_trip.gd").objective(_mission, driver)
	_blindfold.hiding = event_id == "seek" and driver.get("job", 0) == 1 and int(frame.get("tick", 0)) < Events.GREEN + Events.HIDE
	_blindfold.relay = special_role == "Messenger"
	_blindfold.tunnel = guided and not _blindfold.hiding and not _blindfold.relay
	_blindfold.visible = blind()
	_blindfold.show_icon = not reconnecting and frame.get("time_ms", 0) >= 850
	_blindfold.show_hint = driver.get("fall", 0.) <= 0. and _notice_time <= 0.
	_map.visible = not _blindfold.visible and not Events.platform(event_id)
	if not driver.is_empty() and not frame.is_empty():
		_map.sync(driver, frame.cars, _colors, 0 if spectating else -1)
		_order.sync(frame.cars, local_id, driver.id)
		_dial.sync(driver, speed, gear, _roster[driver.id].get("car", "grt"))
		var repeat_drill: bool = frame.has("drill") and frame.drill.attempt > 1
		_lights.sync(_message_center(), frame, not (reconnecting or practice or repeat_drill))
	else:
		_dial.hide()
		_lights.hide()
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
	return Vector2(size.x * 0.5, maxf(size.y * 0.325, _mirror_bounds.end.y + 100.0))


func _assignment_box() -> Rect2:
	var box := _roles
	# The driver has one small window. Keep the role and temporary
	# notices above it, even with touch buttons and voice both active.
	if _blindfold.visible and _blindfold.tunnel:
		box.position.y = size.y * .45 - box.size.y
	return box


func _notice_center() -> Vector2:
	# Keep short messages clear of both the crew assignments and watch bar.
	if _blindfold.visible:
		if _blindfold.tunnel:
			return _assignment_box().get_center()
		return Vector2(size.x * 0.5, size.y * 0.48 + 78)
	var y := _roles.get_center().y
	if spectating:
		# Late arrivals may have a second strip for predictions or events.
		y -= 154.0 if online and local_id == 0 else 78.0
	elif not local_roles.is_empty() or (shared and (actions != 0 or guided or not special_role.is_empty() or event_id == "relay")):
		y -= 58.0
	return Vector2(size.x * 0.5, y)


func project_tags(camera: Camera3D, vehicles: Dictionary, roster: Dictionary) -> void:
	# Match the actual rendered camera and vehicle. The simulation can be one
	# tick ahead of the rendered pose, particularly on high-refresh screens.
	var lens := camera.get_camera_transform()
	var screen := Rect2(Vector2.ZERO, size)
	var hide_tags := blind() or event_id == "seek" or Rules.invisible(int(frame.get("tick", 0)) - 540, mods)
	for id in _labels:
		var label := _labels[id]
		var car: Vehicle = vehicles[id]
		if hide_tags or id == driver.id or not car.visible:
			label.hide()
			continue
		var pose := car.get_global_transform_interpolated()
		var pivot := pose * (Vector3.UP * Fleet.CENTER_HEIGHT)
		var anchor := pivot + Vector3.UP * (car.tag_height() + Events.tag_lift(event_id) - Fleet.CENTER_HEIGHT) * pose.basis.y.length()
		var depth := lens.basis.z.dot(lens.origin - anchor)
		if depth <= camera.near or depth > camera.far or (mods & Rules.FOG and depth > 30.):
			label.hide()
			continue
		var tip := camera.unproject_position(anchor)
		if not screen.has_point(tip) and not screen.has_point(camera.unproject_position(pivot)):
			label.hide()
			continue
		label.connected = roster[id].online
		label.automatic = roster[id].get("auto_drive", false)
		label.modulate.a = car.finish_opacity
		# A close pass or a notification cannot send a tag to another lane.
		label.pin(tip, depth, size.x)


## Keep instrument panels and the mirror mesh independent from the live text.
## The viewport texture updates in place as the rear camera moves.
func _draw_dials() -> void:
	if _path.is_empty():
		return
	_dials.draw_style_box(_plate, _rank)
	_dials.draw_style_box(_plate, _clock)
	_dials.draw_style_box(_position, Rect2(_rank.position + Vector2(7, 7), Vector2(80, 62)))
	if show_mirror and mirror:
		_dials.draw_style_box(_bezel, _mirror_bounds.grow(6))
		_dials.draw_colored_polygon(_glass, Color.WHITE, _uv, mirror)
		var edge := Vector2(_mirror_bounds.get_center().x, _mirror_bounds.end.y + 3)
		for i in range(-1, 2):
			var start := edge + Vector2(i * 10 - 2, 2)
			_dials.draw_line(start, start + Vector2(3, -4), UI.MINT if i else LIGHT, 4., true)
	if online or _goal:
		_dials.draw_style_box(_plate, _link)
	if not _ghost_time.is_empty():
		_dials.draw_style_box(_plate, _ghost_bounds)
		var font := UI.STYLE.get_font("font", "Heading")
		_dials.draw_string(font, _ghost_bounds.position + Vector2(0, 26), _ghost_label,
			HORIZONTAL_ALIGNMENT_CENTER, _ghost_bounds.size.x, 17, UI.MINT)
		_dials.draw_string(font, _ghost_bounds.position + Vector2(0, 55), _ghost_time,
			HORIZONTAL_ALIGNMENT_CENTER, _ghost_bounds.size.x, 23, LIGHT)
	if Profile.show_fps:
		_dials.draw_style_box(_plate, Rect2(_rank.position.x, _rank.end.y + 8, 86, 34))


func _draw() -> void:
	if driver.is_empty() or frame.is_empty():
		return
	_draw_race_info()
	_draw_conditions()
	_draw_feedback()
	_draw_rule_status()
	if online:
		_draw_connection()
	elif _goal:
		var tag := "TRIP GOAL" if not _mission.story_assist else "ASSIST ON"
		_text(tag, Vector2(_link.get_center().x, _link.position.y + 16), 14, UI.MINT)
	if not spectating and driver.finish_ms == 0:
		if not local_roles.is_empty():
			_draw_local_roles()
		elif shared and (actions or guided or not special_role.is_empty() or event_id == "relay"):
			_draw_assignments()
	var center := _message_center()
	if reconnecting:
		_text("Reconnecting…", center, 34, UI.HONEY, 8)
	elif frame.phase == "countdown":
		_draw_hints()
	elif _lights.visible:
		return
	elif driver.finish_ms > 0:
		_text("FINISHED!", center, 43, UI.HONEY, 9)
		var message := "Waiting for drivers   " + StartRules.clock(ceili(frame.remaining_ms / 1000.0))
		if frame.get("resolving", false):
			message = "Rivals are finishing…"
		_text(message, center + Vector2(0, 48), 23, LIGHT, 6)
	elif driver.fall > 0:
		_text("Wipeout!", _notice_center(), 28 if _blindfold.visible else 39, UI.HONEY, 9)
	elif _blindfold.visible:
		if _notice_time > 0:
			_text(_notice, _notice_center(), 21, _notice_color, 6)
	elif wrong:
		_text("Wrong way!", _notice_center(), 32, UI.HONEY, 8)
	else:
		# A bump notification should never hide the speed needed at the gap.
		if _notice_time > 0:
			_text(_notice, _notice_center(), 22 if _notice.length() > 16 else 28, _notice_color, 7)
		_draw_driving_cue()


func _draw_race_info() -> void:
	var count: int = frame.cars.size()
	var badge := _rank.position + Vector2(47, 38)
	var lap := Vector2((_rank.position.x + 87 + _rank.end.x) * .5, badge.y)
	if frame.has("drill"):
		_text("TRY", badge - Vector2(0, 14), 14, UI.INK)
		_text(str(frame.drill.attempt), badge + Vector2(0, 10), 25, UI.INK)
		_text("TO", lap - Vector2(0, 16), 15, UI.MINT)
		_text(str(frame.drill.to) if frame.drill.to else "LINE", lap + Vector2(0, 10), 22)
	elif practice:
		# The server wraps its internal lap counter. Practice has no last lap.
		_text("CARS", badge - Vector2(0, 14), 14, UI.INK)
		_text(str(count), badge + Vector2(0, 10), 25, UI.INK)
		_text("RING", lap - Vector2(0, 16), 15, UI.MINT)
		_text("%d/8" % driver.gate if driver.gate else "LINE", lap + Vector2(0, 10), 23)
	else:
		var two_digits: bool = driver.place >= 10
		_text(str(int(driver.place)), badge - Vector2(14, 1), 31 if two_digits else 42, UI.INK)
		_text("/%d" % count, badge + Vector2(20, 4), 16 if count >= 10 else 19, UI.INK)
		var timed := event_id in Events.DURATIONS
		var value := "%d/%d" % [driver.lap, _laps]
		if timed:
			value = StartRules.clock(ceili(frame.remaining_ms / 1000.0)) if frame.phase == "racing" else "–"
		_text("LEFT" if timed else "LAP", lap - Vector2(0, 16), 15, UI.MINT)
		_text(value, lap + Vector2(0, 10), 24)
	var time_ms := int(driver.finish_ms) if driver.finish_ms > 0 else maxi(0, int(frame.time_ms))
	var middle := _clock.get_center()
	var clock := "FREE DRIVE" if practice else Data.format_time(time_ms)
	var deadline: bool = driver.finish_ms == 0 and StartRules.show_deadline(frame)
	if deadline:
		clock = StartRules.clock(ceili(frame.remaining_ms / 1000.)) + " left"
	var urgent: bool = deadline and frame.remaining_ms < 30000
	_text(clock, middle - Vector2(0, 14), 23 if _compact else 25, UI.HONEY if urgent else LIGHT)
	if frame.has("drill"):
		var best := int(frame.drill.best_ms)
		_text("Best  " + Data.format_time(best) if best else "Corner practice", middle + Vector2(0, 15), 15, UI.MINT)
	elif Events.platform(event_id):
		_text("Hide and Seek" if event_id == "seek" else "Survival", middle + Vector2(0, 15), 15, UI.MINT)
	elif not blind():
		_draw_gate(deadline)
	else:
		_text("Listen to crew", middle + Vector2(0, 15), 15, UI.HONEY)


func _draw_feedback() -> void:
	var edge := _rank.position.x
	var y := _pace.get_center().y
	if Profile.show_fps:
		_text("%d FPS" % Engine.get_frames_per_second(), Vector2(edge + 43, y), 16, UI.MINT)
	if Profile.hud_preset == Dial.MINIMAL:
		return
	if driver.hits > 0:
		var bumps := "1 BUMP" if driver.hits == 1 else "%d BUMPS" % driver.hits
		var x := (edge + 86 + _rank.end.x) * .5 if Profile.show_fps else _rank.get_center().x
		_text(bumps, Vector2(x, y), 13 if Profile.show_fps else 18, UI.HONEY, 5)
	var change := roundi(Balance.strength(driver.get("assist", 0.0)) * 14.0)
	if change != 0 and driver.finish_ms == 0:
		draw_style_box(_plate, _pace)
		_text("Top speed %+d%%" % change, _pace.get_center(), 16, UI.MINT if change > 0 else UI.HONEY)


func _draw_driving_cue() -> void:
	var at := _cue.get_center()
	if _assisted and driver.air < .5:
		_text("BOOST!", at, 26, UI.MINT, 7)
	elif driver.air > .08:
		_text("AIR  %.1f s" % driver.air, at, 22, UI.MINT, 7)
	elif _to_lip >= 0:
		draw_style_box(_plate, _cue)
		var color := UI.MINT if _on_pace else UI.HONEY
		var detailed := Profile.hud_preset == Dial.DETAILED
		_text("JUMP  %d m" % _to_lip, at - Vector2(0, 17), 16)
		var goal := "%d+ km/h" % _target_speed
		if detailed:
			goal += "  (%+d)" % _jump_margin
		_text(goal, at + Vector2(0, 6), 16 if detailed else 21, color)
		var bar := Rect2(_cue.position.x + 14, _cue.end.y - 11, _cue.size.x - 28, 4)
		draw_rect(bar, Color(LIGHT, .3))
		bar.size.x *= clampf(1. + _jump_margin / float(_target_speed), 0., 1.)
		draw_rect(bar, color)
	elif driver.drifting > .12:
		var text := Rules.drift_label(driver)
		_text(text, at, 16 if text.length() > 14 else 19, UI.MINT, 6)


func _rule_box(alerted: bool) -> Rect2:
	# Radio calls, room reactions and Hot Swap own the lane directly
	# below the mirror. Show a time-critical alert and its advice together.
	if not spectating and ((online and not practice) or not local_roles.is_empty()):
		return Rect2(_cue.position.x, _cue.end.y + 6.0, _cue.size.x, 44.0 if alerted else 33.0)
	var width := 390.0 if alerted else 240.0
	return Rect2(size.x * 0.5 - width * 0.5, _mirror_bounds.end.y + 15, width, 33)


func _draw_rule_status() -> void:
	var message := Rules.status(driver, int(frame.get("render_tick", frame.tick)), mods, Events.platform(event_id))
	if Profile.hud_preset == Dial.DETAILED and mods & Rules.DAMAGE_MASK and message.begins_with("Heat "):
		message = "Heat %d  Tire %d  Wear %d" % [roundi(driver.get("heat", 0.)),
			roundi(driver.get("temp", 0.)), roundi(driver.get("wear", 0.))]
	var private_event := event_id in ["bounty", "sabotage"]
	if event_id != "" and not (private_event and spectating) and (message.is_empty() or frame.tick % 300 < 160):
		message = Events.status(event_id, driver, int(frame.tick))
	var tint := UI.MINT
	var incident := Disasters.warning(frame)
	var alerted: bool = not incident.is_empty() and int(frame.tick) < frame.director.start + 90
	if alerted or (not incident.is_empty() and (message.is_empty() or int(frame.tick) % 360 < 80)):
		message = incident
		tint = UI.HONEY
	if event_id == "kiri" and driver.gate in [1, 3, 5, 7] and speed > 32:
		tint = UI.HONEY
	if event_id == "chained" and driver.get("meter", 0) > 65:
		tint = UI.HONEY
	if message.begins_with("Steering") or message.begins_with("Reversed") or message.begins_with("Dirty"):
		tint = UI.HONEY
	if (message.is_empty() and online and shared and not spectating and not _blindfold.visible
		and (guided or mods & Rules.BLIND_DRIVER) and actions != Crew.ALL and driver.finish_ms == 0):
		message = "Call the messenger!" if mods & Rules.TELEPHONE else "Guide your driver!"
	if not message.is_empty():
		var box := _rule_box(alerted)
		draw_style_box(_plate, box)
		var compact := box.size.x < 200.
		var lines := message.split("  ·  ") if compact and alerted else PackedStringArray([message])
		var font := UI.STYLE.get_font("font", "Heading")
		for index in lines.size():
			var px := 13 if compact else 16
			var span := font.get_string_size(lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			if span > box.size.x - 10:
				px = maxi(10, floori(px * (box.size.x - 10.) / span))
			var offset := Vector2(0, index * 18 - (lines.size() - 1) * 9)
			_text(lines[index], box.get_center() + offset, px, LIGHT if index else tint)


func _draw_gate(deadline: bool) -> void:
	var status := "Start line"
	var tint := UI.MINT
	if driver.finish_ms > 0:
		status = "Finished"
	elif practice:
		status = ("Next ring" if driver.gate else "Start line") + "   ·   %d m" % distance
	elif not deadline and event_id not in Events.DURATIONS and frame.phase == "racing" and frame.remaining_ms < 30000:
		status = "Finish in %ds" % ceili(frame.remaining_ms / 1000.0)
		tint = UI.HONEY
	elif frame.phase == "racing" and (driver.gate != 0 or driver.progress > 0.0):
		var gate := "Ring %d/8" % int(driver.gate)
		if driver.gate == 0:
			gate = "Finish" if driver.lap == _laps else "Lap line"
		status = "%s · %d m" % [gate, distance]
	_text(status, _clock.get_center() + Vector2(0, 10), 14 if _compact else 15, tint)
	# Gate zero is the start before launch, then the last crossing of
	# each lap. Reserve the last tick for crossing the line itself.
	var cleared := 0
	if driver.finish_ms > 0:
		cleared = Drive.GATES
	elif driver.gate or driver.progress > 0.:
		cleared = posmod(int(driver.gate) - 1, Drive.GATES)
	var stride := (_clock.size.x - 24.) / Drive.GATES
	for i in Drive.GATES:
		var start := Vector2(_clock.position.x + 13. + stride * i, _clock.end.y - 12)
		draw_rect(Rect2(start, Vector2(stride - 2., 4.)), tint if i < cleared else Color(LIGHT, .26))


func _draw_connection() -> void:
	if Profile.diagnostics and frame.has("net"):
		_draw_diagnostics(frame.net)
		return
	var center := _link.get_center()
	var level := 0 if reconnecting else ConnectionMeter.level(ping_ms)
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
		status = ("" if _compact else "Online   ") + ConnectionMeter.latency(ping_ms)
	_text(status, center + Vector2(17, 0), 16 if _compact else 18, tint)


func _draw_diagnostics(net: Dictionary) -> void:
	# Reuse the ping slot. Even a ten-car grid on a phone retains room
	# for standings, the mirror and touch controls.
	var center := _link.get_center()
	var px := 13 if _compact else 15
	if ping_ms >= 1000 or net.jitter_ms >= 100 or net.age_ms >= 1000:
		px -= 2
	var warn := Color("ff9677")
	var ping := "–" if ping_ms < 0 else str(mini(ping_ms, 9999))
	var jitter := "–" if net.jitter_ms < 0 else str(mini(net.jitter_ms, 999))
	var age := "–" if net.age_ms < 0 else str(mini(net.age_ms, 9999))
	var timing := "Ping %s   Jitter %s ms" % [ping, jitter]
	var tint := UI.HONEY if ping_ms > 150 or net.jitter_ms > 30 else UI.MINT
	if reconnecting or net.stalled:
		timing = "Reconnecting…" if reconnecting else "Snapshots stalled"
		tint = warn
	_text(timing, center - Vector2(0, 22), px, tint)
	_text("Age %s ms   Queue %d" % [age, net.pending], center, px,
		UI.HONEY if net.age_ms >= 100 or net.pending >= 12 else LIGHT)
	# One mark per 200 ms. Empty history at race start stays blank.
	var strip: PackedByteArray = net.get("strip", PackedByteArray())
	var stride := (_link.size.x - 28.) / 25.
	for i in strip.size():
		var x := _link.end.x - 14. - (strip.size() - i) * stride
		var mark := UI.MINT if strip[i] == 0 else (UI.HONEY if strip[i] == 1 else warn)
		draw_rect(Rect2(x, _link.end.y - 6., stride - 1., 3.), mark)
	var gaps := int(net.get("gap_percent", -1))
	var skipped := "–" if gaps < 0 else "%d%%" % gaps
	_text("Corr %.1f m   Gaps %s" % [minf(999.9, net.correction_m), skipped], center + Vector2(0, 22),
		px, UI.HONEY if net.correction_m > 1.0 or gaps > 10 else LIGHT)


func _draw_conditions() -> void:
	var items := PackedStringArray()
	var color := UI.MINT
	if Disasters.active(frame) == "storm":
		items.append("Storm")
	elif mods & Rules.WIND and int(frame.tick) >= 540 and (int(frame.tick) - 540) % 600 >= 300:
		items.append("Gust")
	elif _timeline or mods & Rules.WEATHER:
		var phase := Drive.weather(maxi(0, int(frame.tick) - 540), _timeline)
		items.append(["Clear", "Rain", "Snow", "Fog", "Wind"][phase])
	elif Disasters.effects(frame, mods) & Rules.NIGHT:
		items.append("Night")
	if mods & Rules.FUEL:
		var fuel := ceili(driver.get("fuel", 0.0))
		if fuel <= 15:
			color = UI.HONEY
		items.append("Fuel %d%%" % fuel)
	if mods & Rules.DEATH and frame.cars.size() > 1 and frame.phase == "racing":
		if not frame.cars.any(func(s): return s.finish_ms > 0):
			var left := StartRules.elimination_left(frame)
			items.append("KO %ds" % left)
			if left <= 5:
				color = UI.HONEY
	if items.is_empty():
		return
	var bounds := Rect2(_rank.position.x, _rank.end.y + 51, _rank.size.x, 33)
	draw_style_box(_plate, bounds)
	if items.size() > 2:
		items.remove_at(0)
	_text("  ·  ".join(items), bounds.get_center(), 14 if _compact else 15, color)
	if mods & Rules.FUEL:
		var bar := Rect2(bounds.position.x + 15, bounds.end.y - 5, bounds.size.x - 30, 2)
		draw_rect(bar, Color(LIGHT, .26))
		bar.size.x *= clampf(driver.get("fuel", 0.) * .01, 0., 1.)
		draw_rect(bar, color)


func _draw_local_roles() -> void:
	var fonts := UI.STYLE.get_font("font", "Heading")
	var widths := PackedFloat32Array()
	var total := 0.
	for role in local_roles:
		var width := fonts.get_string_size(role, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 28.
		widths.append(width)
		total += width
	var rect := Rect2(Vector2((size.x - total) * 0.5, _roles.position.y), Vector2(total, 45))
	draw_style_box(_plate, rect)
	var edge := rect.position.x
	for i in local_roles.size():
		_text(local_roles[i], Vector2(edge + widths[i] * 0.5, rect.get_center().y), 17,
			[UI.MINT, UI.HONEY, UI.PAPER][i])
		edge += widths[i]


func _draw_assignments() -> void:
	if _blindfold.visible and _blindfold.tunnel and (reconnecting or _notice_time > 0
		or driver.fall > 0.0 or frame.phase == "countdown" or frame.time_ms < 850):
		return
	var text := "All controls" if actions == Crew.ALL else Crew.label(actions)
	if event_id == "relay":
		text = "Drive now" if actions else "Wait for baton"
	if event_id == "double":
		text = Crew.axle_label(actions)
	if guided:
		text = "Blind driver" if is_pilot else "Navigator"
	if not special_role.is_empty():
		text = special_role
	var pixels := 19
	var font := UI.STYLE.get_font("font", "Heading")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var rect := _assignment_box()
	rect.size.x = width + 92
	rect.position.x = (size.x - rect.size.x) * 0.5
	draw_style_box(_plate, rect)
	draw_style_box(_chip, Rect2(rect.position + Vector2(7, 7), Vector2(54, 32)))
	_text("YOU", Vector2(rect.position.x + 34, rect.get_center().y), 16, UI.INK)
	_text(text, rect.get_center() + Vector2(26, 0), pixels)


func _draw_hints() -> void:
	if Profile.has_touch_controls() or online or shared or spectating or not local_roles.is_empty():
		return
	var text := "Arrows to drive     %s to drift     %s to recover" % [
		OS.get_keycode_string(Profile.keys.drift), OS.get_keycode_string(Profile.keys.reset)]
	if not Input.get_connected_joypads().is_empty():
		text = "%s to accelerate     %s to drift     %s to recover" % [
			Profile.pad.label("gas"), Profile.pad.label("drift"), Profile.pad.label("reset")]
	if Events.platform(event_id):
		text = "Stay inside the shrinking ring!" if event_id == "arena" else "Hiders get a 20-second head start."
	if size.x > 840:
		_text(text, Vector2(size.x * 0.5, size.y - 52), 20, LIGHT, 6)
