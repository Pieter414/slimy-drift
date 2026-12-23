extends ColorRect
signal closed
signal restored
var allow_restore := true
const SavePanel := preload("res://client/ui/save_panel.gd")
const LegalReader := preload("res://client/ui/legal_reader.gd")
var _notices := UI.row(9)
var _reader: LegalReader

const Guide := preload("res://client/ui/field_guide.gd")
const UI := preload("res://client/ui/widgets.gd")
const MobilePreview := preload("res://client/ui/touch_preview.gd")
const TouchEditor := preload("res://client/ui/touch_editor.gd")
const PadSetup := preload("res://client/ui/pad_setup.gd")
var _editor: TouchEditor
var _setup: PadSetup
const TouchLayout := preload("res://client/driving/touch_layout.gd")
const ReleaseCheck := preload("res://client/game/release_check.gd")
const Rail := preload("res://client/ui/settings_rail.gd")
const DashPreview := preload("res://client/ui/hud_preview.gd")
const GraphicsStyle := preload("res://client/ui/graphics_style.gd")
const Pipeline := preload("res://client/render/pipeline.gd")
const TABS := Rail.TABS
var _built := false
var _offsets := {}
var _swipe_id := -1
var _swipe_origin := Vector2.ZERO
var _fields: Array[String] = []
var _confirm: CenterContainer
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
	var shell := UI.shape(UI.NIGHT, 30, 0, 14)
	shell.content_margin_right = 9
	shell.shadow_size = 16
	shell.shadow_offset = Vector2(0, 5)
	shell.shadow_color = Color(UI.NIGHT, .34)
	%Card.add_theme_stylebox_override("panel", shell)
	%Paper.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 21, 0, 21))
	%Brand.add_theme_color_override("font_color", UI.PAPER)
	%Brand.draw.connect(Rail.pattern.bind(%Brand))
	%Note.add_theme_color_override("font_color", UI.SUBTLE)
	%Note.custom_minimum_size.y = 50
	var scrollbar: VScrollBar = %Scroll.get_v_scroll_bar()
	scrollbar.add_theme_stylebox_override("grabber", UI.shape(Color("b5a7d4"), 8, 0, 5))
	scrollbar.add_theme_stylebox_override("scroll", UI.shape(UI.SOFT, 8, 0, 5))
	scrollbar.add_theme_stylebox_override("grabber_highlight", UI.shape(UI.PURPLE, 8, 0, 5))
	for i in TABS.size():
		%Tabs.add_child(Rail.make(i, _select.bind(i)))
	%Guide.pressed.connect(_explain)
	%Reset.pressed.connect(_request_reset)
	%Done.pressed.connect(close)
	%Reset.get_parent().add_child(_notices)
	for id in LegalReader.FILES:
		var privacy: bool = id == "PrivacyPolicy"
		var button := UI.button("Privacy policy" if privacy else "Terms", _open_notice.bind(id), "Quiet", 48)
		button.name = id
		button.add_theme_font_size_override("font_size", 18)
		_notices.add_child(button)
	for button in [%Guide, %Done, %Reset]:
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(_layout)
	Input.joy_connection_changed.connect(_on_pad_changed)
	_layout()
	_select(0)
	%Done.grab_focus()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var available := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	_fit_panel(available)


func _fit_panel(available: Vector2) -> void:
	var extent := available.min(Vector2(1110, 754))
	var compact := extent.y < 600
	var narrow := extent.x < 975
	%Card.custom_minimum_size = extent
	%Rail.custom_minimum_size.x = 212 if narrow else 238
	%Tabs.add_theme_constant_override("separation", 3 if compact else 6)
	%Brand.custom_minimum_size.y = 42 if compact else 52
	%Done.custom_minimum_size.y = 49 if compact else 55
	for button: Button in %Tabs.get_children():
		button.custom_minimum_size.y = 44 if compact else 49
		button.add_theme_font_size_override("font_size", 17 if narrow else 19)
	if _page == 3:
		_mobile_help()


func _on_pad_changed(_id: int, _connected: bool) -> void:
	if _page == 3:
		_mobile_help.call_deferred()


