extends SubViewportContainer
## A real 3D turntable shared by the menu and the garage.
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Tyres := preload("res://client/vehicles/tyre_effects.gd")
const Room := preload("res://client/ui/garage_scene.gd")
const EYE := Vector3(4.45, 3.42, -5.6)
const PREVIEW_ANGLES := {0: .74, 1: .13, 2: 1.73, 6: 1.796, 7: 2.461, 8: .90}
var _world: Node3D
var _car: Vehicle
var _camera: Camera3D
var _pivot: Node3D
var _plinth := Node3D.new()
var _decor := MeshInstance3D.new()
var _room := -1
var _dragging := false
var _drag_speed := 0.0
var _spinning := false
var _time := 0.0
var _editing := -1
var _burnout: Tyres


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
	# The turntable, camera and wheel instances all move on render frames.
	# Interpolating them against physics ticks also exposes a new car's
	# default pose for one frame when swapping outfits.
	_world.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	window.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("ffe9ff")
	env.environment.ambient_light_energy = 0.56
	_world.add_child(env)
	_camera = Camera3D.new()
	_camera.fov = 37
	_camera.cull_mask = 1
	_world.add_child(_camera)
	_light(Vector3(-51, 122, 0), Color("fff2db"), 0.74)
	_light(Vector3(-25, -50, 0), Color("a6c4ff"), 0.44)
	_world.add_child(_plinth)
	_disc(2.72, 0.19, -0.245, Color("251849"))
	_disc(2.69, 0.13, -0.125, Color("966bff"))
	_disc(2.66, 0.09, -0.045, Color("fff1dd"))
	_disc(2.54, 0.035, -0.01, Color("a7acfa"))
	_disc(2.48, 0.03, 0.003, Color("827ed0"))
	_decor.rotation.y = atan2(EYE.x, EYE.z)
	_decor.scale = Vector3(1.68, 1.26, 1.)
	_plinth.add_child(_decor)
	_pivot = Node3D.new()
	_world.add_child(_pivot)
	resized.connect(_frame_vehicle)
	Profile.changed.connect(_reflections)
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
	_plinth.add_child(platform)


