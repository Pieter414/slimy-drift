extends SceneTree
## Offline checks. Run with godot --headless --path . --script res://tests/network.gd

const Session := preload("res://client/network/game_session.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Rules := preload("res://client/game/rules.gd")


class RecordingSession extends Session:
	var sent: Array[Dictionary] = []

	func _send(message: Dictionary) -> void:
		sent.append(message)


var _failed := false
var _client := Session.new()
var _errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(3.0).timeout.connect(func(): quit(1))
	root.add_child(_client)
	_client.error_received.connect(_errors.append)
	_test_endpoints()
	_test_messages()
	_test_full_grid()
	_test_options()
	_test_spectator()
	_test_finish_and_rematch()
	_test_horn()
	_test_rate_limit()
	_test_ping()
	_test_retries()
	_test_watchdog()
	_test_car_choice()
	_test_crew_menu()
	if not _failed:
		print("Offline network checks passed")
	quit(1 if _failed else 0)


func _test_endpoints() -> void:
	var secure := "wss://play.example.org/ws"
	_check(Endpoint.native_url("", true) == Endpoint.LOCAL_URL, "Debug local default")
	_check(Endpoint.native_url(secure, false) == secure, "Release WSS endpoint")
	_check(Endpoint.from_field("localhost", false) == Endpoint.LOCAL_URL, "Explicit local server")
	_check(Endpoint.from_field("play.example.org", false) == secure, "Short host name")
	_check(Endpoint.from_field("wss://play.example.org/", false) == secure, "Default socket path")
	for url in [
		"", "ws://remote.host/ws", "https://game/ws", "wss:///ws", secure + "?key=x",
		"ws://127.0.0.1.example.org:8787/ws", "wss://host:no/ws", "wss://host:99999/ws",
		"wss://user@host/ws", "wss://bad host/ws", "wss://host/\nws",
	]:
		_check(Endpoint.native_url(url, false).is_empty(), "Unsafe or missing release URL")
	_check(Endpoint.web_url("https:", "play.example.org", false) == secure, "Web same origin")
	for host in ["localhost:8080", "127.0.0.1", "[::1]:8000"]:
		_check(Endpoint.web_url("http:", host, false) == "ws://" + host + "/ws", "Web loopback")
	for host in ["play.example.org", "localhost.example.org", "127.0.0.1.example.org"]:
		_check(Endpoint.web_url("http:", host, false).is_empty(), "Insecure public Web origin")


func _test_messages() -> void:
	for bad in [
		null, [], {}, {"v": "4", "type": "welcome"}, {"v": 3, "type": "room"},
		{"v": Protocol.VERSION, "type": "unknown"}, {"v": Protocol.VERSION, "type": "wave", "id": 1},
		{"v": Protocol.VERSION, "type": "welcome", "id": 1.5, "token": "test"},
		{"v": Protocol.VERSION, "type": "welcome", "id": 1}, _room(),
	]:
		_errors.clear()
		_client.state = "connecting"
		_client._receive(bad)
		_check(_client.state == "idle" and _errors.size() == 1, "Invalid frame or frame order")

	var room := _room()
	room.players.append(room.players[0].duplicate())
	_check(not Protocol.valid_room(room, 1), "Duplicate player IDs from JSON")
	room.players[1].id = 3.0
	_check(not Protocol.valid_room(room, 1), "Seat beyond room capacity")
	room.players[1].id = 2.0
	room.players[1].team = 2.0
	room.players[0].online = false
	_check(not Protocol.valid_room(room, 1), "Offline local seat")
	room.players[0].online = true
	room.players[1].ready = "true"
	_check(not Protocol.valid_room(room, 1), "Invalid ready value")
	room.players[1].ready = false
	room.players[1].loading = "false"
	_check(not Protocol.valid_room(room, 1), "Malformed loading status")
	room.players[1].loading = true
	_check(Protocol.valid_room(room, 1), "Unready seat warming a circuit")
	for field in ["ready", "practice", "online"]:
		room.players[1][field] = field != "online"
		_check(not Protocol.valid_room(room, 1), "Seat combining loading with " + field)
		room.players[1][field] = field == "online"
	room.phase = "intro"
	_check(not Protocol.valid_room(room, 1), "Loading status after the race starts")
	for phase in ["intro", "countdown", "racing", "results"]:
		_check(Protocol.valid_snapshot(_frame(phase)), "Valid v7 snapshot for " + phase)
	for field in ["mode", "revision", "adaptive", "bots", "round", "rounds", "mods", "swap"]:
		room = _room()
		room.erase(field)
		_check(not Protocol.valid_room(room, 1), "Missing room field " + field)
	for field in ["team", "controls"]:
		room = _room()
		room.players[0].erase(field)
		_check(not Protocol.valid_room(room, 1), "Missing seat field " + field)
	for field in ["held", "handbrake", "assist", "throttle", "steering", "recoveries", "finish_ms"]:
		var bad := _frame("racing")
		bad.cars[0].erase(field)
		_check(not Protocol.valid_snapshot(bad), "Missing control field " + field)
	for value in [null, [0], [1, 0, 0, 0, 0, 0, 0, 0], [0, 0.25, 0, 0, 0, 0, 0, 0]]:
		var bad := _frame("racing")
		bad.acks = value
		_check(not Protocol.valid_snapshot(bad), "Malformed per-seat acknowledgements")
	for value in [0.5, 2147483648, -1, 7, "zero"]:
		var bad := _frame("racing")
		bad.acks[0] = value
		_check(not Protocol.valid_snapshot(bad), "Invalid or unmatched seat acknowledgment")
	for value in [0.5, -1, "none"]:
		var bad := _frame("racing")
		bad.cars[0].recoveries = value
		_check(not Protocol.valid_snapshot(bad), "Invalid recovery count")
	var report := _frame("results")
	report.cars[0].finish_ms = 0
	_check(not Protocol.valid_snapshot(report), "Final scoreboard has no unfinished cars")
	var early := _frame("intro")
	early.phase = "countdown"
	_check(not Protocol.valid_snapshot(early), "Do not skip the six-second flyover")
	for field in ["held", "handbrake", "assist", "throttle", "steering"]:
		var bad := _frame("racing")
		bad.cars[0][field] = 32
		_check(not Protocol.valid_snapshot(bad), "Control range " + field)
	for field in ["handbrake", "throttle", "steering"]:
		var bad := _frame("racing")
		bad.cars[0][field] = true if field == "handbrake" else 0.5
		_check(not Protocol.valid_snapshot(bad), "Conflicting held buttons " + field)
	_admit(_client, "racing")
	var spoofed := _frame("racing")
	spoofed.acks[1] = 2
	_client._receive(spoofed)
	_check(_client.state == "idle", "Acknowledgement for absent seat")


func _test_full_grid() -> void:
	var client := RecordingSession.new()
	var errors: Array[String] = []
	client.error_received.connect(errors.append)
	var room := _room()
	room.capacity = 20
	room.mode = "pairs"
	room.host = 20
	var driver: Dictionary = room.players.pop_back()
	var frame := _frame("racing")
	var car: Dictionary = frame.cars.pop_back()
	for i in 20:
		var p := driver.duplicate()
		p.id = i + 1
		p.team = i + 2 - (i % 2)
		p.controls = 19 if i % 2 == 0 else 44
		p.paint = 8
		room.players.append(p)
		frame.acks[i] = p.id
		if p.id == p.team:
			var c := car.duplicate()
			c.id = p.id
			c.place = frame.cars.size() + 1
			c.seq = p.id
			frame.cars.append(c)
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 20, "token": "test"})
	client._receive(JSON.parse_string(JSON.stringify(room)))
	_check(client.capacity == 20 and client.team_id(19) == 20 and client.is_host(), "Twenty seats")
	client.set_rules("classic", true)
	_check(client.sent.is_empty() and errors == [Protocol.ERROR_MESSAGES.too_many_players],
		"Do not evict players on an invalid mode change")
	room.phase = "racing"
	client._receive(room)
	client._receive(JSON.parse_string(JSON.stringify(frame)))
	_check(client.state == "in_room" and client.snapshot.cars.size() == 10
		and client.snapshot.acks[19] == 20, "Full room has ten cars and twenty independent inputs")
	var overfull := frame.duplicate(true)
	car.place = 11
	car.seq = 1
	overfull.cars.append(car)
	_check(not Protocol.valid_snapshot(overfull), "Reject an eleventh car")
	frame.cars[0].place = 10
	_check(not Protocol.valid_snapshot(frame), "Reject duplicate standings")
	room.mode = "classic"
	room.players = [room.players.back()]
	room.players[0].controls = 63
	_check(not Protocol.valid_room(room, 20), "Reject Classic capacity greater than ten")
	room.capacity = 10
	_check(Protocol.valid_room(room, 20), "Classic keeps high seat IDs after other players leave")
	room.players[0].paint = 9
	_check(not Protocol.valid_room(room, 20), "Reject a paint outside the palette")
	client.free()


