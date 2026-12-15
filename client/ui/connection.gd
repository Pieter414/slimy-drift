extends Label
## A latency sample for this particular driver, measured by the room server.
## The numbers and bar count remain readable without a color distinction.
const GOOD := Color("087554")
const FAIR := Color("8b550d")
const HIGH := Color("bd3059")
const MUTED := Color("746b91")
var _bars := -1
var _tint := MUTED


# Use the same bands in the room, free practice and the race HUD.
static func level(ms: int) -> int:
	if ms < 0:
		return 0
	return 4 if ms <= 80 else (3 if ms <= 150 else (2 if ms <= 250 else 1))


static func latency(ms: int) -> String:
	return "<1 ms" if ms == 0 else "%d ms" % ms


func display(ms: int, online: bool) -> void:
	_bars = level(ms) if online else 0
	if _bars == 0:
		_tint = MUTED
		text = "— ms" if online else "Lost"
		tooltip_text = "Measuring server ping…" if online else "Waiting for driver to reconnect"
	else:
		_tint = GOOD if _bars >= 3 else (FAIR if _bars == 2 else HIGH)
		text = latency(ms)
		tooltip_text = "Driver to server and back in " + text
	accessibility_name = tooltip_text
	add_theme_color_override("font_color", _tint)
	queue_redraw()


func _draw() -> void:
	for i in 4:
		var h := 4 + 3 * i
		var rect := Rect2(2 + i * 5, floorf(size.y / 2.0) + 6 - h, 3.5, h)
		draw_rect(rect, _tint if i < _bars else Color(MUTED, 0.28))
