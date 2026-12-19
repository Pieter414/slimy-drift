extends RefCounted

const Events := preload("res://client/driving/events.gd")
const Data := preload("res://client/game/catalog.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const StartRules := preload("res://client/game/start_rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Style := preload("res://client/game/driver_style.gd")
const VERSION := 8
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_PLAYERS := Crew.MAX_PLAYERS
const MAX_BOTS := Crew.MAX_CARS - 1
const MAX_GRID_ID := MAX_PLAYERS + MAX_BOTS
const MAX_STYLE := Style.MAX_STYLE
const REACTIONS := {"laugh": "Ha ha!", "sorry": "My bad!", "nice": "Nice!", "foul": "Hey, ref!"}
const CALLOUTS := ["go", "brake", "left", "right"]
const ROUNDS := [1, 3, 5, 10]
const MAX_TIME_MS := 5 * 360_000
const AWARDS := ["distance_m", "race_ms", "contacts", "airtime_ms", "victims", "honks", "drift_ms", "comeback", "air_distance", "longest_fall"]
const ERROR_MESSAGES := {
	"workshop_schedule": "End the scheduled Grand Prix or choose an open schedule before a shared test.",
	"workshop_pit": "Wait for the practice drivers to return to the room before changing the test track.",
	"chat_rejected": "Chat unavailable. Wait a moment and never share private keys.",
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
	"invalid_options": "Review the bots and race rules, then apply again.",
	"no_votes": "Vote for a circuit first.",
	"settings_changed": "Race settings changed. Review the setup and ready up again.",
	"host_only": "Only the host can do that.",
	"rivals_needed": "These rules need two cars. Add a bot in Race rules or invite another crew.",
	"trios_needed": "Broken Telephone needs three humans in every car. Invite more friends or turn it off.",
	"crew_needed": "Invite a teammate or turn off Hot Swap and Blind Driver in Race rules.",
	"relay_needed": "Relay needs at least two friends sharing a car in Pairs or Trios.",
	"pairs_needed": "Double Trouble needs exactly two people in each car. Choose Pairs and invite an even number.",
	"guide_needed": "Invite a navigator for Blind pairs or Blind trios.",
	"players_needed": "Invite a driver or add bots in Race rules.",
	"practice_full": "Ten drivers are already practicing. Join when a spot opens.",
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
	return _whole(value, 1, MAX_PLAYERS)


static func valid_links(links: Variant) -> bool:
	if links is not Array or links.size() > MAX_PLAYERS:
		return false
	var seen := {}
	for sample in links:
		if sample is not Dictionary or not valid_id(sample.get("id")) or int(sample.id) in seen \
				or not _whole(sample.get("ms"), 0, 9999):
			return false
		seen[int(sample.id)] = true
	return true


static func valid_options(options: Dictionary) -> bool:
	var split_controls: bool = options.get("mode") in ["pairs", "trios"]
	var event: Variant = options.get("event", "")
	return (
		_whole(options.get("rounds"), 1, 10) and int(options.rounds) in ROUNDS
		and StartRules.valid(options.get("start_rules", {}))
		and valid_schedule(options.get("schedule", []), int(options.rounds))
		and _whole(options.get("bots"), 0, MAX_BOTS)
		and _whole(options.get("level", 1), 0, 2)
		and _whole(options.get("mods"), 0, Rules.MAX_MODS) and Rules.valid_mods(int(options.mods))
		and event in Events.IDS and not (int(options.mods) & Events.blocked(event, split_controls))
		and options.get("swap") is bool
		and (not options.swap or Events.allows_swap(event))
		and (event != "double" or options.get("mode", "pairs") == "pairs")
		and (event != "journey" or (int(options.rounds) >= 3 and (int(options.mods) & Rules.DAMAGE_MASK)))
		and Rules.valid_roles(int(options.mods), options.swap)
		and _valid_plan(options)
		and (not options.has("mode") or (options.mode is String and not (int(options.mods) & Rules.crew_block(options.mode))
			and (split_controls or (not options.swap and event != "relay"))))
	)


static func _valid_plan(options: Dictionary) -> bool:
	var ids: Variant = options.get("playlist", [])
	var cut: Variant = options.get("knockout", false)
	if ids is not Array or cut is not bool:
		return false
	if cut and (options.get("mode", "classic") != "classic" or options.rounds < 3 or options.get("event", "") in ["teams", "journey"]):
		return false
	if ids.is_empty():
		return true
	if ids.size() != options.rounds or options.rounds == 1:
		return false
	var mode: Variant = options.get("mode", "classic")
	for id in ids:
		if id is not String or id not in Events.IDS or id == "journey" or (cut and id == "teams"):
			return false
		if (id == "double" and mode != "pairs") or (id == "relay" and mode not in ["pairs", "trios"]):
			return false
		if int(options.mods) & Events.blocked(id, mode in ["pairs", "trios"]) or (options.swap and not Events.allows_swap(id)):
			return false
	return true


static func _valid_bracket(message: Dictionary) -> bool:
	if not message.get("knockout", false):
		return not message.has("bracket")
	var b: Variant = message.get("bracket")
	if b is not Dictionary or not _whole(b.get("winner"), 0, MAX_GRID_ID):
		return false
	for key in ["semis", "final"]:
		if b.get(key) is not Array or b[key].size() != (4 if key == "semis" else 2):
			return false
		var seen := {}
		for i in b[key].size():
			var v: Variant = b[key][i]
			if not _whole(v, 0, MAX_GRID_ID) or int(v) in seen:
				return false
			b[key][i] = int(v)
			if int(v) != 0:
				if key == "final" and int(v) not in b.semis.slice(i * 2, i * 2 + 2):
					return false
				seen[int(v)] = true
	b.winner = int(b.winner)
	return b.winner == 0 or b.winner in b.final


static func valid_schedule(value: Variant, rounds: int) -> bool:
	if value is not Array:
		return false
	if value.is_empty():
		return true
	if value.size() != rounds or rounds == 1:
		return false
	for id in value:
		if id is not String or id not in Data.tracks:
			return false
	return true


static func valid_vote(track: Variant) -> bool:
	return track is String and (track in ["", "random"] or track in Data.tracks)


static func _valid_driver(driver: Variant, low: int, high: int) -> bool:
	if (
		driver is not Dictionary or not _whole(driver.get("id"), low, high)
		or driver.get("name") is not String or driver.name.is_empty() or driver.name.length() > 16
		or not Data.cars.has(driver.get("car"))
		or not _whole(driver.get("paint"), 0, Data.PAINTS.size() - 1)
		or not _whole(driver.get("style", 0), 0, MAX_STYLE)
	):
		return false
	if driver.has("card"):
		var card: Variant = driver.card
		if (card is not Dictionary or card.size() != 5 or not _whole(card.get("color"), 0, 4)
			or not _whole(card.get("title"), 0, 7) or not _whole(card.get("races"), 0, 9999999)
			or not _whole(card.get("wins"), 0, int(card.races)) or not _whole(card.get("rams"), 0, 9999999)):
			return false
		for key in card:
			card[key] = int(card[key])
	driver.id = int(driver.id)
	driver.paint = int(driver.paint)
	driver.style = int(driver.get("style", 0))
	return true


static func _valid_cup(message: Dictionary) -> bool:
	var standings: Variant = message.get("standings", [])
	var played: Variant = message.get("played", [])
	if message.has("team_scores"):
		var scores = message.team_scores
		if message.get("event") != "teams" or scores is not Array or scores.size() != 2:
			return false
		for n in scores:
			if not _whole(n, 0, 101 * int(message.rounds)):
				return false
		if int(scores[0]) + int(scores[1]) > 101 * int(message.rounds):
			return false
	if (
		not _whole(message.get("round"), 1, int(message.rounds))
		or not _valid_bracket(message)
		or (message.get("playlist", []).size() > 0 and message.playlist[int(message.round) - 1] != message.get("event", ""))
		or standings is not Array or standings.size() > MAX_GRID_ID
		or played is not Array or played.size() > message.rounds
	):
		return false
	for route in played:
		if not Data.valid_route(route):
			return false
	var seen := {}
	for entry in standings:
		if (
			entry is not Dictionary or not _whole(entry.get("id"), 1, MAX_GRID_ID)
			or int(entry.id) in seen or entry.get("name") is not String
			or entry.name.is_empty() or entry.name.length() > 16
			or not _whole(entry.get("points"), 0, int(message.rounds) * 25)
			or not _whole(entry.get("wins"), 0, int(message.rounds))
		):
			return false
		entry.id = int(entry.id)
		entry.points = int(entry.points)
		entry.wins = int(entry.wins)
		seen[entry.id] = true
	return true


static func valid_case(value: Variant, grid: Array) -> bool:
	if (value is not Dictionary or not _whole(value.get("at_ms"), 0, MAX_TIME_MS)
		or not _whole(value.get("left"), 1, MAX_GRID_ID) or not _whole(value.get("right"), 1, MAX_GRID_ID)
		or value.left == value.right or not _whole(value.get("voted"), 0, (1 << MAX_PLAYERS) - 1)
		or value.get("votes") is not Array or value.votes.size() != 3):
		return false
	var total := 0
	for count in value.votes:
		if not _whole(count, 0, MAX_PLAYERS):
			return false
		total += int(count)
	for i in MAX_PLAYERS:
		total -= (int(value.voted) >> i) & 1
	if total != 0:
		return false
	for key in ["left", "right", "at_ms", "voted"]:
		value[key] = int(value[key])
	return grid.any(func(c): return c.id == value.left) and grid.any(func(c): return c.id == value.right)


# Drawings in progress may have temporary overlaps. Only check the bounded
# data format here. The room's selected track still undergoes a full build.
static func valid_sheet(sheet: Variant) -> bool:
	return (sheet is Dictionary and _whole(sheet.get("revision"), 1, 2147483647)
		and valid_id(sheet.get("author")) and sheet.get("track") is String
		and Data.Blueprint.new().read(sheet.track))


static func valid_room(message: Dictionary, local_id: int) -> bool:
	if (
		message.get("code") is not String or not valid_code(message.code) or message.get("listed", false) is not bool
		or not valid_id(message.get("capacity")) or message.capacity < 2
		or message.get("players") is not Array
		or message.players.size() > message.capacity
		or not valid_id(message.get("host"))
		or message.get("phase") not in ["lobby", "intro", "countdown", "racing", "results"]
		or (message.has("sheet") and (message.phase != "lobby" or not valid_sheet(message.sheet)))
		or not Data.valid_route(message.get("track"))
		or not valid_id(message.get("laps")) or message.laps > 5
		or message.get("mode") not in Crew.MODES or message.get("adaptive") is not bool
		or message.capacity > Crew.capacity(message.mode)
		or not _whole(message.get("revision"), 0, 2147483647)
		or not valid_options(message) or not _valid_cup(message)
	):
		return false
	var watchers: Variant = message.get("watchers", [])
	var bots: Variant = message.get("grid", [])
	if (
		watchers is not Array or message.players.size() + watchers.size() > message.capacity
		or (message.phase == "lobby" and not watchers.is_empty())
		or bots is not Array or bots.size() > message.bots
	):
		return false

	# Capacity limits the number of people. A crew returning to Classic can
	# have sparse seats up to 20 even though the new capacity is 10.
	var highest_id := int(message.capacity)
	if message.mode == "classic" and highest_id == Crew.MAX_CARS:
		highest_id = MAX_PLAYERS
	var occupied := {}
	var warm := 0
	for player in message.players + watchers:
		if (
			not _valid_driver(player, 1, highest_id) or player.id in occupied
			or player.get("quiet", false) is not bool
			or player.get("practice", false) is not bool or player.get("loading", false) is not bool
			or player.get("ready") is not bool or player.get("online") is not bool
			or not valid_id(player.get("team"))
			or not _whole(player.get("controls"), 0, Crew.ALL)
			or not valid_vote(player.get("vote", ""))
		):
			return false
		if player.get("loading", false) and (
			message.phase != "lobby" or player.ready or not player.online or player.get("practice", false)
		):
			return false
		if player.get("practice", false):
			warm += 1
			if warm > Crew.MAX_CARS or message.phase != "lobby" or player.ready or not player.online:
				return false
		player.team = int(player.team)
		player.controls = int(player.controls)
		if player.has("blind_driver"):
			if (not Crew.guided(message.mode) or player.team != player.id
				or not valid_id(player.blind_driver)
				or (message.phase == "lobby" and player.blind_driver != player.id)):
				return false
			player.blind_driver = int(player.blind_driver)
		occupied[player.id] = player.online
	if (
		not occupied.get(local_id, false) or not occupied.get(int(message.host), false)
		or not Crew.valid(message.mode, message.players)
	):
		return false
	for captain in message.players:
		if captain.has("blind_driver") and Crew.team_id(message.players, captain.blind_driver) != captain.id:
			return false
	for watcher in watchers:
		if watcher.ready or watcher.team != watcher.id or watcher.controls != Crew.ALL or watcher.has("blind_driver"):
			return false
	var human_cars := Crew.sizes(message.mode, message.players.size()).size()
	if bots.size() != mini(int(message.bots), Crew.MAX_CARS - human_cars):
		return false
	for bot in bots:
		if not _valid_driver(bot, MAX_PLAYERS + 1, MAX_GRID_ID) or bot.id in occupied:
			return false
		occupied[bot.id] = true
	return true


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and value >= low and value <= high and value == int(value)


static func valid_sequence(value: Variant) -> bool:
	return _whole(value, 1, 2147483647)


static func valid_echoes(value: Variant) -> bool:
	if value is not Array or value.size() > 4:
		return false
	for pose in value:
		if pose is not Array or pose.size() != 4:
			return false
		for axis in pose:
			if not (axis is float or axis is int) or not is_finite(axis) or absf(axis) > 10000.:
				return false
	return true


static func valid_snapshot(frame: Dictionary) -> bool:
	if (
		frame.get("phase") not in ["intro", "countdown", "racing", "results"]
		or not _whole(frame.get("tick"), 0, 2147483647)
		or not Disasters.valid(frame.get("director", {}), int(frame.tick))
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
			car is not Dictionary or not _whole(car.get("id"), 1, MAX_GRID_ID) or int(car.id) in occupied
			or car.get("auto_drive", false) is not bool or not Rules.valid_state(car, int(frame.tick))
			or (car.has("echoes") and not valid_echoes(car.echoes))
			or not _whole(car.get("job", 0), 0, MAX_PLAYERS) or car.get("opposite", false) is not bool
			or not _whole(car.get("meter", 0), 0, MAX_TIME_MS) or not _whole(car.get("until", 0), 0, 2147483647)
			or car.get("braking") is not bool or car.get("offroad") is not bool
			or not _whole(car.get("lap"), 1, 5) or not _whole(car.get("gate"), 0, 7)
			or not _whole(car.get("checkpoint"), 0, 7) or not _whole(car.get("place"), 1, frame.cars.size())
			or (places & (1 << int(car.place))) != 0
			or not _whole(car.get("recoveries"), 0, 2147483647)
			or not _whole(car.get("finish_ms"), -1, MAX_TIME_MS)
			or (frame.phase == "results" and car.finish_ms == 0)
			or not _whole(car.get("seq"), 0, 2147483647)
			or car.seq != (frame.acks[int(car.id) - 1] if car.id <= MAX_PLAYERS else 0)
			or not _whole(car.get("swap_tick", 0), 0, 2147483647)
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
		car.opposite = car.get("opposite", false)
		for key in ["job", "meter", "until"]:
			car[key] = int(car.get(key, 0))
		car.place = int(car.place)
		car.finish_ms = int(car.finish_ms)
		car.recoveries = int(car.recoveries)
		car.seq = int(car.seq)
		car.held = held
		car.swap_tick = int(car.get("swap_tick", 0))
		if car.swap_tick and (car.swap_tick < frame.tick or car.swap_tick > frame.tick + 180):
			return false
		if frame.phase == "results":
			var impacts: Variant = car.get("impacts", [])
			if impacts is not Array or (impacts.size() != 0 and impacts.size() != MAX_GRID_ID + 1):
				return false
			for count in impacts:
				if not _whole(count, 0, MAX_TIME_MS):
					return false
			for key in AWARDS:
				if not _whole(car.get(key, 0), 0, MAX_TIME_MS):
					return false
				car[key] = int(car.get(key, 0))
		places |= 1 << car.place
		occupied[car.id] = true
	return true
