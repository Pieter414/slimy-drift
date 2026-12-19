extends RefCounted
## Offline simulation shared by time trials, couch play and championships.
## Emit real samples even when fast-forwarding after the last local finisher.
signal sample(frame: Dictionary)
const Drill := preload("res://client/driving/drill.gd")
const Events := preload("res://client/driving/events.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Chain := preload("res://client/driving/chain.gd")
const EchoLaps := preload("res://client/driving/echo_laps.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const StartRules := preload("res://client/game/start_rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Data := preload("res://client/game/catalog.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Balance := preload("res://client/driving/balance.gd")
const STEP := 1.0 / 60.0
const INTRO := 360
const COUNTDOWN := INTRO + 180 # Green flag tick, matching the room server.
const LAP_SECONDS := StartRules.LAP_SECONDS
const FINISH_BUDGET_US := 8500 # About half a 60 Hz tick once controls are disabled.
const NAMES := ["Mochi", "Bloop", "Pudding", "Fizz", "Juju", "Taffy", "Boba", "Miso", "Sprout"]

var players: Array[Dictionary] = []
var cars: Array[Dictionary] = []
var frame := {
	"phase": "intro", "time_ms": -9000, "remaining_ms": 9000, "tick": 0,
	"resolving": false,
}
var track: Dictionary
var laps: int
var adaptive := false
var fast_finish := false
var solo_pace := false
var mods := 0
var human_count := 1
var event := ""
var drill: Drill
var tune := 0
var _event_rules := Events.new()
var _echoes: Array[EchoLaps] = []
var _other: Dictionary
var _drift: Array[bool] = []
var _swap := false
var _pilots: Array[Pilot] = []
var _inputs: Array[Vector2] = []
var _models: Array[Dictionary] = []
var _path: PackedVector2Array
var _frame_limit: int
var _countdown_tick: int
var _grace: int


## The loader and offline simulation must agree on each track’s grid.
static func rival_models(id: String, model: String, count: int, featured: Array = []) -> Array:
	var pool := Data.cars.keys()
	pool.erase(model)
	var start := 3 * Data.tracks.keys().find(id)
	var result := []
	for i in count:
		var other: String = pool[posmod(start + i, pool.size())]
		if i < featured.size() and featured[i] in Data.cars:
			other = featured[i]
		result.append(other)
	return result


func _init(
	circuit: Dictionary, count: int, driver: Dictionary, rivals: int, difficulty: int, catch_up := true,
	options: Dictionary = {}, extra_drivers: Array[Dictionary] = []
) -> void:
	track = circuit
	event = options.get("event", "")
	mods = Events.race_mods(event, options.get("mods", 0))
	if Events.two_way(event, mods):
		track = Events.route(track.id, event, mods)
		_other = Events.route(track.id, event, mods, true)
	_swap = options.get("swap", false)
	human_count = extra_drivers.size() + 1
	rivals = clampi(rivals, 0, Crew.MAX_CARS - human_count)
	adaptive = catch_up and not Events.platform(event) and (rivals > 0 or human_count > 1)
	laps = count
	_path = track.path
	var settings := StartRules.normalized(options.get("start_rules", {}))
	StartRules.setup_clock(frame, settings, event)
	_countdown_tick = COUNTDOWN - frame.countdown * 60
	_frame_limit = COUNTDOWN + StartRules.seconds(settings, event, laps) * 60
	_grace = 30 if event == "chained" and not frame.grace else frame.grace
	var grid := StartRules.lineup(settings, human_count + rivals, human_count, options.get("previous_finish", []))
	players.append(driver.duplicate())
	for other in extra_drivers:
		players.append(other.duplicate())
	var models := rival_models(track.id, driver.car, rivals, options.get("story_models", []))
	var names: Array = options.get("story_rivals", [])
	var limits := Pilot.speed_plan(track) if rivals > 0 else PackedFloat32Array()
	var reverse_limits := Pilot.speed_plan(_other) if not _other.is_empty() and rivals > 0 else PackedFloat32Array()
	for i in rivals:
		var id := players.size() + 1
		var model_id: String = models[i]
		players.append({
			"id": id, "name": names[i] if i < names.size() else NAMES[i], "car": model_id,
			"paint": int(Data.cars[model_id].paint), "online": true,
		})
		if event == "wrong_way" and grid.find(id - 1) % 2 == 1:
			_pilots.append(Pilot.new(id, difficulty, _other, reverse_limits))
		else:
			_pilots.append(Pilot.new(id, difficulty, track, limits))
		_pilots[-1].set_grid(i, rivals)
	if mods & Rules.GARAGE:
		var choices := Data.cars.keys()
		choices.shuffle()
		for p in players:
			p.car = choices.pop_back()
			p.paint = int(Data.cars[p.car].paint)
	for p in players:
		p.car = Events.grid_model(event, p.car, p.id == 1)
		if event == "haunted":
			_echoes.append(EchoLaps.new())
		var s := Events.spawn(track, event, p.id, players.size(), grid.find(p.id - 1) + 1)
		if mods & Rules.FUEL:
			s.fuel = 100.0
		s._mods = mods # Pilots select their first input before Drive.step runs.
		s.near = Drive.nearest(s, course_for(s).path)
		# Match every solo rival's engine to the player's choice. Keep its
		# own chassis, steering, mass and tires. Never modify the catalog.
		var model: Dictionary = Data.cars[p.car].duplicate()
		if p.id > human_count and not mods & Rules.MUSICAL_CARS:
			model.speed = Data.cars[players[0].car].speed
			model.accel = Data.cars[players[0].car].accel
		s.worst = s.place
		s._distance = 0.0
		s._race_ticks = 0
		s.comeback = 0
		s.swap_tick = 0
		s.retired_tick = 0
		_drift.append(false)
		s.mass = model.mass
		s.assist = 0.0
		_inputs.append(Vector2.ZERO)
		_models.append(model)
		cars.append(s)
	if mods & Rules.DIRECTOR:
		frame.director = Disasters.start()
	frame.cars = cars
	RoadEvents.setup(self, options)
	if options.get("drill") is Dictionary and players.size() == 1 and not mods and not event:
		drill = Drill.new(options.drill, cars[0], _models[0])
		drill.restart(self)
		frame.phase = "countdown"
		frame.tick = INTRO
		frame.time_ms = -3000
		frame.remaining_ms = 3000


func course_for(s: Dictionary) -> Dictionary:
	return _other if s.get("opposite", false) and not _other.is_empty() else track


func set_local(index: int, axes: Vector2, drift: bool) -> void:
	_inputs[index] = axes
	_drift[index] = drift


func reset_car(index := 0) -> void:
	if drill and frame.phase == "racing":
		drill.restart(self)
		return
	if frame.phase == "racing" and cars[index].finish_ms == 0 and not Events.platform(event):
		var old := int(cars[index].recoveries)
		Drive.reset_car(cars[index], course_for(cars[index]))
		if old != cars[index].recoveries:
			Events.recovery(event, frame.tick, cars[index])


func blast(id: int) -> void:
	if frame.phase != "racing" or id < 1 or id > cars.size():
		return
	var source := cars[id - 1]
	if source.finish_ms != 0:
		return
	if event == "sabotage":
		RoadEvents.select_trap(source)
	if mods & Rules.TOW and Chaos.attach_tow(source, cars):
		return
	if mods & Rules.EXPLOSIVE_HORN:
		Chaos.blast(source, cars, frame.tick)


func _model(index: int) -> Dictionary:
	return _models[Rules.model_index(index, _models.size(), int(cars[index].lap), mods)]


func skip_intro() -> void:
	if frame.phase == "intro":
		frame.tick = _countdown_tick - 1
		_tick_clock()
		frame.phase = "countdown"


func step(axes: Vector2, drift: bool) -> void:
	if frame.phase == "results":
		return
	if frame.tick < COUNTDOWN:
		_tick_clock()
		if frame.tick == _countdown_tick:
			frame.phase = "countdown"
		elif frame.tick == COUNTDOWN:
			frame.phase = "racing"
			sample.emit(frame)
		return
	# After the player finishes, keep computing real AI lap times at the same
	# fixed timestep. On slower devices, yield to rendering between batches.
	var steps := 8 + 8 * laps if frame.resolving and fast_finish else 1
	var deadline := Time.get_ticks_usec() + FINISH_BUDGET_US if steps > 1 else 0
	for tick in steps:
		_tick_clock()
		_advance(axes, drift)
		if frame.phase == "results" or (steps > 1 and Time.get_ticks_usec() >= deadline):
			break


func _tick_clock() -> void:
	frame.tick += 1
	frame.time_ms = roundi((frame.tick - COUNTDOWN) * 1000.0 / 60.0)
	if frame.tick < COUNTDOWN:
		frame.remaining_ms = -frame.time_ms
	else:
		frame.remaining_ms = roundi((_frame_limit - frame.tick) * 1000.0 / 60.0)


func start_grace() -> void:
	if _grace > 0:
		_frame_limit = mini(_frame_limit, frame.tick + _grace * 60)
		frame.remaining_ms = mini(frame.remaining_ms, _grace * 1000)
		_grace = 0


func _plan_inputs(axes: Vector2, drift: bool) -> void:
	set_local(0, axes, drift)
	cars[0].tune = tune
	for i in range(human_count, cars.size()):
		if cars[i].finish_ms == 0:
			var pilot := _pilots[i - human_count]
			var planned := Vector2.ZERO if Events.platform(event) else pilot.input_for(cars[i], _model(i), STEP, cars, laps)
			_inputs[i] = Events.chase(event, frame.tick, cars[i], cars, planned, pilot.caution)
			if mods & Rules.FUEL:
				_drift[i] = cars[i].fuel < Pilot.FUEL_RESERVE and cars[i].pit > 0
			if event == "tandem" and cars[i].pit == 0:
				_drift[i] = absf(_inputs[i].x) > .46 and Vector2(cars[i].vx, cars[i].vz).length() > 9.
			if mods & Rules.RANDOM_STEERING and Rules.inverted(frame.tick - COUNTDOWN - 12):
				_inputs[i].x *= -1.0
			if event in ["kiri", "crown", "bounty", "sabotage", "convoy"]:
				_inputs[i] = RoadEvents.pilot(self, cars[i], _inputs[i])


func _advance(axes: Vector2, drift: bool) -> void:
	if mods & Rules.DIRECTOR:
		Disasters.auto_call(frame)
	var effects := Disasters.physics(frame, mods, frame.tick)
	if adaptive:
		Balance.update(cars)
	# Let all drivers choose their line before any car moves this tick.
	_plan_inputs(axes, drift)
	if event == "chained":
		Chain.inputs(self)
		for i in range(human_count, cars.size()):
			_inputs[i] = RoadEvents.pilot(self, cars[i], _inputs[i])
	for i in cars.size():
		if Events.frozen(event, frame.tick, cars[i]):
			_inputs[i] = Vector2.ZERO
			_drift[i] = false
	var traffic := cars.size() > 1 and not solo_pace
	if traffic or mods & Rules.SHRINKING:
		Chaos.interactions(cars, mods)
	for i in cars.size():
		var s := cars[i]
		if s.finish_ms != 0:
			continue
		s._race_ticks += 1
		if s.fall == 0.0:
			s._distance += sqrt(s.vx * s.vx + s.vz * s.vz) * STEP
		s.throttle = _inputs[i].y
		s.handbrake = _drift[i]
		Drive.step(s, Balance.tuned(_model(i), s.assist), _inputs[i].y, _inputs[i].x,
			_drift[i], STEP, effects, frame.tick - COUNTDOWN, int(track.get("timeline", 0)))
	for i in cars.size():
		if not traffic or cars[i].finish_ms != 0:
			continue
		for j in range(i + 1, cars.size()):
			if cars[j].finish_ms == 0:
				if Drive.collide(cars[i], cars[j]) > 0.0:
					_event_rules.hit(event, frame.tick, cars[i], cars[j])
					cars[i].impacts[cars[j].id] += 1
					cars[j].impacts[cars[i].id] += 1
	for i in _echoes.size():
		_echoes[i].run(self, cars[i])
	for s in cars:
		if s.finish_ms != 0:
			continue
		if Events.platform(event):
			if not Events.platform_surface(event, frame.tick, s, track):
				s.retired_tick = frame.tick
				_finish(s, -1)
			continue
		var route := course_for(s)
		var previous := int(s.recoveries)
		s.near = Drive.road_project(s, route, s.near.segment)
		if s.fall == 0.0:
			s._fall_peak = s.y
		Drive.surface(s, route, s.near, STEP, traffic)
		if s.fall > 0.0:
			s._fall_peak = maxf(s._fall_peak, s.y)
			s.longest_fall = maxi(s.longest_fall, roundi(s._fall_peak - s.y))
		if s.fall >= Drive.FALL_TIME:
			Drive.reset_car(s, route, true)
		var lap: int = s.lap
		var gates: int = s._gates
		var crossed: bool = s.fall == 0.0 and Drive.update_progress(s, route, s.near, laps)
		if gates != s._gates and event in ["kiri", "sabotage"]:
			RoadEvents.gate(self, s, gates)
		if drill:
			drill.update(self, s.recoveries != previous)
			return
		if crossed and event == "delivery" and s.meter == 0:
			s._gates -= 1
			Drive.reset_car(s, route, true)
			crossed = false
		if s.recoveries > previous:
			Events.recovery(event, frame.tick, s)
		if crossed and Events.chaser(event, s):
			s._gates = 1
			s.progress = 0.
			s.lap = 1
			crossed = false
		if not crossed and mods & Rules.DOUBLE_BACK and s.lap > lap:
			s.opposite = not s.opposite
			Drive.turn_around(s)
			s.near = Drive.nearest(s, course_for(s).path)
			if s.id > human_count:
				_pilots[s.id - 1 - human_count].set_course(course_for(s))
		if crossed:
			# Preserve sub-millisecond order even if both clocks display the same time.
			s._finish_tick = frame.tick - COUNTDOWN - 1 + s._crossing
			_finish(s, maxi(1, roundi(s._finish_tick * (1000.0 / 60.0))))
			if event != "chained":
				start_grace()
		elif frame.tick >= _frame_limit and event not in RoadEvents.TIMED:
			s.retired_tick = frame.tick
			_finish(s, -1)
		elif _swap and s.id == 1 and s.lap > lap:
			s.swap_tick = frame.tick + 180
	Events.resolve(self)
	if mods & Rules.DEATH and (frame.tick - COUNTDOWN) % (frame.interval * 60) == 0:
		_eliminate()
	var ranked := cars.duplicate()
	ranked.sort_custom(_ahead)
	var running := false
	var humans_done := true
	for i in ranked.size():
		var s: Dictionary = ranked[i]
		s.place = i + 1
		if s.finish_ms == 0:
			s.worst = maxi(s.worst, s.place)
			running = true
			if s.id <= human_count:
				humans_done = false
		s.comeback = maxi(0, s.worst - s.place)
	frame.resolving = running and humans_done
	if not running:
		frame.phase = "results"
		frame.remaining_ms = 0
	if frame.tick % 6 == 0 or not running:
		sample.emit(frame)


func _eliminate() -> void:
	# Mirror server/race.go. Crossing the line always takes priority.
	if cars.size() <= 1 or cars.any(func(s): return s.finish_ms > 0):
		return
	var active := cars.filter(func(s): return s.finish_ms == 0)
	active.sort_custom(_ahead)
	if active.size() > 1:
		var last: Dictionary = active.pop_back()
		last.retired_tick = frame.tick
		_finish(last, -1)
	if active.size() == 1:
		active[0]._finish_tick = frame.tick - COUNTDOWN
		_finish(active[0], frame.time_ms)


static func _finish(s: Dictionary, time_ms: int) -> void:
	s.finish_ms = time_ms
	s.distance_m = roundi(s.get("_distance", 0.0))
	s.race_ms = int(s.get("_race_ticks", 0)) * 1000 / 60
	s.swap_tick = 0
	s.braking = false
	for key in ["vx", "vz", "vy", "steer", "yaw_rate", "throttle", "assist", "drifting", "spin", "stun", "crash", "protect"]:
		s[key] = 0.0


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	if (a.finish_ms < 0) != (b.finish_ms < 0):
		return a.finish_ms >= 0
	if (a.get("_tandem", false) or a.get("_score_by_meter", false)) and a.meter != b.meter:
		return a.meter > b.meter
	if a.finish_ms < 0 and a.retired_tick != b.retired_tick:
		return a.retired_tick > b.retired_tick
	if a.finish_ms > 0 or b.finish_ms > 0:
		if a.finish_ms == b.finish_ms:
			# Compare exact team times before a same-chain driver's arrival.
			var team_a: float = a.get("_chain_tick", a._finish_tick)
			var team_b: float = b.get("_chain_tick", b._finish_tick)
			if team_a != team_b:
				return team_a < team_b
			if a._finish_tick != b._finish_tick:
				return a._finish_tick < b._finish_tick
			if a.progress != b.progress:
				return a.progress > b.progress
			return a.id < b.id
		if a.finish_ms > 0 and b.finish_ms > 0:
			return a.finish_ms < b.finish_ms
		return a.finish_ms > 0
	if a.progress == b.progress:
		if a.finish_ms == 0 and (a._gates == 0 or b._gates == 0):
			if a._gates != b._gates:
				return a._gates > b._gates
			return a._start_place < b._start_place
		return a.id < b.id
	return a.progress > b.progress