func gamepad_cycle(direction: int) -> void:
	if _reader:
		_reader.gamepad_cycle(direction)
		return
	if is_instance_valid(_setup):
		_setup.cycle()
		return
	if is_instance_valid(_editor) or _confirm:
		return
	_select(posmod(_page + direction, TABS.size()))
	%Guide.grab_focus()


func _select(index: int) -> void:
	_cancel_listen()
	if _built:
		_offsets[_page] = %Scroll.scroll_vertical
	_page = index
	_swipe_id = -1
	_built = true
	_fields.clear()
	UI.clear(%Controls)
	for i in TABS.size():
		Rail.highlight(%Tabs.get_child(i), i == index)
	%Title.text = Rail.TITLES[index]
	%Note.text = Rail.TIPS[index]
	if Profile.handheld and index == 0:
		%Note.text = "Swipe across a label to change pages. Scroll to see more options."
	%Reset.visible = index != 5
	_notices.visible = index == 5
	match index:
		0: _graphics()
		1: _driving()
		2: _controls()
		3: _mobile()
		4: _audio()
		5: _account()
		6: _hud()
		7: _accessibility()
	%Guide.focus_neighbor_left = %Guide.get_path_to(%Tabs.get_child(index))
	var first: Control = _first_field()
	%Guide.focus_neighbor_bottom = %Guide.get_path_to(first) if first else NodePath()
	%Scroll.scroll_vertical = 0
	if _offsets.get(index, 0):
		_restore_scroll.call_deferred(index)


func _restore_scroll(index: int) -> void:
	if is_inside_tree() and _page == index:
		%Scroll.scroll_vertical = _offsets[index]


func _first_field() -> Control:
	for item in %Controls.find_children("*", "Control", true, false):
		if item.visible and item.focus_mode == FOCUS_ALL and (item is Button and not item.disabled or item is HSlider):
			return item
	return null


func _graphics() -> void:
	_section("Visual style")
	var cards := GraphicsStyle.new()
	cards.selected.connect(_choose_style)
	var styles := UI.row()
	styles.add_child(cards)
	_describe(styles, "Visual style", "graphics_style", "Default")
	styles.get_node("Info_graphics_style").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var status := UI.row()
	status.name = "Renderer"
	var note := UI.label("", 17, false, UI.SUBTLE)
	note.name = "Status"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_child(UI.expand(note))
	var restart := UI.button("Save & restart", _restart_renderer, "Primary", 48)
	restart.name = "Restart"
	status.add_child(restart)
	%Controls.add_child(status)
	_section("Display")
	_choice("Quality", "quality", ["Low", "Balanced", "High"])
	_choice("3D resolution", "resolution", ["65%", "80%", "100%"])
	_toggle("Auto resolution", "auto_resolution")
	_choice("FPS limit", "frame_limit", ["30", "60", "90", "120", "Off"])
	if OS.has_feature("pc"):
		_toggle("VSync", "vsync")
		_toggle("Fullscreen", "fullscreen")
	_info("Auto adjusts the 3D view between 50% and your chosen limit. It aims for 60 FPS, or 30 when capped at 30. The HUD stays sharp.")
	_section("Scene detail")
	_choice("Shadows", "shadows", ["Auto", "Off", "Low", "High"])
	_choice("Reflections", "reflections", ["Auto", "Off", "Low", "High"])
	_choice("Particles", "particles", ["Auto", "Off", "Low", "High"])
	_toggle("Tire effects", "effects")
	_toggle("Bloom", "bloom")
	if Pipeline.desktop():
		_toggle("Advanced effects", "advanced_renderer")
		_toggle("Temporal AA", "temporal_aa")
		_toggle("Motion blur", "motion_blur")
	_graphics_status()
	if _feed and _feed.available():
		_update_controls()


func _choose_style(index: int) -> void:
	if index != Profile.graphics_style:
		_apply("graphics_style", index)
	_graphics_status()


