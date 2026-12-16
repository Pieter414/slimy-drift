extends RefCounted
## Vehicle interactions. Local races update every car before steering.
## Prediction reads remote state but never moves or scores an opponent.
const Rules := preload("res://client/game/rules.gd")
const Mechanics := preload("res://client/driving/mechanics.gd")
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
	if mods & Rules.TOW:
		for state in cars:
			_tow(state, cars)
	if mods & Rules.SHRINKING:
		var stage := 0
		for state in cars:
			stage = maxi(stage, int(state.lap) - 1)
		for state in cars:
			state.narrow = mini(4, stage)
	for state in cars:
		_charge(state, cars)
	if mods & (Rules.SLIME | Rules.CARGO | Rules.DAMAGE_MASK | Rules.MAGNET | Rules.REPULSION):
		for i in cars.size():
			var a: Dictionary = cars[i]
			if a.finish_ms != 0:
				continue
			for j in range(i + 1, cars.size()):
				var b: Dictionary = cars[j]
				if b.finish_ms != 0:
					continue
				if mods & (Rules.MAGNET | Rules.REPULSION):
					_magnet(a, b, mods, true)
				_dodge(a, b, true)
				_dodge(b, a, true)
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
	if mods & Rules.TOW:
		_tow(s, cars)
	_charge(s, cars)
	if mods & (Rules.SLIME | Rules.CARGO | Rules.DAMAGE_MASK | Rules.MAGNET | Rules.REPULSION):
		for other in cars:
			if other.id == s.id or other.finish_ms != 0:
				continue
			if mods & (Rules.MAGNET | Rules.REPULSION):
				_magnet(s, other, mods, false)
			_dodge(s, other, false)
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
		Mechanics.damage(other, other.crash, other.spin)
		other._victim_left = 2.5
	return true


static func _magnet(a: Dictionary, b: Dictionary, mods: int, authoritative: bool) -> void:
	if a.fall > 0 or b.fall > 0 or a.protect > 0.5 or b.protect > 0.5 or absf(a.y - b.y) > 3.0:
		return
	var dx: float = b.x - a.x
	var dz: float = b.z - a.z
	var d2 := dx * dx + dz * dz
	if d2 < 0.01 or d2 > 324.0:
		return
	var distance := sqrt(d2)
	var force := 0.0
	if mods & Rules.MAGNET:
		force += 4.5 * (1.0 - distance / 18.0)
	if mods & Rules.REPULSION:
		force -= 11.0 * maxf(0.0, 1.0 - distance / 9.0)
	var speed := sqrt(minf(a.vx * a.vx + a.vz * a.vz, b.vx * b.vx + b.vz * b.vz))
	force *= minf(1.0, speed / 4.0)
	var impulse := force * STEP / distance
	a.vx += dx * impulse / a.mass
	a.vz += dz * impulse / a.mass
	if authoritative:
		b.vx -= dx * impulse / b.mass
		b.vz -= dz * impulse / b.mass


static func _dodge(s: Dictionary, source: Dictionary, authoritative: bool) -> void:
	if s.air > 0.0 or s.protect > 0.5:
		return
	var trail: Array = source.get("trail", [])
	if not trail.is_empty() and absf(s.y - trail[1]) < 2.0:
		var dx: float = s.x - trail[0]
		var dz: float = s.z - trail[2]
		var along: float = dx * trail[3] + dz * trail[4]
		if along >= -1.0 and along <= 7.0 and absf(dz * trail[3] - dx * trail[4]) <= 1.1:
			s.slime = Mechanics.SLIPPERY_TICKS
	var item: Array = source.get("debris", [])
	if item.is_empty() or s.protect > 0.0 or absf(s.y - item[2]) >= 1.6:
		return
	var x: float = s.x - item[1]
	var z: float = s.z - item[3]
	if x * x + z * z > 1.55 * 1.55 or s.vx * s.vx + s.vz * s.vz < 9.0:
		return
	var side := -1.0 if x * cos(s.yaw) - z * sin(s.yaw) < 0.0 else 1.0
	s.vx = s.vx * 0.76 + 2.0 * side * cos(s.yaw)
	s.vz = s.vz * 0.76 - 2.0 * side * sin(s.yaw)
	s.crash = 0.33
	s.spin = -side * 1.55
	s.stun = 0.12
	s.protect = 0.5
	s.streak = 0
	if authoritative:
		source.debris = []


static func attach_tow(source: Dictionary, cars: Array) -> bool:
	if source.finish_ms != 0 or source.air > 0.0 or source.protect > 0.0:
		return false
	if source.get("tow", 0):
		source.tow = 0
		source.towing = 0
		return true
	var target := {}
	var best := 14.0
	for d in cars:
		if d.id == source.id or d.finish_ms != 0 or d.get("tow", 0) or d.air > 0.0 or d.protect > 0.0 or absf(source.y - d.y) > 3.5:
			continue
		if not d.offroad and d.stun == 0.0 and Vector2(d.vx, d.vz).length() > 3.0:
			continue
		var gap := Vector2(d.x - source.x, d.z - source.z).length()
		if gap < best:
			best = gap
			target = d
	if target.is_empty():
		return false
	target.tow = source.id
	target.towing = 240
	return true


static func _tow(d: Dictionary, cars: Array) -> void:
	if not d.get("tow", 0):
		return
	var a := {}
	for state in cars:
		if state.id == d.tow:
			a = state
			break
	if (a.is_empty() or d.finish_ms != 0 or a.finish_ms != 0 or d.fall > 0.0 or a.fall > 0.0
		or d.towing <= 1 or absf(a.y - d.y) > 5.0 or a.get("tow", 0)):
		d.tow = 0
		d.towing = 0
		return
	d.towing -= 1
	var diff := Vector2(a.x - d.x, a.z - d.z)
	var gap := diff.length()
	if gap > 22.0:
		d.tow = 0
		d.towing = 0
		return
	if gap <= 3.8:
		return
	var direction := diff / gap
	var force := clampf(5.0 * (gap - 3.8) + 1.8 * Vector2(a.vx - d.vx, a.vz - d.vz).dot(direction), 0.0, 20.0)
	var impulse := direction * force / (60.0 * maxf(.7, d.mass))
	d.vx += impulse.x
	d.vz += impulse.y
