extends SceneTree
## Full real-time multiplayer test. Start the server first or set SLIMMY_SERVER_URL.
## Both clients use OnlineRace for local prediction, input transmission and display.
const Session := preload("res://client/network/game_session.gd")
const OnlineRace := preload("res://client/driving/online_race.gd")
const Drive := preload("res://client/driving/drive_model.gd")

var _host := Session.new()
var _guest := Session.new()
var _errors: Array[String] = []
var _impacts := [false, false]
var _moved := [false, false]
var _predicted_motion := [false, false]
var _airborne := [false, false]
var _gates := [0, 0]
var _fall := [false, false]
var _grass := [false, false]
var _reset_sent := false


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _run() -> void:
	create_timer(100.0).timeout.connect(func(): _fail("global timeout"))
	for session in [_host, _guest]:
		root.add_child(session)
		session.error_received.connect(_errors.append)
	_host.snapshot_received.connect(_observe.bind(0))
	_guest.snapshot_received.connect(_observe.bind(1))
	_host.create_room("Left", "grt", 0)
	if not await _until("create", func(): return _host.players.size() == 1):
		return
	_guest.join_room("Right", _host.room_code, "grt", 1)
	if not await _until("join", func(): return _guest.players.size() == 2 and _host.players.size() == 2):
		return
	_host.set_circuit("tide", 1)
	if not await _until("settings", func(): return _host.laps == 1 and _guest.laps == 1):
		return
	_host.set_ready(true)
	_guest.set_ready(true)
	if not await _until("ready", func(): return _host.players.all(func(p): return p.ready)):
		return
	_host.start_race()
	var countdown := func():
		return _host.snapshot.get("phase") == "countdown" and _guest.snapshot.get("phase") == "countdown"
	if not await _until("countdown", countdown):
		return
	var left := OnlineRace.new(_host)
	var right := OnlineRace.new(_guest)
	if left.frame.time_ms >= 0 or right.frame.time_ms >= 0 or left.frame.cars.size() != 2:
		_fail("invalid grid")
		return
	var started := func():
		return _host.snapshot.get("phase") == "racing" and _guest.snapshot.get("phase") == "racing"
	if not await _until("start", started):
		return
	var deadline := Time.get_ticks_msec() + 85_000
	while _host.snapshot.get("phase") != "results" or _guest.snapshot.get("phase") != "results":
		if not _errors.is_empty() or Time.get_ticks_msec() >= deadline:
			_fail("race")
			return
		await physics_frame
		_drive(left, 0)
		_drive(right, 1)
		if not _reset_sent and _impacts[1]:
			right.reset_car()
			_reset_sent = true
	if _host.snapshot != _guest.snapshot or _host.snapshot.cars.size() != 2:
		_fail("result disagreement")
		return
	var results: Array = _host.snapshot.cars
	if not _impacts[0] or not _impacts[1] or results[0].hits + results[1].hits < 1:
		_fail("missing car-to-car impact")
		return
	if results[0].penalty_ms != 2000 or results[1].penalty_ms != 2000 or results[0].place == results[1].place:
		_fail("bad penalty or placement")
		return
	for i in 2:
		var car: Dictionary = results[i]
		if not _airborne[i] or not _fall[i] or not _grass[i] or _gates[i] != 255:
			_fail("missing ramp, fall, grass or gate on client %d" % i)
			return
		if not _moved[i] or not _predicted_motion[i] or car.finish_ms <= 0 or car.progress != 1.0 or car.seq < 100:
			_fail("driver %d failed to finish" % i)
			return
	if not _host.is_host() or _guest.is_host():
		_fail("unexpected authority change")
		return
	_host.rematch()
	if not await _until("rematch", func(): return _host.phase == "lobby" and _guest.phase == "lobby"):
		return
	if _host.players != _guest.players or _host.players.any(func(p): return p.ready):
		_fail("rematch roster")
		return
	_host.leave_room()
	_guest.leave_room()
	if not await _until("leave", func(): return _host._socket == null and _guest._socket == null):
		return
	print("Online race passed. Times %d / %d ms, impacts %d" % [
		results[0].finish_ms, results[1].finish_ms, results[0].hits + results[1].hits,
	])
	quit(0)


