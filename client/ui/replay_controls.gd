extends Control
## This overlay can be used from a finished race or from the library.
signal close_requested
signal seek_requested(ms: float)
signal pause_requested
signal driver_requested(step: int)
signal camera_requested
signal speed_requested
signal studio_requested
signal frame_requested(direction: int)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _panel := PanelContainer.new()
var _play: Button
var _camera: Button
var _speed: Button
var _studio_button: Button
var _clock: Label
var _who: Label
var _seek: HSlider
var _badge: Label
var _highlight := false
var _last_time := -1
var editing_file := false


func setup(track: String, count: int, start_ms: int, end_ms: int, highlight: bool) -> void:
	theme = UI.STYLE
	name = "ReplayControls"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_highlight = highlight
	var bottom := CenterContainer.new()
	add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_child(_panel)
	_panel.z_index = 1
	var box := UI.column(4)
	_panel.add_child(box)
	var heading := UI.row(16)
	box.add_child(heading)
	_badge = UI.label("CRASH CAM" if highlight else "REPLAY", 18, true, UI.INK)
	_badge.add_theme_stylebox_override("normal", UI.shape(UI.HONEY if highlight else UI.MINT, 10, 0, 7))
	heading.add_child(_badge)
	var course := UI.label(track, 20, true, UI.SUBTLE)
	heading.add_child(course)
	_who = UI.label("", 21, true)
	_who.clip_text = true
	_who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(UI.expand(_who))
	if highlight:
		_play = _button("Skip", close_requested.emit, "Primary")
		heading.add_child(_play)
	else:
		_clock = UI.label("", 18, true, UI.PURPLE)
		_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_clock.custom_minimum_size.x = 218
		heading.add_child(_clock)
		_studio_button = _button("Studio", studio_requested.emit, "Primary")
		_studio_button.name = "Studio"
		heading.add_child(_studio_button)
		_seek = HSlider.new()
		_seek.custom_minimum_size.y = 34
		_seek.min_value = start_ms
		_seek.max_value = end_ms
		_seek.step = 1
		_seek.value_changed.connect(seek_requested.emit)
		_seek.accessibility_name = "Replay position"
		box.add_child(_seek)
		var actions := UI.row(9)
		box.add_child(actions)
		_play = _button("Pause", pause_requested.emit, "Primary")
		actions.add_child(UI.expand(_play))
		actions.add_child(UI.expand(_button("−5 s", _jump.bind(-5000))))
		actions.add_child(UI.expand(_button("+5 s", _jump.bind(5000))))
		_speed = _button("1×", speed_requested.emit)
		actions.add_child(UI.expand(_speed))
		_camera = _button("Chase", camera_requested.emit)
		_camera.custom_minimum_size.x = 120
		actions.add_child(UI.expand(_camera))
		if count > 1:
			actions.add_child(UI.expand(_button("‹ Car", driver_requested.emit.bind(-1))))
			actions.add_child(UI.expand(_button("Car ›", driver_requested.emit.bind(1))))
		actions.add_child(UI.expand(_button("Back", close_requested.emit)))
	resized.connect(_layout.bind(bottom))
	_layout(bottom)
	UI.focus(_play)


func _button(title: String, callback: Callable, kind := "Quiet") -> Button:
	var b := UI.button(title, callback, kind, 48)
	b.add_theme_font_size_override("font_size", 18)
	return b


func _layout(bottom: CenterContainer) -> void:
	var safe := Profile.safe_insets(self)
	bottom.offset_left = safe.x
	bottom.offset_right = -safe.z
	bottom.offset_bottom = -safe.w - 5
	_panel.custom_minimum_size.x = minf(736 if _highlight else 1020, size.x - safe.x - safe.z - 14)


func _jump(ms: int) -> void:
	seek_requested.emit(_seek.value + ms)


func gamepad_cycle(direction: int) -> void:
	if not _highlight and not editing_file:
		driver_requested.emit(direction)


func _unhandled_key_input(event: InputEvent) -> void:
	if editing_file or not visible or not event.is_pressed() or event.is_echo():
		return
	if event.keycode == KEY_SPACE:
		if _highlight:
			close_requested.emit()
		else:
			pause_requested.emit()
		get_viewport().set_input_as_handled()
	elif not _highlight and event.keycode in [KEY_J, KEY_L]:
		_jump(-5000 if event.keycode == KEY_J else 5000)
		get_viewport().set_input_as_handled()
	elif not _highlight and event.keycode in [KEY_COMMA, KEY_PERIOD]:
		frame_requested.emit(-1 if event.keycode == KEY_COMMA else 1)
		get_viewport().set_input_as_handled()


func status(title: String, camera: String, rate: float, paused: bool) -> void:
	_who.text = title
	if not _highlight:
		_camera.text = camera
		_speed.text = "%s×" % str(rate)
		_play.text = "Play" if paused else "Pause"


func progress(ms: int) -> void:
	if _highlight or ms == _last_time:
		return
	_last_time = ms
	_seek.set_value_no_signal(ms)
	_clock.text = Data.format_time(ms) + "  /  " + Data.format_time(int(_seek.max_value))
