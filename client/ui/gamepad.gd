extends CanvasLayer
## Route controller input to the topmost menu, or to the active driver.
## A keyboard can traverse a menu before the pointer gives it focus.
signal device_changed(device: int)
signal back_requested
signal navigation_changed(kind: String)
const Keyboard := preload("res://client/ui/pad_keyboard.gd")
const DIRECTIONS := {
	JOY_BUTTON_DPAD_UP: SIDE_TOP, JOY_BUTTON_DPAD_DOWN: SIDE_BOTTOM,
	JOY_BUTTON_DPAD_LEFT: SIDE_LEFT, JOY_BUTTON_DPAD_RIGHT: SIDE_RIGHT,
}
var scope: Callable
var device := -1
var navigating := false
var _keyboard: Keyboard
var _direction := -1
var _repeat := 0.0
var _screen: Control
var _focused := true
var _last_kind := ""
var _last_move := 0
const ARROWS := {KEY_UP: SIDE_TOP, KEY_DOWN: SIDE_BOTTOM, KEY_LEFT: SIDE_LEFT, KEY_RIGHT: SIDE_RIGHT}


func _ready() -> void:
	layer = 40
	process_mode = PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_connected)
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		_select(pads[0])


func _connected(id: int, connected: bool) -> void:
	if connected and device < 0:
		_select(id)
	elif not connected and id == device:
		var pads := Input.get_connected_joypads()
		pads.erase(id)
		_select(pads[0] if not pads.is_empty() else -1)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		# A release in another window won't reach us.
		_direction = -1
		_focused = false
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_focused = true


func _select(id: int) -> void:
	var had_focus := navigating
	_direction = -1
	device = id
	device_changed.emit(id)
	navigating = id >= 0
	if not navigating:
		_navigation("")
		if _keyboard:
			_keyboard.close()
		if had_focus:
			get_viewport().gui_release_focus()


func _process(delta: float) -> void:
	if not _focused:
		return
	if _keyboard and not _keyboard.valid_field():
		_keyboard.close()
	if not navigating:
		return
	var current: Control = _keyboard if _keyboard else scope.call()
	if current != _screen:
		_direction = -1
		_screen = current
	if not current:
		return
	_focus(current)
	if _direction != -1:
		_repeat -= delta
		if _repeat <= 0.0:
			_move(current, _direction)
			_repeat = 0.065 if get_viewport().gui_get_focus_owner() is HSlider else 0.15


func dismiss_keyboard() -> bool:
	if not _keyboard:
		return false
	_keyboard.close()
	return true


func _navigation(kind: String) -> void:
	if _last_kind != kind:
		_last_kind = kind
		navigation_changed.emit(kind)


func _keys(event: InputEventKey) -> void:
	if event.alt_pressed or event.meta_pressed or event.ctrl_pressed:
		return
	var current: Control = _keyboard if _keyboard else scope.call()
	# Let the binding editor handle shortcuts and explain reserved arrows.
	if not current or (current.has_method("is_rebinding") and current.is_rebinding()):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and _available(focus, current):
		return
	var code := event.keycode
	if code in ARROWS:
		_move(current, ARROWS[code])
	elif code in [KEY_PAGEUP, KEY_PAGEDOWN] and current.has_method("gamepad_cycle"):
		current.gamepad_cycle(-1 if code == KEY_PAGEUP else 1)
	elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_focus(current)
		return
	else:
		return
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _focused:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			navigating = false
			_direction = -1
			if event is InputEventKey:
				_navigation("keys")
				_keys(event)
			else:
				_navigation("")
		return
	if event is not InputEventJoypadButton and event is not InputEventJoypadMotion:
		return
	var motion := event is InputEventJoypadMotion
	var intentional := false
	if motion:
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			intentional = absf(event.axis_value) >= maxf(0.4, Profile.deadzone * 0.01)
		elif event.axis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
			intentional = event.axis_value >= 0.15
	else:
		intentional = event.pressed
	if intentional:
		if device != event.device:
			_select(event.device)
		navigating = true
		_navigation("pad")
	if not navigating or device != event.device:
		return

	var current: Control = _keyboard if _keyboard else scope.call()
	if not current:
		# Race actions are read by the driving controller.
		return
	get_viewport().set_input_as_handled()
	if current.has_method("capture_controller") and current.capture_controller(event):
		_direction = -1
		return
	if motion:
		_stick(current, event)
		return
	if event.button_index in DIRECTIONS:
		var direction: int = DIRECTIONS[event.button_index]
		if event.pressed:
			_start_move(current, direction)
		elif _direction == direction:
			_direction = -1
	elif event.pressed:
		_direction = -1
		_press(current, event.button_index)


