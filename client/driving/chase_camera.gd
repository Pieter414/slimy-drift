extends Camera3D
## The camera follows the direction of travel partway into a slide.
const RoadSurface := preload("res://client/driving/road_surface.gd")
const Instruments := preload("res://client/driving/cockpit.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const COCKPIT := 3
const VEHICLE_BITS := ((1 << 10) - 1) << 1
## A split-screen driver can cycle their own lens without changing anyone
## else's view or writing the shared single-player preference.
var mode_override := -1
var _surface: RoadSurface
var remote_angle := 0.0
var remote_enabled := false
var _yaw := 0.0
var _shake := 0.0
var _impulse := Vector3.UP
var _elapsed := 0.
var _started := false
var _target_id := -1
var _rear := false
var _falling := false
var _focus := Vector3.ZERO
var _ledge_view := Vector3.ZERO
var _recoveries := 0
var _grade := 0.0
var _traffic := 0.0
var _rng := RandomNumberGenerator.new()
var _inside := false
var _instruments: Instruments


func _ready() -> void:
	near = 0.12
	far = 800
	_rng.seed = 924


func hit(power: float, direction := Vector3.UP) -> void:
	if Profile.reduced_motion or not Profile.shake or power < _shake:
		return
	_shake = clampf(power, 0., 1.)
	_impulse = direction.normalized()
	_elapsed = 0.
	if _inside and _instruments and _instruments.visible:
		_instruments.hit(_shake, _impulse.x)


func _jolt(yaw: float, dt: float) -> Vector3:
	if Profile.reduced_motion or not Profile.shake or _shake <= 0.:
		_shake = 0.
		return Vector3.ZERO
	# Recoil against the local impulse first, then rebound along that same
	# line. The car can be sideways relative to the road or chase camera.
	_elapsed += dt
	_shake = move_toward(_shake, 0., dt * 2.8)
	var pulse := -.28 * cos(39. * _elapsed)
	var buzz := Vector3(_rng.randf_range(-.043, .043), _rng.randf_range(-.053, .053), 0.)
	return (_impulse * pulse + buzz).rotated(Vector3.UP, yaw) * _shake


func reset_follow() -> void:
	_leave_cockpit()
	cull_mask |= VEHICLE_BITS
	_target_id = -1
	_started = false
	_falling = false
	_shake = 0.0


func follow(
	s: Dictionary, car: Vector3, grade: float, delta: float, rear: bool, cars: Array, fleet: Node = null
) -> void:
	var mode: int = mode_override if mode_override >= 0 else Profile.camera
	var cockpit: bool = not remote_enabled and mode == COCKPIT and s.fall <= 0. and fleet != null
	if fleet:
		cull_mask = fleet.camera_mask(cull_mask, s.id, cockpit)
	if cockpit:
		_dashboard(s, fleet.vehicles[s.id], grade, delta, rear)
		return
	if _inside:
		_leave_cockpit()
		_started = false
	# Switch to a chase shot for a tumble, including a first frame
	# received partway through a fall after a replay cut or reconnect.
	if mode == COCKPIT:
		mode = 0
	if _target_id != s.id:
		_target_id = s.id
		_started = false
		_shake = 0.0
	if s.fall > 0.0 and _started:
		_shake = 0.
		# Glide to the spot where the wheels left the ground. A stationary
		# chase camera can lose the entire tumble behind the verge.
		if not _falling:
			_falling = true
			var lip := Vector3(_focus.x, global_position.y, _focus.z)
			_ledge_view = global_position.lerp(lip, 0.93) + Vector3.UP * 1.8
		global_position = global_position.lerp(_ledge_view, 1.0 - exp(-3.8 * delta))
		_focus = _focus.lerp(car + Vector3.UP * 0.62, 1.0 - exp(-14.0 * delta))
		var line := _focus - global_position
		if line.x * line.x + line.z * line.z > 0.01:
			look_at(_focus)
		return
	var velocity := Vector2(s.vx, s.vz)
	var speed := velocity.length()
	var angle: float = s.yaw
	if speed > 5.0:
		var motion_angle := atan2(-velocity.x, -velocity.y)
		# Stay with the slide past broadside. Blend back behind the hood
		# gradually if a spin turns into reversing.
		var slip := absf(angle_difference(angle, motion_angle))
		var follow_motion := 0.76 * (1.0 - smoothstep(1.9, 3.1, slip))
		angle = lerp_angle(angle, motion_angle, follow_motion * smoothstep(5.0, 10.0, speed))
	var snap: bool = not _started or rear != _rear or _falling or _recoveries != s.recoveries
	_falling = false
	_recoveries = s.recoveries
	if remote_enabled:
		angle += remote_angle
	_yaw = angle if snap else lerp_angle(_yaw, angle, 1.0 - exp(-8.8 * delta))
	_rear = rear
	_started = true
	var direction := Vector3(-sin(_yaw), 0, -cos(_yaw)) * (-1.0 if rear else 1.0)
	var distance: float = [6.6, 4.95, 8.3][mode]
	var height: float = [3.35, 2.55, 4.6][mode]
	# Give a closing rival room to enter the shot before the bump. Pull up
	# smoothly and recover more slowly to avoid bobbing through a tight pack.
	var clearance := _approach(s, direction, cars)
	var rate := 9.0 if clearance.x > _traffic else 2.8
	_traffic = clearance.x if snap else lerpf(_traffic, clearance.x, 1.0 - exp(-rate * delta))
	distance = lerpf(distance, 9.4, _traffic)
	height = lerpf(height, 5.8, _traffic) + clearance.y
	# Keep the viewing angle and normal follow distance steady in reduced
	# motion. The rear traffic check must still make room for overtakes.
	var pace := 0.0 if Profile.reduced_motion else clampf(speed / 31.7, 0.0, 1.0)
	var goal := clampf(grade, -0.4, 0.4) * (-1.0 if rear else 1.0)
	_grade = goal if snap else lerpf(_grade, goal, 1.0 - exp(-8.0 * delta))
	var position_goal := car - direction * (distance + pace * 0.62)
	position_goal.y += height - clampf(_grade * distance * 0.63, -1.4, 1.4)
	var aim := car + direction * lerpf(5.3, 2.9, _traffic) + Vector3.UP * (0.84 + _grade * 3.5)
	if not Profile.reduced_motion and s.has("_finish_angle"):
		# Ease into a rear three-quarter shot from the open side of the
		# road. Keep the driver's current camera distance and lens.
		var angle_offset := float(s._finish_angle)
		position_goal += direction.cross(Vector3.UP) * (angle_offset * 3.8)
		aim = aim.lerp(car + Vector3.UP * 1.05, absf(angle_offset))
	if s.air > 0.0:
		aim.y -= minf(1.4, s.air * 2.0)
	if not snap:
		position_goal.y = lerpf(global_position.y, position_goal.y, 1 - exp(-14 * delta))
	if snap:
		_shake = 0.
	position_goal += _jolt(s.yaw, delta)
	global_position = position_goal
	look_at(aim)
	_focus = car + Vector3.UP
	if snap:
		reset_physics_interpolation()
	fov = lerpf(fov, 62 + pace * 10, 1.0 - exp(-4 * delta)) if not snap else 62.0


func _leave_cockpit() -> void:
	_inside = false
	if _instruments:
		_instruments.hide()


func _dashboard(s: Dictionary, vehicle: Vehicle, grade: float, dt: float, rear: bool) -> void:
	vehicle.driver_view.light_road()
	if not _instruments:
		var panel := CanvasLayer.new()
		panel.layer = 1
		add_child(panel)
		_instruments = Instruments.new()
		panel.add_child(_instruments)
	var snap: bool = not _inside or _target_id != s.id or rear != _rear or _recoveries != s.recoveries
	_inside = true
	_target_id = s.id
	_recoveries = s.recoveries
	_rear = rear
	_started = true
	_falling = false
	if snap:
		_shake = 0.
	var speed := Vector2(s.vx, s.vz).length()
	var eye := vehicle.to_global(vehicle.eye())
	eye.y = maxf(eye.y, vehicle.global_position.y + .35)
	eye += _jolt(s.yaw, dt) * .238
	# Body heading is essential here. Following velocity hides the slip
	# angle and causes a second camera swing as the tyres regain grip.
	_yaw = float(s.yaw) + (PI if rear else 0.)
	var pitch := atan(grade)
	if s.air > 0.:
		pitch = clampf(atan2(s.vy, maxf(speed, 4.)), -.41, .31)
	_grade = pitch if snap else lerpf(_grade, pitch, 1. - exp(-11. * dt))
	var roll := 0.0 if Profile.reduced_motion else float(s.get("roll", 0.))
	var orientation := Basis.from_euler(Vector3(_grade * (-1. if rear else 1.) - .048,
		_yaw, roll * (-1. if rear else 1.)))
	global_transform = Transform3D(orientation, eye)
	fov = 74. if Profile.reduced_motion else 74. + 6. * clampf(speed / 33., 0., 1.)
	_instruments.visible = not rear
	if not rear:
		_instruments.update(s.steer, speed, s.get("heat", 0.), vehicle.color)
		_instruments.feedback(s, vehicle, speed, dt, snap)
	if snap:
		reset_physics_interpolation()


## X is the pullback factor for traffic. Y keeps the camera high until a
## following car lands, using the same vertical smoothing as the driver.
static func _approach(s: Dictionary, direction: Vector3, cars: Array) -> Vector2:
	var closest := 0.0
	var lift := 0.0
	var facing := Vector2(direction.x, direction.z)
	for other in cars:
		if other.id == s.id or other.finish_ms != 0 or other.fall > 0.0:
			continue
		var offset := Vector2(other.x - s.x, other.z - s.z)
		var depth := -facing.dot(offset)
		if depth <= 0.0 or depth >= 18.0:
			continue
		var lane := 1.0 - smoothstep(1.5, 4.2, absf(facing.cross(offset)))
		var rear := smoothstep(0.0, 2.6, depth) * (1.0 - smoothstep(6.0, 18.0, depth))
		closest = maxf(closest, lane * rear)
		if other.air > 0.0:
			var behind := smoothstep(1.5, 4.0, depth) * (1.0 - smoothstep(9.5, 13.0, depth))
			lift = maxf(lift, lane * behind * clampf(other.y - s.y, 0.0, 4.0))
	return Vector2(closest, lift)


func limit_to_road(track: Dictionary, hint: int) -> void:
	if _falling or _inside:
		return
	# Keep the lens clear of roadside scenery and the back of steep crests.
	var p := global_position
	if not _surface:
		_surface = RoadSurface.new(track)
	var surface := _surface.sample(Vector2(p.x, p.z), hint, p.y, true)
	var overlap: float = absf(surface.offset) - track.half_width - 1.6
	var aim := p - global_basis.z * 10.0
	if overlap > 0:
		var side := Vector3(-surface.tangent.y, 0.0, surface.tangent.x)
		global_position -= side * signf(surface.offset) * overlap
	global_position.y = maxf(global_position.y, surface.height + 1.3)
	if global_position != p:
		look_at(aim)
