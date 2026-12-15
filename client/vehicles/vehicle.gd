extends Node3D
## Visual vehicle. The race owns the root transform. All suspension and
## co-driver motion below this node is cosmetic and uses metres, radians and seconds.
## Local -Z is forward, +X is right, and Y=0 is the tyre contact plane.

const Spec := preload("res://client/vehicles/car_spec.gd")
const CarMesh := preload("res://client/vehicles/car_mesh.gd")
const SportMesh := preload("res://client/vehicles/sport_mesh.gd")
const TunerMesh := preload("res://client/vehicles/tuner_mesh.gd")
const ServiceMesh := preload("res://client/vehicles/service_mesh.gd")
const NoveltyMesh := preload("res://client/vehicles/novelty_mesh.gd")
const UtilityMesh := preload("res://client/vehicles/utility_mesh.gd")
const WheelMesh := preload("res://client/vehicles/wheel_mesh.gd")
const Jelly := preload("res://client/vehicles/jelly_driver.gd")
const Style := preload("res://client/game/driver_style.gd")
const Effects := preload("res://client/vehicles/tyre_effects.gd")
const CrashPanels := preload("res://client/vehicles/crash_panels.gd")
const PAINT := preload("res://client/vehicles/car_paint.gdshader")
const SHADOW := preload("res://client/vehicles/contact_shadow.gdshader")
const LEFT_RIGHT := Vector4(-1, 1, -1, 1)
const FRONT_BACK := Vector4(1, 1, -1, -1)
const PIVOT := Vector3(0, 0.43, 0)

# Each design shares geometry across paint choices, previews and races.
static var _shells: Dictionary[String, ArrayMesh] = {}
static var _rims: Dictionary[String, ArrayMesh] = {}

var _spec: Spec
var _style := 0
var _assembly: Node3D
var _body: MeshInstance3D
var _wheels: MultiMesh
var _jelly: Jelly
var _paint: ShaderMaterial
var _shadow: MeshInstance3D
var _preview := false
var _effects_enabled := true
var _particle_level := 2
var _effects: Effects
var _spin := 0.0
var _steering := 0.0
var _travel := 0.0
var _air_height := 0.0
var _contact := Vector4.ZERO
var _wheel_y := Vector4.ZERO
var _wheel_v := Vector4.ZERO
var _chassis_y := Vector4.ZERO
var _chassis_v := Vector4.ZERO
var _braking := false
var _swing := 0.0
var _swing_velocity := 0.0
var _tag_height := 0.0
var _missing_wheel := false
var _bent := Vector4.ZERO
var _damage: CrashPanels
var _velocity := Vector3.ZERO


static func prepare_meshes(model_id: String) -> void:
	if _shells.has(model_id):
		return
	var spec := Spec.new(model_id)
	var builder: CarMesh
	match spec.id:
		"papaya", "zed", "pony", "derby", "sting":
			builder = SportMesh.new()
		"rsr", "bull", "soup", "brick":
			builder = TunerMesh.new()
		"bus", "sundae":
			builder = ServiceMesh.new()
		"peel", "cart", "fork", "chair":
			builder = NoveltyMesh.new()
		"pip", "winch", "skiff":
			builder = UtilityMesh.new()
		_:
			builder = CarMesh.new()
	_shells[model_id] = builder.make(spec)
	_rims[model_id] = WheelMesh.new().make(spec)
	Jelly.prepare_mesh(model_id)


