extends SceneTree
## Real WebSocket co-op race. Requires a server with at least three seats.
const Session := preload("res://client/network/game_session.gd")
const Race := preload("res://client/driving/online_race.gd")
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")

var _host := Session.new()
var _mate := Session.new()
var _captain := Session.new()
var _seats := [_host, _mate, _captain]
var _races: Array[Race] = []
var _errors: Array[String] = []
var _horns: Array[int] = []


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func(): _fail("global timeout"))
	for seat in _seats:
		root.add_child(seat)
		seat.error_received.connect(_errors.append)
	_host.create_room("Gas", "grt", 0)
	if not await _until("create", func(): return _host.players.size() == 1):
		return
	_mate.join_room("Left", _host.room_code, "comet", 3)
	if not await _until("join", func(): return _host.players.size() == 2 and _mate.players.size() == 2):
		return
	_host.set_rules("pairs", false)
	if not await _until("pairs", func(): return _host.control_mask() == 19 and _mate.control_mask() == 44):
		return
	var previous := _host.revision
	_captain.join_room("Right", _host.room_code, "bison", 5)
	var regrouped := func(seat):
		return seat.players.size() == 3 and seat.revision > previous and seat.ping_ms >= 0
	if not await _until("regroup", func(): return _seats.all(regrouped)):
		return
	_host.set_rules("trios", false)
	if not await _until("trios", func(): return _seats.all(func(seat): return seat.mode == "trios")):
		return
	_mate.set_ready(true)
	if not await _until("initial ready", func(): return _host.players[1].ready):
		return
	var assignments := [
		{"id": 1, "team": 3, "controls": Crew.GAS | Crew.DRIFT},
		{"id": 2, "team": 3, "controls": Crew.BRAKE | Crew.LEFT},
		{"id": 3, "team": 3, "controls": Crew.RIGHT | Crew.RECOVER},
	]
	_host.set_crew(assignments)
	if not await _until("crew", func(): return _seats.all(func(seat): return seat.team_id() == 3)):
		return
	for seat in _seats:
		if seat.adaptive or seat.players[1].ready or seat.control_mask() != assignments[seat.player_id - 1].controls:
			_fail("assignment or ready reset")
			return
		seat.set_ready(true)
	if not await _until("ready", func(): return _host.players.all(func(p): return p.ready)):
		return
	_host.start_race()
	var countdown := func(seat): return seat.snapshot.get("phase") == "countdown"
	if not await _until("countdown", func(): return _seats.all(countdown)):
		return
	_captain.horn_received.connect(_horns.append)
	_mate.honk()
	for seat in _seats:
		var race := Race.new(seat)
		_races.append(race)
		if (race.players.size() != 1 or race.frame.cars.size() != 1 or race.players[0].id != 3
			or race.players[0].car != "bison" or race.players[0].paint != 5
			or not is_equal_approx(race.frame.cars[0].mass, Data.cars.bison.mass)):
			_fail("captain grid or model")
			return
	var racing := func(seat): return seat.snapshot.get("phase") == "racing"
	if not await _until("start", func(): return _seats.all(racing)):
		return
	if _horns != [2]:
		_fail("noncaptain horn identity")
		return
	# Give the seats different input sequence numbers, then hold both steering
	# directions and both pedals. Verify the raw merged controls on the wire.
	_host.drive(0.7, 0, false)
	_mate.drive(-0.4, -0.6, false)
	_mate.drive(-0.4, -0.6, false)
	_host.reset_car()
	var conflict := func(car):
		return car.held == 31 and car.steering == 0 and car.throttle == -0.4 and car.handbrake
	var opposing := [Vector2(1, 0.7), Vector2(-0.6, -0.4), Vector2(0.8, 1)]
	if not await _drive("opposing inputs", opposing, conflict, true):
		return
	if _host.snapshot.cars[0].penalty_ms != 0:
		_fail("recovery permission")
		return
	if not await _drive("shared movement", [Vector2(-1, 1), Vector2.DOWN, Vector2(0.2, -1)],
		func(car): return car.held == 9 and car.steering == 0.2 and car.throttle == 1 and car.vz < -1.0):
		return
	var acks: Array = _host.snapshot.acks
	if acks[0] < 2 or acks[1] < 3 or acks[2] < 1 or acks[2] != _host.snapshot.cars[0].seq:
		_fail("independent seat acknowledgements")
		return
	_captain._socket.close(-1)
	var offline := func():
		return _captain.state == "reconnecting" and _host.control_mask() == 25 and _mate.control_mask() == 38
	if not await _until("captain offline", offline):
		return
	# Make the outage deterministic even on a heavily loaded CI machine.
	_captain.set_process(false)
	_mate.reset_car()
	if not await _drive("takeover", [Vector2(0.9, 1), Vector2.ZERO, Vector2.ZERO],
		func(car): return car.id == 3 and car.penalty_ms == 2000 and car.steering == 0.9):
		return
	_captain.set_process(true)
	var resumed := func():
		return (_captain.ping_ms >= 0 and _captain.control_mask() == 40
			and _host.control_mask() == 17 and _mate.control_mask() == 6)
	if not await _until("resume", resumed):
		return
	if not await _drive("restore", [Vector2(1, 1), Vector2.ZERO, Vector2(0.35, -1)],
		func(car): return car.steering == 0.35 and car.throttle == 1 and car.seq > acks[2]):
		return
	for seat in _seats:
		seat.leave_room()
	if not await _until("close", func(): return _seats.all(func(seat): return seat._socket == null)):
		return
	print("Three-seat shared race, opposing inputs, ownership transfer and resume passed")
	quit(0)


func _drive(stage: String, axes: Array, condition: Callable, drift := false) -> bool:
	var deadline := Time.get_ticks_msec() + 3_000
	while Time.get_ticks_msec() < deadline and _errors.is_empty():
		await physics_frame
		if not _errors.is_empty():
			break
		for i in _races.size():
			_races[i].step(axes[i], drift)
		if condition.call(_host.snapshot.cars[0]):
			return true
	_fail(stage)
	return false


func _until(stage: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 7_000
	while _errors.is_empty() and not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not condition.call():
		_fail(stage)
		return false
	return true


func _fail(stage: String) -> void:
	push_error("Shared race failed at %s, errors %s, cars %s" % [stage, _errors, _host.snapshot.get("cars")])
	quit(1)
