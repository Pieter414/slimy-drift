extends "res://client/ui/replay_controls.gd"
## Reuse the loaded circuit and car meshes. Playback never runs a second
## physics simulation, sends input, awards progress or changes a finish.
const Reel := preload("res://client/replay/reel.gd")
const Studio := preload("res://client/replay/studio.gd")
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
var _case := false
var _studio: Studio
var _reel := false


func start(
	tape: RefCounted, highlight: bool, focus_id: int, fleet: Node3D,
	camera: Camera3D, circuit: Node3D, weather: Control
) -> void:
	_tape = tape
	_fleet = fleet
	_lens = camera
	_circuit = circuit
	_weather = weather
	_lens.reset_follow()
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
	studio_requested.connect(_open_studio)
	frame_requested.connect(_step_frame)
	Sound.pause_mix(false)
	if not _next_shot():
		seek(_start)


## Crash Court keeps the normal camera, speed and pause controls, but
## restricts review to this incident and returns to the board at the end.
func start_case(at_ms: int, subject: int) -> void:
	if _highlight or not _tape:
		return
	var index := _tape.players.find_custom(func(driver): return driver.id == subject) as int
	if index < 0:
		return
	_case = true
	_studio_button.hide()
	_index = index
	_cue = clampi(at_ms, _tape.start_ms, _tape.end_ms)
	_start = maxf(_tape.start_ms, _cue - 2000.)
	_end = minf(_tape.end_ms, _cue + 3000.)
	_badge.text = "CRASH COURT"
	_seek.set_block_signals(true)
	_seek.min_value = _start
	_seek.max_value = _end
	_seek.set_block_signals(false)
	seek(_start)


func _prepare_studio() -> void:
	if not _studio:
		_studio = Studio.new()
		add_child(_studio)
		_studio.bind(self)


func _open_studio() -> void:
	if _highlight or _case:
		return
	_prepare_studio()
	_studio.open()


func _step_frame(direction: int) -> void:
	if _highlight or _case:
		return
	_prepare_studio()
	_studio.frame_step(direction)


func in_reel() -> bool:
	return _reel


func play_reel(clips: Array[Dictionary], writing := false) -> void:
	if clips.is_empty() or _case or _highlight:
		return
	_shots = clips.duplicate()
	_scene = -1
	_reel = true
	paused = writing
	Sound.pause_mix(writing)
	if _studio:
		_studio.rig.mode = -1
	_next_shot()


func stop_reel() -> void:
	if not _reel:
		return
	_reel = false
	_shots.clear()
	_scene = -1
	_start = _tape.start_ms
	_end = _tape.end_ms
	_badge.text = "REPLAY"
	_cut = true
	_caption()
	if _studio and _studio.visible:
		_studio._refresh()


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
	if _roster.size() <= 1 or (_studio and _studio.output.busy):
		return
	stop_reel()
	_index = posmod(_index + direction, _roster.size())
	_cut = true
	_render(STEP, time_ms)


func _cycle_lens() -> void:
	stop_reel()
	if _studio and _studio.rig.mode >= 0:
		_studio.rig.mode = -1
		_angle = 0
		_studio._refresh()
	else:
		_angle = (_angle + 1) % LENSES.size()
	_cut = true
	_render(STEP, time_ms)
	_caption()


func _cycle_speed() -> void:
	_rate = (_rate + 1) % SPEEDS.size()
	_caption()


func toggle() -> void:
	if _studio and _studio.output.busy:
		return
	if _highlight:
		close_requested.emit()
		return
	if paused and _studio and _studio.rig.mode == Studio.CameraRig.PATH:
		var keys := _studio.rig.rail.keys
		if time_ms >= keys.back().ms or time_ms < keys.front().ms:
			seek(keys.front().ms)
	elif paused and time_ms >= _end:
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
	var camera: String = LENSES[_angle]
	if _studio and _studio.rig.mode >= 0:
		camera = "Path" if _studio.rig.mode == Studio.CameraRig.PATH else "Free"
	status(who.name, camera, SPEEDS[_rate], paused)


func tick(dt: float) -> void:
	if paused:
		return
	var limit := _end
	if _studio and _studio.rig.mode == Studio.CameraRig.PATH:
		limit = minf(limit, _studio.rig.rail.keys.back().ms)
	if advance(dt, limit):
		return
	if _case:
		close_requested.emit()
	else:
		stop_reel()
		toggle()


## Fixed export steps and real-time playback run the same edit. Export
## pauses the normal clock and does not route sound to the writer.
func advance(dt: float, limit := INF) -> bool:
	var previous := time_ms
	var rate: float = SPEEDS[_rate]
	if _highlight or _reel:
		# Spend most of the time on contact. Run the approach and escape
		# closer to real speed so the entire highlight stays short.
		var dist := absf(time_ms - _cue)
		rate = lerpf(0.20 if _photo else 0.36, 1., smoothstep(150., 680., dist))
	var end := minf(limit, _end)
	time_ms = minf(end, time_ms + dt * 1000. * rate)
	_render(dt * rate, previous)
	return time_ms < end or _next_shot()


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
	if _studio:
		_studio.rig.respond(time_ms, aim)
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
	if _studio and _studio.rig.mode >= 0:
		_lens.cull_mask = _fleet.camera_mask(_lens.cull_mask, s.id, false)
		return
	if _photo or _highlight or _reel or _angle != 0:
		_lens._leave_cockpit()
		_lens.cull_mask = _fleet.camera_mask(_lens.cull_mask, s.id, false)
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
	if _highlight or _reel:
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
		_lens.follow(s, aim, road.grade, dt, false, cars, _fleet)
		if _tape.event not in ["arena", "seek"]:
			_lens.limit_to_road(_tape.track, road.segment)
		return
	# Orbit towards the side of impact, then pull up above the drop.
	var offset: Vector3
	var offset_ms: float = time_ms - _cue
	if _shot == 1:
		var arc := 1.14 + offset_ms * 0.00077 if _highlight or _reel else time_ms * 0.00035
		offset = Vector3(0, 3.35, 6.2).rotated(Vector3.UP, _heading + arc)
		_lens.fov = 63.
	else:
		var lift := maxf(offset_ms * 0.002, 0.) if _highlight or _reel else 0.
		offset = Vector3(-3.8, 12.8 + lift, 8.6).rotated(Vector3.UP, _heading)
		_lens.fov = 58.
	_lens.global_position = aim + offset
	_lens.global_position.y = maxf(_lens.global_position.y, road.height + 2.4)
	_lens.look_at(aim + Vector3.UP * 0.68)
