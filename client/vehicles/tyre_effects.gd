extends Node3D
## World-space tyre marks in a fixed ring buffer. Each puff and spark also
## stays where it was emitted. No new nodes are spawned during a race.

const Spec := preload("res://client/vehicles/car_spec.gd")
const Style := preload("res://client/game/driver_style.gd")
const SKID := preload("res://client/vehicles/skid.gdshader")
const SMOKE := preload("res://client/vehicles/smoke.gdshader")
const CAPACITY := 96

var _marks := MultiMeshInstance3D.new()
var _rubber := ShaderMaterial.new()
var _smoke: Array[CPUParticles3D] = []
var _sparks := CPUParticles3D.new()
var _dust := CPUParticles3D.new()
var _clock := 0.0
var _last_mark := -2.0
var _cursor := 0
var _tracing := false
var _last := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _spec: Spec


func setup(spec: Spec, style := 0) -> void:
	_spec = spec
	var strip := PlaneMesh.new()
	strip.size = Vector2.ONE
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = strip
	batch.instance_count = CAPACITY
	batch.visible_instance_count = 0
	_marks.multimesh = batch
	_rubber.shader = SKID
	var color := Style.read(style, "skid")
	if color:
		_rubber.set_shader_parameter("ink", Style.TINTS[color])
	_marks.material_override = _rubber
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.top_level = true
	add_child(_marks)
	_marks.transform = Transform3D.IDENTITY
	_add_emitters(Style.read(style, "smoke"))


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _add_emitters(color: int) -> void:
	var puff := SphereMesh.new()
	puff.radial_segments = 8
	puff.rings = 3
	puff.radius = 0.443
	puff.height = 0.824
	var mist := ShaderMaterial.new()
	mist.shader = SMOKE
	puff.material = mist
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.19, 1.0])
	if color == 0:
		ramp.colors = PackedColorArray([Color("#c9ceef56"), Color("#f2edff8a"), Color("#fff9ff00")])
	else:
		var tint: Color = Style.TINTS[color]
		ramp.colors = PackedColorArray([
			Color(tint, .48), Color(tint.lightened(.08), .60), Color(tint.lightened(.62), 0.),
		])
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.414))
	growth.add_point(Vector2(0.43, 0.9))
	growth.add_point(Vector2(1, 1))
	for i in 2:
		var smoke := CPUParticles3D.new()
		smoke.emitting = false
		smoke.mesh = puff
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.position = _spec.wheel(i + 2) + Vector3(0, 0.063 - _spec.radius, 0.15)
		smoke.direction = Vector3(0.47 if i else -0.47, 0.32, 0.8)
		smoke.spread = 31.0
		smoke.initial_velocity_min = 1.0
		smoke.initial_velocity_max = 2.96
		smoke.gravity = Vector3.UP * 2.14
		smoke.randomness = 0.29
		smoke.amount = 20
		smoke.lifetime = 0.658
		smoke.scale_amount_curve = growth
		smoke.color_ramp = ramp
		add_child(smoke)
		_smoke.append(smoke)
	# A single reusable burst across the footprint on landing.
	_dust.emitting = false
	_dust.mesh = puff
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.one_shot = true
	_dust.explosiveness = 0.986
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(_spec.track, 0.025, _spec.wheel_z.y)
	_dust.position = Vector3.UP * 0.106
	_dust.direction = Vector3.UP
	_dust.spread = 89.0
	_dust.gravity = Vector3.DOWN * 3.5
	_dust.amount = 18
	_dust.lifetime = 0.43
	_dust.scale_amount_curve = growth
	_dust.color_ramp = ramp
	add_child(_dust)
	var glint := BoxMesh.new()
	glint.size = Vector3(0.038, 0.238, 0.042)
	glint.material = _material()
	var heat := Gradient.new()
	heat.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	heat.colors = PackedColorArray([Color("#fffecd"), Color("#ffca44"), Color("#ff643800")])
	_sparks.emitting = false
	_sparks.mesh = glint
	_sparks.color_ramp = heat
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.one_shot = true
	_sparks.explosiveness = 0.957
	_sparks.lifetime = 0.54
	_sparks.amount = 19
	_sparks.particle_flag_align_y = true
	_sparks.spread = 56
	_sparks.scale_amount_min = 0.42
	_sparks.initial_velocity_min = 1.77
	_sparks.initial_velocity_max = 6.7
	_sparks.gravity = Vector3.DOWN * 12.23
	add_child(_sparks)


func crash(strength: float, impulse: Vector3) -> void:
	if strength < 0.17:
		return
	_sparks.position = Vector3(-impulse.x * _spec.track, 0.461, -impulse.z * _spec.tail)
	_sparks.direction = Vector3(-impulse.x, 1.0, -impulse.z).normalized()
	_sparks.initial_velocity_max = 3.07 + strength * 5.09
	_sparks.restart()


func landing(power: float) -> void:
	if power < 0.16:
		return
	_dust.initial_velocity_min = 1.18 + 1.82 * power
	_dust.initial_velocity_max = 2.6 + 3.3 * power
	_dust.scale_amount_min = 0.33 + 0.72 * power
	_dust.scale_amount_max = 0.62 + 1.22 * power
	_dust.restart()


func animate(
	delta: float, speed: float, slip: float, braking: bool, contact: Vector4, airborne: bool
) -> void:
	_clock += delta
	var intensity := 0.0
	if not airborne:
		intensity = smoothstep(0.125, 0.71, absf(slip)) * smoothstep(2.6, 12.3, absf(speed))
		if braking:
			intensity = maxf(intensity, 0.68 * smoothstep(6.0, 17.0, absf(speed)))
	for smoke in _smoke:
		smoke.emitting = intensity > 0.052
		if smoke.emitting:
			smoke.scale_amount_min = 0.43 + intensity * 0.337
			smoke.scale_amount_max = 0.716 + intensity * 0.736
	if intensity > 0.052:
		_trace(intensity, contact)
	else:
		_tracing = false
	if _clock - _last_mark < 1.74:
		_rubber.set_shader_parameter("now", _clock)
	elif _marks.multimesh.visible_instance_count > 0:
		_marks.multimesh.visible_instance_count = 0
		_cursor = 0
		_clock = 0.0
		_last_mark = -2.0


func _trace(intensity: float, contact: Vector4) -> void:
	var up := global_basis.y.normalized()
	for i in 2:
		var point := _spec.wheel(i + 2)
		point.y = 0.022 + contact[i + 2]
		var tip := to_global(point)
		var line := tip - _last[i]
		var length := line.length()
		if _tracing and length < 0.517:
			continue
		if _tracing and length < 4.0:
			var z := line / length
			var x := up.cross(z).normalized()
			var strip := Basis(x * 0.223, z.cross(x), z * (length + 0.002))
			var transform3d := Transform3D(strip, (tip + _last[i]) * 0.5)
			var batch := _marks.multimesh
			batch.set_instance_transform(_cursor, transform3d)
			batch.set_instance_custom_data(_cursor, Color(_clock, 0.49 * intensity, 0, 1))
			batch.visible_instance_count = mini(CAPACITY, batch.visible_instance_count + 1)
			_cursor = (_cursor + 1) % CAPACITY
			_last_mark = _clock
		_last[i] = tip
	_tracing = true
