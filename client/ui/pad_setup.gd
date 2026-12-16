extends Control
## Driving assignments and travel calibration are staged together. Saving
## changes all local drivers. Cancel, hotplug and a failed sweep keep the
## previous calibration and never replace a binding with an empty action.
signal closed(saved: bool)
const UI := preload("res://client/ui/widgets.gd")
const Pad := preload("res://client/driving/pad_input.gd")
const Calibration := preload("res://client/driving/pad_calibration.gd")
const Monitor := preload("res://client/ui/pad_monitor.gd")
const HINT := "Choose an action and press a button or trigger. An occupied input swaps places."
const CANCEL := "Esc, B or Start cancels."
const LINES := [
	["gas", "brake"], ["left", "right"], ["drift", "reset"],
	["camera", "rear"], ["shift_up", "shift_down"], ["horn"],
]
const ACTIONS := {
	"gas": "Gas", "brake": "Brake", "left": "Turn left", "right": "Turn right",
	"drift": "Drift", "reset": "Recover", "horn": "Horn", "camera": "Camera",
	"rear": "Look back", "shift_up": "Shift up", "shift_down": "Shift down",
}
var pad := Pad.new()
var _zone := 13
var _ids: Array[int] = []
var _slot := 0
var _model := ""
var _active := ""
var _scan: Calibration
var _calibrating := false
var _save: Button
var _cancel: Button
var _buttons := {}
var _box := PanelContainer.new()
var _left := UI.column(10)
var _name: Label
var _connection := UI.centered(UI.label("", 16, true, UI.SUBTLE))
var _live := Monitor.new()
var _selector: HBoxContainer
var _bindings := UI.column(9)
var _tuning := UI.column(10)
var _notify := UI.centered(UI.label(HINT, 17, true, UI.PURPLE))
var _stick := HSlider.new()
var _trigger := HSlider.new()
var _begin: Button
var _test: Button
var _info: Label
var _bind_tab: Button
var _tune_tab: Button
var _rumbling := -1


func _ready() -> void:
	name = "ControllerSetup"
	theme = UI.STYLE
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pad.load_settings(Profile.pad.buttons, Profile.pad.calibration, Profile.pad.trigger_zone)
	_zone = Profile.deadzone
	_box.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 26, 3, 20))
	add_child(_box)
	var panel := UI.column(12)
	_box.add_child(panel)
	var title := UI.row(12)
	title.add_child(UI.expand(UI.label("Controller setup", 31, true)))
	_cancel = _button("Cancel", back)
	_save = _button("Save", _accept, "Primary")
	title.add_child(_cancel)
	title.add_child(_save)
	panel.add_child(title)
	var detail := UI.row(23)
	detail.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_child(detail)
	_left.custom_minimum_size.x = 344
	detail.add_child(_left)
	_selector = UI.arrows("", _next_pad.bind(-1), _next_pad.bind(1), 18)
	_left.add_child(_selector)
	_name = _selector.get_node("Value")
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_left.add_child(_live)
	_live.size_flags_vertical = SIZE_EXPAND_FILL
	_left.add_child(_connection)
	var right := UI.column(10)
	detail.add_child(UI.expand(right))
	var tabs := UI.row(9)
	_bind_tab = _button("Driving buttons", _tab.bind(false))
	_tune_tab = _button("Calibration", _tab.bind(true))
	tabs.add_child(UI.expand(_bind_tab))
	tabs.add_child(UI.expand(_tune_tab))
	right.add_child(tabs)
	right.add_child(_bindings)
	right.add_child(_tuning)
	_make_bindings()
	_make_tuning()
	_notify.custom_minimum_size.y = 54.
	_notify.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notify.max_lines_visible = 2
	_notify.add_theme_stylebox_override("normal", UI.shape(UI.SOFT, 13, 0, 8))
	panel.add_child(_notify)
	resized.connect(_layout)
	Input.joy_connection_changed.connect(_hotplug)
	_devices()
	_tab(false)
	_layout()
	UI.focus(_buttons.gas)


func _button(caption: String, callback: Callable, kind := "Quiet") -> Button:
	var key := UI.button(caption, callback, kind, 46)
	key.add_theme_font_size_override("font_size", 18)
	key.custom_minimum_size.x = 109.
	return key