func setup(model_id: String, paint: Color, preview: bool = false, style := 0) -> void:
	if _assembly:
		_assembly.free()
	_spec = Spec.new(model_id)
	_style = style
	_preview = preview
	_spin = 0.0
	_steering = 0.0
	_travel = 0.0
	_air_height = 0.0
	_braking = false
	_swing = 0.
	_swing_velocity = 0.
	_contact = Vector4.ZERO
	_wheel_y = Vector4.ZERO
	_wheel_v = Vector4.ZERO
	_chassis_y = Vector4.ZERO
	_chassis_v = Vector4.ZERO
	_bent = Vector4.ZERO
	_velocity = Vector3.ZERO
	_assembly = Node3D.new()
	_assembly.name = "RunningGear"
	add_child(_assembly)
	prepare_meshes(_spec.id)

	_paint = ShaderMaterial.new()
	_paint.shader = PAINT
	_paint.set_shader_parameter("paint", paint)
	_paint.set_shader_parameter("pivot", _spec.pivot)
	_paint.set_shader_parameter("livery", Style.read(style, "livery"))
	_paint.set_shader_parameter("sticker", Style.read(style, "decal"))
	_paint.set_shader_parameter("number", Style.read(style, "number"))
	var deck := _spec.at(0.0).z
	var badge := Vector3(0., .5 * (deck + _spec.floor_y), clampf(deck - _spec.floor_y - .25, .34, .52))
	# Move the badge forward of the speedster's intake and the tow truck's
	# toolbox. The third component sets its diameter in world metres.
	if model_id == "papaya":
		badge = Vector3(-.376, .46, .383)
	elif model_id == "winch":
		badge = Vector3(-.51, .777, .46)
	elif model_id == "bus":
		badge = Vector3(-.831, .606, .47)
	elif model_id == "sundae":
		badge = Vector3(-.529, .596, .469)
	elif model_id == "peel":
		badge = Vector3(.068, .605, .372)
	elif model_id == "cart":
		badge = Vector3(-.16, 1.071, .456)
	elif model_id == "fork":
		badge = Vector3(.183, .659, .44)
	elif model_id == "chair":
		badge = Vector3(.03, 1.192, .18)
	_paint.set_shader_parameter("badge", badge)
	_body = MeshInstance3D.new()
	_body.name = "Chassis"
	_body.mesh = _shells[_spec.id]
	_body.material_override = _paint
	_assembly.add_child(_body)
	_damage = CrashPanels.new(_spec, _body, _paint)

	_wheels = MultiMesh.new()
	_wheels.transform_format = MultiMesh.TRANSFORM_3D
	_wheels.mesh = _rims[_spec.id]
	_wheels.instance_count = _spec.wheel_count
	_wheels.visible_instance_count = _spec.wheel_count - int(_missing_wheel)
	var tyres := MultiMeshInstance3D.new()
	tyres.name = "Wheels"
	tyres.multimesh = _wheels
	tyres.material_override = _paint
	_assembly.add_child(tyres)
	_pose()

	_jelly = Jelly.new()
	_jelly.name = "CoDriver"
	_body.add_child(_jelly)
	_jelly.setup(_spec, preview, style)
	_tag_height = _spec.mount.y + _jelly.mesh.get_aabb().end.y + .10
	_add_shadow()
	set_effects(_effects_enabled)


## Fixed at the rest pose. Impacts can launch the slime without moving its label.
func tag_height() -> float:
	return _tag_height


## The last MultiMesh instance is the right rear caster, or the only
## rear tyre on a three-wheeler. Model swaps preserve the active rule.
func set_missing_wheel(enabled: bool) -> void:
	_missing_wheel = enabled
	if _wheels:
		_wheels.visible_instance_count = _spec.wheel_count - int(enabled)
	if is_instance_valid(_effects):
		_effects.missing_wheel = enabled


## A recovery or replay cut starts with clean bodywork. Damage is cosmetic
## and never changes steering, collision radius, checkpoint or finish order.
func repair() -> void:
	_bent = Vector4.ZERO
	_velocity = Vector3.ZERO
	_contact = Vector4.ZERO
	_wheel_y = Vector4.ZERO
	_wheel_v = Vector4.ZERO
	_chassis_y = Vector4.ZERO
	_chassis_v = Vector4.ZERO
	if _jelly:
		_jelly.reset_motion()
	if _damage:
		_damage.reset()
	if is_instance_valid(_effects):
		_effects.cut()


func _add_shadow() -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	var plane := PlaneMesh.new()
	plane.size = Vector2(_spec.track * 2.0 + 1.24, _spec.tail - _spec.nose + 1.13)
	_shadow.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = SHADOW
	_shadow.material_override = mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position.y = 0.019
	_assembly.add_child(_shadow)


