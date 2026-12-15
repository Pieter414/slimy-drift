extends ColorRect
signal closed
signal restored
var allow_restore := true
const SavePanel := preload("res://client/ui/save_panel.gd")

const UI := preload("res://client/ui/widgets.gd")
const MobilePreview := preload("res://client/ui/touch_preview.gd")
const TouchEditor := preload("res://client/ui/touch_editor.gd")
var _editor: TouchEditor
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
	%Done.pressed.connect(close)
	%Done.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(_layout)
	_layout()
	_select(0)
	%Done.grab_focus()


func _layout() -> void:
	%Card.custom_minimum_size = Vector2(minf(size.x - 38, 660), minf(size.y - 60, 730))


func gamepad_cycle(direction: int) -> void:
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
			_info("Manual has five gears. Use %s / %s, click R3 / L3, or swipe up or down on gas. Return your thumb to its starting point between shifts. Brake to reverse in any gear." % [OS.get_keycode_string(Profile.keys.shift_up), OS.get_keycode_string(Profile.keys.shift_down)])
			_info("Soft springs shift more weight into a bend. Stiff springs bounce higher with Bouncy Suspension. The teammate on gas chooses these settings for a shared car.")
			_toggle("Camera shake", "shake")
			_toggle("Best-time ghost", "show_ghost")
			_toggle("Adaptive rivals", "adaptive")
			_info("Next solo race with rivals, gaps affect everyone’s grip, steering and top speed. Time trials stay fixed. Online, the host decides.")
		2:
			%Controls.add_child(UI.label("Gamepad", 22, true))
			_slider("Stick deadzone", "deadzone", 0, 45)
			_slider("Gamepad vibration", "rumble")
			_gamepad_help()
			%Controls.add_child(UI.label("Keyboard", 22, true))
			for action in Profile.ACTIONS:
				var b := UI.button(OS.get_keycode_string(Profile.keys[action]), _listen.bind(action), "Quiet", 46)
				b.name = action
				%Controls.add_child(UI.labeled(Profile.ACTIONS[action], b, 170))
			%Controls.add_child(UI.button("Reset bindings", _reset_keys, "", 52))
			_info("Choose a key to rebind it. Esc cancels. Arrow keys always drive.")
			_info("If a reset or another action changes your talk key, turn Hold to talk back on in Audio.")
		3:
			_choice("Touch controls", "touch", ["Auto", "On", "Off"])
			_choice("Layout", "mobile_control", MOBILE_TYPES)
			_slider("Edge spacing", "touch_inset")
			if Profile.handheld:
				_slider("Impact vibration", "handheld_rumble")
			%Controls.add_child(UI.button("Edit positions & sizes", _edit_touch, "Quiet", 48))
			var preview := MobilePreview.new()
			var row := _slider("Full turn", "gyro_lock", 12, 50, "°")
			row.name = "GyroOptions"
			var center := UI.button("", preview._pad.center_gyro, "Quiet", 46)
			center.name = "Center"
			center.custom_minimum_size.x = 162
			center.add_theme_font_size_override("font_size", 18)
			row.add_child(center)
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
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 16, 0, 14))
	var rows := UI.column(4)
	card.add_child(rows)
	for pair in [
		["Left stick / D-pad", "Steer or navigate"], ["RT / LT", "Gas / brake or reverse"],
		["A", "Handbrake or select"], ["X / Y", "Camera / recover"],
		["LB / RB", "Horn / look back"], ["D-pad up", "Hold to talk online"], ["Start / B", "Pause / back"],
		["R3 / L3", "Shift up / down in Manual"],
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


func _apply(property: String, value: Variant) -> void:
	Profile.set(property, value)
	if property in ["quality", "resolution", "auto_resolution", "frame_limit", "vsync", "fullscreen", "shadows", "palette"]:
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
	if property == "mobile_control":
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
		value.text = str(int(n)) + unit
		_apply(property, int(n))
	)
	line.add_child(UI.expand(slider))
	line.add_child(value)
	var row := UI.labeled(caption, line, 145)
	%Controls.add_child(row)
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
	if not is_visible_in_tree():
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
	if is_instance_valid(_editor):
		_editor.close()
	elif _rebinding.is_empty():
		close()
	else:
		_cancel_listen()


func close() -> void:
	if is_instance_valid(_editor):
		_editor.close()
	_cancel_listen()
	Profile.save()
	hide()
	closed.emit()
	queue_free()
