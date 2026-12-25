extends SubViewportContainer
## A real 3D turntable shared by the menu and the garage.
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Tyres := preload("res://client/vehicles/tyre_effects.gd")
const PitLane := preload("res://client/ui/pit_lane.gd")
const Room := preload("res://client/ui/garage_scene.gd")
const Lighting := preload("res://client/render/lighting.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
var _air := WorldEnvironment.new()
var _base := Environment.new()
var _lighting := []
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
var _street: PitLane
var _bias := .32
var _coasting: Tween
var _last_hop := -1
var _retiring: Vehicle
var _arrive := 0.0
const HOME_EYE := Vector3(5.68, 2.38, -4.9)


func _ready() -> void:
	stretch = true
	mouse_default_cursor_shape = CURSOR_DRAG
	var window := SubViewport.new()
	window.transparent_bg = true
	window.own_world_3d = true
	window.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	window.msaa_3d = Viewport.MSAA_2X if Profile.quality < 2 else Viewport.MSAA_4X
	add_child(window)
	_world = Node3D.new()
	# The turntable, camera and wheel instances all move on render frames.
	# Interpolating them against physics ticks also exposes a new car's
	# default pose for one frame when swapping outfits.
	_world.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	window.add_child(_world)
	_base.background_mode = Environment.BG_COLOR
	_base.background_color = Color.TRANSPARENT
	_base.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_base.ambient_light_color = Color("ffe9ff")
	_base.ambient_light_energy = 0.56
	_air.environment = _base
	_world.add_child(_air)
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


func promenade(enabled: bool, center_x := .32) -> void:
	_bias = center_x
	if enabled:
		if not _street:
			_street = PitLane.new()
			_street.rotation.y = atan2(HOME_EYE.x, HOME_EYE.z)
			_world.add_child(_street)
		_street.dress(Profile.track)
		_pivot.rotation.y = .08
	_drag_speed = 0.
	_dragging = false
	_plinth.visible = not enabled
	if _street:
		_street.visible = enabled
	_camera.h_offset = 0.
	_frame_vehicle()
	_pose_preview(0.)


func react(power := .29) -> void:
	if _car and not Profile.reduced_motion:
		_car._jelly.crash(minf(power,.36), Vector3(.44, -1.35,.1))


func _stop_swap() -> void:
	if _coasting:
		_coasting.kill()
		_coasting = null
	if is_instance_valid(_retiring):
		_retiring.hide()
		_retiring.queue_free()
	_retiring = null


func display(turn := false, car: Dictionary = {}) -> void:
	_editing = -1
	scenery(Profile.garage_scene)
	_spinning = turn
	var changed: bool = _spinning and not Profile.reduced_motion and is_instance_valid(_car) and _car._spec.id != car.get("car", Profile.model)
	_stop_swap()
	if changed:
		_retiring = _car
		_car = null
	_replace_car(car)
	_frame_vehicle()
	_pose_preview(0.)
	if changed:
		# The visual swaps immediately for stat and customization controls.
		# Only the outgoing shell lives for another fraction of a second.
		_car.position.z = 6.0
		_pose_preview(0.)
		_coasting = create_tween()
		_coasting.tween_property(_retiring, "position:z", -6., .15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_coasting.tween_callback(_retiring.queue_free)
		_coasting.tween_property(_car, "position:z", 0., .27).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_coasting.tween_callback(react)
	elif not Profile.reduced_motion:
		_arrive = 1.
		_car.scale = Vector3.ONE * .98
		_car.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(
			_car, "scale", Vector3.ONE, .24
		)


func scenery(id: int) -> void:
	if id != _room:
		_room = id
		# The stage tint and the mesh behind the car change together. Restore
		# their original materials before deriving a new local finish.
		SurfaceFinish.apply(_plinth, false, 0)
		var palette: Array = Room.PALETTES[id]
		for i in palette.size():
			_plinth.get_child(i).mesh.material.albedo_color = Color(palette[i])
		_decor.mesh = Room.pieces(id) if id else null
		SurfaceFinish.apply(_plinth, Profile.realistic(), Profile.reflection_level())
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
	if _street and _street.visible:
		_frame_street(rise, compact)
		return
	_camera.position = EYE
	_camera.look_at(Vector3(0., .4 + .41 * rise + .49 * compact, 0.))
	var fov := 38.5 + 6.6 * rise - 9.5 * compact
	# Narrow live garages can have less width than the main menu.
	var aspect := size.x / size.y if size.y > 0. and size.x > 0. else 1.5
	_camera.fov = rad_to_deg(2. * atan(tan(deg_to_rad(.5 * fov)) * maxf(1., 1.22 / aspect)))


func _frame_street(rise: float, compact: float) -> void:
	var t := 0. if Profile.reduced_motion else _time
	# Hold a constant ground plane and compensate for the vehicle envelope.
	var half := maxf(-_car._spec.nose, _car._spec.tail)
	var near := maxf(0.,half - 2.3)
	var target := Vector3.UP * (1.31 + .46*rise + .34*compact)
	var eye := HOME_EYE + Vector3.UP * (.46*rise + .34*compact)
	eye = eye.rotated(Vector3.UP, .032*sin(t*.53) + .075*_arrive)
	_camera.position = target + (eye-target) * (1. + _arrive*.09)
	_camera.look_at(target)
	var fov := 42.4 + 11. * rise - 2.8 * compact + 7. * near
	var aspect := size.x / maxf(size.y, 1.)
	var width_factor := maxf(1., 1.64 / maxf(aspect, .4))
	_camera.fov = clampf(rad_to_deg(2.*atan(tan(deg_to_rad(.5*fov))*width_factor)), 28., 95.)
	var span := 2.*tan(deg_to_rad(_camera.fov*.5))*_camera.position.distance_to(target)
	_camera.h_offset = span * aspect * (.5 - _bias)
	_street.drift(t)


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
	var reflection := Profile.reflection_level()
	_car._paint.set_shader_parameter("reflection_quality", reflection)
	var settings := [Profile.graphics_style, Profile.advanced_renderer, Profile.quality, Profile.shadows, reflection]
	if _lighting != settings:
		_lighting = settings
		_air.environment = Lighting.studio(_base, Profile)
		var port := _world.get_viewport()
		port.msaa_3d = Viewport.MSAA_2X if Profile.quality < 2 else Viewport.MSAA_4X
		SurfaceFinish.apply(_plinth, Profile.realistic(), reflection)
		if _street:
			SurfaceFinish.apply(_street, Profile.realistic(), reflection)


## Keep the same viewing angle while browsing options. A close-up reveals
## the co-driver's expressions even on a small phone.
func preview(style: int, tab: int) -> void:
	_stop_swap()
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
		if _dragging:
			react()
	if event is InputEventMouseMotion and _dragging:
		_pivot.rotation.y -= event.relative.x * 0.015
		_drag_speed = clampf(-event.velocity.x * 0.015, -7, 7)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not Profile.reduced_motion:
		_time += delta
	_arrive = move_toward(_arrive, 0., delta * 2.4) if not Profile.reduced_motion else 0.
	if _street and _street.visible:
		_frame_vehicle()
		var hop := floori((_time + 2.1)/6.8)
		if hop > _last_hop and not Profile.reduced_motion:
			_last_hop = hop
			_car._jelly.landing(.92)
	elif _editing == -1:
		_camera.position = EYE * (1. + .11 * _arrive)
	if not _dragging:
		_pivot.rotation.y += _drag_speed * delta
		_drag_speed = move_toward(_drag_speed, 0.0, 5.0 * delta)
		if _editing < 0 and not Profile.reduced_motion:
			if _spinning:
				_pivot.rotation.y += delta * 0.30
			else:
				_pivot.rotation.y = lerp_angle(_pivot.rotation.y, sin(_time * 0.76) * 0.16, 1 - exp(-2 * delta))
	if Profile.reduced_motion:
		_drag_speed = 0.
	_pose_preview(0. if Profile.reduced_motion and not _burnout else delta)
	if _editing == 1:
		_close_up()


## Aim a newly mounted slime at the camera immediately, including when a
## button swaps the model after the turntable has processed this frame.
func _pose_preview(delta: float) -> void:
	_car.animate(delta, 9.0 if _burnout else 0., sin(_time * 1.3) * 0.15, 0.0, 0.0, false)
	if _burnout:
		_burnout.animate(delta, 9., .53, false, Vector4.ZERO, false)
