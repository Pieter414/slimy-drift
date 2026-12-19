extends Control
## Compact readouts for a single couch-race panel. Keep the driving line
## clear. The route and driver tags reuse their full-screen counterparts.
const UI := preload("res://client/ui/widgets.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Fleet := preload("res://client/driving/fleet.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Events := preload("res://client/driving/events.gd")
const StartRules := preload("res://client/game/start_rules.gd")
const HUD := preload("res://client/ui/race_hud.gd")
const Minimap := preload("res://client/ui/minimap.gd")
const Dial := preload("res://client/ui/drive_dial.gd")
const GridSignal := preload("res://client/ui/grid_signal.gd")
const ACCENTS := [UI.HONEY, UI.MINT, Color("ffa9d4"), Color("83ddff")]
const WEATHER := ["Clear", "Rain", "Snow", "Fog", "Wind"]
const TAG_SCALE := 0.76
const DARK := Color(UI.NIGHT, .91)
const ALERT := Color("ff9f82")
var connection := ""
var private_objective := ""
var private_target := -1
var _seat := 0
var _laps := 1
var _mods := 0
var _driver: Dictionary
var _view: Dictionary
var _frame: Dictionary
var _leaders := [0, 0, 0]
var _colors := {}
var _names := {}
var _tag_layer := Node2D.new()
var _labels: Dictionary[int, HUD.NameTag] = {}
var _timeline := 0
var _path: PackedVector2Array
var _jumps: Array[Dictionary] = []
var _spacing := 0.0
var _gate := ""
var _jump := ""
var _target_speed := 0
var _jump_ok := false
var _margin := 0
var _roster := {}
var _preset := -1
var _dial := Dial.new()
var _lights := GridSignal.new()
var _wrong_time := 0.0
var _camera := ""
var _camera_left := 0.0
var _map := Minimap.new()
var _tone := UI.HONEY
var _plate := UI.shape(DARK, 13)
var _identity: StyleBoxFlat
var _font := UI.STYLE.get_font("font", "Heading")
var _padding := Vector4.ONE * 12


func _ready() -> void:
	name = "Dashboard"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	# Negative z tags sit over the road texture but behind the instruments.
	z_index = 256
	_tag_layer.scale = Vector2.ONE * TAG_SCALE
	add_child(_tag_layer)
	add_child(_map)
	add_child(_dial)
	add_child(_lights)
	resized.connect(_layout)


func setup(index: int, track: Dictionary, players: Array[Dictionary], laps: int, mods: int) -> void:
	_seat = index + 1
	_tone = ACCENTS[index]
	_identity = UI.shape(_tone, 9)
	_laps = laps
	_mods = mods
	_path = track.path
	_timeline = int(track.get("timeline", 0))
	_spacing = track.distance / _path.size()
	for i in track.ramps.size():
		var lip := int(track.ramps[i])
		var bank := int(track.landings[i])
		var length := _path[lip].distance_to(_path[bank])
		_jumps.append({"lip": lip, "bank": bank, "target": Drive.ramp_target(length)})
	_names = Crew.display_names(players, true)
	for player in players:
		_roster[player.id] = player
		_colors[player.id] = Data.PAINTS[player.paint]
		var tag := HUD.NameTag.new(_names[player.id], _colors[player.id])
		_tag_layer.add_child(tag)
		_labels[player.id] = tag
	_layout()


func _layout() -> void:
	if _path.is_empty():
		return
	var outer := get_parent().get_parent() as Control
	var safe := Profile.safe_insets(outer)
	var tile := get_parent() as Control
	# Internal dividers need less padding than a monitor or phone edge.
	_padding = Vector4(
		safe.x if tile.position.x < 1 else 12.0,
		safe.y if tile.position.y < 1 else 12.0,
		safe.z if tile.position.x + size.x >= outer.size.x - 1 else 12.0,
		safe.w if tile.position.y + size.y >= outer.size.y - 1 else 12.0
	)
	var side := clampf(size.y * .32, 92, 144)
	var bounds := Rect2(_padding.x, size.y - _padding.w - side, side, side)
	_map.scale = Vector2.ONE * 0.71
	_map.layout(Rect2(Vector2.ZERO, bounds.size / _map.scale), _path, _jumps)
	_map.position = bounds.position + _map.position * _map.scale
	_layout_dial()
	queue_redraw()


func _layout_dial() -> void:
	_preset = Profile.hud_preset
	_dial.scale = Vector2.ONE * (.64 if size.x < 770. else .78)
	var extent: Vector2 = Dial.EXTENTS[_preset] * _dial.scale
	var end := size - Vector2(_padding.z, _padding.w)
	_dial.layout(Rect2(end - extent, extent), _preset)


func _sync_dial(velocity: Vector2) -> void:
	if _preset != Profile.hud_preset:
		_layout_dial()
	var model: String = _roster[_view.id].car
	var speed := velocity.length()
	var gear := int(_view.get("tune", 0)) % 6
	var axis := Vector2(-sin(_view.yaw), -cos(_view.yaw))
	if velocity.dot(axis) < -.6:
		gear = -1
	elif gear == 0:
		gear = Sound.gear_for(speed, model)
	_dial.sync(_view, roundi(speed * 3.6), gear, model)


func announce_camera(mode: int) -> void:
	_camera = ["Chase", "Close", "Wide", "Cockpit"][mode]
	_camera_left = 0.85


func sync(driver: Dictionary, target: Dictionary, frame: Dictionary, road: Dictionary, delta: float) -> void:
	if _view.get("id", 0) != target.id:
		_wrong_time = 0
	_driver = driver
	_view = target
	_frame = frame
	_map.visible = not Events.platform(frame.get("event", ""))
	_map.sync(target, frame.cars, _colors, private_target if target.id == driver.id else 0)
	_camera_left = maxf(0, _camera_left - delta)
	_leaders.fill(0)
	for car in frame.cars:
		if car.place > 0 and car.place <= _leaders.size():
			_leaders[car.place - 1] = car.id
	var velocity := Vector2(target.vx, target.vz)
	_sync_dial(velocity)
	_lights.sync(size * Vector2(.5, .39), frame, true, .56 if size.y < 500 else .72)
	var forward := velocity.dot(road.tangent) * (-1. if target.get("opposite", false) else 1.)
	_wrong_time = _wrong_time + delta if forward < -3.0 else 0.0
	_approach(road, forward)
	var index := posmod(-int(target.gate) if target.get("opposite", false) else int(target.gate), Drive.GATES)
	var next := _path[index * (_path.size() / Drive.GATES)]
	var distance := roundi(next.distance_to(Vector2(target.x, target.z)))
	_gate = "Ring %d/%d" % [target.gate, Drive.GATES]
	if target.gate == 0:
		_gate = "Finish" if target.lap == _laps else "Lap line"
		if target.progress <= 0.0:
			_gate = "Start line"
	_gate += "   %d m" % distance
	if Events.platform(frame.get("event", "")):
		_jump = ""
		_gate = "Stay inside!"
		_wrong_time = 0.
	queue_redraw()


func _approach(road: Dictionary, forward: float) -> void:
	_jump = ""
	if _view.air > 0 or _view.finish_ms != 0 or _wrong_time > 0.42:
		return
	for jump in _jumps:
		var samples: float = road.segment + road.t - jump.bank if _view.get("opposite", false) else jump.lip - road.segment - road.t
		var ahead := fposmod(samples, _path.size()) * _spacing
		if ahead <= 80.0:
			_target_speed = Drive.jump_kmh(jump.target, _view.mass)
			_jump = "Jump  %d m" % ceili(ahead)
			_margin = floori(forward * 3.6 - _target_speed)
			_jump_ok = _margin >= 0
			break


func project_tags(camera: Camera3D, vehicles: Dictionary, target: int) -> void:
	# unproject_position is in physical viewport pixels. Convert to the
	# scaled label canvas before pinning to the interpolated roof position.
	var lens := camera.get_camera_transform()
	var screen := camera.get_viewport().get_visible_rect()
	var factor := size / screen.size / TAG_SCALE
	for id in _labels:
		var tag := _labels[id]
		var car = vehicles[id]
		if id == target or not car.visible or Rules.invisible(int(_frame.get("tick", 0)) - 540, _mods):
			tag.hide()
			continue
		var pose: Transform3D = car.get_global_transform_interpolated()
		var pivot := pose * (Vector3.UP * Fleet.CENTER_HEIGHT)
		var lift := Events.tag_lift(_frame.get("event", ""))
		var anchor: Vector3 = pivot + Vector3.UP * (car.tag_height() + lift - Fleet.CENTER_HEIGHT) * pose.basis.y.length()
		var depth := lens.basis.z.dot(lens.origin - anchor)
		if depth <= camera.near or depth > camera.far or (_mods & Rules.FOG and depth > 30.0):
			tag.hide()
			continue
		var tip := camera.unproject_position(anchor)
		if not screen.has_point(tip) and not screen.has_point(camera.unproject_position(pivot)):
			tag.hide()
			continue
		tag.modulate.a = car.finish_opacity
		tag.pin(tip * factor, depth, size.x / TAG_SCALE)


func _draw() -> void:
	if _frame.is_empty():
		return
	var left := _padding.x
	var right := size.x - _padding.z
	var y := _padding.y
	var bottom := size.y - _padding.w
	var center := (left + right) * .5
	var compact := right - left < 760.0
	var width := 144.0 if compact else 174.0
	var rows := 1 if _preset == Dial.MINIMAL else mini(_leaders.size(), _names.size())
	draw_style_box(_plate, Rect2(left, y, width, 51 + rows * 19))
	draw_style_box(_identity, Rect2(left + 6, y + 6, 42, 30))
	_text("P%d" % _seat, Vector2(left + 27, y + 21), 18, UI.INK)
	var result := "%d / %d" % [_driver.place, _names.size()]
	if _driver.finish_ms != 0:
		result = "DNF" if _driver.finish_ms < 0 else "#%d  Done" % _driver.place
	_text(result, Vector2(left + (width + 45) * .5, y + 21), 18, _tone)
	for rank in rows:
		var id: int = _leaders[rank]
		if not id:
			continue
		var line := Vector2(left + 15, y + 52 + rank * 19)
		_text(str(rank + 1), line, 14, UI.SOFT)
		draw_circle(line + Vector2(16, 0), 4, _colors[id], true, -1, true)
		var tint := _tone if id == _driver.id else UI.PAPER
		draw_string(_font, line + Vector2(27, 5), _names[id], HORIZONTAL_ALIGNMENT_LEFT, width - 48, 14, tint)
	var info := connection
	if Profile.show_fps and _seat == 1 and (info.is_empty() or info.ends_with(" ms")):
		info = ("%d FPS   " % Engine.get_frames_per_second()) + info
	if not info.is_empty():
		_badge(info, Vector2(left + width * .5, y + 73 + rows * 19), UI.PAPER)
	var lap := "Lap   %d / %d" % [_view.lap, _laps]
	var deadline := StartRules.show_deadline(_frame)
	if _frame.get("event", "") in Events.DURATIONS:
		lap = StartRules.clock(ceili(_frame.remaining_ms / 1000.0)) + " left" if _frame.phase == "racing" else "Get ready"
	elif deadline:
		lap = "%d/%d  ·  %s left" % [_view.lap, _laps, StartRules.clock(ceili(_frame.remaining_ms / 1000.))]
	draw_style_box(_plate, Rect2(right - 152, y, 152, 57))
	var urgent: bool = deadline and _frame.remaining_ms < 30000
	_text(lap, Vector2(right - 76, y + 17), 18, UI.HONEY if urgent else UI.PAPER)
	_text(_gate, Vector2(right - 76, y + 39), 14, UI.MINT)
	if not _jump.is_empty():
		var y_jump := _dial.position.y - 34.
		var center_x := right - 70.
		draw_style_box(_plate, Rect2(right - 140., y_jump - 27., 140., 54.))
		_text(_jump, Vector2(center_x, y_jump - 11), 15)
		var goal := "%d+ km/h" % _target_speed
		if _preset == Dial.DETAILED:
			goal += "  (%+d)" % _margin
		_text(goal, Vector2(center_x, y_jump + 11), 15, UI.MINT if _jump_ok else UI.HONEY)
	var lane := minf(center - left - width, right - center - 152.0) * 2.0 - 16.0
	_status(center, y, bottom, lane, deadline)


func _objective() -> String:
	var id: String = _frame.get("event", "")
	if id in ["bounty", "sabotage"]:
		if _view.id != _driver.id:
			return ""
		if not connection.is_empty():
			return private_objective
	return Events.status(id, _view, _frame.tick)


func _incident() -> String:
	return Disasters.warning(_frame)


func _status(center: float, top: float, bottom: float, lane: float, deadline: bool) -> void:
	var event := _objective()
	var cue := UI.PAPER
	var detail := ""
	if _frame.phase == "racing":
		if _mods & Rules.DEATH and not _frame.cars.any(func(s): return s.finish_ms > 0):
			var left := StartRules.elimination_left(_frame)
			detail = "Last out in %ds" % left
			if left <= 5:
				cue = ALERT
		elif not deadline and _frame.get("event", "") not in Events.DURATIONS and _frame.remaining_ms < 30_000:
			detail = "Finish in %ds" % ceili(_frame.remaining_ms / 1000.0)
			cue = UI.HONEY
	var countdown := not detail.is_empty()
	if not countdown and (_timeline or _mods & Rules.WEATHER):
		detail = WEATHER[Drive.weather(maxi(0, _frame.tick - 540), _timeline)]
	# Four-up screens have a much shorter text lane. Let countdowns and
	# emergency advice wrap into their own row instead of covering the rank.
	var y := top + 15.
	var warning := _incident()
	var status := Rules.status(_view, _frame.tick, _mods, Events.platform(_frame.get("event", "")))
	if event and detail:
		var full := event + "   ·   " + detail
		if _font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26 <= lane:
			event = full
			detail = ""
	if event:
		_badge(event, Vector2(center, y), cue if not detail else UI.PAPER, lane)
		y += 34
	if detail and (not warning or countdown):
		_badge(detail, Vector2(center, y), cue, lane)
		y += 34
	if warning:
		var parts := warning.split("  ·  ") if lane < 420 else PackedStringArray([warning])
		_badge(parts[0], Vector2(center, y), UI.HONEY, lane)
		if parts.size() > 1 and y < top + 83:
			_badge(parts[1], Vector2(center, y + 34), UI.PAPER, lane)
	elif status:
		_badge(status, Vector2(center, y), UI.HONEY, lane)
	if _driver.id != _view.id:
		_badge("Watching  " + _names[_view.id].left(12), Vector2(center, bottom - 17), UI.MINT)
	elif _wrong_time > 0.42:
		_badge("Wrong way", Vector2(center, bottom - 17), ALERT)
	elif _camera_left > 0.0:
		_badge(_camera, Vector2(center, bottom - 17), UI.PAPER)
	elif _view.drifting > 0.12:
		_badge(Rules.drift_label(_view), Vector2(center, bottom - 17), UI.MINT)


func _badge(value: String, center: Vector2, tint: Color, lane := INF) -> void:
	var pixels := 15
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 26
	while width > lane and pixels > 10:
		pixels -= 1
		width = _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 20
	draw_style_box(_plate, Rect2(center.x - width * .5, center.y - 15, width, 30))
	_text(value, center, pixels, tint)


func _text(value: String, center: Vector2, pixels: int, color := UI.PAPER) -> void:
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var origin := center - Vector2(width * .5, -pixels * .34)
	draw_string(_font, origin.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)
