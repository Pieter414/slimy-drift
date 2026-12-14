extends SubViewport
## One small view of the race's existing 3D world. The HUD mirrors its UVs
## so a rival about to pass on the driver's left stays on the left.
const SIZES := [Vector2i(288, 80), Vector2i(432, 120), Vector2i(576, 160)]
var _yaw := 0.0
var _grade := 0.0
var _penalty := -1
var _skip := 0


func _ready() -> void:
	set_disable_input(true)
	configure()
	stop()


func configure() -> void:
	size = SIZES[Profile.quality]
	if not Profile.mirror:
		stop()


func stop() -> void:
	render_target_update_mode = UPDATE_DISABLED
	_penalty = -1
	_skip = 0


func follow(driver: Dictionary, car: Vector3, grade: float, dt: float) -> void:
	var snap: bool = _penalty != driver.penalty_ms
	var slope := clampf(grade, -0.46, 0.46)
	_yaw = driver.yaw if snap else lerp_angle(_yaw, driver.yaw, 1.0 - exp(-21.0 * dt))
	_grade = slope if snap else lerpf(_grade, slope, 1.0 - exp(-12.0 * dt))
	_penalty = driver.penalty_ms
	if _skip > 0 and not snap:
		_skip -= 1
		return
	# Render at 20 Hz on Low, 30 Hz otherwise, independent of display FPS.
	_skip = 2 if Profile.quality == 0 else 1
	var lens: Camera3D = $Lens
	var rear := Vector3(sin(_yaw), 0.0, cos(_yaw))
	lens.global_position = car + Vector3.UP * 1.95 + rear * 0.32
	lens.look_at(lens.global_position + rear * 9.0 - Vector3.UP * (1.02 + 9.0 * _grade))
	if snap:
		lens.cull_mask = ((1 << 20) - 1) & ~(1 << int(driver.id))
		lens.reset_physics_interpolation()
	render_target_update_mode = UPDATE_ONCE
