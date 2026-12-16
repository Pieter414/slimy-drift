extends ColorRect
## Three short lessons, available again from Home. Read current bindings
## whenever a page opens so that remapping a control also changes the guide.
signal closed

const UI := preload("res://client/ui/widgets.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const Demo := preload("res://client/ui/tutorial_demo.gd")
const DEVICES := ["Keyboard", "Gamepad", "Touch"]
const TITLES := ["Take the wheel", "Catch the slide", "Read the race"]
var _page := 0
var _device := 0
var _next: Button
var _back: Button
var _body: VBoxContainer
var _demo := Demo.new()
var _title: Label
var _device_picker: HBoxContainer
var _progress: Label
var _done := false
var _dots: Array[Panel] = []


func _ready() -> void:
	name = "HowToPlay"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(0.080, 0.045, 0.19, .79)
	_device = 2 if Profile.has_touch_controls() else (1 if not Input.get_connected_joypads().is_empty() else 0)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	center.add_child(card)
	var layout := UI.column(14)
	card.add_child(layout)
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 14, 0, 10))
	layout.add_child(banner)
	var header := UI.row(13)
	_progress = UI.label("", 18, true, UI.MINT)
	header.add_child(UI.expand(_progress))
	_device_picker = UI.arrows("", _change_device.bind(-1), _change_device.bind(1), 18)
	_device_picker.custom_minimum_size.x = 258
	header.add_child(_device_picker)
	_device_picker.get_node("Value").add_theme_color_override("font_color", UI.PAPER)
	var guide := UI.symbol(UI.button("Field guide", func(): Guide.open(self), "Quiet", 46), "guide")
	header.add_child(guide)
	header.add_child(UI.button("Skip", close, "Quiet", 46))
	banner.add_child(header)
	var row := UI.row(31)
	layout.add_child(row)
	_demo.custom_minimum_size = Vector2(330, 356)
	row.add_child(_demo)
	var text := UI.column(14)
	text.custom_minimum_size = Vector2(450, 356)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	_title = UI.label("", 36, true)
	text.add_child(_title)
	_body = UI.column(12)
	text.add_child(_body)
	var steps := UI.row(8)
	layout.add_child(steps)
	for i in TITLES.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(54, 7)
		steps.add_child(dot)
		_dots.append(dot)
	var footer := UI.row(16)
	_back = UI.button("Back", back, "Quiet", 57)
	_back.custom_minimum_size.x = 180
	footer.add_child(_back)
	_next = UI.button("Next", gamepad_cycle.bind(1), "Primary", 57)
	_next.name = "NextLesson"
	footer.add_child(UI.expand(_next))
	layout.add_child(footer)
	# Left and right cycle the input selector. Up must reach the actions beside it.
	_next.focus_neighbor_top = _next.get_path_to(guide)
	_show_lesson()


func _change_device(direction: int) -> void:
	_device = posmod(_device + direction, DEVICES.size())
	_show_lesson(false)


func _binding(action: String, touch: String) -> String:
	if _device == 2:
		return touch
	if _device == 1:
		return "Left stick" if action == "left" else Profile.pad.label(action)
	return OS.get_keycode_string(Profile.keys[action])


func _show_lesson(focus_next := true) -> void:
	UI.clear(_body)
	_title.text = TITLES[_page]
	_progress.text = "HOW TO PLAY     /     %02d  of  03" % (_page + 1)
	_device_picker.get_node("Value").text = DEVICES[_device]
	_device_picker.visible = _page != 2
	_demo.lesson = _page
	_back.disabled = _page == 0
	_next.text = "Let’s race!" if _page == 2 else "Next"
	_next.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.symbol(_next, "flag" if _page == 2 else "arrow")
	for i in _dots.size():
		_dots[i].add_theme_stylebox_override("panel", UI.shape(UI.PURPLE if i <= _page else Color("dcd1f2"), 4))
	var steer := _binding("left", ["Arrows", "Joystick", "Wheel", "Slider", "Tilt"][Profile.mobile_control])
	if _device == 0:
		steer += " / " + _binding("right", "")
	match _page:
		0:
			_step(_binding("gas", "Gas"), "Hold to accelerate. Brake before a bend, while you’re still pointing straight.")
			_step(_binding("brake", "Brake"), "Slow down, then keep holding to reverse.")
			_step(steer, "Turn gently. The tires will keep sliding when you let go.")
			_hint(["Arrow keys work too. Change bindings in Settings.",
				"Steer with the stick or %s and %s. The D-pad navigates menus." % [Profile.pad.label("left"), Profile.pad.label("right")],
				"Try five steering styles in Settings under Mobile."][_device])
		1:
			_step(_binding("drift", "Drift"), "Tap as you turn. Holding slows you even on Gas. Release and steer into the slide.")
			_step("Jump", "Line up straight. When the speed cue turns green, keep the gas down to clear the gap.")
			_step(_binding("reset", "Recover"), "Return to your last ring. The clock keeps running during a wipeout.")
			_hint("Cars can bump each other off the road. Leave room at the ramp!")
		2:
			_step("Rings", "Drive through the lit rings in order. First across the final line wins.")
			_step("Position", "Find your place and lap at the top left. Your row in the running order is gold.")
			_step("Map", "Your gold arrow points the way. Watch the mirror for cars about to pass.")
			_hint("In Pairs and Trios, check your assigned controls. Everyone can honk.")
	if focus_next:
		_next.grab_focus()


func _step(key: String, body: String) -> void:
	var line := UI.row(14)
	var badge := PanelContainer.new()
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	badge.custom_minimum_size = Vector2(106, 44)
	badge.add_theme_stylebox_override("panel", UI.shape(Color("e8ddff"), 12, 1, 6))
	var chip := UI.centered(UI.label(key, 18 if key.length() <= 9 else 14, true, UI.PURPLE))
	chip.clip_text = true
	chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	badge.add_child(chip)
	line.add_child(badge)
	var message := UI.label(body, 18)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(UI.expand(message))
	_body.add_child(line)


func _hint(text: String) -> void:
	var hint := UI.label(text, 17, false, UI.SUBTLE)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(hint)


func gamepad_cycle(direction: int) -> void:
	if _page + direction >= TITLES.size():
		close()
	else:
		_page = maxi(0, _page + direction)
		_show_lesson()


func back() -> void:
	if _page:
		gamepad_cycle(-1)
	else:
		close()


func close() -> void:
	if _done:
		return
	_done = true
	Profile.tutorial_seen = true
	Profile.save()
	hide()
	closed.emit()
	queue_free()