func _light(angles: Vector3, tint: Color, power: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = power
	light.rotation_degrees = angles
	_world.add_child(light)


func display(turn := false, car: Dictionary = {}) -> void:
	_editing = -1
	scenery(Profile.garage_scene)
	_spinning = turn
	_replace_car(car)
	_frame_vehicle()
	_car.scale = Vector3.ONE * 0.88
	_pose_preview(0.)
	_car.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(
		_car, "scale", Vector3.ONE, 0.32
	)


func scenery(id: int) -> void:
	if id != _room:
		_room = id
		var palette: Array = Room.PALETTES[id]
		for i in palette.size():
			_plinth.get_child(i).mesh.material.albedo_color = Color(palette[i])
		_decor.mesh = Room.pieces(id) if id else null
	_decor.visible = id != 0 and _editing != 1


## Frame the whole turntable, including roof props and custom hats. Use
## the resting envelope so turning or rocking a car never pumps the zoom.
func _frame_vehicle() -> void:
	if not _car or _editing == 1:
		return
	var top := maxf(_car.tag_height(), _car._body.mesh.get_aabb().end.y + .1)
	var rise := maxf(2.35, top) - 2.55
	var compact := clampf(2. - maxf(-_car._spec.nose, _car._spec.tail), 0., .9)
	if _editing == 2:
		compact *= .5
	_plinth.scale = Vector3.ONE * (1. - .395 * compact)
	_camera.position = EYE
	_camera.look_at(Vector3(0., .4 + .41 * rise + .49 * compact, 0.))
	var fov := 38.5 + 6.6 * rise - 9.5 * compact
	# Narrow live garages can have less width than the main menu.
	var aspect := size.x / size.y if size.y > 0. and size.x > 0. else 1.5
	_camera.fov = rad_to_deg(2. * atan(tan(deg_to_rad(.5 * fov)) * maxf(1., 1.22 / aspect)))


func _replace_car(car: Dictionary) -> void:
	_burnout = null
	if is_instance_valid(_car):
		_car.hide()
		_car.queue_free()
	_car = Vehicle.new()
	_pivot.add_child(_car)
	if car.is_empty():
		_car.setup(Profile.model, Data.PAINTS[Profile.paint], true, Profile.style)
	else:
		_car.setup(car.car, Data.PAINTS[car.paint], true, car.get("style", 0))
	_reflections()


func _reflections() -> void:
	_car._paint.set_shader_parameter("reflection_quality", Profile.render_level(Profile.reflections))


## Keep the same viewing angle while browsing options. A close-up reveals
## the co-driver's expressions even on a small phone.
func preview(style: int, tab: int) -> void:
	if tab != _editing:
		_drag_speed = 0
		_dragging = false
		_pivot.rotation.y = PREVIEW_ANGLES[tab]
	elif tab == 8 and ((_car._style ^ style) & ~Style.STICKER_BITS) == 0:
		# Dragging the placement pad updates uniforms without replacing
		# the preview car, its suspension state or its shader material.
		_car._style = style
		_car._paint.set_shader_parameter("sticker", Style.read(style, "decal"))
		_car._paint.set_shader_parameter("sticker_offset", Style.offset(style) * Vector2(.143, .088))
		return
	_editing = tab
	_decor.visible = _room != 0 and tab != 1
	_replace_car({"car": Profile.model, "paint": Profile.paint, "style": style})
	_frame_vehicle()
	if tab == 1:
		# Give the slime the turntable. Keep the car's suspension running
		# under it but remove the cropped bodywork from this camera.
		_plinth.scale = Vector3.ONE * .35
		_camera.fov = 41
		for part in _car.find_children("*", "VisualInstance3D", true, false):
			if part != _car._jelly:
				part.layers = 2
		_car.position = -_car._spec.mount
		_close_up()
	elif tab == 2:
		_preview_tyres(style)
	_pose_preview(0.)


func _close_up() -> void:
	var offset := _pivot.basis * _car._jelly._offset
	var target := Vector3.UP * .365 + offset * .48
	_camera.position = target + Vector3(1.59, .71, -1.93) * (1. + offset.length() * .79)
	_camera.look_at(target)


func _preview_tyres(style: int) -> void:
	_burnout = Tyres.new()
	_car.add_child(_burnout)
	_burnout.setup(_car._spec, style, Profile.particle_level())
	var index := Style.read(style, "skid")
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Style.TINTS[index] if index else Color("26204a")
	var strip := PlaneMesh.new()
	strip.size = Vector2(.22, 1.12)
	strip.material = material
	for i in (1 if _car._spec.id in ["peel", "becak"] else 2):
		var mark := MeshInstance3D.new()
		mark.mesh = strip
		var wheel := _car._spec.rear_wheel(i)
		mark.position = Vector3(wheel.x, .008, wheel.z + .38)
		_car.add_child(mark)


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
	if not _dragging:
		_pivot.rotation.y += _drag_speed * delta
		_drag_speed = move_toward(_drag_speed, 0.0, 5.0 * delta)
		if _editing < 0:
			if _spinning:
				_pivot.rotation.y += delta * 0.30
			else:
				_pivot.rotation.y = lerp_angle(_pivot.rotation.y, sin(_time * 0.76) * 0.16, 1 - exp(-2 * delta))
	_pose_preview(delta)
	if _editing == 1:
		_close_up()


## Aim a newly mounted slime at the camera immediately, including when a
## button swaps the model after the turntable has processed this frame.
func _pose_preview(delta: float) -> void:
	_car.animate(delta, 9.0 if _burnout else 0., sin(_time * 1.3) * 0.15, 0.0, 0.0, false)
	if _burnout:
		_burnout.animate(delta, 9., .53, false, Vector4.ZERO, false)
