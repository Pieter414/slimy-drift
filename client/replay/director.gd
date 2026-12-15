extends "res://client/ui/replay_controls.gd"
## Reuse the loaded circuit and car meshes. Playback never runs a second
## physics simulation, sends input, awards progress or changes a finish.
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
		focus_id = tape.highlight_id
		_start = maxf(_start, tape.highlight_ms - 1500.)
		_end = minf(_end, tape.highlight_ms + 2000.)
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
	seek(_start)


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
		var dist := absf(time_ms - _tape.highlight_ms)
		rate = lerpf(0.28, 0.95, smoothstep(210., 790., dist))
	time_ms = minf(_end, time_ms + dt * 1000. * rate)
	_render(dt * rate, previous)
	if time_ms >= _end:
		toggle()


func _render(dt: float, previous: float) -> void:
	var frame: Dictionary = _tape.at(time_ms)
	var target: Dictionary = frame.cars[_index]
	if _last_car != target.id:
		_last_car = target.id
		Sound.follow_car(_roster[target.id].car)
		_caption()
	if _weather:
		_weather.tick(int(frame.tick) - 540, dt)
	for car in frame.cars:
		_fleet.move_car(car, dt, car.id == target.id)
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
	var next := _angle
	if _highlight:
		var since: float = time_ms - _tape.highlight_ms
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
	var offset_ms: float = time_ms - _tape.highlight_ms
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