func _test_options() -> void:
	var client := RecordingSession.new()
	_admit(client)
	var draft := {"bots": 9, "rounds": 3, "mods": 255, "swap": true, "level": 2, "event": "wrong_way"}
	var errors := []
	client.error_received.connect(errors.append)
	client.set_options(draft)
	_check(client.sent.is_empty() and errors == [Protocol.ERROR_MESSAGES.invalid_options], "Classic cannot rotate crew controls")
	var room := _room()
	room.mode = "pairs"
	client._receive(room.duplicate(true))
	errors.clear()
	client.set_options(draft.merged({"mods": Rules.MAX_MODS}, true))
	_check(client.sent.is_empty() and errors == [Protocol.ERROR_MESSAGES.invalid_options], "No Brakes cannot disable a crew's controls")
	client.set_options(draft)
	client.vote("random")
	client.vote("bogus")
	client.tally()
	client.restart_cup()
	_check(client.sent == [
		{"type": "options", "revision": 0, "event": "wrong_way", "bots": 9, "rounds": 3, "mods": 255, "swap": true, "level": 2},
		{"type": "vote", "track": "random"}, {"type": "tally", "revision": 0},
		{"type": "restart", "revision": 0},
	], "Validated race options, vote and championship commands")
	client.sent.clear()
	errors.clear()
	var with_grid := draft.merged({"start_rules": {"order": "humans_last", "countdown": 1}})
	client.set_options(with_grid)
	_check(client.sent.is_empty() and errors == [Protocol.StartRules.UNSUPPORTED], "explain older room servers")
	room.start_rules = {}
	client._receive(room.duplicate(true))
	client.set_options(with_grid)
	client.set_options(draft)
	_check(client.sent.size() == 2 and client.sent[0].start_rules == with_grid.start_rules
		and client.sent[1].start_rules == {}, "custom and explicit reset on updated servers")
	_check(not Protocol.valid_room(room.merged({"start_rules": {"limit": 9999}}, true), 1), "invalid clock in room")
	room.merge(draft, true)
	room.round = 2
	room.played = ["tide"]
	room.players[0].vote = "random"
	room.players[0].style = Protocol.MAX_STYLE
	room.standings = [{"id": 1, "name": "Lime", "points": 25, "wins": 1}]
	room.grid = []
	for i in 9:
		room.grid.append({"id": 21 + i, "name": "Bot %d" % i, "car": "grt", "paint": i})
	client._receive(JSON.parse_string(JSON.stringify(room)))
	_check(client.options == draft and client.cup.round == 2 and client.cup.standings == room.standings
		and client.players[0].style == Protocol.MAX_STYLE and client.cars().size() == 10,
		"Normalize grid and cup fields without creating extra seats")
	for changes in [{"mode": "classic"}, {"mode": "guided3"}, {"mods": Rules.NO_BRAKES},
		{"event": "nonsense"}, {"event":"seek", "mods": 32}, {"bots": 10}, {"mods": -1}, {"mods": 1 << 42}, {"swap": 1}, {"round": 4}, {"level": 3},
		{"rounds": 4}, {"played": ["no"]}, {"grid": []}, {"standings": [{"id": 1}]}]:
		var bad := room.duplicate(true)
		bad.merge(changes, true)
		_check(not Protocol.valid_room(bad, 1), "Invalid grid or race option " + str(changes))
	for changes in [{"style": -1}, {"style": 1.5}, {"style": Protocol.MAX_STYLE + 1}, {"vote": "fake"}]:
		var bad := room.duplicate(true)
		bad.players[0].merge(changes, true)
		_check(not Protocol.valid_room(bad, 1), "Invalid gear or vote " + str(changes))
	room.grid[1].id = 21
	_check(not Protocol.valid_room(room, 1), "Duplicate bot ID")
	room.grid[1].id = 2
	_check(not Protocol.valid_room(room, 1), "IDs reserved for people")
	client.leave_room()
	_check(client.bots.is_empty() and client.options.mods == 0 and client.cup.standings.is_empty(),
		"Reset room-specific options on leave")
	client.free()


