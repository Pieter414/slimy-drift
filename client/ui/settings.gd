extends ColorRect
signal closed

const UI := preload("res://client/ui/widgets.gd")
const TABS := ["Display", "Driving", "Controls", "Audio"]
var _rebinding := ""
var _active_button: Button
var _page := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in TABS.size():
		var tab := UI.button(TABS[i], _select.bind(i), "Quiet", 49)
		tab.add_theme_font_size_override("font_size", 18)
		%Tabs.add_child(UI.expand(tab))
	%Done.pressed.connect(close)
	%Done.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(_layout)
	_layout()
	_select(0)
	%Done.grab_focus()


func _layout() -> void:
	%Card.custom_minimum_size = Vector2(minf(size.x - 38, 660), minf(size.y - 60, 730))


func gamepad_cycle(direction: int) -> void:
	_select(posmod(_page + direction, TABS.size()))
	%Tabs.get_child(_page).grab_focus()


func _select(index: int) -> void:
	_rebinding = ""
	_page = index
	UI.clear(%Controls)
	%Scroll.scroll_vertical = 0
	for i in TABS.size():
		%Tabs.get_child(i).theme_type_variation = "" if i == index else "Quiet"
	match index:
		0:
			_choice("Graphics", "quality", ["Low", "Balanced", "High"])
			_choice("3D resolution", "resolution", ["65%", "80%", "100%"])
			_choice("FPS limit", "frame_limit", ["30", "60", "90", "120", "Off"])
			if OS.has_feature("pc"):
				_toggle("VSync", "vsync")
				_toggle("Fullscreen", "fullscreen")
			_toggle("Show FPS", "show_fps")
			_toggle("Tire effects", "effects")
			_info("Lower the 3D resolution for smoother racing. Menus stay sharp.")
		1:
			_choice("Camera", "camera", ["Chase", "Close", "Wide"])
			_choice("Touch buttons", "touch", ["Auto", "On", "Off"])
			_slider("Steering", "sensitivity", 50, 150)
			_toggle("Auto accelerate", "auto_gas")
			_toggle("Camera shake", "shake")
			_toggle("Best-time ghost", "show_ghost")
			_info("Open Controls for gamepad buttons, stick deadzone and keyboard bindings.")
		2:
			%Controls.add_child(UI.label("Gamepad", 22, true))
			_slider("Stick deadzone", "deadzone", 0, 45)
			_gamepad_help()
			%Controls.add_child(UI.label("Keyboard", 22, true))
			for action in Profile.ACTIONS:
				var b := UI.button(OS.get_keycode_string(Profile.keys[action]), _listen.bind(action), "Quiet", 46)
				b.name = action
				%Controls.add_child(UI.labeled(Profile.ACTIONS[action], b, 170))
			%Controls.add_child(UI.button("Reset bindings", _reset_keys, "", 52))
			_info("Choose a key to rebind it. Esc cancels. Arrow keys always drive.")
		3:
			_slider("Master", "master")
			_slider("Music", "music")
			_slider("Engine", "engine")
			_slider("Effects", "sfx")
			_info("Original music   ·   Tidal Rush, Soda Overdrive and Violet Mile")


func _gamepad_help() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 16, 0, 14))
	var rows := UI.column(4)
	card.add_child(rows)
	for pair in [
		["Left stick / D-pad", "Steer or navigate"], ["RT / LT", "Gas / brake or reverse"],
		["A", "Handbrake or select"], ["X / Y", "Camera / recover"],
		["LB / RB", "Horn / look back"], ["Start / B", "Pause / back"],
	]:
		var line := UI.row()
		line.add_child(UI.expand(UI.label(pair[0], 17, true, UI.PURPLE)))
		line.add_child(UI.label(pair[1], 17))
		rows.add_child(line)
	%Controls.add_child(card)
	_info("Use LB and RB to switch tabs or cars. In text entry, press X to delete, Y for case and Start to confirm.")


func _info(message: String) -> void:
	var note := UI.label(message, 17, false, UI.SUBTLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Controls.add_child(note)


func _apply(property: String, value: Variant) -> void:
	Profile.set(property, value)
	if property in ["quality", "resolution", "frame_limit", "vsync", "fullscreen"]:
		Profile.apply_graphics()
	Profile.update()


func _toggle(caption: String, property: String) -> void:
	var button := UI.button("", _toggle_value.bind(property), "Quiet", 46)
	button.name = property
	_toggle_look(button, Profile.get(property))
	%Controls.add_child(UI.labeled(caption, button, 174))


func _toggle_look(button: Button, active: bool) -> void:
	button.text = "On" if active else "Off"
	button.theme_type_variation = "" if active else "Quiet"
	button.add_theme_font_size_override("font_size", 20)


func _toggle_value(property: String) -> void:
	_apply(property, not Profile.get(property))
	_toggle_look(%Controls.find_child(property, true, false), Profile.get(property))


func _choice(caption: String, property: String, choices: Array) -> void:
	var previous := _shift.bind(property, choices, -1)
	var next := _shift.bind(property, choices, 1)
	var choice := UI.arrows(choices[Profile.get(property)], previous, next, 19)
	choice.name = property
	%Controls.add_child(UI.labeled(caption, choice, 174))


func _shift(property: String, choices: Array, direction: int) -> void:
	var value := posmod(int(Profile.get(property)) + direction, choices.size())
	_apply(property, value)
	%Controls.find_child(property, true, false).get_node("Value").text = choices[value]


func _slider(caption: String, property: String, low := 0, high := 100) -> void:
	var line := UI.row()
	var value := UI.label("%d%%" % Profile.get(property), 18, true)
	value.custom_minimum_size.x = 59
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.name = property
	slider.custom_minimum_size = Vector2(90, 52)
	slider.min_value = low
	slider.max_value = high
	slider.step = 1
	slider.value = Profile.get(property)
	slider.add_theme_stylebox_override("slider", UI.shape(UI.SOFT, 8, 1, 6))
	var filled := UI.shape(UI.PURPLE, 8, 1, 6)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	var knob := preload("res://client/ui/art/knob.svg")
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	# HSlider shares its highlighted grabber between hover and focus.
	var ring := Panel.new()
	ring.mouse_filter = MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", UI.STYLE.get_stylebox("focus", "Button"))
	slider.add_child(ring)
	ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ring.hide()
	slider.focus_entered.connect(ring.show)
	slider.focus_exited.connect(ring.hide)
	slider.value_changed.connect(func(n: float):
		value.text = "%d%%" % n
		_apply(property, int(n))
	)
	line.add_child(UI.expand(slider))
	line.add_child(value)
	%Controls.add_child(UI.labeled(caption, line, 145))


func _listen(action: String) -> void:
	_cancel_listen()
	_rebinding = action
	_active_button = %Controls.find_child(action, true, false)
	_active_button.text = "Press a key…"


func _cancel_listen() -> void:
	if _rebinding != "" and is_instance_valid(_active_button):
		_active_button.text = OS.get_keycode_string(Profile.keys[_rebinding])
	_rebinding = ""


func _reset_keys() -> void:
	Profile.keys = Profile.DEFAULT_KEYS.duplicate()
	Profile.update()
	_select(_page)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not _rebinding.is_empty() and event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		if event.keycode == KEY_ESCAPE:
			_cancel_listen()
		elif event.keycode not in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_NONE]:
			Profile.bind(_rebinding, event.keycode)
			_select(_page)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func back() -> void:
	if _rebinding.is_empty():
		close()
	else:
		_cancel_listen()


func close() -> void:
	_cancel_listen()
	Profile.save()
	hide()
	closed.emit()
	queue_free()
