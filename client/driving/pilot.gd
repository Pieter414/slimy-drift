extends RefCounted
## Rivals steer the same fixed-step cars as the player. Styles decide how to
## handle traffic. Everyone launches at green and can use the whole throttle.
const Drive := preload("res://client/driving/drive_model.gd")
const Rules := preload("res://client/game/rules.gd")
const RETRY_LINES := [1.35, 0.0, -0.6, 0.6, -1.35]
const CHILL := 0
const WILD := 2
const ADVERSE := Rules.ICE | Rules.WEATHER | Rules.NO_BRAKES | Rules.GRAVITY
const GRID_CAUTION := [.15, 1., .5, .38, 0., .84, .74, .24, .61]
const FUEL_RESERVE := 45.0 # Room to try the next pad when traffic blocks this one.
const CORNER_ACCEL := 2.05 # m/s², including thrust angled into a powered drift
const BRAKE_DECEL := 9.6 # Leave some of the available braking force for steering.
const TURN_IN := 14.0 # Start rotating this many meters before the bend.

var caution := 0.0
var _lane: float
var _home_lane: float
var _level: int
var _stuck := 0.0
var _opponent := {}
var _attack_time := 0.0
var _cooldown := 0.0
var _track: Dictionary
var _technical := false
var _limits: PackedFloat32Array
var _spacing: float
var _retry_gate := -1
var _retries := 0
var _recoveries := 0
var _parking := 0
var _pull_in := false


func _init(seat: int, level: int, track: Dictionary, limits := PackedFloat32Array()) -> void:
	_level = level
	_home_lane = -1.35 if seat % 2 else 1.35
	set_course(track, limits)


## Each trio mixes a pro, a rookie and a midfield driver. Index by rival,
## independent of human seats. Leave reference laps and replay pilots alone.
func set_grid(index: int, count: int) -> void:
	caution = .5 if count == 1 else GRID_CAUTION[index]
	match _level:
		CHILL:
			caution = .12 + .88 * caution
		WILD:
			caution *= .85


## A turnaround reverses the velocities and all path indices. Forget
## opponents and steering commitments made before the switch.
func set_course(track: Dictionary, limits := PackedFloat32Array()) -> void:
	_lane = _home_lane
	_opponent = {}
	_attack_time = 0.0
	_stuck = 0.0
	_retry_gate = -1
	_retries = 0
	_parking = 0
	_pull_in = false
	_track = track
	_technical = track.ramps.size() >= 6 and not track.get("two_way", false)
	_spacing = track.distance / track.path.size()
	_limits = speed_plan(track) if limits.is_empty() else limits


# Work backwards from each bend. Speed squared can only decrease by 2ad
# over d meters of braking. All rivals can share one plan for the circuit.
static func speed_plan(track: Dictionary) -> PackedFloat32Array:
	var path: PackedVector2Array = track.path
	var n := path.size()
	var spacing: float = track.distance / n
	var turn_in := roundi(TURN_IN / spacing)
	var ramps := PackedInt32Array(track.ramps)
	var limits := PackedFloat32Array()
	limits.resize(n)
	for i in n:
		var a := path[i] - path[i - 3]
		var b := path[(i + 3) % n] - path[i]
		var curvature := absf(a.angle_to(b)) / (3.0 * spacing)
		# A steeper descent leaves less time to rotate on the ice.
		var corner := CORNER_ACCEL - 0.55 * maxf(0.0, track.road_accel[i])
		limits[posmod(i - turn_in, n)] = corner / maxf(curvature, 0.001)
	# A second pass handles the seam at the finish line.
	for j in range(2 * n - 1, -1, -1):
		var i := j % n
		var decel := BRAKE_DECEL - maxf(0.0, track.road_accel[i])
		var next := limits[(i + 1) % n] + 2.0 * decel * spacing
		var ramp := ramps.find(i)
		if ramp >= 0:
			# Allow for a second without brakes. Keep enough speed to clear
			# the far bank even when the next turn starts at the landing.
			var bank := int(track.landings[ramp])
			var launch := path[i].distance_to(path[bank]) + 1.8
			next = maxf(launch * launch, minf(26.0 ** 2, limits[(i + 8) % n]))
		limits[i] = minf(limits[i], next)
	for i in n:
		limits[i] = sqrt(limits[i])
	return limits


