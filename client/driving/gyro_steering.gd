extends RefCounted
## Roll is positive when the right edge drops. Godot and the web bridge
## both supply gravity and angular velocity in landscape screen axes.
signal state_changed
const DEAD_ZONE := 2.0
const CAPTIONS := {
	"idle": "Gyro off", "waiting": "Hold level", "permission": "Enable gyro",
	"denied": "Retry gyro", "unsupported": "Slide to steer", "active": "Center gyro",
}
var state := "idle":
	set(value):
		if state != value:
			state = value
			state_changed.emit()
var angle := 0.0
var _web: JavaScriptObject
var _native := false
var _android := false
var _flipped := false
var _bad_time := 0.0


func start() -> void:
	if state != "idle":
		return
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		_web = JavaScriptBridge.get_interface("SlimmyMotion")
	if _web != null:
		_web.start()
		state = "waiting" if _web.state == "active" else _web.state
	elif OS.get_name() in ["Android", "iOS"]:
		_native = true
		_android = OS.get_name() == "Android"
		state = "waiting"
	else:
		state = "unsupported"


func stop() -> void:
	if _web != null:
		_web.stop()
		_web = null
	_native = false
	state = "idle"
	angle = 0.0
	_bad_time = 0.0


func request() -> void:
	if _web != null and state in ["permission", "denied"]:
		_web.request()


func sample(dt: float) -> void:
	if _web != null:
		var status: String = _web.state
		if status != "active":
			state = status
			angle = 0.0
			return
		_measure(Vector3(_web.x, _web.y, _web.z), Vector3(0, _web.pitch_rate, _web.roll_rate), dt)
	elif _native:
		# Some Android devices synthesize gravity with a long delay. Filter
		# the accelerometer ourselves and use gravity during sudden motion.
		var g := Input.get_accelerometer()
		if not g.is_finite() or absf(g.length() - 9.81) > 1.3:
			var gravity := Input.get_gravity()
			if not gravity.is_zero_approx():
				g = gravity
		_measure(g, Input.get_gyroscope(), dt)


func _measure(g: Vector3, rate: Vector3, dt: float) -> void:
	# A sharp shake or invalid sensor sample should not yank the wheel.
	var magnitude := g.length()
	if not g.is_finite() or magnitude < 5.0 or magnitude > 15.0:
		_bad_time += dt
		if _bad_time > 0.18:
			state = "unsupported" if _bad_time > 1.5 else "waiting"
			angle = 0.0
		return
	_bad_time = 0.0
	# A 180° landscape flip can leave Android's sensor axes cached until
	# the next configuration change. Detect it when the top edge points
	# clearly down and keep that decision stable near a face-up hold.
	if _android:
		if absf(g.y) > magnitude * 0.52:
			_flipped = g.y > 0
		if _flipped:
			g.x = -g.x
			g.y = -g.y
			rate.y = -rate.y
	var projection := Vector2(g.y, g.z).length()
	var tilt := atan2(g.x, projection)
	if state != "active":
		angle = tilt
		state = "active"
		return
	# Project the gyro onto the steering axis for both upright and flatter
	# holds. Gravity provides the long-term reference even without a gyro.
	var speed := (g.y * rate.z - g.z * rate.y) / maxf(projection, 0.1)
	if is_finite(speed):
		angle += clampf(speed, -6.0, 6.0) * dt
	angle = lerpf(angle, tilt, 1.0 - exp(-15.0 * dt))


func steering(center: float, lock_degrees: int) -> float:
	if state != "active":
		return 0.0
	var turn := rad_to_deg(angle - center)
	return signf(turn) * clampf(inverse_lerp(DEAD_ZONE, lock_degrees, absf(turn)), 0.0, 1.0)
