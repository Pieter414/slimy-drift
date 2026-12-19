extends Node
## One connection survives the menu, the race, and the rematch.

signal state_changed
signal error_received(message: String)
signal verdict_changed
signal reaction_received(player_id: int, cue: String)
signal wave_received(player_id: int)
signal horn_received(player_id: int)
signal callout_received(player_id: int, word: String)
signal snapshot_received(frame: Dictionary)
signal ping_changed(ms: int)
signal connections_changed
signal voice_received(id: int, packet: PackedByteArray)
signal chat_received
signal sheet_updated(cue: String)
signal voice_muted

const Protocol := preload("res://client/network/lobby_protocol.gd")
const Social := preload("res://client/network/social.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Crew := preload("res://client/game/crew.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const CONNECT_TIMEOUT_MS := 8_000
const SNAPSHOT_TIMEOUT_MS := 4_000
const RESUME_WINDOW_MS := 25_000
const PING_INTERVAL_MS := 2_000
const PING_TIMEOUT_MS := 4_000

var state := "idle" # idle, connecting, in_room, reconnecting
var court := {}
var sheet := {}
var sheet_backup := "" # One recoverable local edit for this room only.
var listed := false
var _next_reaction_ms := 0
var player_id := 0
var room_code := ""
var capacity := 0
var players: Array[Dictionary] = []
var watchers: Array[Dictionary] = []
var bots: Array[Dictionary] = []
var spectating := false
var options := Rules.DEFAULT.merged({"level": 1})
var supports_start_rules := false
var cup := {"round": 1, "rounds": 1, "standings": [], "played": []}
var host_id := 0
var phase := "lobby"
var track_id := "tide"
var laps := 3
var mode := "classic"
var adaptive := true
var revision := 0
var ping_ms := -1
var connections: Dictionary[int, int] = {}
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
var _loading_grid := {}
var _ping_seq := 0
var _ping_sent_ms := -1
var _next_ping_ms := 0
var _next_call_ms := 0
var voice_channel := 0
var voice_labels := {}
var chat_log: Array[Dictionary] = []
var chat_after := 0
var voice_mutes := 0
# A desktop may open one independent connection per local driver. Guests
# have their own token and ping and never advertise P1's private license.
var local_party: Node
var local_guest := false


var mission_id := 0
var prediction := {}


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
	return player_id != 0 and (player_id == host_id or
		(local_party != null and local_party.host_session(host_id) != null))


## Keep the desktop's device order stable while a guest reconnects.
## Submit each ballot on the socket that owns the selected seat.
func local_voters() -> Array[Node]:
	var seats: Array[Node] = [self]
	if local_party and local_party.active():
		seats.append_array(local_party.guests)
	return seats


func team_id(seat := 0) -> int:
	if phase == "practice":
		return player_id if seat == 0 else seat
	return Crew.team_id(players, player_id if seat == 0 else seat)


func cars() -> Array[Dictionary]:
	# Only humans own seats, send inputs and cast votes. Synthetic rivals are
	# separate so a full set never interferes with the twenty-seat crew split.
	if phase == "practice":
		var drivers: Array[Dictionary] = []
		for seat in players:
			if seat.get("practice", false):
				drivers.append(seat.merged({"team": seat.id, "controls": Crew.ALL}, true))
		return Crew.cars(drivers)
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


func relay_driver() -> int:
	var team := team_id()
	for car in snapshot.get("cars", []):
		if car.id == team:
			return int(car.get("job", 0))
	return 0


static func support_driver(roster: Array, captain: int) -> int:
	var fallback := 0
	for seat in roster:
		if seat.get("team", seat.id) == captain and seat.online:
			if seat.id == captain:
				return captain
			if not fallback or seat.id < fallback:
				fallback = seat.id
	return fallback


## The captain owns the car and is the first driver, even in older v8 rooms.
func blind_driver() -> int:
	var team := team_id()
	for seat in players:
		if seat.id == team:
			return int(seat.get("blind_driver", team))
	return 0


func role(seat_id := 0) -> String:
	if phase == "practice" or spectating:
		return ""
	var team := team_id()
	var members := []
	for seat in players:
		if seat.get("team", seat.id) == team:
			members.append(int(seat.id))
	if int(options.get("mods", 0)) & Rules.SUPPORT:
		team = support_driver(players, team)
	var pilot := blind_driver() if Crew.guided(mode) else 0
	return Rules.support_role(int(options.get("mods", 0)), player_id if seat_id == 0 else seat_id, team, members, pilot)


func control_mask() -> int:
	if state != "in_room" or player_id == 0:
		return 0
	if phase == "practice":
		return Crew.ALL
	if Crew.guided(mode):
		return Crew.ALL if player_id == blind_driver() else 0
	if int(options.get("mods", 0)) & Rules.SUPPORT:
		var pilot := support_driver(players, team_id())
		return Crew.ALL if player_id == pilot else 0
	if options.get("event", "") == "relay" and phase != "lobby":
		return Crew.ALL if relay_driver() == player_id else 0
	if options.get("event", "") == "double":
		return Crew.axle_mask(players, player_id)
	return Crew.effective(players, player_id)


func choose_car(model: String, paint: int, style := 0) -> void:
	if phase != "lobby" or state not in ["in_room", "reconnecting"]:
		return
	# Keep only the latest choice until the server confirms it in the roster.
	_pending_car = {"type": "car", "car": model, "paint": paint, "style": style}
	_attach_card(_pending_car)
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
				and player.style == _pending_car.style and player.get("card", {}) == _pending_car.get("card", {})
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
	var event_id: Variant = draft.get("event", options.get("event", ""))
	draft = draft.merged({"mode": mode, "event": event_id}, true)
	if not Protocol.valid_options(draft):
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_options)
		return
	var packet := {
		"type": "options", "revision": revision, "bots": int(draft.bots), "rounds": int(draft.rounds),
		"mods": int(draft.mods), "swap": draft.swap, "level": int(draft.get("level", 1)),
	}
	packet.event = event_id
	var start_rules := Protocol.StartRules.for_setup(draft, draft.get("start_rules", {}))
	if supports_start_rules:
		packet.start_rules = start_rules
	elif start_rules:
		error_received.emit(Protocol.StartRules.UNSUPPORTED)
		return
	if draft.get("knockout", false):
		packet.knockout = true
	if draft.get("playlist", []):
		packet.playlist = draft.playlist
	if draft.has("schedule"):
		packet.schedule = draft.schedule
	_send(packet)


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


