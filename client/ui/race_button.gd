extends Button
## Large menu choices share one silhouette, with a secondary line for
## newcomers. Focus is a double outline and never relies on color alone.
const UI := preload("res://client/ui/widgets.gd")
const LARGE := ["flag", "online", "studio", "replay", "workshop"]
var _title: String
var _subtitle: String
var _glyph: Texture2D
var _accent: Color
var _title_size: int
var _frame: StyleBoxFlat
var _face: StyleBoxFlat
var _open: Texture2D
var _offset := 0.
var _selected := false
var _xp := -1.
var _level := 1


func _init(id: String, label: String, caption: String, glyph: String, hue: Color,
		height: float, action: Callable, pixels: int = 28) -> void:
	name = id
	_title = label
	_title_size = pixels
	_subtitle = caption
	if glyph in LARGE:
		var art := AtlasTexture.new()
		art.atlas = preload("res://client/ui/art/callouts.svg")
		art.region = Rect2(78 * LARGE.find(glyph), 0, 78, 78)
		_glyph = art
	else:
		_glyph = UI.icon(glyph)
	_accent = hue
	accessibility_name = label + (", " + caption if caption else "")
	custom_minimum_size.y = height
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pressed.connect(action)
	flat = true
	var empty := StyleBoxEmpty.new()
	for key in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(key, empty)
	_frame = UI.shape(UI.NIGHT, 20)
	_face = UI.shape(_accent, 16)
	_open = UI.icon("arrow")
	set_process(false)
	for sig: Signal in [focus_entered,focus_exited,mouse_entered,mouse_exited,button_up,button_down]:
		sig.connect(_hover)


func show_xp(level: int, progress: float) -> void:
	_xp = clampf(progress, 0., 1.)
	_level = level


func _hover() -> void:
	_selected = has_focus() or is_hovered()
	set_process(not Profile.reduced_motion)
	if Profile.reduced_motion:
		_offset = 0.
	queue_redraw()


func _process(delta: float) -> void:
	var goal := 1. if _selected and not Profile.reduced_motion else 0.
	_offset = move_toward(_offset, goal, delta*8.)
	if _offset == goal:
		set_process(false)
	queue_redraw()


func _line(value: String, origin: Vector2, px: int, width: float, color: Color, heavy: bool) -> void:
	var font := UI.STYLE.get_font("font", "Heading") if heavy else UI.STYLE.default_font
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var fit := mini(px, floori(px * width / maxf(1., w)))
	draw_string(font, origin.round(), value, HORIZONTAL_ALIGNMENT_LEFT, width, fit, color)


func _draw() -> void:
	var down := button_pressed
	var main := _accent == UI.HONEY
	var dark := _accent in [UI.PURPLE, UI.NIGHT]
	var fg := UI.PAPER if dark else UI.INK
	var sub := Color("e7dfff") if dark else Color("524067")
	var tall := size.y > 80.
	var shrink := size.x < 240
	var rect := Rect2(Vector2(0, -_offset * 3.),size - Vector2(0, 4))
	if down:
		rect.position.y += 4.
	var mid := rect.get_center().y
	var edge := 4. if tall else 3.
	var base := rect
	base.position.y += 4. if tall else 3.
	if has_focus():
		_frame.bg_color = UI.MINT
		draw_style_box(_frame, rect.grow(6))
	_frame.bg_color = UI.NIGHT
	draw_style_box(_frame, base)
	draw_style_box(_frame, rect)
	_face.bg_color = _accent.lightened(.09 if _selected else 0.).darkened(.12 if down else 0.)
	_face.set_corner_radius_all(15)
	draw_style_box(_face, rect.grow(-edge))
	var side := (44. if main else 39.) if tall else (26. if shrink else 30.)
	var start := (23. if tall else 16.)
	var ink := UI.MINT if dark else (UI.INK if main else UI.PURPLE)
	draw_texture_rect(_glyph, Rect2(Vector2(start,mid-.5*side), Vector2.ONE*side), false, ink)
	var x := start + side + (20. if tall else 10.)
	if _xp >= 0.:
		var span := size.x - x - 65.
		_line(_title, Vector2(x,mid+1),20,span,fg,true)
		draw_rect(Rect2(x,mid+9,span,5.),Color("514772"))
		draw_rect(Rect2(x,mid+9,span*_xp,5.),UI.MINT)
		_line("Lv %s" % _level,Vector2(size.x-55,mid+6),16,47,UI.HONEY,true)
		return
	if tall:
		var check := 12 if main else 10
		for col in 5:
			for row in 4:
				if (col+row)%2 == 0:
					var at := Vector2(size.x - (6-col)*check + (3-row)*1.8,mid + (row-2.)*check)
					draw_rect(Rect2(at,Vector2.ONE*check), Color(fg,.079))
		if main:
			draw_line(Vector2(18,rect.position.y+8),Vector2(size.x-21,rect.position.y+8),Color(1.,1.,1.,.53),2.7,true)
	if not shrink:
		draw_texture_rect(_open, Rect2(size.x - 45. + _offset*5.,mid-13.,26.,26.),false,fg)
	var width := size.x - x - (12. if shrink else 50.)
	var baseline := mid + _title_size*.34
	if not _subtitle.is_empty():
		baseline -= 12.
		_line(_subtitle, Vector2(x,mid + (24. if tall else 20.)),17,width,sub,false)
	_line(_title, Vector2(x,baseline),_title_size,width,fg,true)
