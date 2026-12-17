extends Control
## Stickers shared by the trip map, messages, race and end-of-chapter album.
## All coordinates below use the same 120 × 120 drawing surface.
const UI := preload("res://client/ui/widgets.gd")
const OUTLINE := Color("241b48")
const LIME := Color("a0f868")
const RIVALS := ["ff9d5d", "ff8fac", "a894ff", "f9cd52", "88d3ff", "ecac79", "a3fcfb", "fe8c78"]
var _speaker := "Bloop"
var _chapter := 0
var _happy := true


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func present(speaker: String, chapter := 0, happy := true) -> void:
	_speaker = speaker
	_chapter = clampi(chapter, 0, RIVALS.size() - 1)
	_happy = happy
	queue_redraw()


func _draw() -> void:
	var fit := minf(size.x, size.y) / 120.
	if fit <= 0.:
		return
	draw_set_transform(size * .5 - Vector2.ONE * (60. * fit), 0., Vector2.ONE * fit)
	match _speaker:
		"GPS": _satnav()
		"You": _helmet()
		_: _slime()


func _oval(x: float, y: float, w: float, h: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for i in 28:
		points.append(Vector2(x, y) + Vector2.from_angle(i * TAU / 28.) * Vector2(w, h))
	draw_colored_polygon(points, ink)


func _line(points: PackedVector2Array, ink: Color, thickness: float) -> void:
	draw_polyline(points, ink, thickness, true)
	for point: Vector2 in points:
		draw_circle(point, thickness * .5, ink, true, -1., true)


func _slime() -> void:
	var bloop := _speaker == "Bloop"
	var color := LIME if bloop else Color(RIVALS[_chapter])
	if bloop:
		_line([Vector2(56, 27), Vector2(62, 13)], OUTLINE, 7.)
		draw_circle(Vector2(63, 12), 10., OUTLINE, true, -1., true)
		draw_circle(Vector2(63, 12), 6.4, color, true, -1., true)
		draw_circle(Vector2(61, 10), 2., UI.PAPER)
	var silhouette := PackedVector2Array([
		Vector2(14, 73), Vector2(18, 55), Vector2(25, 40), Vector2(36, 29),
		Vector2(48, 24), Vector2(61, 23), Vector2(74, 25), Vector2(86, 32),
		Vector2(96, 44), Vector2(102, 58), Vector2(106, 74), Vector2(114, 81),
		Vector2(116, 90), Vector2(111, 98), Vector2(100, 101), Vector2(92, 100),
		Vector2(82, 105), Vector2(61, 104), Vector2(46, 107), Vector2(31, 105),
		Vector2(23, 101), Vector2(13, 101), Vector2(6, 96), Vector2(4, 87),
		Vector2(7, 79), Vector2(14, 73),
	])
	draw_colored_polygon(silhouette, color)
	var shadow := PackedVector2Array([Vector2(5, 88), Vector2(17, 91), Vector2(29, 89),
		Vector2(47, 94), Vector2(65, 90), Vector2(82, 92), Vector2(96, 87),
		Vector2(106, 89), Vector2(115, 86)])
	shadow.append_array(silhouette.slice(12, 24))
	draw_colored_polygon(shadow, Color("38dec3") if bloop else color.lerp(UI.PURPLE, .36))
	_line(silhouette, OUTLINE, 4.5)
	_line([Vector2(29, 50), Vector2(35, 42), Vector2(44, 37)], Color(UI.PAPER, .95), 6.)
	draw_circle(Vector2(52, 34), 3., UI.PAPER)
	for x in [32, 90]:
		_oval(x, 76, 8, 4.8, UI.CORAL)
	for x in [42, 80]:
		_oval(x, 63, 6.3, 10., OUTLINE)
		draw_circle(Vector2(x - 2, 59), 2.6, Color.WHITE, true, -1., true)
		draw_circle(Vector2(x + 2, 68), 1.6, Color.WHITE)
	if _happy:
		_oval(61, 77, 10, 9, OUTLINE)
		_oval(61, 81, 6, 3, UI.CORAL)
	else:
		_oval(61, 77, 4, 6, OUTLINE)
		_line([Vector2(89, 42), Vector2(92, 49)], Color.WHITE, 6.)
	if not bloop:
		_accessory()


func _accessory() -> void:
	match _chapter:
		0, 3, 4:
			var cap: Color = [UI.PURPLE, UI.PAPER, Color("ffbc23")][[0, 3, 4].find(_chapter)]
			var lid := PackedVector2Array([Vector2(20, 44), Vector2(25, 27),
				Vector2(38, 14), Vector2(54, 9), Vector2(71, 10), Vector2(85, 18),
				Vector2(94, 32), Vector2(98, 44), Vector2(20, 44)])
			draw_colored_polygon(lid, cap)
			_line(lid, OUTLINE, 4.)
			_line([Vector2(43, 42), Vector2(106, 42)], OUTLINE, 12.)
			_line([Vector2(43, 42), Vector2(106, 42)], cap.darkened(.22), 5.)
			draw_circle(Vector2(70, 26), 8, OUTLINE)
			draw_circle(Vector2(70, 26), 4, UI.PAPER)
		1, 7:
			for i in 5:
				var center := Vector2(86, 32) + Vector2.from_angle(i * TAU / 5.) * 10.
				draw_circle(center, 10., OUTLINE, true, -1., true)
			for i in 5:
				var center := Vector2(86, 32) + Vector2.from_angle(i * TAU / 5.) * 9.5
				draw_circle(center, 7., UI.PAPER, true, -1., true)
			draw_circle(Vector2(86, 32), 6., UI.HONEY)
		2:
			_oval(61, 25, 37, 15, OUTLINE)
			_oval(61, 25, 33, 11, Color("f84867"))
			_line([Vector2(53, 12), Vector2(50, 7)], OUTLINE, 5.)
		5:
			_line([Vector2(26, 26), Vector2(97, 43)], OUTLINE, 13.)
			_line([Vector2(26, 26), Vector2(97, 43)], UI.PAPER, 6.)
			for pos: Vector2 in [Vector2(28, 21), Vector2(24, 30), Vector2(99, 38), Vector2(96, 47)]:
				draw_circle(pos, 8, OUTLINE)
				draw_circle(pos, 5, UI.PAPER)
		6:
			for x in [15, 105]:
				_line([Vector2(x, 61), Vector2(x, 41)], OUTLINE, 18.)
				_line([Vector2(x, 61), Vector2(x, 41)], Color("c7c6ff"), 11.)
			draw_arc(Vector2(60, 57), 47, -PI, 0., 32, OUTLINE, 9., true)
			draw_arc(Vector2(60, 57), 47, -PI, 0., 32, UI.PAPER, 4., true)
	if _chapter in [0, 2, 7]:
		draw_line(Vector2(15, 56), Vector2(105, 56), OUTLINE, 5.)
		for x in [26, 64]:
			draw_style_box(UI.shape(OUTLINE, 9), Rect2(x, 53, 33, 19))
			_line([Vector2(x + 10, 64), Vector2(x + 16, 58)], UI.MINT, 3.)


func _satnav() -> void:
	_line([Vector2(79, 27), Vector2(88, 10)], OUTLINE, 6.)
	draw_circle(Vector2(89, 10), 8., OUTLINE, true, -1., true)
	draw_circle(Vector2(89, 10), 4.5, UI.CORAL)
	draw_style_box(UI.shape(OUTLINE, 9), Rect2(34, 91, 52, 15))
	draw_style_box(UI.shape(UI.HONEY, 16, 5), Rect2(6, 22, 108, 74))
	draw_style_box(UI.shape(OUTLINE, 8), Rect2(16, 32, 88, 50))
	for x in [37, 83]:
		_line([Vector2(x, 47), Vector2(x, 55)], UI.MINT, 7.)
	_line([Vector2(49, 67), Vector2(54, 63), Vector2(64, 68), Vector2(70, 64)], UI.MINT, 3.5)
	draw_circle(Vector2(92, 87), 2.5, OUTLINE)


func _helmet() -> void:
	draw_circle(Vector2(60, 58), 49., OUTLINE, true, -1., true)
	draw_circle(Vector2(60, 58), 44., UI.PAPER, true, -1., true)
	draw_style_box(UI.shape(UI.PAPER, 17, 5), Rect2(23, 62, 74, 46))
	draw_rect(Rect2(51, 15, 18, 88), UI.CORAL)
	draw_style_box(UI.shape(OUTLINE, 12), Rect2(8, 40, 104, 39))
	draw_style_box(UI.shape(Color("655bad"), 9), Rect2(14, 45, 92, 24))
	for x in [28, 42]:
		_line([Vector2(x, 64), Vector2(x + 13, 49)], Color("b7faf4"), 5.)
	_line([Vector2(44, 92), Vector2(76, 92)], OUTLINE, 7.)
