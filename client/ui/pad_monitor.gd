extends Control
## Live controller diagram and calibrated axis meters. The handedness here
## follows Godot's standard layout, independent of each vendor's legends.
const Pad := preload("res://client/driving/pad_input.gd")
const UI := preload("res://client/ui/widgets.gd")
const VIOLET := Color("493a78")
const LINE := Color("8d7db2")
const FACE := Color("35285d")
const RED := Color("ff93a5")
const FORM := [
	Vector2(42, 59), Vector2(75, 46), Vector2(245, 46), Vector2(278, 59),
	Vector2(298, 110), Vector2(308, 164), Vector2(296, 184), Vector2(272, 181),
	Vector2(232, 146), Vector2(88, 146), Vector2(48, 181), Vector2(24, 184),
	Vector2(12, 164), Vector2(22, 110),
]
var device := -1
var raw := Vector3.ZERO
var levels := Vector3.ZERO
var stick := Vector2.ZERO
var camera := Vector2.ZERO
var pressed := []
var focus_code := -1
var _font := UI.STYLE.get_font("font", "Heading")
var _meter := UI.shape(VIOLET, 8)
var _case := UI.shape(UI.INK, 18)


func _ready() -> void:
	custom_minimum_size = Vector2(320., 318.)
	mouse_filter = MOUSE_FILTER_IGNORE


func sample(id: int, pad: Pad, zone: int, focus: int) -> void:
	var down := []
	var reading := Vector3.ZERO
	var values := Vector3.ZERO
	var right := Vector2.ZERO
	var left_y := 0.
	if id >= 0:
		reading = Pad.read_axes(id)
		values = Vector3(Pad.Calibration.stick(reading.x, zone * .01, pad.curve(id)),
			pad.pedal(id, Pad.LT, reading.y), pad.pedal(id, Pad.RT, reading.z))
		left_y = Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)
		right = Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		for button in range(JOY_BUTTON_A, JOY_BUTTON_PADDLE4 + 1):
			if Input.is_joy_button_pressed(id, button as JoyButton):
				down.append(button)
		if values.y >= .56:
			down.append(Pad.LT)
		if values.z >= .56:
			down.append(Pad.RT)
	if id != device or down != pressed or reading != raw or focus_code != focus or stick.y != left_y or right != camera or levels != values:
		device = id
		raw = reading
		stick = Vector2(reading.x, left_y)
		camera = right
		pressed = down
		levels = values
		focus_code = focus
		queue_redraw()


func _word(x: float, y: float, width: float, word: String, tint: Color, px := 16) -> void:
	draw_string(_font, Vector2(x, y), word, HORIZONTAL_ALIGNMENT_CENTER, width, px, tint)


func _shade(code: int) -> Color:
	return UI.MINT if code in pressed else UI.HONEY if code == focus_code else FACE


func _legend(code: int) -> Color:
	return UI.INK if code in pressed or code == focus_code else UI.PAPER


func _knob(center: Vector2, code: int, axis: Vector2) -> void:
	draw_circle(center, 22., UI.INK)
	draw_circle(center, 20., LINE)
	draw_circle(center, 18., UI.INK)
	var at := center + axis.limit_length() * 8.
	draw_circle(at, 14., _shade(code))
	_word(at.x - 14., at.y + 4., 28., Pad.LABELS[code], _legend(code), 12)


func _paddle(x: float, y: float, code: int) -> void:
	draw_style_box(UI.shape(_shade(code), 7), Rect2(x, y, 51., 21.))
	_word(x, y + 16., 51., Pad.LABELS[code], _legend(code), 14)


func _button(x: float, y: float, code: int, legend: String) -> void:
	draw_circle(Vector2(x, y), 12., _shade(code))
	_word(x - 12, y + 5., 24., legend, _legend(code), 14)


func _axis(y: float, title: String, input: float, output: float, color: Color, center := false) -> void:
	_word(5, y + 5, 73, title, UI.PAPER, 15)
	_word(73, y + 5, 44, "%d" % roundi(input * 100.), LINE, 15)
	var bar := Rect2(124., y - 6., 123., 12.)
	draw_style_box(_meter, bar)
	var start := bar.get_center().x if center else bar.position.x
	var end := start + output * (bar.size.x * .5 if center else bar.size.x)
	if center:
		draw_line(Vector2(start, y - 9.), Vector2(start, y + 9.), UI.SOFT, 1.5)
	if absf(end - start) >= 1.:
		draw_line(Vector2(start, y), Vector2(end, y), color, 9.)
	_word(249, y + 5, 64, "%d%%" % roundi(output * 100.), color, 16)


func _draw() -> void:
	draw_style_box(_case, Rect2(Vector2.ZERO, size))
	draw_set_transform((size - custom_minimum_size) * .5)
	draw_colored_polygon(PackedVector2Array(FORM), VIOLET)
	_paddle(45, 9, Pad.LT)
	_paddle(224, 9, Pad.RT)
	_paddle(45, 33, JOY_BUTTON_LEFT_SHOULDER)
	_paddle(224, 33, JOY_BUTTON_RIGHT_SHOULDER)
	_knob(Vector2(67, 88), JOY_BUTTON_LEFT_STICK, stick)
	_knob(Vector2(194, 119), JOY_BUTTON_RIGHT_STICK, camera)
	_button(254, 68, JOY_BUTTON_Y, "Y")
	_button(233, 89, JOY_BUTTON_X, "X")
	_button(275, 89, JOY_BUTTON_B, "B")
	_button(254, 110, JOY_BUTTON_A, "A")
	_button(123, 100, JOY_BUTTON_DPAD_UP, "↑")
	_button(102, 121, JOY_BUTTON_DPAD_LEFT, "←")
	_button(144, 121, JOY_BUTTON_DPAD_RIGHT, "→")
	_button(123, 142, JOY_BUTTON_DPAD_DOWN, "↓")
	_word(120, 77, 80., "SLIMMY", UI.MINT if device >= 0 else LINE, 16)
	for index in 4:
		var code := JOY_BUTTON_PADDLE1 + index
		if code in pressed or code == focus_code:
			_button(114 + 31 * index, 171, code, Pad.LABELS[code])
	draw_line(Vector2(20, 195), Vector2(300, 195), VIOLET, 1.)
	_word(73, 216, 44, "RAW", LINE, 12)
	_word(243, 216, 72, "OUTPUT", UI.SOFT, 12)
	_axis(235, "STEER", raw.x, levels.x, UI.MINT, true)
	_axis(264, "LT", raw.y, levels.y, RED)
	_axis(293, "RT", raw.z, levels.z, UI.HONEY)