func _copy(text: String) -> Label:
	var note := UI.label(text, 17, false, UI.SUBTLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note


func _make_bindings() -> void:
	for pair in LINES:
		var line := UI.row(16)
		for action in pair:
			var row := UI.row(6)
			var key := _button("", _listen.bind(action))
			key.name = action
			key.accessibility_name = ACTIONS[action]
			_buttons[action] = key
			row.add_child(UI.expand(UI.label(ACTIONS[action], 18, true)))
			row.add_child(key)
			line.add_child(UI.expand(row))
		if pair.size() == 1:
			var stick := UI.label("Left stick always steers", 16, false, UI.SUBTLE)
			stick.clip_text = true
			line.add_child(UI.expand(stick))
		_bindings.add_child(line)
	var presets := UI.row(9)
	var face := _button("Button pedals", _preset.bind(true))
	face.tooltip_text = "Use A for gas, X for brake and RB for drift."
	presets.add_child(UI.expand(face))
	presets.add_child(UI.expand(_button("Reset buttons", _preset.bind(false))))
	_bindings.add_child(presets)


func _make_tuning() -> void:
	_tuning.add_child(_copy("Adjust the resting space around center. More deadzone ignores small unwanted inputs. The diagram shows raw readings and the output sent to steering and triggers."))
	for pair in [[_stick, "Stick deadzone", 45, _zone], [_trigger, "Trigger deadzone", 35, pad.trigger_zone]]:
		var row := UI.row(9)
		var slider: HSlider = pair[0]
		var caption := UI.label(pair[1], 17, true)
		caption.custom_minimum_size.x = 174
		row.add_child(caption)
		slider.max_value = pair[2]
		slider.step = 1
		slider.value = pair[3]
		slider.custom_minimum_size.y = 46
		slider.accessibility_name = pair[1]
		UI.style_slider(slider)
		var read := UI.centered(UI.label("%d%%" % slider.value, 18, true, UI.PURPLE))
		read.custom_minimum_size.x = 56.
		slider.value_changed.connect(_change.bind(slider, read))
		row.add_child(UI.expand(slider))
		row.add_child(read)
		_tuning.add_child(row)
	var row := UI.row(9)
	_begin = _button("Calibrate", _start, "Primary")
	_test = _button("Test rumble", _rumble)
	row.add_child(UI.expand(_begin))
	row.add_child(UI.expand(_test))
	row.add_child(UI.expand(_button("Reset", _reset_curve)))
	_tuning.add_child(row)
	_info = _copy("Release the stick and triggers. When prompted, move the stick fully left and right and squeeze both triggers. Measured travel stays on this device for this pad model.")
	_tuning.add_child(_info)
	_tuning.add_child(_copy("Menu controls stay fixed. A selects, B goes back and Start pauses. D-pad up is reserved for voice. The right stick and Back button handle crew calls."))


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var extent := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	_box.size = extent.min(Vector2(1028., 647.))
	_box.position = (Vector2(safe.x, safe.y) + (extent - _box.size) * .5).round()


func _tab(tuning: bool) -> void:
	if _scan:
		return
	_active = ""
	_calibrating = tuning
	_bindings.visible = not tuning
	_tuning.visible = tuning
	_bind_tab.theme_type_variation = "Quiet" if tuning else ""
	_tune_tab.theme_type_variation = "" if tuning else "Quiet"
	_refresh("Changes affect all local pads. Press Save when the outputs look right." if tuning else HINT)


func cycle() -> void:
	if not _scan and _active.is_empty():
		_tab(not _calibrating)
		UI.focus(_tune_tab if _calibrating else _bind_tab)


func _devices() -> void:
	var previous := _device()
	_ids.assign(Input.get_connected_joypads())
	_slot = maxi(0, _ids.find(previous))
	_selected()


func _device() -> int:
	return _ids[_slot] if _slot < _ids.size() else -1


func _hotplug(id: int, connected: bool) -> void:
	pad.forget(id, connected)
	if id == _device() and not connected:
		_stop()
		_active = ""
		_scan = null
		_refresh("Pad disconnected. Your last saved settings are safe.")
	_devices.call_deferred()


func _next_pad(by: int) -> void:
	if _ids.size() > 1 and not _scan:
		_slot = posmod(_slot + by, _ids.size())
		_selected()


func _selected() -> void:
	var id := _device()
	_name.text = Input.get_joy_name(id) if id >= 0 else "No pad detected"
	_name.tooltip_text = _name.text
	_model = pad.model(id) if id >= 0 else ""
	var state := "Calibrated" if _model in pad.calibration else "Standard"
	if id < 0:
		_connection.text = "Connect a pad and press a button"
	else:
		_connection.text = "Pad %d / %d   ·   %s" % [_slot + 1, _ids.size(), state]
	_enable()


func _enable() -> void:
	var measuring := is_instance_valid(_scan)
	_save.disabled = measuring or not _active.is_empty()
	_begin.disabled = _device() < 0 or measuring
	_test.disabled = _device() < 0 or measuring or Profile.rumble <= 0
	for side in ["Previous", "Next"]:
		_selector.get_node(side).disabled = _ids.size() < 2 or measuring
	_stick.editable = not measuring
	_trigger.editable = not measuring
	_cancel.text = "Stop" if measuring else "Cancel"


func _change(value: float, slider: HSlider, label: Label) -> void:
	label.text = "%d%%" % value
	if slider == _stick:
		_zone = int(value)
	else:
		pad.trigger_zone = int(value)


func _refresh(message: String) -> void:
	_notify.text = message
	for action in _buttons:
		var button: Button = _buttons[action]
		button.text = "Press…" if _active == action else pad.label(action)
		button.theme_type_variation = "Primary" if _active == action else "Quiet"
		button.tooltip_text = ACTIONS[action] + "   ·   " + pad.label(action)
	_enable()


func _listen(action: String) -> void:
	if _active == action:
		_active = ""
		_refresh(HINT)
		return
	_active = action
	_refresh("Press a button or trigger for %s. %s" % [ACTIONS[action], CANCEL])


func _preset(face: bool) -> void:
	_active = ""
	pad.buttons = Pad.BUTTON_PEDALS.duplicate() if face else Pad.STOCK.duplicate()
	_refresh("A accelerates, X brakes and RB drifts. The left stick still steers." if face else "Standard driving buttons restored. Save to apply.")


func capture(event: InputEvent) -> bool:
	if _active.is_empty() and not _scan:
		return false
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_START]:
		back()
		return true
	if _scan:
		return true
	var code := Pad.event_code(event)
	if event is InputEventJoypadMotion and (code < 0 or event.axis_value < .65):
		return true
	if event is InputEventJoypadButton and not event.pressed:
		return true
	if code not in Pad.LABELS:
		_refresh("Reserved input. Choose a face button, bumper, trigger, paddle, stick click or D-pad direction other than up.")
		return true
	var action := _active
	var other := pad.assign(action, code)
	_active = ""
	var text := "%s uses %s." % [ACTIONS[action], pad.label(action)]
	if other:
		text += " %s moved to %s." % [ACTIONS[other], pad.label(other)]
	_refresh(text + " Save to apply.")
	UI.focus(_buttons[action])
	return true


