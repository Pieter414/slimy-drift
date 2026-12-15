extends Control
## Instruments belong to one viewing lens. Split-screen and the mirror can
## keep drawing the exact same car from the outside. Only the wheel and
## gauge needles move, so holding a steering input reuses all the artwork.
const NIGHT := Color("131530")
const DASH := Color("272343")
const EDGE := Color("464468")
const STITCH := Color("a09ac4")
const LIME := Color("9affe1")
const DANGER := Color("ff586c")
var _wheel := Wheel.new()
var _speed := Needle.new()
var _temperature := Needle.new()
var _paint := Color.WHITE


class Wheel extends Node2D:
	var accent := Color.WHITE

	func _draw() -> void:
		var centre := Vector2.ZERO
		# Flat-bottom three-spoke wheel. The top stripe points to centre.
		draw_arc(centre, 116., 0., TAU, 64, NIGHT, 25., true)
		draw_arc(centre, 115., -2.28, -.86, 36, EDGE, 16., true)
		draw_arc(centre, 116., -1.615, -1.526, 8, accent, 24., true)
		for side: float in [-1., 1.]:
			var a := Vector2(side * 29., -4.)
			var b := Vector2(side * 113., -23.)
			draw_line(a, b, NIGHT, 31., true)
			draw_line(a, b, EDGE, 19., true)
			draw_line(a + Vector2(0., 1.), b, accent, 3., true)
			for i in 4:
				var start := Vector2(side * (86. + i*3.), -55. + i*9.)
				draw_line(start, start + Vector2(9.*side, -4.), STITCH, 2., true)
		draw_line(centre, Vector2(0., 113.), NIGHT, 31., true)
		draw_line(centre, Vector2(0., 113.), EDGE, 14., true)
		draw_circle(centre, 39., NIGHT, true, -1., true)
		draw_circle(centre, 29., DASH, true, -1., true)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-16., -8.), Vector2(16., -8.), Vector2(0., 13.),
		]), accent)


class Needle extends Node2D:
	func _draw() -> void:
		draw_line(Vector2.ZERO, Vector2(0., -31.), DANGER, 3., true)
		draw_circle(Vector2.ZERO, 7., NIGHT, true, -1., true)
		draw_circle(Vector2.ZERO, 4., LIME, true, -1., true)


func _ready() -> void:
	name = "Instruments"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_wheel)
	add_child(_speed)
	add_child(_temperature)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var unit := size.y / 720.
	_wheel.scale = Vector2.ONE * unit
	_speed.scale = _wheel.scale
	_temperature.scale = _wheel.scale
	var foot := Vector2(size.x * .5, size.y)
	_wheel.position = foot - Vector2(0., 4.) * unit
	_speed.position = foot + Vector2(-182., -45.) * unit
	_temperature.position = foot + Vector2(182., -45.) * unit
	queue_redraw()


func update(steer: float, speed: float, temperature: float, paint: Color) -> void:
	if paint != _paint:
		_paint = paint
		_wheel.accent = paint
		_wheel.queue_redraw()
		queue_redraw()
	_wheel.rotation = steer * 1.79
	_speed.rotation = lerpf(-1.94, 1.94, clampf(speed * 3.6 / 140., 0., 1.))
	_temperature.rotation = lerpf(-1.94, 1.94, clampf(temperature / 100., 0., 1.))


func _draw() -> void:
	if size.y <= 0:
		return
	var unit := size.y / 720.
	var width := size.x / (2. * unit)
	draw_set_transform(Vector2(size.x * .5, size.y), 0., Vector2.ONE * unit)
	# The windscreen lip stays below the driving line. It never blocks
	# buttons on the mobile HUD, even in the smallest split viewport.
	for side: float in [-1., 1.]:
		draw_colored_polygon(PackedVector2Array([
			Vector2(0., -91.), Vector2(188.*side, -114.), Vector2(width*side, -84.),
			Vector2(width*side, 8.), Vector2(0., 8.)
		]), DASH)
		draw_line(Vector2(0., -91.), Vector2(188.*side, -114.), EDGE, 8., true)
		draw_line(Vector2(188.*side, -114.), Vector2(width*side, -84.), EDGE, 8., true)
		draw_line(Vector2(224.*side, -57.), Vector2(width*side, -53.), _paint, 12., true)
		draw_line(Vector2(224.*side, -42.), Vector2(width*side, -41.), NIGHT, 12., true)
		var vent := Vector2(294.*side, -69.)
		draw_rect(Rect2(vent - Vector2(33., 10.), Vector2(66., 20.)), NIGHT)
		for i in 6:
			var a := vent + Vector2(-26.+i*10., -9.)
			draw_line(a, a + Vector2(4., 19.), EDGE, 3., true)
		var gauge := Vector2(182.*side, -45.)
		draw_circle(gauge, 56., NIGHT, true, -1., true)
		draw_circle(gauge, 48., EDGE, true, -1., true)
		draw_circle(gauge, 44., DASH, true, -1., true)
		for i in 19:
			var ray := Vector2.UP.rotated(lerpf(-1.94, 1.94, i / 18.))
			draw_line(gauge + ray * 40., gauge + ray * (30. if i%3 == 0 else 34.),
				DANGER if i > 15 else LIME, 2.3, true)
		draw_string(ThemeDB.fallback_font, gauge + Vector2(-25., 20.),
			"KM/H" if side < 0 else "HEAT", HORIZONTAL_ALIGNMENT_CENTER, 50., 10, LIME)
