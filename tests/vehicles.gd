extends SceneTree
## godot --headless --path . --script res://tests/vehicles.gd

const Catalog := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Coachwork := preload("res://client/vehicles/coachwork.gd")
const CrashPanels := preload("res://client/vehicles/crash_panels.gd")
const RoadLight := preload("res://client/vehicles/road_light.gd")
const Rules := preload("res://client/game/rules.gd")
const Surface := preload("res://client/driving/surface.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	_check(not Catalog.cars.is_empty(), "Empty car catalog")
	var car := Vehicle.new()
	root.add_child(car)
	var silhouettes := {}
	var co_drivers := {}
	for model: String in Catalog.cars:
		var paint: Color = Catalog.PAINTS[int(Catalog.cars[model].paint)]
		car.setup(model, paint, true)
		car.animate(0.016, 0, 0, 0, 0, false)
		_check(car._spec.id == model, model + " selected a fallback mesh")
		var body := car._body.mesh
		_check(body.get_surface_count() == 1, model + " chassis must batch trim with paint")
		var arrays := body.surface_get_arrays(0)
		silhouettes[hash(arrays[Mesh.ARRAY_VERTEX])] = true
		co_drivers[hash(car._jelly.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])] = true
		var parts := {}
		var joints := {}
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			parts[roundi(uv.x)] = true
			joints[roundi(uv.y)] = true
		for id in [2, 3, 4, 5]:
			_check(id in parts, "%s missing paint, glass, lights or brakes" % model)
		var prop := model in ["oleng", "odong", "becak", "egg", "plow", "digger", "coffin", "desk"]
		for joint: int in Coachwork.Joint.values():
			var needed := true
			match joint:
				Coachwork.Joint.FORKS:
					needed = model == "fork"
				Coachwork.Joint.ACCESSORY:
					needed = prop
				Coachwork.Joint.CLOTH:
					needed = model == "carpet"
			_check(joints.has(joint) == needed, "%s incorrect joint %d" % [model, joint])
		var moving := model in ["skiff", "winch"]
		_check(parts.has(8) == moving, model + " missing attachment")
		var height := car.tag_height()
		var crown := car._spec.mount.y + car._jelly.mesh.get_aabb().end.y
		_check(height >= crown + .09 and height <= crown + .11, model + " label clearance")
		var count := 3 if model in ["peel", "becak", "bajaj"] else (5 if model == "chair" else 4)
		_check(car._wheels.instance_count == count, model + " missing wheels")
		_check(car._wheels.visible_instance_count == count, model + " hidden preview wheel")
		_check(not is_instance_valid(car._effects), model + " preview has race effects")

		car.set_effects(true)
		car.setup(model, paint)
		car.crash(0.2)
		car.animate(1.0 / 60.0, 16, 0.8, -0.7, 0.2, true)
		_check(car._body.mesh == body, model + " failed to reuse preview geometry")
		if moving:
			var angle: float = car._paint.get_shader_parameter("attachment_angle")
			_check(absf(angle) > .0001, model + " stationary attachment")
		if prop:
			var transform3d := Transform3D(car._paint.get_shader_parameter("prop_pose"))
			_check(transform3d.is_finite() and not transform3d.is_equal_approx(Transform3D.IDENTITY),
				model + " stationary prop")
		if model == "carpet":
			_check(absf(car._paint.get_shader_parameter("cloth_phase")) > .01, "still rug")
		_check(car._spin != 0 and car._steering < 0, model + " wheel movement")
		_check(not car._jelly._flying, model + " ejected on a minor bump")
		_check(car._damage.angles == Vector2.ZERO, model + " damaged on a minor bump")
		_jump(car, model)
		_missing_wheel(car, model, count)
		_condition(car, model, count)
		car.set_effects(false)
		_damage(car, model)
		var low := _impact(car, model, 30)
		var high := _impact(car, model, 120)
		_check(absf(high - low) < 0.08, model + " frame-rate-dependent ejection")
		_check(car.tag_height() == height, model + " unstable tag height")
	_check(silhouettes.size() == Catalog.cars.size(), "Duplicate chassis")
	_check(co_drivers.size() == Catalog.cars.size(), "Duplicate co-driver accessories")
	_averages()
	_road_fx(car)
	_cockpit()
	car.free()
	if not _failed:
		print("Vehicle checks passed for %d cars" % Catalog.cars.size())
	quit(1 if _failed else 0)


