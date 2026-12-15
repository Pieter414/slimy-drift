extends SceneTree
## Run against a local server with at least two seats per room.
## godot --headless --path . --script res://tests/multiplayer.gd

const Session := preload("res://client/network/game_session.gd")

var _host := Session.new()
var _guest := Session.new()
var _errors: Array[String] = []
var _waves: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Also terminate on script errors that interrupt the test coroutine.
	create_timer(60.0).timeout.connect(func(): _fail("Global test timeout"))
	root.add_child(_host)
	root.add_child(_guest)
	_host.error_received.connect(_errors.append)
	_guest.error_received.connect(_errors.append)
	_host.wave_received.connect(_waves.append)

	_guest.join_room("Guest", "!")
	if _guest.state != "idle" or _errors.size() != 1:
		_fail("Invalid codes must be rejected locally")
		return
	_errors.clear()
	_guest.create_room("Guest")
	_guest.leave_room()
	if _guest.state != "idle":
		_fail("Cancelling must return to idle")
		return

	_host.create_room("Host")
	if not await _until("create", func(): return _host.players.size() == 1):
		return
	var code := _host.room_code
	_guest.join_room("  Zoë  ", code.to_lower())
	var joined := func(): return _host.players.size() == 2 and _guest.players.size() == 2
	if not await _until("join", joined):
		return
	if not await _until("ping", func(): return _host.ping_ms >= 0 and _guest.ping_ms >= 0):
		return
	if _host.mode != "classic" or not _host.adaptive or _guest.team_id() != _guest.player_id:
		_fail("Default room rules")
		return
	var id := _guest.player_id
	if id == _host.player_id or _guest.room_code != code or _guest_on_host().get("name") != "Zoë":
		_fail("Clients disagree on membership")
		return

	_guest.set_ready(true)
	if not await _until("ready", func(): return _guest_on_host().get("ready", false)):
		return
	_guest.wave()
	if not await _until("wave", func(): return _waves == [id]):
		return

	# Drop the transport without sending leave. The server should reserve
	# the same seat and broadcast the offline and resumed snapshots.
	_guest._socket.close(-1)
	var offline := func():
		return _guest.state == "reconnecting" and not _guest_on_host().get("online", true)
	if not await _until("offline", offline):
		return
	if _guest.ping_ms != -1:
		_fail("Stale ping after disconnect")
		return
	var resumed := func():
		return _guest.state == "in_room" and _guest.ping_ms >= 0 and _guest_on_host().get("online", false)
	if not await _until("resume", resumed):
		return
	if _guest.player_id != id or _guest_on_host().ready:
		_fail("Resume must keep the original seat and clear readiness")
		return

	_guest.leave_room()
	if not await _until("leave", func(): return _host.players.size() == 1):
		return
	_host.leave_room()
	if not await _until("close", func(): return _host._socket == null):
		return
	_guest.join_room("Guest", code)
	if not await _until("expired room", func(): return _guest.state == "idle", true):
		return
	if _errors != [Session.Protocol.ERROR_MESSAGES.room_not_found]:
		_fail("Missing room error was not delivered")
		return
	_errors.clear()
	if not await _full_grid():
		return
	print("Multiplayer smoke test passed")
	quit(0)


func _full_grid() -> bool:
	_host.create_room("Host", "pip", 8)
	if not await _until("new room", func(): return _host.is_host()):
		return false
	_host.set_rules("pairs", true)
	if not await _until("new mode", func(): return _host.mode == "pairs"):
		return false
	# The project check command configures the default 20-seat server.
	# The smaller smoke test above also works with a custom operator limit.
	if _host.capacity < 20:
		print("Skipping 20-seat test on a server with capacity ", _host.capacity)
		_host.leave_room()
		return true
	var clients: Array[Session] = [_host, _guest]
	for i in 18:
		var seat := Session.new()
		seat.error_received.connect(_errors.append)
		root.add_child(seat)
		clients.append(seat)
	for i in range(1, clients.size()):
		clients[i].join_room("Driver %d" % i, _host.room_code)
	var joined := func(seat: Session):
		return seat.players.size() == 20 and seat.revision == _host.revision
	if not await _until("20 joins", func(): return clients.all(joined)):
		return false
	# Link samples identify people, not just the ten captains. Polling must
	# neither disturb setup nor leave stale entries at the starting grid.
	var revision := _host.revision
	var measured := func(seat: Session):
		return seat.connections.size() == 20 and seat.connections.has_all(range(1, 21))
	if not await _until("every driver can see every ping", func(): return clients.all(measured)):
		return false
	if _host.revision != revision:
		_fail("measuring connections should not change race settings")
		return false
	var roles := []
	for i in range(1, 21, 2):
		roles.append({"id": i, "team": i + 1, "controls": 44})
		roles.append({"id": i + 1, "team": i + 1, "controls": 19})
	_host.set_crew(roles)
	var assigned := func(seat: Session):
		return seat.team_id() == roles[seat.player_id - 1].team and seat.revision == _host.revision
	if not await _until("20 roles", func(): return clients.all(assigned)):
		return false
	for seat in clients:
		seat.set_ready(true)
	if not await _until("20 ready", func(): return _host.players.all(func(p): return p.ready)):
		return false
	_host.start_race()
	var intro := func(seat: Session): return seat.snapshot.get("phase") == "intro"
	if not await _until("20 flyovers", func(): return clients.all(intro)):
		return false
	for seat in clients:
		if not seat.connections.is_empty():
			_fail("lobby samples must clear on race start")
			return false
		if seat.snapshot.cars.size() != 10 or seat.snapshot.cars.back().id != 20 or seat.drive(1, 1, true) != 0:
			_fail("wrong grid or unlocked intro")
			return false
	var countdown := func(seat: Session): return seat.snapshot.get("phase") == "countdown"
	if not await _until("20 countdowns", func(): return clients.all(countdown)):
		return false
	var horns: Array[int] = []
	_host.horn_received.connect(horns.append)
	for seat in clients:
		if seat.player_id == 20:
			seat.honk()
	if not await _until("last captain's horn", func(): return horns == [20]):
		return false
	var racing := func(seat: Session): return seat.snapshot.get("phase") == "racing"
	if not await _until("20 starts", func(): return clients.all(racing)):
		return false
	for seat in clients:
		seat.drive(1, -0.5, false)
	var received := func(seat: Session):
		return seat.snapshot.acks.size() == 20 and seat.snapshot.acks.min() == 1
	if not await _until("20 acknowledgments", func(): return clients.all(received)):
		return false
	for seat in clients:
		seat.leave_room()
	var closed := func(seat: Session): return seat._socket == null
	if not await _until("20 clean closes", func(): return clients.all(closed)):
		return false
	print("20 Godot clients, all 400 ping readings, 10 shared cars, flyover, horn and acknowledgments passed")
	return true


func _guest_on_host() -> Dictionary:
	for player in _host.players:
		if player.id == _guest.player_id:
			return player
	return {}


func _until(step: String, condition: Callable, expect_error := false) -> bool:
	var deadline := Time.get_ticks_msec() + 9_000
	while _errors.is_empty() and not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if (not expect_error and not _errors.is_empty()) or not condition.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	var details := [step, _host.state, _guest.state, _errors]
	push_error("Multiplayer test failed at %s (%s, %s) %s" % details)
	quit(1)
