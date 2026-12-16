extends VBoxContainer
## Used in the results carousel and the room's Last race page.
const UI := preload("res://client/ui/widgets.gd")
const Recap := preload("res://client/game/friendship.gd")
const Poster := preload("res://client/ui/friendship_print.gd")
const Transfer := preload("res://client/replay/transfer.gd")
var _report := {}
var _status := UI.label("", 16, false, UI.SUBTLE)
var _save := UI.button("Save PNG", _export, "Primary", 46)
var _transfer := Transfer.new()
var _busy := false


func _line(text: String, px: int, color: Color) -> Label:
	var label := UI.label(text, px, true, color)
	label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	return label


func populate(data: Dictionary) -> void:
	name = "Friendship"
	_report = data
	add_theme_constant_override("separation", 8)
	alignment = BoxContainer.ALIGNMENT_CENTER
	var body := UI.row(12)
	add_child(body)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(293, 232)
	card.add_theme_stylebox_override("panel", UI.shape(UI.INK, 21, 0, 14))
	body.add_child(card)
	var stack := UI.column(4)
	card.add_child(stack)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(UI.centered(_line("FRIENDSHIP LEFT", 17, UI.MINT)))
	stack.add_child(UI.centered(_line("%d%%" % data.friendship, 48, UI.PAPER)))
	var cells := UI.row(5)
	stack.add_child(cells)
	for i in 10:
		var dash := Panel.new()
		dash.custom_minimum_size = Vector2(19, 8)
		var tint := UI.HONEY if i < roundi(.1 * data.friendship) else Color("564a84")
		dash.add_theme_stylebox_override("panel", UI.shape(tint, 4))
		cells.add_child(dash)
	stack.add_child(UI.centered(_line(" ", 7, UI.PAPER)))
	stack.add_child(UI.centered(_line(Recap.money(data.damage), 23, UI.HONEY)))
	stack.add_child(UI.centered(_line("Fictional repairs", 16, UI.SOFT)))
	var columns := UI.row(9)
	body.add_child(UI.expand(columns))
	for side in 2:
		var col := UI.column(8)
		columns.add_child(UI.expand(col))
		for n in 3:
			var one: Array = data.awards[side + n * 2]
			var tile := PanelContainer.new()
			tile.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 14, 0, 10))
			col.add_child(tile)
			var box := UI.column(1)
			tile.add_child(box)
			box.add_child(_line(one[0], 16, UI.PURPLE))
			var row := UI.row(4)
			box.add_child(row)
			row.add_child(UI.expand(_line(one[1], 20, UI.INK)))
			row.add_child(UI.label(one[2], 18, true, UI.INK))
	var bar := UI.row(10)
	add_child(bar)
	_status.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var extra: String = "Best crew   %s   ·   %d%% in sync" % [data.crew, data.rating] if data.crew else "Based on contact and knockouts per start"
	_note("Friendship report    /    %d %s    ·    %s" % [data.races, "race" if data.races == 1 else "races", extra])
	bar.add_child(UI.expand(_status))
	_save.name = "ExportReport"
	_save.add_theme_font_size_override("font_size", 18)
	_save.disabled = not Transfer.can_pick() or DisplayServer.get_name() == "headless"
	_save.tooltip_text = "Save an image with display names and stats." if not _save.disabled else "Image export needs a file picker or browser downloads."
	bar.add_child(_save)
	_transfer.extension = "png"
	_transfer.description = "friendship report"
	_transfer.status.connect(_note)
	add_child(_transfer)


func _note(text: String) -> void:
	_status.text = text
	_status.tooltip_text = text


func picture() -> Image:
	if _busy or DisplayServer.get_name() == "headless":
		return null
	_busy = true
	var target := SubViewport.new()
	target.size = Poster.ART_SIZE
	target.disable_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(target)
	var art := Poster.new()
	art.report = _report
	art.size = Poster.ART_SIZE
	target.add_child(art)
	await RenderingServer.frame_post_draw
	var image := target.get_texture().get_image()
	target.queue_free()
	_busy = false
	return image


func _export() -> void:
	if _busy or _save.disabled:
		return
	var image := await picture()
	if not image or image.is_empty():
		_note("Could not render this report.")
		return
	var file := "Slimmy-Drift-Friends-" + Time.get_datetime_string_from_system().replace(":", "-") + ".png"
	_transfer.export_file(image.save_png_to_buffer(), file)
