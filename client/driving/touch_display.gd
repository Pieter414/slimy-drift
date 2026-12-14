extends RefCounted
## Canvas artwork in the same logical units as the touch targets.
const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const GLASS := Color(0.105, 0.07, 0.22, 0.74)
const EDGE := Color(1.0, 0.98, 0.93, 0.84)
const SHADE := Color(0.075, 0.04, 0.17, 0.48)
const CORAL := Color("ff977c")
const ORIGIN := Vector2.ZERO

var scale := 1.0
var gyro_caption := ""
var _font := UI.STYLE.get_font("font", "Heading")
var _glass := UI.shape(GLASS, 26, 3)
var _gold := UI.shape(Color(UI.HONEY, 0.94), 26, 3)
var _pressed := UI.shape(UI.MINT, 26, 3)
var _shadow := UI.shape(SHADE, 26)


func _init() -> void:
	_glass.border_color = EDGE


func draw(
	canvas: Control, key: String, area: Rect2, active: bool, axes: Vector2, mask: int, grip: Vector2
) -> void:
	if scale <= 0:
		return
	canvas.draw_set_transform(area.get_center(), 0, Vector2.ONE * scale)
	match key:
		"stick": _stick(canvas, axes, active, mask)
		"wheel": _wheel(canvas, axes.x, active, mask, grip)
		"slide": _slide(canvas, axes.x, active, mask)
		_: _button(canvas, key, area.size / scale, active)
	canvas.draw_set_transform(ORIGIN)


