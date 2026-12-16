extends SceneTree
## Regenerate the transparent garage atlas from the stock 3D meshes.
## Run after changes to the catalog or the models, with a graphical renderer.
## godot --path . --audio-driver Dummy --script tools/render_car_cards.gd
## Pass -- --scratch for a proof sheet in build/ without changing the asset.

const Data := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const COLUMNS := 6
const TILE := Vector2i(248, 148)
const OUTPUT := "res://client/ui/art/car_cards.webp"


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Garage captures require a graphical renderer.")
		quit(1)
		return
	root.get_node("Profile").persistent = false
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1152, 800)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.fov = 36.
	camera.cull_mask = 1
	viewport.add_child(camera)
	camera.position = Vector3(6.8, 3.4, -5.4)
	camera.look_at(Vector3.UP * 1.1)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.TRANSPARENT
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("fff0ff")
	camera.environment.ambient_light_energy = .65
	_light(viewport, Vector3(-51, 122, 0), Color("fff2db"), .85)
	_light(viewport, Vector3(-25, -50, 0), Color("a6c4ff"), .46)
	var sheet := Image.create(TILE.x * COLUMNS, TILE.y * ceili(float(Data.cars.size()) / COLUMNS), false, Image.FORMAT_RGBA8)
	var models := Data.cars.keys()
	for i in models.size():
		var id: String = models[i]
		var vehicle := Vehicle.new()
		vehicle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		viewport.add_child(vehicle)
		vehicle.setup(id, Data.PAINTS[Data.cars[id].paint], true)
		vehicle.animate(.033, 0., -.2, 0., 0., false)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var bounds := image.get_used_rect()
		if not bounds.has_area() or not Rect2i(Vector2i.ZERO, viewport.size).grow(-1).encloses(bounds):
			push_error("Check thumbnail framing for " + id)
			quit(1)
			return
		var cutout := image.get_region(bounds)
		var ratio := minf((TILE.x - 4.) / bounds.size.x, (TILE.y - 4.) / bounds.size.y)
		var pixels := Vector2i((Vector2(bounds.size) * ratio).round())
		cutout.resize(pixels.x, pixels.y, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		var at := Vector2i(i % COLUMNS, i / COLUMNS) * TILE + (TILE - pixels) / 2
		sheet.blit_rect(cutout, Rect2i(Vector2i.ZERO, pixels), at)
		vehicle.free()
	viewport.free()
	var path := "res://build/car_cards.webp" if "--scratch" in OS.get_cmdline_user_args() else OUTPUT
	if sheet.save_webp(path) != OK:
		push_error("Cannot write " + path)
		quit(1)
		return
	print("Captured %d garage thumbnails in %s" % [models.size(), path])
	quit()


func _light(parent: Node, angles: Vector3, tint: Color, power: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = power
	light.rotation_degrees = angles
	parent.add_child(light)
