extends RefCounted
## Poll each physical device independently. Keyboard halves are explicit,
## non-overlapping layouts, so the global action map cannot steal a seat.
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Pad := preload("res://client/driving/pad_input.gd")
const PAIRS := [Crew.GAS | Crew.BRAKE | Crew.DRIFT, Crew.LEFT | Crew.RIGHT | Crew.RECOVER]
const TRIOS := [Crew.GAS | Crew.RECOVER, Crew.LEFT | Crew.RIGHT, Crew.BRAKE | Crew.DRIFT]
const WASD := -1
const ARROWS := -2
const NONE := -3
const KEYS := {
	WASD: [KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE, KEY_R, KEY_C, KEY_Q, KEY_H, KEY_E, KEY_Z],
	ARROWS: [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PERIOD, KEY_SLASH, KEY_M, KEY_N, KEY_COMMA, KEY_L, KEY_K],
}

var shared := false
var twin := false
var devices: Array[int] = []
var masks: Array[int] = []
var samples: Array[Dictionary] = []
var rear: Array[bool] = []
var _previous: Array[int] = []
var _gears: Array[int] = []
var blocked := 0
var _stock := Pad.new()


static func available() -> Array[int]:
	var values: Array[int] = []
	values.assign(Input.get_connected_joypads())
	values.append_array([WASD, ARROWS])
	return values


static func label(device: int) -> String:
	match device:
		NONE: return "Connect a pad"
		WASD: return "WASD"
		ARROWS: return "Arrows"
	return "Pad %d" % (device + 1)


func _init(assignments: Array, share_car: bool) -> void:
	shared = share_car
	devices.assign(assignments)
	for i in devices.size():
		masks.append((PAIRS if devices.size() == 2 else TRIOS)[i] if shared else Crew.ALL)
		_previous.append(31)
		if not shared or i == 0:
			_gears.append(1)
			rear.append(false)
			samples.append({})


func reconnect() -> int:
	# When a pad comes back with a new OS slot, never take another seat's pad.
	var pads := Input.get_connected_joypads()
	for i in devices.size():
		if devices[i] < 0 or devices[i] in pads:
			continue
		for pad in pads:
			if pad not in devices:
				devices[i] = pad
				_previous[i] = 31
				break
		if devices[i] not in pads:
			return i + 1
	return 0


func labels(next := false) -> Array:
	if twin:
		return ["P1 front · recover", "P2 rear · drift", "Both pedals"]
	var output := []
	for i in masks.size():
		var slot := (i + int(next)) % masks.size()
		output.append("P%d  %s" % [i + 1, Crew.label(masks[slot])])
	return output


func rotate() -> void:
	masks.push_back(masks.pop_front())


func poll(deadzone: float, sensitivity: float, transmission := 0, countersteer := 0, suspension := 0,
		disabled := 0, mapping: Pad = null) -> void:
	var pad := mapping if mapping else _stock
	blocked = disabled
	for i in samples.size():
		samples[i] = {"axes": Vector2.ZERO, "drift": false, "recover": false, "horn": false, "camera": false, "tune": 0}
		rear[i] = false
	for i in devices.size():
		if blocked & (1 << i):
			# Discard presses made in the pause menu or while a guest seat
			# is offline. A held button must be released before it can fire.
			_previous[i] = 31
			continue
		var device := devices[i]
		var mask := masks[i]
		var index := 0 if shared else i
		var result := samples[index]
		var keys: Array = KEYS.get(device, [])
		var axes := Vector2.ZERO
		var handbrake := false
		var buttons := 0
		if device >= 0:
			axes.x = pad.steering(device, deadzone, mask)
			var brake := pad.value(device, "brake") if mask & Crew.BRAKE else 0.0
			axes.y = -brake if brake > 0.01 else pad.value(device, "gas")
			handbrake = pad.pressed(device, "drift")
			rear[index] = rear[index] or pad.pressed(device, "rear")
			var last := _previous[i]
			buttons = int(pad.pressed(device, "reset", bool(last & 1)))
			buttons |= int(pad.pressed(device, "horn", bool(last & 2))) << 1
			buttons |= int(pad.pressed(device, "camera", bool(last & 4))) << 2
			buttons |= int(pad.pressed(device, "shift_up", bool(last & 8))) << 3
			buttons |= int(pad.pressed(device, "shift_down", bool(last & 16))) << 4
		elif not keys.is_empty():
			axes.x = float(Input.is_physical_key_pressed(keys[3])) - float(Input.is_physical_key_pressed(keys[2]))
			var braking := bool(mask & Crew.BRAKE) and Input.is_physical_key_pressed(keys[1])
			axes.y = -1.0 if braking else float(Input.is_physical_key_pressed(keys[0]))
			handbrake = Input.is_physical_key_pressed(keys[4])
			rear[index] = rear[index] or Input.is_physical_key_pressed(keys[7])
			buttons = int(Input.is_physical_key_pressed(keys[5]))
			buttons |= int(Input.is_physical_key_pressed(keys[8])) << 1
			buttons |= int(Input.is_physical_key_pressed(keys[6])) << 2
			buttons |= int(Input.is_physical_key_pressed(keys[9])) << 3
			buttons |= int(Input.is_physical_key_pressed(keys[10])) << 4
		var pressed := buttons & ~_previous[i]
		_previous[i] = buttons
		if mask & Crew.GAS and (not twin or i == 0):
			var diff := int(bool(pressed & 8)) - int(bool(pressed & 16))
			_gears[index] = clampi(_gears[index] + diff, 1, 5) if transmission else 1
			result.tune = Rules.tune(_gears[index] if transmission else 0, countersteer, suspension)
		axes.x *= sensitivity
		var filtered := Crew.masked(axes, mask)
		if twin and i == 1:
			result.back = filtered.x
			filtered.x = 0.
		result.axes = Crew.merge(result.axes, filtered)
		result.drift = result.drift or (bool(mask & Crew.DRIFT) and handbrake)
		result.recover = result.recover or (bool(mask & Crew.RECOVER) and bool(pressed & 1))
		result.horn = result.horn or bool(pressed & 2)
		result.camera = result.camera or bool(pressed & 4)
