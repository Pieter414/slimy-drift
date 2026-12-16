extends Control
## The results panel calls this only with an ordered copy of the finishers.
## Every pose is a function of the podium clock. No simulation or RNG state.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const EDGE := Color("171532")
const WATER := Color("59d9fc")
const TINTS := [UI.HONEY, Color("bfc6ed"), Color("ff9964")]
const PODIUM := [100.0, 72.0, 53.0]
const JUMP := [36.0, 19.0, 8.0]
const X := [.5, .18, .82]

var rows := []
var clock := 0.0
@onready var _profile := get_node("/root/Profile")
var _background := UI.shape(UI.INK, 18)
var _plinths := [UI.shape(TINTS[0], 9), UI.shape(TINTS[1], 9), UI.shape(TINTS[2], 9)]
var _font := UI.STYLE.get_font("font", "Heading")
var _labels := {}
var _crown := PackedVector2Array([Vector2(-15, -29), Vector2(-21, -48), Vector2(-8, -41),
	Vector2(0, -55), Vector2(10, -41), Vector2(21, -48), Vector2(15, -29)])
var _cup := PackedVector2Array([Vector2(-11, -24), Vector2(11, -24), Vector2(7, -11),
	Vector2(0, -7), Vector2(-7, -11)])


func _process(dt: float) -> void:
	if is_visible_in_tree() and not rows.is_empty():
		clock += dt
		queue_redraw()


func _text(pos: Vector2, value: String, width: float, px: int, color: Color) -> void:
	# Names and ranks stay still as the cars bounce. Fit long names
	# again only when the window changes size.
	if value not in _labels or _labels[value].width != width:
		var caption := value
		while px > 14 and _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		if _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			caption = caption.left(9) + "…"
			while caption.length() > 2 and _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
				caption = caption.left(-2) + "…"
		_labels[value] = {"text": caption, "size_px": px, "width": width}
	var label: Dictionary = _labels[value]
	draw_string(_font, pos - Vector2(width * .5, 0), label.text, HORIZONTAL_ALIGNMENT_CENTER, width, label.size_px, color)


func _draw() -> void:
	if size.x < 60. or size.y < 80.:
		return
	draw_style_box(_background, Rect2(Vector2.ZERO, size))
	if rows.is_empty():
		_text(size * .5, "NO FINISHERS", size.x, 22, UI.HONEY)
		return
	var base := size.y - 24.
	_confetti(base)
	var zoom := clampf(size.x / 405., .5, 1.)
	for i in rows.size():
		var seat: Dictionary = rows[i]
		var paint: Color = Data.PAINTS[seat.paint]
		var foot := Vector2(size.x * X[i], base - PODIUM[i])
		draw_style_box(_plinths[i], Rect2(foot - Vector2(size.x * .149, 0), Vector2(size.x * .298, PODIUM[i])))
		_text(foot + Vector2(0, 28), "#%d" % (i + 1), 80, 23, UI.INK)
		_text(foot + Vector2(0, 46), seat.name, size.x * .28, 16, UI.INK)
		if not i:
			_text(foot + Vector2(0, 77), Data.format_time(seat.time), size.x * .28, 18, UI.INK)

		# A soft roof landing rocks the suspension and squashes the slime.
		var u := fposmod(clock * (1.5 if not i else .81) + i * .30, 1.)
		var arc := 4. * u * (1. - u)
		var land := 1. - smoothstep(.0, .32, arc)
		draw_set_transform(foot, 0., Vector2.ONE * zoom)
		_car(paint, land, i)
		var pos := foot - Vector2(0., 51. + JUMP[i] * arc - 4. * land) * zoom
		draw_set_transform(pos, sin(clock * 7. + i) * .09, Vector2(1. + land * .21, .95 - land * .26) * zoom)
		_slime(paint, arc, i)
		draw_set_transform(Vector2.ZERO)


func _confetti(base: float) -> void:
	if not _profile.effects:
		return
	for i in 46:
		var point := Vector2(fposmod(i * 173. + sin(i + clock) * 11., size.x - 30.) + 15.,
			fposmod(i * 109. + clock * (26 + i % 44), base - 15.) + 10.)
		var line := Vector2(3., 5.).rotated(i + clock * 3.)
		draw_line(point, point + line, Data.PAINTS[i % Data.PAINTS.size()], 3., true)
	# Twin bursts arc down on alternate beats, behind the two runners-up.
	for side in [-1., 1.]:
		var phase := fposmod(clock * .73 + side * .25, 1.)
		var center := Vector2(size.x * (.5 + side * .32), (base - 124.) * .39)
		var radius := 32. * (1. - (1. - phase) ** 2)
		for ray in 9:
			var direction := Vector2.RIGHT.rotated(ray * TAU / 9 + side * .12)
			var at := center + Vector2(0., 29. * phase * phase) + direction * radius
			var color := Color(UI.MINT if ray % 2 else UI.HONEY, 1. - phase)
			draw_line(at - direction * (2. + 6. * sin(phase * PI)), at, color, 2.8, true)


