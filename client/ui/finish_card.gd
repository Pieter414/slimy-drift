extends Control
## One short finish cue per lens, including each local split-screen seat.
const Roll := preload("res://client/driving/finish_roll.gd")
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const FLAG := preload("res://client/ui/art/symbols/flag.svg")
var _font := UI.STYLE.get_font("font", "Heading")
var _plate := UI.shape(Color(UI.NIGHT, .96), 20)
var _place := UI.shape(UI.HONEY, 14)
var _age := 0.
var _title := ""
var _time := ""
var _rank := ""
var _fade: Tween
var active := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	hide()


func follow(roll: Roll, target: Dictionary, title: String, single: bool) -> void:
	if not roll or roll.age >= Roll.HOLD:
		if active:
			active = false
			_fade = create_tween()
			_fade.tween_property(self, "modulate:a", 0., .23)
			_fade.tween_callback(hide)
		return
	if not active:
		if _fade:
			_fade.kill()
		active = true
		show()
	_age = roll.age
	_title = title
	_rank = "" if single else "#%d" % target.place
	_time = Data.format_time(target.finish_ms)
	_place.bg_color = UI.HONEY if target.place == 1 else UI.MINT
	modulate.a = smoothstep(0., .14, _age)
	queue_redraw()


func _text(value: String, center: Vector2, width: float, pixels: int, ink: Color) -> void:
	var span := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var fitted := mini(pixels, floori(pixels * width / maxf(1., span)))
	draw_string(_font, (center + Vector2(-width * .5, fitted * .34)).round(), value,
		HORIZONTAL_ALIGNMENT_CENTER, width, fitted, ink)


func _draw() -> void:
	# A short dip covers the cut to a spectator several bends away. With
	# reduced motion keep both the badge and the chase lens steady.
	var fade := smoothstep(Roll.HOLD - .24, Roll.HOLD, _age)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UI.NIGHT, fade * .94))
	var safe := Profile.safe_insets(self)
	var scale_factor := clampf(minf(size.x / 800., size.y / 570.), .57, 1.)
	var top := safe.y + 18. * scale_factor
	if not Profile.reduced_motion:
		top += (smoothstep(0., .26, _age) - 1.) * 24.
	draw_set_transform(Vector2((size.x + safe.x - safe.z) * .5, top), 0., Vector2.ONE * scale_factor)
	draw_style_box(_plate, Rect2(-178, 0, 356, 104))
	draw_style_box(_place, Rect2(-168, 10, 94, 84))
	if _rank.is_empty():
		draw_texture_rect(FLAG, Rect2(-149, 24, 56, 56), false, UI.INK)
	else:
		_text(_rank, Vector2(-121, 51), 82, 45, UI.INK)
	_text(_title, Vector2(32, 29), 184, 21, _place.bg_color)
	_text(_time, Vector2(32, 65), 190, 34, UI.PAPER)
	for y in 6:
		for x in 3:
			if (x + y) % 2 == 0:
				draw_rect(Rect2(136 + x * 10, 22 + y * 10, 10, 10), UI.PAPER)