func _observe(frame: Dictionary, client: int) -> void:
	if frame.cars.size() != 2:
		return
	var a: Dictionary = frame.cars[0]
	var b: Dictionary = frame.cars[1]
	# The guest must request recovery. An accidental second fall would
	# otherwise produce the same two-second penalty as a manual reset.
	if b.fall > 0.0 or (b.penalty_ms > 0 and not _reset_sent):
		_errors.append("unexpected guest recovery")
	if a.penalty_ms > 2000 or b.penalty_ms > 2000:
		_errors.append("extra recovery")
	if frame.time_ms > 8000 and (a.penalty_ms == 0 or b.penalty_ms == 0):
		_errors.append("opening recoveries did not complete")
	if a.offroad:
		_grass[client] = true
	if a.fall > 0.1 and a.vy < 0:
		_fall[client] = true
	if a.air > 0.12 and a.fall == 0 and a.vy > 0:
		_airborne[client] = true
	_gates[client] |= 1 << int(a.gate)
	if a.crash > 0.0 and b.crash > 0.0 and a.hits + b.hits > 0:
		_impacts[client] = true


func _drive(race: OnlineRace, i: int) -> void:
	var car: Dictionary = race.frame.cars[i]
	var side := 1.0 if i == 0 else -1.0
	# Steer together, then send the host over the edge. The host must get a
	# checkpoint recovery while the guest requests one through GameSession.
	# The controller reads only the visible simulated car and road geometry.
	if not _impacts[i] and race.frame.time_ms < 2200:
		race.step(Vector2(0.64 * side, 1.0), false)
		return
	if car.penalty_ms == 0:
		race.step(Vector2(-1, 1) if i == 0 and not _fall[0] else Vector2.ZERO, false)
		return
	var speed := Vector2(car.vx, car.vz).length()
	var position := Vector2(car.x, car.z)
	race.step(_follow_course(car, race.track.path, speed), false)
	# A local physics step should advance the visible car between snapshots
	# with outstanding input, before the round trip to the server completes.
	var session: Session = _host if i == 0 else _guest
	if session.sequence > car.get("seq", 0) and position.distance_to(Vector2(car.x, car.z)) > 0.01:
		_predicted_motion[i] = true
	if speed > 10.0 and car.z < -20.0:
		_moved[i] = true


# Mirror the Go test driver so rival AI tuning cannot change the network test.
func _follow_course(car: Dictionary, path: PackedVector2Array, speed: float) -> Vector2:
	var near := Drive.nearest(car, path)
	var point: float = near.segment + near.t
	var aim := point + 2.6 + speed * 0.44
	var k := floori(aim) % path.size()
	var target := path[k].lerp(path[(k + 1) % path.size()], aim - floorf(aim))
	var front := Drive.forward(car.yaw)
	var angle := front.angle_to(target - Vector2(car.x, car.z))
	var slip := front.angle_to(Vector2(car.vx, car.vz)) if speed > 1.0 else 0.0
	var steer := clampf((angle - 0.65 * slip) * 2.3 - 0.12 * car.steer, -1.0, 1.0)
	# Brake before the turn. Estimate curvature from six 2.8 m samples.
	var a := floori(point + speed * 0.22) % path.size()
	var b := (a + 6) % path.size()
	var start := path[(a + 1) % path.size()] - path[a]
	var end := path[(b + 1) % path.size()] - path[b]
	var bend := absf(start.angle_to(end)) / 16.8
	var target_speed := minf(20.0, sqrt(4.1 / maxf(0.001, bend)))
	var throttle := clampf((target_speed - speed) * 0.55 + 0.1, -1.0, 1.0)
	return Vector2(steer, throttle)


func _until(step: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while _errors.is_empty() and not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not condition.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	print("Race progress ", _host.snapshot.get("cars", []))
	push_error("Online race failed at %s, phases %s / %s, states %s / %s, hosts %d / %d, errors %s" % [
		step, _host.phase, _guest.phase, _host.state, _guest.state, _host.host_id, _guest.host_id, _errors,
	])
	quit(1)
