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
var _sparks: CPUParticles3D
var _dust: CPUParticles3D
var _clock := 0.0
var _next_spark := 0.
var _last_mark := -2.0
var _cursor := 0
var _tracing := false
var _last := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _spec: Spec
var missing_wheel := false
var lost := 0
var _vent: CPUParticles3D
var _tyre_smoke := 1.


func setup(spec: Spec, style := 0, density := 2) -> void:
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
	if density > 0:
		_add_emitters(Style.read(style, "smoke"), density)


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _add_emitters(color: int, density: int) -> void:
	var fraction: float = [0., .4, 1., 1.5][density]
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
		smoke.position = _rear(i) + Vector3(0, 0.063 - _spec.radius, 0.15)
		smoke.direction = Vector3(0.47 if i else -0.47, 0.32, 0.8)
		smoke.spread = 31.0
		smoke.initial_velocity_min = 1.0
		smoke.initial_velocity_max = 2.96
		smoke.gravity = Vector3.UP * 2.14
		smoke.randomness = 0.29
		smoke.amount = roundi(20 * fraction)
		smoke.lifetime = 0.658
		smoke.scale_amount_curve = growth
		smoke.color_ramp = ramp
		add_child(smoke)
		_smoke.append(smoke)
	_vent = CPUParticles3D.new()
	_vent.emitting = false
	_vent.mesh = puff
	_vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vent.position = spec_vent()
	_vent.direction = Vector3(.22, 1., .43)
	_vent.spread = 31.
	_vent.gravity = Vector3(0., 2.6, .8)
	_vent.initial_velocity_min = 1.16
	_vent.initial_velocity_max = 2.55
	_vent.amount = maxi(3, roundi(11 * fraction))
	_vent.lifetime = .87
	_vent.scale_amount_curve = growth
	var fumes := Gradient.new()
	fumes.offsets = PackedFloat32Array([0., .23, 1.])
	fumes.colors = PackedColorArray([Color("313047ba"), Color("746587ad"), Color("d2addf00")])
	_vent.color_ramp = fumes
	add_child(_vent)
	# A single reusable burst across the footprint on landing.
	_dust = CPUParticles3D.new()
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
	_dust.amount = roundi(18 * fraction)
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
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.mesh = glint
	_sparks.color_ramp = heat
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.one_shot = true
	_sparks.explosiveness = 0.957
	_sparks.lifetime = 0.54
	_sparks.amount = roundi(19 * fraction)
	_sparks.particle_flag_align_y = true
	_sparks.spread = 56
	_sparks.scale_amount_min = 0.42
	_sparks.initial_velocity_min = 1.77
	_sparks.initial_velocity_max = 6.7
	_sparks.gravity = Vector3.DOWN * 12.23
	add_child(_sparks)


func cut() -> void:
	_tracing = false
	_marks.multimesh.visible_instance_count = 0
	_cursor = 0
	_last_mark = -2.
	for emitter in _smoke:
		emitter.emitting = false
	if _vent:
		_vent.emitting = false
	_next_spark = 0.


func spec_vent() -> Vector3:
	var p := _spec.hood_center
	if _spec.id in ["trans", "metro", "papaya", "firenza", "bug", "rocket", "bull", "rsr"]:
		p = Vector3(0., _spec.at(_spec.tail).z, _spec.tail)
	return p + Vector3(-.34, .073, .05)


func condition(wheel: int, hot: bool, wear: float, temperature: float) -> void:
	_tyre_smoke = 1. + .26 * smoothstep(57., 95., wear) + .43 * smoothstep(62., 95., temperature)
	if lost != wheel:
		lost = wheel
		_tracing = false
	if _vent:
		_vent.emitting = hot


func crash(strength: float, impulse: Vector3) -> void:
	if not _sparks or strength < 0.17:
		return
	_sparks.position = Vector3(-impulse.x * _spec.track, 0.461, -impulse.z * _spec.tail)
	_sparks.direction = Vector3(-impulse.x, 1.0, -impulse.z).normalized()
	_sparks.initial_velocity_max = 3.07 + strength * 5.09
	_sparks.restart()
	_next_spark = _clock + .41


## Metal dragging at an exposed hub throws short intermittent showers. Reuse
## the impact emitter so scraping never increases the maximum particle load.
func scrape(amount: float, wheel: Vector3, contact: Vector4) -> void:
	if not _sparks or amount < .12 or _clock < _next_spark:
		return
	var side := (0 if wheel.z < 0. else 2) + int(wheel.x > 0.)
	_sparks.position = Vector3(wheel.x, contact[side] + .067, wheel.z)
	_sparks.direction = Vector3(signf(wheel.x) * .26, .66, 1.).normalized()
	_sparks.initial_velocity_max = 2.8 + 3.6 * amount
	_sparks.restart()
	_next_spark = _clock + lerpf(.49, .19, amount)


func landing(power: float) -> void:
	if not _dust or power < 0.16:
		return
	_dust.initial_velocity_min = 1.18 + 1.82 * power
	_dust.initial_velocity_max = 2.6 + 3.3 * power
	_dust.scale_amount_min = 0.33 + 0.72 * power
	_dust.scale_amount_max = 0.62 + 1.22 * power
	_dust.restart()


func _rear(index: int) -> Vector3:
	return _spec.rear_wheel(index)


func _driven(index: int) -> bool:
	if _spec.id in ["peel", "becak"]:
		return index == 0 and not missing_wheel and lost < 3
	return lost != index + 3 and (index == 0 or not missing_wheel)


func animate(
	delta: float, speed: float, slip: float, braking: bool, contact: Vector4, airborne: bool
) -> void:
	_clock += delta
	var intensity := 0.0
	if not airborne:
		intensity = smoothstep(0.125, 0.71, absf(slip)) * smoothstep(2.6, 12.3, absf(speed))
		if braking:
			intensity = maxf(intensity, 0.68 * smoothstep(6.0, 17.0, absf(speed)))
		intensity = minf(1.35, intensity * _tyre_smoke)
	for i in _smoke.size():
		var smoke := _smoke[i]
		smoke.emitting = intensity > 0.052 and _driven(i)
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
		if not _driven(i):
			continue
		var point := _rear(i)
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
