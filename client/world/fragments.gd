extends MeshInstance3D
## Six small ballistic bodies rendered together. Each carries a fraction
## of the car's impulse and bounces off the local foot of the prop.
const Pattern := preload("res://client/world/fracture_mesh.gd")
const SHADER := preload("res://client/world/fragments.gdshader")
const LIFETIME := 1.43


class Body:
	var center: Vector3
	var basis: Basis
	var linear: Vector3
	var axis: Vector3
	var spin: float
	var floor_y: float
	var settled := false


var _pattern: Pattern
var _paint := ShaderMaterial.new()
var _rows := PackedVector4Array()
var _bodies: Array[Body] = []
var _gravity := 19.6


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 25.
	_paint.shader = SHADER
	material_override = _paint
	_rows.resize(Pattern.COUNT * 3)
	for i in Pattern.COUNT:
		_bodies.append(Body.new())
	hide()


func launch(
	pattern: Pattern, pose: Transform3D, away: Vector3, velocity: Vector3, low_g: bool, bright: bool
) -> void:
	_pattern = pattern
	mesh = pattern.mesh
	position = pose.origin
	_gravity = 9.7 if low_g else 19.6
	_paint.set_shader_parameter("bright", bright)
	var speed := clampf(velocity.length() * .31, 3.2, 9.7)
	var side := away.cross(Vector3.UP)
	for i in pattern.used:
		var body := _bodies[i]
		body.center = pose.basis * pattern.pivots[i]
		body.basis = pose.basis
		var seed := body.center.x + 2.3 * body.center.z + float(i) * 3.73
		var scatter := side * (sin(seed) * 4.2) + body.center.normalized() * 2.28
		var up := 3.3 + 2.45 * absf(cos(2.81 * seed))
		body.linear = away * (speed + cos(seed) * 2.3) + scatter + Vector3.UP * up
		body.axis = (side + Vector3.UP * sin(seed) + away * cos(seed * 2.)).normalized()
		body.spin = 3.8 + absf(cos(seed)) * 8.7
		body.floor_y = minf(body.center.y - .02, pattern.radii[i] * pose.basis.y.length())
		body.settled = false
	advance(0., 0.)
	reset_physics_interpolation()
	show()


func advance(dt: float, age: float) -> void:
	if age >= LIFETIME:
		hide()
		return
	var scale_by := 1. - .999 * smoothstep(.98, LIFETIME, age)
	for i in _pattern.used:
		var body := _bodies[i]
		if not body.settled:
			body.center += body.linear * dt
			body.center.y -= .5 * _gravity * dt * dt
			body.linear.y -= _gravity * dt
			body.basis = body.basis.rotated(body.axis, body.spin * dt)
			if body.center.y < body.floor_y:
				body.center.y = body.floor_y
				body.linear = body.linear.bounce(Vector3.UP) * Vector3(.64, .29, .64)
				body.spin *= .53
				body.settled = body.linear.y < .49
		var basis3d := body.basis.scaled(Vector3.ONE * scale_by)
		var offset := body.center - basis3d * _pattern.pivots[i]
		_rows[i*3] = Vector4(basis3d.x.x, basis3d.y.x, basis3d.z.x, offset.x)
		_rows[i*3+1] = Vector4(basis3d.x.y, basis3d.y.y, basis3d.z.y, offset.y)
		_rows[i*3+2] = Vector4(basis3d.x.z, basis3d.y.z, basis3d.z.z, offset.z)
	_paint.set_shader_parameter("poses", _rows)
