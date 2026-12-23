extends HBoxContainer
## Two matched in-engine shots, no second race or live render target in Settings.
signal selected(style: int)
const UI := preload("res://client/ui/widgets.gd")
const SHOTS := [preload("res://client/ui/art/default.webp"), preload("res://client/ui/art/realistic.webp")]
const COMPATIBILITY := preload("res://client/ui/art/realistic_compatibility.webp")
const NAMES := ["Default", "Realistic"]


func _init() -> void:
	name = "graphics_style"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	for i in SHOTS.size():
		var button := UI.button("", selected.emit.bind(i), "Quiet", 152)
		button.name = NAMES[i]
		button.accessibility_name = NAMES[i] + " graphics"
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(button)
		var shot := TextureRect.new()
		shot.name = "Preview"
		shot.texture = SHOTS[i]
		shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(shot)
		shot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		shot.offset_bottom = -40
		var caption := UI.centered(UI.label(NAMES[i], 20, true))
		caption.name = "Caption"
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_top = -40
		var check := TextureRect.new()
		check.name = "Selected"
		check.mouse_filter = Control.MOUSE_FILTER_IGNORE
		check.texture = UI.icon("check")
		check.modulate = UI.MINT
		check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(check)
		check.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		check.offset_left = -40.
		check.offset_right = -16.
		check.offset_top = -32.
		check.offset_bottom = -8.


func show_choice(style: int, advanced: bool) -> void:
	get_node("Realistic/Preview").texture = SHOTS[1] if advanced else COMPATIBILITY
	for i in SHOTS.size():
		var button := get_child(i) as Button
		var active := i == style
		button.set_pressed_no_signal(active)
		button.get_node("Selected").visible = active
		button.get_node("Caption").add_theme_color_override("font_color", UI.PAPER if active else UI.INK)
		var color := UI.NIGHT if active else UI.SOFT
		for state in ["normal", "pressed", "hover", "hover_pressed"]:
			var box := UI.shape(color, 12)
			if state.begins_with("hover"):
				box.bg_color = color.lerp(UI.PURPLE, .22)
			button.add_theme_stylebox_override(state, box)
		var focus := UI.shape(Color.TRANSPARENT, 12, 4)
		focus.border_color = UI.HONEY if active else UI.PURPLE
		button.add_theme_stylebox_override("focus", focus)
