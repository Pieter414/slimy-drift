extends Node2D
## The gauge face is recorded once per size. The needle moves by transform.
## Its tick lights and numbers redraw only when the displayed values change.
const UI := preload("res://client/ui/widgets.gd")
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")
const MINIMAL := 0
const STANDARD := 1
const DETAILED := 2
const EXTENTS := [Vector2(166, 62), Vector2(204, 90), Vector2(204, 106)]
const STEPS := 18
const BEGIN := PI * .735
const SWEEP := TAU - (BEGIN - PI * .5) * 2.
const FONT := 54
const DARK := Color("1b1433ed")
const EDGES := Color("473b65")
const COLORS := [UI.MINT, UI.HONEY, UI.CORAL]
var _font := UI.STYLE.get_font("font", "Heading")
var _plate := UI.shape(DARK, 18)
var _chip := UI.shape(UI.HONEY, 12)
var _needle := Node2D.new()
var _lights := Node2D.new()
var _digits := Node2D.new()
var _hub := Vector2.ZERO
var _preset := STANDARD
var _speed := 0
var _gear := "1"
var _lit := 0
var _rpm := 0
var _slip := 0


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_lights.draw.connect(_draw_lights)
	add_child(_lights)
	_needle.draw.connect(_draw_needle)
	add_child(_needle)
	_digits.draw.connect(_draw_digits)
	add_child(_digits)
	hide()


func layout(area: Rect2, preset: int) -> void:
	position = area.position.round()
	_preset = preset
	_hub = Vector2(155., 45. if preset == STANDARD else 40.)
	_needle.position = _hub
	_lights.visible = preset != MINIMAL
	_needle.visible = preset != MINIMAL
	queue_redraw()
	_lights.queue_redraw()
	_digits.queue_redraw()


## The manual gear limiter follows Mechanics.torque. Automatic shift
## lights use each model's actual sound redlines rather than road speed.
static func revs(speed: float, model: String, gear: int, manual: bool) -> float:
	if manual and gear > 0:
		var limit: float = Data.cars[model].speed * (.22 + .156 * gear)
		return clampf(speed / limit, 0., 1.)
	return minf(1., Sound.rev_fraction(speed, model, gear))


static func slip_degrees(driver: Dictionary) -> int:
	var velocity := Vector2(driver.vx, driver.vz)
	if velocity.length_squared() < .25:
		return 0
	var axis := Vector2(-sin(driver.yaw), -cos(driver.yaw))
	return roundi(rad_to_deg(atan2(absf(axis.cross(velocity)), absf(axis.dot(velocity)))))


func sync(driver: Dictionary, kmh: int, gear: int, model: String) -> void:
	show()
	var label := Rules.gear_label(driver, gear)
	var digits_changed := kmh != _speed or label != _gear
	_speed = kmh
	_gear = label
	if _preset != MINIMAL:
		var value := revs(kmh / 3.6, model, gear, int(driver.get("tune", 0)) % 6 > 0)
		var count := roundi(value * STEPS)
		_needle.rotation = BEGIN + value * SWEEP
		if count != _lit:
			_lit = count
			_lights.queue_redraw()
		if _preset == DETAILED:
			var rpm := roundi(value * 100.)
			var slip := slip_degrees(driver)
			digits_changed = digits_changed or _rpm != rpm or _slip != slip
			_rpm = rpm
			_slip = slip
	if digits_changed:
		_digits.queue_redraw()


func _label(node: Node2D, text: String, center: Vector2, width: int, px: int, color: Color) -> void:
	var baseline := center + Vector2(-width * .5, px * .34)
	node.draw_string(_font, baseline.round(), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, EXTENTS[_preset]))
	if _preset == MINIMAL:
		draw_style_box(_chip, Rect2(113, 10, 43, 42))
		_label(self, "km/h", Vector2(85, 36), 48, 14, UI.SOFT)
		return
	var base := 71 if _preset == STANDARD else 64
	_label(self, "km/h", Vector2(61, base), 68, 15, UI.MINT)
	for sign_x in [-1., 1.]:
		var at := Vector2(61. + sign_x * 31., base)
		draw_line(at, at + Vector2(sign_x * 10., 0), EDGES, 3.)
	draw_circle(_hub, 25., UI.HONEY, true, -1., true)
	_ticks(self, STEPS, false)
	if _preset == STANDARD:
		_label(self, "RPM", _hub + Vector2(0, 32), 46, 12, UI.SOFT)
	else:
		draw_line(Vector2(15, 79), Vector2(189, 79), EDGES, 1.5)
		draw_line(Vector2(102, 84), Vector2(102, 100), EDGES, 1.5)


func _ticks(node: Node2D, count: int, enabled: bool) -> void:
	for i in count:
		var t := i / float(STEPS - 1)
		var direction := Vector2.from_angle(BEGIN + t * SWEEP)
		var color: Color = COLORS[2 if i >= 16 else (1 if i >= 13 else 0)] if enabled else EDGES
		node.draw_line(_hub + direction * 29., _hub + direction * 36., color, 5., true)


func _draw_lights() -> void:
	_ticks(_lights, _lit, true)


func _draw_needle() -> void:
	_needle.draw_colored_polygon(PackedVector2Array([
		Vector2(23, -4), Vector2(33, 0), Vector2(23, 4)
	]), UI.PAPER)


func _draw_digits() -> void:
	if _preset == MINIMAL:
		_label(_digits, str(_speed), Vector2(37, 30), 69, 30 if _speed >= 100 else 36, UI.PAPER)
		_label(_digits, _gear, Vector2(135, 30), 42, 20 if _gear.length() > 1 else 25, UI.INK)
		return
	_label(_digits, str(_speed), Vector2(61, 34 if _preset == STANDARD else 30), 118, FONT, UI.PAPER)
	_label(_digits, _gear, _hub - Vector2(0, 1), 48, 21 if _gear.length() > 1 else 29, UI.INK)
	if _preset == DETAILED:
		_label(_digits, "REV %d%%" % _rpm, Vector2(53, 92), 93, 14, UI.HONEY if _rpm >= 90 else UI.MINT)
		_label(_digits, "SLIP %d°" % _slip, Vector2(149, 92), 91, 14, UI.PAPER)
