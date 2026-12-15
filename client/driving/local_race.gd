extends RefCounted
## Local circuit simulation. A zero-rival grid is a time trial.
const Drive := preload("res://client/driving/drive_model.gd")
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
var _pilots: Array[Pilot] = []
var _inputs: Array[Vector2] = []
var _models: Array[Dictionary] = []
var _path: PackedVector2Array
var _frame_limit: int


func _init(
	circuit: Dictionary, count: int, driver: Dictionary, rivals: int, difficulty: int, catch_up := true
) -> void:
	track = circuit
	adaptive = catch_up and rivals > 0
	laps = count
	_path = track.path
	_frame_limit = COUNTDOWN + laps * LAP_SECONDS * 60
	players.append(driver)
	var models := Data.cars.keys()
	models.erase(driver.car)
	# Each circuit brings a different lineup, reproducible in headless tests.
	var first := 3 * Data.tracks.keys().find(track.id)
	var limits := Pilot.speed_plan(track) if rivals > 0 else PackedFloat32Array()
	for i in mini(rivals, NAMES.size()):
		var model_id: String = models[posmod(first + i, models.size())]
		players.append({
			"id": i + 2, "name": NAMES[i], "car": model_id,
			"paint": int(Data.cars[model_id].paint), "online": true,
		})
		_pilots.append(Pilot.new(i + 2, difficulty, track, limits))
	for p in players:
		var s := Drive.grid(_path, p.id, track)
		s.near = Drive.nearest(s, _path)
		# Match every solo rival's engine to the player's choice. Keep its
		# own chassis, steering, mass and tires. Never modify the catalog.
		var model: Dictionary = Data.cars[p.car].duplicate()
		model.speed = Data.cars[driver.car].speed
		model.accel = Data.cars[driver.car].accel
		s.mass = model.mass
		s.assist = 0.0
		_inputs.append(Vector2.ZERO)
		_models.append(model)
		cars.append(s)
	frame.cars = cars


func reset_car() -> void:
	if frame.phase == "racing" and cars[0].finish_ms == 0:
		Drive.reset_car(cars[0], track)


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
	var ranked := cars.duplicate()
	ranked.sort_custom(_ahead)
	for i in ranked.size():
		ranked[i].place = i + 1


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
	_inputs[0] = axes
	for i in range(1, cars.size()):
		if cars[i].finish_ms == 0:
			_inputs[i] = _pilots[i - 1].input_for(cars[i], _models[i], STEP, cars)
	for i in cars.size():
		var s := cars[i]
		if s.finish_ms != 0:
			continue
		s.throttle = _inputs[i].y
		Drive.step(s, Balance.tuned(_models[i], s.assist), _inputs[i].y, _inputs[i].x, i == 0 and drift, STEP)
	for i in cars.size():
		if cars[i].finish_ms != 0:
			continue
		for j in range(i + 1, cars.size()):
			if cars[j].finish_ms == 0:
				Drive.collide(cars[i], cars[j])
	var active := 0
	for s in cars:
		if s.finish_ms != 0:
			continue
		s.near = Drive.nearest(s, _path, s.near.segment)
		Drive.surface(s, track, s.near, STEP)
		if s.fall >= Drive.FALL_TIME:
			Drive.reset_car(s, track, true)
		if s.fall == 0.0 and Drive.update_progress(s, track, s.near, laps):
			# Preserve sub-millisecond order even if both clocks display the same time.
			s._finish_tick = frame.tick - COUNTDOWN - 1 + s._crossing
			_finish(s, maxi(1, roundi(s._finish_tick * (1000.0 / 60.0))))
		elif frame.tick >= _frame_limit:
			_finish(s, -1)
		else:
			active += 1
	frame.resolving = active > 0 and cars[0].finish_ms > 0
	if active == 0:
		frame.phase = "results"
		frame.remaining_ms = 0


static func _finish(s: Dictionary, time_ms: int) -> void:
	s.finish_ms = time_ms
	s.braking = false
	for key in ["vx", "vz", "vy", "steer", "yaw_rate", "throttle", "assist", "drifting", "spin", "stun", "crash", "protect"]:
		s[key] = 0.0


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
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
