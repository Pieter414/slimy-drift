extends SceneTree
## Offline checks. Run with godot --headless --path . --script res://tests/network.gd

const Session := preload("res://client/network/game_session.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")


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
	_test_horn()
	_test_ping()
	_test_retries()
	_test_watchdog()
	_test_car_choice()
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
		null, [], {}, {"v": "3", "type": "welcome"}, {"v": 2, "type": "room"},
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
	_check(Protocol.valid_snapshot(_frame("racing")), "Valid v3 snapshot")
	for field in ["mode", "revision", "adaptive"]:
		room = _room()
		room.erase(field)
		_check(not Protocol.valid_room(room, 1), "Missing room field " + field)
	for field in ["team", "controls"]:
		room = _room()
		room.players[0].erase(field)
		_check(not Protocol.valid_room(room, 1), "Missing seat field " + field)
	for field in ["held", "handbrake", "assist", "throttle", "steering"]:
		var bad := _frame("racing")
		bad.cars[0].erase(field)
		_check(not Protocol.valid_snapshot(bad), "Missing control field " + field)
	for value in [null, [0], [1, 0, 0, 0, 0, 0, 0, 0], [0, 0.25, 0, 0, 0, 0, 0, 0]]:
		var bad := _frame("racing")
		bad.acks = value
		_check(not Protocol.valid_snapshot(bad), "Malformed per-seat acknowledgements")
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


func _test_ping() -> void:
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
	client._pong(1, 65)
	client._pong(1, 70)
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
	_check(client.sent == [{"type": "car", "car": "rocket", "paint": 2}], "Replay latest choice once")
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


func _admit(client: Session, phase := "lobby") -> void:
	client._welcomed = false
	client._receive({"v": Protocol.VERSION, "type": "welcome", "id": 1, "token": "test"})
	client._receive(_room(phase))


func _frame(phase: String) -> Dictionary:
	var car := Drive.spawn(Vector2.ZERO, 0.0)
	car.id = 1
	car.seq = 0
	car.merge({"throttle": 0, "steering": 0, "handbrake": false, "held": 0, "assist": 0})
	return {
		"v": Protocol.VERSION, "type": "race", "phase": phase, "tick": 240,
		"cars": [car], "time_ms": 1000, "remaining_ms": 0, "acks": [0, 0, 0, 0, 0, 0, 0, 0],
	}


func _room(phase := "lobby") -> Dictionary:
	return {
		"v": float(Protocol.VERSION), "type": "room", "code": "ABC234", "capacity": 2.0,
		"host": 1, "phase": phase, "track": "tide", "laps": 3,
		"mode": "classic", "adaptive": true, "revision": 0,
		"players": [{"id": 1.0, "name": "A", "ready": false, "online": true,
			"car": "grt", "paint": 0, "team": 1.0, "controls": 63.0}],
	}


func _check(ok: bool, step: String) -> void:
	if not ok:
		_failed = true
		push_error("Network check failed: " + step)
