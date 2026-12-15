extends SceneTree
## Exercise actual screen touch, drag and cancellation events without a phone.
const Layout := preload("res://client/driving/touch_layout.gd")
const Gyro := preload("res://client/driving/gyro_steering.gd")
const Crew := preload("res://client/game/crew.gd")
const VIEW := Vector2(1152, 720)
const ROAD := VIEW * 0.5
var _profile: Node
var _pad: Control
var _errors: Array[String] = []
var _horns := 0
var _rescues := 0


func _initialize() -> void:
	create_timer(5.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(VIEW)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.touch = 1
	_profile.sensitivity = 100
	_profile.touch_inset = 50
	_pad = load("res://client/driving/controller.gd").new()
	_pad.size = VIEW
	root.add_child(_pad)
	_pad.honk.connect(func(): _horns += 1)
	_pad.recover.connect(func(): _rescues += 1)
	_layout()
	_buttons()
	_stick()
	_wheel()
	_slide()
	_gyro()
	_manual_and_navigator()
	_preview()
	await process_frame
	for message in _errors:
		push_error(message)
	if _errors.is_empty():
		print("Touch layouts, tilt steering, multitouch, crew permissions and preview passed")
	quit(0 if _errors.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok and message not in _errors:
		_errors.append(message)


func _mode(value: int) -> void:
	_pad.set_actions(Crew.ALL)
	_profile.mobile_control = value
	_profile.changed.emit()
	_pad.poll()
	_check(_pad.axes == Vector2.ZERO and not _pad.drifting, "Mode change clears active fingers")


func _center(key: String) -> Vector2:
	return _pad._areas[key].get_center()


func _touch(id: int, point: Vector2, pressed := true, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)
	_pad.poll()


func _drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	root.push_input(event, true)
	_pad.poll()


func _layout() -> void:
	var base := Vector4(28, 22, 28, 22)
	for mode in Layout.Mode.size():
		var normal := Layout.touch_bounds(VIEW, base, mode, 50)
		_check(normal[0].position.x == 80 and normal[1].end == Vector2(1072, 656), "Default margins")
		for safe in [base, Vector4(98, 46, 98, 46), Vector4(98, 61, 98, 61), Vector4(98, 86, 98, 86)]:
			for amount in [0, 50, 100]:
				var bounds := Layout.touch_bounds(VIEW, safe, mode, amount)
				var areas := Layout.areas(bounds, mode)
				_check(bounds[0].position.y >= safe.y + 252, "Map and FPS clear home indicator layout")
				_check(bounds[1].position.y >= safe.y + 323, "Five standings rows fit above speed and pedals")
				_check(areas.has("drift") and areas.drift.size.y >= 55, "Drift fits every layout")
				_check(bounds[0].position.x >= safe.x and bounds[1].end.x <= VIEW.x - safe.z,
					"Respect cutouts")
				_check(bounds[0].end.y <= VIEW.y - safe.w and bounds[1].end.y <= VIEW.y - safe.w,
					"Clear the home indicator")
				for key in areas:
					for other in areas:
						if key != other:
							_check(not areas[key].intersects(areas[other]), "No overlapping hit targets")
				_check(areas.gas.size.x >= 95 and areas.horn.size.y >= 55, "Preserve target sizes")


func _buttons() -> void:
	_mode(Layout.Mode.BUTTONS)
	_touch(5, Vector2(1000, 69))
	_drag(5, ROAD)
	_check(not _pad.drifting, "Touch starting on the tools cannot become a road hold")
	_touch(5, ROAD, false)
	var gas: Rect2 = _pad._areas.gas
	_touch(4, gas.get_center() - Vector2(gas.size.x / 2 + 3, 0))
	_check(_pad.axes == Vector2.DOWN, "Allow a near miss on a pedal")
	_touch(4, ROAD, false)
	_touch(0, _center("left"))
	_touch(1, _center("gas"))
	_touch(2, _center("drift"))
	_check(_pad.axes == Vector2(-1, 1) and _pad.drifting, "Dedicated drift with steering and gas")
	_touch(2, _center("drift"), false)
	_check(not _pad.drifting and _pad.axes == Vector2(-1, 1), "Release only drift")
	_touch(2, ROAD)
	_check(_pad.axes == Vector2(-1, 1) and _pad.drifting, "Three independent touches")
	_drag(0, _center("right"))
	_touch(2, ROAD, false)
	_check(_pad.axes == Vector2(1, 1) and not _pad.drifting, "Slide and release independently")
	_drag(1, ROAD)
	_drag(1, _center("reset"))
	_check(not _pad.drifting and _rescues == 0, "No accidental drift or recovery from a drag")
	_drag(1, _center("brake"))
	_check(_pad.axes == Vector2(1, -1), "Slide between pedals")
	_touch(0, _center("right"), false, true)
	_check(_pad.axes == Vector2.UP, "Cancel only one finger")
	_touch(3, _center("horn"))
	_drag(3, _center("horn"))
	_touch(4, _center("reset"))
	_drag(4, _center("reset"))
	_check(_horns == 1 and _rescues == 1, "One horn and recovery per press")
	_pad.set_actions(Crew.GAS | Crew.LEFT)
	_touch(5, _center("right"))
	_touch(6, _center("brake"))
	_touch(7, _center("reset"))
	_touch(8, ROAD)
	_touch(10, _center("drift"))
	_check(not _pad._display._pads.drift.visible, "Hide the button when a teammate owns drift")
	_touch(9, _center("horn"))
	_check(_pad.axes == Vector2.ZERO and not _pad.drifting, "Block unassigned actions")
	_check(_horns == 2 and _rescues == 1, "Shared horn, restricted recovery")


func _stick() -> void:
	_mode(Layout.Mode.JOYSTICK)
	var at := _center("stick")
	_touch(0, at + Vector2(2, -3))
	_check(_pad.axes == Vector2.ZERO, "Center dead zone")
	_drag(0, at + Vector2(0, -40))
	_check(_pad.axes.y > 0.4 and _pad.axes.y < 0.6, "Analog acceleration")
	for i in 16:
		var direction := Vector2.from_angle(i * TAU / 16)
		_drag(0, at + direction * 78)
		var actual := Vector2(_pad.axes.x, -_pad.axes.y)
		_check(absf(actual.angle_to(direction)) < 0.07 and actual.length() > 0.98, "360-degree reach")
	_drag(0, at + Vector2(-70, -70))
	_check(_pad.axes.is_equal_approx(Vector2(-1, 1)), "Full diagonal acceleration")
	_touch(1, at + Vector2(70, 70))
	_touch(1, at, false)
	_check(_pad.axes.is_equal_approx(Vector2(-1, 1)), "Second finger cannot steal thumb")
	_drag(0, at + Vector2(0, 275))
	_check(_pad.axes == Vector2.UP, "Outside the pad retains full reverse")
	_touch(2, _center("gas"))
	_check(_pad.axes == Vector2.UP, "Brake wins over gas")
	_touch(0, ROAD, false)
	_check(_pad.axes == Vector2.DOWN, "Gas pedal remains held after stick release")
	_pad.set_actions(Crew.BRAKE | Crew.RIGHT)
	_touch(3, at + Vector2(-70, -70))
	_check(_pad.axes == Vector2.ZERO, "Block both unassigned analog directions")
	_drag(3, at + Vector2(70, 70))
	_check(_pad.axes.is_equal_approx(Vector2(1, -1)), "Allow assigned directions")
	_pad.set_actions(Crew.GAS)
	_touch(4, at + Vector2(0, -85))
	_check(_pad.axes == Vector2.DOWN, "Gas-only thumb")
	_pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_pad.axes == Vector2.ZERO, "Backgrounded controls reset")
	_pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_drag(4, ROAD)
	_check(_pad.axes == Vector2.ZERO and not _pad.drifting, "Ignore drag after focus loss")


func _wheel() -> void:
	_mode(Layout.Mode.WHEEL)
	var at := _center("wheel")
	_touch(0, at + Vector2.UP * 90)
	_touch(1, _center("gas"))
	_drag(0, at + Vector2(60, -60))
	_check(_pad.axes.is_equal_approx(Vector2(0.5, 1)), "Clockwise quarter of total travel")
	_drag(0, at + Vector2.RIGHT * 90)
	_check(_pad.axes.is_equal_approx(Vector2(1, 1)), "Quarter turn to full lock")
	_touch(0, ROAD, false)
	_touch(2, at + Vector2.from_angle(deg_to_rad(170)) * 85)
	_drag(2, at + Vector2.from_angle(deg_to_rad(-170)) * 85)
	_check(is_equal_approx(_pad.axes.x, 20.0 / 90.0), "Shortest path across angle seam")
	_drag(2, at)
	_drag(2, at + Vector2.RIGHT * 90)
	_check(is_equal_approx(_pad.axes.x, 20.0 / 90.0), "No flip across wheel hub")
	_touch(2, at, false)
	_touch(3, at + Vector2(10, 0))
	_check(_pad.axes.x == 0, "Neutral hub press")
	_drag(3, at - Vector2(90, 0))
	_check(_pad.axes.x == -1, "Hub drag alternative")


func _slide() -> void:
	_mode(Layout.Mode.SLIDE)
	var at := _center("slide")
	_touch(0, at - Vector2(50, 0))
	_check(_pad.axes.x < -0.4 and _pad.axes.x > -0.6, "Analog slide strip")
	_drag(0, ROAD)
	_check(_pad.axes == Vector2.RIGHT and not _pad.drifting, "Track thumb outside strip")
	_touch(1, ROAD)
	_check(_pad.drifting, "Separate drift finger")
	_profile.touch_inset = 100
	_profile.changed.emit()
	_check(_center("slide").x > at.x and _center("slide").y < at.y, "Move controls inward")
	_check(_pad.axes == Vector2.ZERO and not _pad.drifting, "Clear fingers on relayout")
	_touch(3, Vector2(576, 588))
	_check(not _pad.drifting, "The crew caption is outside the drift area")
	_touch(2, _center("gas"))
	_pad.enable(false)
	_pad.enable(true)
	_pad.poll()
	_check(_pad.axes == Vector2.ZERO, "Pause does not leave a stuck gas pedal")


func _gyro() -> void:
	const DT := 1.0 / 60.0
	for sensor in ["gravity", "gyroscope", "accelerometer"]:
		_check(ProjectSettings.get_setting("input_devices/sensors/enable_" + sensor), "Enable " + sensor)
	var motion := Gyro.new()
	for pitch in [0.0, PI / 4.0, PI / 2.0]:
		var level := Vector3(0, -cos(pitch), -sin(pitch)) * 9.81
		var clockwise := Vector3(0, sin(pitch), -cos(pitch))
		motion.stop()
		motion._measure(level, Vector3.ZERO, DT)
		motion._measure(level, clockwise * 3, DT)
		_check(motion.steering(0, 28) > 0, "Gyro anticipates a right turn")
		for i in 40:
			motion._measure(level, Vector3.ZERO, DT)
		_check(motion.steering(0, 28) == 0, "Gravity corrects gyro drift")
		for degrees in [-32, -15, -1, 0, 1, 15, 32]:
			var angle := deg_to_rad(degrees)
			for i in 45:
				motion._measure(level * cos(angle) + Vector3.RIGHT * 9.81 * sin(angle), Vector3.ZERO, DT)
			var expected := signf(degrees) * clampf((absf(degrees) - 2) / 26, 0, 1)
			_check(absf(motion.steering(0, 28) - expected) < 0.001, "Analog tilt across phone pitches")
	motion._measure(Vector3(NAN, 0, 0), Vector3.ZERO, DT)
	_check(motion.steering(0, 28) == 1, "Reject a single invalid sample")
	for i in 16:
		motion._measure(Vector3.ZERO, Vector3.ZERO, DT)
	_check(motion.steering(0, 28) == 0, "Clear stale motion")
	motion._android = true
	for reverse in [1, -1, 1]:
		for i in 35:
			motion._measure(Vector3(4.9, -8.49, 0) * reverse, Vector3.ZERO, DT)
		_check(motion.steering(0, 28) == 1, "Right edge down after a 180 degree rotation")
		for i in 35:
			motion._measure(Vector3(-4.9 * reverse, 0, -8.49), Vector3.ZERO, DT)
		_check(motion.steering(0, 28) == -1, "Landscape rotation persists near face-up")

	_mode(Layout.Mode.GYRO)
	_touch(0, _center("slide") - Vector2(94, 0))
	_check(_pad.axes.x == -1, "Touch fallback without motion data")
	_touch(0, ROAD, false)
	# Feed screen-relative gravity without requiring host motion hardware.
	_pad.gyro._measure(Vector3(4.9, -8.49, 0), Vector3.ZERO, DT)
	_pad.poll()
	_check(_pad.axes == Vector2.RIGHT, "Tilt changes only steering")
	var indicator: Node2D = _pad._display._knob
	_check(is_equal_approx(indicator.position.x, 132 * Layout.SLIDE_TRAVEL), "Tilt moves the thumb indicator")
	_touch(0, _center("gas"))
	_touch(1, _center("slide"))
	_check(_pad.axes == Vector2.DOWN, "Slider overrides tilt while held")
	_check(indicator.position == Vector2.ZERO, "Live slider takes over the indicator")
	_touch(1, ROAD, false)
	_check(_pad.axes == Vector2.ONE, "Tilt resumes on release")
	_touch(2, _center("gyro"))
	_check(_pad.axes == Vector2.DOWN, "Recenter keeps gas held")
	_profile.gyro_center = 0.0
	_pad.set_actions(Crew.LEFT)
	_pad.poll()
	_check(_pad.axes == Vector2.ZERO, "Tilt honors single-direction ownership")
	_pad.set_actions(Crew.RIGHT)
	_pad.poll()
	_check(_pad.axes == Vector2.RIGHT, "Steering action handoff")
	_pad.set_actions(Crew.GAS)
	_pad.poll()
	_check(_pad.gyro.state == "idle" and _pad.axes == Vector2.ZERO, "Pedal-only seat stops motion")
	_check(not indicator.is_visible_in_tree() and _pad._display._pads.gas.visible, "Hide steering for pedals")
	_pad.set_actions(Crew.ALL)
	_check(indicator.is_visible_in_tree(), "Restore steering on handoff")
	_pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_pad.gyro.state == "idle", "Focus loss stops motion")
	_pad.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_mode(Layout.Mode.BUTTONS)
	_check(_pad.gyro.state == "idle", "Changing layout stops motion")


