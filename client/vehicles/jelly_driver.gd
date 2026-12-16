extends MeshInstance3D
## A soft co-driver with a planted base, a lagging crown and two floppy
## side lobes. Heavy impacts release the base into a short tumbling flight.

const JellyMesh := preload("res://client/vehicles/jelly_mesh.gd")
const Spec := preload("res://client/vehicles/car_spec.gd")
const SKIN := preload("res://client/vehicles/jelly.gdshader")
const CENTER := Vector3(0, 0.31, 0)
static var _meshes: Dictionary[String, ArrayMesh] = {}
# Cap the preview cache. Repeatedly changing styles in the lobby cannot
# permanently pin every hat, face, glasses and model combination.
static var _outfits: Dictionary[String, ArrayMesh] = {}
const OUTFIT_LIMIT := 24

var _skin := ShaderMaterial.new()
var _mount: Vector3
var roof_drop := 0.
var _preview: bool
var _yaw := 0.0
var _time := 0.0
var _phase := 0.0
var _head := Vector3.ZERO
var _head_v := Vector3.ZERO
var _tip := Vector3.ZERO
var _tip_v := Vector3.ZERO
var _arms := Vector2.ZERO
var _arms_v := Vector2.ZERO
var _offset := Vector3.ZERO
var _velocity := Vector3.ZERO
var _spin := Vector3.ZERO
var _tumble := Quaternion.IDENTITY
var _flying := false
var _flight_time := 0.0
var _surprise := 0.0
var _dizzy := 0.
var _joy := 0.
var _wince := 0.


static func release_except(keep: Array) -> void:
	for model in _meshes.keys():
		if model not in keep:
			_meshes.erase(model)
	_outfits.clear()


static func prepare_mesh(model: String, stock: ArrayMesh = null) -> ArrayMesh:
	if stock:
		_meshes[model] = stock
	elif not _meshes.has(model):
		_meshes[model] = JellyMesh.new().make(model)
	return _meshes[model]


static func _outfit(model: String, style: int) -> ArrayMesh:
	# The first seven bits are the three co-driver slots. All custom hats
	# can share geometry across cars. Stock hats belong to their own model.
	var bits := style & 127
	if bits == 0:
		prepare_mesh(model)
		return _meshes[model]
	var key := (model if (bits & 7) == 0 else "") + "/" + str(bits)
	if key not in _outfits:
		if _outfits.size() >= OUTFIT_LIMIT:
			_outfits.erase(_outfits.keys()[0])
		_outfits[key] = JellyMesh.new().make(model, bits)
	return _outfits[key]


func setup(spec: Spec, preview: bool, style := 0) -> void:
	_mount = spec.mount
	_preview = preview
	_yaw = PI if preview else 0.0
	_phase = float(posmod(spec.id.hash(), 37)) / 37.0
	mesh = _outfit(spec.id, style)
	_skin.shader = SKIN
	_skin.set_shader_parameter("jelly", spec.jelly)
	_skin.set_shader_parameter("base", spec.jelly_base)
	material_override = _skin
	extra_cull_margin = 0.9
	transform = Transform3D(Basis(Vector3.UP, _yaw), _mount)


func reset_motion() -> void:
	_offset = Vector3.ZERO
	_velocity = Vector3.ZERO
	_spin = Vector3.ZERO
	_tumble = Quaternion.IDENTITY
	_flying = false
	_flight_time = 0.
	_head = Vector3.ZERO
	_head_v = Vector3.ZERO
	_tip = Vector3.ZERO
	_tip_v = Vector3.ZERO
	_arms = Vector2.ZERO
	_arms_v = Vector2.ZERO
	_surprise = 0.
	_dizzy = 0.
	_joy = 0.
	_wince = 0.
	transform = Transform3D(Basis(Vector3.UP, _yaw), _mount)


func crash(strength: float, impulse: Vector3) -> void:
	_head_v = (_head_v - impulse * strength * 5.6).limit_length(9.0)
	_arms_v = (_arms_v + Vector2(4.6, 3.9) * strength).limit_length(8.0)
	_surprise = maxf(_surprise, strength)
	if strength < 0.37:
		return
	_dizzy = maxf(_dizzy, strength)
	var axis := Vector3(-impulse.z, 0.21 + _phase * 0.25, impulse.x).normalized()
	if _flying:
		# Secondary impacts can throw the spin off axis, but cannot keep
		# resetting gravity during a pile-up.
		_spin = (_spin + axis * strength * 4.0).limit_length(16.0)
		return
	_flying = true
	_flight_time = 0.0
	# Full impacts throw the slime visibly beyond the door before recoil.
	_velocity = -impulse * (0.86 + strength * 2.65 + 3.6 * smoothstep(.59, .97, strength))
	_velocity.y = 3.73 + strength * 5.07
	_spin = axis * (7.6 + 3.5 * strength + _phase)
	_head_v.y += 3.4 * strength


func landing(strength: float) -> void:
	if _flying:
		return
	_surprise = maxf(_surprise, strength)
	_velocity.y = minf(0.0, _velocity.y) - strength * 2.8
	_head_v.y -= strength * 5.4
	_arms_v -= Vector2(3.5, 4.1) * strength


