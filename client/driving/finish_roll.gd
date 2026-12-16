extends RefCounted
## A visual lap extension. The real car stays at the line, out of contact
## and with its exact position, place and finish time intact.
const HOLD := 1.6
const END := 2.5

var pose: Dictionary
var age := 0.0
var _side := 1.0
var _path: PackedVector2Array
var _heights: PackedFloat32Array
var _direction: int
var _speed: float
var _stop := END
var _yaw: float
var _lead: float
var _lane: float
var _slide: float
var _width: float


func _init(track: Dictionary, state: Dictionary, velocity: Vector3, last: Vector3) -> void:
	pose = state.duplicate()
	_path = track.path
	_heights = track.heights
	_direction = -1 if state.get("opposite", false) else 1
	_width = maxf(.5, track.half_width - 1.0)
	var forward := _tangent(0)
	var travel := Vector2(velocity.x, velocity.z)
	_speed = clampf(travel.dot(forward), 1.8, 40.)
	_yaw = state.yaw
	# Online, the last rendered pose can be ahead of the line (prediction)
	# or just behind it (delayed rivals). Avoid a snap back to the packet.
	var point := Vector2(last.x, last.z) - _path[0]
	_lead = clampf(point.dot(forward), -_speed * .18, 5.)
	_lane = clampf(forward.cross(point), -_width - 1., _width + 1.)
	_slide = clampf(forward.cross(travel), -6., 6.)
	_side = -1. if _lane > 0. else 1.
	pose.air = 0.
	pose.vy = 0.
	if not track.ramps.is_empty():
		# A boosted finish can otherwise put the car over the first gap.
		# Keep enough asphalt under the nose, even in a Workshop race.
		var lip := int(track.ramps[0] if _direction > 0 else track.landings[-1])
		var clearance := -_lead - 4.
		var i := 0
		while i != lip and clearance < .5 * END * _speed:
			var j := posmod(i + _direction, _path.size())
			clearance += _path[i].distance_to(_path[j])
			i = j
		_stop = clampf(2. * clearance / _speed, .1, END)


func _tangent(index: int) -> Vector2:
	return (_path[(index + 1) % _path.size()] - _path[index - 1]).normalized() * _direction


## Sample from the line at absolute time. Scrubbing a replay reaches the
## same point as playing it, including in reverse and on two-way routes.
func sample(seconds: float) -> void:
	age = clampf(seconds, 0., END)
	var moving := minf(age, _stop)
	var distance := _lead + _speed * moving * (1. - .5 * moving / _stop)
	var step := -_direction if distance < 0. else _direction
	distance = absf(distance)
	var i := 0
	var j := posmod(step, _path.size())
	var length := _path[i].distance_to(_path[j])
	while distance > length and length > 0.:
		distance -= length
		i = j
		j = posmod(j + step, _path.size())
		length = _path[i].distance_to(_path[j])
	var t := distance / maxf(length, .001)
	var forward := _tangent(i).lerp(_tangent(j), t).normalized()
	var lane := lerpf(_lane, clampf(_lane, -_width, _width), smoothstep(0., .65, age))
	var drift := clampf(_slide * .2, -_width - lane, _width - lane)
	var point := _path[i].lerp(_path[j], t) + Vector2(-forward.y, forward.x) * (lane + drift * (1. - exp(-5. * age)))
	var speed := _speed * (1. - moving / _stop)
	pose.x = point.x
	pose.y = lerpf(_heights[i], _heights[j], t)
	pose.z = point.y
	pose.vx = forward.x * speed
	pose.vz = forward.y * speed
	pose.yaw = lerp_angle(_yaw, atan2(-forward.x, -forward.y), smoothstep(0., .82, age))
	pose.braking = age > .2
	pose._finish_angle = _side * smoothstep(.1, HOLD, age)
