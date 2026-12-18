extends SceneTree
## Synthetic Godot joypad events. No connected hardware or network required.
const Crew := preload("res://client/game/crew.gd")
const Couch := preload("res://client/driving/couch.gd")
const PadRumble := preload("res://client/driving/pad_rumble.gd")
const Pad := preload("res://client/driving/pad_input.gd")
const PAD := 8
const SECOND := 9
const UP := JOY_BUTTON_DPAD_UP
const DOWN := JOY_BUTTON_DPAD_DOWN
const LEFT := JOY_BUTTON_DPAD_LEFT
const RIGHT := JOY_BUTTON_DPAD_RIGHT
const A := JOY_BUTTON_A
const B := JOY_BUTTON_B
const START := JOY_BUTTON_START
const LB := JOY_BUTTON_LEFT_SHOULDER
const RB := JOY_BUTTON_RIGHT_SHOULDER
var _game: Node
var _profile: Node
var _errors: Array[String] = []
var _horns := 0
var _recoveries := 0


func _initialize() -> void:
	create_timer(35.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)
		push_error("Gamepad check failed at " + message)


func _button(key: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(keys: Array) -> void:
	for key in keys:
		_button(key, true)
		_button(key, false)
		await process_frame
		await process_frame


# Dispatch through the viewport so menu shortcuts and the active control
# see the same events they would receive from a physical keyboard.
func _key(code: Key, echo := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.echo = down and echo
		root.push_input(event, true)


func _axis(key: JoyAxis, value: float, id := PAD) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = key
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _focus() -> String:
	var item := root.gui_get_focus_owner()
	return item.name if item else ""


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_feedback()
	_gear_lock()
	_remapping()
	_profile.tutorial_seen = true
	_profile.touch = 1
	_profile.rivals = 0
	_profile.driver_name = ""
	_profile.model = "grt"
	root.size = Vector2i(1152, 720)
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	await process_frame
	_game._gamepad._connected(PAD, true)
	await process_frame
	await process_frame
	_check(_focus() == "Solo", "home focus on connect")
	await _menus()
	await _tutorial_help()
	await _private_entry()
	await _lobby()
	await _race()
	if _errors.is_empty():
		print("Controller menus, text entry, hotplug, driving, vibration, horn and rematch passed")
	quit(0 if _errors.is_empty() else 1)


func _feedback() -> void:
	var motors := {}
	var feedback := PadRumble.new()
	feedback._start = func(id, quick, heavy, duration):
		motors[id] = Vector3(quick, heavy, duration)
	feedback._stop = func(id): motors.erase(id)
	feedback.connect_devices([PAD, SECOND])
	var driver := {"id": 7, "finish_ms": 0, "air": 0., "fall": 0., "drifting": 0.}
	var rival := driver.duplicate()
	rival.id = 9
	var racers := [driver, rival]
	feedback.impact(rival.id, 1.)
	feedback.tick(.016, 100, SECOND, driver, null, racers)
	_check(motors.is_empty(), "ignore a spectator target or rival impact")
	feedback.impact(driver.id, 1.)
	feedback.tick(.016, 65, SECOND, driver, null, racers)
	_check(motors.size() == 1 and motors.has(SECOND) and is_equal_approx(motors[SECOND].y, .65),
		"impact uses active gamepad at selected strength")
	feedback.impact(driver.id, .8, true)
	feedback.tick(.016, 100, -1, driver, null, racers)
	_check(motors.size() == 1 and motors.has(PAD) and motors[PAD].x < motors[PAD].y * .3,
		"landing is a heavy pulse on fallback gamepad")
	driver.drifting = .9
	feedback.tick(.016, 100, PAD, driver, null, racers)
	_check(motors[PAD].x < .15, "skids do not mask a landing")
	feedback.tick(.2, 100, PAD, driver, null, racers)
	_check(motors[PAD].x > .29 and motors[PAD].z < .1, "short skid pulse")
	driver.air = .016
	feedback.tick(.1, 100, PAD, driver, null, racers)
	_check(motors.is_empty(), "no skids in midair")
	driver.air = 0.
	var split := Couch.new([SECOND, PAD], false)
	driver.finish_ms = 72450
	feedback.impact(driver.id, 1.)
	feedback.impact(rival.id, .83)
	feedback.tick(.016, 100, SECOND, driver, split, racers)
	_check(motors.size() == 1 and motors.has(PAD), "finished P1 silenced while P2 races")
	var shared := Couch.new([SECOND, Couch.WASD, PAD], true)
	driver.finish_ms = 0
	feedback.impact(driver.id, 1.)
	feedback.tick(.016, 100, PAD, driver, shared, racers)
	_check(motors.size() == 2 and motors[PAD] == motors[SECOND], "both shared seats receive impact")
	feedback.connect_devices([PAD])
	_check(motors.is_empty(), "hotplug stops ongoing pulses")
	feedback.impact(driver.id, 1.)
	feedback.tick(.016, 0, PAD, driver, shared, racers)
	_check(motors.is_empty() and feedback._pending.is_empty(), "vibration disabled")
	feedback.connect_devices([PAD, SECOND])
	feedback.impact(driver.id, 1.)
	feedback.impact(rival.id, 1.)
	feedback.tick(.016, 100, SECOND, driver, split, racers)
	_check(motors.size() == 2, "both active seats receive impacts")
	split.blocked = 2
	feedback.tick(.016, 100, SECOND, driver, split, racers)
	_check(motors.size() == 1 and motors.has(SECOND), "only the reconnecting guest stopped")
	split.blocked = 0
	feedback.tick(.016, 100, SECOND, driver, split, [])
	_check(motors.is_empty(), "a temporarily absent roster left motors running")
	var pulses := []
	feedback._phone = func(duration, amount): pulses.append(Vector2(duration, amount))
	feedback.impact(driver.id, 1.)
	feedback.tick(.016, 0, SECOND, driver, null, racers, 90)
	_check(pulses.size() == 1 and pulses[0].x <= 160 and motors.is_empty(), "phone strength is independent")
	feedback.impact(driver.id, .95)
	feedback.stop()
	driver.drifting = 0.
	feedback.tick(.5, 100, SECOND, driver, null, racers, 100)
	_check(pulses.size() == 1 and motors.is_empty(), "focus loss replayed stale impact")


func _gear_lock() -> void:
	var controls := Couch.new([PAD, SECOND], false)
	controls.poll(.1, 1., 1)
	_button(JOY_BUTTON_RIGHT_STICK, true)
	controls.poll(.1, 1., 1, 0, 0, 1)
	_check(controls._gears == [1, 1] and controls.samples[0].axes == Vector2.ZERO, "paused gear shift")
	controls.poll(.1, 1., 1)
	_check(controls._gears == [1, 1], "held stick click leaked through resume")
	_button(JOY_BUTTON_RIGHT_STICK, false)
	controls.poll(.1, 1., 1)
	_button(JOY_BUTTON_RIGHT_STICK, true)
	controls.poll(.1, 1., 1)
	_check(controls._gears == [2, 1], "pad shift went to the wrong seat")
	_button(JOY_BUTTON_RIGHT_STICK, false)


func _remapping() -> void:
	var pad := Pad.new()
	var controls := Couch.new([PAD, SECOND], false)
	_check(pad.assign("gas", A) == "drift" and pad.label("drift") == "RT", "swap accelerator and drift")
	pad.assign("horn", UP)
	_check(pad.buttons.horn == LB, "voice button is reserved")
	_button(A, true)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .8, SECOND)
	controls.poll(.1, 1., 0, 0, 0, 0, pad)
	_check(controls.samples[0].axes.y == 1. and not controls.samples[0].drift
		and controls.samples[1].axes.y == 0. and controls.samples[1].drift, "custom pedals for each local seat")
	_button(A, false)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0., SECOND)
	var calibration := Pad.Calibration.new()
	for i in 100:
		calibration.sample(.08, Vector3(.08, .07, .04) if i <= 15 else Vector3(.85 if i % 2 else -.81, .88, .84))
	_check(calibration.failure.is_empty() and calibration.curve.size() == 7, "full travel scan")
	_check(Pad.Calibration.stick(.08, .1, calibration.curve) == 0. and
		is_equal_approx(Pad.Calibration.stick(.85, .1, calibration.curve), 1.), "recenter and rescale stick")
	_check(Pad.Calibration.pedal(.07, false, .02, calibration.curve) == 0. and
		is_equal_approx(Pad.Calibration.pedal(.84, true, .02, calibration.curve), 1.), "trigger travel")
	var bad := Pad.Calibration.new()
	for i in 100:
		bad.sample(.08, Vector3.ZERO)
	_check(bad.curve.is_empty() and not bad.failure.is_empty(), "incomplete calibration rejected")
	var moving := Pad.Calibration.new()
	for i in 100:
		moving.sample(.08, Vector3(-.72 if i % 2 else .8, 0., .92))
	_check(moving.curve.is_empty() and not moving.failure.is_empty(), "moving during rest rejected")
	for code in [JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_DPAD_UP, 1e26, INF, NAN, "A", null]:
		var invalid := Pad.STOCK.duplicate()
		invalid.gas = code
		_check(Pad.clean_buttons(invalid).is_empty(), "reserved or malformed gamepad code")
	for i in 10:
		pad.set_curve("%016x" % i, calibration.curve)
	pad.load_settings(pad.buttons, pad.calibration, pad.trigger_zone)
	_check(pad.calibration.size() == Pad.MAX_MODELS and not pad.calibration.has("%016x" % 0), "bounded calibration records")


