extends RefCounted
## Canvas artwork in the same logical units as the touch targets.
const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const GLASS := Color(UI.NIGHT, .69)
const EDGE := Color(UI.PAPER, .81)
const SHADE := Color(UI.NIGHT, .43)
const CORAL := Color("ff988b")
const ORIGIN := Vector2.ZERO

var scale := 1.0
var manual := false:
	set(value):
		if manual != value:
			manual = value
			if _pads.has("gas"):
				_pads.gas.queue_redraw()
var gyro_caption := "":
	set(value):
		if gyro_caption != value:
			gyro_caption = value
			if _pads.has("gyro"):
				_pads.gyro.queue_redraw()
var _font := UI.STYLE.get_font("font", "Heading")
var _glass := UI.shape(GLASS, 20, 2)
var _gold := UI.shape(Color(UI.HONEY, .9), 20, 3)
var _pressed := UI.shape(UI.MINT, 20, 3)
var _stopping := UI.shape(CORAL, 20, 3)
var _shadow := UI.shape(SHADE, 20)

# Each target owns its cached draw commands. Only the analog pad also has
# moving parts, which use canvas transforms rather than new geometry.
class Pad extends Node2D:
	var active := false
	var hints := 0
	var meter: Node2D

var _pads: Dictionary[String, Pad] = {}
var _indicator: Node2D
var _knob: Node2D


func _init() -> void:
	_glass.border_color = EDGE


func layout(parent: Control, areas: Dictionary, factor: float, stock: Dictionary = {}) -> void:
	for pad in _pads.values():
		pad.hide()
		pad.queue_free()
	_pads.clear()
	scale = factor
	if scale <= 0:
		return
	for key in areas:
		var area: Rect2 = areas[key]
		var base: Rect2 = stock.get(key, area)
		var pad := Pad.new()
		pad.show_behind_parent = true # The drift gesture rings sit above the controls.
		pad.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		pad.draw.connect(_draw_pad.bind(pad, key, base.size / scale))
		parent.add_child(pad)
		_pads[key] = pad
		place(key, area, base)
		if key in ["gas", "brake"]:
			# An analog joystick also lights the pedals. Grow the fill by
			# transform so a changing throttle never rebuilds the face.
			pad.meter = Node2D.new()
			pad.meter.position = Vector2(43., 41.)
			pad.meter.draw.connect(_fill.bind(pad.meter))
			pad.add_child(pad.meter)
			pad.meter.hide()
		elif key in ["slide", "stick", "wheel"]:
			_indicator = Node2D.new()
			_indicator.draw.connect(_draw_indicator.bind(key))
			pad.add_child(_indicator)
			_knob = Node2D.new()
			_knob.draw.connect(func(): _thumb(_knob, ORIGIN, pad.active))
			pad.add_child(_knob)


## Resizing uses a uniform transform so the artwork, thumb travel,
## input target and editor preview agree without rebuilding the mesh.
func place(key: String, area: Rect2, base: Rect2) -> void:
	var pad := _pads[key]
	pad.position = area.get_center()
	pad.scale = Vector2.ONE * scale * area.size.x / base.size.x


func update(
	key: String, allowed: bool, active: bool, axes: Vector2, mask: int, grip: Vector2
) -> void:
	var pad := _pads[key]
	pad.visible = allowed
	if not allowed:
		return
	if pad.meter:
		var pressure := 1. if active else clampf(axes.y if key == "gas" else -axes.y, 0., 1.)
		active = pressure > .04
		pad.meter.visible = active
		if active:
			pad.meter.scale.y = pressure
	if active != pad.active:
		pad.active = active
		pad.queue_redraw()
		if key in ["slide", "stick", "wheel"]:
			_knob.queue_redraw()
	var knob := ORIGIN
	match key:
		"slide":
			knob.x = 132 * Layout.SLIDE_TRAVEL * axes.x
			if axes.x <= -0.58: mask &= ~Crew.LEFT
			if axes.x >= 0.58: mask &= ~Crew.RIGHT
		"stick":
			knob = Vector2(axes.x, -axes.y).limit_length() * (110 * Layout.STICK_TRAVEL)
			if knob.x <= -44: mask &= ~Crew.LEFT
			if knob.x >= 44: mask &= ~Crew.RIGHT
			if knob.y <= -38: mask &= ~Crew.GAS
			if knob.y >= 38: mask &= ~Crew.BRAKE
		"wheel":
			pad.rotation = axes.x * Layout.WHEEL_LOCK
			_knob.rotation = -pad.rotation
			_indicator.visible = active and grip != ORIGIN
			_indicator.position = grip.normalized().rotated(-pad.rotation) * 89
		_: return
	if pad.hints != mask:
		pad.hints = mask
		pad.queue_redraw()
	if key != "wheel":
		_knob.position = knob
		_indicator.visible = active and knob != ORIGIN
		if _indicator.visible:
			_indicator.rotation = knob.angle()
			_indicator.scale.x = knob.length() / 90.0