func animate(delta: float, force: Vector3, speed: float, slip: float, height: float) -> void:
	_time += delta
	var lift := clampf(height / 1.6, 0.0, 1.0)
	var panic := 1.0 if _flying else lift
	_surprise = maxf(_surprise - 1.24 * delta, panic)
	if _preview:
		var camera := get_viewport().get_camera_3d()
		if camera:
			var eye := (get_parent() as Node3D).to_local(camera.global_position) - _mount
			_yaw = atan2(eye.x, eye.z)
	else:
		# Look back into the slide, towards the chase camera.
		_yaw = lerp_angle(_yaw, -slip * 0.38, 1.0 - exp(-8.0 * delta))
	# Critical damping is 2*sqrt(k) for each unit mass. The tip and lobes
	# are deliberately less damped so they overshoot the main body.
	# Steering force falls away as the base peels off the roof.
	var target := force * (1.0 - 0.64 * panic)
	target.x += 0.021 * sin(_time * 2.6 + _phase) + panic * 0.24 * sin(_time * 12.3 + _phase)
	target.y += 0.019 * sin(4.4 * _time + 3.2 * _phase) + absf(slip) * 0.101 * sin(_time * 11.2)
	target.y += panic * (0.14 + 0.21 * sin(15.2 * _time))
	var flap := panic * sin(_time * 13.4 + 4.1 * _phase)
	var float_position := Vector3(force.x * 0.7, 0.48, 0.13) * lift
	var steps := maxi(1, ceili(delta * 100.0))
	var dt := delta / steps
	for _step in steps:
		_step_flight(dt, float_position)
		_head_v += ((target - _head) * 88.0 - _head_v * 7.4) * dt
		_head += _head_v * dt
		_tip_v += ((_head - _tip) * 51.0 - _tip_v * 5.5) * dt
		_tip += _tip_v * dt
		var reach := Vector2(1, -1) * (_head.x * 0.68 + flap * 0.48)
		reach += Vector2.ONE * (_head.y * 0.7 + 0.017 + panic * 0.16)
		_arms_v += ((reach - _arms) * 111.0 - _arms_v * 6.7) * dt
		_arms += _arms_v * dt
	var yaw := Basis(Vector3.UP, _yaw)
	var basis3d := Basis(_tumble) * yaw
	var perch := _mount - Vector3.UP * roof_drop
	transform = Transform3D(basis3d, perch + _offset + CENTER - basis3d * CENTER)
	var bend := yaw.inverse() * _head
	var crown := yaw.inverse() * (_tip - _head) + Vector3.UP * 0.024 * sin(5.7 * _time)
	var blink := smoothstep(0.012, 0.099, absf(fmod(_time + _phase, 3.32 + 0.28 * _phase) - 2.28))
	var mouth := 0.714 + 0.2 * sin(3.52 * _time) + 0.48 * speed + 0.414 * _surprise
	_dizzy = maxf(0., _dizzy - delta * .47)
	var calm := 1. - smoothstep(.06, .61, _surprise)
	var slide := smoothstep(.24, .82, absf(slip)) * smoothstep(.22, .88, speed)
	_wince = move_toward(_wince, calm * smoothstep(.023, .091, -force.z), delta * 7.)
	_joy = move_toward(_joy, slide * calm * (1. - _wince), delta * 4.5)
	var wobble := sin(_time * 21.) * _dizzy
	_skin.set_shader_parameter("reaction", Vector4(_joy, _wince, wobble, clampf(slip, -1., 1.)))
	blink *= 1. - .76 * maxf(_joy, _wince)
	mouth += _joy * .29 - _wince * .52
	_skin.set_shader_parameter("sway", Vector2(bend.x, bend.z).limit_length(0.62))
	_skin.set_shader_parameter("detached", smoothstep(0.035, 0.33, _offset.y))
	_skin.set_shader_parameter("stretch", clampf(1.0 + _head.y, 0.5, 1.55))
	_skin.set_shader_parameter("crown", crown.limit_length(0.27))
	_skin.set_shader_parameter("arms", _arms.clamp(Vector2(-0.11, -0.11), Vector2(0.4, 0.4)))
	_skin.set_shader_parameter("eyes", lerpf(0.106, 1.0 + 0.23 * _surprise, blink))
	_skin.set_shader_parameter("mouth", mouth)
	_skin.set_shader_parameter("surprised", smoothstep(0.1, 0.6, _surprise))


func _step_flight(dt: float, float_position: Vector3) -> void:
	if _flying:
		_flight_time += dt
		_velocity.y -= 17.8 * dt
		# A soft tether pulls the tumbling blob back over its landing point.
		if _flight_time > 0.29:
			var pull := (-54.0 * _offset - 9.6 * _velocity) * dt
			_velocity += Vector3(pull.x, 0, pull.z)
		var angular := Quaternion(_spin.normalized(), _spin.length() * dt)
		_tumble = (angular * _tumble).normalized()
		_offset += _velocity * dt
	elif (
		not float_position.is_zero_approx()
		or not _offset.is_zero_approx()
		or not _velocity.is_zero_approx()
	):
		_velocity += ((float_position - _offset) * 116.0 - 10.3 * _velocity) * dt
		_offset += _velocity * dt
		_tumble = _tumble.slerp(Quaternion.IDENTITY, 1.0 - exp(-13.0 * dt))
	if _offset.y < 0.0 and _velocity.y < 0.0:
		_offset.y = 0.0
		_head_v.y += _velocity.y * 0.89
		# Violent ejections get one pronounced bounce. Subsequent contact
		# bleeds off energy quickly so the slime settles back onto its perch.
		_velocity.y *= -.36 - .26 * smoothstep(5.5, 8.3, -_velocity.y)
		_flying = false
