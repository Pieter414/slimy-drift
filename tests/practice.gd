extends SceneTree
## Drive, hot join and pit through the same buttons and server as a real room.
const Speech := preload("res://client/audio/speech.gd")
const Session := preload("res://client/network/game_session.gd")
const Plan := preload("res://client/game/blueprint.gd")
var host: Session
var friend := Session.new()
var app: Node
var errors: Array[String] = []


func _check_talk_hold(profile: Node) -> bool:
	var talk: Control = load("res://tests/fixtures/silent_talk.gd").new()
	app._race.get_node("Canvas").add_child(talk)
	talk.setup(app._race)
	talk._active = true
	profile.voice_mode = 2
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = profile.keys.talk
	for modifier in ["ctrl_pressed", "alt_pressed", "meta_pressed"]:
		key.set(modifier, true)
		talk._input(key)
		key.set(modifier, false)
	var valid: bool = talk.starts == 0
	talk._input(key)
	valid = valid and talk.starts == 1
	key.ctrl_pressed = true
	key.pressed = false
	talk._input(key)
	valid = valid and talk._held.is_empty()
	var button := InputEventJoypadButton.new()
	button.device = 23
	button.button_index = JOY_BUTTON_DPAD_UP
	button.pressed = true
	talk._input(button)
	talk._pad_changed(22, false)
	valid = valid and talk.starts == 2 and talk._held == "pad23"
	talk._pad_changed(23, false)
	valid = valid and talk._held.is_empty()
	talk._input(button)
	talk._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	valid = valid and talk.starts == 3 and talk._held.is_empty()
	profile.voice_mode = 1
	talk.free()
	return valid


func _initialize() -> void:
	Engine.max_fps = 100
	create_timer(50.).timeout.connect(func(): _fail("timeout"))
	_run.call_deferred()


func _fail(why: String) -> void:
	push_error("Practice failed at %s %s" % [why, errors])
	quit(1)


func _until(what: String, test: Callable) -> bool:
	var end := Time.get_ticks_msec() + 9000
	while not test.call():
		if Time.get_ticks_msec() > end or errors:
			_fail(what)
			return false
		await process_frame
	return true


