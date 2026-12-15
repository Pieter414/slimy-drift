extends RefCounted
## Bilinear 3D scaling leaves the HUD, camera cadence and 60 Hz simulation intact.
## Wait for sustained pressure. A long load or app suspension is not a slow GPU.
const FLOOR := 0.50
const WINDOW := 1.0
const RAISE_WINDOWS := 5
const LOWER_WINDOWS := 2

var scale := 1.0
var _ceiling := 1.0
var _target := 60
var _elapsed := 0.0
var _frames := 0
var _fast := 0
var _slow := 0


func reset(ceiling: float, frame_limit: int) -> void:
	_ceiling = ceiling
	_target = 30 if frame_limit == 30 else 60
	scale = ceiling
	_elapsed = 0.0
	_frames = 0
	_slow = 0
	_fast = 0


func sample(seconds: float) -> bool:
	if seconds <= 0.0 or seconds > 0.25:
		_elapsed = 0.0
		_frames = 0
		_slow = 0
		_fast = 0
		return false
	_elapsed += seconds
	_frames += 1
	if _elapsed < WINDOW:
		return false
	var fps := float(_frames) / _elapsed
	_elapsed = 0.0
	_frames = 0
	_slow = _slow + 1 if fps < _target * .84 else 0
	_fast = _fast + 1 if fps >= _target * .96 else 0
	var before := scale
	if _slow >= LOWER_WINDOWS:
		scale = maxf(FLOOR, scale - .10)
		_slow = 0
	elif _fast >= RAISE_WINDOWS:
		scale = minf(_ceiling, scale + .05)
		_fast = 0
	return not is_equal_approx(scale, before)
