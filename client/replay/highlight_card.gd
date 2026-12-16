extends Control
## Drawn inside the export viewport. Only public car models and track labels
## are allowed on the card, even if the recording contains driver nicknames.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const INK := Color("20183a")
var info := {}
var _font: Font = UI.STYLE.get_font("font", "Heading")


static func describe(director: Control, impact: Dictionary) -> Dictionary:
	var car: Dictionary = director._frame.cars[director._index]
	var driver: Dictionary = director._roster[car.id]
	var track: Dictionary = director._tape.track
	var ms := roundi(director.time_ms)
	var result := {
		"route": str(track.name) + ("  /  Reverse" if track.reverse else ""),
		"vehicle": Data.cars[driver.car].name, "stamp": Data.format_time(ms),
		"headline": "ON THE LIMIT" if car.drifting > .25 else "BIG AIR" if car.air > 0. else "FLYING LAP",
		"data": "%d km/h   ·   Lap %d   ·   %d hits" % [roundi(Vector2(car.vx, car.vz).length() * 3.6), car.lap, car.hits],
	}
	if impact and car.id == impact.id and absi(ms - impact.ms) <= 700:
		result.headline = impact.title
		result.data = "%d → %d km/h   ·   %s   ·   %d%% impact" % [
			impact.speed, impact.after, impact.direction, impact.power]
	return result


func _text(pos: Vector2, value: String, pixels: int, tint: Color, width: float) -> void:
	while pixels > 14 and _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	draw_string(_font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, pixels, tint)


func _stripe(left: float, y: float, w: float, h: float, tint: Color) -> void:
	var lean := h * .23
	draw_colored_polygon(PackedVector2Array([
		Vector2(left + lean, y), Vector2(left + w + lean, y),
		Vector2(left + w, y + h), Vector2(left, y + h),
	]), tint)


func _draw() -> void:
	if info.is_empty():
		return
	var w := size.x
	var h := size.y
	var vertical := h > w
	# Keep the subject clear at the center of the portrait crop.
	_stripe(-32, 27, 348, 58, INK)
	_stripe(326, 27, 11, 58, UI.MINT)
	_stripe(347, 27, 23, 58, UI.HONEY)
	for ix in 4:
		for iy in 3:
			if (ix + iy) % 2 == 0:
				_stripe(27 + ix * 12 - iy * 3, 38 + iy * 12, 12, 12, UI.MINT)
	_text(Vector2(88, 68), "SLIMMY DRIFT", 30, UI.PAPER, 219)
	_stripe(w - 204, 27, 242, 58, UI.HONEY)
	_text(Vector2(w - 176, 66), info.stamp, 27, INK, 160)
	var bar := h - (202. if vertical else 139.)
	draw_rect(Rect2(0., bar, w, h - bar), INK)
	draw_rect(Rect2(0., bar, w, 5.), UI.MINT)
	_stripe(-30, bar - 55, 452, 56, UI.MINT)
	_text(Vector2(27, bar - 15), info.headline, 34, INK, 373)
	if vertical:
		_text(Vector2(31, bar + 60), info.route, 39, UI.PAPER, w - 64.)
		_text(Vector2(31, bar + 111), info.vehicle, 31, UI.HONEY, w - 64.)
		_text(Vector2(31, h - 34), info.data, 28, UI.MINT, w - 64.)
	else:
		_text(Vector2(32, bar + 60), info.route, 40, UI.PAPER, w * .51 - 44.)
		_text(Vector2(32, h - 35), info.vehicle, 27, UI.HONEY, w * .51 - 44.)
		_stripe(w * .523, bar + 29, 5, 82, UI.PURPLE)
		_text(Vector2(w * .561, bar + 82), info.data, 29, UI.MINT, w * .439 - 32.)