func _condition(car: Vehicle, model: String, count: int) -> void:
	car.repair()
	var fx := car._effects
	var strong := {"flat": 2, "pull": .14, "heat": 96., "temp": 96., "wear": 87., "tune": 36}
	car.set_condition(strong)
	car.animate(.064, 12., 0., -.63, .8, false)
	_check(car._flat == 2 and is_equal_approx(car._pull, .14), model + " wheel condition")
	_check(car._spring > 1. and fx._tyre_smoke > 1.5, model + " wear and suspension")
	_check(fx._vent.emitting, model + " engine steam")
	_check(car._door_open > .1 if model == "fridge" else car._door_open == 0., model + " cold cargo")
	car.set_condition({"lost": 3, "tune": 18, "debris": [1, 0, 0, 0, 15]})
	car.animate(.016, 21., -.11, .7, .2, false)
	_check(car._damage.bumper.state == CrashPanels.Piece.State.LOST, model + " bumper duplicated")
	_check(car._wheels.visible_instance_count == count - 1 and car._spring < 1., model + " loose wheel")
	_check(car._damage.tyre.state == CrashPanels.Piece.State.FLYING, model + " detached tire")
	_check(not fx._smoke[0].emitting and not fx._vent.emitting, model + " smoke from absent wheel")
	car.repair()
	car.set_condition({"lost": 4}, false)
	_check(car._wheels.visible_instance_count == count - 1 and not car._damage._wheel.visible,
		model + " replay seek repeated tire launch")
	car.set_missing_wheel(true)
	_check(car._wheels.visible_instance_count == count - 1, model + " modifier subtracted wheel twice")
	car.set_missing_wheel(false)
	car.repair()
	_check(car._wheels.visible_instance_count == count and car._flat == 0 and car._pull == 0.,
		model + " unrepaired damage")


func _averages() -> void:
	var sum := Vector4.ZERO
	var kilograms := 0
	for model in Catalog.cars.values():
		_check(int(model.layout) in [0, 1, 2], model.id + " invalid drivetrain")
		sum += Vector4(model.speed * 3.6, model.accel, model.turn, model.grip)
		kilograms += roundi(model.mass * 1000.)
	var mean := sum / Catalog.cars.size()
	_check(mean.distance_to(Vector4(100., 5., 2., 1.5)) < .001, "changed fleet averages")
	_check(is_equal_approx(float(kilograms) / Catalog.cars.size(), 1043.25), "changed mean mass")


