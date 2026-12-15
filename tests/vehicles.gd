extends SceneTree
## godot --headless --path . --script res://tests/vehicles.gd

const Catalog := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Coachwork := preload("res://client/vehicles/coachwork.gd")
const CrashPanels := preload("res://client/vehicles/crash_panels.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(10.0).timeout.connect(func(): quit(1))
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
		for joint: int in Coachwork.Joint.values():
			var needed := joint != Coachwork.Joint.FORKS or model == "fork"
			_check(joints.has(joint) == needed, "%s incorrect joint %d" % [model, joint])
		var moving := model in ["skiff", "winch"]
		_check(parts.has(8) == moving, model + " missing attachment")
		var height := car.tag_height()
		var crown := car._spec.mount.y + car._jelly.mesh.get_aabb().end.y
		_check(height >= crown + .09 and height <= crown + .11, model + " label clearance")
		var count := 3 if model == "peel" else (5 if model == "chair" else 4)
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
		_check(car._spin != 0 and car._steering < 0, model + " wheel movement")
		_check(not car._jelly._flying, model + " ejected on a minor bump")
		_check(car._damage.angles == Vector2.ZERO, model + " damaged on a minor bump")
		_jump(car, model)
		_missing_wheel(car, model, count)
		car.set_effects(false)
		_damage(car, model)
		var low := _impact(car, model, 30)
		var high := _impact(car, model, 120)
		_check(absf(high - low) < 0.08, model + " frame-rate-dependent ejection")
		_check(car.tag_height() == height, model + " unstable tag height")
	_check(silhouettes.size() == Catalog.cars.size(), "Duplicate chassis")
	_check(co_drivers.size() == Catalog.cars.size(), "Duplicate co-driver accessories")
	car.free()
	if not _failed:
		print("Vehicle checks passed for %d cars" % Catalog.cars.size())
	quit(1 if _failed else 0)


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
	_check(smoke[0].emitting == (count > 3), model + " incorrect rear tyre smoke")
	car.set_missing_wheel(false)
	car.animate(.033, 20., -.8, .7, 0., true)
	_check(car._wheels.visible_instance_count == count, model + " wheel not restored")
	_check(smoke[0].emitting and smoke[1].emitting == (count > 3), model + " rear tyre smoke")
	car.repair()
	_check(not car._effects._tracing, model + " recovery left traces")


func _damage(car: Vehicle, model: String) -> void:
	car.setup(model, Color.WHITE)
	var damage := car._damage
	var parts := car._assembly.get_child_count()
	car.crash(.4, Vector3.LEFT)
	car.animate(.05, 0., 0., 0., 0., false)
	_check(damage.angles.x == 0. and damage.angles.y > .15, model + " wrong door loosened")
	_check(car._bent.w > 0., model + " missing damaged wheel")
	_check(damage.bumper.state == CrashPanels.Piece.State.INTACT, model + " bumper lost too early")
	car.crash(.6, Vector3.BACK)
	car.animate(.1, 0., 0., 0., 0., false)
	_check(damage.hood.state == CrashPanels.Piece.State.INTACT, model + " hood lost too early")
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
	car.repair()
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
