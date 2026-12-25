extends SceneTree
## Render matched samples from the game for the Graphics page. Use the
## Compatibility renderer for Default and Forward+ for Realistic.
## -- --cards saves the settings previews, -- all checks all 40 circuits.
const Catalog := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Pipeline := preload("res://client/render/pipeline.gd")
const ROOT := "res://build/looks"
var _profile: Node
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _directory := ROOT
var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A graphical Godot renderer is required")
		quit(1)
		return
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.quality = 2
	_profile.frame_limit = 4
	_profile.vsync = false
	_profile.fullscreen = false
	_profile.auto_resolution = false
	_profile.bloom = true
	_profile.advanced_renderer = true
	_profile.reduced_motion = false
	_profile.temporal_aa = true
	_profile.motion_blur = true
	_profile.shadows = 0
	_profile.reflections = 0
	_profile.particles = 0
	_directory = ROOT.path_join(RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(_directory)
	_view.size = Vector2i(1280, 448) if "--cards" in _args else Vector2i(1152, 648)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_view)
	_view.add_child(_camera)
	var routes: Array = []
	if "--cards" in _args:
		routes = ["neon"]
	elif "all" in _args:
		routes = Catalog.tracks.keys()
	else:
		for arg in _args:
			if arg in Catalog.tracks:
				routes.append(arg)
		if routes.is_empty():
			routes = ["tide", "neon", "sakura", "caldera", "volcano", "orbit"]
	for id: String in routes:
		await _tour(id)
	_view.free()
	quit()


func _tour(id: String) -> void:
	var track := Catalog.route(id)
	var world := Circuit.new()
	_view.add_child(world)
	world.build(track, 2)
	world.tick(420, true)
	world.set_next_gate(0)
	var floor_y: float = track.heights[0]
	var car := Vehicle.new()
	_view.add_child(car)
	car.setup("grt", Catalog.PAINTS[2])
	car.position = Vector3(.27, floor_y + .025, 5.)
	car.rotation.y = -.22
	car.animate(.016, 6., .22, .07, 0., false)
	for style in 2:
		if "--cards" in _args and not style and Pipeline.forward():
			continue
		_profile.graphics_style = style
		_profile.apply_graphics()
		Pipeline.viewport(_view, _profile)
		Pipeline.camera(_camera, _profile)
		world.set_quality(2, 2, 2, 3)
		world.apply_reflections(car._paint)
		_camera.fov = 38. if "--cards" in _args else 53.
		_camera.far = 1400.
		_camera.position = car.position + Vector3(3.6, 2.2, -5.04)
		_camera.look_at(car.position + Vector3(0., 1.03, 0.))
		var label := "realistic" if style else "default"
		if "--cards" in _args:
			if style and not Pipeline.forward():
				label = "realistic_compatibility"
			_camera.fov = 31.
			_camera.position = car.position + Vector3(2.5, 1.91, 5.78)
			_camera.look_at(car.position + Vector3(0., 1.08, -.2))
			await _capture("res://client/ui/art/%s.webp" % label, true)
			continue
		await _capture(_directory.path_join("%s_%s_car.webp" % [id, label]))
		_camera.position = Vector3(.3, floor_y + 3.27, 12.)
		_camera.look_at(car.position + Vector3(.0, .7, -3.9))
		await _capture(_directory.path_join("%s_%s_grid.webp" % [id, label]))
		Vistas.configure_lens(_camera)
		Vistas.aim(_camera, Vistas.shots(id)[1], .5)
		await _capture(_directory.path_join("%s_%s_sky.webp" % [id, label]))
	car.free()
	world.free()
	print("Rendered ", id)


func _capture(path: String, card := false) -> void:
	_camera.reset_physics_interpolation()
	for frame in (18 if _view.use_taa else 5):
		await RenderingServer.frame_post_draw
	var photo := _view.get_texture().get_image()
	if card:
		photo.resize(640, 224, Image.INTERPOLATE_LANCZOS)
	if photo.save_webp(path, true, .94) != OK:
		push_error("Cannot write " + path)
		quit(1)
