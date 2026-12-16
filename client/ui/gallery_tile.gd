extends Button
## A small canvas for the catalog. Car art comes from one transparent sprite
## sheet, so paging through a grid never creates nine vehicle worlds.
const UI := preload("res://client/ui/widgets.gd")
const STAR := preload("res://client/ui/art/symbols/star_fill.svg")
const CHECK := preload("res://client/ui/art/symbols/check.svg")
const ICON_BG := Color("26203d")
const TILE_BG := Color("ede8fa")
var key := ""
var pointer := false
var _art: Texture2D
var _title := ""
var _badge := ""
var _tone := Color.WHITE
var _car := false
var _favorite := false
var _selected := false
var _font := UI.STYLE.get_font("font", "Heading")
var _outline := UI.shape(Color.TRANSPARENT, 16, 3)
var _fill := UI.shape(TILE_BG, 15)
var _tag := UI.shape(ICON_BG, 7)


func _init(id: String, caption: String, artwork: Texture2D, car: bool, badge: String, tone: Color) -> void:
	key = id
	name = id if id.length() < 48 else id.sha256_text().left(16)
	_title = caption
	_art = artwork
	_badge = badge
	_tone = tone
	_car = car
	accessibility_name = caption + (", " + badge if badge else "")
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	flat = true
	_outline.draw_center = false
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		pointer = true
		set_deferred("pointer", false)


func mark(preview_id: String, saved: bool) -> void:
	_selected = preview_id == key
	_favorite = saved
	accessibility_description = ("Selected. " if _selected else "") + ("Favorite" if saved else "")
	queue_redraw()


func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var hovered := is_hovered() or is_pressed()
	var palette := _tone.lerp(Color.WHITE, .77) if _car else TILE_BG
	_fill.bg_color = UI.HONEY if _selected else (palette.lerp(UI.PURPLE, .13) if hovered else palette)
	draw_style_box(_fill, bounds)
	var picture := Rect2(7, 6, size.x - 14., size.y - 37.)
	if _car:
		# A faint diagonal stripe in the paint color links each thumbnail
		# to its swatch. The artwork itself is always the factory livery.
		var shift := size.x * .17
		var x := size.x * .55
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 0), Vector2(x + shift, 0),
			Vector2(x - shift, picture.end.y), Vector2(x - shift * 2., picture.end.y),
		]), Color(Color.WHITE, .37))
		if _badge:
			var inset := minf(19., picture.size.y * .2)
			picture.position.y += inset
			picture.size.y -= inset
		var scale_by := minf(picture.size.x / _art.get_width(), picture.size.y / _art.get_height())
		var pixels := (_art.get_size() * scale_by).round()
		draw_texture_rect(_art, Rect2((picture.get_center() - pixels * .5).round(), pixels), false)
	else:
		var src := _art.get_size()
		var crop := picture.size * minf(src.x / picture.size.x, src.y / picture.size.y)
		draw_texture_rect_region(_art, picture, Rect2((src - crop) * .5, crop))
	if _badge:
		var label_width := _font.get_string_size(_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var weight := UI.PAPER if _car else _tone
		draw_style_box(_tag, Rect2(8, 8, label_width + 16, 23))
		draw_string(_font, Vector2(16, 25), _badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, weight)
	if _favorite or _selected:
		var anchor := Vector2(size.x - 21., 21.)
		draw_circle(anchor, 14., ICON_BG, true, -1., true)
		draw_texture_rect(STAR if _favorite else CHECK, Rect2(anchor - Vector2(10., 10.), Vector2(20., 20.)), false,
			UI.HONEY if _favorite else UI.MINT)
	var pixels := 18
	while pixels > 13 and _font.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > size.x - 12.:
		pixels -= 1
	draw_string(_font, Vector2(6., size.y - 10.), _title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 12., pixels, UI.NIGHT)
	if _selected or has_focus() or hovered:
		_outline.border_color = Color("08778c") if has_focus() else (UI.NIGHT if _selected else UI.PURPLE)
		draw_style_box(_outline, bounds)
