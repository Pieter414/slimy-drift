extends SubViewport
## One small view of the race's existing 3D world. The HUD mirrors its UVs
## so a rival about to pass on the driver's left stays on the left.
const SIZES := [Vector2i(288, 80), Vector2i(432, 120), Vector2i(576, 160)]
var _yaw := 0.0
var _grade := 0.0
var _recoveries := -1
var _car_layer := 0


func _ready() -> void:
	set_disable_input(true)
	add_to_group(&"adaptive_mirror")
	configure()
	stop()


func configure() -> void:
	resize_mirror()
	if not Profile.mirror:
		stop()


func resize_mirror() -> void:
	# Keep the same aspect ratio and draw on *every* frame even if a phone
	# needs fewer mirror pixels. A manually selected detail tier stays fixed.
	var target: Vector2i = SIZES[Profile.render_level(Profile.mirror_quality)]
	if Profile.mirror_quality == 0:
		var units := maxi(11, roundi(target.x / 18. * Profile.mobile_scale()))
		target = Vector2i(18, 5) * units
	if size != target:
		size = target


func stop() -> void:
	render_target_update_mode = UPDATE_DISABLED
	_recoveries = -1


func follow(driver: Dictionary, car: Vector3, grade: float, dt: float, layer: int, invisible := false) -> void:
	var snap: bool = _recoveries != driver.recoveries or _car_layer != layer
	var slope := clampf(grade, -0.46, 0.46)
	_yaw = driver.yaw if snap else lerp_angle(_yaw, driver.yaw, 1.0 - exp(-21.0 * dt))
	_grade = slope if snap else lerpf(_grade, slope, 1.0 - exp(-12.0 * dt))
	_recoveries = driver.recoveries
	_car_layer = layer
	var lens: Camera3D = $Lens
	lens.cull_mask = ((1 << 20) - 1) & ~(((1 << 11) - 2) if invisible else layer)
	var rear := Vector3(sin(_yaw), 0.0, cos(_yaw))
	lens.global_position = car + Vector3.UP * 1.95 + rear * 0.32
	lens.look_at(lens.global_position + rear * 9.0 - Vector3.UP * (1.02 + 9.0 * _grade))
	if snap:
		lens.reset_physics_interpolation()
		# The viewport redraws on every rendered frame. The lens and chase
		# camera both interpolate between the same 60 Hz physics poses.
		render_target_update_mode = UPDATE_ALWAYS