func _test_spectator() -> void:
	var client := RecordingSession.new()
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 2, "token": "test"})
	var room := _room("racing")
	room.watchers = [room.players[0].duplicate()]
	room.watchers[0].id = 2
	room.watchers[0].team = 2
	room.bots = 1
	room.grid = [{"id": 21, "name": "Bot", "car": "pip", "paint": 2}]
	client._receive(room)
	var race := _frame("racing")
	var bot: Dictionary = race.cars[0].duplicate()
	bot.id = 21
	bot.place = 2
	race.cars.append(bot)
	client._receive(race)
	_check(client.spectating and client.finished and client.team_id() == 0 and client.control_mask() == 0
		and client.cars().size() == 2 and client.cars()[1].bot, "Spectators have no car")
	client.reset_car()
	client.drive(1, 1, true)
	client.callout("go")
	client.honk()
	_check(client.sent.is_empty(), "Spectator cannot drive or communicate as a crew")
	bot.seq = 1
	_check(not Protocol.valid_snapshot(race), "Bot has no input sequence")
	bot.seq = 0
	room.phase = "lobby"
	_check(not Protocol.valid_room(room, 2), "No lobby watchers")
	room.players.append(room.watchers.pop_back())
	client._receive(room)
	_check(not client.spectating and not client.finished and client.team_id() == 2
		and client.cars().size() == 3, "Spectator receives a driving seat on rematch")
	client.free()


