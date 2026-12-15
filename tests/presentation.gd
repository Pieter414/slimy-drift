extends SceneTree
## Layout and visibility regressions on a narrow window and a landscape phone.
const Touch := preload("res://client/driving/touch_layout.gd")
var _failed := false


func _initialize() -> void:
	create_timer(25).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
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
	_check(map.get_child_count() == 3, "minimap only contains the next ring, arrow and rival marker")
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