## Per-corner ground offsets in local metres, ordered FL, FR, RL, RR.
func set_wheel_heights(heights: Vector4) -> void:
	_contact = heights
	if _shadow:
		_shadow.position.y = heights.dot(Vector4.ONE) * 0.25 + 0.019
		_shadow.basis = _tilt(heights)


## The fleet moves the root. Use positive ground clearance in metres during
## jumps and falls, zero when the tyres are in contact with the circuit.
func set_airborne(height: float) -> void:
	_air_height = maxf(height, 0.0)
	if _shadow and not _preview:
		_shadow.visible = _air_height == 0.0


## Normalized impact on touchdown. The tyres stop first, the shell and
## co-driver keep travelling downwards and rebound on independent springs.
func landing(power: float) -> void:
	if not _assembly:
		return
	set_airborne(0.0)
	var amount := clampf(power, 0.0, 1.0)
	_wheel_y = _contact
	_wheel_v = Vector4.ONE * 0.75 * amount
	_chassis_v -= (Vector4.ONE * 3.76 + FRONT_BACK * 0.92) * amount
	_jelly.landing(amount)
	if is_instance_valid(_effects):
		_effects.landing(amount)


func set_effects(enabled: bool, density := -1) -> void:
	_effects_enabled = enabled
	if density >= 0 and _particle_level != density:
		_particle_level = density
		if is_instance_valid(_effects):
			_effects.free()
			_effects = null
	if not _assembly or _preview:
		return
	_damage.density = _particle_level
	if enabled and not is_instance_valid(_effects):
		_effects = Effects.new()
		_effects.name = "TyreEffects"
		_assembly.add_child(_effects)
		_effects.setup(_spec, _style, _particle_level)
		_effects.missing_wheel = _missing_wheel
	elif not enabled and is_instance_valid(_effects):
		_effects.free()
		_effects = null


func animate(
	delta: float, speed_mps: float, steer: float, slip: float, acceleration: float, braking: bool,
	side_mps := 0.0
) -> void:
	if not _assembly:
		return
	# A paused tab can return with seconds of elapsed wall time.
	var dt := clampf(delta, 0.0, 0.1)
	# Wheels turn along the chassis, but a sideways slide still throws
	# the passenger around and leaves tire marks at full travel speed.
	var travel := Vector2(speed_mps, side_mps).length()
	var speed := clampf(travel / 18.0, 0.0, 1.0)
	# Lateral grip acts against the side slip, including while countersteering.
	var lateral := clampf(steer * speed - slip * 0.85, -1.0, 1.0)
	var longitudinal := -speed if braking else acceleration
	_spin = fposmod(_spin - speed_mps * dt / _spec.radius, TAU)
	_travel = fposmod(_travel + speed_mps * dt, 1024.0)
	if _spec.id == "winch":
		# A short, lightly damped pendulum trails each change of direction.
		_swing_velocity += (-7. * lateral - 24. * sin(_swing) - 2.8 * _swing_velocity) * dt
		_swing = clampf(_swing + _swing_velocity * dt, -.75, .75)
		_paint.set_shader_parameter("attachment_angle", _swing)
	elif _spec.id == "skiff":
		_paint.set_shader_parameter("attachment_angle", -_spin * 2.)
	_steering = lerpf(_steering, -steer * 0.518, 1.0 - exp(-16.0 * dt))
	if braking != _braking:
		_braking = braking
		_paint.set_shader_parameter("braking", 1.0 if braking else 0.0)
	var load_shift := LEFT_RIGHT * lateral * 0.105 + FRONT_BACK * longitudinal * 0.084
	_suspension(dt, speed, load_shift)
	_pose()
	if not _preview:
		var pose := global_transform if is_inside_tree() else transform
		_velocity = pose.basis.orthonormalized() * Vector3(side_mps, 0., -speed_mps)
		_damage.animate(dt, pose, lateral, speed)
	var heave := _chassis_v.dot(Vector4.ONE) * 0.25
	var force := Vector3(
		-0.385 * lateral + 0.07 * slip, -heave * 0.073, longitudinal * 0.21 + speed * 0.11
	)
	_jelly.animate(dt, force, speed, slip, _air_height)
	if is_instance_valid(_effects):
		_effects.animate(dt, travel, slip, braking, _contact, _air_height > 0.0)


