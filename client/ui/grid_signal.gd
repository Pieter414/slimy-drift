extends Node2D
## One light for each beat of the race countdown. Both single-view and
## split races read the simulation clock, including after a late join.
const UI := preload("res://client/ui/widgets.gd")
const DARK := Color("19122def")
const SHOW_GO := 850
var _font := UI.STYLE.get_font("font", "Heading")
var _beat := -1
var _lights := 3
var _pod := UI.shape(DARK, 25, 3)


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_pod.border_color = UI.PAPER
	hide()


func sync(at: Vector2, frame: Dictionary, allowed: bool, factor := 1.) -> void:
	var tick_ms: int = frame.get("time_ms", 0)
	var countdown: bool = frame.get("phase") == "countdown"
	var go: bool = frame.get("phase") == "racing" and tick_ms < SHOW_GO
	if not allowed or not (countdown or go):
		hide()
		return
	var lights := int(frame.get("countdown", 3))
	var next := clampi(ceili(-tick_ms / 1000.), 1, lights) if countdown else 0
	if next != _beat or lights != _lights:
		_beat = next
		_lights = lights
		queue_redraw()
	position = at.round()
	var elapsed := tick_ms + _beat * 1000
	var easing := 0. if Profile.reduced_motion else 1. - smoothstep(0., 170., float(elapsed))
	scale = Vector2.ONE * factor * (1. + .1 * easing)
	modulate.a = 1. if not go or Profile.reduced_motion else 1. - smoothstep(620., SHOW_GO, float(tick_ms))
	show()


func _draw() -> void:
	if _beat < 0:
		return
	var color := UI.MINT if not _beat else UI.HONEY
	for side in [-1., 1.]:
		for i in 3:
			var center := Vector2((76. + 13. * i) * side, 0)
			var leg := Vector2(5., -16.)
			draw_line(center - leg, center + leg, DARK, 11., true)
			draw_line(center - leg, center + leg, UI.PAPER if i == 1 else color, 7., true)
	draw_style_box(_pod, Rect2(-67, -61, 134, 122))
	var text := str(_beat) if _beat else "GO!"
	draw_string(_font, Vector2(-66, 35 if _beat else 29), text, HORIZONTAL_ALIGNMENT_CENTER, 132, 80 if _beat else 53, color)
	for i in _lights:
		var light := Vector2((i - _lights / 2) * (23 if _lights == 5 else 28), -38)
		var bulb := UI.MINT if not _beat else (UI.CORAL if i <= _lights - _beat else Color("584b72"))
		draw_circle(light, 8, bulb, true, -1., true)
		if not _beat or i <= _lights - _beat:
			draw_circle(light + Vector2(-2, -3), 2.2, Color(UI.PAPER, .8), true, -1., true)