func _graphics_status() -> void:
	var cards := %Controls.find_child("graphics_style", true, false) as GraphicsStyle
	var can_use_advanced := Pipeline.desktop() and Profile.advanced_renderer
	cards.show_choice(Profile.graphics_style, can_use_advanced and not Pipeline.fallback())
	var real := Profile.realistic()
	var advanced := real and can_use_advanced
	var message := "Bright colors and crisp shapes. The original look runs on the widest range of devices."
	var pending := false
	if advanced and Pipeline.fallback():
		message = "This device is using Compatibility. Realistic lighting and materials are on. Advanced effects are unavailable."
	elif advanced and not Pipeline.forward():
		pending = true
		message = "Realistic lighting is on. Restart for advanced reflections, contact shadows, temporal AA and motion blur."
	elif not advanced and Pipeline.forward():
		pending = true
		message = "Restart to return to the lighter Compatibility renderer."
	elif real:
		message = "HDR skies, detailed surfaces and softer highlights. "
		if advanced:
			message += "Forward+ is active. High reflections also show nearby objects."
		else:
			message += "Compatibility uses sky reflections. Balanced and High also smooth edges."
	if advanced and Profile.reduced_motion:
		message += " Reduced motion keeps blur off."
	var status := %Controls.get_node("Renderer")
	status.get_node("Status").text = message
	status.get_node("Restart").visible = pending and _can_restart()
	%Controls.find_child("bloom", true, false).get_parent().visible = real
	if Pipeline.desktop():
		%Controls.find_child("advanced_renderer", true, false).get_parent().visible = real
		for property in ["temporal_aa", "motion_blur"]:
			var button := %Controls.find_child(property, true, false) as Button
			button.get_parent().visible = advanced and not Pipeline.fallback()
			button.disabled = property == "motion_blur" and Profile.reduced_motion
			if button.disabled:
				_toggle_look(button, false)


func _can_restart() -> bool:
	# Never tear down a race, a loading screen or a connected room.
	return allow_restore and GameSession.state == "idle" and Profile.persistent and Pipeline.desktop()


func _restart_renderer() -> void:
	if not _can_restart():
		return
	if not Profile.save():
		%Note.text = "Could not save graphics settings. The game will stay open."
		return
	var args := PackedStringArray()
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	OS.set_restart_on_exit(true, args)
	get_tree().quit()


func _driving() -> void:
	_section("Behind the wheel")
	_choice("Camera", "camera", ["Chase", "Close", "Wide", "Cockpit"])
	_slider("Steering", "sensitivity", 50, 150)
	_choice("Countersteer", "countersteer", ["Standard", "Off", "Strong"])
	_choice("Suspension", "suspension", ["Standard", "Soft", "Stiff"])
	_choice("Transmission", "transmission", ["Automatic", "Manual"])
	_info("In Manual, shift with %s / %s, %s / %s on a gamepad, or swipe up or down on gas. Return your thumb to the starting point between shifts. Brake to reverse in any gear." % [OS.get_keycode_string(Profile.keys.shift_up), OS.get_keycode_string(Profile.keys.shift_down), Profile.pad.label("shift_up"), Profile.pad.label("shift_down")])
	_info("Soft springs shift more weight into a bend. Stiff springs bounce higher with Bouncy Suspension. The teammate on gas controls tuning.")
	_section("Solo races")
	_toggle("Best-time ghost", "show_ghost")
	_toggle("Adaptive rivals", "adaptive")
	_info("Race gaps affect everyone’s grip, steering and top speed with adaptive rivals. Time trials stay fixed. Online, the host decides.")


func _controls() -> void:
	_section("Gamepad")
	_slider("Stick deadzone", "deadzone", 0, 45)
	_slider("Gamepad vibration", "rumble")
	var setup := UI.button("Controller setup", _controller_setup, "", 50)
	setup.name = "ControllerSetup"
	var pad_row := UI.row()
	pad_row.add_child(UI.expand(setup))
	_describe(pad_row, "Controller setup", "pad")
	_info("Remap your buttons, adjust the triggers and test your controller.")
	_gamepad_help()
	_section("Keyboard")
	for action in Profile.ACTIONS:
		var b := UI.button(OS.get_keycode_string(Profile.keys[action]), _listen.bind(action), "Quiet", 48)
		b.name = action
		b.accessibility_name = Profile.ACTIONS[action] + ", " + b.text
		%Controls.add_child(UI.labeled(Profile.ACTIONS[action], b, 195))
	var key_row := UI.row()
	key_row.add_child(UI.expand(UI.button("Reset keyboard", _request_reset.bind(true), "Quiet", 52)))
	_describe(key_row, "Keyboard bindings", "keys")
	_info("Select a key, then press its replacement. Esc cancels. Arrow keys always drive.")
	_info("If a reset or another action changes your talk key, turn Hold to talk back on in Audio.")