func _road_fx(car: Vehicle) -> void:
	var sky := RoadLight.new()
	var state := {"id": 1, "x": 0., "z": 0., "vx": 0., "vz": -23., "steer": .9}
	var frame := {"tick": 540 + 390, "cars": [state, {"id": 2, "x": 3., "z": 0.},
		{"id": 4, "x": 8., "z": 0.}, {"id": 6, "x": 5., "z": 0.}]}
	car.setup("oleng", Color.GOLD)
	car.set_effects(true, 2)
	var view := car.driver_view
	sky.sync(frame, Rules.NIGHT, 1, 3)
	_check(sky.beam(1) and sky.beam(2) and sky.beam(6) and not sky.beam(4), "Headlight budget")
	for i in 3:
		car.surroundings(sky, state, .1, true)
	_check(view._lamp.visible and view.lights == Vector3(1., 0., 1.), "Night and right turn")
	view._lenses.layers = 4
	view._lamp.layers = 4
	view.light_road()
	_check(view._lenses.visible and view._lamp.layers == 1, "Cockpit headlights")
	frame.tick += 25
	sky.sync(frame, 0, 1, 1)
	car.surroundings(sky, state, .1, true)
	_check(view._lamp.layers == 4, "Headlights leaked into a different lens")
	_check(not sky.beam(2) and not view._lamp.visible and view.lights == Vector3.ZERO, "Day and blink off")
	state._tunnel = true
	car.surroundings(sky, state, .1, true)
	_check(view.tunnel and view._lamp.visible, "Tunnel lights")
	state._tunnel = false
	frame.director = {"start": 951, "end": 980, "hazard": "night"}
	sky.sync(frame, Rules.DIRECTOR, 1, 1)
	_check(sky.night, "Blackout light clock")
	frame.director.hazard = "storm"
	sky.sync(frame, Rules.DIRECTOR, 1, 1)
	car.surroundings(sky, state, .1, false)
	_check(not view._lamp.visible and view.windshield.x == 1., "Invisible rival in storm")
	var stroke := view.windshield.z
	frame.tick += 11
	sky.sync(frame, Rules.WEATHER, 1, 1)
	car.surroundings(sky, state, .1, true)
	_check(view.windshield.x == 1. and not is_equal_approx(view.windshield.z, stroke), "Rain sweep")
	car.repair()
	sky.sync(frame, 0, 1, 1)
	state._surface = Surface.MUD
	state.flat = 3
	state.burst = 120
	car.surroundings(sky, state, .1, true)
	car.set_condition(state)
	car.animate(.016, 23., .9, .2, .4, false)
	_check(view.windshield.y > .35 and view.burst and view.scraping > .7, "Mud and tire blowout")
	_check(car._effects._next_spark > 0., "Missing rim sparks")
	state.air = .2
	state._surface = Surface.DRY
	car.surroundings(sky, state, .1, true)
	_check(view.scraping == 0., "Airborne rim scrape")
	state.air = 0.
	state._surface = Surface.WATER
	frame.tick = 540
	sky.sync(frame, 0, 1, 1)
	car.surroundings(sky, state, .1, true)
	_check(view.windshield.x == 1. and view.lights == Vector3(0., 1., 1.), "Splash and hazards")
	car.set_effects(false)
	car.surroundings(sky, state, .1, true)
	_check(view.windshield == Vector4.ZERO and not view._lenses.visible, "Optional particles off")
	car.repair()
	_check(view.lights == Vector3.ZERO and view.corner == 0 and not view.burst, "Recovered light state")


func _cockpit() -> void:
	var fleet = load("res://client/driving/fleet.gd").new()
	var camera = load("res://client/driving/chase_camera.gd").new()
	root.add_child(fleet)
	root.add_child(camera)
	var body := Vehicle.new()
	fleet.add_child(body)
	body.setup("trans", Color.BLUE)
	fleet.vehicles[3] = body
	fleet.layers[3] = 2
	var state := {"id": 3, "x": 0., "y": 0., "z": 0., "yaw": 0., "fall": 0., "air": 0.,
		"vx": 10., "vz": 0., "vy": 0., "steer": -.4, "recoveries": 0, "roll": 0.}
	camera.mode_override = 3
	camera.follow(state, Vector3.ZERO, .2, 1. / 60., false, [state], fleet)
	_check(camera._inside and camera._instruments.visible, "cockpit instruments")
	_check((camera.cull_mask & 2) == 0 and (camera.cull_mask & 4) != 0, "cockpit layer mask")
	var settings := root.get_node("Profile")
	var saved_shake: bool = settings.shake
	var saved_fx: bool = settings.effects
	settings.shake = true
	settings.effects = true
	state.tune = 4
	state.braking = true
	state.vz = -11.
	state._surface = Surface.WATER
	body.surroundings(RoadLight.new(), state, .016, true)
	for i in 20:
		camera.follow(state, Vector3.ZERO, .2, 1. / 60., false, [state], fleet)
	var instruments = camera._instruments
	_check(instruments._glass.visible and instruments._readout.gear == 4 and instruments._readout.rpm > 0,
		"Dashboard gear, revs and film")
	_check(instruments._friend._brace > .9, "Passenger failed to brace")
	state.vz = 4.
	camera.follow(state, Vector3.ZERO, .2, 1. / 60., false, [state], fleet)
	_check(instruments._readout.gear == -1, "Dashboard reverse")
	camera.hit(.8, Vector3.LEFT)
	_check(camera._jolt(0., .01).x > .1, "Left recoil")
	camera.hit(.8, Vector3.RIGHT)
	_check(camera._jolt(0., .01).x < -.1, "Right recoil")
	settings.shake = false
	_check(camera._jolt(0., .01) == Vector3.ZERO, "Shake preference")
	settings.shake = saved_shake
	settings.effects = saved_fx
	camera.follow(state, Vector3.ZERO, .2, 1. / 60., true, [state], fleet)
	_check(not camera._instruments.visible, "instruments on look back")
	camera.reset_follow()
	_check(not camera._inside and (camera.cull_mask & 2) != 0, "cockpit exit")
	camera.free()
	fleet.free()