func _menus() -> void:
	var menu := _game.get_node("Menu")
	_axis(JOY_AXIS_LEFT_Y, 0.92)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await process_frame
	_check(_focus() == "Online", "stick navigation")
	_button(DOWN, true)
	_game._gamepad.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_game._gamepad._direction == -1, "focus loss stops held navigation")
	_button(A, true)
	_button(A, false)
	_check(menu._page == "home" and not _game._lobby, "menu activated while in the background")
	_game._gamepad.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_button(DOWN, false)
	await _press([UP])
	_check(_focus() == "Online", "navigation resumes after switching windows")
	await _press([DOWN])
	_check(_focus() == "Story", "story between multiplayer and garage")
	await _press([A])
	_check(_game._trip != null and _game._trip.is_ancestor_of(root.gui_get_focus_owner()), "enter story by pad")
	if _game._trip and _game._trip._popup:
		await _press([B])
	await _press([B])
	_check(_focus() == "Story" and not _game._trip, "return to story ticket")
	await _press([DOWN, RIGHT, A, RB, RB, DOWN])
	_check(_focus() == "deadzone", "controls tab")
	var previous: int = _profile.deadzone
	await _press([RIGHT, DOWN])
	_check(_profile.deadzone == previous + 1 and _focus() == "rumble", "slider adjustment")
	var intensity: int = _profile.rumble
	await _press([LEFT, DOWN])
	_check(_profile.rumble == intensity - 1 and _focus() == "ControllerSetup", "vibration slider")
	await _press([A])
	var editor = _game._options._setup
	_check(editor and _focus() == "gas", "controller setup initial focus")
	if not editor:
		return
	await _press([A, UP])
	_check(editor._active == "gas" and editor.pad.buttons.gas == Pad.RT, "voice cannot be assigned")
	await _press([A])
	_check(editor._active == "" and editor.pad.buttons.gas == A and editor.pad.buttons.drift == Pad.RT,
		"menu button captured as a race binding")
	_check(_profile.pad.buttons.gas == Pad.RT, "draft not yet applied")
	await _press([RB])
	_check(editor._tuning.visible, "gamepad calibration tab")
	await _press([B])
	_check(not _game._options._setup and _focus() == "ControllerSetup", "return from controller setup")
	await _press([DOWN])
	_check(_focus() == "gas", "keyboard follows gamepad controls")
	await _press([A])
	_key(KEY_E, true)
	_check(_profile.keys.gas == KEY_W and _game._options._rebinding == "gas", "held key captured as new binding")
	_key(KEY_UP)
	_check(_focus() == "gas" and _game._options._active_button.text == "Reserved key" and _profile.keys.gas == KEY_W,
		"reserved arrows moved focus, showed no feedback or changed a binding")
	await _press([B])
	_check(_game._options and _game._options._rebinding.is_empty(), "cancel keyboard rebinding")
	await _press([A])
	_key(KEY_PAGEDOWN)
	_check(_game._options._page == 2 and _profile.keys.gas == KEY_PAGEDOWN, "page shortcut stole a binding")
	await _press([A])
	_key(KEY_W)
	_check(_profile.keys.gas == KEY_W and _focus() == "gas", "restore accelerate key")
	var previous_field := root.gui_get_focus_owner()
	_key(KEY_F1)
	var guide := get_first_node_in_group("field_guide")
	_check(guide and guide.is_ancestor_of(root.gui_get_focus_owner()), "F1 left focus behind the field guide")
	_key(KEY_TAB)
	_check(guide and guide.is_ancestor_of(root.gui_get_focus_owner()), "Tab left the guide")
	_key(KEY_F1)
	_check(not has_group("field_guide") and previous_field.has_focus(), "F1 restores the active setting")
	await _press([B, LEFT, A, RB])
	_check(menu._page == "garage" and _profile.model == "sprint", "garage shoulder shortcut")
	for i in 4:
		if root.gui_get_focus_owner() in menu._swatches:
			break
		await _press([UP])
	await _press([LEFT, A])
	var paint: int = menu._swatches.find(root.gui_get_focus_owner())
	_check(paint >= 0 and paint == _profile.paint, "paint swatch")
	await _press([B])
	_check(menu._page == "home" and _focus() == "Solo", "garage back")


