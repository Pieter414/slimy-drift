extends SceneTree
## Layout and visibility regressions on a narrow window and a landscape phone.
const Touch := preload("res://client/driving/touch_layout.gd")
var _failed := false


func _initialize() -> void:
	create_timer(25).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check_connection() -> void:
	var meter := preload("res://client/ui/connection.gd").new()
	root.add_child(meter)
	var cases := {-1: 0, 0: 4, 80: 4, 81: 3, 150: 3, 151: 2, 250: 2, 251: 1, 9999: 1}
	for ms: int in cases:
		meter.display(ms, true)
		_check(meter._bars == cases[ms], "Driver connection bars for %d ms" % ms)
	meter.display(38, false)
	_check(meter._bars == 0 and meter.text == "Lost", "Disconnected driver hides last ping")
	meter.display(-1, true)
	_check(meter._bars == 0 and meter.text == "— ms", "Reconnecting driver waits for a new sample")
	meter.free()


func _run() -> void:
	_check_connection()
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.show_fps = true
	profile.touch = 1
	profile.quality = 2
	profile.rivals = 1
	profile.apply_graphics()
	var app: Node = load("res://client/main.tscn").instantiate()
	root.add_child(app)
	root.size = Vector2i(390, 844)
	for i in 3:
		await process_frame
	var canvas := root.get_visible_rect().size
	_check(canvas.x > canvas.y and canvas.x >= 1152 and canvas.y >= 720, "landscape-only canvas")
	var fps: Label = app.get_node("Overlay/FPS")
	_check(fps.visible and fps.position.x >= 40 and fps.position.y >= 30, "menu FPS spacing")
	root.size = Vector2i(1152, 720)
	await process_frame
	app._settings()
	var settings: Control = app._options
	settings._select(settings.TABS.find("Mobile"))
	var preview := settings.get_node("%Controls/MobilePreview")
	_check(preview._pad.preview and not preview._pad.is_processing_input(), "passive mobile preview")
	_check(settings.MOBILE_TYPES.size() == Touch.Mode.size(), "all touch modes have settings")
	for mode in Touch.Mode.size():
		_check(preview._pad._mode == mode, "layout preview follows choice")
		_check(settings.get_node("%Controls/GyroOptions").visible == (mode == Touch.Mode.GYRO),
			"full turn and recenter only shown for gyro")
		settings._shift("mobile_control", settings.MOBILE_TYPES, 1)
	settings.close()
	app._begin(false)
	while app._opening:
		await process_frame
	var race: Node = app._race
	race.set_physics_process(false)
	race._skip_intro()
	var hud := race.get_node("%HUD")
	var lens: Camera3D = race.get_node("Mirror/Lens")
	var chase: Camera3D = race.get_node("Chase")
	var lights: DirectionalLight3D = race.circuit._view.light
	_check(lights.shadow_enabled and lights.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"high quality shadows")
	_check(not fps.visible and hud.show_mirror and not hud.online, "race owns its instruments")
	for width in [1152, 1536]:
		root.size = Vector2i(width, 720)
		await process_frame
		for mode in Touch.Mode.size():
			profile.mobile_control = mode
			for spacing in [0, 50, 100]:
				profile.touch_inset = spacing
				profile.update()
				var safe: Vector4 = profile.safe_insets(hud)
				var banks := Touch.touch_bounds(hud.size, safe, mode, spacing)
				_check(hud._map_bounds.end.y < banks[0].position.y, "map above left thumb")
				_check(hud._speed.end.y < banks[1].position.y, "speed above right thumb")
				_check(hud._rank.position.y >= safe.y and hud._rank.position.x >= safe.x, "safe HUD origin")
				_check(hud._clock.end.x < hud._mirror_bounds.position.x, "clock and mirror")
				_check(hud._cue.end.x < hud._mirror_bounds.position.x and
					hud._cue.position.x > hud._map_bounds.end.x and hud._cue.end.y < banks[0].position.y,
					"jump cue stays beside the racing line and away from the map")
				_check(hud._notice_center().y > hud.size.y * .68, "notices clear the road ahead")
				_check(hud._link.position.x > hud._mirror_bounds.end.x, "mirror and ping")
				_check(race.get_node("%Tools").get_rect().end.x <= hud.size.x - safe.z, "camera buttons")
	var rival: Node3D = race.get_node("Fleet").vehicles[2]
	var other: Dictionary = race._sim.cars[1]
	var driver: Dictionary = race._driver
	driver.x = 0.0
	driver.z = -13.0
	driver.vz = -14.0
	other.x = 0.0
	other.vz = -26.0
	other.z = driver.z + 4.6
	for i in 40:
		race._visuals(1.0 / 60.0)
	_check(rival.visible and chase.get_cull_mask_value(3) and lens.get_cull_mask_value(3), "rival in both cameras")
	_check(chase.is_position_in_frustum(rival.global_position + Vector3.UP), "rear car visible before impact")
	_check(chase._traffic > 0.95 and not lens.get_cull_mask_value(2), "camera opens behind the driver")
	for part in rival.find_children("*", "VisualInstance3D", true, false):
		_check(part.layers == 4, "rival camera layer")
	_quality(race, profile, rival)
	_instruments(hud, driver, other)
	await _projection(race, chase, rival)
	profile.mirror = false
	profile.quality = 0
	profile.apply_graphics()
	profile.update()
	race._visuals(1.0 / 60.0)
	_check(not lights.shadow_enabled and not hud.show_mirror, "lower render cost")
	_check(rival.visible and chase.get_cull_mask_value(3), "chaser with mirror off")
	race.quit_race.emit()
	_check(fps.visible, "restore menu FPS")
	await process_frame
	if not _failed:
		print("Landscape, safe HUD, mobile preview, shadow tiers and rear visibility passed")
	quit(1 if _failed else 0)