func _car(paint: Color, land: float, rank: int) -> void:
	# A little matching pit car with a springy roof, lamps and a center stripe.
	var y := -19. + 3. * land
	var body := paint.lightened(.15)
	for side in [-1., 1.]:
		var x: float = 27. * side
		draw_rect(Rect2(x - 7., -12., 14., 16.), EDGE)
		draw_line(Vector2(x, -4.), Vector2(x, 1.), Color("464162"), 3.)
		draw_line(Vector2(x, y + 1.), Vector2(15. * side, y - 14.), EDGE, 11., true)
		draw_line(Vector2(x, y + 1.), Vector2(15. * side, y - 14.), body, 5., true)
		draw_line(Vector2(29. * side, y - 3.), Vector2(34. * side, y - 3.), paint, 5., true)
	draw_rect(Rect2(-16., y - 17., 32., 15.), EDGE)
	draw_rect(Rect2(-16., y - 14., 32., 12.), Color("715fa0"))
	draw_line(Vector2(-12., y - 6.), Vector2(-7., y - 11.), Color("acdbff"), 3., true)
	draw_rect(Rect2(-36., y - 4., 72., 17.), EDGE)
	draw_rect(Rect2(-33., y - 1., 66., 11.), body)
	for x in [-25., 25.]:
		draw_circle(Vector2(x, y + 4.), 4.3, UI.HONEY if land > .4 else UI.PAPER, true, -1, true)
	draw_rect(Rect2(-4., y - 1., 8., 6.), TINTS[rank])
	draw_line(Vector2(-12., y + 7.), Vector2(12., y + 7.), EDGE, 5., true)


func _slime(paint: Color, arc: float, rank: int) -> void:
	for j in 2:
		var col := paint if j else EDGE
		var rim := 0. if j else 3.5
		draw_circle(Vector2(0, -4), 28. + rim, col, true, -1, true)
		for x in [-21., 0., 21.]:
			draw_circle(Vector2(x, 12.), 14. + rim, col, true, -1, true)
	draw_arc(Vector2(0, -4), 22., 3.74, 4.27, 9, Color(1., 1., 1., .53), 4., true)
	var blink := fposmod(clock + rank * .77, 3.7) > 3.58
	for side in [-1., 1.]:
		var eye := Vector2(side * 10., -6.)
		if blink:
			draw_line(eye - Vector2(4., 0.), eye + Vector2(4., 0.), EDGE, 3.5, true)
		else:
			draw_circle(eye, 6., UI.PAPER, true, -1, true)
			draw_circle(eye + Vector2(side if not rank else (1. if rank == 1 else -1.), -1.), 3.7, UI.INK, true, -1, true)
		if rank == 2:
			var drop := fposmod(clock * 1.8 + side * .3, 1.)
			var stream := eye + Vector2(side * 4., 17.)
			draw_line(eye + Vector2(0., 3.), stream, WATER, 4., true)
			draw_circle(stream + Vector2(side * 3., 16.) * drop, 3.5 * (1. - drop), WATER, true, -1, true)
		var arm := Vector2(side * 26., 9.)
		var hand := arm + Vector2(side * (11. + 3. * arc), -24. + rank * 14. + sin(clock * 9. + side) * 4.)
		if not rank and side > 0:
			_trophy(hand, arc)
		elif rank == 1 and side < 0:
			_flag(hand)
		draw_line(arm, hand, paint, 7., true)
		draw_circle(hand, 6., paint, true, -1, true)
	if rank == 2:
		draw_arc(Vector2(0, 13), 5., PI, TAU, 16, UI.INK, 3., true)
	else:
		draw_arc(Vector2(0, 3), 6., 0., PI, 16, UI.INK, 3., true)
	if not rank:
		draw_colored_polygon(_crown, UI.HONEY)
		draw_line(Vector2(-14., -30.), Vector2(14., -30.), Color("fa9a43"), 5., true)
		draw_circle(Vector2(0, -38), 4., Color("ec5775"), true, -1, true)
		var glint := 6. * maxf(0., cos(clock * 6.)) ** 4
		draw_line(Vector2(-19., -44. - glint), Vector2(-19., -44. + glint), UI.PAPER, 2.4, true)
		draw_line(Vector2(-19. - glint, -44.), Vector2(-19. + glint, -44.), UI.PAPER, 2.4, true)


func _trophy(hand: Vector2, arc: float) -> void:
	# Toss and catch the cup at the apex of each jump.
	var lift := hand - Vector2(0, 4. + 12. * arc * arc)
	for side in [-1., 1.]:
		draw_circle(lift + Vector2(side * 10., -17.), 5., UI.HONEY, false, 2.5, true)
	draw_line(lift, lift - Vector2(0, 10.), UI.HONEY, 4., true)
	draw_colored_polygon(Transform2D(0., lift) * _cup, UI.HONEY)
	draw_line(lift + Vector2(-7., -20.), lift + Vector2(-5., -14.), UI.PAPER, 2.6, true)
	draw_line(lift - Vector2(7., 0.), lift + Vector2(7., 0.), Color("f89036"), 5., true)


func _flag(hand: Vector2) -> void:
	var top := hand - Vector2(7. + 4. * sin(clock * 5.), 36.)
	draw_line(hand, top, UI.PAPER, 3., true)
	for x in 4:
		var wave := sin(clock * 9. + x * .94) * 1.7
		for y in 3:
			var col := UI.PAPER if (x + y) % 2 else EDGE
			draw_rect(Rect2(top + Vector2(-x * 5., y * 5. + wave), Vector2(5., 5.)), col)