func _tutorial_help() -> void:
	_game._guide()
	await process_frame
	await process_frame
	await _press([UP, A])
	_check(has_group("field_guide"), "open field guide from first lesson")
	await _press([B, RIGHT, A])
	_check(not _game._tutorial and _focus() == "Solo", "skip tutorial after closing the guide")


func _private_entry() -> void:
	var field := LineEdit.new()
	field.secret = true
	field.max_length = 28
	field.placeholder_text = "Private F- key"
	field.text = "F-EXAMPLE"
	_game.get_node("Menu").add_child(field)
	field.grab_focus()
	await _press([A])
	var overlay = _game._gamepad._keyboard
	_check(overlay and overlay._preview.text == "•".repeat(field.text.length()) + "|", "mask existing private key")
	await _press([A])
	_check(overlay._preview.text == "•".repeat(field.text.length() + 1) + "|", "mask new private key input")
	await _press([B])
	_check(field.text == "F-EXAMPLE" and field.has_focus(), "cancel private edit")
	await _press([A, A, START])
	_check(field.text == "F-EXAMPLEA" and field.secret, "confirm private edit")
	field.free()
	_game.get_node("Menu").find_child("Solo", true, false).grab_focus()


func _lobby() -> void:
	root.size = Vector2i(528, 1040)
	await _press([DOWN, A])
	var lobby: Control = _game._lobby
	_check(_focus() == "PlayerName", "online focus")
	# Public room filters use OptionButtons. A normal Button signal does
	# not open a popup. Exercise it here without contacting a server.
	var crews := OptionButton.new()
	crews.add_item("Any crew")
	crews.add_item("Pairs")
	lobby.add_child(crews)
	crews.grab_focus()
	await _press([A])
	_check(crews.get_popup().visible, "A opens a crew filter")
	crews.get_popup().hide()
	crews.queue_free()
	lobby.get_node("%PlayerName").grab_focus()
	await _press([A, A, RIGHT, A, JOY_BUTTON_X, JOY_BUTTON_Y, A, START])
	_check(lobby.get_node("%PlayerName").text == "Ab" and _focus() == "Create", "name entry")
	await _press([DOWN, A, A, B])
	_check(_focus() == "InviteCode" and lobby.get_node("%InviteCode").text.is_empty(), "cancel edit")
	await _press([A, A, A, A, A, A, A, A, START])
	_check(lobby.get_node("%InviteCode").text == "AAAAAA" and _focus() == "Join", "invite entry")
	var session := root.get_node("GameSession")
	session.set_process(false)
	session.state = "in_room"
	session.player_id = 1
	session.host_id = 1
	session.room_code = "ABCDEF"
	session.capacity = 10
	session.players.assign([
		{"id": 1, "name": "Ab", "car": "grt", "paint": 0, "ready": false, "online": true},
		{"id": 2, "name": "Friend", "car": "grt", "paint": 1, "ready": true, "online": true},
	])
	lobby._refresh()
	await process_frame
	await process_frame
	_check(_focus() == "Ready", "focus when joining a room")
	lobby._invite.grab_focus()
	await _press([LEFT, A])
	_check(lobby._page and root.gui_get_focus_owner() == lobby._page.close_button, "listing defaults to Keep private")
	await _press([DOWN])
	_check(_focus() == "ConfirmPublic", "gamepad reaches the sharing action")
	await _press([B])
	_check(not lobby._page and _focus() == "RoomVisibility", "listing cancel returns to visibility")
	_key(KEY_ENTER)
	await process_frame
	_key(KEY_DOWN)
	_check(_focus() == "ConfirmPublic", "keyboard reaches the sharing action")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not lobby._page and _focus() == "RoomVisibility", "keyboard cancels listing")
	await _press([RIGHT])
	_check(_focus() == "Manage", "controller returns to Invite from room visibility")
	session.players[0].ready = true
	lobby._refresh()
	root.gui_release_focus()
	await process_frame
	await process_frame
	_check(_focus() == "StartRace", "host start focus")
	session.mode = "pairs"
	for i in 2:
		session.players[i].team = 1
		session.players[i].controls = [19, 44][i]
	lobby._refresh()
	lobby._crews.grab_focus()
	await _press([A, RIGHT, A, DOWN, A])
	var editor := lobby.get_node("%CrewEditor")
	_check(editor.visible and not editor.get_node("%Save").disabled, "swap crew controls")
	await _press([B])
	_check(not editor.visible and _focus() == "Crews", "return to crew button")
	session.leave_room()
	await _press([B])
	session.set_process(true)
	root.size = Vector2i(1152, 720)