func _quality(race: Node, profile: Node, rival: Node) -> void:
	var light: DirectionalLight3D = race.circuit._view.light
	var mirror: SubViewport = race.get_node("Mirror")
	var surface: MeshInstance3D = race.circuit.get_node("Scenery/Surface")
	var road: ShaderMaterial = surface.get_active_material(0)
	var sky: WorldEnvironment = race.circuit.get_node("Scenery/Sky")
	var sky_shader: ShaderMaterial = sky.environment.sky.sky_material
	var active: int = mirror.render_target_update_mode
	var high_count: int = rival._effects._smoke[0].amount
	_check(mirror.size == Vector2i(576, 160), "auto high mirror detail")
	_check(road != surface.mesh.surface_get_material(0), "reflection material is local")
	_check(road.get_shader_parameter("reflected_horizon") == sky_shader.get_shader_parameter("horizon"),
		"road uses circuit horizon")
	_check(rival._paint.get_shader_parameter("reflected_sun") == sky_shader.get_shader_parameter("direction"),
		"bodywork uses circuit sun")
	profile.shadows = 1
	profile.reflections = 1
	profile.particles = 1
	profile.mirror_quality = 1
	profile.apply_graphics()
	profile.update()
	_check(not light.shadow_enabled and profile._shadow_quality == 0, "shadow override off")
	_check(mirror.size == Vector2i(288, 80) and mirror.render_target_update_mode == active,
		"low mirror detail keeps frame cadence")
	_check(road.get_shader_parameter("reflection_quality") == 0 and
		rival._paint.get_shader_parameter("reflection_quality") == 0, "reflections off")
	_check(rival._effects._smoke.is_empty() and not rival._effects._dust and not rival._effects._sparks,
		"particles off preserves tyre marks without allocating emitters")
	_check(race.circuit.props.limit == 0, "no scenery debris")
	rival.crash(1.)
	rival.animate(.03, 14., 0., .95, 0., false)
	_check(rival._effects._tracing and rival._body.extra_cull_margin < 2., "skids without flying debris")
	rival.repair()
	profile.quality = 0
	for level in [2, 3]:
		profile.shadows = level
		profile.reflections = level
		profile.particles = level
		profile.mirror_quality = level
		profile.apply_graphics()
		profile.update()
		_check(light.shadow_enabled and profile._shadow_quality == level - 1, "shadow tier")
		_check(mirror.size == (Vector2i(432, 120) if level == 2 else Vector2i(576, 160)), "mirror tier")
		_check((rival._effects._smoke[0].amount == high_count) == (level == 3), "emitter tier")
		_check(road.get_shader_parameter("reflection_quality") == level - 1 and
			rival._paint.get_shader_parameter("reflection_quality") == level - 1, "reflection tier")
		for part in rival.find_children("*", "VisualInstance3D", true, false):
			_check(part.layers == 4, "recreated emitter camera layer")
	profile.quality = 2
	for key in ["shadows", "reflections", "particles", "mirror_quality"]:
		profile.set(key, 0)
	profile.apply_graphics()
	profile.update()


