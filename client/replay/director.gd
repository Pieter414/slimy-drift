extends "res://client/ui/replay_controls.gd"
## Reuse the loaded circuit and car meshes. Playback never runs a second
## physics simulation, sends input, awards progress or changes a finish.
const Reel := preload("res://client/replay/reel.gd")
const LENSES := ["Chase", "Orbit", "Drone"]
const SPEEDS := [1., 2., 4., 0.25, 0.5]
const STEP := 1. / 60.
var time_ms := 0.
var paused := false
var _tape: RefCounted
var _roster := {}
var _fleet: Node3D
var _lens: Camera3D
var _circuit: Node3D
var _weather: Control
var _index := 0
var _angle := 0
var _rate := 0
var _start := 0.
var _end := 0.
var _shot := -1
var _heading := 0.
var _last_car := 0
var _cut := true
var _shots: Array[Dictionary] = []
var _scene := -1
var _cue := 0
var _photo := false


func start(
	tape: RefCounted, highlight: bool, focus_id: int, fleet: Node3D,
	camera: Camera3D, circuit: Node3D, weather: Control
) -> void:
	_tape = tape
	_fleet = fleet
	_lens = camera
	_circuit = circuit
	_weather = weather
	_lens.make_current()
	_start = tape.start_ms
	_end = tape.end_ms
	if highlight:
		_shots = Reel.select(tape)
		highlight = not _shots.is_empty()
	for i in tape.players.size():
		var driver: Dictionary = tape.players[i]
		_roster[driver.id] = driver.merged({"online": true}, true)
		if driver.id == focus_id:
			_index = i
	var title: String = tape.track.name
	if tape.track.reverse:
		title += "  ·  Reverse"
	setup(title, _roster.size(), int(_start), int(_end), highlight)
	seek_requested.connect(seek)
	pause_requested.connect(toggle)
	driver_requested.connect(_select_car)
	camera_requested.connect(_cycle_lens)
	speed_requested.connect(_cycle_speed)
	Sound.pause_mix(false)
	if not _next_shot():
		seek(_start)


func _next_shot() -> bool:
	if _scene + 1 >= _shots.size():
		return false
	_scene += 1
	var shot := _shots[_scene]
	_cue = shot.ms
	_photo = shot.has("gap")
	_index = _tape.players.find_custom(func(person): return person.id == shot.id)
	_start = maxf(_tape.start_ms, _cue - (1160 if _photo else 1450))
	_end = minf(_tape.end_ms, _cue + (250 if _photo else 1640))
	_badge.text = "%d/%d   %s" % [_scene + 1, _shots.size(), shot.title]
	if _photo:
		_badge.text += "   ·   " + ("%d ms" % shot.gap if shot.gap > 0 else "<1 ms")
	seek(_start)
	return true


func focus_id() -> int:
	return _last_car


func _select_car(direction: int) -> void:
	if _roster.size() <= 1:
		return
	_index = posmod(_index + direction, _roster.size())
	_cut = true
	_render(STEP, time_ms)


func _cycle_lens() -> void:
	_angle = (_angle + 1) % LENSES.size()
	_cut = true
	_render(STEP, time_ms)


func _cycle_speed() -> void:
	_rate = (_rate + 1) % SPEEDS.size()
	_caption()


func toggle() -> void:
	if _highlight:
		close_requested.emit()
		return
	if paused and time_ms >= _end:
		seek(_start)
	paused = not paused
	Sound.pause_mix(paused)
	_caption()


func seek(ms: float) -> void:
	time_ms = clampf(ms, _start, _end)
	_fleet.cut()
	_cut = true
	_render(STEP, time_ms)
	_caption()


func _caption() -> void:
	var who: Dictionary = _tape.players[_index]
	status(who.name, LENSES[_angle], SPEEDS[_rate], paused)


func tick(dt: float) -> void:
	if paused:
		return
	var previous := time_ms
	var rate: float = SPEEDS[_rate]
	if _highlight:
		# Spend most of the time on contact. Run the approach and escape
		# closer to real speed so the entire highlight stays short.
		var dist := absf(time_ms - _cue)
		rate = lerpf(0.20 if _photo else 0.36, 1., smoothstep(150., 680., dist))
	time_ms = minf(_end, time_ms + dt * 1000. * rate)
	_render(dt * rate, previous)
	if time_ms >= _end and not _next_shot():
		toggle()


