extends HBoxContainer
## The receipt and animated podium share one tab even in a full Grand Prix.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _rows: Array
var _selected := 0
var _page := UI.column(4)
var _name: HBoxContainer
var _scene := Stage.new()


class Stage extends Control:
	var rows := []
	var clock := 0.0

	func _process(dt: float) -> void:
		if is_visible_in_tree():
			clock += dt
			queue_redraw()

	func _text(pos: Vector2, value: String, width: float, px: int, color: Color) -> void:
		var font := UI.STYLE.get_font("font", "Heading")
		if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			value = value.left(9) + "…"
		draw_string(font, pos - Vector2(width * .5, 0), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)

	func _draw() -> void:
		var span := size.x
		var base := size.y - 24.
		var rect := Rect2(Vector2.ZERO, size)
		draw_style_box(UI.shape(UI.INK, 18), rect)
		if rows.is_empty():
			_text(Vector2(span * .5, base * .5), "NO FINISHERS", span, 22, UI.HONEY)
			return
		for i in 46:
			var point := Vector2(fposmod(i * 173. + sin(i + clock) * 11., span - 30.) + 15.,
				fposmod(i * 109. + clock * (26 + i % 44), base - 15.) + 10.)
			var line := Vector2(3.0, 5.0).rotated(i + clock * 3.)
			draw_line(point, point + line, Data.PAINTS[i % Data.PAINTS.size()], 3., true)
		for i in rows.size():
			var seat: Dictionary = rows[i]
			var foot := Vector2(span * [.5, .18, .82][i], base - [100., 72., 53.][i])
			var tint: Color = [UI.HONEY, Color("bfc6ed"), Color("ff9964")][i]
			draw_style_box(UI.shape(tint, 9), Rect2(foot - Vector2(span * .149, 0), Vector2(span * .298, base - foot.y)))
			_text(foot + Vector2(0, 26), "#%d" % (i + 1), 80, 23, UI.INK)
			_text(foot + Vector2(0, 46), seat.name, span * .29, 16, UI.INK)
			if not i:
				_text(foot + Vector2(0, 77), Data.format_time(seat.time), span * .28, 18, UI.INK)
			var u := fposmod(clock * (1.5 if not i else .81) + i, 1.)
			var arc := 4. * u * (1. - u)
			var squish := minf(1., arc * 3.5)
			var at := foot - Vector2(0., 28. + [43., 21., 5.][i] * arc)
			draw_set_transform(at, sin(clock * 7. + i) * .11, Vector2(1.28 - squish * .21, .65 + squish * .31))
			var paint: Color = Data.PAINTS[seat.paint]
			for j in 2:
				var col := paint if j else Color("171532")
				var rim := 0. if j else 4.
				draw_circle(Vector2(0, -4), 28. + rim, col, true, -1, true)
				for x in [-21., 0., 21.]:
					draw_circle(Vector2(x, 12.), 14. + rim, col, true, -1, true)
			for signum in [-1., 1.]:
				var eye := Vector2(signum * 10., -6.)
				draw_circle(eye, 6., UI.PAPER, true, -1, true)
				draw_circle(eye + Vector2(signum, -1), 3.7, UI.INK, true, -1, true)
				if i == 2:
					draw_line(eye + Vector2(0., 3.), eye + Vector2(signum * 4., 17.), Color("56d4fa"), 4., true)
				var arm := Vector2(signum * 28., 9.)
				var hand := arm + Vector2(signum * (11. + 3. * arc), -29. + i * 18.)
				draw_line(arm, hand, paint, 7., true)
				draw_circle(hand, 6., paint, true, -1, true)
			if i == 2:
				draw_arc(Vector2(0, 13), 5., PI, TAU, 16, UI.INK, 3., true)
			else:
				draw_arc(Vector2(0, 3), 6., 0., PI, 16, UI.INK, 3., true)
			if i == 0:
				var crown := PackedVector2Array([Vector2(-15, -29), Vector2(-21, -48), Vector2(-8, -41),
					Vector2(0, -55), Vector2(10, -41), Vector2(21, -48), Vector2(15, -29)])
				draw_colored_polygon(crown, UI.HONEY)
				draw_circle(Vector2(0, -38), 3., Color("ec5775"))
			draw_set_transform(Vector2.ZERO)


func populate(claims: Array, mine: int) -> void:
	name = "Ceremony"
	_rows = claims
	_selected = maxi(0, claims.find_custom(func(row): return row.id == mine))
	add_theme_constant_override("separation", 14)
	_scene.rows = _rows.filter(func(row): return row.time > 0).slice(0, 3)
	_scene.custom_minimum_size.y = 286
	_scene.size_flags_stretch_ratio = 1.16
	add_child(UI.expand(_scene))
	var receipt := PanelContainer.new()
	receipt.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 17, 0, 12))
	add_child(UI.expand(receipt))
	var col := UI.column(4)
	receipt.add_child(col)
	_name = UI.arrows("", _change.bind(-1), _change.bind(1), 19)
	col.add_child(_name)
	col.add_child(_page)
	_change(0)


func _change(amount: int) -> void:
	_selected = posmod(_selected + amount, _rows.size())
	var claim: Dictionary = _rows[_selected]
	_name.get_node("Value").text = claim.name
	_name.get_node("Previous").disabled = _rows.size() == 1
	_name.get_node("Next").disabled = _rows.size() == 1
	UI.clear(_page)
	_page.add_child(UI.centered(UI.label("SLIMMY INSURANCE CO.", 20, true, UI.PURPLE)))
	_line("Rams   /   recoveries", "%d   /   %d" % [claim.hits, claim.recoveries])
	_line("Airborne   /   longest fall", "%d m   /   %d m" % [claim.air, claim.drop])
	_line("Most contact", _count(claim.opponent, claim.contacts))
	_line("Session rival", _count(claim.rival, claim.most))
	_line("Damage estimate", _price(claim.cost))
	var stamp := "CLAIM DENIED     ·     $0 PAID" if claim.cost else "NO CLAIM     ·     CLEAN SHEET"
	_page.add_child(UI.centered(UI.label(stamp, 18, true, Color("b5324e") if claim.cost else Color("177358"))))


func _count(who: String, count: int) -> String:
	return ("%s  × %d" % [who, count]) if count else who


func _price(cost: int) -> String:
	var amount := str(cost)
	for i in range(amount.length() - 3, 0, -3):
		amount = amount.insert(i, ",")
	return "$" + amount


func _line(title: String, value: String) -> void:
	var row := UI.row()
	row.add_child(UI.label(title, 17))
	var label := UI.label(value, 17, true)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(UI.expand(label))
	_page.add_child(row)
