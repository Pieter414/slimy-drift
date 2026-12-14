extends Control
## Input comes from keyboard, gamepad and independent touch pointers.
signal recover
signal switch_camera
signal honk

const UI := preload("res://client/ui/widgets.gd")
const ARROWS := {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN}
var axes := Vector2.ZERO
var drifting := false
var rear := false
var _touches := {}
var _areas := {}
var _pad := -1
var _enabled := true
var _touch := false
var _focused := true


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	Profile.changed.connect(_preferences)
	_layout()


func use_gamepad(device: int) -> void:
	_pad = device


func enable(on: bool) -> void:
	if on == _enabled:
		return
	_enabled = on
	visible = on
	if not on:
		_release()


func _release() -> void:
	axes = Vector2.ZERO
	drifting = false
	rear = false
	_touches.clear()
	queue_redraw()


func _preferences() -> void:
	if _touch != Profile.has_touch_controls():
		_layout()


func _layout() -> void:
	_touch = Profile.has_touch_controls()
	var tall := size.y > size.x
	var w := 80.0 if tall else 111.0
	var y := size.y - w - (43.0 if tall else 32.0)
	_areas = {
		"left": Rect2(21, y, w, w), "right": Rect2(31 + w, y, w, w),
		"gas": Rect2(size.x - w - 21, y - w * 0.28, w, w * 1.28),
		"brake": Rect2(size.x - 2 * w - 32, y + 5, w, w - 5),
		"drift": Rect2(size.x - 2 * w - 39, y - w * 0.94, w * 1.1, w * 0.80),
		"reset": Rect2(21, y - w - 12, w * 1.15, 52),
		"horn": Rect2(31 + w * 1.15, y - w - 12, w * 0.85, 52),
	}
	_release()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_focused = false
		_release()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_focused = true


func _pressed(action: String) -> bool:
	return Input.is_key_pressed(Profile.keys[action]) or (
		ARROWS.has(action) and Input.is_key_pressed(ARROWS[action])
	) or action in _touches.values()


func _trigger(axis: JoyAxis) -> float:
	# Resting triggers can report a small nonzero value, especially on mobile.
	return clampf(inverse_lerp(0.035, 1.0, Input.get_joy_axis(_pad, axis)), 0.0, 1.0)


func poll() -> void:
	if not _enabled or not _focused:
		return
	var steer := float(_pressed("right")) - float(_pressed("left"))
	var gas := float(_pressed("gas"))
	var brake := float(_pressed("brake"))
	drifting = _pressed("drift")
	rear = _pressed("rear")
	if _pad >= 0:
		var stick := Input.get_joy_axis(_pad, JOY_AXIS_LEFT_X)
		var zone := Profile.deadzone * 0.01
		if absf(stick) > zone:
			steer = signf(stick) * inverse_lerp(zone, 1.0, absf(stick))
		if Input.is_joy_button_pressed(_pad, JOY_BUTTON_DPAD_LEFT):
			steer = -1.0
		elif Input.is_joy_button_pressed(_pad, JOY_BUTTON_DPAD_RIGHT):
			steer = 1.0
		gas = maxf(gas, _trigger(JOY_AXIS_TRIGGER_RIGHT))
		brake = maxf(brake, _trigger(JOY_AXIS_TRIGGER_LEFT))
		drifting = drifting or Input.is_joy_button_pressed(_pad, JOY_BUTTON_A)
		rear = rear or Input.is_joy_button_pressed(_pad, JOY_BUTTON_RIGHT_SHOULDER)
	if Profile.auto_gas and brake < 0.01:
		gas = 1.0
	axes.x = clampf(steer * Profile.sensitivity / 100.0, -1.0, 1.0)
	axes.y = -brake if brake > 0.01 else gas


func _input(event: InputEvent) -> void:
	if not _enabled or not _focused or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == Profile.keys.reset:
			recover.emit()
		elif event.keycode == Profile.keys.camera:
			switch_camera.emit()
		elif event.keycode == Profile.keys.horn:
			honk.emit()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y:
			recover.emit()
		elif event.button_index == JOY_BUTTON_X:
			switch_camera.emit()
		elif event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			honk.emit()
	if not _touch:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var down: bool = event is InputEventScreenDrag or event.pressed
		_pointer(event.index, event.position, down)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_pointer(-1, event.position, event.pressed)
		elif event is InputEventMouseMotion and -1 in _touches:
			_pointer(-1, event.position, event.button_mask & MOUSE_BUTTON_MASK_LEFT != 0)


func _pointer(id: int, point: Vector2, down: bool) -> void:
	var previous: String = _touches.get(id, "")
	_touches.erase(id)
	if down:
		for action in _areas:
			if _areas[action].has_point(point):
				_touches[id] = action
				if previous != action:
					if action == "reset":
						recover.emit()
					elif action == "horn":
						honk.emit()
				break
	if previous or id in _touches:
		get_viewport().set_input_as_handled()
		queue_redraw()


func _draw() -> void:
	if not _touch:
		return
	var font := UI.STYLE.get_font("font", "Heading")
	for action in _areas:
		var rect: Rect2 = _areas[action]
		var active: bool = action in _touches.values()
		var primary: bool = action in ["gas", "drift"]
		var fill := Color(UI.HONEY, 0.86) if primary else Color(UI.INK, 0.62)
		var box := UI.shape(UI.MINT if active else fill, 22, 3)
		box.border_color = UI.INK if primary or active else Color(1, 1, 1, 0.78)
		draw_style_box(box, rect)
		var center := rect.get_center()
		var ink := UI.INK if primary or active else Color.WHITE
		if action in ["left", "right"]:
			var d := 1.0 if action == "right" else -1.0
			var points := PackedVector2Array([
				center + Vector2(-d * 9, -16), center + Vector2(d * 9, 0),
				center + Vector2(-d * 9, 16),
			])
			draw_polyline(points, ink, 8.0, true)
		else:
			var px := 19 if size.y > size.x else 22
			var caption: String = "Recover" if action == "reset" else action.capitalize()
			draw_string(font, Vector2(rect.position.x, center.y + px * 0.34), caption,
				HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, ink)
