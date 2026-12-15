extends RefCounted
## Route short motor pulses to physical seats, never the camera target.
## Finite durations also stop a controller if the OS suspends the game.

const Couch := preload("res://client/driving/couch.gd")
var _devices: Array[int] = []
var _pending: Dictionary[int, Vector3] = {}
var _hold: Dictionary[int, float] = {}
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


func impact(id: int, power: float, landing := false) -> void:
	if _devices.is_empty() or power <= 0.:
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
	delta: float, strength: int, primary: int, driver: Dictionary, couch: Couch, cars: Array
) -> void:
	if _devices.is_empty():
		return
	if strength <= 0:
		stop()
		return
	if primary not in _devices:
		primary = _devices[0]
	for pad in _devices:
		var seat := couch.devices.find(pad) if couch else (0 if pad == primary else -1)
		if seat < 0:
			_release(pad)
			continue
		var state: Dictionary = cars[seat] if couch and not couch.shared else driver
		if state.finish_ms != 0:
			_release(pad)
			continue
		_drive(pad, state, strength * .01, delta)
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
	if slip > 0. and state.air == 0. and state.fall == 0.:
		_start.call(pad, .32 * volume * slip, .09 * volume * slip, .092)
		_hold[pad] = .065
	else:
		_release(pad)
