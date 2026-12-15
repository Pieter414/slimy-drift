extends RefCounted

const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const VERSION := 4
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_PLAYERS := Crew.MAX_PLAYERS
const MAX_TIME_MS := 5 * 360_000
const ERROR_MESSAGES := {
	"invalid_name": "Use a name with 1 to 16 characters.",
	"invalid_code": "Enter the six letters or numbers in the room code.",
	"room_not_found": "Room not found. Check the code and try again.",
	"room_full": "That room is full.",
	"too_many_players": "Classic fits 10 drivers. Keep sharing cars until the room has 10 or fewer.",
	"session_expired": "Your spot expired. Join the room again.",
	"session_replaced": "This session continued on another connection.",
	"server_full": "The server is full. Try again in a moment.",
	"rate_limited": "Too many requests. Wait a moment and try again.",
	"version_mismatch": "Update the game to connect to this server.",
	"invalid_message": "The game and server could not communicate.",
	"invalid_endpoint": "No valid game server configured. Check the server URL.",
	"insecure_page": "Open the game over HTTPS to play online.",
	"connection_failed": "Could not reach the server. Check your connection and try again.",
	"connection_lost": "Connection lost. Join the room again.",
	"race_active": "This room is racing. Join after the finish.",
	"invalid_car": "Choose another car or paint.",
	"invalid_track": "Choose a different circuit.",
	"invalid_crew": "Check the teams and split each car's controls evenly.",
	"settings_changed": "Race settings changed. Review the setup and ready up again.",
	"host_only": "Only the host can do that.",
	"players_needed": "Invite at least one other driver.",
	"not_ready": "Wait until everyone is ready.",
	"wrong_phase": "This action is unavailable right now.",
}


static func valid_code(code: String) -> bool:
	if code.length() != 6:
		return false
	for character in code:
		if character not in CODE_ALPHABET:
			return false
	return true


static func valid_id(value: Variant) -> bool:
	# Godot parses JSON numbers as floats even when the server sends integers.
	return (
		(value is float or value is int)
		and value >= 1 and value <= MAX_PLAYERS and value == int(value)
	)


static func valid_room(message: Dictionary, local_id: int) -> bool:
	if (
		message.get("code") is not String or not valid_code(message.code)
		or not valid_id(message.get("capacity")) or message.capacity < 2
		or message.get("players") is not Array
		or message.players.size() > message.capacity
		or not valid_id(message.get("host"))
		or message.get("phase") not in ["lobby", "intro", "countdown", "racing", "results"]
		or not Data.tracks.has(message.get("track"))
		or not valid_id(message.get("laps")) or message.laps > 5
		or message.get("mode") not in Crew.MODES or message.get("adaptive") is not bool
		or message.capacity > Crew.capacity(message.mode)
		or not _whole(message.get("revision"), 0, 2147483647)
	):
		return false

	# Capacity limits the number of people. A crew returning to Classic can
	# have sparse seats up to 20 even though the new capacity is 10.
	var highest_id := int(message.capacity)
	if message.mode == "classic" and highest_id == Crew.MAX_CARS:
		highest_id = MAX_PLAYERS
	var occupied := {}
	for player in message.players:
		if (
			player is not Dictionary or not valid_id(player.get("id"))
			or player.id > highest_id or int(player.id) in occupied
			or player.get("name") is not String
			or player.name.is_empty() or player.name.length() > 16
			or player.get("ready") is not bool or player.get("online") is not bool
			or not Data.cars.has(player.get("car"))
			or not _whole(player.get("paint"), 0, Data.PAINTS.size() - 1)
			or not valid_id(player.get("team"))
			or not _whole(player.get("controls"), 1, Crew.ALL)
		):
			return false
		player.id = int(player.id)
		player.paint = int(player.paint)
		player.team = int(player.team)
		player.controls = int(player.controls)
		occupied[player.id] = player.online
	return (
		occupied.get(local_id, false) and occupied.get(int(message.host), false)
		and Crew.valid(message.mode, message.players)
	)


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and value >= low and value <= high and value == int(value)


