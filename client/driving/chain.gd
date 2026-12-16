extends RefCounted
## Chained Together uses a damped three-dimensional spring, even in free fall.
## Match server/chain.go. Predict only the local end of a rope online.
const Drive := preload("res://client/driving/drive_model.gd")
const SLACK := 8.
const RECALL_DISTANCE := 44.


static func _p(s: Dictionary) -> Vector3:
	return Vector3(s.x, s.y, s.z)


static func _v(s: Dictionary) -> Vector3:
	return Vector3(s.vx, s.vy, s.vz)


static func _apply(s: Dictionary, force: Vector3) -> void:
	var impulse := force / (60. * float(s.mass))
	s.vx += impulse.x
	s.vz += impulse.z
	if s.air > 0:
		s.vy += impulse.y


static func pull(a: Dictionary, b: Dictionary, predict := false) -> int:
	var delta := _p(b) - _p(a)
	var length := delta.length()
	if length <= SLACK or a.protect > .5 or b.protect > .5:
		return 0
	var normal := delta / length
	var speed := normal.dot(_v(b) - _v(a))
	var force := clampf(2.4 * (length - SLACK) + 1.45 * speed, 0., 16.)
	_apply(a, normal * force)
	if not predict:
		_apply(b, -normal * force)
	return roundi(100. * force / 16.)


static func predict(own: Dictionary, traffic: Array, slot: int) -> void:
	for i in [slot - 1, slot + 1]:
		if i < 0 or i >= traffic.size():
			continue
		var other: Dictionary = traffic[i]
		if other.finish_ms == 0 and other.job == own.job:
			pull(own, other, true)


static func inputs(race: RefCounted) -> void:
	var cars: Array = race.cars
	for s in cars:
		s.meter = 0
	for i in range(1, cars.size()):
		var a: Dictionary = cars[i - 1]
		var b: Dictionary = cars[i]
		if a.job != b.job or a.finish_ms != 0 or b.finish_ms != 0:
			continue
		var spacing := Vector2(a.x - b.x, a.z - b.z).length()
		if spacing > RECALL_DISTANCE and a.protect < .5 and b.protect < .5:
			var gates := mini(a._gates, b._gates)
			var count := 0
			for s in cars:
				if s.job == a.job and s.finish_ms == 0:
					gates = mini(gates, s._gates)
					count += 1
			var lane := 0
			for s in cars:
				if s.job == a.job and s.finish_ms == 0:
					s._gates = gates
					s.gate = gates % Drive.GATES
					s.checkpoint = maxi(0, gates - 1) % Drive.GATES
					s.lap = maxi(0, gates - 1) / Drive.GATES + 1
					s.meter = 0
					s.until = race.frame.tick + 150
					Drive.reset_car(s, race.course_for(s), true)
					var span := minf(2.13, race.track.half_width - .9)
					var offset := span * (2 * lane + 1 - count) / (count - 1)
					var tangent: Vector2 = s.near.tangent
					s._last_pos += Vector2(-tangent.y, tangent.x) * offset
					s.x = s._last_pos.x
					s.z = s._last_pos.y
					lane += 1
			continue
		var tension := pull(a, b)
		a.meter = maxi(a.meter, tension)
		b.meter = maxi(b.meter, tension)


static func results(race: RefCounted) -> void:
	var i := 0
	var cars: Array = race.cars
	while i < cars.size():
		var j := i + 1
		var last: Dictionary = cars[i]
		while j < cars.size() and cars[j].job == last.job:
			j += 1
		var complete := true
		var failed := false
		for k in range(i, j):
			var s: Dictionary = cars[k]
			if s.finish_ms == 0:
				complete = false
			if s.finish_ms < 0:
				failed = true
			if s.get("_finish_tick", 0.) > last.get("_finish_tick", 0.):
				last = s
		if complete and not failed:
			for k in range(i, j):
				cars[k].finish_ms = last.finish_ms
				cars[k]._chain_tick = last._finish_tick
			race._frame_limit = mini(race._frame_limit, race.frame.tick + 1800)
		elif failed:
			for k in range(i, j):
				if cars[k].finish_ms >= 0:
					cars[k].retired_tick = race.frame.tick
					race._finish(cars[k], -1)
		i = j
