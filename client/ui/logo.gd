@tool
extends Control

const INK := Color("241b48")


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var factor := minf(size.x / 528.0, size.y / 262.0)
	draw_set_transform(size / 2, deg_to_rad(-6), Vector2.ONE * factor)
	_word("SLIMMY", 116, -19, Color("fff9e3"))
	_word("DRIFT", 147, 91, Color("ffda55"))


func _word(text: String, pixels: int, baseline: int, color: Color) -> void:
	var font := get_theme_font("font", "Heading")
	var origin := Vector2(-260, baseline)
	draw_string_outline(font, origin + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, 24, INK)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, 22, INK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, color)
