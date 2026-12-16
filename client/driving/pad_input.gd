extends RefCounted
## Race bindings only. Navigation, push to talk, radio and menu shortcuts
## keep their fixed controls, so remapping cannot switch on a microphone.
const Crew := preload("res://client/game/crew.gd")
const Calibration := preload("res://client/driving/pad_calibration.gd")
const LT := 100
const RT := 101
const LABELS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_LEFT: "D-pad ←", JOY_BUTTON_DPAD_RIGHT: "D-pad →", JOY_BUTTON_DPAD_DOWN: "D-pad ↓",
	LT: "LT", RT: "RT", JOY_BUTTON_PADDLE1: "P1", JOY_BUTTON_PADDLE2: "P2",
	JOY_BUTTON_PADDLE3: "P3", JOY_BUTTON_PADDLE4: "P4",
}
const STOCK := {
	"gas": RT, "brake": LT, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
	"drift": JOY_BUTTON_A, "reset": JOY_BUTTON_Y, "rear": JOY_BUTTON_RIGHT_SHOULDER,
	"horn": JOY_BUTTON_LEFT_SHOULDER, "camera": JOY_BUTTON_X,
	"shift_up": JOY_BUTTON_RIGHT_STICK, "shift_down": JOY_BUTTON_LEFT_STICK,
}
const BUTTON_PEDALS := {
	"gas": JOY_BUTTON_A, "brake": JOY_BUTTON_X, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
	"drift": JOY_BUTTON_RIGHT_SHOULDER, "reset": JOY_BUTTON_Y, "rear": LT,
	"horn": JOY_BUTTON_LEFT_SHOULDER, "camera": JOY_BUTTON_DPAD_DOWN,
	"shift_up": JOY_BUTTON_RIGHT_STICK, "shift_down": JOY_BUTTON_LEFT_STICK,
}
const MAX_MODELS := 8
const DEFAULT_TRIGGER := 4
const DEFAULT_STICK := 13
var buttons := STOCK.duplicate()
var trigger_zone := DEFAULT_TRIGGER
var calibration := {}
var _models := {}


static func clean_buttons(data: Variant) -> Dictionary:
	if data is not Dictionary or data.size() != STOCK.size():
		return {}
	var clean := {}
	for action in STOCK:
		var code: Variant = data.get(action)
		if (code is not int and code is not float) or not is_finite(code) or code < 0 or code > RT or code != int(code):
			return {}
		if not LABELS.has(int(code)) or clean.find_key(int(code)) != null:
			return {}
		clean[action] = int(code)
	return clean


func load_settings(mapping: Variant, curves: Variant, trigger: Variant) -> void:
	buttons = clean_buttons(mapping)
	if buttons.is_empty():
		buttons = STOCK.duplicate()
	trigger_zone = clampi(trigger, 0, 35) if trigger is int else DEFAULT_TRIGGER
	calibration = {}
	if curves is Dictionary and curves.size() <= MAX_MODELS:
		for key in curves:
			if key is String and key.length() == 16 and key.is_valid_hex_number() and Calibration.valid(curves[key]):
				calibration[key] = curves[key].duplicate()


func assign(action: String, code: int) -> String:
	if action not in buttons or code not in LABELS or buttons[action] == code:
		return ""
	var other: Variant = buttons.find_key(code)
	if other != null:
		buttons[other] = buttons[action]
	buttons[action] = code
	return str(other) if other != null else ""


func label(action: String) -> String:
	return LABELS[buttons[action]]


func forget(device: int, _connected: bool) -> void:
	_models.erase(device)


func model(device: int) -> String:
	if device not in _models:
		if device not in Input.get_connected_joypads():
			return ""
		# The engine identifies a controller model, not a unique physical
		# pad. Keep only a local, bounded lookup key. No hardware in saves.
		var key := Input.get_joy_guid(device) + "/" + Input.get_joy_name(device)
		_models[device] = key.sha256_text().left(16)
	return _models[device]


func curve(device: int) -> Array:
	return calibration.get(model(device), Calibration.STOCK) if calibration else Calibration.STOCK


func set_curve(key: String, data: Array) -> void:
	if not key or not Calibration.valid(data):
		return
	if calibration.size() >= MAX_MODELS and not calibration.has(key):
		calibration.erase(calibration.keys().front())
	calibration[key] = data.duplicate()


static func read_axes(device: int) -> Vector3:
	return Vector3(Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT), Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT))


func pedal(device: int, code: int, value: float) -> float:
	return Calibration.pedal(value, code == RT, trigger_zone * .01, curve(device))


func value(device: int, action: String) -> float:
	var code: int = buttons[action]
	if code in [LT, RT]:
		return pedal(device, code, Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT if code == RT else JOY_AXIS_TRIGGER_LEFT))
	return float(Input.is_joy_button_pressed(device, code as JoyButton))


func pressed(device: int, action: String, held := false) -> bool:
	return value(device, action) >= (.36 if held else .56)


func steering(device: int, zone: float, mask: int, fallback := 0.0) -> float:
	var left := value(device, "left") if mask & Crew.LEFT else 0.
	var right := value(device, "right") if mask & Crew.RIGHT else 0.
	if left > 0. or right > 0.:
		return right - left
	var stick := Calibration.stick(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), zone, curve(device))
	if stick != 0. and mask & (Crew.LEFT if stick < 0 else Crew.RIGHT):
		return stick
	return fallback


static func event_code(event: InputEvent) -> int:
	if event is InputEventJoypadButton:
		return event.button_index
	if event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_TRIGGER_RIGHT:
			return RT
		if event.axis == JOY_AXIS_TRIGGER_LEFT:
			return LT
	return -1


func edge(event: InputEvent, held: Dictionary) -> String:
	var code := event_code(event)
	if code not in LABELS:
		return ""
	if code in [LT, RT]:
		var depth := pedal(event.device, code, event.axis_value)
		if depth <= .36:
			held.erase(code)
		if depth < .56 or held.has(code):
			return ""
		held[code] = true
	elif not event.pressed:
		return ""
	var action: Variant = buttons.find_key(code)
	return str(action) if action != null else ""