func _jump(car: Vehicle, model: String) -> void:
	var fx := car._effects
	var dt := 1.0 / 60.0
	for frame in 20:
		car.position.z -= 36.0 * dt
		car.animate(dt, 36.0, 0.9, -0.7, 0.2, false)
	_check(fx._tracing and fx._cursor > 0, model + " missing drift marks")
	_check(car._jelly._head.x < -0.25, model + " co-driver missing lateral sway")
	var spin := car._spin
	for frame in 6:
		car.position.x -= 24.0 * dt
		car.animate(dt, 0.0, 0.0, -1.0, 0.0, false, -24.0)
	_check(fx._tracing and fx._smoke[0].emitting, model + " lost broadside skids")
	_check(is_equal_approx(car._spin, spin), model + " sideways movement rolled the wheels")
	var last_mark := fx._cursor
	for frame in 45:
		car.set_airborne(2.0)
		car.position.z -= 36.0 * dt
		car.animate(dt, 36.0, 0.9, -0.7, 0.0, true)
	_check(not car._shadow.visible, model + " shadow stuck to airborne car")
	_check(not fx._tracing and last_mark == fx._cursor, model + " airborne skid marks")
	_check(not fx._smoke[0].emitting, model + " airborne smoke")
	_check(car._wheel_y.dot(Vector4.ONE) < -0.4, model + " missing wheel droop")
	_check(car._jelly._offset.y > 0.3, model + " co-driver stuck to roof")
	car.set_airborne(0.0)
	car.landing(1.0)
	_check(car._shadow.visible and fx._dust.emitting, model + " landing effects")
	var low := 0.0
	var high := 0.0
	var squash := 0.0
	for frame in 90:
		car.animate(dt, 0.0, 0.0, 0.0, 0.0, false)
		low = minf(low, car._body.position.y)
		high = maxf(high, car._body.position.y)
		squash = minf(squash, car._jelly._head.y)
	_check(low < -0.09 and high > 0.017, model + " missing landing rebound")
	_check(squash < -0.27 and car._jelly._offset.length() < 0.01, model + " landing squash")


func _missing_wheel(car: Vehicle, model: String, count: int) -> void:
	car.set_missing_wheel(true)
	car.setup(model, Color.WHITE)
	_check(car._wheels.visible_instance_count == count - 1, model + " wheel restored on swap")
	car.animate(.033, 20., -.8, .7, 0., true)
	var smoke := car._effects._smoke
	_check(not smoke[1].emitting, model + " smoke from missing wheel")
	_check(smoke[0].emitting == (model not in ["peel", "becak"]), model + " incorrect rear tyre smoke")
	car.set_missing_wheel(false)
	car.animate(.033, 20., -.8, .7, 0., true)
	_check(car._wheels.visible_instance_count == count, model + " wheel not restored")
	_check(smoke[0].emitting and smoke[1].emitting == (model not in ["peel", "becak"]),
		model + " rear tyre smoke")
	car.repair()
	_check(not car._effects._tracing, model + " recovery left traces")