func _draw_indicator(key: String) -> void:
	match key:
		"wheel": _indicator.draw_circle(ORIGIN, 11, UI.MINT, true, -1, true)
		"slide": _indicator.draw_line(ORIGIN, Vector2.RIGHT * 90, UI.MINT, 7, true)
		"stick": _indicator.draw_line(ORIGIN, Vector2.RIGHT * 90, Color(UI.MINT, 0.62), 11, true)


func _fill(canvas: Node2D) -> void:
	canvas.draw_line(ORIGIN, Vector2(0, -78), UI.INK, 5, true)


func _draw_pad(pad: Pad, key: String, extent: Vector2) -> void:
	match key:
		"stick": _stick(pad, pad.active, pad.hints)
		"wheel": _wheel(pad, pad.active, pad.hints)
		"slide": _slide(pad, pad.hints)
		_:
			if pad.active and not Profile.reduced_motion:
				pad.draw_set_transform(Vector2(0, 3))
			_button(pad, key, extent, pad.active)


func _text(canvas: CanvasItem, label: String, at: Vector2, px: int, color: Color) -> void:
	var extent := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var start := (at + Vector2(-extent.x * 0.5, px * 0.34)).round()
	canvas.draw_string(_font, start, label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _arrow(canvas: CanvasItem, at: Vector2, dir: Vector2, length: float, ink: Color) -> void:
	var back := at - dir * (length * 0.52)
	var side := dir.orthogonal() * length
	var pts := PackedVector2Array([back - side, back + dir * length, back + side])
	canvas.draw_polyline(pts, ink, length * 0.5, true)


func _button(canvas: CanvasItem, key: String, extent: Vector2, active: bool) -> void:
	var pad := Rect2(extent * -0.5, extent)
	var ink := UI.INK if active or key == "gas" else UI.PAPER
	if not active:
		canvas.draw_style_box(_shadow, Rect2(pad.position + Vector2(0, 5), extent))
	var face := _gold if key == "gas" else _glass
	if active:
		face = _stopping if key == "brake" else _pressed
	canvas.draw_style_box(face, pad)
	match key:
		"gyro":
			_text(canvas, gyro_caption, ORIGIN, 24, ink)
		"left", "right":
			var dir := Vector2.LEFT if key == "left" else Vector2.RIGHT
			_arrow(canvas, dir * 8., dir, 22, ink)
			_arrow(canvas, -dir * 13., dir, 14, ink if active else Color(ink, .62))
		"drift":
			for x in [-46.0, -35.0]:
				var trail := PackedVector2Array([
					Vector2(x, 11), Vector2(x + 6, 4), Vector2(x, -4), Vector2(x + 6, -11)
				])
				canvas.draw_polyline(trail, ink if active else UI.HONEY, 3.5, true)
			_text(canvas, "Drift", Vector2(13, 0), 22, ink)
		"gas", "brake":
			# Different pedal treads remain legible without relying on color.
			var color := CORAL if key == "brake" and not active else ink
			var gas := key == "gas"
			for i in range(-1, 2):
				var center := Vector2(i * 15, -21) if gas else Vector2(0, -19 + i * 11)
				var arm := Vector2(0, 19) if gas else Vector2(21, 0)
				canvas.draw_line(center - arm, center + arm, color, 6, true)
			_text(canvas, key.capitalize(), Vector2(0, 27 if gas else 22), 24, ink)
			if active:
				canvas.draw_line(Vector2(43, 38), Vector2(43, -40), Color(UI.INK, .25), 5., true)
			if gas and manual:
				_arrow(canvas, Vector2(0, -60), Vector2.UP, 8., ink)
				_arrow(canvas, Vector2(0, 60), Vector2.DOWN, 8., ink)
		"reset":
			var pivot := Vector2(-43, 0)
			canvas.draw_arc(pivot, 10, -2.45, 2.15, 24, ink, 3.5, true)
			_arrow(canvas, pivot + Vector2(-8, -6), Vector2(-1, 1).normalized(), 6, ink)
			_text(canvas, "Recover", Vector2(14, 0), 20, ink)
		"horn":
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(-42, -4), Vector2(-37, -4), Vector2(-29, -11),
				Vector2(-29, 11), Vector2(-37, 4), Vector2(-42, 4),
			]), ink)
			canvas.draw_arc(Vector2(-31, 0), 10, -0.8, 0.8, 10, ink, 3, true)
			_text(canvas, "Horn", Vector2(15, 0), 20, ink)


