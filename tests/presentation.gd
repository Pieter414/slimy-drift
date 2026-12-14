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
	hud.tags.clear()
	hud.tags.append({"id": other.id, "text": "Mochi", "pos": Vector2(400, 335)})
	hud._process(0.0)
	var label: Node2D = hud._labels[other.id]
	_check(label.visible and label.title == "Mochi", "rival name tag")
	_check(map._target.position != start and not dot.visible, "next checkpoint and finished rival")
	driver.gate = gate
	other.finish_ms = 0
	hud.tags[0].text = "Offline"
	hud._process(0.0)
	_check(map._dots[other.id] == dot and dot.visible, "reuse the same marker")
	_check(label.title == "Offline", "repaint the name on disconnect")
	hud.tags.clear()
	hud._process(0.0)
	_check(not label.visible, "hide names outside the camera")


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("Presentation failed at " + message)
		_failed = true
