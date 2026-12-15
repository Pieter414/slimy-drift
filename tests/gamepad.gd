extends SceneTree
## Synthetic Godot joypad events. No connected hardware or network required.
const Crew := preload("res://client/game/crew.gd")
const Couch := preload("res://client/driving/couch.gd")
const PadRumble := preload("res://client/driving/pad_rumble.gd")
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


func _menus() -> void:
	var menu := _game.get_node("Menu")
	_axis(JOY_AXIS_LEFT_Y, 0.92)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await process_frame
	_check(_focus() == "Online", "stick navigation")
	_button(DOWN, true)
	_game._gamepad.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_game._gamepad._direction == -1, "focus loss stops held navigation")
	_game._gamepad.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_button(DOWN, false)
	await _press([UP])
	_check(_focus() == "Online", "navigation resumes after switching windows")
	await _press([DOWN, RIGHT, A, RB, RB, DOWN])
	_check(_focus() == "deadzone", "controls tab")
	var previous: int = _profile.deadzone
	await _press([RIGHT, DOWN])
	_check(_profile.deadzone == previous + 1 and _focus() == "rumble", "slider adjustment")
	var intensity: int = _profile.rumble
	await _press([LEFT, DOWN])
	_check(_profile.rumble == intensity - 1 and _focus() == "gas", "vibration slider")
	await _press([A, B])
	_check(_game._options and _game._options._rebinding.is_empty(), "cancel keyboard rebinding")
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


func _lobby() -> void:
	root.size = Vector2i(528, 1040)
	await _press([DOWN, A])
	var lobby: Control = _game._lobby
	_check(_focus() == "PlayerName", "online focus")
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
	session.players.assign([
		{"id": 1, "name": "Ab", "car": "grt", "paint": 0, "ready": false, "online": true},
		{"id": 2, "name": "Friend", "car": "grt", "paint": 1, "ready": true, "online": true},
	])
	lobby._refresh()
	await process_frame
	await process_frame
	_check(_focus() == "Ready", "focus when joining a room")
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
	await process_frame
	await process_frame
	_check(_focus() == "Retry", "results focus")
	await _press([A])
	_check(_game._opening or _game._race != race, "rematch")
	while _game._opening:
		await process_frame
	_game._quit_race()
