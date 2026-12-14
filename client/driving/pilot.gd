extends RefCounted
## A pursuit driver with the same throttle, braking and steering limits as a player.
const Drive := preload("res://client/driving/drive_model.gd")
const CHILL := 0
const WILD := 2
const CRUISE := [0.55, 0.77, 0.94]
const CORNER_ACCEL := [8.0, 11.0, 15.0]

var _lane: float
var _home_lane: float
var _level: int
var _pace: float
var _stuck := 0.0
var _start_delay: float
var _opponent := {}
var _attack_time := 0.0
var _cooldown := 0.0


func _init(seat: int, level: int) -> void:
	_level = level
	_home_lane = [-1.5, 1.6, -0.6, 2.1, -2.1, 0.85, -1.2, 1.0][seat - 1]
	_lane = _home_lane
	_pace = 1.0 - fposmod(seat * 0.043, 0.14)
	_start_delay = 0.06 * (seat % 4) + [0.68, 0.24, 0.0][level]
	if level == CHILL:
		_start_delay += floori((seat - 1) * 0.5) * 0.28


func input_for(
	s: Dictionary, car: Dictionary, path: PackedVector2Array, dt: float,
	traffic: Array[Dictionary] = [], track: Dictionary = {}
) -> Vector2:
	if s.fall > 0.0:
		_opponent = {}
		return Vector2.ZERO
	if _start_delay > 0:
		_start_delay -= dt
		return Vector2.ZERO
	var pos := Vector2(s.x, s.z)
	var speed := Vector2(s.vx, s.vz).length()
	var near: Dictionary = s.near
	var k := int(near.segment)
	# Look through the bend. Current tracks use 2.8 m sample spacing.
	var size := path.size()
	var preview := clampi(roundi(speed * 0.22), 2, 10)
	var ahead := k + preview
	var d1 := (path[(ahead + 3) % size] - path[(ahead - 2) % size]).normalized()
	var d2 := (path[(ahead + 8) % size] - path[(ahead + 3) % size]).normalized()
	var bend := absf(d1.angle_to(d2)) / 14.0
	var cruise: float = car.speed * CRUISE[_level]
	var corner := sqrt(CORNER_ACCEL[_level] / maxf(0.002, bend))
	var target_speed := minf(cruise, corner) * _pace
	if not traffic.is_empty():
		var limit := _choose_line(s, traffic, speed, bend, dt)
		target_speed = minf(limit, target_speed)
	# Look into the turn instead of tracking a single point on the centerline.
	var reach := 2.6 + speed * 0.16
	var target_i := (k + floori(near.t + reach)) % size
	var end := path[(target_i + 1) % size]
	var dir := (end - path[target_i]).normalized()
	var target := path[target_i].lerp(end, fposmod(near.t + reach, 1.0))
	target += Vector2(-dir.y, dir.x) * _lane
	var front := Drive.forward(s.yaw)
	var angle := front.angle_to((target - pos).normalized())
	var slip := front.angle_to(Vector2(s.vx, s.vz)) if speed > 6 else 0.0
	var steer := clampf((angle - 0.6 * slip) * 2.35 - s.steer * 0.14, -1.0, 1.0)
	if not _opponent.is_empty():
		# Commit briefly, then return to the racing line even on a miss.
		var across: float = _opponent.near.offset - near.offset
		var check := clampf(across * 0.32, -0.83, 0.83)
		return Vector2(clampf(steer + check, -1.0, 1.0), 1.0)
	if absf(angle) > 0.9:
		target_speed = minf(target_speed, 10.0)
	var throttle := clampf((target_speed - speed) * 0.32 + 0.25, -0.92, 1.0)
	_stuck = _stuck + dt if speed < 1.4 or absf(angle) > 1.6 else 0.0
	if _stuck > 2.6 and not track.is_empty():
		Drive.reset_car(s, track)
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
		if ahead >= -0.5 and ahead < gap and side < 2.9:
			obstruction = other
			gap = ahead
		if not attack or other.protect > 0 or absf(other.near.offset) > 3.8:
			continue
		var rival_speed := Vector2(other.vx, other.vz).dot(along)
		var closing := speed - rival_speed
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
