extends RefCounted
## Replays are sampled poses, not a force sensor. Report the game's sampled
## impact strength plus measured change of velocity over a known interval.
## A credited strike is needed before attributing a hit to another car.
const LABELS := ["Front", "Front right", "Right", "Rear right", "Rear", "Rear left", "Left", "Front left"]


static func _velocity(s: Dictionary) -> Vector3:
	return Vector3(s.vx, s.vy, s.vz)


static func _delta(a: Dictionary, b: Dictionary) -> Vector3:
	return Vector3(b.x - a.x, b.y - a.y, b.z - a.z)


static func inspect(tape: RefCounted, shot: Dictionary) -> Dictionary:
	var slot: int = tape.players.find_custom(func(s): return s.id == shot.id)
	if slot < 0 or tape.frames < 2:
		return {}
	var row := clampi(tape._upper(shot.ms) - 1, 0, tape.frames - 1)
	var when: int = tape._raw.decode_u32(row * tape._stride)
	var before: int = tape._raw.decode_u32(maxi(0, row - 1) * tape._stride)
	var cars: Array = tape.at(when).cars
	var prior: Array = tape.at(before).cars
	var car: Dictionary = cars[slot]
	var prev: Dictionary = prior[slot]
	var normal := Vector3.ZERO
	var other := 0
	var approach := 0.
	var elapsed := when - before
	var valid: bool = elapsed > 0 and elapsed <= 350 and prev.recoveries == car.recoveries
	if valid:
		var shortest := INF
		for i in cars.size():
			if i == slot or (car.hits <= prev.hits and cars[i].hits <= prior[i].hits):
				continue
			var delta := _delta(prev, prior[i])
			var range_m := delta.length()
			if range_m >= shortest or range_m > 6. + .13 * elapsed or absf(delta.y) > 4.:
				continue
			if cars[i].recoveries != prior[i].recoveries or (cars[i].crash < .05 and car.crash < .05):
				continue
			shortest = range_m
			normal = delta.normalized()
			other = cars[i].id
			approach = maxf(0., (_velocity(prev) - _velocity(prior[i])).dot(normal))
	var impulse := _velocity(prev) - _velocity(car)
	if other == 0:
		normal = impulse.normalized()
	var axis := Basis(Vector3.UP, -float(prev.yaw)) * normal
	var direction := "Vertical"
	if absf(axis.x) + absf(axis.z) > .05:
		direction = LABELS[posmod(roundi(atan2(axis.x, -axis.z) * 4. / PI), 8)]
	if not valid or normal.is_zero_approx():
		direction = "Unclear"
	return {
		"ms": when, "id": car.id, "other": other, "title": shot.get("title", "IMPACT"),
		"speed": roundi(_velocity(prev).length() * 3.6), "after": roundi(_velocity(car).length() * 3.6),
		"closing": roundi(approach * 3.6), "power": roundi(car.crash * 100.),
		"delta": roundi(impulse.length() * 3.6) if valid else 0, "interval": elapsed if valid else 0,
		"direction": direction, "normal": normal, "heading": prev.yaw,
	}


static func line(data: Dictionary) -> String:
	if data.is_empty():
		return "No impact in this recording"
	return "%s   ·   %d → %d km/h\n%s   ·   %d%% impact" % [
		data.title, data.speed, data.after, data.direction, data.power]