func _mobile() -> void:
	_choice("Touch controls", "touch", ["Auto", "On", "Off"])
	_choice("Layout", "mobile_control", MOBILE_TYPES)
	_slider("Edge spacing", "touch_inset")
	var edit_row := UI.row()
	edit_row.add_child(UI.expand(UI.button("Edit & try controls", _edit_touch, "", 50)))
	_describe(edit_row, "Edit and try touch controls", "positions")
	var preview := MobilePreview.new()
	var row := _slider("Full turn", "gyro_lock", 12, 50, "°")
	row.name = "GyroOptions"
	var center := UI.button("", preview._pad.center_gyro, "Quiet", 48)
	center.name = "Center"
	center.custom_minimum_size.x = 162
	center.add_theme_font_size_override("font_size", 18)
	row.add_child(center)
	# Keep ? aligned with the other help buttons even when motion is unavailable.
	row.move_child(center, row.get_child_count() - 2)
	%Controls.add_child(preview)
	preview._pad.gyro.state_changed.connect(_mobile_help)
	_mobile_help()
	if Profile.handheld:
		_slider("Impact vibration", "handheld_rumble")


func _audio() -> void:
	_section("Mix")
	_slider("Master", "master")
	_slider("Music", "music")
	_slider("Engine", "engine")
	_slider("Effects", "sfx")
	_info("Rival engines and horns follow their cars. Try headphones to hear a pass on either side.")
	_voice_settings()


func _account() -> void:
	if allow_restore and GameSession.state == "idle":
		var saves := SavePanel.new()
		saves.restored.connect(restored.emit)
		%Controls.add_child(saves)
	else:
		_info("Return to the main menu to transfer your profile.")


func _open_notice(id: String) -> void:
	if _reader:
		return
	var origin := _notices.get_node(id) as Button
	var was_focused := origin.has_focus()
	_reader = LegalReader.new()
	_reader.document = id
	_reader.canceled.connect(func():
		_reader.hide()
		_reader.queue_free()
		_reader = null
		$Center.show()
		if was_focused:
			origin.grab_focus()
		else:
			UI.focus(origin)
	)
	$Center.hide()
	add_child(_reader)
	if was_focused:
		_reader.close_button.grab_focus()


func _hud() -> void:
	_choice("HUD preset", "hud_preset", ["Minimal", "Standard", "Detailed"])
	var caption := UI.label("", 17, false, UI.SUBTLE)
	caption.name = "HudCaption"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Controls.add_child(caption)
	_hud_caption()
	%Controls.add_child(DashPreview.new())
	_toggle("Rear-view mirror", "mirror")
	_choice("Mirror detail", "mirror_quality", ["Auto", "Low", "Balanced", "High"])
	_section("Performance")
	_toggle("Show FPS", "show_fps")
	_toggle("Network details", "diagnostics")
	_info("Network details replace the ping meter in online races. The preview uses sample data.")


func _hud_caption() -> void:
	%Controls.get_node("HudCaption").text = [
		"See the leader, a nearby rival and your car. Keep the map, speed and jump target.",
		"See the full running order, shift lights, collisions and catch-up changes.",
		"Add rev percentage, slip angle, jump speed margin and damage readouts.",
	][Profile.hud_preset]


func _accessibility() -> void:
	_section("Motion")
	_toggle("Reduced motion", "reduced_motion")
	_toggle("Camera shake", "shake")
	_info("Reduced motion takes priority over camera shake. It limits menu animation and keeps the lens steady as your car speeds up.")
	_section("Color")
	_choice("Color assist", "palette", ["Standard", "Protan", "Deutan", "Tritan", "Contrast"])
	var strip := Control.new()
	strip.custom_minimum_size.y = 52
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	strip.draw.connect(Rail.swatches.bind(strip))
	%Controls.add_child(strip)
	_info("Try the filters on these samples and the rest of the screen. Match each color to its label.")


func _section(caption: String) -> void:
	%Controls.add_child(Rail.header(caption))


