extends Node3D
## A private camera rig attached for the lifetime of a replay. The fill
## light and focus pass leave the race's weather and sky untouched.
const Rail := preload("res://client/replay/camera_path.gd")
const FILTER := preload("res://client/replay/photo.gdshader")
const FREE := 3
const PATH := 4
const LIGHTS := ["Off", "Warm left", "Cool right", "Golden rim"]
const BLUR := [0., 3., 7., 12.]
const FOCUS := [0., 1., 2., 3., 4., 5., 7., 10., 15., 24., 40., 80., 150.]
var rail := Rail.new()
var mode := -1
var light := 0
var exposure := 0
var depth := 0
var focus := 0
var _source: Camera3D
var _target := Vector3.ZERO
var _bounds := AABB()
var _fill: DirectionalLight3D
var _filter := MeshInstance3D.new()
var _material := ShaderMaterial.new()


func setup(source: Camera3D, points: Variant) -> void:
	_source = source
	_bounds = AABB(source.global_position, Vector3.ZERO)
	for point in points:
		if point is Vector2:
			_bounds = _bounds.expand(Vector3(point.x, source.global_position.y, point.y))
		elif point is Vector3:
			_bounds = _bounds.expand(point)
	_bounds = _bounds.grow(380.)
	_fill = DirectionalLight3D.new()
	_fill.light_cull_mask = 0xfffff
	_fill.shadow_enabled = false
	add_child(_fill)
	var plane := QuadMesh.new()
	plane.size = Vector2(2., 2.)
	_filter.mesh = plane
	_filter.position.z = -.5
	_filter.extra_cull_margin = 2.
	_filter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = FILTER
	_material.render_priority = 126
	_filter.material_override = _material
	add_child(_filter)
	adjust()


func adjust() -> void:
	_fill.visible = light != 0
	if light:
		_fill.rotation_degrees = Vector3(-34., [0., -55., 55., 153.][light], 0.)
		_fill.light_color = [Color.WHITE, Color("ffdb9c"), Color("b2d9ff"), Color("ff924a")][light]
		_fill.light_energy = 1.13 if light == 3 else .72
	_filter.visible = exposure != 0 or depth != 0
	_material.set_shader_parameter("exposure", pow(2., exposure * .25))
	_material.set_shader_parameter("aperture", BLUR[depth])
	_refocus()


func _refocus() -> void:
	if depth > 0:
		var distance := (_target - _source.global_position).dot(-_source.global_basis.z)
		_material.set_shader_parameter("focus_m", FOCUS[focus] if focus else maxf(.5, distance))


func respond(ms: float, target: Vector3) -> void:
	_target = target + Vector3.UP * .686
	if mode == PATH:
		var key := rail.sample(ms)
		if key:
			_source.global_transform = key.pose
			_source.fov = key.fov
	_refocus()


func aim() -> void:
	var direction := (_target - _source.global_position).normalized()
	if direction.length_squared() > .99 and absf(direction.y) < .9999:
		_source.look_at(_target)
		_source.reset_physics_interpolation()
	_refocus()


func turn(delta: Vector2) -> void:
	var euler := _source.global_basis.get_euler()
	euler.x = clampf(euler.x - delta.y, -1.523, 1.523)
	euler.y = wrapf(euler.y - delta.x, -PI, PI)
	euler.z = 0.
	_source.global_basis = Basis.from_euler(euler)
	_source.reset_physics_interpolation()
	_refocus()


func travel(axes: Vector3) -> void:
	var step := _source.global_basis * Vector3(axes.x, 0., axes.z) + Vector3.UP * axes.y
	_source.global_position = (_source.global_position + step).clamp(_bounds.position, _bounds.end)
	_source.reset_physics_interpolation()
	_refocus()


func fly(delta: float) -> void:
	var move := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var dt := clampf(delta, 0., .05)
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad: int = pads[0]
		var left := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var right := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if left.length_squared() > .05:
			move += Vector3(left.x, 0., left.y)
		if right.length_squared() > .05:
			turn(right * dt * 2.27)
	if not move.is_zero_approx():
		var speed := 38. if Input.is_key_pressed(KEY_SHIFT) else 10.
		travel(move.limit_length() * dt * speed)
