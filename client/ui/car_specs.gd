extends Control
## Draw the bars in one canvas. During comparison each column uses the same
## maximum for that statistic, including mass (heavier isn't always better).
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const STATS := ["speed", "accel", "turn", "grip", "mass"]
const LABELS := ["Top speed", "Acceleration", "Steering", "Grip", "Mass"]
const WELL := Color("534779")
const TEXT := Color("ede9ff")
var _font := UI.STYLE.get_font("font", "Heading")
var _reference: Dictionary
var _preview: Dictionary
var _start := PackedFloat32Array()
var _widths := PackedFloat32Array()
var _animation: Tween
var _well := UI.shape(WELL, 4)
var _fill := UI.shape(UI.HONEY, 4)


func _ready() -> void:
	custom_minimum_size.y = 158.
	mouse_filter = MOUSE_FILTER_IGNORE
	_widths.resize(STATS.size())


static func value(spec: Dictionary, field: String) -> String:
	match field:
		"speed": return "%d km/h" % roundi(spec.speed * 3.6)
		"mass": return "%d kg" % roundi(spec.mass * 1000.)
		"accel": return "%.2f m/s²" % spec.accel
	return "%.2f" % spec[field]


func present(id: String, reference: String) -> void:
	_preview = Data.cars[id]
	_reference = Data.cars.get(reference, {})
	if _animation:
		_animation.kill()
	_start = _widths.duplicate()
	if Profile.reduced_motion or not is_visible_in_tree():
		_animate(1.)
	else:
		_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_animation.tween_method(_animate, 0., 1., .26)


func _animate(t: float) -> void:
	for i in STATS.size():
		var field: String = STATS[i]
		_widths[i] = lerpf(_start[i], _preview[field] / Data.maxima[field], t)
	queue_redraw()


func _draw() -> void:
	if _preview.is_empty():
		return
	var compare := not _reference.is_empty()
	var left := 117.
	var gap := 15.
	var width := (size.x - left - gap) * .5
	var column := left + width + gap
	var step := (size.y - 26.) / STATS.size()
	if compare:
		_tag(_reference.name, left, width, UI.MINT)
		_tag(_preview.name, column, width, UI.HONEY)
	else:
		draw_string(_font, Vector2(0, 15), "PERFORMANCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.MINT)
	for i in STATS.size():
		var y := roundf(42. + step * i)
		var field: String = STATS[i]
		draw_string(UI.STYLE.default_font, Vector2(0., y), LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
		if compare:
			var ratio: float = _reference[field] / Data.maxima[field]
			_bar(Rect2(left, y + 5., width, 4.), ratio, UI.MINT)
			_bar(Rect2(column, y + 5., width, 4.), _widths[i], UI.HONEY)
			draw_string(_font, Vector2(left, y), value(_reference, field), HORIZONTAL_ALIGNMENT_RIGHT, width, 16, UI.PAPER)
			draw_string(_font, Vector2(column, y), value(_preview, field), HORIZONTAL_ALIGNMENT_RIGHT, width, 16, UI.PAPER)
		else:
			_bar(Rect2(left, y - 10., size.x - left - 104., 8.), _widths[i], UI.HONEY)
			draw_string(_font, Vector2(size.x - 104., y), value(_preview, field), HORIZONTAL_ALIGNMENT_RIGHT, 104., 17, UI.PAPER)


func _tag(title: String, x: float, width: float, tint: Color) -> void:
	var pixels := 16
	while pixels > 12 and _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	draw_string(_font, Vector2(x, 15), title, HORIZONTAL_ALIGNMENT_RIGHT, width, pixels, tint)


func _bar(rect: Rect2, ratio: float, tint: Color) -> void:
	draw_style_box(_well, rect)
	rect.size.x *= ratio
	_fill.bg_color = tint
	draw_style_box(_fill, rect)
