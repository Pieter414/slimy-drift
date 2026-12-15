extends Node
## One connection survives the menu, the race, and the rematch.

signal state_changed
signal error_received(message: String)
signal wave_received(player_id: int)
signal horn_received(player_id: int)
signal callout_received(player_id: int, word: String)
signal snapshot_received(frame: Dictionary)
signal ping_changed(ms: int)

const Protocol := preload("res://client/network/lobby_protocol.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const CONNECT_TIMEOUT_MS := 8_000
const SNAPSHOT_TIMEOUT_MS := 4_000
const RESUME_WINDOW_MS := 25_000
const PING_INTERVAL_MS := 2_000
const PING_TIMEOUT_MS := 4_000

var state := "idle" # idle, connecting, in_room, reconnecting
var player_id := 0
var room_code := ""
var capacity := 0
var players: Array[Dictionary] = []
var watchers: Array[Dictionary] = []
var bots: Array[Dictionary] = []
var spectating := false
var options := Rules.DEFAULT.merged({"level": 1})
var cup := {"round": 1, "rounds": 1, "standings": [], "played": []}
var host_id := 0
var phase := "lobby"
var track_id := "tide"
var laps := 3
var mode := "classic"
var adaptive := true
var revision := 0
var ping_ms := -1
var snapshot := {}
var sequence := 0
var finished: bool:
	get:
		return _finished or spectating

var _finished := false
var _socket: WebSocketPeer
var _url := ""
var _opening_message := {}
var _pending_car := {}
var _welcomed := false
var _token := ""
var _connect_deadline := 0
var _snapshot_deadline := 0
var _resume_deadline := 0
var _retry_at := 0
var _retry_delay := 0
var _ping_seq := 0
var _ping_sent_ms := -1
var _next_ping_ms := 0
var _next_call_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func create_room(player_name: String, car := "grt", paint := 0, style := 0) -> void:
	_begin({"type": "create", "name": player_name.strip_edges(), "car": car, "paint": paint, "style": style})


func join_room(player_name: String, code: String, car := "grt", paint := 0, style := 0, watch := false) -> void:
	_begin({
		"type": "join",
		"name": player_name.strip_edges(),
		"code": code.strip_edges().to_upper(),
		"car": car,
		"paint": paint,
		"style": style,
		"watch": watch,
	})


func is_host() -> bool:
	return player_id != 0 and player_id == host_id


func team_id(seat := 0) -> int:
	return Crew.team_id(players, player_id if seat == 0 else seat)


func cars() -> Array[Dictionary]:
	# Only humans own seats, send inputs and cast votes. Synthetic rivals are
	# separate so a full set never interferes with the twenty-seat crew split.
	var grid := Crew.cars(players)
	for bot in bots:
		var car: Dictionary = bot.duplicate()
		car.bot = true
		car.online = true
		car.ready = true
		car.team = car.id
		car.members = []
		car.member_names = PackedStringArray([car.name])
		grid.append(car)
	return grid


func control_mask() -> int:
	return Crew.effective(players, player_id) if state == "in_room" else 0


func choose_car(model: String, paint: int, style := 0) -> void:
	if phase != "lobby" or state not in ["in_room", "reconnecting"]:
		return
	# Keep only the latest choice until the server confirms it in the roster.
	_pending_car = {"type": "car", "car": model, "paint": paint, "style": style}
	if state == "in_room":
		_send(_pending_car)


func _sync_car(resumed: bool) -> void:
	if _pending_car.is_empty():
		return
	if phase != "lobby":
		_pending_car = {}
		return
	for player in players:
		if player.id == player_id:
			if (
				player.car == _pending_car.car and player.paint == _pending_car.paint
				and player.style == _pending_car.style
			):
				_pending_car = {}
			elif resumed:
				_send(_pending_car)
			return


func set_circuit(track: String, count: int) -> void:
	if state == "in_room" and is_host() and phase == "lobby":
		_send({"type": "settings", "track": track, "laps": count})


func set_rules(new_mode: String, enable_adaptive: bool) -> void:
	if state == "in_room" and is_host() and phase == "lobby":
		if new_mode == "classic" and players.size() > Crew.MAX_CARS:
			error_received.emit(Protocol.ERROR_MESSAGES.too_many_players)
			return
		_send({"type": "rules", "mode": new_mode, "adaptive": enable_adaptive, "revision": revision})


func set_options(draft: Dictionary) -> void:
	if state != "in_room" or not is_host() or phase != "lobby":
		return
	if not Protocol.valid_options(draft):
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_options)
		return
	_send({
		"type": "options", "revision": revision, "bots": int(draft.bots), "rounds": int(draft.rounds),
		"mods": int(draft.mods), "swap": draft.swap, "level": int(draft.get("level", 1)),
	})