func _grid(count: int) -> bool:
	return app._race and app._race.practice and not app._opening and app._race._roster.size() == count


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.tutorial_seen = true
	profile.voice_mode = 1
	profile.share_license = true
	profile.license_title = 3
	host = root.get_node("GameSession")
	root.add_child(friend)
	host.error_received.connect(errors.append)
	friend.error_received.connect(errors.append)
	app = load("res://client/main.tscn").instantiate()
	root.add_child(app)
	app._online_menu()
	var lobby: Control = app._lobby
	lobby.get_node("%PlayerName").text = "Pip"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("create", host.is_host):
		return
	var code := host.room_code
	lobby._plan_cup()
	lobby._page._size(1)
	lobby._page.applied.emit([])
	if not await _until("five random rounds", func(): return host.cup.rounds == 5 and not host.cup.get("schedule", [])):
		return
	profile.career.totals.races += 1
	var completed: int = profile.career.totals.races
	app._recorded_online = true
	app._connection()
	if not await _until("shared license refresh", func(): return host.players[0].card.races == completed):
		return
	var order := ["grove", "tide", "mesa"]
	host.set_options({"rounds": 3, "mods": 0, "bots": 0, "swap": false, "schedule": order})
	if not await _until("plan", func(): return host.track_id == "grove" and host.cup.schedule == order):
		return
	var track := Plan.new().code()
	host.set_circuit(track, 2)
	if not await _until("switch to workshop", func(): return host.track_id == track):
		return
	lobby._practice.pressed.emit()
	if not await _until("practice grid", _grid.bind(1)):
		return
	var original: Node = app._race.circuit
	var local_car: Node = app._race.get_node("Fleet").vehicles[host.player_id]
	friend.join_room("Pip", code, "pip", 2)
	if not await _until("join", func(): return friend.players.size() == 2):
		return
	if not friend.players[0].practice or friend.players[0].card.title != 3 or friend.phase != "lobby":
		_fail("guest sees host practice and member license")
		return
	friend.practice(true)
	if not await _until("hot join", _grid.bind(2)):
		return
	if original != app._race.circuit or app._race._tape or host.phase != "practice" \
			or local_car != app._race.get_node("Fleet").vehicles[host.player_id]:
		_fail("reuse track, no recording")
		return
	var mic: Control = app._race.get_node("Canvas/Proximity")
	if not await _until("listen only", func(): return host.voice_channel == 1):
		return
	if mic._mic or friend.voice_channel:
		_fail("microphone should be off until push to talk")
		return
	var hud: Control = app._race.get_node("%HUD")
	if not hud.practice or hud._notice_center().y + 25 > mic._status.position.y:
		_fail("practice notice overlaps voice")
		return
	var driver: Dictionary = app._race._driver
	for lap in [5, 1]:
		driver.lap = lap
		app._race._events()
		if app._race._lap != lap or hud._notice == "Final lap!":
			_fail("practice lap wrap must keep the ring sounds and skip final lap announcements")
			return
	if not _check_talk_hold(profile):
		_fail("push to talk shortcuts, release, controller unplug or focus loss")
		return
	if not await _until("resume listening", func(): return host.voice_channel == 1):
		return
	friend.set_voice(2)
	var samples := PackedVector2Array()
	for i in 1764:
		samples.append(Vector2.ONE * 0.65 * sin(TAU * i * 440 / 44100))
	var tone := Speech.encode(samples, 53)
	var right := Speech.decode(tone, Speech.stereo(Vector3(6, 0, 1), Vector3.RIGHT))
	if tone.size() != 322 or right.size() != 320 or right[4].y < 0.48 or right[4].x > .15:
		_fail("resample and position")
		return
	friend.send_voice(tone)
	if not await _until("room speech", func(): return friend.player_id in mic._sources):
		return
	var label := "#%d Pip" % friend.player_id
	if host.voice_labels.get(friend.player_id, "") != label:
		_fail("duplicate driver names need distinct speaker and mute labels")
		return
	mic._process(0.0)
	if label not in mic._status.text:
		_fail("speaker caption matches mute label")
		return
	host.toggle_mute(friend.player_id)
	friend.send_voice(Speech.encode(samples, 54))
	await create_timer(.18).timeout
	if not mic._sources.is_empty() or not host.muted(friend.player_id):
		_fail("immediate mute")
		return
	host.toggle_mute(friend.player_id)
	friend.set_voice(0)
	profile.voice_mode = 0
	friend.drive(1., .2, false)
	if not await _until("two cars move independently", func(): return host.snapshot.cars[1].vz < -.05):
		return
	friend.practice(false)
	if not await _until("friend pits", _grid.bind(1)):
		return
	if local_car != app._race.get_node("Fleet").vehicles[host.player_id] or app._race.get_node("%HUD")._labels.size() != 1:
		_fail("practice hot swap should preserve host car and remove guest tag")
		return
	app._race.toggle_pause()
	app._race.get_node("%Panel").leave.emit()
	if not await _until("pit", func(): return not app._race and lobby.visible and host.phase == "lobby"):
		return
	host.set_rules("pairs", false)
	if not await _until("crew ready", func(): return friend.mode == "pairs"):
		return
	friend.practice(true)
	if not await _until("co-driver", func(): return friend.phase == "practice"):
		return
	if friend.control_mask() != 63 or friend.team_id() != friend.player_id:
		_fail("independent practice controls")
		return
	host.set_circuit("tide", 2)
	# Both sockets must acknowledge the new revision before either readies.
	var changed := func():
		return (friend.phase == "lobby" and friend.track_id == "tide"
			and host.track_id == "tide" and host.revision == friend.revision)
	if not await _until("track change", changed):
		return
	host.set_ready(true)
	friend.set_ready(true)
	if not await _until("ready", func(): return host.players.all(func(p): return p.ready)):
		return
	host.start_race()
	if not await _until("race", func(): return friend.phase == "intro" and not friend.snapshot.is_empty()):
		return
	if friend.snapshot.cars.size() != 1 or friend.control_mask() == 63 or friend.sequence or profile.career.totals.races != completed:
		_fail("fresh crew after practice")
		return
	friend.leave_room()
	host.leave_room()
	app.queue_free()
	await process_frame
	print("Proximity, mute, workshop room, championship, license, practice, hot join, pit and fresh crew passed")
	quit()