func input_for(
	s: Dictionary, car: Dictionary, dt: float, traffic: Array[Dictionary] = [], laps: int = 1
) -> Vector2:
	if s.fall > 0.0:
		_opponent = {}
		return Vector2.ZERO
	var path: PackedVector2Array = _track.path
	var pos := Vector2(s.x, s.z)
	var velocity := Vector2(s.vx, s.vz)
	var speed := velocity.length()
	var near: Dictionary = s.near
	var k := int(near.segment)
	var size := path.size()
	var front := Drive.forward(s.yaw)
	var reach := (3.4 + speed * 1.43) / _spacing
	var target_i := (k + floori(near.t + reach)) % size
	var end := path[(target_i + 1) % size]
	var dir := (end - path[target_i]).normalized()
	var target := path[target_i].lerp(end, fposmod(near.t + reach, 1.0))
	var bend := absf(near.tangent.angle_to(dir)) / (reach * _spacing)
	var target_speed := lerpf(_limits[k], _limits[(k + 1) % size], near.t)
	# Let a trailing rival carry its extra tire grip into the bends.
	# A leading car still needs enough speed to clear each jump.
	var assist := float(s.get("assist", 0.0))
	target_speed *= 1.0 + 0.07 * maxf(0.0, assist)
	# Ease the pace in tight turns on low-grip cars. Keep the full
	# speed plan above 18 m/s so the same cars can still clear gaps.
	var grip: float = car.grip * (1.0 + 0.09 * minf(0.0, assist))
	var margin := clampf((1.4 - grip) * 0.5, 0.0, 0.08)
	var mods := int(s.get("_mods", 0))
	if mods & (Rules.ICE | Rules.WEATHER):
		margin = maxf(margin, 0.05)
	# Carry up to 10% more through consecutive hairpins. Check the grade
	# 14 m ahead as well as here. Keep the full margin on steep descents
	# and leave the jump and adverse-condition plans alone.
	var corner := -margin
	if _technical and (mods & ADVERSE) == 0:
		var slope := maxf(_track.road_accel[k], _track.road_accel[(k + 5) % size])
		var pace := clampf((0.48 - slope) * 4.0, 0.0, 1.0)
		corner += pace * (0.1 + 0.9 * margin)
	# Rookies lift earlier for bends. Taper the extra lift below 8 m/s so
	# low-grip cars can still rotate out of the tightest uphill hairpins.
	if caution > 0.0 and s._gates > 0 and s._gates != _retry_gate:
		var lift := .11 if _technical else .16
		if mods & ADVERSE:
			lift *= .5
		# Learn the route so a first-lap gap doesn't compound over five laps.
		var lap := 1 + (int(s._gates) - 1) / Drive.GATES
		corner -= caution * lift * clampf((target_speed - 5.0) / 3.0, 0.0, 1.0) / (lap * lap)
	target_speed *= 1.0 + corner * clampf((18.0 - target_speed) / 6.0, 0.0, 1.0)
	if mods & Rules.NO_BRAKES:
		# Lift up to 70 m early. Keep the full run-up for each jump.
		var coast := target_speed * target_speed
		for distance in range(1, 26):
			var limit := _limits[(k + distance) % size]
			coast = minf(coast, limit * limit + distance * 2.0 * 1.12 * _spacing)
		target_speed = sqrt(coast)
		for lip in _track.ramps:
			if k >= lip - 18 and k <= lip:
				target_speed = maxf(target_speed, 22.0)
	if mods & Rules.GRAVITY:
		# In low gravity a fast launch can overshoot the next turn.
		for lip in _track.ramps:
			if k >= lip - 18 and k <= lip:
				target_speed = minf(target_speed, 16.0)
	var needs_fuel: bool = mods & Rules.FUEL and s.fuel < FUEL_RESERVE and s.air == 0.0 and s._gates > 0
	if not needs_fuel or _retry_gate != s._gates:
		_parking = 0
	if _recoveries != s.recoveries:
		_parking = 0
		_pull_in = false
		if needs_fuel and speed < .05 and s.protect > 1.0:
			_parking = 20 * 60
		if _retry_gate != s._gates:
			_retries = 0
		_retry_gate = s._gates
		_retries += 1
		_recoveries = s.recoveries
		_opponent = {}
	if not traffic.is_empty():
		target_speed = minf(target_speed, _choose_line(s, traffic, speed, bend, dt))
	# Avoid repeating the same fall from a standing start after a reset.
	var line := _lane
	if mods & Rules.NO_BRAKES and line == _home_lane:
		line = 0.0
	if _retry_gate == s._gates:
		line = RETRY_LINES[_retries % RETRY_LINES.size()]
	line *= 1.0 - 2.0 * margin
	var pit_approach := false
	if needs_fuel and (s._gates < laps * 8 or _parking > 0):
		if s.pit > 0:
			_stuck = 0.0
			return Vector2.ZERO
		if _parking > 0:
			var axes := _recovery_stop(s, pos, velocity, front)
			if axes.is_finite():
				return axes
		# Both halves of the pad count, including the six metres past
		# the hoop. After recovery, aim for the pad at this gate first.
		var stage := int(s._gates)
		var gate_index := stage % 8 * (size / 8)
		var remaining := wrapf(gate_index - (k + float(near.t)), -size * .5, size * .5) * _spacing
		if stage > 1 and remaining > size * _spacing / 8 - 6.0:
			remaining -= size * _spacing / 8
			gate_index = posmod(gate_index - size / 8, size)
		if remaining > -6.0 and remaining < 52.0 and not (_retries > 0 and _retry_gate == s._gates):
			_opponent = {}
			target_speed = minf(target_speed, sqrt(3.3 * maxf(0.0, remaining - 8.0)))
			var tangent := (path[(gate_index + 1) % size] - path[gate_index]).normalized()
			var approach := path[gate_index - 5] - path[gate_index - 6]
			var turn := approach.angle_to(tangent)
			# Coast to the outer pad unless the downhill slide needs
			# more room. On descents, aim for the inside of the bend.
			var side := signf(_home_lane)
			if absf(turn) > .15:
				side = -signf(turn)
				if _track.road_accel[gate_index - 4] > .05:
					side = -side
			if remaining < 24.0:
				# Follow the curved shoulder until we're inside the actual pad.
				pit_approach = true
				var wide: float = _track.half_width + .7 + clampf((5.0 - remaining) * .25, 0.0, 1.6)
				wide -= clampf((remaining - 12.0) * .16, 0.0, 2.0)
				line = wide * side
				# Leave room for the last seconds of outward slide.
				if remaining > 5.0:
					var outward: float = near.tangent.cross(velocity) * side
					line -= side * clampf(near.offset * side + outward * 1.5 - _track.half_width, 0.0, 2.4)
				if grip < 1.4 and absf(turn) > .15 and _track.road_accel[gate_index - 4] > .05:
					target_speed = minf(target_speed, 3.2)
				if remaining < 10.0:
					target_speed = 2.4
					if absf((pos - path[gate_index]).dot(tangent)) < 5.9 and absf(near.offset) >= _track.half_width - .2:
						target_speed = 0.0
			else:
				line += side * 1.2
	target += Vector2(-dir.y, dir.x) * line

	# Aim the velocity vector through the next corner. The nose can point
	# much further into the bend than the direction the tires actually travel.
	var delta := target - pos
	var moving := velocity.normalized() if speed > 3.0 else front
	var error := moving.angle_to(delta)
	var curvature := 2.0 * sin(error) / maxf(delta.length(), 3.0)
	var grade: float = _track.road_accel[k]
	# On downhill switchbacks the centerline may straighten while the
	# car is still sliding. Limit throttle until our own line straightens.
	if grade > 0.0:
		target_speed = minf(target_speed, sqrt(1.4 / maxf(0.001, absf(curvature) * grade)))
	# Only ask the tires for the force the slope isn't already providing.
	var lateral := curvature * speed * speed - moving.cross(near.tangent) * grade
	var desired := clampf(lateral / 1.94, -1.32, 1.32)
	var slide := moving.angle_to(front)
	var rate := clampf(curvature * speed, -1.1, 1.1)
	# With the car sideways, some power goes into cornering. Unwind
	# the slide when braking so the tires can slow the car down.
	var push := maxf(0.0, lateral * sin(slide) * 0.87)
	push -= moving.dot(near.tangent) * grade
	var response := 0.2
	if pit_approach:
		response = .4
		push = minf(push, maxf(0.0, -grade))
	if assist < 0 and grade > 0 and target_speed < speed and mods & (Rules.ICE | Rules.WEATHER):
		# Brake harder downhill when the leading car has less front grip.
		response += .15 * -assist * minf(1.0, grade * 2.0)
	if mods & Rules.NO_BRAKES and _retries % 2 == 1 and _retry_gate == s._gates and target_speed < 14.0:
		# Try a sharper lift on alternate attempts through a hairpin.
		response = 0.4
	var throttle := clampf((target_speed - speed) * response + minf(push / car.accel, 0.95), -1.0, 1.0)
	if mods & Rules.NO_BRAKES:
		throttle = maxf(0.0, throttle)
	desired *= 1.0 + 1.33 * minf(0.0, throttle)
	var steer := clampf((desired - slide) * 4.4 + rate * 2.0 - s.steer * 0.16, -1.0, 1.0)
	if speed < 4.0:
		steer = clampf(front.angle_to(delta) * 2.1, -1.0, 1.0)
	if not _opponent.is_empty():
		# Commit briefly, then return to the racing line even on a miss.
		var across: float = _opponent.near.offset - near.offset
		var check := clampf(across * 0.32, -0.83, 0.83)
		return Vector2(clampf(steer + check, -1.0, 1.0), clampf(throttle + .32, 0.0, 1.0))
	_stuck = _stuck + dt if speed < 1.4 or absf(error) > 1.6 else 0.0
	if _stuck > 2.6:
		Drive.reset_car(s, _track)
		_stuck = 0.0
		return Vector2.ZERO
	return Vector2(steer, throttle)


