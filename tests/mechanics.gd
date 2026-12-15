extends SceneTree
## Offline regression coverage for v7 state, inputs, service and camera isolation.
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Archive := preload("res://client/game/archive.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Props := preload("res://client/driving/road_props.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const Circuit := preload("res://client/world/circuit.gd")
const DT := 1.0 / 60.0
var _failed := false


func _initialize() -> void:
	create_timer(30).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error("Mechanics failed at " + reason)
		_failed = true


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.effects = false
	_state()
	_drive()
	_controls(profile)
	_surface()
	await process_frame
	if not _failed:
		print("Vehicle condition, input ownership, service, debris, active weather and camera isolation passed")
	quit(int(_failed))


func _state() -> void:
	for bad in [
		{"heat": 101}, {"wear": NAN}, {"temp": -1}, {"roll": INF}, {"pull": .19},
		{"flat": 1, "lost": 2}, {"streak": 1.5}, {"tune": 54}, {"pit": 121},
		{"slime": -2}, {"trail": [1, 2, 3, 0, 0, 43]}, {"debris": [3, 0, 0, 0, 108]},
		{"trail": [0, 0, 0, 1, 0, 109]}, {"debris": [1, 0, 0, "x", 4]},
	]:
		_check(not Rules.valid_state(bad, 700), "reject " + str(bad))
	for tune in 54:
		_check(Rules.tune(tune % 6, tune / 6 % 3, tune / 18) == tune, "setup packing")
	var snapshot := {"trail": [0, 0, 0, 0, -1, 12], "debris": [1, 0, 0, 0, 10], "tune": 53}
	_check(Rules.valid_state(snapshot, 900), "sparse physical snapshot")
	var state := Drive.spawn(Vector2.ZERO, 0)
	Rules.sync_vehicle(state, snapshot)
	Drive.step(state, Data.cars.grt, 0, 0, false, DT, Rules.HARDCORE)
	_check(snapshot.debris[-1] == 10 and state.debris[-1] == 9 and snapshot.trail[-1] == 12,
		"prediction should not age server history")
	_check(Rules.gear_label(state, 4) == "M5" and Rules.gear_label(state, -1) == "R", "manual reverse")
	state.streak = 499
	state.vx = 12.0
	_check("90°" in Rules.drift_label(state) and Rules.combo(state) == 5, "drift angle and capped chain")


func _drive() -> void:
	var track: Dictionary = Data.route("tide")
	var state := Drive.spawn(Vector2.ZERO, 0)
	state._mods = Rules.HARDCORE
	Drive._impact(state, .95, 4, .5)
	_check(state.lost == 4 and state.flat == 0 and state.roll > 0.0 and state.vy > 0, "barrel roll")
	Drive.reset_car(state, track)
	_check(state.lost == 4 and state.roll == 0.0 and state.pull > 0.0, "damage survives recovery")
	state.x = track.half_width + 1.0
	state.z = 0.0
	for tick in 120:
		Drive.step(state, Data.cars.grt, 0.0, 0.0, false, DT, Rules.HARDCORE)
		Drive.surface(state, track, Drive.nearest(state, track.path), DT)
		if tick == 118:
			_check(state.pit == 119 and state.lost == 4, "wait for service")
	_check(state.pit == 120 and state.lost == 0 and state.pull == 0 and not state.offroad, "repair on pad")
	var a := Drive.spawn(Vector2.ZERO, 0)
	var b := Drive.spawn(Vector2(4, 0), 0)
	a.merge({"id": 1, "mass": 1.0, "vz": -10.0, "lap": 2}, true)
	b.merge({"id": 2, "mass": 2.0, "vz": -12.0}, true)
	Chaos.interactions([a, b], Rules.MAGNET | Rules.SHRINKING)
	_check(a.vx > 0 and b.vx < 0 and a.narrow == 1 and b.narrow == 1, "magnet and shared lane width")
	Chaos.interactions([a, b], Rules.REPULSION)
	_check(a.vx < 0 and b.vx > 0, "repulsion")
	b.debris = [2, 0, 0, 0, 20]
	b.trail = [0, 0, 0, 0, -1, 108]
	Chaos.predict(a.duplicate(), [a, b], 0, Rules.CARGO | Rules.SLIME)
	_check(not b.debris.is_empty(), "client prediction never consumes remote collision data")
	Chaos.interactions([a, b], Rules.CARGO | Rules.SLIME)
	_check(a.slime == 150 and a.crash > 0 and b.debris.is_empty(), "server-equivalent local collision")


func _controls(profile: Node) -> void:
	var old: Dictionary = profile.DEFAULT_KEYS.duplicate()
	old.erase("shift_up")
	old.erase("shift_down")
	old.horn = KEY_E
	_check(Archive._settings(profile, {"settings": {}, "keys": old, "touch": {}}) and old.horn == KEY_E
		and old.shift_up != KEY_E and old.shift_up != old.shift_down, "migrate a remapped profile")
	profile.transmission = 1
	profile.mobile_control = 0
	profile.countersteer = 0
	profile.suspension = 0
	profile.touch_layouts = {}
	var controls := load("res://client/driving/controller.gd").new() as Control
	controls.size = Vector2(1280, 720)
	root.add_child(controls)
	controls.use_gamepad(7)
	var pad := InputEventJoypadButton.new()
	pad.device = 6
	pad.button_index = JOY_BUTTON_RIGHT_STICK
	pad.pressed = true
	controls._input(pad)
	_check(controls.tune() == 1, "foreign gamepad")
	pad.device = 7
	controls._input(pad)
	_check(controls.tune() == 2, "shift on assigned pad")
	var key := InputEventKey.new()
	key.keycode = profile.keys.shift_down
	key.pressed = true
	controls._input(key)
	_check(controls.tune() == 1, "keyboard downshift")
	controls._touch = true
	var point: Vector2 = controls._areas.gas.get_center()
	controls._pointer(1, point, true)
	controls._pointer(1, point - Vector2(0, controls._areas.gas.size.y * .45), true)
	controls.poll()
	_check(controls.tune() == 2 and controls.axes.y == 1.0, "gas stays pressed while shifting")
	controls._pointer(1, point, false)
	controls.set_actions(Crew.LEFT | Crew.RIGHT)
	controls._input(pad)
	_check(controls.tune() == 0, "only the accelerator seat owns the transmission")
	controls.free()


func _surface() -> void:
	var track := Data.route("tide")
	var circuit := Circuit.new()
	root.add_child(circuit)
	circuit.build(track, 1)
	var road: MeshInstance3D = circuit.get_node("Scenery/Surface")
	var pavement := road.get_active_material(0)
	var props := Props.new()
	root.add_child(props)
	props.setup(Rules.ARCADE | Rules.CARGO | Rules.SLIME | Rules.SHRINKING,
		[{"id": 1}], track, circuit, Surface.new(track))
	var state := {"id": 1, "lap": 3, "debris": [2, 0, 0, 0, 180], "trail": [0, 0, 0, 0, -1, 48]}
	props.sync({"cars": [state]})
	_check(props.get_node("ServicePads") != null and props._debris[1].visible and props._trails[1].visible,
		"physical obstacles and repair signs")
	var paint := road.get_active_material(0) as ShaderMaterial
	_check(paint != pavement and is_equal_approx(paint.get_shader_parameter("lane_ratio"), .78), "race-local width")
	var weather := load("res://client/world/weather.gd").new() as Control
	root.add_child(weather)
	weather.setup(circuit, Rules.WEATHER | Rules.FOG)
	weather.tick(1200, DT)
	var sky: WorldEnvironment = circuit.get_node("Scenery/Sky")
	_check(sky.environment.fog_depth_end == 32 and weather._road.get_shader_parameter("precipitation") == Vector2.DOWN,
		"weather and constant fog coexist")
	state.lap = 1
	state.finish_ms = 1200
	props.sync({"cars": [state]})
	_check(not props._debris[1].visible and not props._trails[1].visible and
		weather._road.get_shader_parameter("lane_ratio") == 1.0, "finish cleanup and seek")
	weather.free()
	props.free()
	_check(road.get_active_material(0) == pavement, "no shared resource mutations")
	circuit.free()
	var fleet := load("res://client/driving/fleet.gd").new() as Node3D
	root.add_child(fleet)
	fleet.layers[1] = 2
	fleet.layers[2] = 4
	fleet.invisible = true
	var mask: int = fleet.camera_mask((1 << 15) | 7, 1, false)
	_check(mask & 2 and not mask & 4 and mask & (1 << 15), "invisible rivals preserve course and self")
	_check(fleet.camera_mask(mask, 1, true) == (1 << 15) | 1, "cockpit hides the driver's chassis")
	_check(Rules.invisible(540, Rules.INVISIBLE) and not Rules.invisible(720, Rules.INVISIBLE), "visibility clock")
	fleet.free()