func edit_sheet(cue: String, track: String, expected: int) -> void:
	if state != "in_room" or phase != "lobby" or spectating:
		return
	if cue != "change" and not is_host():
		return
	_send({"type": "workshop", "cue": cue, "track": track, "revision": expected})


func practice(enabled: bool) -> void:
	if state == "in_room" and phase == ("lobby" if enabled else "practice"):
		_send({"type": "practice" if enabled else "pit"})


func start_race() -> void:
	if state == "in_room" and is_host() and phase == "lobby":
		_send({"type": "start"})


func rematch() -> void:
	if state == "in_room" and is_host() and phase == "results":
		_send({"type": "rematch"})


func drive(throttle: float, steer: float, handbrake: bool, tune := 0) -> int:
	if state != "in_room" or phase not in ["racing", "practice"] or finished:
		return 0
	var mask := control_mask()
	var axes := Crew.masked(Vector2(steer, throttle), mask)
	sequence += 1
	_send({
		"type": "input", "seq": sequence, "tune": tune if mask & Crew.GAS else 0, "handbrake": handbrake and bool(mask & Crew.DRIFT),
		"throttle": snappedf(axes.y, 0.001), "steer": snappedf(axes.x, 0.001),
	})
	return sequence


func reset_car() -> void:
	if state == "in_room" and phase in ["racing", "practice"] and not finished and control_mask() & Crew.RECOVER:
		_send({"type": "reset"})


func _grid_status(ready: bool) -> Dictionary:
	var grid := {"type": "ready", "ready": ready, "track": track_id, "laps": laps, "revision": revision}
	# Older servers reject unknown Ready fields. An updated server advertises
	# the opening driver on the captain's row in the Blind lobby.
	if ready and Crew.guided(mode) and players.any(func(p): return p.has("blind_driver")):
		grid.blind_swap = true
	return grid


func begin_loading() -> void:
	if state != "in_room" or phase != "lobby":
		return
	# A split screen warms one stage, but each seat has its own heartbeat.
	for seat in local_voters():
		if seat.state == "in_room" and seat.phase == "lobby":
			seat._loading_grid = _grid_status(false)
			seat._send(seat._loading_grid.duplicate())


func set_ready(is_ready: bool) -> void:
	if is_ready and (state != "in_room" or phase != "lobby"):
		return
	_loading_grid = {}
	if local_party and not local_party.ready_guests(is_ready):
		# A pad or guest dropped out during loading. Withdraw the whole party.
		local_party.ready_guests(false)
		is_ready = false
	if state == "in_room" and phase == "lobby":
		_send(_grid_status(true) if is_ready else {"type": "ready", "ready": false})


