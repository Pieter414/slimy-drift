extends Control
## Optional inspection plate in the editor. The compass is car-relative at
## the instant before contact. All numbers come from the recorded samples.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _font: Font = UI.STYLE.get_font("font", "Heading")
var data := {}:
	set(value):
		data = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(286., 189.)
	set_anchors_preset(PRESET_TOP_RIGHT)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	position = Vector2(get_parent_area_size().x - size.x - safe.z - 12., safe.y + 61.)


func _line(x: float, y: float, value: String, px := 17, shade := UI.PAPER) -> void:
	draw_string(_font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 10., px, shade)


func _draw() -> void:
	if data.is_empty():
		return
	draw_style_box(UI.shape(UI.INK, 18, 0, 0), Rect2(Vector2.ZERO, size))
	_line(16., 29., "IMPACT   /   " + Data.format_time(data.ms), 18, UI.MINT)
	var center := Vector2(54., 88.)
	draw_circle(center, 39., UI.PURPLE)
	draw_circle(center, 35., UI.INK)
	draw_style_box(UI.shape(UI.MINT, 6), Rect2(center - Vector2(12., 21.), Vector2(24., 42.)))
	draw_rect(Rect2(center - Vector2(10., 11.), Vector2(20., 7.)), UI.INK)
	draw_rect(Rect2(center + Vector2(-10., 10.), Vector2(20., 4.)), UI.INK)
	if data.direction not in ["Vertical", "Unclear"]:
		var v: Vector3 = Basis(Vector3.UP, -float(data.heading)) * data.normal
		draw_circle(center + Vector2(v.x, v.z).normalized() * 37., 7.5, UI.HONEY)
	_line(112., 60., "%s   ·   %d%%" % [data.direction, data.power], 17, UI.HONEY)
	draw_rect(Rect2(112., 70., 156., 6.), UI.PURPLE)
	draw_rect(Rect2(112., 70., data.power * 1.56, 6.), UI.HONEY)
	_line(112., 99., "%d → %d km/h" % [data.speed, data.after])
	_line(112., 123., "Closing %d km/h" % data.closing if data.other else "Solo / unknown", 15, UI.SOFT)
	var summary := "Not enough samples"
	if data.interval > 0:
		summary = "Δv  %d km/h in %d ms" % [data.delta, data.interval]
	_line(15., 155., summary)
	_line(15., 176., "Estimated from replay samples", 14, UI.SOFT)