func _damage(car: Vehicle, model: String) -> void:
	car.setup(model, Color.WHITE)
	var damage := car._damage
	var parts := car._assembly.get_child_count()
	car.crash(.4, Vector3.LEFT)
	car.animate(.05, 0., 0., 0., 0., false)
	_check(damage.angles.x == 0. and damage.angles.y > .15, model + " wrong door loosened")
	_check(damage.crumple.x == 0. and damage.crumple.y > 0., model + " wrong side creased")
	_check(car._bent.w > 0., model + " missing damaged wheel")
	_check(damage.bumper.state == CrashPanels.Piece.State.INTACT, model + " bumper lost too early")
	car.crash(.6, Vector3.BACK)
	car.animate(.1, 0., 0., 0., 0., false)
	_check(damage.hood.state == CrashPanels.Piece.State.INTACT, model + " hood lost too early")
	_check(damage.crumple.z > .25 and damage.crumple.w == 0., model + " wrong end creased")
	_check(damage.bumper.state == CrashPanels.Piece.State.FLYING, model + " bumper stayed attached")
	if model == "fork":
		var raised: float = car._paint.get_shader_parameter("fork_lift")
		_check(raised > .75, "forklift failed to raise the forks on a head-on hit")
	car.crash(1., Vector3.RIGHT)
	var start := damage.hood.center
	car.transform = Transform3D(Basis(Vector3.UP, .75).scaled(Vector3.ONE * 1.45), car.position)
	car.position.x += 3.
	car.animate(.025, 0., 0., 0., 0., false)
	_check(damage.hood.center.distance_to(start) < .4, model + " debris stuck to spinning car")
	var transform3d: Projection = car._paint.get_shader_parameter("hood_pose")
	var center := car._body.global_transform * Transform3D(transform3d) * car._spec.hood_center
	_check(center.distance_to(damage.hood.center) < .001, model + " misplaced hood on growth")
	for i in 40:
		car.crash(1., Vector3.RIGHT)
		car.animate(.05, 27., 1., -1., 1., false)
	_check(damage.hood.state == CrashPanels.Piece.State.LOST, model + " recycled flying hood")
	_check(damage.bumper.state == CrashPanels.Piece.State.LOST, model + " recycled bumper")
	_check(car._assembly.get_child_count() == parts, model + " pile-up allocated scene nodes")
	_check(damage.crumple.x == 1. and damage.roof_drop > .03 and damage.roof_drop < .25 and
		car._jelly.roof_drop == damage.roof_drop, model + " roof compression")
	car.repair()
	_check(damage.crumple == Vector4.ZERO and damage.roof_drop == 0., model + " bent body after repair")
	_check(damage.angles == Vector2.ZERO and car._bent == Vector4.ZERO, model + " broken repair")
	_check(damage.hood.state == CrashPanels.Piece.State.INTACT, model + " hood missing after repair")
	_check(damage.bumper.state == CrashPanels.Piece.State.INTACT, model + " bumper missing after repair")
	_check(not car._jelly._flying and car._jelly._offset == Vector3.ZERO, model + " missing slime")
	car.transform = Transform3D.IDENTITY


func _impact(car: Vehicle, model: String, hz: int) -> float:
	car.setup(model, Color.WHITE)
	car.crash(1.0, Vector3(1, 0, 0.21))
	var peak := 0.0
	var sideways := 0.0
	var bounce := 0.0
	var roll := 0.0
	var tumbled := false
	for frame in 4 * hz:
		if frame == hz / 3:
			car.crash(0.68, Vector3.BACK)
		elif frame == hz:
			car.set_wheel_heights(Vector4(0.11, 0.12, 0, 0))
		elif frame == hz + hz / 2:
			car.set_wheel_heights(Vector4.ZERO)
		var drive := 1.0 if frame < 2 * hz else 0.0
		car.animate(1.0 / hz, 27 * drive, 0.8 * drive, -0.7 * drive, 0.1 * drive, false)
		if not car._jelly.transform.is_finite() or not car._body.transform.is_finite():
			_check(false, model + " nonfinite transform")
			break
		peak = maxf(peak, car._jelly._offset.y)
		sideways = maxf(sideways, -car._jelly._offset.x)
		if not car._jelly._flying:
			bounce = maxf(bounce, car._jelly._offset.y)
		tumbled = tumbled or car._jelly.basis.y.y < -0.4
		roll = maxf(roll, absf(car._body.rotation.z))
	_check(peak > 1.8 and peak < 2.5, model + " ejection height")
	_check(sideways > 1.95 and sideways < 2.6, model + " lateral ejection")
	_check(bounce > .21 and bounce < .41, model + " ejection rebound")
	_check(tumbled and car._jelly.basis.y.y > 0.99, model + " tumble and recovery")
	_check(roll > 0.14 and roll < 0.45, model + " suspension roll")
	_check(car._chassis_y.length() < 0.005, model + " suspension failed to settle")
	_check(car._jelly._offset.length() < 0.005, model + " co-driver failed to return")
	return peak


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
