extends SceneTree
## Graphical regression test. Use --rendering-method forward_plus --audio-driver
## Dummy --script tools/test_shutter.gd. Also checks the Compatibility fallback.

const Shutter := preload("res://client/render/shutter.gd")
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _moving := MeshInstance3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Profile").persistent = false
	_camera.compositor = Shutter.make()
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		_require(not _camera.compositor, "Motion blur should not run without Forward+")
		_camera.free()
		_view.free()
		_moving.free()
		quit(int(_failed))
		return
	_require(_camera.compositor != null, "Missing Forward+ compositor")
	_scene()
	for i in 6:
		await RenderingServer.frame_post_draw
	# Hold the motion over several frames so queued rendering still samples
	# motion. Each step advances by six complete stripe pairs.
	for i in 2:
		_moving.position.x += 0.5
		await RenderingServer.frame_post_draw
	_moving.position.x += 0.5
	var moving := await _frame()
	for i in 3:
		await RenderingServer.frame_post_draw
	var still := await _frame()
	var rested := await _frame()
	_require(still.get_data() == rested.get_data(), "A stationary view changed")
	# With a static camera only the striped background is moving. The near
	# red panel and the green HUD must stay crisp on top of those stripes.
	_require(_contrast(still) - _contrast(moving) > 0.15, "Moving object is not blurred")
	for area: Rect2i in [Rect2i(112, 88, 96, 24), Rect2i(80, 80, 160, 8)]:
		_require(moving.get_region(area).get_data() == still.get_region(area).get_data(), "Near panel or HUD smeared")
	for x in [111, 208]:
		var edge := moving.get_pixel(x, 96)
		_require(absf(edge.r - edge.g) < 0.03, "Color bled across a depth discontinuity")
	for i in 2:
		_camera.position.x += 0.5
		await RenderingServer.frame_post_draw
	_camera.position.x += 0.5
	var pan := await _frame()
	_require(_contrast(still) - _contrast(pan) > 0.15, "Panning camera is not blurred")
	for i in 3:
		await RenderingServer.frame_post_draw
	_camera.position.x -= 6.0
	_moving.position.x -= 5.5
	for i in 3:
		_require(_contrast(await _frame()) > 0.95, "Camera cut smeared")
	_view.size = Vector2i(357, 221)
	_view.use_taa = true
	for i in 5:
		_moving.position.x += 0.1
		await RenderingServer.frame_post_draw
	_view.use_taa = false
	_view.msaa_3d = Viewport.MSAA_2X
	for i in 5:
		_moving.position.x += 0.1
		await RenderingServer.frame_post_draw
	_camera.compositor = null
	_view.queue_free()
	await RenderingServer.frame_post_draw
	print("Shutter contrast (still, object, pan) ", [_contrast(still), _contrast(moving), _contrast(pan)])
	quit(int(_failed))


func _scene() -> void:
	_view.size = Vector2i(320, 192)
	_view.own_world_3d = true
	_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_camera.fov = 90.0
	_view.add_child(_camera)
	var stripes := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	for x in 256:
		stripes.set_pixel(x, 0, Color.WHITE if x % 2 else Color.BLACK)
	var stripe := StandardMaterial3D.new()
	stripe.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stripe.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	stripe.albedo_texture = ImageTexture.create_from_image(stripes)
	_moving.mesh = QuadMesh.new()
	_moving.mesh.size = Vector2(512. / 48., 4.)
	_moving.position.z = -2.0
	_moving.material_override = stripe
	_view.add_child(_moving)
	var panel := MeshInstance3D.new()
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color.RED
	panel.mesh = QuadMesh.new()
	panel.position.z = -1.0
	panel.material_override = red
	_view.add_child(panel)
	var hud := ColorRect.new()
	hud.color = Color.GREEN
	hud.position = Vector2(80, 80)
	hud.size = Vector2(160, 8)
	_view.add_child(hud)


func _frame() -> Image:
	await RenderingServer.frame_post_draw
	return _view.get_texture().get_image()


func _contrast(frame: Image) -> float:
	var total := 0.0
	for x in range(32, 288):
		total += absf(frame.get_pixel(x, 16).r - frame.get_pixel(x + 2, 16).r)
	return total / 256.


func _require(success: bool, reason: String) -> void:
	if not success:
		_failed = true
		push_error(reason)