func _test_finish_and_rematch() -> void:
	var client := RecordingSession.new()
	var room := _room()
	var other: Dictionary = room.players[0].duplicate()
	other.id = 2
	other.team = 2
	room.players.append(other)
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 1, "token": "test"})
	for phase in ["intro", "countdown", "racing", "results"]:
		room.phase = phase
		client._receive(room)
		var frame := _frame(phase)
		var rival: Dictionary = frame.cars[0].duplicate()
		rival.id = 2
		rival.place = 2
		if phase == "results":
			rival.finish_ms = -1
		if phase == "racing":
			frame.cars[0].finish_ms = 995
			frame.remaining_ms = 30_000
		frame.cars.append(rival)
		client._receive(frame)
		_check(client.state == "in_room" and client.finished == (phase in ["racing", "results"]),
			"Finish status during " + phase)
		if phase in ["intro", "racing", "results"]:
			client.honk()
			client.reset_car()
			client.drive(1.0, 0.5, true)
			_check(client.sent.is_empty(), "Flyover and spectators have no controls")
		if phase == "racing":
			frame.tick += 3
			frame.cars[1].progress = 0.87
			client._receive(frame.duplicate(true))
			_check(client.snapshot.cars[1].progress == 0.87 and client.finished, "Spectator snapshots")
	_check(client.snapshot.cars[1].finish_ms == -1 and client._snapshot_deadline == 0, "Final DNF")
	client.rematch()
	_check(client.sent == [{"type": "rematch"}], "Return to lobby without leaving")
	room.phase = "lobby"
	room.revision = 1
	client._receive(room)
	_check(client.state == "in_room" and not client.finished and client.snapshot.is_empty()
		and client.players.size() == 2 and client.room_code == room.code, "Same room after rematch")
	client.set_circuit("grove", 1)
	client.choose_car("bison", 8)
	_check(client.sent.size() == 3 and client.sent[1].track == "grove" and client.sent[2].paint == 8,
		"Change circuit, car and paint after rematch")
	client.free()


func _test_horn() -> void:
	var client := RecordingSession.new()
	var received: Array[int] = []
	client.horn_received.connect(received.append)
	_admit(client)
	client.honk()
	_check(client.sent.is_empty(), "Lobby horns suppressed")
	var countdown := _room("countdown")
	var peer: Dictionary = countdown.players[0].duplicate()
	peer.id = 2
	peer.team = 2
	countdown.players.append(peer)
	client._receive(countdown)
	client.honk()
	_check(client.sent == [{"type": "horn"}], "Horns contain no user-provided seat")
	for id in [1, 2]:
		client._receive({"v": Protocol.VERSION, "type": "horn", "id": id})
	_check(received == [2], "Only rival horns play on receipt")
	client._receive({"v": Protocol.VERSION, "type": "horn", "id": 3})
	_check(client.state == "idle" and received == [2], "Reject unoccupied horn seat")
	client.free()