func set_listing(enabled: bool) -> void:
	if state == "in_room" and phase == "lobby" and is_host():
		_send({"type": "listing", "listed": enabled})


func use_preset(source: Dictionary) -> void:
	if state != "in_room" or phase != "lobby" or not is_host():
		return
	var packet := Social.sanitize(source)
	if packet.is_empty():
		error_received.emit(Protocol.ERROR_MESSAGES.invalid_options)
		return
	if packet.has("start_rules") and not supports_start_rules:
		error_received.emit(Protocol.StartRules.UNSUPPORTED)
		return
	packet.type = "preset"
	packet.revision = revision
	_send(packet)


func predict(id: int, points: int) -> void:
	if state == "in_room" and phase == "racing" and spectating and prediction.is_empty():
		if points in [10, 25, 50] and id >= 1 and id <= Protocol.MAX_GRID_ID:
			_send({"type": "predict", "target": id, "stake": points})


func direct(hazard: String) -> void:
	if state == "in_room" and spectating and phase == "racing" and hazard in Disasters.IDS:
		if snapshot.get("director", {}).get("id", 0) == player_id:
			_send({"type": "direct", "cue": hazard})


func judge(choice: String) -> void:
	if state == "in_room" and phase == "results" and not court.is_empty() and not spectating:
		if choice in ["left", "right", "neither"] and not (int(court.voted) & (1 << (player_id - 1))):
			_send({"type": "judge", "cue": choice})


func react(cue: String) -> void:
	var now := Time.get_ticks_msec()
	if state != "in_room" or phase not in ["countdown", "racing"] or spectating or now < _next_reaction_ms:
		return
	if cue in Protocol.REACTIONS:
		_next_reaction_ms = now + 2100
		_send({"type": "react", "cue": cue})


func wave() -> void:
	if state == "in_room":
		_send({"type": "wave"})


func honk() -> void:
	if state == "in_room" and phase in ["countdown", "racing", "practice"] and not finished:
		_send({"type": "horn"})


func callout(word: String) -> void:
	var now := Time.get_ticks_msec()
	if (
		state != "in_room" or phase not in ["countdown", "racing"] or finished
		or mode == "classic" or word not in Protocol.CALLOUTS or now < _next_call_ms
	):
		return
	_next_call_ms = now + (250 if role() in ["Camera", "Mechanic"] else 1_000)
	_send({"type": "call", "cue": word})


func set_voice(channel: int) -> void:
	if channel == voice_channel or state != "in_room":
		return
	voice_channel = channel
	_send({"type": "voice", "channel": channel, "mutes": voice_mutes})


func muted(id: int) -> bool:
	return bool(voice_mutes & (1 << (id - 1)))


func toggle_mute(id: int) -> void:
	if id != player_id and Protocol.valid_id(id) and state == "in_room":
		voice_mutes ^= 1 << (id - 1)
		if voice_channel:
			_send({"type": "voice", "channel": voice_channel, "mutes": voice_mutes})
		voice_muted.emit()


func chat(text: String) -> bool:
	text = text.strip_edges()
	if (state != "in_room" or phase != "lobby" or Time.get_ticks_msec() < chat_after
			or text.is_empty() or text.length() > 140 or text.strip_escapes() != text
			or players.any(func(p): return p.id == player_id and p.get("quiet", false))):
		return false
	chat_after = Time.get_ticks_msec() + 1_000
	_send({"type": "chat", "text": text})
	return true


func quiet(id: int, value: bool) -> void:
	if state == "in_room" and phase == "lobby" and is_host() and id != host_id and Protocol.valid_id(id):
		_send({"type": "quiet", "target": id, "quiet": value})


func send_voice(packet: PackedByteArray) -> void:
	if voice_channel != 2 or state != "in_room" or finished or phase not in ["countdown", "racing", "practice"]:
		return
	if _socket and _socket.get_current_outbound_buffered_amount() < 4096:
		_socket.put_packet(packet)


func leave_room() -> void:
	if state == "idle":
		return
	if _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send({"type": "leave"})
	_reset()


func _attach_card(packet: Dictionary) -> void:
	if not local_guest and is_inside_tree():
		var profile := get_node("/root/Profile")
		if profile.share_license:
			packet.card = profile.license_card()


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
	_attach_card(request)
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


func _pong(seq: int, now: int, links: Array = []) -> void:
	if seq != _ping_seq or _ping_sent_ms < 0:
		return
	var elapsed := now - _ping_sent_ms
	if elapsed >= PING_TIMEOUT_MS:
		_clear_ping()
		return
	_ping_sent_ms = -1
	_connections(links)
	_update_ping(elapsed)


