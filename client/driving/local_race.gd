extends RefCounted
## Offline simulation shared by time trials, couch play and championships.
## Emit real samples even when fast-forwarding after the last local finisher.
signal sample(frame: Dictionary)
const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Data := preload("res://client/game/catalog.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Balance := preload("res://client/driving/balance.gd")
const STEP := 1.0 / 60.0
const INTRO := 360
const COUNTDOWN := INTRO + 180 # Green flag tick, matching the room server.
const LAP_SECONDS := 360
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
var mods := 0
var human_count := 1
var _drift: Array[bool] = []
var _swap := false
var _pilots: Array[Pilot] = []
var _inputs: Array[Vector2] = []
var _models: Array[Dictionary] = []
var _path: PackedVector2Array
var _frame_limit: int


func _init(
	circuit: Dictionary, count: int, driver: Dictionary, rivals: int, difficulty: int, catch_up := true,
	options: Dictionary = {}, extra_drivers: Array[Dictionary] = []
) -> void:
	track = circuit
	mods = options.get("mods", 0)
	_swap = options.get("swap", false)
	human_count = extra_drivers.size() + 1
	rivals = clampi(rivals, 0, Crew.MAX_CARS - human_count)
	adaptive = catch_up and (rivals > 0 or human_count > 1)
	laps = count
	_path = track.path
	_frame_limit = COUNTDOWN + laps * LAP_SECONDS * 60
	players.append(driver.duplicate())
	for other in extra_drivers:
		players.append(other.duplicate())
	var models := Data.cars.keys()
	models.erase(driver.car)
	# Each circuit brings a different lineup, reproducible in headless tests.
	var first := 3 * Data.tracks.keys().find(track.id)
	var limits := Pilot.speed_plan(track) if rivals > 0 else PackedFloat32Array()
	for i in rivals:
		var id := players.size() + 1
		var model_id: String = models[posmod(first + i, models.size())]
		players.append({
			"id": id, "name": NAMES[i], "car": model_id,
			"paint": int(Data.cars[model_id].paint), "online": true,
		})
		_pilots.append(Pilot.new(id, difficulty, track, limits))
	if mods & Rules.GARAGE:
		var choices := Data.cars.keys()
		choices.shuffle()
		for p in players:
			p.car = choices.pop_back()
			p.paint = int(Data.cars[p.car].paint)
	for p in players:
		var s := Drive.grid(_path, p.id, track)
		s._mods = mods # Pilots select their first input before Drive.step runs.
		s.near = Drive.nearest(s, _path)
		# Match every solo rival's engine to the player's choice. Keep its
		# own chassis, steering, mass and tires. Never modify the catalog.
		var model: Dictionary = Data.cars[p.car].duplicate()
		if p.id > human_count and not mods & Rules.MUSICAL_CARS:
			model.speed = Data.cars[players[0].car].speed
			model.accel = Data.cars[players[0].car].accel
		s.worst = 1
		s.comeback = 0
		s.swap_tick = 0
		s.retired_tick = 0
		_drift.append(false)
		s.mass = model.mass
		s.assist = 0.0
		_inputs.append(Vector2.ZERO)
		_models.append(model)
		cars.append(s)
	frame.cars = cars


func set_local(index: int, axes: Vector2, drift: bool) -> void:
	_inputs[index] = axes
	_drift[index] = drift


func reset_car(index := 0) -> void:
	if frame.phase == "racing" and cars[index].finish_ms == 0:
		Drive.reset_car(cars[index], track)


func blast(id: int) -> void:
	if mods & Rules.EXPLOSIVE_HORN and frame.phase == "racing" and id >= 1 and id <= cars.size():
		Chaos.blast(cars[id - 1], cars, frame.tick)


func _model(index: int) -> Dictionary:
	return _models[Rules.model_index(index, _models.size(), int(cars[index].lap), mods)]


func skip_intro() -> void:
	if frame.phase == "intro":
		frame.tick = INTRO - 1
		_tick_clock()
		frame.phase = "countdown"


func step(axes: Vector2, drift: bool) -> void:
	if frame.phase == "results":
		return
	if frame.tick < COUNTDOWN:
		_tick_clock()
		if frame.tick == INTRO:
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


func _advance(axes: Vector2, drift: bool) -> void:
	if adaptive:
		Balance.update(cars)
	# Let all drivers choose their line before any car moves this tick.
	set_local(0, axes, drift)
	for i in range(human_count, cars.size()):
		if cars[i].finish_ms == 0:
			_inputs[i] = _pilots[i - human_count].input_for(cars[i], _model(i), STEP, cars)
			if mods & Rules.RANDOM_STEERING and Rules.inverted(frame.tick - COUNTDOWN - 12):
				_inputs[i].x *= -1.0
	if cars.size() > 1:
		Chaos.interactions(cars, mods)
	for i in cars.size():
		var s := cars[i]
		if s.finish_ms != 0:
			continue
		s.throttle = _inputs[i].y
		s.handbrake = _drift[i]
		Drive.step(s, Balance.tuned(_model(i), s.assist), _inputs[i].y, _inputs[i].x,
			_drift[i], STEP, mods, frame.tick - COUNTDOWN)
	for i in cars.size():
		if cars[i].finish_ms != 0:
			continue
		for j in range(i + 1, cars.size()):
			if cars[j].finish_ms == 0:
				if Drive.collide(cars[i], cars[j]) > 0.0:
					cars[i].impacts[cars[j].id] += 1
					cars[j].impacts[cars[i].id] += 1
	for s in cars:
		if s.finish_ms != 0:
			continue
		s.near = Drive.road_project(s, track, s.near.segment)
		if s.fall == 0.0:
			s._fall_peak = s.y
		Drive.surface(s, track, s.near, STEP, cars.size() > 1)
		if s.fall > 0.0:
			s._fall_peak = maxf(s._fall_peak, s.y)
			s.longest_fall = maxi(s.longest_fall, roundi(s._fall_peak - s.y))
		if s.fall >= Drive.FALL_TIME:
			Drive.reset_car(s, track, true)
		var lap: int = s.lap
		if s.fall == 0.0 and Drive.update_progress(s, track, s.near, laps):
			# Preserve sub-millisecond order even if both clocks display the same time.
			s._finish_tick = frame.tick - COUNTDOWN - 1 + s._crossing
			_finish(s, maxi(1, roundi(s._finish_tick * (1000.0 / 60.0))))
		elif frame.tick >= _frame_limit:
			s.retired_tick = frame.tick
			_finish(s, -1)
		elif _swap and s.id == 1 and s.lap > lap:
			s.swap_tick = frame.tick + 180
	if mods & Rules.DEATH and (frame.tick - COUNTDOWN) % 1800 == 0:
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
	s.swap_tick = 0
	s.braking = false
	for key in ["vx", "vz", "vy", "steer", "yaw_rate", "throttle", "assist", "drifting", "spin", "stun", "crash", "protect"]:
		s[key] = 0.0


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	if (a.finish_ms < 0) != (b.finish_ms < 0):
		return a.finish_ms >= 0
	if a.finish_ms < 0 and a.retired_tick != b.retired_tick:
		return a.retired_tick > b.retired_tick
	if a.finish_ms > 0 or b.finish_ms > 0:
		if a.finish_ms == b.finish_ms:
			if a._finish_tick != b._finish_tick:
				return a._finish_tick < b._finish_tick
			return a.id < b.id
		if a.finish_ms > 0 and b.finish_ms > 0:
			return a.finish_ms < b.finish_ms
		return a.finish_ms > 0
	if a.progress == b.progress:
		return a.id < b.id
	return a.progress > b.progress
