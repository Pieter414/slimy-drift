extends RefCounted
## A disposable branch of a sampled recording. Opponents follow the tape
## until touched, then drive under local physics. Crucially this object
## cannot publish a finish, save a run, grant rewards or contact a room.
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Events := preload("res://client/driving/events.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Chain := preload("res://client/driving/chain.gd")
const EchoLaps := preload("res://client/driving/echo_laps.gd")
const Impact := preload("res://client/replay/impact.gd")
const STEP := 1. / 60.
const REWIND_MS := 5000

var frame := {}
var track: Dictionary
var cars: Array[Dictionary] = []
var event: String
var laps: int
var index: int
var stamp: int
var origin: int
var _tape: RefCounted
var _tick: int
var mods: int
var _echoes: Array[EchoLaps] = []
var _other := {}
var _live := {}
var _bots := {}
var _plans := {}
var _strike := {}
var _rules := Events.new()


func _init(tape: RefCounted, slot: int, cursor: int) -> void:
	_tape = tape
	index = slot
	track = tape.track
	event = tape.event
	laps = tape.laps
	mods = Events.race_mods(event, tape.mods & ~(Rules.CREW_EXTRAS | Rules.BLIND_DRIVER))
	if Events.two_way(event, mods):
		_other = Events.route(track.id, event, mods, true)
	stamp = clampi(cursor, tape.start_ms, tape.end_ms)
	# A driver can finish long before the recording ends. Find their
	# last live row before rewinding. Never resurrect a DNF-only seat.
	var row: int = tape._upper(stamp) - 1
	while row >= 0 and tape._raw.decode_s32(row * tape._stride + tape.ROW + index * tape.CAR + 30) != 0:
		row -= 1
	if row < 0:
		return
	if row + 1 < tape._upper(stamp):
		stamp = tape._raw.decode_u32(row * tape._stride)
	origin = maxi(tape.start_ms, stamp - REWIND_MS)
	_strike = Impact.inspect(tape, {"id": tape.players[index].id, "ms": stamp})
	restart()


func restart() -> void:
	_tick = 0
	cars.clear()
	_live.clear()
	_bots.clear()
	_live[index] = true
	_rules = Events.new()
	frame = _tape.at(origin)
	for i in frame.cars.size():
		var recorded: Dictionary = frame.cars[i]
		var state := Drive.spawn(Vector2(recorded.x, recorded.z), recorded.yaw)
		state.id = recorded.id
		state._mission = 0
		state._laps = laps
		cars.append(state)
		_restore(i, recorded)
	frame.cars = cars
	frame.phase = "racing"
	if event == "haunted":
		_seed_echoes()


func _seed_echoes() -> void:
	# Import previous laps as sampled paths, then let the normal race
	# sampler record the new take. Never spawn a stationary solid ghost
	# from an incomplete lap in a late spectator's file.
	_echoes.clear()
	var raw: PackedByteArray = _tape._raw
	var stop: int = _tape._upper(origin)
	for i in cars.size():
		var echoes := EchoLaps.new()
		var offset: int = _tape.ROW + i * _tape.CAR
		var first_lap: int = raw[offset + 24]
		for j in stop:
			var row: int = j * _tape._stride
			var p: int = row + offset
			var lap := raw[p + 24] - 1
			if lap != echoes._index:
				echoes._index = lap
				echoes._started = 540 + roundi(raw.decode_u32(row) * .06)
			if _tape.start_ms > 200 and first_lap == lap + 1:
				continue
			echoes._laps[lap].append(Vector4(raw.decode_s16(p) * .02, raw.decode_s16(p + 2) * .02,
				raw.decode_s16(p + 4) * .02, raw.decode_s16(p + 12) * .0001))
		_echoes.append(echoes)


func course_for(s: Dictionary) -> Dictionary:
	return _other if _other and s.opposite else track


func _model(i: int) -> Dictionary:
	var slot := Rules.model_index(i, cars.size(), cars[i].lap, mods)
	return Data.cars[_tape.players[slot].car]


func _restore(i: int, sample: Dictionary) -> void:
	var s := cars[i]
	s.merge(sample, true)
	var model := _model(i)
	s.mass = model.mass
	s._capsule = model.get("capsule", Drive.CAPSULE)
	s._forklift = model.id == "fork"
	s._fridge = model.id == "fridge"
	s._mods = mods
	s._gates = (s.lap - 1) * Drive.GATES + s.checkpoint + 1
	if s.gate == 0 and s.checkpoint == 0 and s.progress == 0.:
		s._gates = 0
	s._last_y = s.y
	s._last_pos = Vector2(s.x, s.z)
	var route := course_for(s)
	var hint := int(s.near.segment) if s.has("near") else -1
	s.near = Drive.road_project(s, route, hint)
	s._previous = Drive.progress(route.path, s.near)
	if s.blast_age >= 0:
		s.blast_tick = frame.tick - s.blast_age


func _take_over(i: int) -> void:
	if _live.has(i) or cars[i].finish_ms != 0:
		return
	_live[i] = true
	if Events.platform(event):
		return
	var route := course_for(cars[i])
	if not _plans.has(route.reverse):
		_plans[route.reverse] = Pilot.speed_plan(route)
	_bots[i] = Pilot.new(i + 1, 1, route, _plans[route.reverse])


func _traffic() -> void:
	_tick += 1
	frame.time_ms = origin + roundi(_tick * (1000. / 60.))
	frame.tick = 540 + roundi(origin * .06) + _tick
	if frame.time_ms > _tape.end_ms:
		for i in cars.size():
			_take_over(i)
		return
	var recorded: Dictionary = _tape.at(frame.time_ms)
	frame.director = recorded.director
	for i in cars.size():
		if _live.has(i):
			continue
		var s := cars[i]
		# Let a recorded attacker carry their momentum into the contact
		# zone instead of replaying an impact the player just avoided.
		if _strike and s.id == _strike.other and frame.time_ms >= stamp - 145:
			_take_over(i)
		else:
			_restore(i, recorded.cars[i])


func recover() -> void:
	if not Events.platform(event):
		Drive.reset_car(cars[index], course_for(cars[index]))


func horn() -> void:
	var s := cars[index]
	if event == "sabotage":
		RoadEvents.select_trap(s)
	if mods & Rules.EXPLOSIVE_HORN and Chaos.blast(s, cars, frame.tick):
		for i in cars.size():
			if cars[i].stun > 0.:
				_take_over(i)


func _axis(i: int) -> Vector2:
	var s := cars[i]
	var plan := Vector2.ZERO
	if _bots.has(i):
		plan = _bots[i].input_for(s, _model(i), STEP, cars)
	if mods & Rules.RANDOM_STEERING and Rules.inverted(frame.tick - 552):
		plan.x *= -1.
	return Events.chase(event, frame.tick, s, cars, plan)


func step(input: Vector2, drift: bool, tune: int) -> void:
	if cars[index].finish_ms:
		return
	_traffic()
	var effects := Disasters.physics(frame, mods, frame.tick)
	if event == "chained":
		for i in cars.size():
			if cars[i].job == cars[index].job:
				_take_over(i)
		Chain.inputs(self)
	if cars.size() > 1 or mods & Rules.SHRINKING:
		Chaos.interactions(cars, mods)
	for i in cars.size():
		var s := cars[i]
		if not _live.has(i) or s.finish_ms:
			continue
		var axes := input if i == index else _axis(i)
		if Events.frozen(event, frame.tick, s):
			axes = Vector2.ZERO
		if i == index:
			s.tune = tune
		s.throttle = axes.y
		s.handbrake = i == index and drift
		Drive.step(s, _model(i), axes.y, axes.x, s.handbrake, STEP, effects, frame.tick - 540, int(track.get("timeline", 0)))
	for i in cars.size():
		if cars[i].finish_ms:
			continue
		for j in range(i + 1, cars.size()):
			if cars[j].finish_ms or (not _live.has(i) and not _live.has(j)):
				continue
			var a := cars[i]
			var b := cars[j]
			var before := Vector2(a.x, a.z)
			if Drive.collide(a, b) > 0.:
				_rules.hit(event, frame.tick, a, b)
			if before != Vector2(a.x, a.z):
				_take_over(i)
				_take_over(j)
	for i in _echoes.size():
		_echoes[i].run(self, cars[i])
	for i in cars.size():
		if _live.has(i) and not cars[i].finish_ms:
			_surface(i)
	if event == "sabotage":
		RoadEvents.spring_traps(self)
	if _tick > laps * 360 * 60:
		cars[index].finish_ms = -1


func _surface(i: int) -> void:
	var s := cars[i]
	if Events.platform(event):
		if not Events.platform_surface(event, frame.tick, s, track):
			s.finish_ms = -1
		return
	var route := course_for(s)
	s.near = Drive.road_project(s, route, s.near.segment)
	Drive.surface(s, route, s.near, STEP, cars.size() > 1)
	if s.fall >= Drive.FALL_TIME:
		Drive.reset_car(s, route, true)
	if s.fall:
		return
	var gates := int(s._gates)
	var lap := int(s.lap)
	if Drive.update_progress(s, route, s.near, laps):
		s.finish_ms = maxi(1, frame.time_ms)
		return
	if gates != s._gates and event in ["kiri", "sabotage"]:
		RoadEvents.gate(self, s, gates)
	if mods & Rules.DOUBLE_BACK and lap < s.lap:
		s.opposite = not s.opposite
		Drive.turn_around(s)
		s.near = Drive.nearest(s, course_for(s).path)
		if _bots.has(i):
			_bots[i].set_course(course_for(s))
