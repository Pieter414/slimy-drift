extends SceneTree
## Real loopback race. A late spectator becomes a driver without re-entering.
const Session := preload("res://client/network/game_session.gd")
const Race := preload("res://client/driving/online_race.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
# The stationary bot on the grid would intercept the blast via Tow Assist.
const PAIR_MODS := Rules.MAX_MODS & ~(Rules.NO_BRAKES | Rules.CREW_EXTRAS | Rules.TOW)

var _host := Session.new()
var _mate := Session.new()
var _viewer := Session.new()
var _seats := [_host, _mate, _viewer]
var _errors: Array[String] = []
var _calls := [[], [], []]
var _races: Array[Race] = []


func _initialize() -> void:
	Engine.max_fps = 100
	create_timer(85.0).timeout.connect(func(): _fail("global timeout"))
	_run.call_deferred()


func _run() -> void:
	for i in _seats.size():
		var seat: Session = _seats[i]
		root.add_child(seat)
		seat.error_received.connect(_errors.append)
		seat.callout_received.connect(func(id, word): _calls[i].append([id, word]))
	_host.create_room("Maki", "pip", 2, 17)
	if not await _until("create", _host.is_host):
		return
	var code := _host.room_code
	_host.set_circuit("tide", 2)
	if not await _until("two laps", func(): return _host.laps == 2):
		return
	_host.set_rules("pairs", false)
	if not await _until("pairs", func(): return _host.mode == "pairs"):
		return
	var options := {"bots": 1, "rounds": 3, "mods": PAIR_MODS, "swap": true, "level": 2, "event": ""}
	_host.set_options(options)
	if not await _until("party modifiers and rival", func(): return _host.options == options):
		return
	if _host.cars().size() != 2 or _host.players.size() != 1 or _host.cars()[1].id != 21:
		_fail("separate bot roster")
		return
	_mate.join_room("Bun", code, "comet", 7, 3, true)
	if not await _until("pair grid", func(): return _host.players.size() == 2 and _mate.players.size() == 2):
		return
	if _mate.spectating or _mate.players[0].style != 17 or _host.players[1].style != 3:
		_fail("driver admission or style")
		return
	_mate.choose_car("comet", 7, 390)
	if not await _until("style-only garage update", func(): return _host.players[1].style == 390):
		return
	_mate.vote("tide")
	_host.vote("tide")
	if not await _until("vote", func(): return _host.players.all(func(p): return p.get("vote") == "tide")):
		return
	var before := _host.revision
	_host.tally()
	if not await _until("ballot", func(): return _host.revision > before and _mate.revision == _host.revision):
		return
	if _mate.players.any(func(p): return p.has("vote")) or _mate.track_id != "tide":
		_fail("ballot applied and cleared")
		return
	_host.set_ready(true)
	_mate.set_ready(true)
	if not await _until("ready", func(): return _host.players.all(func(p): return p.ready)):
		return
	_host.start_race()
	if not await _until("start", func(): return _host.snapshot.get("phase") == "intro"):
		return
	_viewer.join_room("Peach", code, "bison", 3, 165, true)
	if not await _until("spectator", func(): return _viewer.spectating and not _viewer.snapshot.is_empty()):
		return
	for seat in _seats:
		var race := Race.new(seat)
		_races.append(race)
		if race.track != Data.two_way("tide", true) or race.mods != PAIR_MODS or race.players.size() != 2:
			_fail("reverse grid or modifier mismatch")
			return
		if race.course_for({"opposite": true}) != Data.two_way("tide"):
			_fail("Double Back second lap")
			return
		if race.players[0].members != [1, 2] or not race.players[1].bot or race.frame.cars.size() != 2:
			_fail("crew or spectator occupies wrong car")
			return
	if _viewer.team_id() != 0 or _viewer.control_mask() != 0 or not _viewer.finished:
		_fail("spectator permissions")
		return
	if not await _until("countdown", func(): return _seats.all(func(s): return s.phase == "countdown")):
		return
	_mate.callout("brake")
	_mate.callout("left")
	_viewer.callout("go")
	if not await _until("callouts", func(): return _calls[0].size() and _calls[1].size()):
		return
	if _calls != [[[2, "brake"]], [[2, "brake"]], []]:
		_fail("private cues and cooldown")
		return
	if not await _until("race", func(): return _seats.all(func(s): return s.phase == "racing")):
		return
	_host.honk()
	if not await _until("shared horn wave", func(): return _mate.snapshot.cars[0].blast_tick >= Race.GREEN):
		return
	_viewer._socket.close(-1)
	if not await _until("watcher disconnected", func(): return _viewer.state == "reconnecting"):
		return
	if not await _until("watcher resumed", func(): return _viewer.state == "in_room" and _viewer.spectating):
		return
	var moved := false
	var deadline := Time.get_ticks_msec() + 55_000
	while not _seats.all(func(s): return s.snapshot.get("phase") == "results"):
		if not _errors.is_empty() or Time.get_ticks_msec() > deadline:
			_fail("sudden death")
			return
		await physics_frame
		for race in _races:
			race.step(Vector2.ZERO, false)
		if _races[2].frame.cars[1].progress > 0.001:
			moved = true
	if not moved or _viewer.sequence != 0 or _host.snapshot != _viewer.snapshot:
		_fail("bot movement or spectator output")
		return
	var table: Array = _viewer.cup.standings
	if (
		table.size() != 3 or table[0].points != 25 or table[0].wins != 1
		or _viewer.cup.played != ["tide"] or _viewer.snapshot.cars[0].honks != 1
		or _viewer.snapshot.time_ms != 30_000
	):
		_fail("award counters, sudden death clock or GP standings")
		return
	_races.clear()
	_host.rematch()
	if not await _until("rematch", func(): return _seats.all(func(s): return s.phase == "lobby")):
		return
	for seat in _seats:
		if (
			seat.cup.round != 2 or seat.cup.standings != table or seat.track_id == "tide"
			or seat.room_code != code or seat.players.size() != 3 or seat.spectating
			or seat.players[0].car != "pip" or seat.players[2].style != 165
			or seat.control_mask() == 0 or not seat.watchers.is_empty()
		):
			_fail("rematch retains points and restores three drivers")
			return
	_host.restart_cup()
	if not await _until("restart", func(): return _seats.all(func(s): return s.cup.round == 1)):
		return
	if not _viewer.cup.standings.is_empty() or not _viewer.cup.played.is_empty():
		_fail("reset championship")
		return
	for seat in _seats:
		seat.leave_room()
	if not await _until("disconnect", func(): return _seats.all(func(s): return s._socket == null)):
		return
	print("Online modifiers, bot, crew cues, late spectator, rejoin, votes and GP rematch passed")
	quit(0)


func _until(stage: String, condition: Callable) -> bool:
	var limit := Time.get_ticks_msec() + 12_000
	while _errors.is_empty() and not condition.call() and Time.get_ticks_msec() < limit:
		await process_frame
	if not _errors.is_empty() or not condition.call():
		_fail(stage)
		return false
	return true


func _fail(stage: String) -> void:
	push_error("Online party test at %s, phases %s, errors %s" % [
		stage, _seats.map(func(s): return s.phase), _errors,
	])
	quit(1)