func _update_ping(ms: int) -> void:
	if ms != ping_ms:
		ping_ms = ms
		ping_changed.emit(ms)


func _connections(links: Array) -> void:
	var fresh: Dictionary[int, int] = {}
	for sample in links:
		fresh[int(sample.id)] = int(sample.ms)
	if fresh != connections:
		connections = fresh
		connections_changed.emit()


func _clear_ping() -> void:
	_connections([])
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
			if packet.size() != 322 or packet[0] < 1 or packet[0] > Crew.MAX_PLAYERS:
				_fail("invalid_message")
				return
			# Mute immediately, including audio already in transit. Drop old
			# speech after a suspended tab without dropping any race updates.
			if voice_channel and not muted(packet[0]) and peer.get_available_packet_count() < 12:
				voice_received.emit(packet[0], packet)
			continue
		var message: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if message is Dictionary and message.get("type") in ["race", "practice"]:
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
	# If the server promoted a guest while P1 reconnected, submit room
	# management only on the actual host's socket. Never redirect input.
	# Ordinary drawing changes are authored by P1, even when a local guest
	# is host. Retry replies must come back to the editor that sent the drag.
	var drawing: bool = message.type == "workshop" and message.get("cue") == "change"
	if local_party and player_id != host_id and not drawing and message.type in [
		"quiet", "listing", "preset", "start", "rematch", "settings", "rules", "crew",
		"options", "roll", "tally", "restart", "workshop",
	]:
		var host: Node = local_party.host_session(host_id)
		if host:
			host._send(message)
			return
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
				or not Protocol.valid_links(message.get("links", []))
				or (not room_code.is_empty() and room_code != message.code)
			):
				_fail("invalid_message")
				return
			sheet = message.get("sheet", {})
			room_code = message.code
			capacity = int(message.capacity)
			players.assign(message.players)
			voice_labels = Crew.display_names(players)
			_connections(message.get("links", []))
			watchers.assign(message.get("watchers", []))
			bots.assign(message.get("grid", []))
			spectating = watchers.any(func(w): return w.id == player_id)
			listed = message.get("listed", false)
			options = {
				"bots": int(message.bots), "rounds": int(message.rounds),
				"mods": int(message.mods), "swap": message.swap, "event": message.get("event", ""), "level": int(message.get("level", 1)),
			}
			supports_start_rules = message.has("start_rules")
			if message.get("knockout", false):
				options.knockout = true
			if message.has("playlist"):
				options.playlist = message.playlist
			Protocol.StartRules.copy_into(options, message.get("start_rules", {}))
			cup = {
				"bracket": message.get("bracket", {}),
				"playlist": message.get("playlist", []),
				"round": int(message.round), "rounds": int(message.rounds),
				"standings": message.get("standings", []), "played": message.get("played", []),
				"team_scores": message.get("team_scores", []),
				"schedule": message.get("schedule", []),
			}
			host_id = int(message.host)
			track_id = message.track
			laps = int(message.laps)
			mode = message.mode
			adaptive = message.adaptive
			revision = int(message.revision)
			var was_practicing := phase == "practice"
			phase = message.phase
			if message.has("court") and (phase != "results" or not Protocol.valid_case(message.court, cars())):
				_fail("invalid_message")
				return
			court = message.get("court", {})
			if players.any(func(p): return p.id == player_id and p.get("practice", false)):
				phase = "practice"
				if not was_practicing:
					snapshot = {}
					sequence = 0
			if phase == "lobby":
				snapshot = {}
				mission_id = 0
				prediction = {}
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
			if not _loading_grid.is_empty():
				if phase != "lobby" or _loading_grid != _grid_status(false):
					_loading_grid = {}
				elif resumed and state == "in_room":
					_send(_loading_grid.duplicate())
			if state == "in_room":
				state_changed.emit()
		"sheet":
			if (state != "in_room" or phase not in ["lobby", "practice"]
				or message.get("cue") not in ["stale", "test", "busy", "change"]
				or (not Protocol.valid_sheet(message.get("sheet")) and (message.cue != "stale" or message.has("sheet")))
				or (message.cue == "test" and message.sheet.track != track_id)):
				_fail("invalid_message")
				return
			sheet = message.get("sheet", {})
			sheet_updated.emit(message.cue)
		"practice", "race":
			var expected := "racing" if phase == "practice" else phase
			if (
				state != "in_room" or message.get("phase") != expected
				or (phase == "practice") != (message.type == "practice")
				or not Protocol.valid_snapshot(message) or not _matches_roster(message)
			):
				_fail("invalid_message")
				return
			# In a trio, a handoff between the other two seats also changes the crew display.
			var prior := relay_driver() if options.get("event", "") == "relay" else -1
			snapshot = message
			if prior >= 0 and relay_driver() != prior:
				state_changed.emit()
			var own_car := team_id()
			for car in message.cars:
				if car.id == own_car:
					_finished = car.finish_ms != 0
					break
			_snapshot_deadline = 0 if phase == "results" else Time.get_ticks_msec() + SNAPSHOT_TIMEOUT_MS
			_resume_deadline = 0
			snapshot_received.emit(message)
		"prediction":
			var pick: Variant = message.get("pick")
			if (state != "in_room" or not spectating or phase not in ["racing", "results"] or pick is not Dictionary
				or not Protocol._whole(pick.get("car"), 1, Protocol.MAX_GRID_ID) or not Protocol._whole(pick.get("stake"), 10, 50) or int(pick.stake) not in [10, 25, 50]
				or not Protocol._whole(pick.get("points"), 0, 1000000) or pick.get("settled") is not bool
				or pick.settled != (phase == "results") or not cars().any(func(p): return p.id == pick.car)):
				_fail("invalid_message")
				return
			prediction = pick
		"mission":
			var mission: Variant = message.get("id", 0)
			var objective: String = options.get("event", "")
			if (state != "in_room" or spectating or phase == "lobby"
				or objective not in ["bounty", "sabotage"]
				or not Protocol._whole(mission, 0, 14 if objective == "sabotage" else Protocol.MAX_GRID_ID)):
				_fail("invalid_message")
				return
			mission_id = int(mission)
		"notice":
			if message.get("code") == "invalid_car":
				_pending_car = {}
			error_received.emit(Protocol.ERROR_MESSAGES.get(str(message.get("code", "")), "Try again."))
		"pong":
			if state != "in_room" or not Protocol.valid_sequence(message.get("seq")) \
					or not Protocol.valid_links(message.get("links", [])):
				_fail("invalid_message")
				return
			_pong(int(message.seq), Time.get_ticks_msec(), message.get("links", []))
		"verdict":
			if (state != "in_room" or phase != "results" or court.is_empty()
				or not Protocol.valid_case(message.get("court"), cars()) or court.at_ms != message.court.at_ms
				or court.left != message.court.left or court.right != message.court.right):
				_fail("invalid_message")
				return
			court = message.court
			verdict_changed.emit()
		"react":
			if (
				state != "in_room" or phase not in ["countdown", "racing"]
				or message.get("cue") not in Protocol.REACTIONS or not Protocol.valid_id(message.get("id"))
				or not players.any(func(peer): return peer.id == message.id)
			):
				_fail("invalid_message")
				return
			if not muted(int(message.id)):
				reaction_received.emit(int(message.id), message.cue)
		"chat":
			if (state != "in_room" or phase not in ["lobby", "practice"]
					or not Protocol.valid_id(message.get("id")) or message.get("text") is not String
					or message.text.is_empty() or message.text.length() > 140
					or message.text.strip_escapes() != message.text or not voice_labels.has(int(message.id))):
				_fail("invalid_message")
				return
			var sender := int(message.id)
			if not muted(sender):
				chat_log.append({"id": sender, "name": voice_labels[sender], "text": message.text})
				if chat_log.size() > 50:
					chat_log.pop_front()
				chat_received.emit()
		"wave":
			if state != "in_room" or not Protocol.valid_id(message.get("id")):
				_fail("invalid_message")
				return
			wave_received.emit(int(message.id))
		"horn":
			if (
				state != "in_room" or phase not in ["countdown", "racing", "practice"]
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
		if phase == "practice":
			if player.get("practice", false):
				seats |= 1 << (player.id - 1)
				captains |= 1 << (player.id - 1)
			continue
		seats |= 1 << (player.id - 1)
		captains |= 1 << (player.team - 1)
	if phase != "practice":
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
	voice_channel = 0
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
	sheet = {}
	sheet_backup = ""
	prediction = {}
	mission_id = 0
	_loading_grid = {}
	court = {}
	listed = false
	_next_reaction_ms = 0
	voice_channel = 0
	voice_mutes = 0
	chat_log.clear()
	chat_after = 0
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
	supports_start_rules = false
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
	voice_labels.clear()
	state = "idle"
	_clear_ping()
	state_changed.emit()