func _instruments(hud: Node, driver: Dictionary, other: Dictionary) -> void:
	var map: Node2D = hud._map
	hud._process(0.0)
	var dot: Node2D = map._dots[other.id]
	var gate: int = driver.gate
	var start: Vector2 = map._target.position
	_check(hud._map_bounds.has_point(map._arrow.global_position), "marker follows the latest mobile layout")
	_check(dot.position.is_equal_approx(Vector2(other.x, other.z) * map._zoom), "mapped opponent")
	driver.gate = (gate + 1) % 8
	other.finish_ms = 120000
	hud._process(0.0)
	_check(map._target.position != start and not dot.visible, "next checkpoint and finished rival")
	driver.gate = gate
	other.finish_ms = 0
	hud._process(0.0)
	_check(map._dots[other.id] == dot and dot.visible, "reuse the same marker")
	_check(map.get_child_count() == 4 and not map._mark.visible and map.find_children("*", "Label", true, false).is_empty(),
		"minimap only shows the next ring, arrow and rival marker outside a bounty")
	driver._mission = other.id
	driver._target_name = "Assigned rival"
	hud._process(0.0)
	_check(map._mark.visible and map._mark.position.is_equal_approx(dot.position), "private bounty reticle")
	other._invisible = true
	hud._process(0.0)
	_check(not dot.visible and not map._mark.visible, "target never reveals an invisible rival")
	driver.erase("_mission")
	driver.erase("_target_name")
	other.erase("_invisible")
	hud._process(0.0)
	_check(hud._order.visible and hud._order._order.size() == 2, "running order remains visible")
	var compact: Node = load("res://client/ui/race_order.gd").new()
	compact.layout(Rect2(0, 0, 320, 48), {1: "WatermelonWest", 2: "WatermelonEast"}, {})
	_check(compact._names[1] != compact._names[2], "clipped names in the rank list stay distinct")
	compact.free()


func _projection(race: Node, camera: Camera3D, car: Node3D) -> void:
	var hud := race.get_node("%HUD")
	var label: Node2D = hud._labels[2]
	var player: Dictionary = race._roster[2]
	var start := car.global_transform
	# The camera settles at this transform as the previous frame interpolates.
	var pose := camera.global_transform
	for distance in [10.0, 35.0, 80.0, 180.0]:
		await physics_frame
		var above := pose * Vector3(-0.12 * distance, 0, -distance)
		car.global_transform = Transform3D(Basis.IDENTITY, above - Vector3.UP * (car.tag_height() + 0.12))
		car.reset_physics_interpolation()
		await process_frame
		race._process(0)
		_check(label.visible and label.title == player.name, "tag visible over a car at %d m" % distance)
		var pin := camera.unproject_position(above)
		_check(label.position.distance_to(pin) <= .02, "center of tag follows the car")
		var fixed := label.position
		player.online = false
		hud.notify("SPLAT!")
		hud.driver.place = 2
		race._process(0)
		_check(label.position == fixed and label.title == player.name and not label.connected,
			"neither a rank change, a notice nor a disconnect displaces a label")
		player.online = true
		hud.driver.place = 1
		hud.notify("", 0.0)
	# An online menu leaves the camera and all cars moving underneath it.
	race._paused = true
	await physics_frame
	var moved := pose * Vector3(4.0, 1.0, -18.0)
	car.global_position = moved - Vector3.UP * (car.tag_height() + 0.12)
	car.reset_physics_interpolation()
	await process_frame
	race._process(0)
	_check(label.position.distance_to(camera.unproject_position(moved)) <= .02,
		"tag keeps up behind an open race menu")
	race._paused = false
	await physics_frame
	car.global_position = pose * Vector3(0, 0, 8)
	car.reset_physics_interpolation()
	await process_frame
	race._process(0)
	_check(not label.visible, "no mirrored labels behind camera")
	car.global_transform = start
	car.reset_physics_interpolation()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("Presentation failed at " + message)
		_failed = true
