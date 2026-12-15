extends RefCounted
## A loop between two real checkpoint planes. No reward, lap or ghost writes.
const Drive := preload("res://client/driving/drive_model.gd")
var start: int
var span: int
var speed: float
var _baseline: Dictionary
var _began := 0
var info := {"attempt": 0, "last_ms": 0, "best_ms": 0, "completed": 0}


func _init(settings: Dictionary, car: Dictionary, model: Dictionary) -> void:
	start = clampi(int(settings.get("start", 0)), 0, Drive.GATES - 1)
	span = clampi(int(settings.get("span", 1)), 1, Drive.GATES - 1)
	speed = clampf(float(settings.get("speed", 0)) / 3.6, 0., float(model.speed))
	_baseline = car.duplicate(true)
	info.from = start
	info.to = (start + span) % Drive.GATES


func restart(race: RefCounted, success := false) -> void:
	var s: Dictionary = race.cars[0]
	var tick := maxi(int(race.frame.tick), race.COUNTDOWN)
	if success:
		var elapsed := maxi(1, roundi((tick - _began - 1 + s._crossing) * 1000. / 60.))
		info.last_ms = elapsed
		info.completed += 1
		if not info.best_ms or info.best_ms > elapsed:
			info.best_ms = elapsed
	_began = tick
	info.attempt += 1
	var resets: int = s.recoveries + int(not success and info.attempt > 1)
	s.clear()
	s.merge(_baseline.duplicate(true))
	s._gates = start + 1
	s.checkpoint = start
	s.gate = (start + 1) % Drive.GATES
	Drive.reset_car(s, race.track, true)
	s.recoveries = resets
	s._reset_wait = 0.
	s.vx = -sin(s.yaw) * speed
	s.vz = -cos(s.yaw) * speed
	race.frame.time_ms = 0
	race.frame.drill = info
	race.sample.emit(race.frame)


func update(race: RefCounted, reset: bool) -> void:
	var s: Dictionary = race.cars[0]
	race.frame.time_ms = roundi((race.frame.tick - _began) * 1000. / 60.)
	if reset or s._gates >= start + span + 1:
		restart(race, not reset)