func _test_rate_limit() -> void:
	var client := RecordingSession.new()
	var errors: Array[String] = []
	client.error_received.connect(errors.append)
	_admit(client, "racing")
	client._receive({"v": Protocol.VERSION, "type": "notice", "code": "rate_limited"})
	_check(errors == [Protocol.ERROR_MESSAGES.rate_limited] and client.state == "in_room"
		and client.player_id == 1 and client.drive(1.0, -0.5, false) == 1,
		"A throttled action keeps the driver connected and able to steer")
	client._receive({"v": Protocol.VERSION, "type": "error", "code": "rate_limited"})
	_check(client.state == "idle" and client.player_id == 0, "A hard limit closes the local session")
	client.free()


func _test_ping() -> void:
	_check(Protocol.valid_links([{"id": 1., "ms": 0.}, {"id": 20., "ms": 525.}]), "latency ranges")
	for invalid in [null, {}, [{"id": 21, "ms": 1}], [{"id": 1, "ms": 0}, {"id": 1, "ms": 10}],
			[{"id": 2, "ms": 1}, {"id": 2., "ms": 2}], [{"id": 1, "ms": 0.01}], [{"id": 1, "ms": -1}]]:
		_check(not Protocol.valid_links(invalid), "reject invalid latency samples")
	var client := RecordingSession.new()
	var samples: Array[int] = []
	client.ping_changed.connect(samples.append)
	_admit(client, "racing")
	var deadline := client._snapshot_deadline
	client._poll_ping(0)
	client._poll_ping(100)
	_check(client.sent == [{"type": "ping", "seq": 1}], "Only one pending ping")
	client._pong(2, 30)
	_check(client.ping_ms == -1, "Ignore mismatched pong")
	var links := [{"id": 1., "ms": 60.}, {"id": 4., "ms": 300.}]
	client._pong(1, 65, links)
	client._pong(1, 70)
	_check(client.connections.get(4) == 300, "Duplicate pong does not erase valid rows")
	_check(samples == [65] and client.sequence == 0, "Pong updates latency only once")
	client._poll_ping(Session.PING_INTERVAL_MS)
	client._poll_ping(Session.PING_INTERVAL_MS + Session.PING_TIMEOUT_MS)
	client._pong(2, 6100)
	_check(client.ping_ms == -1 and client.sent.back().seq == 3, "Discard late pong after timeout")
	client._pong(3, Session.PING_INTERVAL_MS + Session.PING_TIMEOUT_MS + 41)
	_check(samples == [65, -1, 41], "Latency recovers")
	_check(client._snapshot_deadline == deadline, "Pong cannot postpone race watchdog")
	client._disconnected()
	_check(client.ping_ms == -1 and client._ping_sent_ms == -1, "Disconnect clears latency")
	_admit(client)
	client._poll_ping(Time.get_ticks_msec())
	client._receive({"v": Protocol.VERSION, "type": "pong", "seq": 4.0})
	_check(client.ping_ms >= 0, "Pong received after resume")
	client._connections(links)
	client._poll_ping(client._next_ping_ms)
	client._pong(client._ping_seq, client._ping_sent_ms + Session.PING_TIMEOUT_MS, links)
	_check(client.ping_ms == -1 and client.connections.is_empty(), "A suspended tab clears every expired sample")
	client._receive({"v": Protocol.VERSION, "type": "pong", "seq": 4.5})
	_check(client.state == "idle" and client.ping_ms == -1, "Invalid pong sequence")
	client.free()


func _test_retries() -> void:
	_errors.clear()
	_client.state = "connecting"
	_client._disconnected()
	_check(_client.state == "idle" and _errors.size() == 1, "No retry without a token")

	_errors.clear()
	_client.state = "connecting"
	_client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 1, "token": "test"})
	_client._receive(_room())
	_check(_client.state == "in_room" and _client.players[0].id is int, "Valid snapshot")
	_client._disconnected()
	var deadline := _client._resume_deadline
	_check(_client.state == "reconnecting" and _client.room_code == "ABC234", "Keep snapshot")
	_client._disconnected()
	_check(_client._resume_deadline == deadline, "Retries cannot extend the deadline")
	_client._resume_deadline = Time.get_ticks_msec()
	_client._process(0)
	_check(_client.state == "idle" and _errors.size() == 1, "Expired retry deadline")
	_check(_client._token.is_empty() and _client.players.is_empty(), "Clear expired session")


