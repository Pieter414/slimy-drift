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
	create_timer(35.0).timeout.connect(func(): _fail("Global test timeout"))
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
	print("Multiplayer smoke test passed")
	quit(0)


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
