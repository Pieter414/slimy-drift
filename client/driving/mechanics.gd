extends RefCounted
## Fixed-step vehicle condition, transmitted through Rules.valid_state.
## Keep the same operations and precision in server/vehicle.go.

const Rules := preload("res://client/game/rules.gd")
const DT := 1.0 / 60.0
const PIT_TICKS := 120
const SLIPPERY_TICKS := 150
const ROLL_STEP := PI / 24.0
const TRANSFER := [0.0018, 0.0058, 0.0008]
const REBOUND := [0.46, 0.36, 0.56]
const ASSIST := [1.35, 0.0, 2.7]


static func torque(s: Dictionary, speed: float, top: float) -> float:
	var gear := int(s.get("tune", 0)) % 6
	var factor := 1.0
	if gear > 0:
		var limit := top * (0.22 + 0.156 * gear)
		var low := maxf(0.0, limit - top * 0.28)
		if gear > 1:
			factor = clampf(0.42 + 0.58 * speed / maxf(1.0, low), 0.42, 1.0)
		factor *= (1.0 + 0.025 * (5 - gear)) * clampf((limit * 1.04 - speed) / (0.04 * limit), 0.0, 1.0)
	if s._mods & (Rules.DAMAGE_MASK | Rules.BLOWOUT):
		if s.lost != 0:
			factor *= 0.73
		elif s.flat != 0:
			factor *= 0.89
		factor *= 1.0 - 0.38 * clampf((s.heat - 85.0) / 15.0, 0.0, 1.0)
	return factor


static func axle_grip(s: Dictionary, layout: int, throttle: float, sideways: float, transfer: float) -> Vector2:
	var load_factor := clampf((absf(sideways) - 8.0) / 6.0, 0.0, 1.0) * maxf(0.0, throttle)
	var front := 1.0 + transfer
	var rear := 1.0 - transfer
	match layout:
		0:
			rear *= 1.0 - 0.12 * load_factor
		1:
			front *= 1.0 - 0.12 * load_factor
		_:
			front *= 1.0 - 0.035 * load_factor
			rear *= 1.0 - 0.035 * load_factor
	if s._mods & (Rules.DAMAGE_MASK | Rules.BLOWOUT):
		var grip: float = 1.0 - 0.15 * s.wear / 100.0 - 0.12 * clampf((s.temp - 75.0) / 25.0, 0.0, 1.0)
		front *= grip
		rear *= grip
		var wheel: int = s.lost if s.lost != 0 else s.flat
		var retention := 0.48 if s.lost != 0 else 0.78
		if wheel > 2:
			rear *= retention
		elif wheel > 0:
			front *= retention
	return Vector2(front, rear)


static func _gauge(value: float) -> float:
	return roundf(clampf(value, 0.0, 100.0) * 1000.0) / 1000.0


static func _rounded(value: float) -> float:
	return roundf(value * 10000.0) / 10000.0


static func _heat_and_wear(s: Dictionary, car: Dictionary, throttle: float) -> void:
	var speed := sqrt(s.vx * s.vx + s.vz * s.vz) if s.air <= 0.0 else 0.0
	var load_factor := minf(1.0, speed / car.speed)
	var revs := load_factor
	var gear := int(s.tune) % 6
	if gear:
		revs = minf(1.15, load_factor / (0.22 + 0.156 * gear))
	var rate := 1.7 if s._mods & Rules.HARDCORE else 1.0
	var effort: float = maxf(0.0, throttle) * (0.36 + 0.64 * revs) + 0.21 * s.drifting
	s.heat = _gauge(s.heat + DT * ((2.6 + rate) * effort - 2.1 - 0.014 * s.heat))
	s.temp = _gauge(s.temp + DT * (3.7 * load_factor + 13.0 * s.drifting - 0.065 * s.temp))
	s.wear = _gauge(s.wear + DT * rate * (0.16 * load_factor + 0.53 * s.drifting + 0.22 * clampf((s.temp - 77.0) / 23.0, 0.0, 1.0)))
	if s.wear >= 100.0 and not s.flat and not s.lost:
		s.flat = 4