func _stick(current: Control, event: InputEventJoypadMotion) -> void:
	if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return
	var sides := [SIDE_LEFT, SIDE_RIGHT] if event.axis == JOY_AXIS_LEFT_X else [SIDE_TOP, SIDE_BOTTOM]
	if absf(event.axis_value) < 0.35 and _direction in sides:
		_direction = -1
	elif absf(event.axis_value) > 0.60:
		var next: int = sides[0 if event.axis_value < 0 else 1]
		if _direction == -1 or (_direction in sides and _direction != next):
			_start_move(current, next)


func _start_move(current: Control, direction: int) -> void:
	_direction = direction
	_repeat = 0.38
	_move(current, direction)


func _press(current: Control, button: JoyButton) -> void:
	if _keyboard and _keyboard.shortcut(button):
		return
	if button in [JOY_BUTTON_B, JOY_BUTTON_START]:
		back_requested.emit()
	elif button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		if current.has_method("gamepad_cycle"):
			current.gamepad_cycle(-1 if button == JOY_BUTTON_LEFT_SHOULDER else 1)
	elif button == JOY_BUTTON_A:
		var chosen := _focus(current)
		if chosen is Button:
			if Profile.rumble > 0 and device in Input.get_connected_joypads():
				Input.start_joy_vibration(device, .002 * Profile.rumble, .0005 * Profile.rumble, .036)
			if chosen is OptionButton:
				chosen.show_popup()
			else:
				chosen.pressed.emit()
		elif chosen is LineEdit:
			_keyboard = Keyboard.new()
			add_child(_keyboard)
			_keyboard.closed.connect(_finish_edit.bind(chosen))
			_keyboard.open(chosen)


func _finish_edit(saved: bool, field: LineEdit) -> void:
	if not saved and _keyboard.valid_field():
		_grab(field)
	_keyboard = null


func _available(item: Control, current: Control) -> bool:
	if not item or not current.is_ancestor_of(item) or not item.is_visible_in_tree():
		return false
	if item is Button:
		return not item.disabled and item.focus_mode == Control.FOCUS_ALL
	return (item is HSlider or item is LineEdit) and item.editable


func _focus(current: Control) -> Control:
	var focused := get_viewport().gui_get_focus_owner()
	if _available(focused, current):
		return focused
	if current.has_method("gamepad_default"):
		focused = current.gamepad_default()
		if _available(focused, current):
			return _grab(focused)
	var first: Control
	for item in current.find_children("*", "Control", true, false):
		if _available(item, current):
			if item.has_meta("gamepad_default"):
				return _grab(item)
			if not first:
				first = item
	return _grab(first) if first else null


func _grab(target: Control) -> Control:
	if target != get_viewport().gui_get_focus_owner():
		var now := Time.get_ticks_msec()
		if now - _last_move > 90:
			Sound.effect("select", .10, 1.31)
			_last_move = now
	if target is LineEdit:
		var previous: bool = target.virtual_keyboard_show_on_focus
		target.virtual_keyboard_show_on_focus = false
		target.grab_focus()
		target.virtual_keyboard_show_on_focus = previous
	else:
		target.grab_focus()
	return target


func _move(current: Control, direction: int) -> void:
	var focus := _focus(current)
	if not focus:
		return
	if direction in [SIDE_LEFT, SIDE_RIGHT]:
		var step := -1 if direction == SIDE_LEFT else 1
		if focus is HSlider:
			focus.value += step * focus.step
			return
		if focus.get_parent().has_meta("gamepad_choice"):
			var action := focus.get_parent().get_node("Previous" if step < 0 else "Next")
			if _available(action, current):
				_grab(action)
				action.pressed.emit()
			return
	var next := focus.find_valid_focus_neighbor(direction)
	# Godot can return a disabled button as a spatial neighbour. Continue
	# through disabled rows, but never traverse into a menu under a modal.
	var visited := [focus]
	while next and current.is_ancestor_of(next) and next not in visited:
		if _available(next, current):
			_grab(next)
			return
		visited.append(next)
		next = next.find_valid_focus_neighbor(direction)
