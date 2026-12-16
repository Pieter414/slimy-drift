extends SceneTree
## Ten rolling starts played through the local race rules, fleet, camera and HUD.
## Each shot lasts three seconds. Impacts use one simulation tick per frame
## (half speed), the jump, pickup and pit stop use two (real time).
## godot --path . --resolution 1280x720 --fixed-fps 30 --audio-driver Dummy --script tools/capture_events.gd
## Add "-- --preview" to save the contact sheet and timing notes only.
## ffmpeg -framerate 30 -i build/events8/%04d.jpg -frames:v 900 -an -vf "scale=in_range=pc:out_range=tv,format=yuv420p" -color_range tv -c:v libx264 -preset fast -crf 15 -movflags +faststart build/events-v08.mp4
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Local := preload("res://client/driving/local_race.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
const Road := preload("res://client/driving/road_events.gd")
const Circuit := preload("res://client/world/circuit.gd")
const STEPS := 90
const SAMPLES := [1, 29, 57, 87]
const TILE := Vector2i(384, 216)
const NAMES := ["Mochi", "Boba", "Fizz", "Pudding"]
const SHOTS := [
	["chained", "tide", ["egg", "fit"], 2],
	["kiri", "pasar", ["angkot"], 2],
	["haunted", "neon", ["coffin"], 1],
	["sabotage", "antarctic", ["bajaj"], 1],
	["double", "sakura", ["rover"], 1],
	["crown", "grocery", ["brio", "rice"], 1],
	["convoy", "mudik", ["oleng", "paje", "innoy"], 1],
	["bounty", "volcano", ["digger", "fit", "rover"], 1],
	["boss", "dino", ["flint"], 1],
	["journey", "banjir", ["xania", "avanzo"], 2],
]
var _event: String
var _track: Dictionary
var _sim: Local
var _circuit: Circuit
var _fleet
var _hud
var _lens: Camera3D
var _guide: Basis
var _roster: Dictionary
var _speed := 0
var _action := -1


func _initialize() -> void:
	_capture.call_deferred()


func _shots() -> Array:
	return SHOTS


func _folder() -> String:
	return "events8"


func _title() -> String:
	return Events.title(_event)


func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run with a graphical renderer to capture the events.")
		quit(1)
		return
	var preview := "--preview" in OS.get_cmdline_user_args()
	var folder := "res://build/" + _folder() + ("-preview" if preview else "")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var manifest := FileAccess.open(folder.path_join("timings.tsv"), FileAccess.WRITE)
	if not manifest:
		quit(1)
		return
	manifest.store_line("frame\tseconds\tevent\ttrack\taction_frame")
	var shots := _shots()
	var proof := Image.create(TILE.x * SAMPLES.size(), TILE.y * shots.size(), false, Image.FORMAT_RGB8)
	root.size = Vector2i(1280, 720)
	root.get_node("Sound")._muted = true
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.vsync = false
	profile.quality = 2
	profile.effects = true
	profile.frame_limit = 4
	profile.resolution = 2
	profile.auto_resolution = false
	profile.show_fps = false
	profile.touch = 2
	profile.mirror = false
	profile.palette = 0
	profile.apply_graphics()
	root.msaa_3d = Viewport.MSAA_4X
	for shot in shots.size():
		_setup(shots[shot])
		var first := shot * STEPS
		for frame in STEPS:
			_drive(frame)
			if frame == 0:
				for j in 4:
					await RenderingServer.frame_post_draw
			if preview and frame not in SAMPLES:
				continue
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			if not preview and picture.save_jpg(folder.path_join("%04d.jpg" % (first + frame)), .975) != OK:
				quit(1)
				return
			if frame in SAMPLES:
				picture.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
				picture.convert(Image.FORMAT_RGB8)
				proof.blit_rect(picture, Rect2i(Vector2i.ZERO, TILE), Vector2i(SAMPLES.find(frame), shot) * TILE)
		if _action < 0:
			push_error("Missing event action. Check the rolling start for " + _event)
			quit(1)
			return
		var row := "%d\t%.3f\t%s\t%s\t%d" % [first, first / 30., _title(), _track.id, first + _action]
		manifest.store_line(row)
		print(row)
		_teardown()
	manifest.close()
	proof.save_jpg(folder.path_join("proof.jpg"), .94)
	quit()


func _teardown() -> void:
	_hud.free()
	_fleet.free()
	_circuit.free()
	_lens.free()


func _setup(shot: Array) -> void:
	seed(80700)
	_event = shot[0]
	_track = Data.route(shot[1])
	_speed = shot[3]
	_action = -1
	var people: Array[Dictionary] = []
	_roster.clear()
	for slot in shot[2].size():
		var player := {"id": slot + 1, "name": NAMES[slot], "car": shot[2][slot],
			"paint": [1, 2, 3, 5][slot], "online": true}
		_roster[player.id] = player
		people.append(player)
	var driver: Dictionary = people.pop_front()
	var options := {"event": _event, "mods": 0, "stage": 3, "rounds": 5}
	if _event == "journey":
		options.mods = Rules.HARDCORE
		options.condition = {1: {"temp": 88., "heat": 97., "wear": 92., "pull": .14, "flat": 0, "lost": 3}}
	_sim = Local.new(_track, 3 if _event == "haunted" else 2, driver, 0, 1, false, options, people)
	_sim.frame.phase = "racing"
	_sim.frame.tick = Local.COUNTDOWN + 300
	_start()
	_setup_scene()


func _setup_scene() -> void:
	_circuit = Circuit.new()
	_circuit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_circuit)
	_circuit.build(_track, 2)
	_circuit.set_quality(2, 2, 2, 3)
	_fleet = load("res://client/driving/fleet.gd").new()
	_fleet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_fleet)
	_fleet.setup(_track, _sim.players, _circuit, _sim.mods)
	_fleet.set_event(_event, _track)
	_lens = Camera3D.new()
	_lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_lens)
	_lens.fov = 50.
	_lens.current = true
	_lens.far = 1500.
	_hud = load("res://client/ui/race_hud.gd").new()
	var tools := HBoxContainer.new()
	tools.name = "Tools"
	_hud.add_child(tools)
	tools.owner = _hud
	tools.unique_name_in_owner = true
	root.add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.event_id = _event
	_hud.local_id = 1
	_hud.driver = _sim.cars[0]
	_hud.frame = _sim.frame
	_hud.mods = _sim.mods
	if _event == "double":
		_hud.local_roles = ["P1 front · recover", "P2 rear · drift", "Both pedals"]
	_hud.setup(_track, _sim.laps, _sim.players)
	_hud._layout()


