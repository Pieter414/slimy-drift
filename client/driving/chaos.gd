extends RefCounted
## Vehicle interactions. Local races update every car before steering.
## Prediction reads remote state but never moves or scores an opponent.
const Rules := preload("res://client/game/rules.gd")
const STEP := 1.0 / 60.0


static func _draft_behind(s: Dictionary, cars: Array) -> bool:
	var speed_sq: float = s.vx * s.vx + s.vz * s.vz
	if speed_sq < 64.0 or s.air > 0 or s.offroad or s.protect > 0.5:
		return false
	for other in cars:
		if (other.id == s.id or other.finish_ms != 0 or other.air > 0 or other.offroad
			or other.protect > 0.5 or absf(other.y - s.y) > 5.0):
			continue
		var dx: float = other.x - s.x
		var dz: float = other.z - s.z
		if dx * dx + dz * dz > 484.0:
			continue
		var v_sq: float = other.vx * other.vx + other.vz * other.vz
		var dot: float = s.vx * other.vx + s.vz * other.vz
		if v_sq < 121.0 or dot <= 0.0 or dot * dot < 0.90 * 0.90 * v_sq * speed_sq:
			continue
		var speed := sqrt(v_sq)
		var ahead: float = (other.vx * dx + other.vz * dz) / speed
		var side := absf(other.vx * dz - other.vz * dx) / speed
		if ahead > 2.0 and side < 1.35 + 0.045 * ahead:
			return true
	return false


static func linked(index: int, count: int) -> bool:
	# Every second slot starts a pair. An odd last slot joins the last pair.
	return index >= 0 and index < count - 1 and (index % 2 == 0 or index == count - 2)


static func attached(a: Dictionary, b: Dictionary) -> bool:
	return (a.finish_ms == 0 and b.finish_ms == 0 and a.fall == 0 and b.fall == 0
		and a.get("protect", 0.0) <= 0.5 and b.get("protect", 0.0) <= 0.5 and absf(a.y - b.y) <= 9.0)


static func pull(a: Dictionary, b: Dictionary) -> Vector2:
	if not attached(a, b):
		return Vector2.ZERO
	var diff := Vector2(b.x - a.x, b.z - a.z)
	var distance := diff.length()
	if distance <= 8.0 or distance >= 40.0:
		return Vector2.ZERO
	var direction := diff / distance
	var separating := direction.dot(Vector2(b.vx - a.vx, b.vz - a.vz))
	var force := clampf(1.4 * (distance - 8.0) + 0.85 * separating, 0, 8)
	return direction * (STEP * force * minf(1.0, (40.0 - distance) / 8.0))


static func _charge(s: Dictionary, cars: Array) -> void:
	if s.finish_ms == 0 and _draft_behind(s, cars):
		s.draft = mini(Rules.DRAFT_TICKS, s.draft + 3)
	else:
		s.draft = maxi(0, s.draft - 1)


static func interactions(cars: Array, mods: int) -> void:
	for state in cars:
		_charge(state, cars)
	if not mods & Rules.SHARED_FATE:
		return
	for i in cars.size() - 1:
		if linked(i, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[i + 1]
			var impulse := pull(a, b)
			a.vx += impulse.x / a.mass
			a.vz += impulse.y / a.mass
			b.vx -= impulse.x / b.mass
			b.vz -= impulse.y / b.mass


static func predict(s: Dictionary, cars: Array, slot: int, mods: int) -> void:
	# Only replay the local side of an interaction against the latest
	# immutable authority sample. Remote contacts never run on the client.
	_charge(s, cars)
	if not mods & Rules.SHARED_FATE:
		return
	for i in [slot - 1, slot]:
		if linked(i, cars.size()):
			var other: Dictionary = cars[i + 1 if i == slot else i]
			var impulse := pull(s, other)
			s.vx += impulse.x / s.mass
			s.vz += impulse.y / s.mass


static func blast(s: Dictionary, cars: Array, tick: int) -> bool:
	if (s.finish_ms != 0 or s.fall > 0.0 or s.protect > 0.5
		or (s.blast_tick > 0 and tick < s.blast_tick + Rules.BLAST_COOLDOWN)):
		return false
	s.blast_tick = tick
	for other in cars:
		if (other.id == s.id or other.finish_ms != 0 or other.fall > 0.0 or other.protect > 0.0
			or absf(other.y - s.y) > 4.0):
			continue
		var diff := Vector2(other.x - s.x, other.z - s.z)
		var distance := diff.length()
		if distance <= 0.001 or distance >= 14.0:
			continue
		var power := 1.0 - distance / 14.0
		var direction := diff / distance
		var velocity := Vector2(other.vx, other.vz)
		velocity += direction * (11.0 * power / other.mass)
		velocity = velocity.limit_length(65.0)
		other.vx = velocity.x
		other.vz = velocity.y
		var turn := Vector2(cos(other.yaw), -sin(other.yaw)).dot(direction)
		other.crash = 0.76 * power
		other.spin = -3.5 * turn * power
		other.stun = 0.13 * power
		other.protect = 0.50
		other._victim_left = 2.5
	return true
