extends ColorRect
signal closed
signal restored
var allow_restore := true
const SavePanel := preload("res://client/ui/save_panel.gd")

const Guide := preload("res://client/ui/field_guide.gd")
const UI := preload("res://client/ui/widgets.gd")
const MobilePreview := preload("res://client/ui/touch_preview.gd")
const TouchEditor := preload("res://client/ui/touch_editor.gd")
const PadSetup := preload("res://client/ui/pad_setup.gd")
var _editor: TouchEditor
var _setup: PadSetup
const TouchLayout := preload("res://client/driving/touch_layout.gd")
const ReleaseCheck := preload("res://client/game/release_check.gd")
const TABS := ["Display", "Driving", "Controls", "Mobile", "Audio", "Saves"]
const MOBILE_TYPES := ["Buttons", "360° joystick", "Steering wheel", "Slide", "Gyro"]
const MOBILE_HELP := [
	"Hold either arrow to steer. Use the pedals for gas and brake.",
	"Drag left or right to turn, up for gas and down to brake or reverse. The pedals also work.",
	"Turn the rim or drag across the hub to steer. Lift your thumb to straighten up.",
	"Slide either way to steer. The farther you drag, the tighter the turn.",
	"Lower the left or right edge to turn. Center gyro sets straight ahead. Drag the slider to override.",
]
var _rebinding := ""
var _active_button: Button
var _page := 0
var _feed: ReleaseCheck
var _version: Label
var _check: Button
var _latest := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_feed = get_tree().get_first_node_in_group("release_check") as ReleaseCheck
	for i in TABS.size():
		var tab := UI.button(TABS[i], _select.bind(i), "Quiet", 49)
		tab.add_theme_font_size_override("font_size", 18)
		%Tabs.add_child(UI.expand(tab))
	var help := UI.button("Field guide", _explain, "Quiet", 46)
	%Done.get_parent().add_child(help)
	%Done.get_parent().move_child(help, %Done.get_index())
	%Done.get_parent().add_theme_constant_override("separation", 9)
	%Done.pressed.connect(close)
	%Done.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(_layout)
	Input.joy_connection_changed.connect(_on_pad_changed)
	_layout()
	_select(0)
	%Done.grab_focus()


func _layout() -> void:
	%Card.custom_minimum_size = Vector2(minf(size.x - 38, 660), minf(size.y - 60, 730))
	if _page == 3:
		_mobile_help()


func _on_pad_changed(_id: int, _connected: bool) -> void:
	if _page == 3:
		_mobile_help.call_deferred()