func _test_watchdog() -> void:
	_admit(_client)
	_client._check_deadlines(Time.get_ticks_msec() + 60_000)
	_check(_client.state == "in_room", "Quiet lobby should remain connected")
	_client._receive(_room("countdown"))
	var deadline := _client._snapshot_deadline
	_client._check_deadlines(deadline - 1)
	_check(_client.state == "in_room", "Countdown should allow the first frame")
	_client._check_deadlines(deadline)
	_check(_client.state == "reconnecting", "Missing first countdown frame")
	var window := Time.get_ticks_msec() + 1_000
	_client._resume_deadline = window
	_admit(_client, "racing")
	_check(_client._snapshot_deadline == window, "First resumed frame must fit in retry window")
	_client._check_deadlines(_client._snapshot_deadline)
	_check(_client._resume_deadline == window, "Room alone must not renew the resume window")
	_admit(_client, "racing")
	# On resume a queued frame can arrive after the old timeout, before the check.
	_client._snapshot_deadline = 1
	_client._receive(_frame("racing"))
	_client._check_deadlines(2)
	_check(_client.state == "in_room" and _client._resume_deadline == 0, "Fresh frame after pause")
	_client._snapshot_deadline = 1
	_client._receive(_room("racing"))
	_client._check_deadlines(2)
	_check(_client.state == "reconnecting" and not _client.snapshot.is_empty(), "Stalled race")
	_admit(_client, "results")
	_client._check_deadlines(_client._snapshot_deadline)
	_check(_client.state == "reconnecting", "Missing final results frame")
	_admit(_client, "results")
	_client._receive(_frame("results"))
	_client._receive(_room("results"))
	_client._check_deadlines(Time.get_ticks_msec() + 60_000)
	_check(_client.state == "in_room", "Completed scoreboard should stay open")
	_client.leave_room()


func _test_car_choice() -> void:
	var client := RecordingSession.new()
	_admit(client)
	client._disconnected()
	client.choose_car("comet", 3)
	client.choose_car("rocket", 2)
	_check(client.sent.is_empty(), "Do not send before resume")
	_admit(client)
	client._receive(_room())
	_check(client.sent == [{"type": "car", "car": "rocket", "paint": 2, "style": 0}], "Replay latest choice once")
	var confirmation := _room()
	confirmation.players[0].car = "rocket"
	confirmation.players[0].paint = 2
	client._receive(confirmation)
	_check(client._pending_car.is_empty(), "Server roster confirms the selection")
	client.set_ready(true)
	_check(client.sent.back() == {"type": "ready", "ready": true, "track": "tide", "laps": 3, "revision": 0},
		"Ready must identify the prepared course")
	client.choose_car("sprint", 1)
	client._disconnected()
	_admit(client, "countdown")
	_check(client.sent.size() == 3 and client._pending_car.is_empty(), "Do not replay into countdown")
	client._receive(_room())
	client._disconnected()
	client.choose_car("bison", 4)
	client.leave_room()
	_check(client._pending_car.is_empty(), "Leave clears the pending selection")
	client.free()


