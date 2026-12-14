extends SubViewportContainer
## A real 3D turntable shared by the menu and the garage.
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Data := preload("res://client/game/catalog.gd")
var _world: Node3D
var _car: Vehicle
var _pivot: Node3D
var _dragging := false
var _drag_speed := 0.0
var _spinning := false
var _time := 0.0


func _ready() -> void:
	stretch = true
	mouse_default_cursor_shape = CURSOR_DRAG
	var window := SubViewport.new()
	window.transparent_bg = true
	window.own_world_3d = true
	window.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	window.msaa_3d = Viewport.MSAA_2X
	add_child(window)
	_world = Node3D.new()
	window.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("ffe9ff")
	env.environment.ambient_light_energy = 0.56
	_world.add_child(env)
	var camera := Camera3D.new()
	camera.fov = 37
	_world.add_child(camera)
	camera.position = Vector3(4.45, 3.42, -5.60)
	camera.look_at(Vector3(0, 0.54, 0))
	_light(Vector3(-51, 122, 0), Color("fff2db"), 0.74)
	_light(Vector3(-25, -50, 0), Color("a6c4ff"), 0.44)
	_disc(2.72, 0.19, -0.245, Color("251849"))
	_disc(2.69, 0.13, -0.125, Color("966bff"))
	_disc(2.66, 0.09, -0.045, Color("fff1dd"))
	_disc(2.54, 0.035, -0.01, Color("a7acfa"))
	_disc(2.48, 0.03, 0.003, Color("827ed0"))
	_pivot = Node3D.new()
	_world.add_child(_pivot)
	display()


func _disc(radius: float, height: float, y: float, color: Color) -> void:
	var platform := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 48
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	platform.mesh = mesh
	platform.position.y = y - 0.02
	_world.add_child(platform)


func _light(angles: Vector3, tint: Color, power: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = power
	light.rotation_degrees = angles
	_world.add_child(light)


func display(turn := false) -> void:
	_spinning = turn
	if is_instance_valid(_car):
		_car.queue_free()
	_car = Vehicle.new()
	_pivot.add_child(_car)
	_car.setup(Profile.model, Data.PAINTS[Profile.paint], true)
	_car.scale = Vector3.ONE * 0.88
	_car.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(
		_car, "scale", Vector3.ONE, 0.32
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	if event is InputEventMouseMotion and _dragging:
		_pivot.rotation.y -= event.relative.x * 0.015
		_drag_speed = clampf(-event.velocity.x * 0.015, -7, 7)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_car.animate(delta, 0.0, sin(_time * 1.3) * 0.15, 0.0, 0.0, false)
	if not _dragging:
		_pivot.rotation.y += _drag_speed * delta
		_drag_speed = move_toward(_drag_speed, 0.0, 5.0 * delta)
		if _spinning:
			_pivot.rotation.y += delta * 0.30
		else:
			_pivot.rotation.y = lerp_angle(_pivot.rotation.y, sin(_time * 0.76) * 0.16, 1 - exp(-2 * delta))
