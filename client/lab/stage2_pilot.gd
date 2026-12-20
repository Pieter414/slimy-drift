extends "res://client/driving/pilot.gd"
## One private pilot per challenger. The network chooses an action every six
## ticks; corner eligibility and the stock controller run on every tick.
const Policy := preload("res://client/lab/policy.gd")
const Start := preload("res://client/game/start_rules.gd")

var policy: Policy
var handbrake := false
var degraded := false
var speed_bias := 0.0
var line_offset := 0.0
var direct_axes := Vector2.ZERO
var _held := PackedFloat32Array()
var _best := 0.0


func _init(lane: int, track: Dictionary, limits: PackedFloat32Array, driver: Policy) -> void:
	super(lane, 1, track, limits.duplicate())
	policy = driver
	match policy.profile:
		"pro": set_grid(0, 3)
		"midfield": set_grid(0, 1)
		"rookie": set_grid(1, 3)
		"least_cautious": set_grid(4, 5)


func _to_lip(near: Dictionary) -> float:
	var n := _limits.size()
	var ahead := float(n)
	for lip in _track.ramps:
		ahead = minf(ahead, fposmod(lip - near.segment - near.t, n))
	return ahead * _spacing


func _corner_open(s: Dictionary) -> bool:
	var i: int = s.near.segment
	return (s._gates > 0 and s.air == 0.0 and s.fall == 0.0 and s.protect == 0.0 and s.stun == 0.0
		and _recoveries == s.recoveries and not (_retries > 0 and _retry_gate == s._gates)
		and maxf(_limits[i], _limits[(i + 1) % _limits.size()]) < 18.0 and _to_lip(s.near) > 50.0)


func _tangent(i: int) -> Vector2:
	var path: PackedVector2Array = _track.path
	return (path[(i + 1) % path.size()] - path[i]).normalized()


func observation(s: Dictionary, car: Dictionary) -> PackedFloat32Array:
	var near: Dictionary = s.near
	var i: int = near.segment
	var n := _limits.size()
	var front := Drive.forward(s.yaw)
	var velocity := Vector2(s.vx, s.vz)
	var gate := float(s._gates % Drive.GATES) / Drive.GATES
	var ahead := fposmod(gate - Drive.progress(_track.path, near), 1.0)
	var elapsed := int(s._race_ticks) * 1000 / 60
	var result := PackedFloat32Array([
		velocity.dot(front) / 40.0, velocity.dot(Vector2(-front.y, front.x)) / 20.0,
		near.tangent.angle_to(front) / PI, s.yaw_rate / 4.0, near.offset / _track.half_width,
		_track.half_width / 20.0, _track.road_accel[i] / 4.0, s.air / 2.0, s.fall / Drive.FALL_TIME,
		s.protect / 2.0, s.progress, _best, ahead * _track.distance / 500.0, _to_lip(near) / 200.0,
		car.grip / 2.0, car.accel / 10.0, car.speed / 40.0, caution, elapsed / (Start.LAP_SECONDS * 1000.0),
		_limits[i] / 40.0,
	])
	var slopes := PackedFloat32Array([_track.slopes[i]])
	for metres in [10, 30, 60]:
		var k := (i + roundi(metres / _spacing)) % n
		result.append(near.tangent.angle_to(_tangent(k)) / PI)
		result.append(_limits[k] / 40.0)
		slopes.append(_track.slopes[k])
	var bend := _tangent(posmod(i - 3, n)).angle_to(_tangent((i + 3) % n))
	result.append(bend / (6.0 * _spacing * .15))
	result.append_array(slopes)
	result.append(_lane / _track.half_width)
	result.append(s.steer)
	result.append(float(_corner_open(s)))
	for j in result.size():
		result[j] = clampf(result[j], -1.0, 1.0)
	return result


func _decide(s: Dictionary, car: Dictionary) -> bool:
	var obs := observation(s, car)
	for value in obs:
		if not is_finite(value):
			return false
	_held = policy.predict(obs)
	for value in _held:
		if not is_finite(value) or absf(value) > 1.0:
			return false
	return _held.size() == Policy.OUTPUTS[policy.mode]


func input_for(
	s: Dictionary, car: Dictionary, dt: float, traffic: Array[Dictionary] = [], laps: int = 1
) -> Vector2:
	_best = maxf(_best, s.progress)
	var decide := _held.is_empty() or int(s._race_ticks) % Policy.TICKS == 0
	if not degraded and decide and not _decide(s, car):
		degraded = true
		handbrake = false
		_lane = _home_lane
	if degraded:
		return super.input_for(s, car, dt, traffic, laps)
	if policy.mode == "direct":
		handbrake = _held[2] > 0.0
		direct_axes = Vector2(_held[0], _held[1])
		return direct_axes
	var allowed := _corner_open(s)
	speed_bias = .08 * _held[0] if allowed else 0.0
	var line := _held[1] if allowed and policy.mode == "line" else 0.0
	var home := _home_lane
	if line != 0.0:
		var room := maxf(0.0, _track.half_width - Drive.RADIUS - absf(home))
		line_offset = minf(.75, room) * line
		_home_lane += line_offset
	elif line_offset != 0.0:
		line_offset = 0.0
		_lane = home
	var i: int = s.near.segment
	var j := (i + 1) % _limits.size()
	var a := _limits[i]
	var b := _limits[j]
	if speed_bias != 0.0:
		_limits[i] = minf(18.0, a * (1.0 + speed_bias))
		_limits[j] = minf(18.0, b * (1.0 + speed_bias))
	var axes := super.input_for(s, car, dt, traffic, laps)
	_limits[i] = a
	_limits[j] = b
	_home_lane = home
	return axes
