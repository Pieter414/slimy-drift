extends Node3D
## The simulation runs on the circuit's horizontal projection. Sample the
## surface under each car for pitch, wheel travel and the chase camera.
signal hit(id: int, power: float)
signal landed(id: int, power: float)
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const RoadSurface := preload("res://client/driving/road_surface.gd")
const CORNERS := [Vector2(-.86, -1.35), Vector2(.86, -1.35), Vector2(-.86, 1.35), Vector2(.86, 1.35)]
const CENTER_HEIGHT := 0.72

var vehicles := {}
var road := {}
var layers: Dictionary[int, int] = {}
var surface: RoadSurface
var size_factor := 1.0
var _motion := {}
var _ghost: Vehicle
var _circuit: Circuit
var _bounces := {}


func setup(track: Dictionary, players: Array[Dictionary], circuit: Circuit) -> void:
	_circuit = circuit
	surface = RoadSurface.new(track)
	for p in players:
		var car := Vehicle.new()
		car.name = "Car%d" % p.id
		add_child(car)
		car.set_effects(Profile.effects)
		car.setup(p.car, Data.PAINTS[p.paint], false, p.get("style", 0))
		# A captain can be seat 20. Reserve layer 1 for the circuit and
		# allocate one bit per physical car, independent of seat numbering.
		layers[p.id] = 1 << (vehicles.size() + 1)
		for part in car.find_children("*", "VisualInstance3D", true, false):
			part.layers = layers[p.id]
		vehicles[p.id] = car
		_motion[p.id] = {"velocity": Vector3.ZERO, "crash": 0.0, "recoveries": 0, "air": 0.0}
	Profile.changed.connect(_effects)


func _effects() -> void:
	for car in vehicles.values():
		car.set_effects(Profile.effects)


