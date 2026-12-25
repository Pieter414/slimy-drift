extends SceneTree
## Exercise non-captain UI, readiness, touch input and live role handoff.
const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
var _host: Session
var _partner := Session.new()
var _errors: Array[String] = []
var _horns: Array[int] = []
var _calls := []


func _initialize() -> void:
	create_timer(55.0).timeout.connect(func(): _fail("global timeout"))
	_run.call_deferred()


func _run() -> void:
	_host = root.get_node("GameSession")
	root.add_child(_partner)
	_host.error_received.connect(_errors.append)
	_partner.error_received.connect(_errors.append)
	_host.horn_received.connect(_horns.append)
	_partner.callout_received.connect(func(id, cue): _calls.append([id, cue]))
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.show_fps = true
	profile.touch = 1
	profile.mobile_control = 0
	profile.model = "grt"
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	game._online_menu()
	var lobby: Control = game._lobby
	lobby.get_node("%PlayerName").text = "Steerer"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("create", func(): return _host.is_host()):
		return
	_partner.join_room("Pedals", _host.room_code, "bison", 4)
	if not await _until("join", func(): return _host.players.size() == 2):
		return
	await process_frame
	var fps: Label = game.get_node("Overlay/FPS")
	var header: Rect2 = lobby.get_node("%CourseHeader").get_global_rect()
	if not fps.is_visible_in_tree() or not header.has_point(fps.get_global_rect().get_center()) or fps.position.x <= header.get_center().x:
		_fail("FPS clear of the lobby title")
		return
	var ready: Button = lobby.get_node("%Ready")
	ready.pressed.emit()
	_host.set_rules("pairs", true)
	if not await _until("lobby revision", func(): return _host.mode == "pairs" and _partner.mode == "pairs"):
		return
	lobby._open_crews()
	await process_frame
	if fps.visible:
		_fail("FPS overlaps the crew editor")
		return
	lobby._close_crews()
	await process_frame
	if not fps.visible:
		_fail("FPS missing after closing the crew editor")
		return
	if game._stage or game.get_node("%Loading").visible or _host.players[0].ready:
		_fail("stale ready after mode change")
		return
	_host.set_crew([
		{"id": 1, "team": 2, "controls": Crew.LEFT | Crew.RIGHT | Crew.RECOVER},
		{"id": 2, "team": 2, "controls": Crew.GAS | Crew.BRAKE | Crew.DRIFT},
	])
	if not await _until("captain", func(): return _host.team_id() == 2 and _partner.team_id() == 2):
		return
	if game._selected_car().car != "bison" or game._selected_car().paint != 4:
		_fail("crew car selection")
		return
	# The first convoy captain may have a higher seat number than a teammate.
	_host.set_options(_host.options.merged({"event": "convoy", "bots": 1}, true))
	if not await _until("convoy preview", func(): return _host.options.event == "convoy"):
		return
	if game._selected_car().car != "oleng" or game._selected_car().paint != 4 or _host.players[1].car != "bison":
		_fail("convoy preview must preserve the captain's garage choice")
		return
	_host.set_options(_host.options.merged({"event": "", "bots": 0}, true))
	if not await _until("reset convoy preview", func(): return _host.options.event == "" and game._selected_car().car == "bison"):
		return
	_host.set_options(_host.options.merged({"mods": Rules.BLIND_DRIVER, "start_rules": {"countdown": 5}}, true))
	if not await _until("blind setup", func(): return _host.options.mods == Rules.BLIND_DRIVER and _partner.options.mods == Rules.BLIND_DRIVER):
		return
	ready.pressed.emit()
	_partner.set_ready(true)
	if not await _until("both ready", func(): return not lobby._start_button.disabled):
		return
	lobby._start_button.pressed.emit()
	if not await _until("race", func(): return game._race != null and not game._opening):
		return
	var race: Node = game._race
	var hud := race.get_node("%HUD")
	var controls := race.get_node("%Controls")
	if race._id != 2 or race._driver.id != 2 or race._roster.size() != 1 or race._roster[2].car != "bison":
		_fail("one team car")
		return
	if not hud.shared or not hud.online or hud.actions != 44 or controls.actions != 44:
		_fail("crew role HUD")
		return
	if not await _until("five lights", func(): return race._sim.frame.phase == "countdown" and not race._flight.visible):
		return
	# A long light sequence starts before protocol 8 accepts calls and horns.
	race._honk()
	if _host.phase != "intro" or race._radio.visible or controls._enabled or race._next_horn_ms:
		_fail("controls opened before the room accepted input")
		return
	if not await _until("countdown", func(): return _host.phase == "countdown" and _partner.phase == "countdown" and race._radio.visible and controls._enabled):
		return
	race._radio._send(0)
	if not await _until("first call on the grid", func(): return _calls == [[1, race._radio.WORDS[0]]]):
		return
	_calls.clear()
	_partner.honk()
	if not await _until("team horn and ping", func(): return _horns == [2] and hud.ping_ms >= 0):
		return
	if not await _until("green light", func(): return _host.phase == "racing"):
		return
	var radio: Control = race._radio
	if not radio.is_visible_in_tree() or radio.get_node("Go").get_global_rect().intersects(hud._roles):
		_fail("radio layout")
		return
	# Rebind all ten number keys and the first two fallback letters.
	var original: Dictionary = profile.keys
	var remapped: Dictionary = original.duplicate()
	var slots := remapped.keys()
	for i in slots.size():
		remapped[slots[i]] = radio.SHORTCUTS[i]
	profile.keys = remapped
	radio._layout()
	if radio._keys.size() != 5 or radio._keys.any(func(k): return k in remapped.values()):
		_fail("crew shortcut collision")
		return
	profile.keys = original
	radio._layout()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.index = 3
	touch.position = radio.get_node("Go").get_global_rect().get_center()
	root.push_input(touch, true)
	touch.pressed = false
	root.push_input(touch, true)
	if not await _until("touch cue", func(): return _calls == [[1, "go"]] and radio._banner.visible):
		return
	if controls.drifting or not controls._touches.is_empty():
		_fail("radio consumed by driver controls")
		return
	_partner.callout("right")
	if not await _until("remote cue", func(): return radio._banner.text.contains("RIGHT!")):
		return
	for alert in [true, false]:
		if radio._banner.get_global_rect().intersects(hud._rule_box(alert)):
			_fail("Director or objective covered a direction")
			return
	controls._pointer(0, controls._areas.left.get_center(), true)
	controls._pointer(1, controls._areas.gas.get_center(), true)
	if not await _until("local driver", func(): return _host.snapshot.cars[0].steering < 0):
		return
	if _host.snapshot.cars[0].throttle != 0:
		_fail("unassigned pedal")
		return
	controls._pointer(0, Vector2.ZERO, false)
	_partner._socket.close(-1)
	if not await _until("handoff", func(): return _partner.state == "reconnecting" and hud.actions == Crew.ALL):
		return
	_partner.set_process(false)
	controls._pointer(2, controls._areas.gas.get_center(), true)
	if not await _until("takeover", func(): return _host.snapshot.cars[0].throttle == 1):
		return
	race.toggle_pause()
	var panel := race.get_node("%Panel")
	if panel._crew.get_child_count() != 2 or radio.visible:
		_fail("crew summary")
		return
	_partner.set_process(true)
	if not await _until("rejoin", func(): return _partner.state == "in_room" and hud.actions == 44):
		return
	race.toggle_pause()
	if controls.actions != 44 or controls.axes != Vector2.ZERO:
		_fail("clear held takeover buttons")
		return
	_host._socket.close(-1)
	if not await _until("blind seat reconnecting", func(): return _host.state == "reconnecting"):
		return
	await process_frame
	if controls.actions or not hud.blind() or not hud._blindfold.visible or hud._map.visible or hud.show_mirror:
		_fail("reconnect exposed road or controls")
		return
	if not await _until("blind seat resumed", func(): return _host.state == "in_room" and controls.actions == 44):
		return
	if not hud.blind():
		_fail("blind role lost on resume")
		return
	race.quit_race.emit()
	_partner.leave_room()
	if not await _until("close", func(): return _host._socket == null and _partner._socket == null):
		return
	await process_frame
	print("Shared car scene, captain choice, ping, role HUD and handoff passed")
	quit(0)


func _until(step: String, predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while _errors.is_empty() and not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not predicate.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	push_error("Crew scene failed at %s. Errors %s" % [step, _errors])
	quit(1)
