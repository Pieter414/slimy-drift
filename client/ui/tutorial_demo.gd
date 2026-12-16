extends Control
## Small overhead diagrams for the first-run guide. Everything is drawn in
## logical pixels so the cards also work offline on phones.
const UI := preload("res://client/ui/widgets.gd")
const SKY := Color("3e307a")
const PAVEMENT := Color("706ea8")
const BODY := Color("fc9163")
const WINDOW := Color("84deff")

var lesson := 0:
	set(value):
		lesson = value
		_time = 1.1 if Profile.reduced_motion else 0.0
		_layout_road()
		queue_redraw()
var _time := 0.0
var _road := PackedVector2Array()
var _sky := UI.shape(SKY, 22)
var _car := UI.shape(BODY, 11, 3)
var _glass := UI.shape(WINDOW, 8, 3)
var _tyre := UI.shape(UI.INK, 4)
var _badge := UI.shape(UI.INK, 12)


func _ready() -> void:
	clip_contents = true
	set_process(not Profile.reduced_motion)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, 7.0)
	queue_redraw()


func _layout_road() -> void:
	_road.clear()
	for i in 32:
		var y := i * 12.0
		var x := 165.0 if lesson != 1 else 165.0 + 81 * sin((y - 180) / 107)
		_road.append(Vector2(x, y))


func _draw() -> void:
	if _road.is_empty():
		return
	draw_style_box(_sky, Rect2(Vector2.ZERO, size))
	for n in 27:
		var spot := Vector2(17 + posmod(167 * n, 294), 15 + posmod(141 * n, 324))
		draw_circle(spot, 1.5 + n % 4, Color(UI.PAPER, .2), true, -1, true)
	draw_polyline(_road, UI.INK, 142, true)
	draw_polyline(_road, Color("b0f4ff"), 131, true)
	draw_polyline(_road, PAVEMENT, 119, true)
	for i in 10:
		var y := fmod(i * 36 + _time * 120, 360)
		var idx := clampi(floori(y / 12), 0, 29)
		var from := _road[idx].lerp(_road[idx + 1], fmod(y, 12) / 12)
		draw_line(from, from + _road[idx + 1] - _road[idx], Color(UI.PAPER, .66), 4, true)
	var sway := sin(_time * TAU / 3.5)
	var pos := Vector2(165 + (28 * sway if lesson == 0 else 0.0), 214)
	var turn := .23 * cos(_time * TAU / 3.5) if lesson == 0 else 0.0
	if lesson == 1:
		pos.x = 181 + 9 * sway
		turn = -0.45 - 0.48 * sin(_time * TAU / 3.5)
		for side in [-1, 1]:
			var track := PackedVector2Array([pos + Vector2(side * 17, 24).rotated(turn)])
			for j in 13:
				track.append(pos + Vector2(9 + side * 17 + 44 * sin(j / 8.0), 36 + j * 10))
			draw_polyline(track, Color(UI.INK, .68), 8.0, true)
		for j in 3:
			var x := 64 + j * 26
			draw_polyline(PackedVector2Array([Vector2(x, 91), Vector2(x - 12, 103), Vector2(x, 115)]), UI.HONEY, 8, true)
	if lesson == 2:
		var gate := Vector2(165, 108)
		draw_arc(gate, 67, PI, TAU, 34, UI.INK, 13, true)
		draw_arc(gate, 67, PI, TAU, 34, UI.HONEY, 7, true)
		for col in 12:
			for row in 2:
				var rect := Rect2(105 + col * 10, 108 + row * 10, 10, 10)
				draw_rect(rect, UI.PAPER if (row + col) % 2 else UI.INK)
		for n in 2:
			draw_circle(Vector2(100 + 130 * n, 108), 6, UI.MINT, true, -1, true)
	_toy(pos, turn)
	var word: String = ["STEER", "DRIFT", "FINISH"][lesson]
	var color: Color = [UI.MINT, UI.HONEY, UI.PAPER][lesson]
	draw_style_box(_badge, Rect2(92, 288, 146, 41))
	draw_string(UI.STYLE.get_font("font", "Heading"), Vector2(92, 316), word, HORIZONTAL_ALIGNMENT_CENTER, 146, 22, color)


func _toy(pos: Vector2, turn: float) -> void:
	draw_set_transform(pos, turn)
	for side in [1, -1]:
		for end in [1, -1]:
			draw_style_box(_tyre, Rect2(24 * side - 6, 24 * end - 11, 12, 22))
	draw_style_box(_car, Rect2(-26, -43, 52, 86))
	draw_style_box(_glass, Rect2(-21, -24, 42, 44))
	for side in [-1, 1]:
		draw_line(Vector2(side * 19, -36), Vector2(side * 10, -36), UI.PAPER, 5, true)
	draw_line(Vector2(-30, 36), Vector2(30, 36), UI.INK, 8, true)
	var slime := Vector2(sin(_time * 5.0) * 3 - turn * 7, 3)
	draw_circle(slime, 17, UI.INK, true, -1, true)
	draw_circle(slime, 14, UI.MINT, true, -1, true)
	for side in [-1, 1]:
		draw_circle(slime + Vector2(side * 6, -2), 2.5, UI.INK, true, -1, true)
	draw_arc(slime + Vector2(0, 1), 5, 0.42, PI - 0.42, 12, UI.INK, 2, true)
	draw_set_transform(Vector2.ZERO)