func _manual_and_navigator() -> void:
	for mode in Layout.Mode.size():
		_mode(mode)
		_profile.transmission = 1
		_profile.changed.emit()
		var gas := _center("gas")
		var travel: Vector2 = Vector2.DOWN * _pad._areas.gas.size.y
		_touch(1, gas)
		_drag(1, gas - travel * .45)
		_drag(1, gas - travel * .94)
		_check(_pad.tune() == 2 and _pad.axes.y == 1., "One upshift on a long swipe in layout %d" % mode)
		_drag(1, gas)
		_check(_pad.tune() == 2, "Returning to center undid a shift")
		_drag(1, gas - travel * .4)
		_check(_pad.tune() == 3, "Second swipe without lifting")
		_drag(1, gas)
		_drag(1, gas + travel * .4)
		_check(_pad.tune() == 2 and _pad.axes.y == 1., "Downshift without dropping gas")
		_pad.set_actions(0)
		_check(_pad._shift_touches.is_empty() and _pad.gyro.state == "idle", "Navigator owns no gestures or gyro")
		var before := Vector2i(_horns, _rescues)
		for action: String in _pad._areas:
			var point := _center(action)
			_check(_pad._display._pads[action].visible == (action == "horn"), "Navigator sees only the shared horn")
			_touch(2, point)
			_drag(2, point + Vector2(60, -90))
			_check(_pad.axes == Vector2.ZERO and not _pad.drifting and _pad.tune() == 0, "Navigator drove via " + action)
			_touch(2, point, false)
		_touch(3, ROAD)
		_check(not _pad.drifting and _pad.axes == Vector2.ZERO, "Navigator drifted by holding the road")
		_touch(3, ROAD, false)
		_check(_horns == before.x + 1 and _rescues == before.y, "Navigator lost horn or gained recovery")
		_profile.transmission = 0
		_profile.changed.emit()
	_pad.set_actions(Crew.ALL)


func _preview() -> void:
	_profile.touch = 2
	_profile.changed.emit()
	var example: Control = load("res://client/driving/controller.gd").new()
	example.preview = true
	example.size = VIEW
	root.add_child(example)
	_profile.mobile_control = Layout.Mode.WHEEL
	_profile.changed.emit()
	_touch(0, _center("gas"))
	example._pointer(1, ROAD, true)
	example.poll()
	_check(example._touch and example._areas.has("wheel") and not example.is_processing_input(),
		"Preview follows settings even with touch disabled")
	_check(example.axes == Vector2.ZERO and example._touches.is_empty() and not example.drifting,
		"Preview cannot drive")
	_check(_pad.axes == Vector2.ZERO and not _pad._touch, "Disabled mobile controls stay neutral")
