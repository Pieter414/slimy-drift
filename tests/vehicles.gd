extends SceneTree
## godot --headless --path . --script res://tests/vehicles.gd

const Catalog := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")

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
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			parts[roundi(uv.x)] = true
		for id in [2, 3, 4, 5]:
			_check(id in parts, "%s missing paint, glass, lights or brakes" % model)
		var moving := model in ["skiff", "winch"]
		_check(parts.has(8) == moving, model + " missing attachment")
		var height := car.tag_height()
		var crown := car._spec.mount.y + car._jelly.mesh.get_aabb().end.y
		_check(height >= crown + .09 and height <= crown + .11, model + " label clearance")
		_check(car._wheels.instance_count == 4, model + " missing wheels")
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
		_jump(car, model)
		car.set_effects(false)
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


func _impact(car: Vehicle, model: String, hz: int) -> float:
	car.setup(model, Color.WHITE)
	car.crash(1.0, Vector3(1, 0, 0.21))
	var peak := 0.0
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
		tumbled = tumbled or car._jelly.basis.y.y < -0.4
		roll = maxf(roll, absf(car._body.rotation.z))
	_check(peak > 1.8 and peak < 2.5, model + " ejection height")
	_check(tumbled and car._jelly.basis.y.y > 0.99, model + " tumble and recovery")
	_check(roll > 0.14 and roll < 0.45, model + " suspension roll")
	_check(car._chassis_y.length() < 0.005, model + " suspension failed to settle")
	_check(car._jelly._offset.length() < 0.005, model + " co-driver failed to return")
	return peak


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