# A recovery places us beside a working pad. Take a short uphill run,
# then turn downhill onto the shoulder. Only normal service can refuel us.
func _recovery_stop(s: Dictionary, pos: Vector2, velocity: Vector2, front: Vector2) -> Vector2:
	var path: PackedVector2Array = _track.path
	var n := path.size()
	var index := (int(s._gates) - 1) % 8 * (n / 8)
	var tangent := (path[(index + 1) % n] - path[index]).normalized()
	var delta := pos - path[index]
	var along := delta.dot(tangent)
	var speed := velocity.length()
	# A sharp exit can throw us off the road from a standing start
	# on the shoulder. Pass it if we still have a sector in reserve.
	var exit_turn := tangent.angle_to(path[(index + 7) % n] - path[(index + 6) % n])
	if s.fuel >= 26.0 and absf(exit_turn) > .35:
		_parking = 0
		return Vector2.INF
	if absf(along) >= 7.5 or delta.length_squared() >= 100.0 or speed > 4.0:
		# Another car knocked us out of the service area. Resume racing.
		_parking = 0
		return Vector2.INF
	_parking -= 1
	_opponent = {}
	_stuck = 0.0
	var gear := -1 if _track.road_accel[index] < -.002 else 1
	var side := signf(_home_lane)
	var future := posmod(index + gear * 3, n)
	var turn := tangent.angle_to(path[(future + 1) % n] - path[future]) * gear
	if absf(turn) > .01:
		side = -signf(turn)
	var rolling := velocity.dot(front)
	if not _pull_in and along * gear > -4.8:
		return Vector2(-side, clampf((-gear * 1.8 - rolling) * .75, -1.0, 1.0))
	_pull_in = true
	if absf(s.near.offset) >= _track.half_width - .2:
		return Vector2(0.0, clampf(-rolling * .7, -1.0, 1.0))
	# Limit the turn to one radian so there is room to straighten up.
	var angle := tangent.angle_to(front)
	var steer := clampf((side - angle * gear) * 4.0, -1.0, 1.0)
	var signed_speed := -speed if rolling < 0.0 else speed
	var throttle := clampf((gear * 1.6 - signed_speed) * .85, -1.0, 1.0)
	return Vector2(steer, throttle)


