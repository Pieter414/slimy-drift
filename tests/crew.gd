extends SceneTree
## Deterministic role allocation, input filtering and shared-car reconciliation.
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Race := preload("res://client/driving/online_race.gd")
const Session := preload("res://client/network/game_session.gd")


class Link extends Session:
	var sent: Array[Dictionary] = []

	func _send(message: Dictionary) -> void:
		sent.append(message)


var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(3.0).timeout.connect(func(): quit(1))
	_groups()
	_roles()
	_commands()
	_radio()
	_conflicts()
	_prediction()
	if not _failed:
		print("Crew roles, handoffs and shared prediction passed")
	quit(1 if _failed else 0)


func _groups() -> void:
	for mode in Crew.MODES:
		var limit := 10 if mode == "classic" else 20
		_check(Crew.capacity(mode) == limit and Crew.sizes(mode, limit + 1).is_empty(), mode + " capacity")
		for count in range(1, limit + 1):
			var seats := []
			for size in Crew.sizes(mode, count):
				var captain := seats.size() + 1
				var masks: Array = [[], [63], [19, 44], [33, 12, 18]][size]
				if Crew.guided(mode):
					masks = [63, 0, 0].slice(0, size)
				for mask in masks:
					seats.append({"id": seats.size() + 1, "team": captain, "controls": mask})
			_check(seats.size() == count and Crew.valid(mode, seats), "%s with %d seats" % [mode, count])
	_check(Crew.sizes("pairs", 6) == [2, 2, 2] and Crew.sizes("trios", 6) == [3, 3], "Six seats")
	_check(Crew.sizes("pairs", 8) == [2, 2, 2, 2] and Crew.sizes("trios", 8) == [2, 3, 3], "Eight seats")
	_check(Crew.sizes("pairs", 19) == [2, 2, 2, 2, 2, 2, 2, 2, 3], "Odd pairs use a final trio")
	_check(Crew.sizes("trios", 20) == [2, 3, 3, 3, 3, 3, 3], "Twenty seats in trios")
	var pair := [{"id": 2, "team": 6, "controls": 38}, {"id": 6, "team": 6, "controls": 25}]
	_check(Crew.valid("pairs", pair) and not Crew.valid("classic", pair), "Sparse pair")
	for split in [[38, 38], [1, 62], [0, 63], [37, 24]]:
		var invalid := pair.duplicate(true)
		invalid[0].controls = split[0]
		invalid[1].controls = split[1]
		_check(not Crew.valid("pairs", invalid), "Overlapping, uneven or incomplete controls")
	pair[1].team = 2
	_check(not Crew.valid("pairs", pair), "Captain must drive its own car")
	var classic := [{"id": 8, "name": "Solo", "online": true}]
	_check(Crew.team_id(classic, 8) == 8 and Crew.effective(classic, 8) == Crew.ALL, "Solo defaults")


func _roles() -> void:
	var seats := [
		{"id": 8, "team": 8, "controls": 33, "online": false, "name": "C", "car": "comet", "paint": 5},
		{"id": 5, "team": 8, "controls": 12, "online": true, "name": "B"},
		{"id": 1, "team": 8, "controls": 18, "online": true, "name": "A"},
	]
	var cars := Crew.cars(seats)
	_check(cars.size() == 1 and cars[0].members == [1, 5, 8], "One car, stable seat order")
	_check(cars[0].id == 8 and cars[0].name == "A + B + C" and cars[0].online, "Car identity")
	_check(Crew.display_names(cars, true)[8] == "A+B+C", "Show all three drivers above a shared car")
	var labels := Crew.display_names(Crew.cars([
		{"id": 2, "team": 2, "online": true, "name": "Cherrypie"},
		{"id": 7, "team": 2, "online": true, "name": "Oliver"},
		{"id": 19, "team": 19, "online": true, "name": "Cherrybomb"},
		{"id": 20, "team": 19, "online": false, "name": "Olive"},
		{"id": 4, "team": 4, "online": true, "name": "A + B"},
	]), true)
	_check(labels[2] == "#2 Cherr+Olive" and labels[19] == "#19 Cherr+Olive", "Stable short crew names")
	_check(labels[4] == "A + B", "Keep a driver's own plus sign")
	var literal := Crew.distinct_names({1: "Pip", 2: "Pip", 3: "#1 Pip"})
	_check(literal[1] == "#1 Pip" and literal[2] == "#2 Pip" and literal[3] == "#3 #1 Pip",
		"An entered name cannot imitate the seat prefix")
	_check(cars[0].car == "comet" and cars[0].paint == 5 and not seats[0].online, "Captain cosmetics")
	_check(Crew.effective(seats, 8) == 0 and Crew.effective(seats, 1) == 19, "First missing bit")
	_check(Crew.effective(seats, 5) == 44, "Second missing bit")
	seats[1].online = false
	_check(Crew.effective(seats, 1) == Crew.ALL, "Last online teammate")
	for p in seats:
		p.online = true
	for p in seats:
		_check(Crew.effective(seats, p.id) == p.controls, "Restore original assignment")


