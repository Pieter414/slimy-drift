extends RefCounted
## Settings keeps tab indices stable across the keyboard, pad and save screens.
const UI := preload("res://client/ui/widgets.gd")
const TABS := ["Graphics", "Driving", "Controls", "Mobile", "Audio", "Saves", "HUD", "Accessibility"]
const TITLES := ["Graphics", "Driving", "Controls", "Mobile", "Audio", "Account & saves", "Race HUD", "Accessibility"]
const ICONS := ["graphics", "driving", "controls", "mobile", "audio", "account", "hud", "accessibility"]
const GUIDES := ["quality", "camera", "deadzone", "mobile_control", "master", "save", "hud_preset", "reduced_motion"]
const TIPS := [
	"Try Auto resolution for steadier frame rates.",
	"Set how the camera follows your car and how the tires handle.",
	"Use the shoulder buttons to switch settings pages.",
	"Use Edit & try controls to find a comfortable reach.",
	"Try headphones to locate rivals as they pull alongside.",
	"Keep backups private. Save replays separately.",
	"Change the dashboard without changing your controls.",
	"Try reduced motion for a steadier camera.",
]
const RESET_DETAILS := [
	"Restore display and effect settings for this device. Leave update checks unchanged.",
	"Restore driving assists, camera, steering and transmission.",
	"Restore stick deadzone and gamepad vibration. Keep your bindings and calibration.",
	"Restore touch, gyro and vibration settings. Keep your custom button layouts.",
	"Restore sound levels and turn off proximity chat.",
	"",
	"Restore the Standard dashboard, mirror and diagnostics settings.",
	"Restore the standard colors, camera shake and motion effects.",
]


static func make(index: int, action: Callable) -> Button:
	var b := UI.button(TITLES[index], action, "Quiet", 48)
	b.name = TABS[index]
	b.icon = UI.icon(ICONS[index])
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("h_separation", 12)
	for state in ["normal", "hover", "pressed"]:
		var box := UI.shape(Color.TRANSPARENT, 14)
		box.content_margin_left = 15
		box.content_margin_right = 10
		b.add_theme_stylebox_override(state, box)
	return b


static func highlight(tab: Button, active: bool) -> void:
	var ink := UI.NIGHT if active else UI.PAPER
	for state in ["normal", "hover", "pressed", "focus"]:
		var suffix: String = "" if state == "normal" else "_" + state
		tab.add_theme_color_override("font%s_color" % suffix, ink)
		tab.add_theme_color_override("icon_%s_color" % state, ink if active else UI.MINT)
	tab.get_theme_stylebox("normal").bg_color = UI.HONEY if active else Color.TRANSPARENT
	tab.get_theme_stylebox("hover").bg_color = UI.HONEY.lightened(.23) if active else Color("413564")
	tab.get_theme_stylebox("pressed").bg_color = UI.HONEY.darkened(.08) if active else UI.PURPLE
	tab.accessibility_description = "Current page" if active else "Open page"


static func header(caption: String) -> HBoxContainer:
	var row := UI.row(10)
	var text := UI.label(caption.to_upper(), 15, true, UI.PURPLE)
	row.add_child(text)
	var line := ColorRect.new()
	line.color = Color(UI.PURPLE, .18)
	line.custom_minimum_size.y = 2.
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(UI.expand(line))
	return row


static func pattern(canvas: Control) -> void:
	for side in [-1, 1]:
		var at := canvas.size * .5 + Vector2(81. * side, 0)
		for i in 3:
			var x := at + Vector2((i - 1) * 8., 0)
			canvas.draw_line(x + Vector2(-3, 7), x + Vector2(3, -7), UI.MINT if i == 1 else UI.HONEY, 5, true)


static func swatches(canvas: Control) -> void:
	var colors := [UI.HONEY, UI.MINT, UI.CORAL, UI.PURPLE]
	var width := (canvas.size.x - 30.) / colors.size()
	var font := UI.STYLE.get_font("font", "Heading")
	for i in colors.size():
		var area := Rect2(i * (width + 10), 0, width, canvas.size.y)
		canvas.draw_style_box(UI.shape(colors[i], 13), area)
		var color := UI.PAPER if i == 3 else UI.NIGHT
		var name := ["Jump", "Ready", "Warning", "Crew"][i] as String
		canvas.draw_string(font, area.position + Vector2(0, 32), name, HORIZONTAL_ALIGNMENT_CENTER, width, 18, color)
