extends Control
## Scale the real controller into a view of the lower half of the screen.
## The preview never receives game input, including while a race is paused.
const Controller := preload("res://client/driving/controller.gd")
const UI := preload("res://client/ui/widgets.gd")
var _pad := Controller.new()


func _ready() -> void:
	name = "MobilePreview"
	custom_minimum_size.y = 174
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	_pad.preview = true
	add_child(_pad)
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var canvas := get_viewport_rect().size
	var factor := minf(size.x / canvas.x, size.y / 432.0)
	_pad.size = canvas
	_pad.scale = Vector2.ONE * factor
	_pad.position = Vector2((size.x - canvas.x * factor) * 0.5, size.y - canvas.y * factor)
	queue_redraw()


func _draw() -> void:
	var left := _pad.position.x
	var width := size.x - 2.0 * left
	var mid := size.x * 0.5
	var background := Rect2(left, 0, width, size.y)
	draw_style_box(UI.shape(Color("493678"), 18), background)
	var road := PackedVector2Array([
		Vector2(mid - width * 0.13, 0), Vector2(mid + width * 0.13, 0),
		Vector2(mid + width * 0.41, size.y), Vector2(mid - width * 0.41, size.y),
	])
	draw_colored_polygon(road, UI.INK)
	draw_line(road[0], road[3], Color(UI.MINT, 0.7), 3, true)
	draw_line(road[1], road[2], Color(UI.MINT, 0.7), 3, true)
	draw_dashed_line(Vector2(mid, 0), Vector2(mid, size.y), Color(UI.PAPER, 0.45), 3, 15)
