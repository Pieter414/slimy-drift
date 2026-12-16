extends RefCounted
## Every previous lap is a solid, looping path. Store 10 poses per second,
## bound the total by the same 30-minute clock as server/echo.go.
const Drive := preload("res://client/driving/drive_model.gd")
const PERIOD := 6
const GREEN := 540
var _laps: Array[PackedVector4Array] = []
var _started := 0
var _index := 0


func _init() -> void:
	for i in 5:
		_laps.append(PackedVector4Array())


func _sample(s: Dictionary, tick: int) -> void:
	var lap := mini(4, maxi(0, s._gates - 1) / Drive.GATES)
	if _index != lap:
		_index = lap
		_started = tick
	if (tick - GREEN) % PERIOD == 0 and tick - GREEN <= 108000:
		_laps[lap].append(Vector4(s.x, s.y, s.z, s.yaw))


func _echo(index: int, tick: int) -> Array:
	var poses := _laps[index]
	if poses.size() < 2:
		return []
	var elapsed := (tick - _started) % (poses.size() * PERIOD)
	var step := elapsed / PERIOD
	var start := poses[step]
	var end := poses[(step + 1) % poses.size()]
	var delta := Vector2(end.x - start.x, end.z - start.z)
	var t := (elapsed % PERIOD) / float(PERIOD)
	if delta.length_squared() > 64 or step + 1 == poses.size():
		t = 0.
		delta = Vector2.ZERO
	var yaw := lerp_angle(start.w, end.w, t)
	return [[snappedf(start.x + delta.x * t, .0001), snappedf(lerpf(start.y, end.y, t), .0001),
		snappedf(start.z + delta.y * t, .0001), snappedf(yaw, .0001)], delta * 10.]


func run(race: RefCounted, owner: Dictionary) -> void:
	owner.echoes = []
	if owner.finish_ms != 0:
		return
	_sample(owner, race.frame.tick)
	for i in _index:
		var pair := _echo(i, race.frame.tick)
		if pair.is_empty():
			continue
		var pose: Array = pair[0]
		var speed: Vector2 = pair[1]
		var p := Vector2(pose[0], pose[2])
		owner.echoes.append(pose)
		for s in race.cars:
			if s.finish_ms != 0 or s.fall > 0 or Vector2(s.x, s.z).distance_squared_to(p) > 49.:
				continue
			var echo := Drive.spawn(p, pose[3])
			echo.y = pose[1]
			echo.vx = speed.x
			echo.vz = speed.y
			echo.mass = owner.mass
			echo._capsule = owner.get("_capsule", Drive.CAPSULE)
			echo._mods = race.mods
			Drive.collide(s, echo)