func _thumb(canvas: CanvasItem, at: Vector2, active: bool) -> void:
	canvas.draw_circle(at + Vector2(0, 3), 35, SHADE, true, -1, true)
	canvas.draw_circle(at, 34, UI.INK, true, -1, true)
	canvas.draw_circle(at, 30, UI.MINT if active else UI.HONEY, true, -1, true)
	for side in [-1, 1]:
		canvas.draw_circle(at + Vector2(side * 10, -5), 3.5, UI.INK, true, -1, true)
	if active:
		canvas.draw_circle(at + Vector2(0, 7), 5.5, UI.INK, true, -1., true)
	else:
		canvas.draw_arc(at + Vector2(0, 1), 9, 0.46, PI - 0.46, 12, UI.INK, 3.5, true)
	canvas.draw_circle(at + Vector2(-5, -20), 3.5, Color(UI.PAPER, .9), true, -1., true)


func _base(canvas: CanvasItem, active: bool) -> void:
	canvas.draw_circle(ORIGIN, 108, GLASS, true, -1, true)
	canvas.draw_arc(ORIGIN, 108, 0, TAU, 80, UI.MINT if active else EDGE, 3, true)


func _stick(canvas: CanvasItem, active: bool, mask: int) -> void:
	_base(canvas, active)
	canvas.draw_arc(ORIGIN, 70, 0, TAU, 64, Color(EDGE, 0.23), 2, true)
	for i in 16:
		if i % 4 != 0:
			var dir := Vector2.from_angle(TAU * i / 16.)
			canvas.draw_line(dir * 93., dir * 101., Color(EDGE, .54), 2., true)
	if mask & Crew.LEFT:
		_arrow(canvas, Vector2.LEFT * 87, Vector2.LEFT, 12, UI.PAPER)
	if mask & Crew.RIGHT:
		_arrow(canvas, Vector2.RIGHT * 87, Vector2.RIGHT, 12, UI.PAPER)
	if mask & Crew.GAS:
		_text(canvas, "Gas", Vector2.UP * 84, 18, UI.HONEY)
	if mask & Crew.BRAKE:
		_text(canvas, "Brake", Vector2.DOWN * 82, 18, CORAL)


func _wheel(canvas: CanvasItem, active: bool, mask: int) -> void:
	_base(canvas, active)
	var tint := UI.MINT if active else UI.HONEY
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		var end: Vector2 = direction * 88
		canvas.draw_line(ORIGIN, end, UI.INK, 31, true)
		canvas.draw_line(ORIGIN, end, EDGE, 20, true)
	canvas.draw_arc(ORIGIN, 89, 0, TAU, 80, UI.INK, 31, true)
	canvas.draw_arc(ORIGIN, 89, 0, TAU, 80, EDGE, 16, true)
	for side in [-1, 1]:
		var middle: float = PI if side < 0 else 0
		canvas.draw_arc(ORIGIN, 89, middle - 0.47, middle + 0.47, 16, UI.PURPLE, 21, true)
		for i in range(-2, 3):
			var dir := Vector2.from_angle(middle + i * .16)
			canvas.draw_line(dir * 83., dir * 95., Color(EDGE, .8), 2., true)
		if not active and mask & (Crew.LEFT if side < 0 else Crew.RIGHT):
			_arrow(canvas, Vector2(side * 49, -34), Vector2(side, 0), 9, UI.PAPER)
	var marker := Vector2.UP
	canvas.draw_line(marker * 75, marker * 103, UI.INK, 22, true)
	canvas.draw_line(marker * 77, marker * 101, tint, 14, true)


func _slide(canvas: CanvasItem, mask: int) -> void:
	canvas.draw_style_box(_glass, Rect2(-132, -62, 264, 124))
	canvas.draw_line(Vector2(-103, 0), Vector2(103, 0), Color(EDGE, 0.42), 7, true)
	for i in range(-3, 4):
		var h := 12 if i % 2 == 0 else 6
		canvas.draw_line(Vector2(i * 22, -h), Vector2(i * 22, h), EDGE, 3, true)
	if mask & Crew.LEFT:
		_arrow(canvas, Vector2(-103, 0), Vector2.LEFT, 13, UI.PAPER)
	if mask & Crew.RIGHT:
		_arrow(canvas, Vector2(103, 0), Vector2.RIGHT, 13, UI.PAPER)


func skid(canvas: Control, point: Vector2) -> void:
	for side in 2:
		var start := PI * side + 0.23
		canvas.draw_arc(point, 42, start, start + 2.69, 22, SHADE, 8, true)
		canvas.draw_arc(point, 42, start, start + 2.69, 22, UI.HONEY, 4, true)