func _place(s: Dictionary, distance: float, lane: float, speed: float, side := 0., lap := 1) -> void:
	var progress := distance / float(_track.distance)
	var pose := Road.path_pose(_track, progress)
	if s.id == 1:
		_guide = pose.basis
	var p := pose.origin + pose.basis.x * lane
	var velocity := pose.basis * Vector3(side, 0., -speed)
	s.x = p.x
	s.y = p.y
	s.z = p.z
	s.vx = velocity.x
	s.vz = velocity.z
	s.yaw = pose.basis.get_euler().y
	s.protect = 0.
	s.near = Drive.nearest(s, _track.path)
	s._previous = progress
	s._gates = (lap - 1) * Drive.GATES + 1 + floori(progress * Drive.GATES)
	s.gate = s._gates % Drive.GATES
	s.checkpoint = (s._gates - 1) % Drive.GATES
	s.lap = lap


func _start() -> void:
	var first: Dictionary = _sim.cars[0]
	var gate: float = _track.distance / 8.
	match _event:
		"chained":
			_place(first, 32., -1.6, 25.)
			_place(_sim.cars[1], 21., 1.7, 18.)
		"kiri":
			_place(first, gate - 8.6, -2.1, 7.)
			_sim.frame.tick += 810
		"haunted":
			_sim.frame.tick += 11340
			# Generate the two previous passes with the same 60 Hz controller.
			for attempt in 2:
				var old: Dictionary = first.duplicate(true)
				_place(old, 7. if attempt == 0 else 14., 1.5 if attempt == 0 else -.65, 12. if attempt == 0 else 5., 0., attempt + 1)
				for tick in 108:
					_sim._echoes[0]._sample(old, Local.COUNTDOWN + tick)
					Drive.step(old, _sim._model(0), .18, 0., false, Local.STEP)
					old.near = Drive.road_project(old, _track, old.near.segment)
					Drive.surface(old, _track, old.near, Local.STEP, true)
			_place(first, 5., -1.45, 14., .35, 3)
		"sabotage":
			_sim.frame.tick += 6870
			_place(first, gate - 8.3, _track.half_width * .46, 12., 0., 2)
			first.job = 1
			first.meter = 2
		"double":
			_place(first, 20., -1.4, 15.)
		"crown":
			_place(first, 5., -.68, 17.)
			_place(_sim.cars[1], 13., .5, 9.)
			_sim.cars[1].job = 1
		"convoy":
			_place(first, 16., .1, 10.)
			_place(_sim.cars[1], 4., 1.3, 22.)
			_place(_sim.cars[2], 20., -2.3, 8.)
		"bounty":
			_place(first, 7., -.4, 18., 2.6)
			_place(_sim.cars[1], 17., 2.14, 8.)
			_place(_sim.cars[2], 22., -1.8, 10.)
			for i in 3:
				Road.mission(_sim.cars[i], (i + 1) % 3 + 1, _sim.players)
		"boss":
			_sim.frame.tick = Local.COUNTDOWN + roundi((16. + 5. / float(_track.distance) * Road.BOSS_PACE) * 60.)
			_place(first, 14., -.7, 18.)
		"journey":
			_sim.frame.tick = 3060
			_place(first, gate + 4.3, _track.half_width + 1.1, .4)
			_place(_sim.cars[1], gate - 11., -2.4, 17.)