func vote(track: String) -> void:
	if state == "in_room" and phase == "lobby" and Protocol.valid_vote(track):
		_send({"type": "vote", "track": track})


func tally() -> void:
	if state == "in_room" and phase == "lobby" and is_host():
		_send({"type": "tally", "revision": revision})


func restart_cup() -> void:
	if state == "in_room" and phase == "lobby" and is_host():
		_send({"type": "restart", "revision": revision})


func set_crew(assignments: Array) -> void:
	if state != "in_room" or not is_host() or phase != "lobby":
		return
	if assignments.size() != players.size() or not Crew.valid(mode, assignments):
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_crew)
		return
	var seats := []
	for a in assignments:
		seats.append({"id": a.id, "team": a.team, "controls": a.controls})
	_send({"type": "crew", "assignments": seats, "revision": revision})


func start_race() -> void:
	if state == "in_room" and is_host() and phase == "lobby":
		_send({"type": "start"})


func rematch() -> void:
	if state == "in_room" and is_host() and phase == "results":
		_send({"type": "rematch"})


func drive(throttle: float, steer: float, handbrake: bool) -> int:
	if state != "in_room" or phase != "racing" or finished:
		return 0
	var mask := control_mask()
	var axes := Crew.masked(Vector2(steer, throttle), mask)
	sequence += 1
	_send({
		"type": "input", "seq": sequence, "handbrake": handbrake and bool(mask & Crew.DRIFT),
		"throttle": snappedf(axes.y, 0.001), "steer": snappedf(axes.x, 0.001),
	})
	return sequence


func reset_car() -> void:
	if state == "in_room" and phase == "racing" and not finished and control_mask() & Crew.RECOVER:
		_send({"type": "reset"})


func set_ready(is_ready: bool) -> void:
	if state == "in_room" and phase == "lobby":
		var message := {"type": "ready", "ready": is_ready}
		if is_ready:
			message.track = track_id
			message.laps = laps
			message.revision = revision
		_send(message)


func wave() -> void:
	if state == "in_room":
		_send({"type": "wave"})


func honk() -> void:
	if state == "in_room" and phase in ["countdown", "racing"] and not finished:
		_send({"type": "horn"})


func callout(word: String) -> void:
	var now := Time.get_ticks_msec()
	if (
		state != "in_room" or phase not in ["countdown", "racing"] or finished
		or mode == "classic" or word not in Protocol.CALLOUTS or now < _next_call_ms
	):
		return
	_next_call_ms = now + 1_000
	_send({"type": "call", "cue": word})


func leave_room() -> void:
	if state == "idle":
		return
	if _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send({"type": "leave"})
	_reset()


func _begin(request: Dictionary) -> void:
	if state != "idle":
		return
	if request.name.is_empty() or request.name.length() > 16:
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_name)
		return
	if request.has("code") and not Protocol.valid_code(request.code):
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_code)
		return
	_url = Endpoint.resolve()
	if _url.is_empty():
		var reason := "insecure_page" if OS.has_feature("web") else "invalid_endpoint"
		error_received.emit(Protocol.ERROR_MESSAGES[reason])
		return
	state = "connecting"
	_connect_socket(request)
	if state == "connecting":
		state_changed.emit()


func _connect_socket(request: Dictionary) -> void:
	_opening_message = request
	_welcomed = false
	_connect_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	_socket = WebSocketPeer.new()
	# Brief browser stalls can queue several seconds of race snapshots.
	# Keep the memory bounded even if a tab stays in the background.
	_socket.inbound_buffer_size = 1048576
	_socket.max_queued_packets = 256
	if not OS.has_feature("web"):
		_socket.heartbeat_interval = 8.0
	if _socket.connect_to_url(_url) != OK:
		_disconnected()


func _process(_delta: float) -> void:
	if state == "idle":
		# Keep polling briefly after an explicit leave for a clean close handshake.
		if _socket:
			_socket.poll()
			var closed := _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED
			if closed or Time.get_ticks_msec() >= _connect_deadline:
				_socket = null
		return

	var now := Time.get_ticks_msec()
	if state == "reconnecting" and now >= _resume_deadline:
		_fail("connection_lost")
		return
	if not _socket:
		if now >= _retry_at:
			_connect_socket({"type": "resume", "token": _token})
		return

	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_CLOSED:
			# Godot can discard queued packets when the close frame arrives with
			# the final message. The server repeats its error in the close reason.
			if _socket.get_close_code() in [1008, 4001]:
				_fail(_socket.get_close_reason())
			else:
				_disconnected()
		WebSocketPeer.STATE_OPEN:
			_read_messages()
			if state == "in_room":
				_poll_ping(Time.get_ticks_msec())

	# Poll first. A suspended app may already have fresh frames waiting.
	_check_deadlines(now)


