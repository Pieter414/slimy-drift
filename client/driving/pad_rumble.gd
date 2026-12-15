extends RefCounted
## Route short motor pulses to physical seats, never the camera target.
## Finite durations also stop a controller if the OS suspends the game.

const Couch := preload("res://client/driving/couch.gd")
var _devices: Array[int] = []
var _pending: Dictionary[int, Vector3] = {}
var _hold: Dictionary[int, float] = {}
var _phone: Callable = Input.vibrate_handheld
var _phone_cooldown := 0.
var _start: Callable = Input.start_joy_vibration
var _stop: Callable = Input.stop_joy_vibration


func connect_devices(pads: Array) -> void:
	stop()
	_devices.assign(pads)


func stop() -> void:
	for pad in _hold:
		_stop.call(pad)
	_hold.clear()
	_pending.clear()
	_phone_cooldown = 0.


func impact(id: int, power: float, landing := false) -> void:
	if power <= 0.:
		return
	var hit := minf(power, 1.)
	# X is the quick, high-frequency motor. Y is the heavy motor.
	# A hard landing thumps once and collisions get a sharper attack.
	var pulse := Vector3(.83 * hit, hit, .08 + .13 * hit)
	if landing:
		pulse = Vector3(.17 * hit, .83 * hit, .065 + .078 * hit)
	var previous: Vector3 = _pending.get(id, Vector3.ZERO)
	_pending[id] = previous.max(pulse)


func tick(
	delta: float, strength: int, primary: int, driver: Dictionary, couch: Couch, cars: Array,
	phone_strength := 0
) -> void:
	_phone_cooldown = maxf(0., _phone_cooldown - delta)
	if phone_strength > 0 and not couch and driver.get("finish_ms", -1) == 0:
		var pulse: Vector3 = _pending.get(driver.id, Vector3.ZERO)
		# Scale duration too. Some phone motors have a fixed amplitude.
		if pulse.z > 0. and _phone_cooldown <= 0.:
			var level := clampf(phone_strength * .01, .01, 1.)
			var duration := clampi(roundi(pulse.z * 750. * sqrt(level)), 12, 160)
			_phone.call(duration, clampf(pulse.y * level, .01, 1.))
			_phone_cooldown = duration * .001 + .055
	if _devices.is_empty():
		_pending.clear()
		return
	if strength <= 0:
		for pad in _devices:
			_release(pad)
		_pending.clear()
		return
	if primary not in _devices:
		primary = _devices[0]
	for pad in _devices:
		var seat := couch.devices.find(pad) if couch else (0 if pad == primary else -1)
		if seat < 0 or (couch and (couch.blocked & (1 << seat) or (not couch.shared and seat >= cars.size()))):
			_release(pad)
			continue
		var state: Dictionary = cars[seat] if couch and not couch.shared else driver
		if state.get("finish_ms", -1) != 0:
			_release(pad)
			continue
		_drive(pad, state, minf(1., strength * .01), delta)
	_pending.clear()


func _release(pad: int) -> void:
	if _hold.erase(pad):
		_stop.call(pad)


func _drive(pad: int, state: Dictionary, volume: float, dt: float) -> void:
	var pulse: Vector3 = _pending.get(state.id, Vector3.ZERO)
	if pulse.z > 0.:
		_start.call(pad, pulse.x * volume, pulse.y * volume, pulse.z)
		_hold[pad] = pulse.z
		return
	# Never let continuous skidding mask a large impact. Refresh only
	# after a short interval to avoid flooding the device on fast displays.
	if pad in _hold:
		_hold[pad] -= dt
		if _hold[pad] > 0.:
			return
	var slip := smoothstep(.11, .93, float(state.drifting))
	# A low, irregular hum distinguishes running wide from tire slip.
	if state.get("offroad", false) and state.air == 0. and state.fall == 0.:
		var pace := smoothstep(1.5, 20., Vector2(state.get("vx", 0.), state.get("vz", 0.)).length())
		if pace > 0.:
			_start.call(pad, volume * (.09 + .22 * slip), volume * .24 * pace, .067)
			_hold[pad] = .082
			return
	if slip > 0. and state.air == 0. and state.fall == 0.:
		_start.call(pad, .32 * volume * slip, .09 * volume * slip, .092)
		_hold[pad] = .065
	else:
		_release(pad)