func _drive(frame: int) -> void:
	var s: Dictionary = _sim.cars[0]
	var time := float(frame) / (STEPS - 1)
	for step in _speed:
		var axes := Vector2(0., .25)
		var drift := false
		match _event:
			"chained":
				axes.y = 1.
				_sim.set_local(1, Vector2.DOWN, false)
			"kiri":
				axes.y = 1. if s.job == 1 else .08
			"double":
				var turn := -1. if time < .4 else 1.
				s.job = 10 + roundi(10. * turn)
				s._rear_turn = (s.job - 10) * .1
				axes = Vector2(-turn * .8, .82)
				drift = time < .55
			"journey":
				axes = Vector2.ZERO if frame < 77 else Vector2(-.8, 1.)
				drift = frame < 77
		_sim.step(axes, drift)
	if _action < 0:
		var active: bool = {
			"chained": s.air > 0, "kiri": s.job == 1, "haunted": s.hits > 0,
			"sabotage": s.until > 0, "double": s.drifting > .12, "crown": s.job == 1,
			"convoy": s.meter < 100, "bounty": s.meter > 0, "boss": s.job == 3 and s.meter > Road.BOSS_ORIGIN,
			"journey": s.pit == 120,
		}[_event]
		if active:
			_action = frame
	_present(time)


func _present(time: float) -> void:
	var s: Dictionary = _sim.cars[0]
	_fleet.prepare_frame(_sim.frame, _roster, 1)
	for car in _sim.cars:
		_fleet.move_car(car, Local.STEP * _speed, car.id == 1)
	_fleet.draw_links(_sim.frame)
	_camera(time)
	_circuit.set_next_gate(s.gate)
	var velocity := Vector2(s.vx, s.vz)
	_hud.speed = roundi(velocity.length() * 3.6)
	_hud.approach(_fleet.road[s.id], velocity)
	_hud.gear = root.get_node("Sound").gear_for(velocity.length(), _roster[1].car)
	_hud.distance = roundi(Vector2(s.x, s.z).distance_to(_track.path[s.gate * (_track.path.size() / Drive.GATES)]))
	_hud.project_tags(_lens, _fleet.vehicles, _roster)


func _camera(t: float) -> void:
	var first: Vector3 = _fleet.vehicles[1].position
	var second: Vector3 = _fleet.vehicles[2].position if _sim.cars.size() > 1 else first
	var look := first + Vector3.UP * 1.22
	var offset := Vector3(2., 4., 8.)
	match _event:
		"chained":
			look = first.lerp(second, .48) + Vector3.UP
			offset = Vector3(-10. + 4. * t, 6. + 2. * t, 9.)
		"kiri":
			look -= _guide.x * (1.6 - 1.5 * t)
			offset = Vector3(3.2 - t * 5., 3.1, 7.5)
		"haunted":
			offset = Vector3(-1. + 4. * t, 3.4 + 1.2 * t, 7.)
		"sabotage":
			offset = Vector3(2. - 4. * t, 5.7, 8.)
		"double":
			offset = Vector3(-4. + 2. * t, 2.5 + 2.2 * t, 5.5)
		"crown":
			look = first.lerp(second, .34) + Vector3.UP * 1.31
			offset = Vector3(-4.5 - 2. * t, 4.2, 9.4)
		"convoy":
			look = first.lerp(second, .26) + Vector3.UP * 1.34
			offset = Vector3(4.5 - 2. * t, 5., -11. + 2. * t)
		"bounty":
			look = first.lerp(second, .38) + Vector3.UP
			offset = Vector3(-7.2 - 2. * t, 6.4, 9.)
		"boss":
			look = first + Vector3.UP * 4.97
			offset = Vector3(5.1 - 2.6 * t, 2.2, -13.6)
		"journey":
			offset = Vector3(-6.3 + t * 1.1, 1.7, 2.7 - 5. * t)
	_lens.position = look + _guide * offset
	_lens.look_at(look)