static func damage(s: Dictionary, power: float, spin: float) -> void:
	s.streak = 0
	if not int(s.get("_mods", 0)) & Rules.DAMAGE_MASK or power < 0.36:
		return
	var side := -1.0 if spin < 0.0 else 1.0
	var wheel := 1 + int(side > 0.0) + 2 * int(absf(spin) > 2.0)
	s.heat = _gauge(s.heat + 13.0 * power)
	s.wear = _gauge(s.wear + 4.0 * power)
	s.pull = _rounded(clampf(s.pull + side * power * 0.068, -0.18, 0.18))
	if power >= 0.56 and s.air == 0.0:
		_drop(s, 1)
	if power >= 0.72 and s.lost == 0:
		s.flat = wheel
		if s._mods & Rules.HARDCORE and power >= 0.90:
			s.lost = wheel
			s.flat = 0
	if power >= 0.94 and absf(spin) >= 3.0 and s.fall == 0.0 and s.roll == 0.0:
		s.roll = side * ROLL_STEP
		s.air = maxf(DT, s.air)
		s.vy = maxf(8.4, s.vy)
		s.stun = maxf(0.78, s.stun)


static func _drop(s: Dictionary, kind: int) -> void:
	if s.get("debris", []).is_empty():
		s.debris = [kind, _rounded(s.x), _rounded(s.y), _rounded(s.z), 360]


static func tick(s: Dictionary, car: Dictionary, throttle: float) -> void:
	if s.get("roll", 0.0) != 0.0:
		s.roll += signf(s.roll) * ROLL_STEP
		if absf(s.roll) >= TAU - 0.00001:
			s.roll = 0.0
	if s._mods & Rules.DAMAGE_MASK:
		_heat_and_wear(s, car, throttle)
	if s.get("slime", 0) > 0:
		s.slime -= 1
	# Prediction reuses server dictionaries. Never change a stored sample.
	if not s.get("debris", []).is_empty():
		s.debris = _aged(s.debris)
	if not s.get("trail", []).is_empty():
		s.trail = _aged(s.trail)
	if s.air > 0.0:
		s.streak = 0
		s.pit = 0
		return
	if s._mods & Rules.QUAKE_FORCE:
		var t := float(s._elapsed) * DT
		s.vx += 10.0 * sin(t * 5.0) * DT
		s.vz += 9.0 * sin(t * 11.0) * DT
		s.spin += .06 * cos(t * 7.0)
	elif s._mods & Rules.EARTHQUAKE:
		var offset := int(s._elapsed) % 1200 - 1050
		if offset >= 0:
			var t := offset * DT
			var envelope := sin(PI * t / 2.5)
			s.vx += 16.0 * sin(t * 9.0) * envelope * DT
			s.vz += 11.0 * sin(t * 17.0) * envelope * DT
			s.spin += 0.12 * envelope * cos(t * 7.0)
	if s.offroad or s.protect > 0.0 or s.vx * s.vx + s.vz * s.vz < 36.0:
		return
	if s._mods & Rules.CARGO and s._elapsed > 0:
		var block := int(s._elapsed) / 600
		if s._elapsed % 600 == 150 + (block * 79 + roundi(car.mass * 1000.0) * 23) % 270:
			_drop(s, 2)
	if s._mods & Rules.SLIME and s.get("trail", []).is_empty():
		var speed := sqrt(s.vx * s.vx + s.vz * s.vz)
		s.trail = [_rounded(s.x), _rounded(s.y), _rounded(s.z), _rounded(s.vx / speed), _rounded(s.vz / speed), 108]


static func _aged(item: Array) -> Array:
	if item[-1] <= 1:
		return []
	var result := item.duplicate()
	result[-1] -= 1
	return result


static func repair(s: Dictionary, track: Dictionary, near: Dictionary, shoulder: float) -> void:
	if not int(s.get("_mods", 0)) & Rules.PADS:
		return
	var offset := absf(near.offset)
	if (s.air > 0.0 or s.vx * s.vx + s.vz * s.vz > 2.25 or near.get("shortcut", false)
		or offset < track.half_width - 0.2 or offset > track.half_width + shoulder):
		s.pit = 0
		return
	var path: PackedVector2Array = track.path
	var unit := path.size() / 8
	if unit == 0:
		s.pit = 0
		return
	var index := ((int(near.segment) + unit / 2) / unit % 8) * unit
	var tangent := (path[(index + 1) % path.size()] - path[index]).normalized()
	if absf((Vector2(s.x, s.z) - path[index]).dot(tangent)) > 6.0:
		s.pit = 0
		return
	s.pit = mini(PIT_TICKS, s.pit + 1)
	if s.pit == PIT_TICKS:
		s.burst = 0
		if s._mods & Rules.FUEL:
			s.fuel = 100.0
		s.heat = 0.0
		s.temp = 0.0
		s.wear = 0.0
		s.pull = 0.0
		s.lost = 0
		s.flat = 0
		s.slime = 0
		s.dirt = 0