func _render(dt: float, previous: float) -> void:
	var frame: Dictionary = _tape.at(time_ms)
	var target: Dictionary = frame.cars[_index]
	if _last_car != target.id:
		_last_car = target.id
		Sound.follow_car(_roster[target.id].car)
		_caption()
	_circuit.tick(maxi(0, int(frame.tick) - 540), frame.cars.size() > 1)
	_fleet.prepare_frame(frame, _roster, target.id)
	if _weather:
		_weather.tick(int(frame.tick) - 540, dt)
	for car in frame.cars:
		_fleet.move_car(car, dt, car.id == target.id)
	_fleet.draw_links(frame)
	_circuit.props.step(dt)
	var lead: Node3D = _fleet.vehicles[target.id]
	var aim := lead.global_position
	if target.fall > 0:
		aim += lead.global_basis.y * _fleet.CENTER_HEIGHT
	var surface: Dictionary = _fleet.road[target.id]
	_camera_pose(frame.cars, target, aim, surface, dt)
	if _cut:
		_fleet.reset_physics_interpolation()
		_lens.reset_physics_interpolation()
		_cut = false
	if not paused:
		var speed := Vector2(target.vx, target.vz).length()
		var gear := Sound.gear_for(speed, _roster[target.id].car)
		Sound.driving(dt, speed, target.get("throttle", 0.5), target.drifting, gear)
		Sound.rivals(dt, target, frame.cars, _roster, _lens.global_basis.x, -_lens.global_basis.z)
		for id in _tape.horns_between(previous, time_ms):
			if id == target.id:
				Sound.driver_horn(_roster[id])
			elif id in _roster:
				var other: Node3D = _fleet.vehicles[id]
				Sound.driver_horn(_roster[id], other.global_position - aim, _lens.global_basis.x, id)
	progress(int(time_ms))


func _camera_pose(cars: Array, s: Dictionary, aim: Vector3, road: Dictionary, dt: float) -> void:
	if _photo:
		var finish := Vector3(0., _tape.track.heights[0] + 0.85, 0.)
		var side := -1. if _tape.track.reverse else 1.
		# Frame the line from inside the gantry. A trackside camera can
		# hide the crossing behind the near post on narrow circuits.
		var width := float(_tape.track.half_width)
		_lens.global_position = finish + Vector3(side * width, 7.65, 0.)
		_lens.fov = 69.
		var approach := clampf((_cue - time_ms) * .011, 0., 11.) * side
		_lens.look_at(finish + Vector3(side * width * .28, 0., approach))
		return
	var next := _angle
	if _highlight:
		var since: float = time_ms - _cue
		next = 0 if since < -440. else (1 if since < 470. else 2)
	if _shot != next:
		_shot = next
		_cut = true
	var forward := Vector3(s.vx, 0, s.vz)
	var yaw := float(s.yaw) if forward.length_squared() < 6. else atan2(-forward.x, -forward.z)
	_heading = yaw if _cut else lerp_angle(_heading, yaw, 1. - exp(-dt * 3.))
	if _shot == 0:
		if _cut:
			_lens.reset_follow()
		_lens.follow(s, aim, road.grade, dt, false, cars)
		_lens.limit_to_road(_tape.track, road.segment)
		return
	# Orbit towards the side of impact, then pull up above the drop.
	var offset: Vector3
	var offset_ms: float = time_ms - _cue
	if _shot == 1:
		var arc := 1.14 + offset_ms * 0.00077 if _highlight else time_ms * 0.00035
		offset = Vector3(0, 3.35, 6.2).rotated(Vector3.UP, _heading + arc)
		_lens.fov = 63.
	else:
		var lift := maxf(offset_ms * 0.002, 0.) if _highlight else 0.
		offset = Vector3(-3.8, 12.8 + lift, 8.6).rotated(Vector3.UP, _heading)
		_lens.fov = 58.
	_lens.global_position = aim + offset
	_lens.global_position.y = maxf(_lens.global_position.y, road.height + 2.4)
	_lens.look_at(aim + Vector3.UP * 0.68)