func _conflicts() -> void:
	var own := Vector2(-0.25, -0.4)
	var previous := Vector2(0.55, 0.8)
	var held := Crew.GAS | Crew.BRAKE | Crew.LEFT | Crew.RIGHT
	var peer := Crew.partner_axes(Crew.LEFT | Crew.BRAKE, held, Vector2(0, -0.4), previous)
	_check(peer == previous, "Preserve known partner analog input through cancellation")
	_check(Crew.merge(own, peer) == Vector2(0, -0.4), "Brake wins, unequal opposing turns cancel")
	_check(Crew.merge(Vector2.ZERO, peer) == previous, "Releasing local controls reveals partner input")
	_check(Crew.partner_axes(0, held, Vector2(0, -0.4), previous) == Vector2(0, -0.4),
		"Conflicts between two remote partners remain resolved")
	_check(Crew.partner_axes(38, 0, Vector2.ZERO, previous) == Vector2.ZERO, "No phantom held input")


func _commands() -> void:
	var session := Link.new()
	var room := _room()
	room.phase = "lobby"
	session._receive({"v": Session.Protocol.VERSION, "type": "welcome", "id": 2, "token": "test"})
	session._receive(room)
	session.set_rules("trios", false)
	session.set_crew(room.players)
	session.set_ready(true)
	_check(session.sent[0] == {"type": "rules", "mode": "trios", "adaptive": false, "revision": 5},
		"Use confirmed revision on rule edits")
	_check(session.sent[1].assignments[0] == {"id": 2, "team": 6, "controls": 38},
		"Crew command strips unrelated seat data")
	_check(session.sent[1].revision == 5 and session.sent[2].revision == 5, "Crew and ready revision")
	room.host = 6
	session._receive(room)
	session.set_rules("classic", true)
	session.set_crew(room.players)
	_check(session.sent.size() == 3, "No host-only commands after host migration")
	session.leave_room()
	_check(session.mode == "classic" and session.revision == 0 and session.control_mask() == 0, "Leave")
	session._receive({"v": Session.Protocol.VERSION, "type": "welcome", "id": 6, "token": "test"})
	session._receive(_room())
	session.reset_car()
	_check(session.sent.size() == 3, "Captain cannot use teammate's recovery action")
	session.free()


func _radio() -> void:
	var profile := root.get_node("Profile")
	profile.touch = 2
	var session := Link.new()
	session._receive({"v": Session.Protocol.VERSION, "type": "welcome", "id": 2, "token": "test"})
	session._receive(_room())
	var radio = load("res://client/ui/crew_radio.gd").new()
	root.add_child(radio)
	radio.setup(session)
	var driver := {"swap_tick": 800, "finish_ms": 0}
	var frame := {"phase": "racing", "tick": 620}
	radio.update_driver(driver, frame, true)
	_check(radio.visible and radio._swap.visible and radio._swap.text.contains(Crew.label(25))
		and radio._swap_count == 3, "Preview partner's controls three seconds before the handoff")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_2
	root.push_input(key, true)
	root.push_input(key, true)
	_check(session.sent == [{"type": "call", "cue": "go"}], "Keyboard callout and cooldown")
	session._next_call_ms = 0
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = -0.98
	root.push_input(stick, true)
	session._next_call_ms = 0
	root.push_input(stick, true)
	_check(session.sent.size() == 2 and session.sent.back().cue == "left", "One call per stick flick")
	var direction: Sprite2D = radio.get_node("Go/Direction")
	_check(direction.is_visible_in_tree() and direction.texture and is_equal_approx(direction.rotation, -PI / 2),
		"Right stick prompt uses a bundled arrow on Web")
	profile.touch = 1
	profile.keys.gas = KEY_2
	radio._layout()
	_check(not direction.visible, "Touch controls hide the stick prompt")
	root.push_input(key, true)
	_check(session.sent.size() == 2, "Skip rebound keyboard controls")
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	finger.position = radio.get_node("Brake").get_global_rect().get_center()
	root.push_input(finger, true)
	_check(session.sent.size() == 3 and session.sent.back().cue == "brake", "Touch callout")
	session._receive({"v": Session.Protocol.VERSION, "type": "call", "id": 6, "cue": "right"})
	_check(radio._banner.visible and radio._banner.text.contains("RIGHT!"), "Show private crew callouts")
	session._receive(_room(false))
	frame.tick = 745
	radio.update_driver(driver, frame, true)
	_check(radio._swap.text.contains("all controls") and radio._swap_count == 1, "Swap after disconnect")
	driver.finish_ms = 10
	radio.update_driver(driver, frame, true)
	_check(not radio.visible and not radio._banner.visible, "Finish hides calls")
	radio.update_local(driver, frame, true, ["P1 Gas", "P2 Left"])
	_check(radio._swap.visible and not radio.get_node("Go").visible, "Local swap has no online cues")
	frame.tick = 800
	radio.update_local(driver, frame, true, ["P1 Gas", "P2 Left"])
	_check(not radio.visible, "Swap countdown ends on schedule")
	radio.free()
	session.free()


