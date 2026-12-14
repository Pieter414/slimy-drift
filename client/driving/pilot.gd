extends RefCounted
## Rivals steer the same fixed-step cars as the player. Styles decide how to
## handle traffic. Everyone launches at green and can use the whole throttle.
const Drive := preload("res://client/driving/drive_model.gd")
const CHILL := 0
const WILD := 2
const CORNER_ACCEL := 9.8 # m/s², including thrust angled into a powered drift
const BRAKE_DECEL := 9.5 # Leave some of the available braking force for steering.
const TURN_IN := 17.0 # Start rotating this many meters before the bend.
const FLIGHT := 39.0 # Typical distance without brakes after a fast launch.

var _lane: float
var _home_lane: float
var _level: int
var _stuck := 0.0
var _opponent := {}
var _attack_time := 0.0
var _cooldown := 0.0
var _track: Dictionary
var _limits: PackedFloat32Array
var _spacing: float


func _init(seat: int, level: int, track: Dictionary, limits := PackedFloat32Array()) -> void:
	_level = level
	_home_lane = -1.65 if seat % 2 else 1.65
	_lane = _home_lane
	_track = track
	_spacing = track.distance / track.path.size()
	_limits = speed_plan(track) if limits.is_empty() else limits


# Work backwards from each bend. Speed squared can only decrease by 2ad
# over d meters of braking. All rivals can share one plan for the circuit.
static func speed_plan(track: Dictionary) -> PackedFloat32Array:
	var path: PackedVector2Array = track.path
	var n := path.size()
	var spacing: float = track.distance / n
	var turn_in := roundi(TURN_IN / spacing)
	var flight := roundi(FLIGHT / spacing)
	var ramps := PackedInt32Array(track.ramps)
	var limits := PackedFloat32Array()
	limits.resize(n)
	for i in n:
		var a := path[i] - path[i - 3]
		var b := path[(i + 3) % n] - path[i]
		var curvature := absf(a.angle_to(b)) / (3.0 * spacing)
		limits[posmod(i - turn_in, n)] = CORNER_ACCEL / maxf(curvature, 0.001)
	# A second pass handles the seam at the finish line.
	for j in range(2 * n - 1, -1, -1):
		var i := j % n
		var next := limits[(i + 1) % n] + 2.0 * BRAKE_DECEL * spacing
		if i in ramps:
			next = minf(next, limits[(i + flight) % n])
		limits[i] = minf(limits[i], next)
	for i in n:
		limits[i] = sqrt(limits[i])
	return limits


func input_for(
	s: Dictionary, car: Dictionary, dt: float, traffic: Array[Dictionary] = []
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
	var reach := (6.0 + speed * 0.98) / _spacing
	var target_i := (k + floori(near.t + reach)) % size
	var end := path[(target_i + 1) % size]
	var dir := (end - path[target_i]).normalized()
	var target := path[target_i].lerp(end, fposmod(near.t + reach, 1.0))
	var bend := absf(near.tangent.angle_to(dir)) / (reach * _spacing)
	var target_speed := lerpf(_limits[k], _limits[(k + 1) % size], near.t)
	if not traffic.is_empty():
		target_speed = minf(target_speed, _choose_line(s, traffic, speed, bend, dt))
	target += Vector2(-dir.y, dir.x) * _lane

	# Aim the velocity vector through the next corner. The nose can point
	# much further into the bend than the direction the tires actually travel.
	var delta := target - pos
	var moving := velocity.normalized() if speed > 3.0 else front
	var error := moving.angle_to(delta)
	var curvature := 2.0 * sin(error) / maxf(delta.length(), 3.0)
	var lateral := curvature * speed * speed
	var desired := clampf(lateral / 8.1, -1.24, 1.24)
	var slide := moving.angle_to(front)
	var rate := clampf(curvature * speed, -1.1, 1.1)
	var steer := clampf((desired - slide) * 1.9 + rate * 0.52 - s.steer * 0.10, -1.0, 1.0)
	if speed < 7.0 or absf(error) > 1.3:
		steer = clampf(front.angle_to(delta) * 2.1, -1.0, 1.0)
	if not _opponent.is_empty():
		# Commit briefly, then return to the racing line even on a miss.
		var across: float = _opponent.near.offset - near.offset
		var check := clampf(across * 0.32, -0.83, 0.83)
		return Vector2(clampf(steer + check, -1.0, 1.0), 1.0)
	if absf(error) > 0.9:
		target_speed = minf(target_speed, 10.0)
	var push := maxf(0.0, lateral * sin(slide))
	var throttle := clampf((target_speed - speed) * 0.65 + minf(push / car.accel, 0.95), -1.0, 1.0)
	_stuck = _stuck + dt if speed < 1.4 or absf(error) > 1.6 else 0.0
	if _stuck > 2.6:
		Drive.reset_car(s, _track)
		_stuck = 0.0
		return Vector2.ZERO
	return Vector2(steer, throttle)


# Choose a passing lane using longitudinal and lateral separation on the road.
# Wild drivers can trade a clean pass for a shoulder check or a rear impact.
func _choose_line(
	s: Dictionary, traffic: Array[Dictionary], speed: float, bend: float, dt: float
) -> float:
	_cooldown = maxf(0.0, _cooldown - dt)
	_attack_time -= dt
	if not _opponent.is_empty():
		if _attack_time > 0 and s.protect == 0 and _opponent.protect == 0 and _opponent.finish_ms == 0:
			return INF
		_opponent = {}
	var pos := Vector2(s.x, s.z)
	var along: Vector2 = s.near.tangent
	var right := Vector2(-along.y, along.x)
	var attack: bool = (
		_level == WILD and _cooldown == 0 and s.protect == 0 and speed > 12.0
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
		_attack_time = 0.52
		_cooldown = 3.0 + 0.19 * s.id
		_lane = _opponent.near.offset
		return INF
	var line := _home_lane
	var limit := INF
	if not obstruction.is_empty():
		var offset: float = obstruction.near.offset
		var direction := 1.0 if s.near.offset > offset else -1.0
		line = clampf(offset + direction * 3.2, -3.7, 3.7)
		if absf(line - offset) < 2.8:
			line = clampf(offset - direction * 3.2, -3.7, 3.7)
		# Chill drivers leave extra braking room, especially behind the player.
		if gap > 1.0 and gap < (16.0 if _level == CHILL else 9.0):
			var pace := Vector2(obstruction.vx, obstruction.vz).dot(along)
			var space := 9.0 if _level == CHILL else 5.0
			var minimum := 1.8 if _level == CHILL else 7.0
			limit = maxf(minimum, pace + (gap - space) * 0.8)
	_lane = move_toward(_lane, line, dt * 6.5)
	return limit
