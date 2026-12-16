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
var _missed := 0
var _fast := 0
var _slow := 0
var _handheld := false


func reset(ceiling: float, frame_limit: int, handheld := false) -> void:
	_ceiling = ceiling
	_target = 30 if frame_limit == 30 else 60
	_handheld = handheld
	scale = ceiling
	_elapsed = 0.0
	_frames = 0
	_missed = 0
	_slow = 0
	_fast = 0


func sample(seconds: float) -> bool:
	if seconds <= 0.0 or seconds > 0.25:
		_elapsed = 0.0
		_frames = 0
		_missed = 0
		_slow = 0
		_fast = 0
		return false
	_elapsed += seconds
	_frames += 1
	if seconds * _target > 1.65:
		_missed += 1
	# A phone can heat up mid-race. Check twice as frequently there, but
	# keep the same five-second recovery window to avoid resolution churn.
	var sampling := 2 if _handheld else 1
	if _elapsed < WINDOW / sampling:
		return false
	var fps := float(_frames) / _elapsed
	# 120 Hz and 30 Hz frames can average out to 60 but still stutter.
	# Check sustained missed frames as well as mean throughput on phones.
	var uneven := _handheld and _missed >= 3 and _missed * 5 >= _frames
	_elapsed = 0.0
	_frames = 0
	_missed = 0
	_slow = _slow + 1 if fps < _target * .84 or uneven else 0
	_fast = _fast + 1 if fps >= _target * .96 and not uneven else 0
	var before := scale
	if _slow >= LOWER_WINDOWS:
		var step := .15 if _handheld and fps < _target * .65 else .10
		scale = maxf(FLOOR, scale - step)
		_slow = 0
	elif _fast >= RAISE_WINDOWS * sampling:
		scale = minf(_ceiling, scale + .05)
		_fast = 0
	return not is_equal_approx(scale, before)
