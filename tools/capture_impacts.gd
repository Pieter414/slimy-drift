extends SceneTree
## Stage rolling starts and cross-traffic collisions through the game's 60 Hz
## driving model. One simulated tick per frame slows the five impacts to half
## speed. The two driving shots run at normal speed. No player data is used.
## godot --path . --resolution 1280x720 --audio-driver Dummy --fixed-fps 30 --script tools/capture_impacts.gd
## Append "-- --preview" to save just the proof sheet and timing notes.
## ffmpeg -framerate 30 -i build/garage8/impacts/%04d.jpg -frames:v 504 -pix_fmt yuv420p impacts.mp4

const Data := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Rules := preload("res://client/game/rules.gd")
const Props := preload("res://client/world/crash_props.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const STEP := 1. / 60.
const COUNT := 72
const SIZE := Vector2i(1280, 720)
const THUMB := Vector2i(320, 180)
const STILLS := [1, 22, 38, 57]
const SHOTS := [
	{"track": "tide", "name": "Verge markers", "key": "VergeMarkers", "index": 0, "cars": ["egg"]},
	{"track": "sakura", "name": "Chevron shunt", "key": "RightTurn", "index": 0, "cars": ["brio", "oleng"]},
	{"track": "pasar", "name": "Fruit stand", "key": "Kiosk0", "index": 8, "cars": ["fit", "rover"]},
	{"track": "sakura", "name": "Cherry trees", "key": "PinkBlossoms", "index": 1, "cars": ["grt", "fort"]},
	{"track": "tide", "name": "Roof launch", "key": "LeftTurn", "index": 0, "cars": ["pip", "digger"]},
	{"track": "neon", "name": "Headlamps", "cars": ["rice", "egg", "fit", "paje"]},
	{"track": "tide", "name": "Storm cockpit", "cars": ["egg", "brio", "oleng", "cyber", "fit", "grt"]},
]

var _preview := false
var _sheet: Image
var _folder := ""
var _shot: Dictionary
var _track: Dictionary
var _circuit: Circuit
var _fleet
var _lens: Camera3D
var _weather
var _impact: Props.Prop
var _hit_at := -1
var _contact := -1
var _center := Vector3.ZERO
var _along := Vector3.ZERO
var _out := Vector3.ZERO
var _frame: Dictionary
var _players: Array[Dictionary] = []
var _cars: Array[Dictionary] = []
var _roster := {}


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Capture needs a graphical renderer.")
		quit(1)
		return
	_preview = "--preview" in OS.get_cmdline_user_args()
	_folder = "res://build/garage8/" + ("impacts-preview" if _preview else "impacts")
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		quit(1)
		return
	var manifest := FileAccess.open(_folder.path_join("timings.tsv"), FileAccess.WRITE)
	if not manifest:
		quit(1)
		return
	manifest.store_line("frame\tseconds\ttrack\tshot\tvehicles\tcar_collision_frame\tprop_contact_frame")
	_sheet = Image.create(THUMB.x * STILLS.size(), THUMB.y * SHOTS.size(), false, Image.FORMAT_RGB8)
	root.size = SIZE
	root.get_node("Sound")._muted = true
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.vsync = false
	profile.effects = true
	profile.quality = 2
	profile.resolution = 2
	profile.auto_resolution = false
	profile.frame_limit = 4
	profile.apply_graphics()
	root.msaa_3d = Viewport.MSAA_4X
	for i in SHOTS.size():
		_shot = SHOTS[i]
		_setup()
		if _shot.has("key") and not _impact:
			push_error("Missing prop in " + _shot.name)
			quit(1)
			return
		var start := i * COUNT
		for frame in COUNT:
			_tick(frame)
			if frame == 0:
				for j in 4:
					await RenderingServer.frame_post_draw
			if _preview and frame not in STILLS:
				continue
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			if not _preview and picture.save_jpg(_folder.path_join("%04d.jpg" % (start + frame)), .972) != OK:
				quit(1)
				return
			if frame in STILLS:
				picture.resize(THUMB.x, THUMB.y, Image.INTERPOLATE_LANCZOS)
				picture.convert(Image.FORMAT_RGB8)
				_sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, THUMB), Vector2i(STILLS.find(frame), i) * THUMB)
		if _impact and (_contact < 0 or (_cars.size() > 1 and _hit_at < 0)):
			push_error("No contact for " + _shot.name + ". Recheck staged starts against the road geometry.")
			quit(1)
			return
		var row := "%d\t%.3f\t%s\t%s\t%s\t%d\t%d" % [
			start, start / 30., _shot.track, _shot.name, ", ".join(_shot.cars),
			start + _hit_at if _hit_at >= 0 else -1, start + _contact if _contact >= 0 else -1]
		manifest.store_line(row)
		print(row)
		if _weather:
			_weather.free()
			_weather = null
		_lens.free()
		_fleet.free()
		_circuit.free()
		_impact = null
	manifest.close()
	_sheet.save_jpg(_folder.path_join("proof.jpg"), .94)
	quit()


