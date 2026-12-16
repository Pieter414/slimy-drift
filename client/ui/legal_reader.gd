extends "res://client/ui/room_page.gd"
## The two bundled notices use the same paragraphs and headings as GitHub.
## Reading them never requires a connection. Only an explicit link opens a browser.
const FILES := {"PrivacyPolicy": "res://PRIVACY.md", "Terms": "res://TERMS.md"}
var document := "PrivacyPolicy"
var _scroll := ScrollContainer.new()
var _text := UI.column(15)
var _progress := ProgressBar.new()


func _build() -> void:
	name = document
	close_button.text = "Back"
	_scroll.name = "Notice"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_right", 18)
	inset.add_theme_constant_override("margin_left", 8)
	inset.add_theme_constant_override("margin_bottom", 6)
	inset.add_child(_text)
	_scroll.add_child(UI.expand(inset))
	var file := FileAccess.get_file_as_string(FILES[document])
	var parts := file.replace("\r", "").strip_edges().split("\n\n", false)
	heading.text = parts[0].trim_prefix("# Slimmy Drift ")
	detail.text = parts[1]
	for i in range(2, parts.size()):
		var part := parts[i].replace("\n", " ")
		if part.begins_with("[") and part.contains("](https://") and part.ends_with(")"):
			var link := part.trim_prefix("[").trim_suffix(")").split("](", false, 1)
			var button := UI.button("Open " + link[0] + " privacy notice", OS.shell_open.bind(link[1]), "Quiet", 48)
			button.tooltip_text = link[1]
			_text.add_child(button)
			continue
		var section := part.begins_with("## ")
		var paragraph := UI.label(part.trim_prefix("## "), 23 if section else 19, section,
			UI.PURPLE if section else UI.INK)
		paragraph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		paragraph.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		_text.add_child(paragraph)
	var footer := UI.row(16)
	var up := UI.button("Page up", gamepad_cycle.bind(-1), "Quiet", 48)
	var down := UI.button("Page down", gamepad_cycle.bind(1), "Primary", 48)
	up.name = "PageUp"
	down.name = "PageDown"
	_progress.show_percentage = false
	_progress.accessibility_name = "Reading progress"
	_progress.custom_minimum_size.y = 10
	_progress.size_flags_vertical = SIZE_SHRINK_CENTER
	_progress.add_theme_stylebox_override("background", UI.shape(UI.SOFT, 5))
	_progress.add_theme_stylebox_override("fill", UI.shape(UI.PURPLE, 5))
	footer.add_child(up)
	footer.add_child(UI.expand(_progress))
	footer.add_child(down)
	content.add_child(footer)
	var bar := _scroll.get_v_scroll_bar()
	bar.changed.connect(_update_progress)
	bar.value_changed.connect(func(_value): _update_progress())
	# Keep fixed controls reachable without tabbing through offscreen links.
	close_button.focus_neighbor_bottom = close_button.get_path_to(down)
	up.focus_neighbor_top = up.get_path_to(close_button)


func _fit_to_screen() -> void:
	if not is_inside_tree():
		return
	var safe: Vector4 = get_node("/root/Profile").safe_insets(self)
	_sheet.custom_minimum_size.y = clampf(size.y - safe.y - safe.w - 32.0, 468.0, 766.0)
	super()


func _update_progress() -> void:
	var bar := _scroll.get_v_scroll_bar()
	_progress.value = 100.0 * (bar.value + bar.page) / maxf(1.0, bar.max_value)


func gamepad_cycle(direction: int) -> void:
	# Leave two lines of context when turning a page with keys or bumpers.
	_scroll.scroll_vertical += direction * maxi(1, int(_scroll.size.y) - 55)
