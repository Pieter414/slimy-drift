extends SceneTree
## Only a validated checkpoint changes the blind driver. Losing a connection
## or recovering the car must leave the current driver's turn intact.
const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Blueprint := preload("res://client/game/blueprint.gd")

var pilot := Session.new()
var navigator: Session
var scout := Session.new()
var seats: Array[Session] = []
var race: Node
var errors := []
var messages := []
var horns := []


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		_fail("use check --group lobby")
		return
	create_timer(60).timeout.connect(func(): _fail("timeout"))
	navigator = root.get_node("GameSession")
	seats.assign([pilot, navigator, scout])
	root.get_node("Profile").persistent = false
	for client in seats:
		if not client.is_inside_tree():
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
	# Keep the first hoop on a flat straight so real input crosses it
	# reliably without timing a turn or ramp against the CI clock.
	var plan := Blueprint.new()
	plan.pins = [
		[0, 12, -132, 0], [40, 12, -180, 0], [128, 12, -152, 0],
		[128, 12, 124, 0], [48, 12, 148, 0], [0, 12, 112, 0],
	]
	var track := plan.code()
	pilot.set_circuit(track, 1)
	if not await _check("course", func(): return seats.all(func(client): return client.track_id == track)):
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
	pilot.horn_received.connect(horns.append)
	pilot.callout_received.connect(func(id, cue): messages.append([id, cue]))
	navigator.callout("left")
	scout.honk()
	if not await _check("guide and horn", func(): return messages == [[2, "left"]] and horns == [3]):
		return
	if not await _verify_turn(pilot, navigator, 0):
		return
	# View the same car through the next driver's real HUD. Scripted socket
	# inputs replace polling the keyboard, not room or snapshot signals.
	race = load("res://client/driving/race.tscn").instantiate()
	race.online = true
	root.add_child(race)
	race.set_physics_process(false)
	var hud := race.get_node("%HUD")
	var controls := race.get_node("%Controls")
	await process_frame
	if hud.blind() or not hud._map.visible or controls.actions:
		_fail("navigator view before checkpoint")
		return
	hud.show_mirror = true
	pilot.reset_car()
	if not await _check("reset before start", func(): return pilot.snapshot.cars[0].recoveries == 1):
		return
	pilot.snapshot_received.connect(_drive_straight)
	if not await _check("first checkpoint", func(): return seats.all(func(c): return c.snapshot.cars[0].checkpoint == 1)):
		return
	pilot.snapshot_received.disconnect(_drive_straight)
	if seats.any(func(c): return c.snapshot.cars[0].held != 0):
		_fail("held throttle crossed the checkpoint")
		return
	await process_frame
	if not hud.blind() or hud.show_mirror or hud._map.visible or controls.actions != Crew.ALL or race._sim._mask != Crew.ALL:
		_fail("checkpoint blindfold, map, mirror and inputs")
		return
	if not await _verify_turn(navigator, pilot, 1):
		return
	if not hud.blind() or controls.actions != Crew.ALL:
		_fail("driver view on resume")
		return
	race.free()
	for client in seats:
		client.leave_room()
	if not await _check("leave", func(): return seats.all(func(client): return client._socket == null)):
		return
	print("Blind pairs and trios, checkpoint handoff, navigator cues, input ownership, weather and reconnect passed")
	quit()


func _drive_straight(_frame: Dictionary) -> void:
	if pilot.control_mask():
		pilot.drive(1.0, 0.0, false)


func _roles_match(driver: Session) -> bool:
	for client in seats:
		if (client.team_id() != pilot.player_id or client.blind_driver() != driver.player_id
			or client.control_mask() != (Crew.ALL if client == driver else 0)
			or client.snapshot.cars.size() != 1 or client.snapshot.cars[0].id != pilot.player_id):
			return false
	return true


func _verify_turn(driver: Session, guide: Session, recoveries: int) -> bool:
	if not _roles_match(driver):
		_fail("roles for driver %d" % driver.player_id)
		return false
	# Bypass the navigator's UI, even when the navigator used to drive.
	# The input acknowledgement also confirms the earlier reset was processed.
	guide._send({"type": "reset"})
	guide.sequence += 1
	guide._send({"type": "input", "seq": guide.sequence, "throttle": -1, "steer": 1, "handbrake": true})
	driver.drive(1.0, -0.4, false)
	if not await _check("input acknowledgements", func(): return (
		driver.snapshot.acks[guide.player_id - 1] == guide.sequence
		and driver.snapshot.acks[driver.player_id - 1] == driver.sequence)):
		return false
	var car: Dictionary = driver.snapshot.cars[0]
	if car.handbrake or car.recoveries != recoveries or car.throttle != 1.0 or car.steering != -0.4:
		_fail("server permissions for driver %d" % driver.player_id)
		return false
	var index := driver.player_id - 1
	var tick := int(driver.snapshot.tick)
	driver._socket.close(-1)
	if not await _check("drop", func(): return driver.state == "reconnecting" and not guide.players[index].online):
		return false
	driver.set_process(false)
	if driver == navigator and (not race.get_node("%HUD").blind() or race.get_node("%Controls").actions):
		_fail("blindfold must stay on while disconnected")
		return false
	if not await _check("neutral on loss", func(): return guide.snapshot.cars[0].throttle == 0.0 and guide.snapshot.cars[0].steering == 0.0):
		return false
	if guide.control_mask() or scout.control_mask() or guide.blind_driver() != driver.player_id:
		_fail("navigator gained driving actions")
		return false
	driver.set_process(true)
	if not await _check("resume", func(): return driver.state == "in_room" and driver.snapshot.tick > tick and guide.players[index].online):
		return false
	if not _roles_match(driver) or driver.mode != "guided3" or driver.options.mods != Rules.WEATHER or driver.snapshot.phase != "racing":
		_fail("resume restored wrong role or weather clock")
		return false
	return true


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