func _test_crew_menu() -> void:
	var client: Session = root.get_node("GameSession")
	var panel: Control = load("res://client/ui/race_panel.gd").new()
	root.add_child(panel)
	# Exercise the actual autoload signals while viewing the menu as the third seat.
	var room := _room("racing")
	room.capacity = 20
	room.mode = "guided3"
	for id in [2, 3]:
		room.players.append(room.players[0].merged({"id": id, "name": str(id), "controls": 0}, true))
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 3, "token": "test"})
	client._receive(room.duplicate(true))
	panel.pause(true, "Test")
	var roles := func() -> Array:
		return panel._crew.get_children().map(func(row): return row.get_child(1).text)
	var pilot := "Blind driver · all controls"
	var guide := "Navigator · call turns"
	_check(roles.call() == [pilot, guide, guide], "Connected navigators have no driving actions")
	_check(not client._grid_status(true).has("blind_swap"), "Legacy v8 servers receive an unchanged Ready")
	room.players[0].blind_driver = 1
	client._receive(room.duplicate(true))
	_check(client._grid_status(true).get("blind_swap", false) and not client._grid_status(false).has("blind_swap"),
		"Advertise checkpoint rotation only on a positive Ready")
	for driver in [2, 3, 1]:
		room.players[0].blind_driver = driver
		client._receive(room.duplicate(true))
		var expected := [guide, guide, guide]
		expected[driver - 1] = pilot
		_check(roles.call() == expected and client.blind_driver() == driver, "Pause menu follows the Blind driver")
		_check(client.control_mask() == (63 if driver == 3 else 0), "All six controls move with the blindfold")
	room.mods = Rules.TELEPHONE
	for driver in [1, 2, 3]:
		room.players[0].blind_driver = driver
		client._receive(room.duplicate(true))
		_check(client.role(driver) == "Blind driver" and client.role(driver % 3 + 1) == "Messenger"
			and client.role((driver + 1) % 3 + 1) == "Navigator", "All three telephone roles rotate")
		_check(roles.call()[driver % 3] == "Messenger · relay calls", "New messenger visible in pause menu")
	room.mods = 0
	room.players[0].erase("blind_driver")
	for bad in [0, 4, 1.5, "2"]:
		var invalid := room.duplicate(true)
		invalid.players[0].blind_driver = bad
		_check(not Protocol.valid_room(invalid, 3), "Reject invalid Blind seat")
	var forged := room.duplicate(true)
	forged.players[1].blind_driver = 2
	_check(not Protocol.valid_room(forged, 3), "Only the captain row declares the driver")
	room.players[1].online = false
	client._receive(room.duplicate(true))
	_check(roles.call() == [pilot, "Offline", guide], "Only a disconnected seat is offline")
	room.players[1].online = true
	room.mode = "trios"
	for i in 3:
		room.players[i].controls = [3, 12, 48][i]
	client._receive(room.duplicate(true))
	_check(roles.call() == ["Gas · Brake", "Left · Right", "Drift · Recover"], "Shared controls after reconnect")
	room.event = "relay"
	client._receive(room.duplicate(true))
	var frame := _frame("racing")
	for driver in [1, 2, 3]:
		frame.cars[0].job = driver
		client._receive(frame.duplicate(true))
		var expected := ["Waiting for baton", "Waiting for baton", "Waiting for baton"]
		expected[driver - 1] = "Driving now"
		_check(roles.call() == expected, "Live relay handoff to seat %d" % driver)
		_check(client.control_mask() == (63 if driver == 3 else 0), "Only the baton holder can drive")
	panel.free()
	client.leave_room()


func _admit(client: Session, phase := "lobby") -> void:
	client._welcomed = false
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 1, "token": "test"})
	client._receive(_room(phase))


func _frame(phase: String) -> Dictionary:
	var car := Drive.spawn(Vector2.ZERO, 0.0)
	car.id = 1
	car.seq = 0
	car.impacts = Array(car.impacts) # Wire representation.
	if phase == "results":
		car.finish_ms = 995
	car.merge({"throttle": 0, "steering": 0, "handbrake": false, "held": 0, "assist": 0})
	var acks := []
	acks.resize(Protocol.MAX_PLAYERS)
	acks.fill(0)
	var ms := int({"intro": -9000, "countdown": -3000}.get(phase, 1000))
	return {
		"v": Protocol.VERSION, "type": "race", "phase": phase, "tick": 540 + roundi(ms * 0.06),
		"cars": [car], "time_ms": ms, "remaining_ms": maxi(0, -ms), "acks": acks,
	}


func _room(phase := "lobby") -> Dictionary:
	return {
		"v": float(Protocol.VERSION), "type": "room", "code": "ABC234", "capacity": 2.0,
		"host": 1, "phase": phase, "track": "tide", "laps": 3,
		"mode": "classic", "adaptive": true, "revision": 0,
		"bots": 0, "round": 1, "rounds": 1, "mods": 0, "swap": false,
		"players": [{"id": 1.0, "name": "A", "ready": false, "online": true,
			"car": "grt", "paint": 0, "team": 1.0, "controls": 63.0}],
	}


func _check(ok: bool, step: String) -> void:
	if not ok:
		_failed = true
		push_error("Network check failed: " + step)
