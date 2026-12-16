extends RefCounted
## Calibrate one controller model at a time. The center and two sides of
## the stick use separate spans. Both triggers have independent travel.
const REST_SECONDS := 1.3
const SWEEP_SECONDS := 6.
const STOCK := [0., -1., 1., 0., 1., 0., 1.]
const BOUNDS := [[-.25, .25], [-1., -.56], [.56, 1.], [0., .3], [.55, 1.], [0., .3], [.55, 1.]]
enum { CENTER, LEFT, RIGHT, L_IDLE, L_MAX, R_IDLE, R_MAX }
var elapsed := 0.
var _low := Vector3.ONE
var _high := -Vector3.ONE
var _min_x := 0.
var _max := Vector3.ZERO
var _noise := Vector3.ZERO
var failure := ""
var curve := []
var stick_zone := 0
var trigger_zone := 0


static func valid(input: Variant) -> bool:
	if input is not Array or input.size() != STOCK.size():
		return false
	for i in BOUNDS.size():
		var n: Variant = input[i]
		if (n is not int and n is not float) or not is_finite(n) or n < BOUNDS[i][0] or n > BOUNDS[i][1]:
			return false
	return true


static func stick(raw: float, zone: float, data: Array) -> float:
	var at := raw - float(data[CENTER])
	var travel := float(data[RIGHT if at >= 0. else LEFT]) - float(data[CENTER])
	var step := clampf(at / travel, 0., 1.)
	return signf(at) * clampf(inverse_lerp(zone, 1., step), 0., 1.)


static func pedal(raw: float, is_right: bool, zone: float, data: Array) -> float:
	var from := float(data[R_IDLE if is_right else L_IDLE])
	var to := float(data[R_MAX if is_right else L_MAX])
	return clampf(inverse_lerp(lerpf(from, to, zone), to, raw), 0., 1.)


func finished() -> bool:
	return not failure.is_empty() or not curve.is_empty()


func sample(dt: float, raw: Vector3) -> void:
	if finished():
		return
	elapsed += clampf(dt, 0., .1)
	if elapsed <= REST_SECONDS:
		_low = _low.min(raw)
		_high = _high.max(raw)
		_noise = _high - _low
		return
	if maxf(_noise.x, maxf(_noise.y, _noise.z)) > .2:
		failure = "Movement detected at rest. Release the stick and triggers, then try again."
		return
	_min_x = minf(_min_x, raw.x)
	_max = _max.max(raw)
	if elapsed < REST_SECONDS + SWEEP_SECONDS:
		return
	var middle := (_high + _low) * .5
	var next := [middle.x, _min_x, _max.x, middle.y, _max.y, middle.z, _max.z]
	if not valid(next):
		failure = "Move the stick fully left and right and squeeze both triggers fully during the sweep."
		return
	curve = next
	var side := minf(_max.x - middle.x, middle.x - _min_x)
	var noise := maxf(_noise.y / (_max.y - middle.y), _noise.z / (_max.z - middle.z))
	stick_zone = clampi(ceili(3. + 50. * _noise.x / side), 5, 45)
	trigger_zone = clampi(ceili(2. + 50. * noise), 3, 35)