func _setup() -> void:
	_track = Data.route(_shot.track)
	_circuit = Circuit.new()
	_circuit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_circuit)
	_circuit.build(_track, 2)
	_circuit.set_quality(2, 2, 2, 3)
	_circuit.set_next_gate(0)
	_lens = load("res://client/driving/chase_camera.gd").new()
	_lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_lens)
	_lens.current = true
	_lens.fov = 50.
	_lens.mode_override = 3
	_hit_at = -1
	_contact = -1
	_players.clear()
	_cars.clear()
	_roster.clear()
	_frame = {"phase": "racing", "tick": 952, "cars": _cars}
	var mods := 0
	if _shot.has("key"):
		for cell: Array in _circuit.props._cells.values():
			for prop: Props.Prop in cell:
				if prop.node and prop.node.name == _shot.key and prop.index == _shot.index:
					_impact = prop
					_cross_traffic(prop.rest.origin)
	else:
		if _shot.name == "Storm cockpit":
			mods = Rules.WEATHER
			_weather = load("res://client/world/weather.gd").new()
			root.add_child(_weather)
			_weather.setup(_circuit, mods)
		_grid()
	_fleet = load("res://client/driving/fleet.gd").new()
	_fleet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_fleet)
	_fleet.setup(_track, _players, _circuit, mods)


func _place(origin: Vector3, direction: Vector3, speed: float, paint: int) -> void:
	var id := _cars.size() + 1
	var model: String = _shot.cars[id - 1]
	var state := Drive.spawn(Vector2(origin.x, origin.z), atan2(-direction.x, -direction.z))
	state.id = id
	state.near = Drive.road_project(state, _track)
	state.y = Drive._elevation(_track, state.near)
	state.vx = direction.x * speed
	state.vz = direction.z * speed
	_cars.append(state)
	var player := {"id": id, "name": Data.cars[model].name, "car": model, "paint": paint, "online": true}
	_players.append(player)
	_roster[id] = player


func _cross_traffic(target: Vector3) -> void:
	var road := Surface.new(_track).sample(Vector2(target.x, target.z))
	var center := Vector3(road.point.x, road.height, road.point.y)
	_along = Vector3(road.tangent.x, 0., road.tangent.y)
	_out = (target - center).slide(Vector3.UP).normalized()
	if _shot.cars.size() == 1:
		var drive := (_out + _along * 1.36).normalized()
		_place(target - drive * 11., drive, 19., 4)
		return
	center -= _along * {"Chevron shunt": 3.7, "Fruit stand": 6.5, "Cherry trees": 7.2, "Roof launch": 3.2}[_shot.name]
	_place(center + _out * 2.78 - _along * 1.21, _along, 5., 1 if _shot.track == "pasar" else 8 if _shot.name == "Roof launch" else 2)
	_place(center - _out * (_track.half_width + .78), _out, 17., 0 if _shot.track == "pasar" else 1 if _shot.name == "Roof launch" else 4)