func gamepad_cycle(direction: int) -> void:
	if is_instance_valid(_setup):
		_setup.cycle()
		return
	if is_instance_valid(_editor):
		return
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
			_toggle("Auto resolution", "auto_resolution")
			_choice("FPS limit", "frame_limit", ["30", "60", "90", "120", "Off"])
			if OS.has_feature("pc"):
				_toggle("VSync", "vsync")
				_toggle("Fullscreen", "fullscreen")
			_toggle("Show FPS", "show_fps")
			_toggle("Network details", "diagnostics")
			_choice("Color assist", "palette", ["Standard", "Protan", "Deutan", "Tritan", "Contrast"])
			_choice("Shadows", "shadows", ["Auto", "Off", "Low", "High"])
			_choice("Reflections", "reflections", ["Auto", "Off", "Low", "High"])
			_choice("Particles", "particles", ["Auto", "Off", "Low", "High"])
			_toggle("Tire effects", "effects")
			_info("Auto resolution adjusts the 3D view between 50% and your selected limit. It aims for 60 FPS, or 30 when capped at 30. Menus and HUD stay sharp.")
			if _feed and _feed.available():
				_update_controls()
		1:
			_choice("Camera", "camera", ["Chase", "Close", "Wide", "Cockpit"])
			_toggle("Rear-view mirror", "mirror")
			_choice("Mirror detail", "mirror_quality", ["Auto", "Low", "Balanced", "High"])
			_slider("Steering", "sensitivity", 50, 150)
			_choice("Countersteer", "countersteer", ["Standard", "Off", "Strong"])
			_choice("Suspension", "suspension", ["Standard", "Soft", "Stiff"])
			_choice("Transmission", "transmission", ["Automatic", "Manual"])
			_info("Manual has five gears. Use %s / %s, press %s / %s, or swipe up or down on gas. Return your thumb to its starting point between shifts. Brake to reverse in any gear." % [OS.get_keycode_string(Profile.keys.shift_up), OS.get_keycode_string(Profile.keys.shift_down), Profile.pad.label("shift_up"), Profile.pad.label("shift_down")])
			_info("Soft springs shift more weight into a bend. Stiff springs bounce higher with Bouncy Suspension. The teammate on gas chooses these settings for a shared car.")
			_toggle("Camera shake", "shake")
			_toggle("Best-time ghost", "show_ghost")
			_toggle("Adaptive rivals", "adaptive")
			_info("Next solo race with rivals, gaps affect everyone’s grip, steering and top speed. Time trials stay fixed. Online, the host decides.")
		2:
			%Controls.add_child(UI.label("Gamepad", 22, true))
			_slider("Stick deadzone", "deadzone", 0, 45)
			_slider("Gamepad vibration", "rumble")
			var setup := UI.button("Controller setup", _controller_setup, "Primary", 50)
			setup.name = "ControllerSetup"
			var pad_row := UI.row()
			pad_row.add_child(UI.expand(setup))
			_describe(pad_row, "Controller setup", "pad")
			_info("Remap driving buttons, adjust trigger deadzones and test your controller.")
			_gamepad_help()
			%Controls.add_child(UI.label("Keyboard", 22, true))
			for action in Profile.ACTIONS:
				var b := UI.button(OS.get_keycode_string(Profile.keys[action]), _listen.bind(action), "Quiet", 46)
				b.name = action
				%Controls.add_child(UI.labeled(Profile.ACTIONS[action], b, 170))
			var key_row := UI.row()
			key_row.add_child(UI.expand(UI.button("Reset bindings", _reset_keys, "", 52)))
			_describe(key_row, "Keyboard bindings", "keys")
			_info("Choose a key to rebind it. Esc cancels. Arrow keys always drive.")
			_info("If a reset or another action changes your talk key, turn Hold to talk back on in Audio.")
		3:
			_choice("Touch controls", "touch", ["Auto", "On", "Off"])
			_choice("Layout", "mobile_control", MOBILE_TYPES)
			_slider("Edge spacing", "touch_inset")
			if Profile.handheld:
				_slider("Impact vibration", "handheld_rumble")
			var edit_row := UI.row()
			edit_row.add_child(UI.expand(UI.button("Edit & try controls", _edit_touch, "Quiet", 48)))
			_describe(edit_row, "Edit and try touch controls", "positions")
			var preview := MobilePreview.new()
			var row := _slider("Full turn", "gyro_lock", 12, 50, "°")
			row.name = "GyroOptions"
			var center := UI.button("", preview._pad.center_gyro, "Quiet", 46)
			center.name = "Center"
			center.custom_minimum_size.x = 162
			center.add_theme_font_size_override("font_size", 18)
			row.add_child(center)
			# Keep ? aligned with the other help buttons even when motion is unavailable.
			row.move_child(center, row.get_child_count() - 2)
			%Controls.add_child(preview)
			preview._pad.gyro.state_changed.connect(_mobile_help)
			_mobile_help()
		4:
			_slider("Master", "master")
			_slider("Music", "music")
			_slider("Engine", "engine")
			_slider("Effects", "sfx")
			_voice_settings()
			_info("Rival engines and horns follow their cars. Try headphones to hear a pass on either side.")
		5:
			if allow_restore and GameSession.state == "idle":
				var saves := SavePanel.new()
				saves.restored.connect(restored.emit)
				%Controls.add_child(saves)
			else:
				_info("Return to the main menu to transfer your profile.")


func capture_controller(event: InputEvent) -> bool:
	return is_instance_valid(_setup) and _setup.capture(event)


func _controller_setup() -> void:
	if is_instance_valid(_setup):
		return
	_cancel_listen()
	_setup = PadSetup.new()
	_setup.closed.connect(func(saved: bool):
		_setup = null
		$Center.show()
		if saved:
			_select(2)
		UI.focus(%Controls.find_child("ControllerSetup", true, false))
	)
	$Center.hide()
	add_child(_setup)


func _edit_touch() -> void:
	if is_instance_valid(_editor):
		return
	var previous := get_viewport().gui_get_focus_owner()
	_editor = TouchEditor.new()
	_editor.closed.connect(func():
		_editor = null
		$Center.show()
		_mobile_help()
		if is_instance_valid(previous):
			previous.grab_focus()
	)
	$Center.hide()
	add_child(_editor)