func _room(online := true) -> Dictionary:
	return {
		"v": Session.Protocol.VERSION, "type": "room", "phase": "racing", "code": "ABC234",
		"mode": "pairs", "adaptive": true, "revision": 5, "host": 2, "track": "tide", "laps": 1,
		"bots": 0, "round": 1, "rounds": 1, "mods": 0, "swap": false,
		"capacity": 8, "players": [
			{"id": 2, "team": 6, "controls": 38, "ready": true, "online": true,
				"name": "Left", "car": "comet", "paint": 1},
			{"id": 6, "team": 6, "controls": 25, "ready": true, "online": online,
				"name": "Right", "car": "bison", "paint": 6},
		],
	}


func _packet(tick: int, ack: int) -> Dictionary:
	var car := Drive.grid(Data.tracks.tide.path, 1, Data.tracks.tide)
	car.id = 6
	car.seq = 111
	car.merge({"throttle": 0.75, "steering": 0.5, "handbrake": true, "assist": 0.6, "held": 25})
	var acks := []
	acks.resize(Crew.MAX_PLAYERS)
	acks.fill(0)
	acks[1] = ack
	acks[5] = car.seq
	return {"v": Session.Protocol.VERSION, "type": "race", "phase": "racing", "tick": tick,
		"cars": [car], "acks": acks, "remaining_ms": 60000, "time_ms": 1000}


func _prediction() -> void:
	var session := Link.new()
	session._receive({"v": Session.Protocol.VERSION, "type": "welcome", "id": 2, "token": "test"})
	session._receive(_room())
	session._receive(_packet(240, 0))
	var race := Race.new(session)
	_check(race.players.size() == 1 and race._local_id == 6, "Noncaptain drives shared car")
	_check(race._local_model.speed > Data.cars.bison.speed, "Use captain model and authoritative assist")
	race.step(Vector2(1, 1), true)
	var input: Dictionary = session.sent.back()
	_check(input.steer == 0 and input.throttle == 0 and not input.handbrake, "Filter before send")
	_check(race._pending[0].axes == Vector2.ZERO and not race._pending[0].drift, "Filter before replay")
	_check(race._predicted.steer > 0 and race._partner_drift and race._partner_axes.y == 0.75,
		"Simulate partner inputs")
	session._receive(_packet(243, 0))
	_check(race._pending.size() == 1 and race._held.is_empty(), "Ignore captain's ACK for this seat")
	session._receive(_packet(246, 1))
	_check(race._pending.is_empty() and race._held.seq == 1, "Apply own ACK for noncaptain")
	session._receive(_room(false))
	race.step(Vector2(1, 1), true)
	_check(race.players[0].online and race._mask == Crew.ALL, "Captain leaves car online")
	_check(session.sent.back().handbrake and session.sent.back().throttle == 1, "Take over controls")
	session._receive(_room())
	race.step(Vector2(1, 1), true)
	_check(race._mask == 38 and race._pending.size() == 1 and race._pending[0].axes == Vector2.ZERO,
		"Do not replay takeover inputs after resume")
	session.drive(1.0, 1.0, true)
	_check(session.sent.back().steer == 0 and session.sent.back().throttle == 0, "Guard direct sends")
	session.reset_car()
	_check(session.sent.back().type == "reset", "Recovery seat may reset")
	var bad := _packet(249, 1)
	bad.cars[0].id = 2
	bad.cars[0].seq = 1
	session._receive(bad)
	_check(session.state == "idle", "Reject snapshot keyed by member rather than captain")
	session.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
