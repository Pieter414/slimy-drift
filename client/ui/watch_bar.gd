extends PanelContainer
## Race controls are released while watching. This bar only changes camera
## targets or the rate of an offline simulation after the player finishes.
signal cycle_requested(direction: int)
signal fast_requested
signal direction_toggled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _row: HBoxContainer
var _middle: VBoxContainer
var _name: Label
var _result: Label
var _previous: Button
var _next: Button
var _fast: Button
var _director: Button
var directing := true


func _ready() -> void:
	theme = UI.STYLE
	add_theme_stylebox_override("panel", UI.shape(Color(UI.INK, 0.94), 24, 0, 11))
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	_row = UI.row(12)
	add_child(_row)
	_previous = _arrow("‹", -1)
	_row.add_child(_previous)
	_middle = UI.column(0)
	_row.add_child(_middle)
	_result = UI.centered(UI.label("", 15, true, UI.HONEY))
	_name = UI.centered(UI.label("", 21, true, UI.PAPER))
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_middle.add_child(_result)
	_middle.add_child(_name)
	_next = _arrow("›", 1)
	_row.add_child(_next)
	_director = UI.button("Auto", direction_toggled.emit, "Quiet", 54)
	_director.name = "Director"
	_director.focus_mode = FOCUS_NONE
	_director.custom_minimum_size.x = 103
	_director.add_theme_font_size_override("font_size", 18)
	_director.tooltip_text = "Auto director   ·   Tab or Y. Pick a driver to stay with them."
	_row.add_child(_director)
	_fast = UI.button("Fast finish", fast_requested.emit, "Primary", 54)
	_fast.focus_mode = FOCUS_NONE
	_fast.add_theme_font_size_override("font_size", 18)
	_row.add_child(_fast)
	hide()


func _arrow(symbol: String, direction: int) -> Button:
	var b := UI.button(symbol, cycle_requested.emit.bind(direction), "", 60)
	b.custom_minimum_size.x = 64
	b.add_theme_font_size_override("font_size", 34)
	b.focus_mode = FOCUS_NONE
	b.accessibility_name = "Next driver" if direction > 0 else "Previous driver"
	return b


func follow(me: Dictionary, target: String, count: int, online: bool, fast: bool) -> void:
	var result := "You  #%d   ·   %s" % [me.place, Data.format_time(me.finish_ms)]
	if me.get("id", 1) == 0:
		result = "Spectator"
	elif me.finish_ms < 0:
		result = "You  #%d   ·   Out" % me.place
	# Leave both side instruments clear, including the wider offline
	# toolbar with both Fast finish and the automatic director enabled.
	var safe := Profile.safe_insets(self)
	var width := get_viewport_rect().size.x - safe.x - safe.z
	var compact := width < 1190.0
	var narrow := width < 1060.0
	_row.add_theme_constant_override("separation", 6 if compact else 12)
	_middle.custom_minimum_size.x = 178 if narrow else (230 if compact else 302)
	_result.text = result if compact else result + ("   /   WATCHING" if not fast else "   /   FAST FORWARD")
	_name.text = target
	_previous.disabled = count < 2
	_next.disabled = count < 2
	_director.visible = count > 1
	_director.text = "Auto" if directing else "Manual"
	_director.theme_type_variation = &"Primary" if directing else &"Quiet"
	_fast.visible = not online
	_fast.text = ("Live" if fast else "Fast") if narrow else ("Watch live" if fast else "Fast finish")
	show()
	# Setting Control.size after a bottom offset also moves the bottom edge.
	# Write both pairs from a single measurement, even on the first target.
	var extent := get_combined_minimum_size()
	var bottom := -safe.w - 12
	offset_left = -extent.x * 0.5
	offset_right = extent.x * 0.5
	offset_top = bottom - extent.y
	offset_bottom = bottom