func add_ghost(model: String) -> void:
	_ghost = Vehicle.new()
	_ghost.name = "PersonalBest"
	add_child(_ghost)
	_ghost.setup(model, Color.WHITE, true)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.34, 1.0, 0.83, 0.30)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for piece in _ghost.find_children("*", "GeometryInstance3D", true, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if piece.name == "ContactShadow":
			piece.hide()
		else:
			piece.material_override = mat
	_ghost.hide()


func move_ghost(pose: Dictionary, driver: Dictionary, challenge := false) -> void:
	if not _ghost:
		return
	_ghost.visible = (challenge or Profile.show_ghost) and not pose.is_empty() and Vector2(
		pose.x - driver.x, pose.z - driver.z
	).length_squared() > 2.5
	if _ghost.visible:
		_ghost.transform = _project(0, pose).scaled_local(Vector3.ONE * size_factor)


func _project(id: int, s: Dictionary) -> Transform3D:
	var hint: int = road[id].segment if id in road else -1
	var near := surface.sample(Vector2(s.x, s.z), hint)
	var height: float = near.height
	var slope: float = near.slope
	var normal := Vector3(-near.tangent.x * slope, 1, -near.tangent.y * slope).normalized()
	var heading := Drive.forward(s.yaw)
	var forward := Vector3(heading.x, 0, heading.y).slide(normal).normalized()
	near.grade = slope * heading.dot(near.tangent)
	road[id] = near
	var pose := Basis(forward.cross(normal), normal, -forward)
	if s.air > 0:
		# A spinning body can rotate through a complete forward somersault.
		pose = Basis.from_euler(Vector3(s.pitch, s.yaw, s.fall * 6.0))
		height = s.y
	if s.fall > 0:
		return _tumble(id, s, pose)
	_bounces.erase(id)
	return Transform3D(pose, Vector3(s.x, height + 0.022, s.z))


## Draw a single rebound without modifying the server's airborne trajectory.
## Use the center of the chassis as its pivot so an upside-down car lands on
## its roof. Once it hits, drag slows the horizontal slide.
func _tumble(id: int, s: Dictionary, pose: Basis) -> Transform3D:
	var center := Vector3(s.x, s.y + CENTER_HEIGHT * size_factor, s.z)
	var bounce: Dictionary = _bounces.get(id, {})
	var age := 0.0
	if not bounce.is_empty():
		age = maxf(0.0, s.fall - bounce.time)
		if age > 0.001:
			var travel := (1.0 - exp(-4.0 * age)) / (4.0 * age)
			center.x = lerpf(bounce.point.x, center.x, travel)
			center.z = lerpf(bounce.point.z, center.z, travel)
	var hit := _circuit.valley_surface(center)
	if not hit.is_empty():
		var up: Vector3 = hit.normal
		var axes := (pose.inverse() * up).abs()
		var radius := (0.22 + axes.dot(Vector3(0.71, 0.5, 1.57))) * size_factor
		var floor_y: float = hit.position.y + radius / maxf(0.65, up.y)
		if bounce.is_empty() and center.y <= floor_y:
			var kick := clampf(-s.get("vy", -11.0) * 0.56, 3.5, 9.0)
			bounce = {"point": center, "time": s.fall, "speed": kick, "y": floor_y}
			_bounces[id] = bounce
		if not bounce.is_empty():
			var arc: float = bounce.y + age * (bounce.speed - 0.5 * Drive.GRAVITY * age)
			center.y = maxf(floor_y, arc)
	return Transform3D(pose, center - pose.y * CENTER_HEIGHT * size_factor)


func _contacts(transform_on_road: Transform3D, near: Dictionary) -> Vector4:
	var heights := Vector4.ZERO
	if absf(near.slope) < 0.003:
		return heights
	for k in 4:
		var corner: Vector2 = CORNERS[k]
		var p := transform_on_road * Vector3(corner.x, 0, corner.y)
		# The stripes are paint. Treating each as a raised bump made the
		# suspension oscillate continuously even out on the grass.
		var h := surface.height_at(Vector2(p.x, p.z), near.segment)
		heights[k] = clampf((h + 0.022 - p.y) / size_factor, -0.13, 0.13)
	return heights


func cut() -> void:
	# A replay seek is a cut, never a high-speed physical displacement.
	road.clear()
	_bounces.clear()
	if _ghost:
		_ghost.hide()
	for id in vehicles:
		_motion[id] = {"velocity": Vector3.ZERO, "crash": 0.0, "recoveries": 0, "air": 0.0}
		vehicles[id].reset_physics_interpolation()


func move_car(s: Dictionary, dt: float, is_local := true) -> void:
	var car: Vehicle = vehicles[s.id]
	# The server takes finished cars out of collisions at the line.
	# A parked rival there would hide the final ring from following drivers.
	car.visible = is_local or s.finish_ms == 0
	if not car.visible:
		return
	var prev: Dictionary = _motion[s.id]
	var first: bool = s.id not in road
	var bounced := _bounces.has(s.id)
	var pose := _project(s.id, s)
	car.transform = pose.scaled_local(Vector3.ONE * size_factor)
	if not bounced and s.id in _bounces:
		var strength: float = _bounces[s.id].speed / 9.0
		car.crash(strength)
		landed.emit(s.id, strength)
	var reset: bool = first or s.recoveries != prev.recoveries
	if reset:
		car.reset_physics_interpolation()
	var velocity := Vector3(s.vx, s.vy, s.vz)
	if s.fall > 0 and Profile.effects:
		_circuit.props.knock(car.position + car.basis.y * CENTER_HEIGHT, velocity)
	var local := pose.basis.inverse() * velocity
	var change: Vector3 = pose.basis.inverse() * (velocity - prev.velocity)
	var acceleration := clampf(-change.z / (dt * 18.0), -1, 1)
	if s.crash > prev.crash + 0.08:
		car.crash(s.crash, change)
		hit.emit(s.id, s.crash)
	if s.air > 0:
		car.set_airborne(maxf(0.08, absf(s.y - road[s.id].height)))
	else:
		car.set_airborne(0.0)
		car.set_wheel_heights(_contacts(car.transform, road[s.id]))
		if prev.air > 0.05 and not reset:
			var power := clampf((s.vy - prev.velocity.y) / 12.0, 0.25, 1.0)
			car.landing(power)
			landed.emit(s.id, power)
	car.animate(dt, -local.z, s.steer, signf(local.x) * s.drifting, acceleration, s.braking, local.x)
	prev.velocity = velocity
	prev.crash = s.crash
	prev.recoveries = s.recoveries
	prev.air = s.air