func _voice_settings() -> void:
	%Controls.add_child(UI.label("Nearby drivers", 22, true))
	_choice("Proximity chat", "voice_mode", ["Off", "Listen", "Hold to talk"])
	_slider("Voice level", "voice_level")
	_info("Online only, within 60 m. Hold %s, D-pad up or the talk button to use the mic. Audio passes through the room server. The game keeps it out of replays. Other drivers may record you." % OS.get_keycode_string(Profile.keys.talk))
	if GameSession.state != "in_room":
		return
	for driver in GameSession.players:
		var id := int(driver.id)
		if id == GameSession.player_id:
			continue
		var button := UI.button("Unmute" if GameSession.muted(id) else "Mute", _mute.bind(id), "Quiet", 44)
		button.name = "Mute%d" % id
		%Controls.add_child(UI.labeled(GameSession.voice_labels.get(id, driver.name), button, 174))


func _mute(id: int) -> void:
	GameSession.toggle_mute(id)
	%Controls.find_child("Mute%d" % id, true, false).text = "Unmute" if GameSession.muted(id) else "Mute"


func _update_controls() -> void:
	%Controls.add_child(UI.label("Updates   ·   v" + _feed.current.trim_prefix("v"), 22, true))
	_toggle("Check at launch", "check_updates")
	_latest = ""
	_check = UI.button("Check for updates", _manual_check, "Quiet", 46)
	_check.name = "CheckUpdates"
	%Controls.add_child(_check)
	_version = UI.label("Checks GitHub for stable releases. You choose when to download.", 17, false, UI.SUBTLE)
	_version.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Controls.add_child(_version)


func _manual_check() -> void:
	if not _latest.is_empty():
		if not _feed.open_release(_latest):
			_version.text = "Open github.com/slimmy-drift/slimy-drift/releases in your browser."
		return
	if not _feed.checked.is_connected(_checked):
		_feed.checked.connect(_checked, CONNECT_ONE_SHOT)
	_version.text = "Checking GitHub…"
	_feed.check(true)


func _checked(tag: String, status: String) -> void:
	if _page != 0 or not is_instance_valid(_version):
		return
	_version.text = status
	_latest = tag
	_check.text = "Check for updates" if tag.is_empty() else "Update via GitHub"


func _gamepad_help() -> void:
	var pad := Profile.pad
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 16, 0, 14))
	var rows := UI.column(4)
	card.add_child(rows)
	for pair in [
		["Left stick", "Steer"], [pad.label("left") + " / " + pad.label("right"), "Turn left / right"],
		[pad.label("gas") + " / " + pad.label("brake"), "Gas / brake or reverse"],
		[pad.label("drift"), "Handbrake"], [pad.label("camera") + " / " + pad.label("reset"), "Camera / recover"],
		[pad.label("horn") + " / " + pad.label("rear"), "Horn / look back"],
		[pad.label("shift_up") + " / " + pad.label("shift_down"), "Shift up / down in Manual"],
		["D-pad up", "Hold to talk online"], ["Start / B", "Pause / back"],
	]:
		var line := UI.row()
		line.add_child(UI.expand(UI.label(pair[0], 17, true, UI.PURPLE)))
		line.add_child(UI.label(pair[1], 17))
		rows.add_child(line)
	%Controls.add_child(card)
	_info("Menu controls stay fixed. A selects and the D-pad moves focus. Use LB and RB to switch tabs or cars. In text entry, press X to delete, Y for case and Start to confirm.")


