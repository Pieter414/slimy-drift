extends SceneTree
## Exercise real seats with a noncontiguous grid and a live local Go room.
const Session := preload("res://client/network/game_session.gd")
const Party := preload("res://client/network/local_party.gd")
const Couch := preload("res://client/driving/couch.gd")
const Rules := preload("res://client/game/rules.gd")
var _primary: Session
var _away := Session.new()
var _game: Node
var _party: Party
var _errors: Array[String] = []
var _stage := "boot"


func _initialize() -> void:
	Engine.max_fps = 90
	create_timer(110).timeout.connect(func(): _fail("global timeout at " + _stage))
	_run.call_deferred()


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.share_license = true
	profile.handheld = false
	_primary = root.get_node("GameSession")
	root.add_child(_away)
	_primary.error_received.connect(_errors.append)
	_away.error_received.connect(_errors.append)
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	_game._online_menu()
	var lobby: Control = _game._lobby
	_party = lobby._party
	lobby.get_node("%PlayerName").text = "Dom"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("create room", _primary.is_host):
		return
	var code := _primary.room_code
	_away.join_room("Across town", code, "pip", 2)
	if not await _until("remote driver", func(): return _primary.players.size() == 2 and _away.state == "in_room"):
		return
	profile.handheld = true
	lobby._refresh()
	lobby._show_party()
	var pair := [{}, {"name": "P2", "car": "pip", "paint": 2}]
	if lobby._split.visible or lobby._page or _party.configure([Couch.WASD, Couch.ARROWS], pair):
		_fail("mobile guard")
		return
	profile.handheld = false
	lobby._refresh()
	var single := _primary.options.duplicate()
	_primary.set_options(single.merged({"rounds": 3, "playlist": ["", "seek", ""]}, true))
	if not await _until("private screens in round two", func(): return _primary.cup.rounds == 3):
		return
	if lobby._split.visible or _party.configure([Couch.WASD, Couch.ARROWS], pair):
		_fail("accepted a split guest who would have to leave mid-series")
		return
	_primary.set_options(single)
	if not await _until("return to split play", func(): return _primary.cup.rounds == 1 and lobby._split.visible):
		return
	if _party.configure([Couch.WASD, Couch.WASD], pair):
		_fail("one input assigned twice")
		return
	lobby._split.pressed.emit()
	var editor: Control = lobby._page
	editor._devices.assign([Couch.WASD, Couch.ARROWS])
	editor._names[1].text = "Player two"
	editor._drivers[1].car = "bison"
	editor._drivers[1].paint = 4
	editor.refresh()
	await process_frame
	if editor.get_child(0).size.x > 1152 or editor.get_child(0).size.y > 720:
		_fail("desktop picker bounds")
		return
	editor._apply.pressed.emit()
	if not await _until("second keyboard", func(): return _primary.players.size() == 3 and _party.pending().is_empty()):
		return
	var guest := _party.guests[0]
	var second := guest.player_id
	var guest_button := InputEventJoypadButton.new()
	guest_button.device = 2
	var guest_key := InputEventKey.new()
	guest_key.physical_keycode = KEY_COMMA
	if _party.mic_allowed(guest_button) or _party.mic_allowed(guest_key):
		_fail("guest inputs may trigger P1's microphone")
		return
	if second != 3 or guest.voice_channel != 0 or not _primary.players[0].has("card") or (
		_party.seat(second).name != "Player two" or _party.seat(second).car != "bison"
		or _party.seat(second).paint != 4 or _party.seat(second).has("card")
	):
		_fail("separate identity and privacy")
		return
	lobby._show_vote()
	var ballot: Control = lobby._page
	if not ballot._voter.visible or _primary.local_voters() != [_primary, guest]:
		_fail("local voting seats")
		return
	ballot._random.pressed.emit()
	if not await _until("primary ballot", func(): return ballot._your_vote == "random"):
		return
	ballot._voter.pressed.emit()
	ballot._cards.bali.pressed.emit()
	if not await _until("guest ballot", func(): return ballot._your_vote == "bali" and _party.seat(second).get("vote") == "bali"):
		return
	ballot._voter.pressed.emit()
	if ballot._your_vote != "random" or ballot.get_child(0).size.x > 1152:
		_fail("guest overwrote P1's vote or expanded the ballot")
		return
	ballot._withdraw.pressed.emit()
	if not await _until("guest retains vote", func(): return ballot._your_vote == "" and not ballot._tally.disabled):
		return
	ballot._tally.pressed.emit()
	if not await _until("guest ballot wins", func(): return _primary.track_id == "bali" and _party.seat(second).get("vote", "") == ""):
		return
	_away.leave_room()
	if not await _until("open slot", func(): return _primary.players.size() == 2 and not _away._socket):
		return
	_primary._socket.close(-1)
	if not await _until("handoff", func(): return guest.is_host()):
		return
	if not await _until("P1 resume", func(): return _primary.state == "in_room" and _primary.host_id == second and _primary.is_host()):
		return
	_primary.set_circuit("tide", 2)
	if not await _until("host controls through P2", func(): return _primary.laps == 2 and _party.pending().is_empty()):
		return
	_away.join_room("Across town", code, "pip", 2)
	if not await _until("backfill middle slot", func(): return _away.player_id == 2 and _primary.players.size() == 3 and _party.pending().is_empty()):
		return
	var mods := Rules.DEATH | Rules.DIRECTOR
	_primary.set_options({"bots": 0, "rounds": 1, "level": 1, "mods": mods, "swap": false, "event": "sabotage",
		"start_rules": {"countdown": 1}})
	if not await _until("race setup", func(): return _away.options.mods == mods and _primary.options.mods == mods and _party.pending().is_empty()):
		return
	_primary.begin_loading()
	if not await _until("two seats loading", func(): return _away.players.filter(func(p): return p.get("loading", false)).size() == 2):
		return
	var connected := _party.available
	_party.available = func(): return [Couch.WASD]
	_primary.set_ready(true)
	_party.available = connected
	if not await _until("missing device cancels both loads", func(): return _away.players.all(func(p): return not p.get("loading", false) and not p.ready)):
		return
	_away.set_ready(true)
	lobby.get_node("%Ready").pressed.emit()
	if not await _until("warmup and ready all", func(): return not lobby._start_button.disabled and _party.all_ready()):
		return
	if not _game._stage.complete or _game.get_node("%Loading").visible:
		_fail("ready before warmup")
		return
	lobby._start_button.pressed.emit()
	if not await _until("split race", func(): return _game._race and not _game._opening):
		return
	var race: Node = _game._race
	if not race._hybrid or race._split._views.size() != 2 or race._split._views[1].id != second or (
		race._hybrid.local_states[1].id != second or race._sim.frame.cars.size() != 3
	):
		_fail("guest camera or rumble attached to remote seat")
		return
	var voice := race.get_node("Canvas/Proximity")
	if not await _until("server countdown", func(): return _primary.phase == "countdown"):
		return
	if race._sim.frame.phase != "intro" or voice._allowed():
		_fail("push to talk opened during the extended flyover")
		return
	if not await _until("short lights", func(): return race._sim.frame.phase == "countdown" and voice._allowed()):
		return
	if not await _until("green", func(): return race._sim.frame.phase == "racing" and guest.phase == "racing"):
		return
	var guest_axis := InputEventJoypadMotion.new()
	guest_axis.device = 2
	guest_axis.axis = JOY_AXIS_RIGHT_Y
	guest_axis.axis_value = 1.
	race._radio._input(guest_axis)
	if race._radio._latched or _primary._next_reaction_ms:
		_fail("guest pad sent a public P1 reaction")
		return
	for button in race._radio._buttons:
		if voice._status.get_global_rect().intersects(button.get_global_rect()):
			_fail("Classic reactions and push to talk share a control")
			return
	_press(KEY_UP, true)
	if not await _until("guest throttle", func(): return guest.snapshot.cars[2].throttle > .9 and guest.snapshot.cars[2].vz < -.1):
		return
	_press(KEY_UP, false)
	var horn_seats: Array[int] = []
	_primary.horn_received.connect(horn_seats.append)
	_press(KEY_COMMA, true)
	if not await _until("guest horn", func(): return not horn_seats.is_empty()):
		return
	_press(KEY_COMMA, false)
	var p1: Control = race._split._views[0].dash
	var p2: Control = race._split._views[1].dash
	if not await _until("guest trap cue", func(): return guest.mission_id > 0 and p2._objective().begins_with("Next lap")):
		return
	if _primary.mission_id or p1._objective() != "Honk to set a trap" or race._hybrid.local_states[1].has("_mission"):
		_fail("guest trap entered another tile or the public frame")
		return
	if _primary.snapshot.cars[0].throttle != 0 or _primary.snapshot.cars[1].throttle != 0 or (
		horn_seats != [second] or race._split._views[1].dash.connection.is_empty()
	):
		_fail("controls leaked between devices")
		return
	_away.leave_room()
	var first_seq := _primary.sequence
	guest._socket.close(-1)
	if not await _until("P2 reconnect", func(): return guest.state == "reconnecting"):
		return
	if race._hybrid.blocked_seats(true) != 2 or race._hybrid.blocked_seats(false) != 3:
		_fail("reconnecting seat retained controls or blocked P1")
		return
	if not await _until("P2 rejoin", func(): return guest.state == "in_room" and guest.sequence > 0 and _primary.sequence > first_seq):
		return
	if guest.player_id != second or race != _game._race or race._split._views[1].target != second:
		_fail("resume changed a local camera")
		return
	if not await _until("both director warnings", func(): return p1._incident().contains(" in ") and p1._incident() == p2._incident()):
		return
	if not p2._objective().begins_with("Next lap"):
		_fail("rejoin or Director lost private trap")
		return
	if not await _until("sudden death", func(): return race._results and guest.phase == "results", 46000):
		return
	if _primary.snapshot.cars[2].get("honks", 0) != 1 or _primary.snapshot.cars[0].get("honks", 0) != 0:
		_fail("honks were attributed to the wrong seat")
		return
	_primary.rematch()
	if not await _until("rematch", func(): return _primary.phase == "lobby" and not _game._race and _party.pending().is_empty()):
		return
	if _primary.room_code != code or _party.guests[0] != guest or _party.devices != [Couch.WASD, Couch.ARROWS]:
		_fail("rematch lost local seats")
		return
	# Two virtual pads exercise capacity and disposal on a headless runner.
	_party.available = func(): return [Couch.WASD, Couch.ARROWS, 43, 44]
	var four := [Couch.WASD, Couch.ARROWS, 43, 44]
	var grid := [{}, _party.seat(second), {"name": "P3", "car": "pip", "paint": 1}, {"name": "P4", "car": "grt", "paint": 3}]
	if not _party.configure(four, grid):
		_fail("four-way assignment")
		return
	if not await _until("four seats", func(): return _primary.players.size() == 4 and _party.pending().is_empty()):
		return
	_primary.set_rules("pairs", true)
	if not await _until("no local seats in crew mode", func(): return _primary.mode == "pairs" and _party.guests.is_empty() and _primary.players.size() == 1):
		return
	if _party.configure([Couch.WASD, Couch.ARROWS], pair) or lobby._split.visible:
		_fail("crew mode bypass")
		return
	_primary.set_rules("classic", true)
	if not await _until("return to Classic", func(): return _primary.mode == "classic"):
		return
	_party.configure([Couch.WASD, Couch.ARROWS], pair)
	if not await _until("add guest again", func(): return _primary.players.size() == 2 and _party.pending().is_empty()):
		return
	var final_guest := _party.guests[0]
	_primary.leave_room()
	if not await _until("release all reservations", func(): return _party.guests.is_empty() and not _primary._socket and (not is_instance_valid(final_guest) or not final_guest._socket)):
		return
	_game._back()
	await process_frame
	if _primary.local_party:
		_fail("dangling party")
		return
	print("Hybrid split screen, privacy, camera order, independent input, host transfer, resume, rematch and cleanup passed")
	quit()


func _press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _until(name: String, done: Callable, timeout := 15000) -> bool:
	_stage = name
	var deadline := Time.get_ticks_msec() + timeout
	while _errors.is_empty() and not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not done.call():
		_fail(name)
		return false
	return true


func _fail(where: String) -> void:
	push_error("Hybrid failed at %s. Errors %s" % [where, _errors])
	quit(1)
