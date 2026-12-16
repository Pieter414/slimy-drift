extends Control
## Print from structured results into a separate viewport. A PNG never
## captures other windows, a room code, chat or a private trophy screen.
const UI := preload("res://client/ui/widgets.gd")
const Recap := preload("res://client/game/friendship.gd")
const ART_SIZE := Vector2i(1500, 1000)
const PAPER := Color("fff8ec")
const NAVY := Color("201943")
const LILAC := Color("dbc9ff")
const GRAPE := Color("7444d7")
const SALMON := Color("ff6a81")
const LABELS := ["WIN", "BAM", "KPH", "AIR", "BEEP", "KO"]
var report := {}


func _box(at: Vector2, span: Vector2, ink: Color, radius := 25) -> void:
	draw_style_box(UI.shape(ink, radius), Rect2(at, span))


func _line(text: String, x: int, y: int, width: int, px: int, color: Color, right := false) -> void:
	var font := UI.STYLE.get_font("font", "Heading")
	var s := text
	while font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width and px > 23:
		px -= 1
	while font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width and s.length() > 2:
		s = s.left(s.length() - 2) + "…"
	draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _flag(x: int, y: int, count: int) -> void:
	for i in count:
		for k in 2:
			if (i + k) % 2 == 0:
				draw_rect(Rect2(x + 17 * i, y + 17 * k, 17, 17), UI.HONEY)


func _buddy(x: float, y: float, fill: Color, angle: float) -> void:
	draw_set_transform(Vector2(x, y), angle)
	for i in 2:
		var c := NAVY if i == 0 else fill
		var rim := 7 if i == 0 else 0
		draw_circle(Vector2.ZERO, 61 + rim, c, true, -1, true)
		for dx in [-44, 0, 44]:
			draw_circle(Vector2(dx, 31), 29 + rim, c, true, -1, true)
	for dx in [-20, 20]:
		draw_circle(Vector2(dx, -11), 16, PAPER, true, -1, true)
		draw_circle(Vector2(dx + signf(angle) * 3, -8), 10, NAVY, true, -1, true)
		draw_circle(Vector2(dx - 1, -12), 3, PAPER, true, -1, true)
	draw_arc(Vector2(0, 13), 11, 0, PI, 18, NAVY, 6, true)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if report.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), NAVY)
	draw_circle(Vector2(1428, 80), 300, Color("362665"), true, -1, true)
	draw_circle(Vector2(1430, 78), 220, Color("483180"), true, -1, true)
	for n in 16:
		var start := Vector2(1090 + posmod(n * 143, 410), 17 + posmod(n * 71, 187))
		draw_line(start, start + Vector2(6, 14).rotated(n * 1.3), [UI.MINT, UI.HONEY, SALMON][n % 3], 6.0, true)
	_flag(70, 59, 6)
	_line("SLIMMY DRIFT", 193, 90, 450, 36, UI.HONEY)
	_line("Friendship report", 65, 185, 1032, 87, PAPER)
	_buddy(1240, 131, UI.MINT, .14)
	_buddy(1373, 111, SALMON, -.17)
	_line("%d %s    /    Last stop   %s" % [report.races, "race" if report.races == 1 else "races", report.location], 72, 239, 1332, 32, LILAC)
	_box(Vector2(68, 283), Vector2(1364, 177), GRAPE, 34)
	_line("FRIENDSHIP REMAINING", 104, 333, 490, 30, PAPER)
	_line("%d%%" % report.friendship, 101, 420, 199, 72, UI.HONEY)
	for i in 10:
		_box(Vector2(322 + 32 * i, 372), Vector2(23, 43), UI.MINT if i < roundi(.1 * report.friendship) else Color("4b2898"), 7)
	_line("FICTIONAL REPAIR BILL", 684, 333, 703, 30, PAPER, true)
	_line(Recap.money(report.damage), 670, 416, 718, 59, UI.HONEY, true)
	for i in 6:
		var entry: Array = report.awards[i]
		var x := 68 + (i % 2) * 692
		var y := 488 + (i / 2) * 126
		_box(Vector2(x, y), Vector2(672, 110), PAPER, 21)
		_box(Vector2(x + 18, y + 18), Vector2(79, 74), [UI.HONEY, LILAC, UI.MINT][i % 3], 16)
		draw_string(UI.STYLE.get_font("font", "Heading"), Vector2(x + 18, y + 64), LABELS[i], HORIZONTAL_ALIGNMENT_CENTER, 79, 22, NAVY)
		_line(entry[0].to_upper(), x + 120, y + 43, 470, 25, GRAPE)
		_line(entry[1], x + 120, y + 84, 323, 36, NAVY)
		_line(entry[2], x + 449, y + 80, 196, 33, NAVY, true)
	_line("BEST CREW    %s   /   %d%% in sync" % [report.crew, report.rating] if report.crew else "Same time tomorrow?", 72, 934, 1120, 35, UI.MINT)
	_flag(1258, 904, 10)
