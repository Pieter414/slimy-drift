extends Control
## The same illustrated landmark appears on the island and the passport stamp.
const UI := preload("res://client/ui/widgets.gd")
const SHADE := Color("473d78")
const WARM := Color("f05c58")
const TANGERINE := Color("ff9b36")
const BLUE := Color("377fca")
var chapter := 0


func _init(index: int) -> void:
	chapter = index
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var factor := minf(size.x, size.y) / 100.
	if factor <= 0.:
		return
	draw_set_transform(size * .5 - Vector2.ONE * factor * 50., 0., Vector2.ONE * factor)
	match chapter:
		0: _light()
		1: _gate()
		2: _tower()
		3: _bus()
		4: _volcano()
		5: _egg()
		6: _planet()
		7: _temple()


func _fill(vertices: PackedVector2Array, tone: Color, border := false) -> void:
	draw_colored_polygon(vertices, tone)
	if border:
		vertices.append(vertices[0])
		draw_polyline(vertices, UI.INK, 3., true)


func _light() -> void:
	_fill([Vector2(30, 92), Vector2(40, 33), Vector2(60, 33), Vector2(70, 92)], UI.PAPER, true)
	for y in [42, 69]:
		var w := 10. + float(y - 33) / 6.
		_fill([Vector2(50 - w, y), Vector2(50 + w, y), Vector2(52 + w, y + 14), Vector2(48 - w, y + 14)], WARM)
	draw_rect(Rect2(39, 18, 22, 18), UI.HONEY)
	draw_rect(Rect2(39, 18, 22, 18), UI.INK, false, 4.)
	draw_line(Vector2(29, 36), Vector2(71, 36), UI.INK, 6.)
	draw_line(Vector2(50, 36), Vector2(50, 16), UI.INK, 3.)
	_fill([Vector2(31, 19), Vector2(50, 6), Vector2(69, 19)], WARM, true)
	draw_line(Vector2(17, 29), Vector2(31, 27), UI.PAPER, 4., true)
	draw_line(Vector2(83, 29), Vector2(69, 27), UI.PAPER, 4., true)
	draw_rect(Rect2(46, 79, 8, 14), UI.INK)
	draw_rect(Rect2(23, 91, 54, 5), UI.INK)


func _gate() -> void:
	for x in [26, 74]:
		draw_line(Vector2(x, 23), Vector2(x, 90), UI.INK, 18.)
		draw_line(Vector2(x, 23), Vector2(x, 77), WARM, 12.)
		draw_rect(Rect2(x - 11, 87, 22, 6), UI.INK)
	draw_rect(Rect2(12, 38, 76, 13), UI.INK)
	draw_rect(Rect2(15, 41, 70, 7), WARM)
	draw_rect(Rect2(43, 23, 14, 21), UI.INK)
	draw_rect(Rect2(46, 26, 8, 15), UI.HONEY)
	_fill([Vector2(5, 7), Vector2(25, 13), Vector2(75, 13), Vector2(95, 7),
		Vector2(84, 25), Vector2(16, 25)], UI.INK)
	draw_rect(Rect2(19, 20, 62, 6), WARM)


func _tower() -> void:
	_fill([Vector2(10, 94), Vector2(31, 60), Vector2(45, 12), Vector2(55, 12),
		Vector2(69, 60), Vector2(90, 94), Vector2(70, 94), Vector2(60, 76),
		Vector2(40, 76), Vector2(30, 94)], Color("de8776"), true)
	for y in [40, 61]:
		var width := 19 if y == 40 else 29
		draw_rect(Rect2(50 - width, y, 2 * width, 8), UI.INK)
	draw_line(Vector2(50, 2), Vector2(50, 38), UI.INK, 4.)
	draw_line(Vector2(39, 48), Vector2(63, 61), UI.INK, 3., true)
	draw_line(Vector2(61, 48), Vector2(37, 61), UI.INK, 3., true)


func _bus() -> void:
	for x in [20, 65]:
		draw_style_box(UI.shape(UI.INK, 5), Rect2(x, 78, 15, 16))
	draw_style_box(UI.shape(BLUE, 16, 4), Rect2(13, 7, 74, 78))
	draw_rect(Rect2(3, 29, 11, 22), UI.INK)
	draw_rect(Rect2(86, 29, 11, 22), UI.INK)
	draw_style_box(UI.shape(UI.INK, 6), Rect2(19, 23, 62, 34))
	draw_line(Vector2(35, 48), Vector2(47, 31), UI.MINT, 5., true)
	draw_line(Vector2(47, 48), Vector2(59, 31), UI.MINT, 5., true)
	draw_rect(Rect2(35, 14, 30, 5), UI.HONEY)
	draw_rect(Rect2(17, 60, 66, 5), UI.PAPER)
	for x in [29, 71]:
		draw_circle(Vector2(x, 73), 6., UI.HONEY, true, -1., true)


func _volcano() -> void:
	_fill([Vector2(4, 89), Vector2(33, 36), Vector2(65, 36), Vector2(96, 89)], SHADE, true)
	_fill([Vector2(53, 37), Vector2(42, 88), Vector2(93, 88), Vector2(64, 37)], UI.INK)
	_fill([Vector2(17, 65), Vector2(33, 36), Vector2(65, 36), Vector2(84, 69),
		Vector2(64, 54), Vector2(60, 68), Vector2(48, 48), Vector2(35, 60), Vector2(33, 50)], TANGERINE)
	for x in [22, 50, 78]:
		draw_line(Vector2(50 + (x - 50) * .33, 25), Vector2(x, 8), WARM, 6., true)


func _egg() -> void:
	var body := PackedVector2Array()
	for i in 35:
		var offset := Vector2.from_angle(i * TAU / 35.)
		body.append(Vector2(50, 50) + offset * Vector2(33 + offset.y * 6., 43))
	_fill(body, UI.PAPER, true)
	for pos: Vector2 in [Vector2(41, 29), Vector2(66, 39), Vector2(33, 57), Vector2(62, 72)]:
		draw_circle(pos, 10 if pos.y > 40 else 7, Color("28b790"), true, -1., true)
	draw_polyline([Vector2(56, 7), Vector2(48, 27), Vector2(56, 37), Vector2(47, 51)], UI.INK, 4., true)


func _planet() -> void:
	var center := Vector2(50, 49)
	draw_circle(center, 35., UI.INK, true, -1., true)
	draw_circle(center, 31., UI.HONEY, true, -1., true)
	draw_circle(Vector2(35, 43), 6., TANGERINE)
	draw_circle(Vector2(58, 66), 8., TANGERINE)
	draw_line(Vector2(5, 75), Vector2(95, 22), UI.INK, 14., true)
	draw_line(Vector2(6, 74), Vector2(94, 23), UI.CORAL, 7., true)
	draw_circle(Vector2(82, 84), 6., UI.MINT, true, -1., true)


func _temple() -> void:
	draw_rect(Rect2(30, 25, 40, 64), WARM)
	draw_rect(Rect2(40, 69, 20, 20), UI.INK)
	draw_line(Vector2(50, 4), Vector2(50, 16), UI.INK, 5.)
	for tier in 3:
		var y := 10 + tier * 20
		var w := 31 + tier * 6
		_fill([Vector2(50 - w, y + 17), Vector2(33, y + 10), Vector2(46, y),
			Vector2(54, y), Vector2(67, y + 10), Vector2(50 + w, y + 17)], UI.INK)
		draw_line(Vector2(50 - w, y + 17), Vector2(50 + w, y + 17), UI.HONEY, 4.)
	draw_rect(Rect2(20, 86, 60, 8), SHADE)
