extends SceneTree
## The settings sample renders the real HUD with a private roster. Exercise
## the same widgets under all three presets without a network or a race.
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
var _failed := false
var _profile: Node
var _settings: Control


func _initialize() -> void:
	create_timer(25.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.handheld = true
	_profile.touch = 1
	_profile.shake = true
	_profile.reduced_motion = false
	_settings = load("res://client/ui/settings.tscn").instantiate()
	root.add_child(_settings)
	await _navigation()
	await _presets()
	_reset()
	_motion()
	_analog_feedback()
	_settings.close()
	await process_frame
	if not _failed:
		print("Dashboard presets, countdown, safe navigation, reset scope and reduced motion passed")
	quit(1 if _failed else 0)


func _navigation() -> void:
	var card := _settings.get_node("%Card") as Control
	var tabs := _settings.get_node("%Tabs")
	var scroll := _settings.get_node("%Scroll") as ScrollContainer
	_check(tabs.get_child_count() == 8, "Eight settings categories")
	for extent in [Vector2i(1800, 720), Vector2i(1152, 864), Vector2i(1152, 720)]:
		root.size = extent
		await process_frame
		await process_frame
		var safe: Vector4 = _profile.safe_insets(_settings)
		var area := _settings.get_global_rect().grow_individual(-safe.x, -safe.y, -safe.z, -safe.w)
		_check(area.grow(1.).encloses(card.get_global_rect()), "Safe settings margins at %s" % extent)
		_check(card.get_global_rect().encloses(tabs.get_child(7).get_global_rect()), "Last category visible")
	_settings._fit_panel(Vector2(956, 548))
	for i in tabs.get_child_count():
		_settings._select(i)
		await process_frame
		await process_frame
		_check(card.size.x <= 956. and card.size.y <= 548., "Settings respect simulated phone cutouts on page %d" % i)
	_settings._layout()
	_settings._select(0)
	await process_frame
	await process_frame
	scroll.scroll_vertical = 120
	_settings.gamepad_cycle(1)
	_check(_settings._page == 1 and _settings.get_node("%Guide").has_focus(), "Shoulder switches and focuses the guide")
	await process_frame
	_settings.gamepad_cycle(-1)
	await process_frame
	await process_frame
	_check(scroll.scroll_vertical == 120, "Preserve category scroll position")
	scroll.scroll_vertical = 0
	_settings._select(3)
	await process_frame
	await process_frame
	var slider := _settings.find_child("touch_inset", true, false) as HSlider
	var pos := slider.get_global_rect().get_center()
	_finger(pos, true)
	_finger(pos - Vector2(120, 0), false)
	_check(_settings._page == 3, "Horizontal adjustment stays on the slider page")
	var title := _settings.get_node("%Title") as Control
	pos = title.get_global_rect().get_center()
	_finger(pos, true)
	var drag := InputEventScreenDrag.new()
	drag.position = pos + Vector2(0, 54)
	_settings._input(drag)
	_finger(pos - Vector2(122, 0), false)
	_check(_settings._page == 3, "Vertical scroll cannot end as a page swipe")
	_finger(pos, true)
	_finger(pos - Vector2(122, 0), false)
	_check(_settings._page == 4, "Page swipe from a label")


func _finger(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = down
	_settings._input(event)


func _presets() -> void:
	_profile.hud_preset = 1
	_settings._select(6)
	await process_frame
	await process_frame
	var preview := _settings.find_child("DashboardPreview", true, false)
	var hud: Control = preview.dash
	var face: Node2D = hud._dial
	var order: Node2D = hud._order
	var route: Node2D = hud._map
	var sample: Dictionary = hud.driver
	_check(hud.preview and not hud.get_node_or_null("%Tools"), "Preview cannot capture driving input")
	var size_before := hud.size
	var phone := Vector4(98, 86, 98, 86)
	hud.size = Vector2(1152, 720)
	hud._fit(phone, true)
	_check(not hud._mirror_bounds.intersects(hud._clock) and not hud._mirror_bounds.intersects(hud._link),
		"Phone mirror between the two instrument clusters")
	_check(not hud._order.bounds.intersects(hud._speed) and hud._map_bounds.position.y >= hud._rank.end.y + 90,
		"Timing, fuel, positions and pedals clear the cutouts")
	hud.size = size_before
	hud._layout()
	_check(order._ranks().size() == 6 and face._needle.visible, "Standard shifts and full standings")
	var changes := {"face": 0, "map": 0}
	face.draw.connect(func(): changes.face += 1)
	route.draw.connect(func(): changes.map += 1)
	await process_frame
	var initial := changes.duplicate()
	for i in 5:
		sample.x += 1.
		hud.speed += 1
		hud._process(.016)
		await process_frame
	_check(changes == initial, "Moving gauges and markers reuse their faces")
	var choices := ["Minimal", "Standard", "Detailed"]
	_settings._shift("hud_preset", choices, -1)
	sample.place = 6
	hud.frame.cars[5].place = 3
	hud._process(.016)
	_check(order._ranks() == PackedInt32Array([0, 4, 5]) and not face._needle.visible, "Minimal keeps the leader, next rival and driver")
	_settings._shift("hud_preset", choices, -1)
	sample.merge({"vx": 6., "vz": 0., "yaw": 0., "tune": 2}, true)
	hud.gear = 2
	hud.speed = 100
	hud._process(.016)
	_check(face._slip == 90 and face._rpm == 100 and face._gear == "M2", "Detailed shows lateral slip and manual redline")
	sample.vx = 0.
	hud.gear = -1
	hud._process(.016)
	_check(face._slip == 0 and face._gear == "R", "No slip at rest and reverse overrides a manual gear")
	_settings._shift("hud_preset", choices, 1)
	hud.online = true
	hud.shared = true
	hud.actions = Crew.LEFT | Crew.RIGHT | Crew.RECOVER
	hud.mods = Rules.BLIND_DRIVER
	hud._process(.016)
	_check(hud.blind() and not route.visible, "No map for a blind pilot even when layouts change")
	_settings._shift("hud_preset", choices, 1)
	hud._process(.016)
	_check(hud.blind() and not route.visible, "Standard respects the same blindfold")
	hud.spectating = true
	hud._process(.016)
	_check(not hud.blind() and route.visible, "Spectating restores the route")
	hud.local_id = 0
	_check(hud._notice_center().y < hud.size.y - 190, "Room prediction strip leaves space for notice")
	hud.frame.phase = "countdown"
	hud.frame.time_ms = -1850
	hud._process(.016)
	_check(hud._lights.visible and hud._lights._beat == 2, "Countdown follows the simulation")
	hud.reconnecting = true
	hud._process(.016)
	_check(not hud._lights.visible, "Reconnect has priority over countdown")
	hud.reconnecting = false
	hud.frame.phase = "racing"
	_profile.reduced_motion = true
	_profile.changed.emit()
	hud.frame.time_ms = 0
	hud._process(.016)
	_check(hud._lights.visible and hud._lights._beat == 0 and hud._lights.scale == Vector2.ONE,
		"Reduced motion keeps the green signal static")
	hud.frame.time_ms = 850
	hud._process(.016)
	_check(not hud._lights.visible and not preview.is_processing(), "Preview motion and expired signal stop")


func _reset() -> void:
	_profile.hud_preset = 2
	_profile.touch_inset = 67
	_settings._request_reset()
	_settings.back()
	_check(_profile.hud_preset == 2, "Cancel never changes preferences")
	_settings._request_reset()
	_settings._reset_page()
	_check(_profile.hud_preset == _profile.defaults.hud_preset and _profile.reduced_motion and
		_profile.touch_inset == 67, "Reset keeps other categories intact")
	_settings._select(5)
	_check(not _settings.get_node("%Reset").visible, "No blanket reset for account data")


func _motion() -> void:
	var camera: Camera3D = load("res://client/driving/chase_camera.gd").new()
	root.add_child(camera)
	camera.hit(1.)
	_check(camera._shake == 0., "Reduced motion overrides shake")
	_profile.reduced_motion = false
	camera.hit(1.)
	_check(camera._shake == 1., "Original shake preference survives")
	_profile.reduced_motion = true
	_check(camera._jolt(0., .016) == Vector3.ZERO, "Switching off motion stops an existing hit")
	camera.queue_free()


func _analog_feedback() -> void:
	_profile.mobile_control = 1
	_profile.transmission = 1
	var pad: Control = load("res://client/driving/controller.gd").new()
	pad.size = Vector2(1152, 720)
	root.add_child(pad)
	var center: Vector2 = pad._areas.stick.get_center()
	var gas: Node2D = pad._display._pads.gas
	var brake: Node2D = pad._display._pads.brake
	pad._pointer(4, center - Vector2(0., 40.), true)
	_check(gas.active and gas.meter.visible and gas.meter.scale.y > 0. and gas.meter.scale.y < 1.,
		"Joystick shows proportional pressure on the manual gas pedal")
	pad._pointer(4, center + Vector2(0., 80.), true)
	_check(not gas.active and brake.active, "Joystick switches from gas to brake")
	pad._pointer(4, center, false)
	_check(not brake.active and not brake.meter.visible, "Releasing the stick clears pedal feedback")
	pad.queue_free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