static func valid_sequence(value: Variant) -> bool:
	return _whole(value, 1, 2147483647)


static func valid_snapshot(frame: Dictionary) -> bool:
	if (
		frame.get("phase") not in ["intro", "countdown", "racing", "results"]
		or not _whole(frame.get("tick"), 0, 2147483647)
		or not _whole(frame.get("time_ms"), -9000, MAX_TIME_MS)
		or not _whole(frame.get("remaining_ms"), 0, MAX_TIME_MS)
		or (frame.phase == "intro") != (frame.time_ms < -3000)
		or (frame.phase == "countdown") != (frame.time_ms >= -3000 and frame.time_ms < 0)
		or (frame.time_ms < 0 and frame.remaining_ms != -frame.time_ms)
		or (frame.phase == "results" and frame.remaining_ms != 0)
		or frame.get("cars") is not Array or frame.cars.is_empty() or frame.cars.size() > Crew.MAX_CARS
		or frame.get("acks") is not Array or frame.acks.size() != MAX_PLAYERS
	):
		return false
	for i in MAX_PLAYERS:
		if not _whole(frame.acks[i], 0, 2147483647):
			return false
		frame.acks[i] = int(frame.acks[i])
	var occupied := {}
	var places := 0
	for car in frame.cars:
		if (
			car is not Dictionary or not valid_id(car.get("id")) or int(car.id) in occupied
			or car.get("braking") is not bool or car.get("offroad") is not bool
			or not _whole(car.get("lap"), 1, 5) or not _whole(car.get("gate"), 0, 7)
			or not _whole(car.get("checkpoint"), 0, 7) or not _whole(car.get("place"), 1, frame.cars.size())
			or (places & (1 << int(car.place))) != 0
			or not _whole(car.get("recoveries"), 0, 2147483647)
			or not _whole(car.get("finish_ms"), -1, MAX_TIME_MS)
			or (frame.phase == "results" and car.finish_ms == 0)
			or not _whole(car.get("seq"), 0, 2147483647) or car.seq != frame.acks[int(car.id) - 1]
			or not _whole(car.get("held"), 0, Crew.RECOVER - 1) or car.get("handbrake") is not bool
		):
			return false
		for key in ["throttle", "steering", "assist"]:
			var value: Variant = car.get(key)
			if not (value is float or value is int) or not is_finite(value) or absf(value) > 1.0:
				return false
		var held := int(car.held)
		if (
			car.handbrake != bool(held & Crew.DRIFT)
			or (car.steering > 0 and (held & (Crew.LEFT | Crew.RIGHT)) != Crew.RIGHT)
			or (car.steering < 0 and (held & (Crew.LEFT | Crew.RIGHT)) != Crew.LEFT)
			or (car.throttle > 0 and (held & (Crew.GAS | Crew.BRAKE)) != Crew.GAS)
			or (car.throttle < 0 and not (held & Crew.BRAKE))
		):
			return false
		for key in [
			"x", "y", "z", "yaw", "pitch", "vx", "vy", "vz", "air", "fall", "steer", "yaw_rate", "spin", "stun",
			"protect", "crash", "drifting", "progress", "drift", "hits", "mass",
		]:
			var n: Variant = car.get(key)
			if not (n is float or n is int) or not is_finite(n) or absf(n) > 2147483647:
				return false
		if car.mass <= 0 or car.air < 0 or car.fall < 0:
			return false
		car.id = int(car.id)
		car.gate = int(car.gate)
		car.place = int(car.place)
		car.finish_ms = int(car.finish_ms)
		car.recoveries = int(car.recoveries)
		car.seq = int(car.seq)
		car.held = held
		places |= 1 << car.place
		occupied[car.id] = true
	return true