func is_rebinding() -> bool:
	return not _rebinding.is_empty()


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
	_section("Nearby drivers")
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
	_section("Updates   ·   v" + _feed.current.trim_prefix("v"))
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
	var available: float = %Card.custom_minimum_size.y
	preview.custom_minimum_size.y = clampf(available - (553 if show_gyro else 514), 116., 156. if show_gyro else 184.)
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
	if property in ["graphics_style", "advanced_renderer", "temporal_aa", "quality", "resolution", "auto_resolution", "frame_limit", "vsync", "fullscreen", "shadows", "palette"]:
		Profile.apply_graphics()
	Profile.update()


func _explain() -> void:
	_help(Rail.GUIDES[_page])


func _help(property: String) -> void:
	_cancel_listen()
	Guide.open(self, "setting/" + property)


func _describe(row: HBoxContainer, caption: String, property: String, recommended := "") -> void:
	var help := UI.button("?", _help.bind(property), "Quiet", 46)
	help.name = "Info_" + property
	help.add_theme_font_size_override("font_size", 22)
	help.custom_minimum_size.x = 50
	help.accessibility_name = "Explain " + caption
	help.tooltip_text = "About " + caption
	row.add_child(help)
	%Controls.add_child(row)
	if not recommended.is_empty() and property != "check_updates":
		_fields.append(property)
		var hint := "%s    ·    Recommended   %s" % [caption, recommended]
		row.mouse_entered.connect(_recommend.bind(hint))
		for item in row.find_children("*", "Control", true, false):
			if item.focus_mode == FOCUS_ALL:
				item.focus_entered.connect(_recommend.bind(hint))
				item.accessibility_description = "Recommended " + recommended


func _recommend(hint: String) -> void:
	%Note.text = hint


func _toggle(caption: String, property: String) -> void:
	var button := UI.button("", _toggle_value.bind(property), "Quiet", 48)
	button.name = property
	button.set_meta("caption", caption)
	_toggle_look(button, Profile.get(property))
	_describe(UI.labeled(caption, button, 195), caption, property, "On" if Profile.defaults[property] else "Off")


func _toggle_look(button: Button, active: bool) -> void:
	button.text = "On" if active else "Off"
	button.accessibility_name = "%s, %s" % [button.get_meta("caption"), button.text]
	button.theme_type_variation = "" if active else "Quiet"
	button.icon = UI.icon("check") if active else null
	button.add_theme_font_size_override("font_size", 19)


func _toggle_value(property: String) -> void:
	_apply(property, not Profile.get(property))
	_toggle_look(%Controls.find_child(property, true, false), Profile.get(property))
	if property == "advanced_renderer":
		_graphics_status()


func _choice(caption: String, property: String, choices: Array) -> void:
	var previous := _shift.bind(property, choices, -1)
	var next := _shift.bind(property, choices, 1)
	var choice := UI.arrows(choices[Profile.get(property)], previous, next, 19)
	choice.name = property
	choice.set_meta("caption", caption)
	_describe(UI.labeled(caption, choice, 195), caption, property, choices[Profile.defaults[property]])
	_update_arrows(choice, choices[Profile.get(property)])


func _update_arrows(choice: HBoxContainer, current: String) -> void:
	choice.get_node("Value").text = current
	for dir in ["Previous", "Next"]:
		var b := choice.get_node(dir) as Button
		b.accessibility_name = "%s %s, current %s" % [dir, choice.get_meta("caption"), current]
		b.custom_minimum_size = Vector2(56, 48)


func _shift(property: String, choices: Array, direction: int) -> void:
	var value := posmod(int(Profile.get(property)) + direction, choices.size())
	_apply(property, value)
	_update_arrows(%Controls.find_child(property, true, false), choices[value])
	if property in ["mobile_control", "touch"]:
		_mobile_help()
	elif property == "hud_preset":
		_hud_caption()


func _slider(caption: String, property: String, low := 0, high := 100, unit := "%") -> HBoxContainer:
	var line := UI.row()
	var value := UI.label(str(Profile.get(property)) + unit, 18, true)
	value.custom_minimum_size.x = 59
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var slider := HSlider.new()
	slider.name = property
	slider.accessibility_name = caption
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
	var row := UI.labeled(caption, line, 195)
	_describe(row, caption, property, str(Profile.defaults[property]) + unit)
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


