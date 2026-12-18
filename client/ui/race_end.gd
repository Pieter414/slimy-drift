extends Control
## A short broadcast over the last track view. This clock is independent
## of the simulation, including fast finish, a paused menu and reconnects.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Board := preload("res://client/ui/finish_board.gd")
const MASCOT := preload("res://client/ui/art/mascot.svg")
const DURATION := 2.5
const CONFETTI := [UI.CORAL, UI.MINT, UI.HONEY, UI.PAPER, Color("bd98ff")]

var _age := 0.
var _headline := "RACE OVER!"
var _label := ""
var _result := ""
var _time := ""
var _counts := ""
var _personal := ""
var _next := ""
var _font := UI.STYLE.get_font("font", "Heading")
var _plate := UI.shape(UI.NIGHT, 26)
var _banner := UI.shape(UI.HONEY, 20, 6)
var _pill := UI.shape(UI.MINT, 10)
var _next_plate := UI.shape(Color(UI.NIGHT, .93), 18)
var _icon := UI.icon("trophy")
var _skip := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	mouse_filter = MOUSE_FILTER_STOP
	accessibility_live = AccessibilityServer.LIVE_POLITE


func present(frame: Dictionary, roster: Dictionary, me: Dictionary, course: String, extras: Dictionary) -> void:
	var count: int = frame.cars.size()
	var finished := 0
	var winner := {}
	for car in frame.cars:
		if car.finish_ms > 0:
			finished += 1
			if car.place == 1:
				winner = car
	var neutral: bool = me.id == 0 or extras.split
	var timed: bool = extras.event in Board.CLOCK_EVENTS and not extras.sudden_death
	var out := "DNF" if timed else "OUT"
	_counts = "%d / %d FINISHED" % [finished, count]
	if finished < count:
		_counts += "     ·     %d %s" % [count - finished, out]
	if not neutral:
		_personal = "YOU   #%d" % me.place if me.finish_ms > 0 else "YOU   " + out
		if me.finish_ms <= 0:
			_pill.bg_color = UI.CORAL
	if extras.outcome:
		_label = course.to_upper()
		_result = extras.outcome
	elif winner.is_empty():
		_label = course.to_upper()
		_result = "No finishers"
		_icon = UI.icon("flag")
	elif count == 1:
		_headline = "FINISHED!"
		_label = "CIRCUIT"
		_result = course
		_time = Data.format_time(winner.finish_ms)
		_personal = ""
	else:
		if not neutral and winner.id == me.id and not extras.has("story"):
			_headline = "YOU WIN!"
		_label = "FIRST PLACE"
		_result = Crew.display_names(roster.values(), true)[winner.id]
		if timed:
			_time = Data.format_time(winner.finish_ms)
	_next = "HIGHLIGHTS" if extras.auto_highlight else ("ROAD TRIP" if extras.get("story", {}) else "STANDINGS")
	accessibility_name = "  ".join([_headline, _label, _result, _time, _personal, _counts, _next])
	queue_redraw()


func advance(dt: float) -> bool:
	_age += dt
	queue_redraw()
	return _skip or _age >= DURATION


func _input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if (event.is_action_pressed("ui_accept") or event is InputEventScreenTouch
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A)):
		# A press during the cut must never become a click on Rematch.
		get_viewport().set_input_as_handled()
		_skip = _age >= .6


func _text(value: String, center: Vector2, width: float, px: int, ink: Color) -> void:
	var span := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var fitted := mini(px, floori(px * width / maxf(1., span)))
	draw_string(_font, (center + Vector2(-width * .5, fitted * .34)).round(), value,
		HORIZONTAL_ALIGNMENT_CENTER, width, fitted, ink)


