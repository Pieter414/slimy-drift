extends Node2D
## A shared-room driver's screen. Draw only the blindfold behind the real
## dashboard, so touch inputs, crew callouts and menus remain accessible.
const UI := preload("res://client/ui/widgets.gd")
const BG := Color("251d47")
const STRIPE := Color("30265a")
const BAND := Color("4a336d")
const HIGHLIGHT := Color("b9ffdc")
var relay := false
var hiding := false:
	set(value):
		if hiding != value:
			hiding = value
			queue_redraw()
var tunnel := false:
	set(value):
		if tunnel == value:
			return
		tunnel = value
		_visor.visible = value
		queue_redraw()
var _visor := ColorRect.new()
var _bounds := Vector2.ZERO
var _band := UI.shape(BAND, 10)
var _shadow := UI.shape(Color("191333"), 12)
var show_hint := true:
	set(value):
		if value != show_hint:
			show_hint = value
			queue_redraw()
var show_icon := true:
	set(value):
		if value != show_icon:
			show_icon = value
			queue_redraw()


func _init() -> void:
	name = "Blindfold"
	z_index = -1024
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	hide()
	_visor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visor.material = ShaderMaterial.new()
	_visor.material.shader = preload("res://client/ui/visor.gdshader")
	_visor.hide()
	add_child(_visor)


func layout(bounds: Vector2) -> void:
	_bounds = bounds
	_visor.size = bounds
	queue_redraw()


func _draw() -> void:
	if tunnel:
		return
	draw_rect(Rect2(Vector2.ZERO, _bounds), BG)
	for i in range(-int(_bounds.y), int(_bounds.x), 115):
		draw_line(Vector2(i, 0), Vector2(i + _bounds.y, _bounds.y), STRIPE, 48.0)
	var center := _bounds * Vector2(0.50, 0.48)
	if show_icon:
		_draw_driver(center - Vector2(0, 49))
	var font := UI.STYLE.get_font("font", "Heading")
	var line := center + Vector2(-220, 48)
	draw_string(font, line, "Relay the call" if relay else ("Eyes closed" if hiding else "Blind Driver"), HORIZONTAL_ALIGNMENT_CENTER, 440, 40, UI.HONEY)
	if show_hint:
		draw_string(font, line + Vector2(0, 38), "Pass the navigator’s call to the driver" if relay else ("Give them a head start" if hiding else "Listen to your crew!"), HORIZONTAL_ALIGNMENT_CENTER, 440, 23, UI.PAPER)


func _draw_driver(origin: Vector2) -> void:
	# A mint co-driver wearing a tied driving mask.
	draw_circle(origin + Vector2(0, 8), 46.0, Color("171333"), true, -1, true)
	draw_circle(origin, 46.0, UI.MINT, true, -1, true)
	draw_circle(origin + Vector2(-14, -24), 10.0, HIGHLIGHT, true, -1, true)
	draw_circle(origin + Vector2(2, -31), 4.0, HIGHLIGHT, true, -1, true)
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(36, -4), origin + Vector2(76, -24), origin + Vector2(67, 0),
		origin + Vector2(77, 20), origin + Vector2(39, 9),
	]), UI.PURPLE)
	var mask := Rect2(origin - Vector2(51, 15), Vector2(102, 31))
	draw_style_box(_shadow, mask.grow(3))
	draw_style_box(_band, mask)
	for side in [-1, 1]:
		var eye := origin + Vector2(side * 20, 0)
		draw_line(eye + Vector2(-5, -5), eye + Vector2(5, 5), UI.HONEY, 4.0, true)
		draw_line(eye + Vector2(-5, 5), eye + Vector2(5, -5), UI.HONEY, 4.0, true)
	draw_arc(origin + Vector2(0, 23), 8.0, 0, PI, 12, BG, 4.0, true)