func _request_reset(keys_only := false) -> void:
	if _confirm or _page == 5:
		return
	_cancel_listen()
	var previous := get_viewport().gui_get_focus_owner()
	_confirm = CenterContainer.new()
	add_child(_confirm)
	_confirm.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	$Center.hide()
	var card := PanelContainer.new()
	card.custom_minimum_size.x = minf(size.x - 72., 548.)
	_confirm.add_child(card)
	var column := UI.column(18)
	card.add_child(column)
	column.add_child(UI.label("Reset keyboard?" if keys_only else "Reset %s?" % Rail.TITLES[_page], 28, true))
	var message: String = ("Replace every keyboard binding with its original key. A changed talk key puts voice chat in Listen mode."
		if keys_only else Rail.RESET_DETAILS[_page])
	var copy := UI.label(message, 19)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(copy)
	var actions := UI.row()
	column.add_child(actions)
	var cancel := UI.button("Cancel", _dismiss_reset.bind(previous), "Quiet", 54)
	cancel.name = "Cancel"
	actions.add_child(UI.expand(cancel))
	var reset := UI.button("Reset", _reset_page.bind(keys_only), "Primary", 54)
	reset.name = "ApplyReset"
	actions.add_child(UI.expand(reset))
	cancel.grab_focus()


func _dismiss_reset(previous: Control = null) -> void:
	_confirm.hide()
	_confirm.queue_free()
	_confirm = null
	$Center.show()
	if is_instance_valid(previous) and previous.is_visible_in_tree():
		previous.grab_focus()
	else:
		%Reset.grab_focus()


func _reset_page(keys_only := false) -> void:
	if not _confirm:
		return
	_dismiss_reset()
	if keys_only:
		_reset_keys()
		%Controls.find_child("gas", true, false).grab_focus()
		return
	# A page owns only the fields it rendered. Keep tuned button positions,
	# account data, calibration and privacy choices out of a visual reset.
	for property in _fields:
		Profile.set(property, Profile.defaults[property])
	if _page == 0 or _page == 7:
		Profile.apply_graphics()
	Profile.update()
	_select(_page)
	%Note.text = "Restored %s defaults." % Rail.TITLES[_page]


func _reset_keys() -> void:
	Profile.set_bindings(Profile.DEFAULT_KEYS.duplicate())
	Profile.update()
	_select(_page)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().has_group(Guide.GROUP):
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_swipe(event)
	elif not _rebinding.is_empty() and event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		if event.echo:
			return
		if event.keycode == KEY_ESCAPE:
			_cancel_listen()
		elif Profile.can_bind(event.keycode):
			Profile.bind(_rebinding, event.keycode)
			var action := _rebinding
			_select(_page)
			%Controls.find_child(action, true, false).grab_focus()
		elif is_instance_valid(_active_button):
			_active_button.text = "Reserved key"
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


## Swipe across text, empty space or a preview. Leave buttons, sliders,
## scrolling, save fields and the layout editor to handle their own gestures.
func _swipe(event: InputEvent) -> void:
	if not $Center.visible or _confirm or is_instance_valid(_editor) or is_instance_valid(_setup):
		_swipe_id = -1
		return
	if event is InputEventScreenTouch and event.pressed:
		if _swipe_id != -1 or not %Paper.get_global_rect().has_point(event.position):
			_swipe_id = -1
			return
		for control: Control in %Paper.find_children("*", "Control", true, false):
			if control is BaseButton or control is Range or control is LineEdit or control is TextEdit:
				if control.is_visible_in_tree() and control.get_global_rect().has_point(event.position):
					return
		_swipe_id = event.index
		_swipe_origin = event.position
	elif event.index == _swipe_id:
		var delta: Vector2 = event.position - _swipe_origin
		if event is InputEventScreenDrag:
			if absf(delta.y) > 22. and absf(delta.y) * 2. > absf(delta.x):
				_swipe_id = -1
			return
		_swipe_id = -1
		if not event.canceled and absf(delta.x) > 90. and absf(delta.x) > 2. * absf(delta.y):
			_select(posmod(_page - signi(roundi(delta.x)), TABS.size()))


func back() -> void:
	if _reader:
		_reader.back()
	elif _confirm:
		_dismiss_reset()
	elif is_instance_valid(_setup):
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
