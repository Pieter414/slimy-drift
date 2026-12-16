extends Control
## Full driving controls for an isolated take. No replay shortcuts can
## handle the driving keys and no controller settings are written back.
signal leave
signal rewound
const Run := preload("res://client/replay/practice_run.gd")
const InputLayer := preload("res://client/driving/controller.gd")
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var run: Run
var controls := InputLayer.new()
var _bar := PanelContainer.new()
var _stats := UI.label("", 19, true, UI.PAPER)
var _message := UI.centered(UI.label("", 24, true, UI.HONEY))
var _retry: Button
var _lens: Camera3D
var _car: Dictionary
var _clock := 0.
var _delay := 0.
var _cue := 0
var _gate := -1


func bind(lens: Camera3D, driver: Dictionary) -> void:
	_lens = lens
	_car = driver
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(controls)
	controls.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	controls.recover.connect(run.recover)
	controls.honk.connect(_horn)
	controls.switch_camera.connect(_cycle)
	Input.joy_connection_changed.connect(_devices)
	_devices()
	var row := UI.row(12)
	_bar.add_theme_stylebox_override("panel", UI.shape(UI.INK, 16, 0, 8))
	add_child(_bar)
	_bar.add_child(row)
	row.add_child(UI.label("WHAT IF?", 22, true, UI.MINT))
	_stats.custom_minimum_size.x = 292
	row.add_child(_stats)
	_retry = UI.button("Retry", _restart, "Quiet", 44)
	var back := UI.button("Studio", leave.emit, "Primary", 44)
	for key: Button in [_retry, back]:
		key.focus_mode = FOCUS_NONE
		key.add_theme_font_size_override("font_size", 17)
		row.add_child(key)
	add_child(_message)
	_message.mouse_filter = MOUSE_FILTER_IGNORE
	_message.add_theme_stylebox_override("normal", UI.shape(UI.INK, 15, 0, 9))
	resized.connect(_layout)
	_bar.resized.connect(_layout)
	_restart(false)


func _devices(_device := -1, _on := false) -> void:
	var pads := Input.get_connected_joypads()
	controls.use_gamepad(-1 if pads.is_empty() else pads[0])


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var center := (size.x + safe.x - safe.z) * .5
	_bar.position = Vector2(roundf(center - _bar.size.x * .5), safe.y + 12.)
	_message.position = Vector2(roundf(center - _message.size.x * .5), _bar.position.y + _bar.size.y + 9.)


func _restart(reset := true) -> void:
	if reset:
		run.restart()
	_clock = 0.
	_delay = 1.6
	_cue = 0
	_gate = -1
	controls.enable(true)
	_refresh()
	rewound.emit()


func _cycle() -> void:
	_lens.mode_override = (_lens.mode_override + 1) % 4
	_lens.reset_follow()


func _horn() -> void:
	if _delay > 0. or _cue > 0:
		return
	_cue = 50
	Sound.driver_horn(_car)
	run.horn()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		leave.emit()
	elif (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER) or (
		event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_DPAD_UP
	):
		get_viewport().set_input_as_handled()
		_restart()


func _refresh() -> void:
	var s := run.cars[run.index]
	var speed := roundi(3.6 * Vector2(s.vx, s.vz).length())
	_stats.text = "Practice   ·   %d km/h   ·   %s" % [speed, Data.format_time(run.frame.time_ms)]
	var notice := ""
	if s.finish_ms:
		notice = "Practice finished. Retry or return to Studio."
		controls.enable(false)
	elif _delay > 0.:
		notice = "Your turn in %d   ·   Practice only" % ceili(_delay)
	elif run.frame.time_ms < run.stamp:
		notice = "Original moment in %.1f s" % ((run.stamp - run.frame.time_ms) * .001)
	elif run.frame.time_ms < run.stamp + 1600:
		notice = "Past the original moment!"
	if notice != _message.text:
		_message.text = notice
		_message.visible = not notice.is_empty()
		_message.reset_size()
		_layout()


func tick(dt: float, circuit: Node3D) -> void:
	controls.poll()
	if _delay > 0.:
		_delay -= dt
	else:
		_clock += clampf(dt, 0., .25)
		while _clock + .000001 >= Run.STEP:
			_clock -= Run.STEP
			_cue = maxi(0, _cue - 1)
			run.step(controls.axes, controls.drifting, controls.tune())
	var s := run.cars[run.index]
	if _gate != s.gate and not Run.Events.platform(run.event):
		_gate = s.gate
		circuit.set_next_gate(_gate if not s.finish_ms else -1, s.opposite)
	_refresh()