func _race() -> void:
	await _press([A])
	_check(_focus() == "Start", "solo focus")
	await _press([UP, RIGHT])
	_check(_profile.rivals == 1, "skip disabled style selector")
	await _press([DOWN, DOWN, A])
	while _game._opening:
		await process_frame
	var race: Node = _game._race
	await _press([A])
	_check(race._sim.frame.phase == "countdown", "skip the offline flyover")
	var controls := race.get_node("%Controls")
	controls.honk.connect(func(): _horns += 1)
	controls.recover.connect(func(): _recoveries += 1)
	_axis(JOY_AXIS_LEFT_X, 0.1)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.55)
	controls.poll()
	_check(controls.axes.x == 0 and controls.axes.y > 0.48 and controls.axes.y < 0.6, "analog gas")
	_axis(JOY_AXIS_LEFT_X, -0.6)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.7)
	_button(A, true)
	_button(RB, true)
	controls.poll()
	_check(controls.axes.x < -0.45 and controls.axes.y < -0.6, "analog steering and brake")
	_check(controls.rear and controls.drifting, "look back and drift")
	controls.set_actions(Crew.RIGHT | Crew.GAS)
	controls.poll()
	_check(controls.axes.x == 0 and controls.axes.y > 0.48 and not controls.drifting, "gamepad role mask")
	_check(controls.rear, "everyone may look back")
	_button(A, false)
	_button(RB, false)
	await _press([JOY_BUTTON_Y, LB])
	_check(_recoveries == 0 and _horns == 1, "restricted recovery and shared horn")
	controls.set_actions(0)
	_button(A, true)
	_button(JOY_BUTTON_RIGHT_STICK, true)
	controls.poll()
	_check(controls.axes == Vector2.ZERO and not controls.drifting and controls.tune() == 0,
		"navigator inherited a trigger, steering, drift or manual gear")
	_button(JOY_BUTTON_RIGHT_STICK, false)
	_button(A, false)
	controls.set_actions(Crew.ALL)
	var camera: int = _profile.camera
	await _press([JOY_BUTTON_X, JOY_BUTTON_Y, LB])
	_check(camera != _profile.camera and _recoveries == 1 and _horns == 2, "race buttons")
	var horn: Vector2 = controls._areas.horn.get_center()
	controls._pointer(7, horn, true)
	controls._pointer(7, horn, true)
	controls._pointer(7, horn, false)
	_check(_horns == 3, "one horn per touch")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_H
	root.push_input(key, true)
	key.echo = true
	root.push_input(key, true)
	_check(_horns == 4, "one horn per keyboard press")
	_profile.pad.assign("horn", Pad.RT)
	for value in [0., .62, .82, .51, .98, .45, .79]:
		_axis(JOY_AXIS_TRIGGER_RIGHT, value)
	_check(_horns == 5, "squeezing a trigger holds the horn edge")
	_axis(JOY_AXIS_TRIGGER_RIGHT, .15)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .92)
	_check(_horns == 6, "releasing a trigger arms the horn")
	controls.enable(false)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .0)
	controls.enable(true)
	_axis(JOY_AXIS_TRIGGER_RIGHT, .95)
	_check(_horns == 7, "trigger released during pause")
	_axis(JOY_AXIS_TRIGGER_RIGHT, .0)
	_profile.pad.assign("horn", LB)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.85, SECOND)
	_axis(JOY_AXIS_LEFT_X, 0.01)
	controls.poll()
	_check(controls.axes.x == 0 and controls.axes.y > 0.8, "active pad and stick noise")
	_game._gamepad._connected(SECOND, false)
	# A physical pad may still be attached to the machine running the test.
	if _game._gamepad.device >= 0:
		_check(_game._gamepad.device != SECOND, "fallback pad")
		_game._gamepad._select(-1)
	await process_frame
	await process_frame
	_check(race._paused and controls.axes == Vector2.ZERO, "disconnect stops solo driving")
	_game._gamepad._connected(PAD, true)
	await process_frame
	await process_frame
	_check(_focus() == "Resume", "reconnect focus")
	await _press([A, START])
	_check(race._paused, "start pauses")
	await _press([START])
	_check(not race._paused, "start resumes")
	race._driver.finish_ms = 40000
	race._show_results()
	race._physics_process(3.)
	await process_frame
	await process_frame
	_check(_focus() == "Retry", "results focus")
	await _press([A])
	_check(_game._opening or _game._race != race, "rematch")
	while _game._opening:
		await process_frame
	_game._quit_race()