func _check_deadlines(now: int) -> void:
	if state == "in_room" and _snapshot_deadline > 0 and now >= _snapshot_deadline:
		_disconnected()
	elif _socket and state in ["connecting", "reconnecting"] and now >= _connect_deadline:
		_disconnected()


func _poll_ping(now: int) -> void:
	# Keep one private round trip outstanding. A stale reply after a suspended
	# tab resumes cannot be mistaken for a fresh latency sample.
	if _ping_sent_ms >= 0:
		if now - _ping_sent_ms < PING_TIMEOUT_MS:
			return
		_clear_ping()
	if now >= _next_ping_ms:
		_ping_seq = _ping_seq % 2147483647 + 1
		_ping_sent_ms = now
		_next_ping_ms = now + PING_INTERVAL_MS
		_send({"type": "ping", "seq": _ping_seq})


func _pong(seq: int, now: int) -> void:
	if seq != _ping_seq or _ping_sent_ms < 0:
		return
	var elapsed := now - _ping_sent_ms
	_ping_sent_ms = -1
	_update_ping(elapsed if elapsed < PING_TIMEOUT_MS else -1)


func _update_ping(ms: int) -> void:
	if ms != ping_ms:
		ping_ms = ms
		ping_changed.emit(ms)


func _clear_ping() -> void:
	_next_ping_ms = 0
	_ping_sent_ms = -1
	_update_ping(-1)


func _read_messages() -> void:
	var peer := _socket
	if not _opening_message.is_empty():
		# Send small steering updates immediately, even with an outstanding
		# TCP acknowledgement. Browsers manage their own socket options.
		if not OS.has_feature("web"):
			peer.set_no_delay(true)
		var request := _opening_message
		_opening_message = {}
		_send(request)
	# Consecutive race frames supersede each other. Preserve the order of
	# all room transitions and commands, even when the network gets behind.
	var latest: Variant = null
	while _socket == peer and peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if peer.get_available_packet_count() == 0:
			break
		var packet := peer.get_packet()
		if not peer.was_string_packet():
			_fail("invalid_message")
			return
		var message: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if message is Dictionary and message.get("type") == "race":
			latest = message
			continue
		if latest != null:
			_receive(latest)
			latest = null
			if _socket != peer or peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
				return
		_receive(message)
	if latest != null and _socket == peer:
		_receive(latest)


func _send(message: Dictionary) -> void:
	message.v = Protocol.VERSION
	if _socket.send_text(JSON.stringify(message)) != OK and message.type != "leave":
		_disconnected()


