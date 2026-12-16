extends RefCounted
## Shared controls for the garage, race setup, settings and the cockpit.
const STYLE := preload("res://client/ui/lobby_theme.tres")
const NIGHT := Color("201936")
const INK := Color("292143")
const CORAL := Color("ff6578")
const PURPLE := Color("6740c7")
const HONEY := Color("ffda50")
const PAPER := Color("fff9ed")
const SOFT := Color("ede6fc")
const SUBTLE := Color("685e81")
const MINT := Color("62f4ca")


static func icon(id: String) -> Texture2D:
	return load("res://client/ui/art/symbols/" + id + ".svg") as Texture2D


static func tint(button_node: Button, color: Color) -> void:
	for state in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		button_node.add_theme_color_override("icon_" + state + "_color", color)
	button_node.add_theme_color_override("icon_disabled_color", Color(color, .45))


static func symbol(button_node: Button, id: String, color := INK) -> Button:
	button_node.icon = icon(id)
	tint(button_node, color)
	return button_node


static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func label(title: String, pixels := 22, bold := false, tint := INK) -> Label:
	var item := Label.new()
	item.text = title
	if bold:
		item.theme_type_variation = &"Heading"
	item.add_theme_font_size_override("font_size", pixels)
	item.add_theme_color_override("font_color", tint)
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return item


static func button(title: String, handler: Callable, kind := "", height := 54) -> Button:
	var b := Button.new()
	b.text = title
	b.theme_type_variation = kind
	b.custom_minimum_size.y = height
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(handler)
	return b


static func row(spacing := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", spacing)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	return h


static func column(spacing := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", spacing)
	return v


static func shape(fill: Color, radius: int, border := 0, padding := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.set_border_width_all(border)
	box.border_color = INK
	box.set_content_margin_all(padding)
	return box


static func style_slider(slider: HSlider) -> void:
	slider.add_theme_stylebox_override("slider", shape(SOFT, 8, 1, 6))
	var filled := shape(PURPLE, 8, 1, 6)
	slider.add_theme_stylebox_override("grabber_area", filled)
	slider.add_theme_stylebox_override("grabber_area_highlight", filled)
	var knob := preload("res://client/ui/art/knob.svg")
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	# HSlider shares its highlighted grabber between hover and focus.
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", STYLE.get_stylebox("focus", "Button"))
	slider.add_child(ring)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.hide()
	slider.focus_entered.connect(ring.show)
	slider.focus_exited.connect(ring.hide)


static func expand(item: Control) -> Control:
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


static func centered(item: Label) -> Label:
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return item


static func arrows(text: String, prev: Callable, next: Callable, pixels := 21) -> HBoxContainer:
	var line := row(8)
	line.set_meta("gamepad_choice", true)
	for step in [-1, 1]:
		if step == 1:
			var value := centered(label(text, pixels, true))
			value.name = "Value"
			value.clip_text = true
			line.add_child(expand(value))
		var b := button("‹" if step < 0 else "›", prev if step < 0 else next, "Quiet", 46)
		b.name = "Previous" if step < 0 else "Next"
		b.accessibility_name = b.name + " option"
		b.custom_minimum_size.x = 51
		b.add_theme_font_size_override("font_size", 31)
		line.add_child(b)
	return line


static func labeled(title: String, field: Control, caption_width := 119) -> HBoxContainer:
	var pair := row()
	var caption := label(title, 20)
	caption.custom_minimum_size.x = caption_width
	pair.add_child(caption)
	pair.add_child(expand(field))
	return pair


static func focus(button_node: Control) -> void:
	button_node.set_meta("gamepad_default", true)
	# Don't paint focus rings over touch interactions.
	if Input.get_connected_joypads().size() > 0 or Input.is_action_pressed("ui_accept"):
		_focus_visible.call_deferred(weakref(button_node))


static func _focus_visible(target: WeakRef) -> void:
	# A second controller event can replace the whole page before the next frame.
	var button_node: Control = target.get_ref()
	if button_node and button_node.is_visible_in_tree():
		button_node.grab_focus()