func _suspension(delta: float, speed: float, load_shift: Vector4) -> void:
	var road := _contact
	if _air_height > 0.0:
		road = -Vector4.ONE * minf(_air_height, 0.157)
		load_shift *= 0.14
	elif not _preview:
		var ripple := Vector4(
			sin(_travel * 2.2), cos(_travel * 3.1), cos(_travel * 2.2), sin(_travel * 3.1)
		)
		road += ripple * speed * 0.012
	# Each corner has an unsprung wheel mass and a slower sprung chassis
	# mass. F/m = k*(rest - x) - c*v. Small steps bound the stiff tyre mode.
	var steps := maxi(ceili(delta * 120.0), 1)
	var dt := delta / steps
	for _step in steps:
		_wheel_v += ((road - _wheel_y) * 659.0 - _wheel_v * 38.0) * dt
		_wheel_y += _wheel_v * dt
		var deflection := load_shift - _chassis_y
		if _air_height == 0.0:
			deflection += _wheel_y
		_chassis_v += (deflection * 143.0 - _chassis_v * 9.9) * dt
		_chassis_y += _chassis_v * dt
		# Finite spring travel keeps stacked contacts from pulling the shell
		# away from the wheels in a pile-up.
		_chassis_y = _chassis_y.clamp(
			_wheel_y - Vector4.ONE * 0.154, _wheel_y + Vector4.ONE * 0.267
		)


func _tilt(heights: Vector4) -> Basis:
	var roll := atan2(heights.dot(LEFT_RIGHT), 4.0 * _spec.track)
	var pitch := atan2(heights.dot(FRONT_BACK), 2.0 * (_spec.wheel_z.y - _spec.wheel_z.x))
	return Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)


func _pose() -> void:
	var height := _chassis_y.dot(Vector4.ONE) * 0.25
	var tilt := _tilt(_chassis_y)
	_body.transform = Transform3D(tilt, Vector3.UP * height + PIVOT - tilt * PIVOT)
	for i in _spec.wheel_count:
		var pos := _spec.wheel(i)
		var corner := (0 if pos.z < 0 else 2) + int(pos.x > 0.)
		pos.y += _wheel_y[corner]
		var steering := _steering if pos.z < 0. else 0.0
		var axle := Basis(Vector3.UP, steering) * Basis(Vector3.BACK, _bent[corner])
		axle *= Basis(Vector3.RIGHT, _spin)
		if pos.x < 0.:
			axle *= Basis(Vector3.UP, PI)
		_wheels.set_instance_transform(i, Transform3D(axle, pos))


## Direction is the car-local impulse. A hard hit throws the slime in the
## opposite direction and its landing excites the secondary springs.
func crash(strength: float, direction := Vector3.ZERO) -> void:
	if not _assembly:
		return
	var amount := clampf(strength, 0.0, 1.0)
	var impulse := Vector3(direction.x, 0, direction.z)
	if impulse.length_squared() < 0.001:
		impulse = Vector3(0.585, 0, 0.811)
	impulse = impulse.normalized()
	if not _preview:
		var pose := global_transform if is_inside_tree() else transform
		_damage.hit(amount, impulse, pose, _velocity, _air_height == 0.)
		if amount >= .35:
			var hit := (0 if impulse.z > 0 else 2) + int(impulse.x < 0.)
			_bent[hit] = clampf(_bent[hit] + LEFT_RIGHT[hit] * amount * .41, -.59, .59)
	var twist := LEFT_RIGHT * impulse.x + FRONT_BACK * impulse.z
	_chassis_v += (Vector4.ONE * 2.2 + twist * 3.97) * amount
	_wheel_v += (Vector4.ONE * 1.68 + twist * 1.5) * amount
	_chassis_v = _chassis_v.clampf(-8.0, 8.0)
	_wheel_v = _wheel_v.clampf(-4.0, 4.0)
	_jelly.crash(amount, impulse)
	if is_instance_valid(_effects):
		_effects.crash(amount, impulse)
