extends Button
## A single focus target for touch, keys and gamepad. The thumbnail and
## captions stay out of the hit path so dragging can scroll the list.
const UI := preload("res://client/ui/widgets.gd")
const Presets := preload("res://client/game/race_presets.gd")
var id: String
var _title := UI.label("", 20, true)
var _caption := UI.label("", 16)
var _star := TextureRect.new()


func build(item: Dictionary) -> void:
	id = item.id
	name = "Race" + str(get_index())
	custom_minimum_size.y = 74
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var row := UI.row(12)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 11
	row.offset_right = -11
	row.offset_top = 9
	row.offset_bottom = -9
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size.x = 84
	picture.texture = Presets.Data.preview(item.options.track)
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var words := UI.column(1)
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.expand(words))
	for label in [_title, _caption]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(label)
	_title.text = item.name
	_caption.text = item.difficulty + "  ·  " + Presets.Events.title(item.options.event)
	if item.options.rounds > 1:
		_caption.text += "  ·  GP × %d" % item.options.rounds
	if item.options.mode != "classic":
		_caption.text += "  ·  " + Presets.Crew.mode_name(item.options.mode)
	accessibility_name = item.name + ", " + _caption.text
	_star.texture = UI.icon("star_fill")
	_star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_star.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(_star)


func mark(selected: bool, starred: bool) -> void:
	var fill := UI.PURPLE if selected else UI.SOFT
	add_theme_stylebox_override("normal", UI.shape(fill, 14))
	add_theme_stylebox_override("hover", UI.shape(fill.lightened(.08), 14))
	add_theme_stylebox_override("pressed", UI.shape(fill.darkened(.08), 14))
	_title.add_theme_color_override("font_color", UI.PAPER if selected else UI.INK)
	_caption.add_theme_color_override("font_color", UI.MINT if selected else UI.SUBTLE)
	_star.modulate = UI.HONEY if selected else UI.PURPLE
	_star.visible = starred
