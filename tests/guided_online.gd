extends SceneTree
## Navigators cannot take the wheel, even after the driver drops.
const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")

var pilot := Session.new()
var navigator := Session.new()
var scout := Session.new()
var seats := [pilot, navigator, scout]
var errors := []
var messages := []
var horns := []


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _run() -> void:
	create_timer(45).timeout.connect(func(): _fail("timeout"))
	for client in seats:
		root.add_child(client)
		client.error_received.connect(errors.append)
	pilot.create_room("Pilot")
	if not await _check("create", func(): return pilot.players.size() == 1):
		return
	navigator.join_room("Guide", pilot.room_code)
	if not await _check("join", func(): return pilot.players.size() == 2):
		return
	pilot.set_rules("guided", false)
	if not await _check("pair", func(): return pilot.control_mask() == Crew.ALL and navigator.mode == "guided" and not navigator.control_mask()):
		return
	scout.join_room("Scout", pilot.room_code)
	if not await _check("third seat", func(): return pilot.players.size() == 3):
		return
	pilot.set_rules("guided3", false)
	if not await _check("trio", func(): return seats.all(func(client): return client.mode == "guided3" and client.team_id() == pilot.player_id)):
		return
	var draft := pilot.options.duplicate()
	draft.mods = Rules.WEATHER
	pilot.set_options(draft)
	if not await _check("weather", func(): return seats.all(func(client): return client.options.mods == draft.mods)):
		return
	for client in seats:
		client.set_ready(true)
	if not await _check("ready", func(): return pilot.players.all(func(p): return p.ready)):
		return
	pilot.start_race()
	if not await _check("race", func(): return seats.all(func(client): return client.snapshot.get("phase") == "racing")):
		return
	if pilot.control_mask() != Crew.ALL or navigator.control_mask() or scout.control_mask():
		_fail("seat isolation")
		return
	pilot.horn_received.connect(horns.append)
	pilot.callout_received.connect(func(id, cue): messages.append([id, cue]))
	navigator.callout("left")
	scout.honk()
	# Bypass the navigator's UI on purpose. The server must enforce the role.
	navigator._send({"type":"input","seq":1,"throttle":-1,"steer":1,"handbrake":true})
	navigator._send({"type":"reset"})
	pilot.drive(1.0, -0.4, false)
	if not await _check("guide, horn and drive", func(): return messages == [[2, "left"]] and horns == [3] and pilot.snapshot.cars[0].steering == -0.4):
		return
	var car: Dictionary = pilot.snapshot.cars[0]
	if car.handbrake or car.recoveries or car.throttle != 1.0 or pilot.snapshot.cars.size() != 1:
		_fail("server permissions")
		return
	pilot._socket.close(-1)
	if not await _check("drop", func(): return pilot.state == "reconnecting" and not navigator.players[0].online):
		return
	pilot.set_process(false)
	if not await _check("no transfer", func(): return navigator.snapshot.cars[0].throttle == 0.0 and navigator.snapshot.cars[0].steering == 0.0):
		return
	if navigator.control_mask() or scout.control_mask():
		_fail("navigator gained driving actions")
		return
	pilot.set_process(true)
	if not await _check("resume", func(): return pilot.control_mask() == Crew.ALL and pilot.snapshot.get("phase") == "racing" and navigator.players[0].online):
		return
	if pilot.mode != "guided3" or pilot.options.mods != draft.mods or pilot.snapshot.tick <= 0 or scout.control_mask() or navigator.control_mask():
		_fail("resume restored wrong role or weather clock")
		return
	for client in seats:
		client.leave_room()
	if not await _check("leave", func(): return seats.all(func(client): return client._socket == null)):
		return
	print("Blind pairs and trios, navigator cues, issued inputs, weather and driver reconnect passed")
	quit()


func _check(stage: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 14_000
	while errors.is_empty() and not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not errors.is_empty() or not condition.call():
		_fail(stage)
		return false
	return true


func _fail(stage: String) -> void:
	push_error("Guided race failed at %s, errors %s" % [stage, errors])
	quit(1)