func _start() -> void:
	if _device() < 0 or _scan:
		return
	_stop()
	_scan = Calibration.new()
	_refresh("Release the stick and both triggers. Keep them still.")


func _rumble() -> void:
	if _device() < 0 or Profile.rumble <= 0:
		return
	_stop()
	_rumbling = _device()
	var amount := Profile.rumble * .01
	Input.start_joy_vibration(_rumbling, amount * .73, amount, .27)
	_notify.text = "Sent a short vibration at %d%%. Some controllers and browsers do not support it." % Profile.rumble


func _stop() -> void:
	if _rumbling >= 0:
		Input.stop_joy_vibration(_rumbling)
		_rumbling = -1


func _reset_curve() -> void:
	_scan = null
	pad.calibration.erase(_model)
	_stick.value = Pad.DEFAULT_STICK
	_trigger.value = Pad.DEFAULT_TRIGGER
	_selected()
	_refresh("Reset both deadzones and this model's travel. Button assignments are unchanged.")


func _process(dt: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var code := -1
	if _active:
		code = pad.buttons[_active]
	elif focus and _buttons.has(focus.name):
		code = pad.buttons[focus.name]
	_live.sample(_device(), pad, _zone, code)
	if not _scan:
		return
	_scan.sample(dt, _live.raw)
	if _scan.finished():
		var result := _scan.failure
		if _scan.curve:
			pad.set_curve(_model, _scan.curve)
			_stick.value = _scan.stick_zone
			_trigger.value = _scan.trigger_zone
			result = "Measured the stick and triggers. Check the output at rest and at full travel before saving."
		_scan = null
		_selected()
		_refresh(result)
		UI.focus(_begin)
	elif _scan.elapsed <= Calibration.REST_SECONDS:
		_notify.text = "Keep hands off the stick and triggers for %.1f s." % (Calibration.REST_SECONDS - _scan.elapsed)
	else:
		_notify.text = "Move fully left and right. Squeeze both triggers fully.   %.1f s left" % (
			Calibration.REST_SECONDS + Calibration.SWEEP_SECONDS - _scan.elapsed)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] and is_node_ready():
		_stop()
		if _scan or _active:
			back()


func _exit_tree() -> void:
	_stop()


func _accept() -> void:
	if _scan or _active:
		return
	Profile.pad.load_settings(pad.buttons, pad.calibration, pad.trigger_zone)
	Profile.deadzone = _zone
	Profile.update()
	close(true)


func back() -> void:
	if _scan or _active:
		_scan = null
		_active = ""
		_refresh("Canceled. No input was changed.")
	else:
		close(false)


func close(saved := false) -> void:
	if not is_queued_for_deletion():
		hide()
		queue_free()
		closed.emit(saved)