func _text(canvas: Control, label: String, at: Vector2, px: int, color: Color) -> void:
	var extent := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var start := (at + Vector2(-extent.x * 0.5, px * 0.34)).round()
	canvas.draw_string(_font, start, label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _arrow(canvas: Control, at: Vector2, dir: Vector2, length: float, ink: Color) -> void:
	var back := at - dir * (length * 0.52)
	var side := dir.orthogonal() * length
	var pts := PackedVector2Array([back - side, back + dir * length, back + side])
	canvas.draw_polyline(pts, ink, length * 0.5, true)


func _button(canvas: Control, key: String, extent: Vector2, active: bool) -> void:
	var pad := Rect2(extent * -0.5, extent)
	var ink := UI.INK if active or key == "gas" else UI.PAPER
	if not active:
		canvas.draw_style_box(_shadow, Rect2(pad.position + Vector2(0, 5), extent))
	canvas.draw_style_box(_pressed if active else (_gold if key == "gas" else _glass), pad)
	match key:
		"gyro":
			_text(canvas, gyro_caption, ORIGIN, 24, ink)
		"left", "right":
			_arrow(canvas, ORIGIN, Vector2.LEFT if key == "left" else Vector2.RIGHT, 23, ink)
		"gas", "brake":
			# Different pedal treads remain legible without relying on color.
			var color := CORAL if key == "brake" and not active else ink
			var gas := key == "gas"
			for i in range(-1, 2):
				var center := Vector2(i * 15, -21) if gas else Vector2(0, -19 + i * 11)
				var arm := Vector2(0, 19) if gas else Vector2(21, 0)
				canvas.draw_line(center - arm, center + arm, color, 6, true)
			_text(canvas, key.capitalize(), Vector2(0, 27 if gas else 22), 24, ink)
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


func _thumb(canvas: Control, at: Vector2, active: bool) -> void:
	canvas.draw_circle(at + Vector2(0, 3), 35, SHADE, true, -1, true)
	canvas.draw_circle(at, 34, UI.INK, true, -1, true)
	canvas.draw_circle(at, 30, UI.MINT if active else UI.HONEY, true, -1, true)
	for side in [-1, 1]:
		canvas.draw_circle(at + Vector2(side * 10, -5), 3.5, UI.INK, true, -1, true)
	canvas.draw_arc(at + Vector2(0, 1), 9, 0.46, PI - 0.46, 12, UI.INK, 3.5, true)


func _base(canvas: Control, active: bool) -> void:
	canvas.draw_circle(ORIGIN, 108, GLASS, true, -1, true)
	canvas.draw_arc(ORIGIN, 108, 0, TAU, 80, UI.MINT if active else EDGE, 3, true)


func _stick(canvas: Control, axes: Vector2, active: bool, mask: int) -> void:
	_base(canvas, active)
	canvas.draw_arc(ORIGIN, 70, 0, TAU, 64, Color(EDGE, 0.23), 2, true)
	var knob := Vector2(axes.x, -axes.y).limit_length() * (110 * Layout.STICK_TRAVEL)
	if mask & Crew.LEFT and knob.x > -44:
		_arrow(canvas, Vector2.LEFT * 87, Vector2.LEFT, 12, UI.PAPER)
	if mask & Crew.RIGHT and knob.x < 44:
		_arrow(canvas, Vector2.RIGHT * 87, Vector2.RIGHT, 12, UI.PAPER)
	if mask & Crew.GAS and knob.y > -38:
		_text(canvas, "Gas", Vector2.UP * 84, 18, UI.HONEY)
	if mask & Crew.BRAKE and knob.y < 38:
		_text(canvas, "Brake", Vector2.DOWN * 82, 18, CORAL)
	if active:
		canvas.draw_line(ORIGIN, knob, Color(UI.MINT, 0.62), 11, true)
	_thumb(canvas, knob, active)


func _wheel(canvas: Control, steer: float, active: bool, mask: int, grip: Vector2) -> void:
	_base(canvas, active)
	var angle := steer * Layout.WHEEL_LOCK
	var tint := UI.MINT if active else UI.HONEY
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		var end: Vector2 = direction.rotated(angle) * 88
		canvas.draw_line(ORIGIN, end, UI.INK, 31, true)
		canvas.draw_line(ORIGIN, end, EDGE, 20, true)
	canvas.draw_arc(ORIGIN, 89, 0, TAU, 80, UI.INK, 31, true)
	canvas.draw_arc(ORIGIN, 89, 0, TAU, 80, EDGE, 16, true)
	for side in [-1, 1]:
		var middle: float = angle + (PI if side < 0 else 0)
		canvas.draw_arc(ORIGIN, 89, middle - 0.42, middle + 0.42, 16, UI.PURPLE, 21, true)
		if not active and mask & (Crew.LEFT if side < 0 else Crew.RIGHT):
			_arrow(canvas, Vector2(side * 49, -34), Vector2(side, 0), 9, UI.PAPER)
	var marker := Vector2.UP.rotated(angle)
	canvas.draw_line(marker * 75, marker * 103, UI.INK, 22, true)
	canvas.draw_line(marker * 77, marker * 101, tint, 14, true)
	if active and grip != ORIGIN:
		canvas.draw_circle(grip.normalized() * 89, 11, tint, true, -1, true)
	_thumb(canvas, ORIGIN, active)


func _slide(canvas: Control, steer: float, active: bool, mask: int) -> void:
	canvas.draw_style_box(_glass, Rect2(-132, -62, 264, 124))
	canvas.draw_line(Vector2(-103, 0), Vector2(103, 0), Color(EDGE, 0.42), 7, true)
	for x in [-56, 0, 56]:
		canvas.draw_line(Vector2(x, -13), Vector2(x, 13), EDGE, 3, true)
	if mask & Crew.LEFT and steer > -0.58:
		_arrow(canvas, Vector2(-103, 0), Vector2.LEFT, 13, UI.PAPER)
	if mask & Crew.RIGHT and steer < 0.58:
		_arrow(canvas, Vector2(103, 0), Vector2.RIGHT, 13, UI.PAPER)
	var knob := Vector2(132 * Layout.SLIDE_TRAVEL * steer, 0)
	if active:
		canvas.draw_line(ORIGIN, knob, UI.MINT, 7, true)
	_thumb(canvas, knob, active)


func skid(canvas: Control, point: Vector2) -> void:
	for side in 2:
		var start := PI * side + 0.23
		canvas.draw_arc(point, 42, start, start + 2.69, 22, SHADE, 8, true)
		canvas.draw_arc(point, 42, start, start + 2.69, 22, UI.HONEY, 4, true)