func _receive(message: Variant) -> void:
	if message is not Dictionary or message.get("type") is not String:
		_fail("invalid_message")
		return
	var version: Variant = message.get("v")
	if not (version is int or version is float) or version != Protocol.VERSION:
		_fail("version_mismatch")
		return
	match message.type:
		"error":
			_fail(str(message.get("code", "")))
		"welcome":
			if (
				_welcomed or not Protocol.valid_id(message.get("id"))
				or (player_id != 0 and player_id != int(message.id))
				or message.get("token") is not String or message.token.is_empty()
			):
				_fail("invalid_message")
				return
			_welcomed = true
			player_id = int(message.id)
			_token = message.token
		"room":
			if (
				not _welcomed or not Protocol.valid_room(message, player_id)
				or (not room_code.is_empty() and room_code != message.code)
			):
				_fail("invalid_message")
				return
			room_code = message.code
			capacity = int(message.capacity)
			players.assign(message.players)
			watchers.assign(message.get("watchers", []))
			bots.assign(message.get("grid", []))
			spectating = watchers.any(func(w): return w.id == player_id)
			options = {
				"bots": int(message.bots), "rounds": int(message.rounds),
				"mods": int(message.mods), "swap": message.swap, "level": int(message.get("level", 1)),
			}
			cup = {
				"round": int(message.round), "rounds": int(message.rounds),
				"standings": message.get("standings", []), "played": message.get("played", []),
			}
			host_id = int(message.host)
			track_id = message.track
			laps = int(message.laps)
			mode = message.mode
			adaptive = message.adaptive
			revision = int(message.revision)
			phase = message.phase
			if phase == "lobby":
				snapshot = {}
				sequence = 0
				_finished = false
				_next_call_ms = 0
			# A room announcement precedes the first race frame, including
			# results. Roster changes alone must not keep a stalled race alive.
			if phase == "lobby" or (phase == "results" and snapshot.get("phase") == "results"):
				_snapshot_deadline = 0
				_resume_deadline = 0
			elif _snapshot_deadline == 0:
				_snapshot_deadline = Time.get_ticks_msec() + SNAPSHOT_TIMEOUT_MS
				if _resume_deadline > 0:
					_snapshot_deadline = mini(_snapshot_deadline, _resume_deadline)
			var resumed := state == "reconnecting"
			state = "in_room"
			_sync_car(resumed)
			if state == "in_room":
				state_changed.emit()
		"race":
			if (
				state != "in_room" or message.get("phase") != phase
				or not Protocol.valid_snapshot(message) or not _matches_roster(message)
			):
				_fail("invalid_message")
				return
			snapshot = message
			var own_car := team_id()
			for car in message.cars:
				if car.id == own_car:
					_finished = car.finish_ms != 0
					break
			_snapshot_deadline = 0 if phase == "results" else Time.get_ticks_msec() + SNAPSHOT_TIMEOUT_MS
			_resume_deadline = 0
			snapshot_received.emit(message)
		"notice":
			if message.get("code") == "invalid_car":
				_pending_car = {}
			error_received.emit(Protocol.ERROR_MESSAGES.get(str(message.get("code", "")), "Try again."))
		"pong":
			if state != "in_room" or not Protocol.valid_sequence(message.get("seq")):
				_fail("invalid_message")
				return
			_pong(int(message.seq), Time.get_ticks_msec())
		"wave":
			if state != "in_room" or not Protocol.valid_id(message.get("id")):
				_fail("invalid_message")
				return
			wave_received.emit(int(message.id))
		"horn":
			if (
				state != "in_room" or phase not in ["countdown", "racing"]
				or not Protocol.valid_id(message.get("id"))
				or not players.any(func(peer): return peer.id == message.id)
			):
				_fail("invalid_message")
				return
			# The sender already played its own horn immediately on press.
			if player_id != int(message.id):
				horn_received.emit(int(message.id))
		"call":
			if (
				state != "in_room" or phase not in ["countdown", "racing"] or spectating
				or mode == "classic" or not Protocol.valid_id(message.get("id"))
				or message.get("cue") not in Protocol.CALLOUTS or team_id(int(message.id)) != team_id()
			):
				_fail("invalid_message")
				return
			callout_received.emit(int(message.id), message.cue)
		_:
			_fail("invalid_message")


func _matches_roster(frame: Dictionary) -> bool:
	var seats := 0
	var captains := 0
	for player in players:
		seats |= 1 << (player.id - 1)
		captains |= 1 << (player.team - 1)
	for bot in bots:
		captains |= 1 << (bot.id - 1)
	for i in frame.acks.size():
		if frame.acks[i] != 0 and not (seats & (1 << i)):
			return false
	var cars := 0
	for car in frame.cars:
		cars |= 1 << (car.id - 1)
	return cars == captains


func _disconnected() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_snapshot_deadline = 0
	_clear_ping()
	if _token.is_empty():
		_fail("connection_failed")
		return
	# Preserve the last snapshot during a short outage. Limit retries even if
	# every handshake succeeds and then drops before sending a new snapshot.
	var now := Time.get_ticks_msec()
	if _resume_deadline == 0:
		_resume_deadline = now + RESUME_WINDOW_MS
		_retry_delay = 500
	_retry_at = now + _retry_delay + randi_range(0, 250)
	_retry_delay = mini(4_000, _retry_delay * 2)
	if state != "reconnecting":
		state = "reconnecting"
		state_changed.emit()


func _fail(code: String) -> void:
	_reset()
	error_received.emit(Protocol.ERROR_MESSAGES.get(code, Protocol.ERROR_MESSAGES.invalid_message))


func _reset() -> void:
	if _socket:
		_socket.close()
		_connect_deadline = Time.get_ticks_msec() + 1_000
	_opening_message = {}
	_pending_car = {}
	_snapshot_deadline = 0
	_resume_deadline = 0
	_token = ""
	_welcomed = false
	player_id = 0
	room_code = ""
	watchers.clear()
	bots.clear()
	spectating = false
	options = Rules.DEFAULT.merged({"level": 1})
	cup = {"round": 1, "rounds": 1, "standings": [], "played": []}
	_next_call_ms = 0
	capacity = 0
	host_id = 0
	phase = "lobby"
	mode = "classic"
	adaptive = true
	revision = 0
	snapshot = {}
	sequence = 0
	_finished = false
	players.clear()
	state = "idle"
	_clear_ping()
	state_changed.emit()
