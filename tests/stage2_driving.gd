extends SceneTree
## Synthetic states, including three circuit-v2 vectors from the pinned Go worker.
const Heat := preload("res://client/lab/exhibition.gd")
const Race := preload("res://client/lab/exhibition_race.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Stage2Pilot := preload("res://client/lab/stage2_pilot.gd")
const Policy := preload("res://client/lab/policy.gd")
const Packs := preload("res://tests/stage2_policy.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
var _errors := 0


class Probe extends Policy:
	var calls := 0
	var output := PackedFloat32Array([.4, .7, 1.])

	func predict(_obs: PackedFloat32Array) -> PackedFloat32Array:
		calls += 1
		return output


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(414)
	root.get_node("Profile").persistent = false
	_parity()
	_grid()
	_stock()
	_controls()
	_tactics()
	_contact()
	_sectors()
	_finish()
	print("Stage 2 observations, controls and exhibition grid: %d failures" % _errors)
	quit(int(_errors > 0))


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_errors += 1


func _corner() -> Dictionary:
	var track: Dictionary = Data.tracks.tide
	var s := Drive.grid(track.path, 1, track)
	s.merge({
		"x": .82125952765, "y": .0021, "z": -107.39101985739, "yaw": .18892665515,
		"vx": -5.18948057831, "vz": -12.49777145444, "yaw_rate": -.61, "steer": .37,
		"progress": .06489864865, "_previous": .06489864865, "_gates": 1, "_race_ticks": 1234,
	}, true)
	s.near = Drive.road_project(s, track, 38)
	return s


func _parity() -> void:
	var draft := Heat.Draft.new()
	var race := Race.new(Heat.new(draft))
	_observation(race.challenger, race.cars[0], Data.cars.grt, [
		0, 0, 0, 0, -.381818175, .275, 0, 0, 0, 0, 0, 0, .009973668, .289759994,
		.74, .51, .722222209, .15, 0, 1, 0, .964398742, 0, .834208071, 0, .771717608,
		0, 0, 0, 0, 0, -.24545455, 0, 0,
	])
	race.challenger._best = .06589864865
	_observation(race.challenger, _corner(), Data.cars.grt, [
		.33125, -.1375, -.060478877, -.1525, .149090916, .275, -.000894451, 0, 0, 0,
		.064898647, .065898649, .198368475, 1, .74, .51, .722222209, .15, .057127777,
		.201082870, .061144821, .195904627, .268360913, .647682011, .327657014, .232850790,
		.042715959, .001788908, .112879142, .291917443, .290492237, -.24545455, .37, 1,
	])
	draft.track = "mesa"
	draft.reverse = true
	draft.swapped = true
	draft.models[Heat.Seat.BOT] = "tofu"
	race = Race.new(Heat.new(draft))
	_observation(race.challenger, race.cars[0], Data.cars.tofu, [
		0, 0, 0, 0, .403846145, .26, 0, 0, 0, 0, 0, 0, .009979828, .795712173,
		.63, .49, .680555582, .15, 0, .93629986, 0, .861466408, 0, .711822569, 0,
		.412745208, 0, 0, 0, 0, .232193738, .259615391, 0, 0,
	])


func _observation(pilot: Stage2Pilot, state: Dictionary, car: Dictionary, expected: Array) -> void:
	var actual := pilot.observation(state, car)
	var labels := Policy.FEATURES.split(" ")
	_check(actual.size() == 34 and expected.size() == 34, "observation width")
	for i in expected.size():
		_check(absf(actual[i] - expected[i]) < .0001, "%s: %s vs %s" % [labels[i], actual[i], expected[i]])


func _start(race: Race) -> void:
	race.skip_intro()
	for i in 180:
		race.step(Vector2.ONE, true)
	_check(race.frame.phase == "racing" and race.frame.time_ms == 0, "shared green light")


func _grid() -> void:
	var draft := Heat.Draft.new()
	draft.track = "mesa"
	draft.reverse = true
	draft.models = ["grt", "egg", "bus"]
	for mode: Heat.Mode in Heat.Mode.values():
		draft.mode = mode
		for swap in [false, true]:
			draft.swapped = swap
			var heat := Heat.new(draft)
			var race := Race.new(heat)
			var observer := mode == Heat.Mode.WATCH
			_check(race.human_count == int(not observer) and race.track == Data.reversed.mesa, "seats and route")
			_check(race.cars.size() == draft.grid().size() and race.players == heat.config.drivers, "complete roster")
			_check(not race.adaptive and not heat.has_next() and race.laps == 1, "one fixed lap")
			_check((race.challenger == null) == (mode == Heat.Mode.PRO), "optional challenger")
			for i in race.cars.size():
				var seat: int = draft.grid()[i]
				_check(race._model(i) == Data.cars[draft.models[seat]], "factory model for each driver")
				_check(race.cars[i]._start_place == draft.slots().find(str(i)) + 1, "custom grid order")
				if seat == Heat.Seat.PRO:
					var pro := race._pilots[i - race.human_count]
					_check(pro.get_script() == Pilot and pro.caution == .15 and pro._level == 1, "original Quick Pro")
			_start(race)
			race.tune = 3
			race.step(Vector2(-1, -1), true)
			_check(race.frame.resolving == observer, "only observers can fast-forward before a finish")
			_check(race.cars[0].tune == (0 if observer else 3), "no spectator tuning")
			for i in race.cars.size():
				var bot := i >= race.human_count
				_check((race.cars[i].throttle > 0) == bot and race.cars[i].handbrake != bot, "input ownership")
			race.fast_finish = true
			race.step(Vector2.ZERO, false)
			_check((race.cars[0]._race_ticks > 2) == observer, "watch speed respects active driver")


func _stock() -> void:
	var draft := Heat.Draft.new()
	_check(draft.policy.read(Packs.pack({"kind": "stock", "action": [0]})) == OK, "load stock reference")
	var first := Race.new(Heat.new(draft))
	draft.swapped = true
	var second := Race.new(Heat.new(draft))
	_start(first)
	_start(second)
	for tick in 130:
		first.step(Vector2(-1., 1.), true)
		second.step(Vector2.ZERO, false)
		for i in 2:
			var a := first.cars[i]
			var b := second.cars[1 - i]
			if first._inputs[i] != second._inputs[1 - i] or a.x != b.x or a.z != b.z or a._gates != b._gates:
				_check(false, "stock pack diverged from Quick Pro on lane %d, tick %d" % [i + 1, tick])
				return
	_check(first.cars[0]._gates == 1 and first.cars[1]._gates == 1, "both pilots clear the start hoop")


func _controls() -> void:
	var draft := Heat.Draft.new()
	var probe := Probe.new()
	probe.mode = "direct"
	draft.policy = probe
	var race := Race.new(Heat.new(draft))
	_start(race)
	for i in 6:
		race.step(Vector2.ZERO, false)
		_check(race._inputs[0].is_equal_approx(Vector2(.4, .7)) and race.cars[0].handbrake, "held direct action")
		_check(race.challenger.direct_axes == race._inputs[0], "spectators see the held steering and throttle")
		probe.output = PackedFloat32Array([-.5, -.1, 0.])
	_check(probe.calls == 1, "one inference per six simulation ticks")
	race.step(Vector2.ONE, true)
	_check(probe.calls == 2 and race._inputs[0].is_equal_approx(Vector2(-.5, -.1))
		and not race.cars[0].handbrake, "direct signed throttle and brake threshold")
	probe.output = PackedFloat32Array([NAN, 0., 1.])
	for i in 12:
		race.step(Vector2.ZERO, false)
	_check(race.challenger.degraded and probe.calls == 3 and race.cars[0].throttle > 0
		and not race.cars[0].handbrake, "invalid output switches permanently to stock for this heat")
	for kind in Policy.ACTORS:
		draft.policy = Policy.new()
		_check(draft.policy.read(Packs.actor(kind)) == OK, "read " + kind)
		race = Race.new(Heat.new(draft))
		_start(race)
		race.step(Vector2.ZERO, false)
		_check(race.cars[0].throttle > 0 and not race.challenger.degraded, "synthetic launch " + kind)


func _tactics() -> void:
	var track: Dictionary = Data.tracks.tide
	var limits := Pilot.speed_plan(track)
	var original := limits.duplicate()
	var pro := Pilot.new(1, 1, track, limits)
	pro.set_grid(0, 3)
	var policy := Policy.new()
	_check(policy.read(Packs.pack({"mode": "line", "action": [1., 1.]})) == OK, "line pack")
	var pilot := Stage2Pilot.new(1, track, limits, policy)
	var s := _corner()
	s.vx *= .65
	s.vz *= .65
	var stock := pro.input_for(s, Data.cars.grt, Race.STEP, [s])
	var tuned := pilot.input_for(s, Data.cars.grt, Race.STEP, [s])
	_check(tuned.y > stock.y and pilot._lane > pro._lane, "eligible speed and line bias")
	_check(pilot.speed_bias == .08 and pilot.line_offset == .75, "report the bounded request before steering")
	_check(pilot._limits == original and limits == original and pilot._home_lane == pro._home_lane, "restore plan")
	for field in ["protect", "air", "stun", "fall", "_gates", "recoveries"]:
		var state := s.duplicate()
		state[field] = 0 if field == "_gates" else 1
		var command := pilot.input_for(state, Data.cars.grt, Race.STEP, [state])
		var expected := pro.input_for(state, Data.cars.grt, Race.STEP, [state])
		_check(command == expected and pilot._lane == pro._lane, "stock controls during " + field)
		_check(pilot.speed_bias == 0.0 and pilot.line_offset == 0.0, "no stale request during " + field)
	s.recoveries = 1
	_check(not pilot._corner_open(s), "retry approach remains protected after protection expires")
	pilot = Stage2Pilot.new(1, track, limits, policy)
	s.recoveries = 0
	s.near.segment = track.ramps[0] - 1
	pilot._limits.fill(10)
	_check(not pilot._corner_open(s), "ramp approach overrides both actions")
	s.near.segment = 38
	pilot._limits[39] = 18.
	_check(not pilot._corner_open(s), "guard both samples of the speed plan")


func _contact() -> void:
	var draft := Heat.Draft.new()
	for pace in [true, false]:
		draft.pace = pace
		var race := Race.new(Heat.new(draft))
		_start(race)
		var a := race.cars[0]
		var b := race.cars[1]
		b.x = a.x + 1.
		a.vx = 6.
		b.vx = -6.
		race.step(Vector2.ZERO, false)
		_check((a.contacts > 0 and b.contacts > 0) != pace, "contact toggles physical hits")
		_check((race._pilots[1]._lane == race._pilots[1]._home_lane) == pace, "traffic changes lane only in contact")


func _approach(race: Race, index: int) -> void:
	var path: PackedVector2Array = race.track.path
	var normal := (path[(index + 1) % path.size()] - path[index - 1]).normalized()
	for car in race.cars:
		var point: Vector2 = path[index] - normal * (.07 * car.id)
		car.x = point.x
		car.z = point.y
		car.y = race.track.heights[index]
		car.yaw = atan2(-normal.x, -normal.y)
		car.vx = normal.x * 18.
		car.vz = normal.y * 18.
		car.vy = 0.
		car.air = 0.
		car.near = Drive.road_project(car, race.track, index)
		car._previous = Drive.progress(path, car.near)


func _sectors() -> void:
	# Place cars just before each ring. Let the ordinary road and gate checks
	# accept each crossing, without running a benchmark lap.
	var draft := Heat.Draft.new()
	for reverse in [false, true]:
		draft.reverse = reverse
		var race := Race.new(Heat.new(draft))
		var path: PackedVector2Array = race.track.path
		_start(race)
		for lip in race.track.ramps:
			_approach(race, lip)
			race.step(Vector2.ZERO, false)
			for car in race.cars:
				_check(car.air == Race.STEP and car.fall == 0., "real takeoff for both lanes")
		for gate in range(Drive.GATES + 1):
			var index := (gate * path.size() / Drive.GATES) % path.size()
			_approach(race, index)
			race.frame.tick = Race.COUNTDOWN + gate * 600
			for car in race.cars:
				car._race_ticks = gate * 600
			race.fast_finish = gate == 3
			race.step(Vector2.ZERO, false)
			for car in race.cars:
				var times := race.crossings[car.id]
				_check(car._gates == gate + 1 and times.size() == gate, "one split per accepted gate %d" % gate)
				if gate > 0 and not times.is_empty():
					_check(abs(times[-1] - (gate * 10000 + 4 * car.id)) <= 1, "fractional crossing %d" % gate)
			if reverse and gate == 4:
				race.reset_car(0)
				race.step(Vector2.ZERO, false)
				_check(race.crossings[1].size() == gate, "recovery preserves splits")
		for car in race.cars:
			_check(car.finish_ms > 0 and car.finish_ms == race.crossings[car.id][-1], "finish agrees with splits")
		if reverse:
			_check(race.pace_times().is_empty(), "a reset excludes the heat from paired times")
		else:
			_check(race.pace_times() == {1: race.cars[0].finish_ms, 2: race.cars[1].finish_ms},
				"matched, complete laps retain both times by driver")
			race._launches[2] -= 1
			_check(race.pace_times().is_empty(), "missing takeoff excludes the heat")
			race._launches[2] += 1
			race.challenger.degraded = true
			_check(race.pace_times().is_empty(), "stock fallback excludes the heat")


func _finish() -> void:
	var draft := Heat.Draft.new()
	var race := Race.new(Heat.new(draft))
	_start(race)
	for s in race.cars:
		s._gates = 8
		s.z = .1 if s.id == 2 else .2
		s.vz = -18.
	race.step(Vector2.ZERO, false)
	_check(race.frame.phase == "results" and race.cars[1].place == 1 and race.cars[0].place == 2
		and race.cars[0].finish_ms > race.cars[1].finish_ms, "both bots finish on the shared clock")
	race = Race.new(Heat.new(draft))
	_start(race)
	race.frame.tick = race._frame_limit - 1
	race.step(Vector2.ZERO, false)
	_check(race.frame.phase == "results" and race.cars.all(func(s): return s.finish_ms < 0)
		and race.pace_times().is_empty(), "bounded DNF without paired times")