func _info(message: String) -> void:
	var note := UI.label(message, 17, false, UI.SUBTLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Controls.add_child(note)


func _mobile_help() -> void:
	if not is_inside_tree() or not is_node_ready() or not get_node_or_null("%Controls"):
		return
	var preview := %Controls.get_node_or_null("MobilePreview") as MobilePreview
	if not preview or _page != 3:
		return
	var note := %Controls.get_node_or_null("TouchHelp") as Label
	if not note:
		note = UI.label("", 17, false, UI.SUBTLE)
		note.name = "TouchHelp"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		%Controls.add_child(note)
	var show_gyro: bool = Profile.mobile_control == TouchLayout.Mode.GYRO
	var row := %Controls.get_node("GyroOptions")
	row.visible = show_gyro
	preview.custom_minimum_size.y = 134 if show_gyro else 174
	var help: String = MOBILE_HELP[Profile.mobile_control]
	if show_gyro:
		var sensor := preview._pad.gyro
		var center: Button = row.get_node("Center")
		center.text = sensor.CAPTIONS[sensor.state]
		center.disabled = sensor.state not in ["active", "permission", "denied"]
		match sensor.state:
			"permission": help = "Tap Enable gyro to allow motion access, then tilt to turn. The slider also works."
			"denied": help = "Motion access is blocked. Allow it in your browser settings or steer with the slider."
			"unsupported": help = "No motion signal here. Steer with the slider or try Gyro on a phone with motion access."
		if Profile.touch == 2:
			help = "Turn on touch controls to use Gyro and the pedals during a race."
	note.text = help + " Hold Drift or the open road to slide."
	var checks := %Controls.get_node_or_null("InputStatus") as Label
	if not checks:
		checks = UI.label("", 16, false, UI.SUBTLE)
		checks.name = "InputStatus"
		checks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		%Controls.add_child(checks)
	var canvas := get_viewport_rect().size
	var margins := Profile.safe_insets(self)
	var platform := "Handheld" if Profile.handheld else "Desktop"
	if OS.has_feature("web"):
		platform += " web"
	var enabled := "Race touch on" if Profile.has_touch_controls() else "Race touch off"
	checks.text = "%s  ·  %s  ·  %d pads\n%d × %d canvas  ·  %d side margin  ·  %d top and bottom" % [
		platform, enabled, Input.get_connected_joypads().size(), canvas.x, canvas.y, margins.x, margins.y]
	if not Profile.has_touch_controls():
		checks.text += "\nYou can try this layout here. Set Touch controls to On to show the buttons in a race."


func _apply(property: String, value: Variant) -> void:
	Profile.set(property, value)
	if property in ["quality", "resolution", "auto_resolution", "frame_limit", "vsync", "fullscreen", "shadows", "palette"]:
		Profile.apply_graphics()
	Profile.update()


func _explain() -> void:
	_help(["quality", "camera", "deadzone", "mobile_control", "master", "save"][_page])


func _help(property: String) -> void:
	_cancel_listen()
	Guide.open(self, "setting/" + property)


func _describe(row: HBoxContainer, caption: String, property: String) -> void:
	var help := UI.button("?", _help.bind(property), "Quiet", 44)
	help.name = "Info_" + property
	help.add_theme_font_size_override("font_size", 22)
	help.custom_minimum_size.x = 46
	help.accessibility_name = "Explain " + caption
	help.tooltip_text = "About " + caption
	row.add_child(help)
	%Controls.add_child(row)


func _toggle(caption: String, property: String) -> void:
	var button := UI.button("", _toggle_value.bind(property), "Quiet", 46)
	button.name = property
	_toggle_look(button, Profile.get(property))
	_describe(UI.labeled(caption, button, 174), caption, property)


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
	_describe(UI.labeled(caption, choice, 174), caption, property)


func _shift(property: String, choices: Array, direction: int) -> void:
	var value := posmod(int(Profile.get(property)) + direction, choices.size())
	_apply(property, value)
	%Controls.find_child(property, true, false).get_node("Value").text = choices[value]
	if property in ["mobile_control", "touch"]:
		_mobile_help()


func _slider(caption: String, property: String, low := 0, high := 100, unit := "%") -> HBoxContainer:
	var line := UI.row()
	var value := UI.label(str(Profile.get(property)) + unit, 18, true)
	value.custom_minimum_size.x = 59
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.name = property
	slider.custom_minimum_size = Vector2(90, 52)
	slider.min_value = low
	slider.max_value = high
	slider.step = 1
	slider.value = Profile.get(property)
	UI.style_slider(slider)
	slider.value_changed.connect(func(n: float):
		value.text = str(int(n)) + unit
		_apply(property, int(n))
	)
	line.add_child(UI.expand(slider))
	line.add_child(value)
	var row := UI.labeled(caption, line, 145)
	_describe(row, caption, property)
	return row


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
	Profile.set_bindings(Profile.DEFAULT_KEYS.duplicate())
	Profile.update()
	_select(_page)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().has_group(Guide.GROUP):
		return
	if not _rebinding.is_empty() and event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		if event.echo:
			return
		if event.keycode == KEY_ESCAPE:
			_cancel_listen()
		elif Profile.can_bind(event.keycode):
			Profile.bind(_rebinding, event.keycode)
			_select(_page)
		elif is_instance_valid(_active_button):
			_active_button.text = "Reserved key"
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func back() -> void:
	if is_instance_valid(_setup):
		_setup.back()
	elif is_instance_valid(_editor):
		_editor.back()
	elif _rebinding.is_empty():
		close()
	else:
		_cancel_listen()


func close() -> void:
	if is_instance_valid(_setup):
		_setup.close()
	if is_instance_valid(_editor):
		_editor.close()
	_cancel_listen()
	Profile.save()
	hide()
	closed.emit()
	queue_free()
