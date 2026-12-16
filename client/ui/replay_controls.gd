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
const PLAY_ICON := preload("res://client/ui/art/symbols/play.svg")
const PAUSE_ICON := preload("res://client/ui/art/pause.svg")
var _panel := PanelContainer.new()
var _course: Label
var _caption_row := UI.row(12)
var _actions: HBoxContainer
var _key_layer: Control
var _keys_ms := PackedInt32Array()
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
	var shell := UI.shape(Color(UI.NIGHT, .96), 22, 0, 13)
	shell.shadow_size = 12
	shell.shadow_color = Color(UI.NIGHT, .28)
	_panel.add_theme_stylebox_override("panel", shell)
	var box := UI.column(3)
	_panel.add_child(box)
	box.add_child(_caption_row)
	_badge = UI.label("CRASH CAM" if highlight else "REPLAY", 16, true, UI.INK)
	_badge.add_theme_stylebox_override("normal", UI.shape(UI.HONEY if highlight else UI.MINT, 10, 0, 8))
	_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	_caption_row.add_child(_badge)
	_course = _caption_label(track, 20, UI.PAPER)
	_who = _caption_label("", 19, UI.MINT)
	if highlight:
		_play = _button("Skip", close_requested.emit, "Primary")
		_caption_row.add_child(_play)
	else:
		_clock = UI.label("", 18, true, UI.SOFT)
		_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_clock.custom_minimum_size.x = 210
		_caption_row.add_child(_clock)
		_studio_button = _button("Studio", studio_requested.emit, "")
		_studio_button.name = "Studio"
		UI.symbol(_studio_button, "studio", UI.PAPER)
		_studio_button.tooltip_text = "Edit the camera, save clips and inspect hits"
		_caption_row.add_child(_studio_button)
		_timeline(box, start_ms, end_ms)
		_transport(box, count)
	resized.connect(_layout.bind(bottom))
	_layout(bottom)
	UI.focus(_play)


func _caption_label(title: String, pixels: int, color: Color) -> Label:
	var caption := UI.label(title, pixels, true, color)
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption_row.add_child(UI.expand(caption))
	return caption


func _timeline(box: VBoxContainer, start: int, end: int) -> void:
	_seek = HSlider.new()
	_seek.custom_minimum_size.y = 38
	_seek.min_value = start
	_seek.max_value = end
	_seek.step = 1
	_seek.value_changed.connect(seek_requested.emit)
	_seek.accessibility_name = "Replay position"
	UI.style_slider(_seek)
	_seek.add_theme_stylebox_override("slider", UI.shape(Color("554971"), 6, 0, 5))
	for state in ["grabber_area", "grabber_area_highlight"]:
		_seek.add_theme_stylebox_override(state, UI.shape(UI.MINT, 6, 0, 5))
	box.add_child(_seek)
	_key_layer = Control.new()
	_key_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_key_layer.draw.connect(_draw_keys)
	_key_layer.resized.connect(_key_layer.queue_redraw)
	_seek.add_child(_key_layer)
	_key_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## Only rebuild key markers when the rail changes. Scrubbing updates the
## slider thumb independently, without adding steps to the recording.
func mark_camera_keys(keys: Array) -> void:
	if not _seek:
		return
	var stamps := PackedInt32Array()
	for key in keys:
		stamps.append(key.ms)
	if stamps == _keys_ms:
		return
	_keys_ms = stamps
	_key_layer.queue_redraw()


func _draw_keys() -> void:
	var radius := .5 * _seek.get_theme_icon("grabber").get_width()
	var span := maxf(1., _seek.max_value - _seek.min_value)
	for ms in _keys_ms:
		var unit := (ms - _seek.min_value) / span
		var x := roundf(lerpf(radius, _seek.size.x - radius, unit))
		var tip := Vector2(x, _seek.size.y * .5 + 6.)
		_key_layer.draw_colored_polygon(PackedVector2Array([
			tip, tip + Vector2(-6, 9), tip + Vector2(6, 9)
		]), UI.HONEY)


func _transport(box: VBoxContainer, count: int) -> void:
	_actions = UI.row(8)
	box.add_child(_actions)
	_play = _button("Pause", pause_requested.emit, "Primary")
	_play.icon = PAUSE_ICON
	UI.tint(_play, UI.INK)
	_play.tooltip_text = "Play or pause  ·  Space"
	_actions.add_child(UI.expand(_play))
	for direction in [-1, 1]:
		var jump := _button("−5 s" if direction < 0 else "+5 s", _jump.bind(5000 * direction))
		jump.tooltip_text = "Back five seconds  ·  J" if direction < 0 else "Forward five seconds  ·  L"
		jump.accessibility_name = jump.tooltip_text
		_actions.add_child(UI.expand(jump))
	_speed = _button("1×", speed_requested.emit)
	_speed.tooltip_text = "Change playback speed"
	_actions.add_child(UI.expand(_speed))
	_camera = _button("Chase", camera_requested.emit)
	UI.symbol(_camera, "camera", UI.PAPER)
	_camera.tooltip_text = "Switch between chase, orbit and drone"
	_actions.add_child(UI.expand(_camera))
	if count > 1:
		for direction in [-1, 1]:
			var car := _button("‹ Car" if direction < 0 else "Car ›", driver_requested.emit.bind(direction))
			car.tooltip_text = "Previous driver" if direction < 0 else "Next driver"
			car.accessibility_name = car.tooltip_text
			_actions.add_child(UI.expand(car))
	_actions.add_child(UI.expand(_button("Back", close_requested.emit)))


func _button(title: String, callback: Callable, kind := "Quiet") -> Button:
	var b := UI.button(title, callback, kind, 48)
	b.add_theme_font_size_override("font_size", 18)
	if kind == "Quiet":
		for state in ["normal", "hover", "pressed", "focus"]:
			var suffix: String = "" if state == "normal" else "_" + state
			b.add_theme_color_override("font%s_color" % suffix, UI.PAPER)
		b.add_theme_stylebox_override("normal", UI.shape(Color("443962"), 13, 0, 8))
		b.add_theme_stylebox_override("hover", UI.shape(Color("635186"), 13, 0, 8))
		b.add_theme_stylebox_override("pressed", UI.shape(UI.PURPLE, 13, 0, 8))
	return b


func _layout(bottom: CenterContainer) -> void:
	var safe := Profile.safe_insets(self)
	bottom.offset_left = safe.x
	bottom.offset_right = -safe.z
	bottom.offset_bottom = -safe.w - 5
	var width := minf(780. if _highlight else 1080., size.x - safe.x - safe.z - 14.)
	_panel.custom_minimum_size.x = width
	_caption_row.add_theme_constant_override("separation", 8 if width < 940 else 14)
	_course.size_flags_stretch_ratio = 1.45
	if not _highlight:
		var compact := width < 940
		_actions.add_theme_constant_override("separation", 6 if compact else 9)
		for button in _actions.get_children():
			button.add_theme_font_size_override("font_size", 16 if compact else 18)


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
	_who.accessibility_name = "Watching " + title
	if not _highlight:
		_camera.text = camera
		_speed.text = "%s×" % str(rate)
		_play.text = "Play" if paused else "Pause"
		_play.icon = PLAY_ICON if paused else PAUSE_ICON


func progress(ms: int) -> void:
	if _highlight or ms == _last_time:
		return
	_last_time = ms
	_seek.set_value_no_signal(ms)
	_clock.text = Data.format_time(ms) + "  /  " + Data.format_time(int(_seek.max_value))