func _grid() -> void:
	var first := Vector3(_track.points[0][0], _track.points[0][1], _track.points[0][2])
	var axis: Vector2 = (_track.path[1] - _track.path[0]).normalized()
	_along = Vector3(axis.x, 0., axis.y)
	_out = _along.cross(Vector3.UP)
	for i in _shot.cars.size():
		var lane := _out * (1.85 if i % 2 else -1.85)
		var origin := first + lane - _along * (22. + 5.9 * int(i / 2))
		var model: String = _shot.cars[i]
		_place(origin, _along, 15. + float(i % 2) * .48, Data.cars[model].paint)


func _tick(frame: int) -> void:
	var ticks := 1 if _impact else 2
	for sub in ticks:
		var race_tick := int(_frame.tick) - 540
		_circuit.tick(race_tick, true)
		if _weather:
			_weather.tick(race_tick, STEP)
		for i in _cars.size():
			var s := _cars[i]
			var gas := .16 if _impact else .47
			var steering := 0.
			if not _impact:
				steering = .37 * sin((frame + i * 4.) * .147)
				if (frame >= 32 + i and frame < 47 + i):
					gas = -1.
			Drive.step(s, Data.cars[_players[i].car], gas, steering, false, STEP,
				Rules.WEATHER if _weather else 0, race_tick)
		for i in _cars.size():
			for j in range(i + 1, _cars.size()):
				if Drive.collide(_cars[i], _cars[j]) > 0. and _hit_at == -1:
					_hit_at = frame
		_fleet.prepare_frame(_frame, _roster, _cars.back().id)
		for s: Dictionary in _cars:
			s.near = Drive.road_project(s, _track, s.near.segment)
			Drive.surface(s, _track, s.near, STEP)
			_fleet.move_car(s, STEP)
		_circuit.props.step(STEP)
		if _impact and _impact.age >= 0. and _contact < 0:
			_contact = frame
		_frame.tick += 1
	_camera(frame / float(COUNT - 1))


func _camera(t: float) -> void:
	if _weather:
		var s: Dictionary = _cars.back()
		var car: Node3D = _fleet.vehicles[s.id]
		_lens.follow(s, car.global_position, _fleet.road[s.id].grade, STEP*2., false, _cars, _fleet)
		return
	var victim: Node3D = _fleet.vehicles[1]
	var focus := victim.position
	if not _impact:
		_lens.position = focus + _along * (8.4 - 1.8*t) + _out * (3.45 - 5.1*t) + Vector3.UP * 1.62
		_lens.look_at(focus + Vector3.UP * .78 + _out * 1.22)
		return
	var center := _impact.rest.origin
	var aim := focus.lerp(center, .11 + t * .47)
	_center = aim if t <= 0. else _center.lerp(aim, .41)
	aim = _center
	var lift := Vector3.UP
	_lens.position = aim - _along * 9.4 - _out * (3.8 + 4.*t) + lift * (3.1 + 2.2*t)
	if _shot.name in ["Fruit stand", "Cherry trees"]:
		var spread := smoothstep(.24, .76, t)
		aim.y += spread * 2.9
		_lens.position = aim + _along * (8.9 - t) - _out * (6.2 + 8.*t) + lift * (3.2 + 2.8*t)
	if _shot.name == "Fruit stand":
		_lens.position += _along * 2.65 * smoothstep(.25, .7, t)
	if _shot.name == "Roof launch":
		aim = focus.lerp(center,.13)
		_lens.position = aim - _along * (5.8 + 2.1*t) + _out * (2.5 - 3.*t) + lift * (1.9 + 1.42*t)
	_lens.look_at(aim + lift * 1.44)
