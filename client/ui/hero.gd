@tool
extends Control

const DESIGN_SIZE := Vector2(520, 530)
const INK := Color("#241b48")

@onready var _art: Node2D = $Art


func _ready() -> void:
	resized.connect(_fit)
	_fit()
	if Engine.is_editor_hint():
		return
	var bob := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property($Art/Mascot, "position:y", 218.0, 1.15)
	bob.tween_property($Art/Mascot, "position:y", 228.0, 1.15)


func _fit() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_art.scale = Vector2.ONE * ratio
	_art.position = (size - DESIGN_SIZE * ratio) / 2.0
	queue_redraw()


func _draw() -> void:
	_word("SLIMMY", 116, 106, Color("#fff9e3"))
	_word("DRIFT", 147, 213, Color("#ffda55"))


func _word(text: String, font_size: int, baseline: float, color: Color) -> void:
	var font := get_theme_font("font", "Heading")
	var pos := _art.position + Vector2(260, baseline) * _art.scale
	draw_set_transform(pos, deg_to_rad(-6), _art.scale)
	var origin := Vector2(-260, 0)
	draw_string_outline(
		font, origin + Vector2(0, 8), text, HORIZONTAL_ALIGNMENT_CENTER, 520, font_size, 24, INK
	)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 520, font_size, 22, INK)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 520, font_size, color)