# Choose a passing lane using longitudinal and lateral separation on the road.
# Wild drivers can trade a clean pass for a shoulder check or a rear impact.
func _choose_line(
	s: Dictionary, traffic: Array[Dictionary], speed: float, bend: float, dt: float
) -> float:
	_cooldown = maxf(0.0, _cooldown - dt)
	_attack_time -= dt
	var grounded: bool = s.air == 0.0 and s.stun == 0.0
	if not _opponent.is_empty():
		if (_attack_time > 0 and grounded and bend < .028 and s.protect == 0
				and _opponent.protect == 0 and _opponent.finish_ms == 0 and _opponent.fall == 0):
			return INF
		_opponent = {}
	var pos := Vector2(s.x, s.z)
	var along: Vector2 = s.near.tangent
	var right := Vector2(-along.y, along.x)
	var attack: bool = (
		_retry_gate != s._gates and _level == WILD and _cooldown == 0 and grounded and s.protect == 0 and speed > 7.0
		and bend < 0.016 and absf(s.near.offset) < 3.8 and Drive.forward(s.yaw).dot(along) > 0.88
	)
	var best := INF
	var obstruction := {}
	var gap := 18.0
	for other in traffic:
		if other.id == s.id or other.finish_ms != 0 or other.fall > 0.0 or absf(other.y - s.y) > 1.55:
			continue
		var distance := Vector2(other.x, other.z) - pos
		var d2 := distance.length_squared()
		if d2 > 324.0:
			continue
		var ahead := along.dot(distance)
		var side := absf(right.dot(distance))
		var rival_speed := Vector2(other.vx, other.vz).dot(along)
		var closing := speed - rival_speed
		# Matched engines can run nose to tail off the line. Only look for
		# a pass when gaining, or both columns would dive into the same gap.
		if ahead >= -0.5 and ahead < gap and side < 2.9 and (closing > 0.5 or ahead < 4.8):
			obstruction = other
			gap = ahead
		if not attack or other.protect > 0 or absf(other.near.offset) > 3.8:
			continue
		if rival_speed < 7.0:
			continue
		# Aim at where both cars will be in a third of a second.
		var beside := side >= 1.9 and side < 5.5 and absf(ahead - closing * 0.33) < 2.3
		var behind := side < 1.9 and ahead > 3.5 and ahead < 10.0 and closing > 3.0
		if (beside or behind) and d2 < best:
			_opponent = other
			best = d2
	if not _opponent.is_empty():
		_attack_time = 35.0 / 60.0
		_cooldown = 3.0 + 0.19 * s.id
		_lane = _opponent.near.offset
		return INF
	# Don't hesitate on ice or when brakes may be unavailable. Commit
	# to the escape lane before a spin can block the whole queue.
	var hesitation := 0.0 if int(s.get("_mods", 0)) & ADVERSE else caution
	var line := _home_lane
	var limit := INF
	if not obstruction.is_empty():
		var offset: float = obstruction.near.offset
		if along.dot(obstruction.near.tangent) < 0.0:
			offset = -offset
		var direction := 1.0 if s.near.offset > offset else -1.0
		line = clampf(offset + direction * 3.2, -3.7, 3.7)
		if absf(line - offset) < 2.8:
			line = clampf(offset - direction * 3.2, -3.7, 3.7)
		# Chill drivers leave extra braking room, especially behind the player.
		# A less confident driver waits for a bigger opening to pass.
		var lift := minf(18.0, (16.0 if _level == CHILL else 9.0) + 5.0 * hesitation)
		if gap > 1.0 and gap < lift:
			var pace := Vector2(obstruction.vx, obstruction.vz).dot(along)
			var space := (9.0 if _level == CHILL else 5.0) + 1.8 * hesitation
			var minimum := 1.8 if _level == CHILL else 7.0
			limit = maxf(minimum, pace + (gap - space) * 0.8)
	_lane = move_toward(_lane, line, dt * (6.5 - 2.0 * hesitation))
	return limit