func _draw() -> void:
	var safe := Profile.safe_insets(self)
	var area := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var center := Vector2(safe.x, safe.y) + area * .5
	var scale_factor := minf(1.15, minf(area.x / 720., area.y / 440.))
	var zoom := Vector2.ONE * scale_factor
	var still := Profile.reduced_motion
	var enter := 1. if still else smoothstep(0., .30, _age)
	var exit := smoothstep(DURATION - .23, DURATION, _age)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UI.NIGHT, .52 * smoothstep(0., .2, _age)))
	if not still:
		_confetti(center, zoom)
	var origin := center + Vector2(-area.x * (1. - enter), 0.)
	if not still:
		origin.y -= exit * 30. * scale_factor
	draw_set_transform(origin, -.045, zoom)
	draw_style_box(_plate, Rect2(-297, -58, 594, 187))
	draw_circle(Vector2(-239, 54), 24, Color("f79545"), true, -1., true)
	draw_circle(Vector2(-239, 51), 24, UI.HONEY, true, -1., true)
	draw_arc(Vector2(-239, 51), 20, PI, 1.48 * PI, 14, UI.PAPER, 2.5, true)
	draw_texture(_icon, Vector2(-252, 38), UI.INK)
	var timed := not _time.is_empty()
	var middle := -52. if timed else 20.
	var width := 294. if timed else 436.
	_text(_label, Vector2(middle, 33), width, 16, UI.MINT)
	_text(_result, Vector2(middle, 63), width, 32, UI.PAPER)
	if timed:
		_text(_time, Vector2(185, 53), 164, 30, UI.HONEY)
	draw_line(Vector2(-264, 87), Vector2(264, 87), Color(UI.PAPER, .19), 2.)
	if not _personal.is_empty():
		draw_style_box(_pill, Rect2(-258, 94, 134, 28))
		_text(_personal, Vector2(-191, 108), 124, 18, UI.INK)
	_text(_counts, Vector2(63 if _personal else 0, 108), 356., 19, UI.PAPER)
	# Bloop bounces up behind the chequered ribbon.
	var pop := 1. if still else smoothstep(.17, .49, _age)
	var bounce := 0. if still else sin(PI * pop) * 19. + sin(_age * 6.) * 3.
	draw_texture_rect(MASCOT, Rect2(-97, -96 - pop * 85. - bounce, 176, 101), false)
	draw_style_box(_banner, Rect2(-325, -103, 650, 115))
	for side in [-1, 1]:
		for row in 4:
			for col in 3:
				if (col + row) % 2 == 0:
					draw_rect(Rect2(side * (259 + col * 17) - 8, -79 + row * 17, 17, 17), UI.INK)
	_text(_headline, Vector2(0, -46), 454, 68, UI.INK)
	var next_y := 177. if still else lerpf(222., 177., smoothstep(.23, .49, _age))
	draw_set_transform(center + Vector2(0, scale_factor * next_y), 0., zoom)
	if not still and _age < .23:
		return
	draw_style_box(_next_plate, Rect2(-155, -22, 310, 48))
	_text("UP NEXT", Vector2(-82, -1), 91, 15, UI.MINT)
	_text(_next, Vector2(49, -1), 174, 19, UI.PAPER)
	if not still:
		draw_line(Vector2(-128, 17), Vector2(lerpf(-128., 128., clampf(_age / DURATION, 0., 1.)), 17), UI.MINT, 3.)
	if exit > 0.:
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(Vector2.ZERO, size), Color(UI.NIGHT, .96 * exit))


func _confetti(center: Vector2, zoom: Vector2) -> void:
	for i in 52:
		var t := _age - .26 - (i % 7) * .035
		if t <= 0.:
			continue
		var side := 1. if i % 2 else -1.
		var x := side * (254. + t * (82. + (i * 109) % 295))
		var y := 48. - t * (195. + (i * 179) % 440) + 315. * t * t
		draw_set_transform(center + Vector2(x, y) * zoom, i + t * side * 6., zoom)
		draw_rect(Rect2(-4, -10, 8, 20), CONFETTI[i % CONFETTI.size()])
