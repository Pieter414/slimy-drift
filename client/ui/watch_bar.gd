extends PanelContainer
## Race controls are released while watching. This bar only changes camera
## targets or the rate of an offline simulation after the player finishes.
signal cycle_requested(direction: int)
signal fast_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _name: Label
var _result: Label
var _previous: Button
var _next: Button
var _fast: Button


func _ready() -> void:
	theme = UI.STYLE
	add_theme_stylebox_override("panel", UI.shape(Color(UI.INK, 0.94), 24, 0, 11))
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	var row := UI.row(12)
	add_child(row)
	_previous = _arrow("‹", -1)
	row.add_child(_previous)
	var middle := UI.column(0)
	middle.custom_minimum_size.x = 302
	row.add_child(middle)
	_result = UI.centered(UI.label("", 15, true, UI.HONEY))
	_name = UI.centered(UI.label("", 21, true, UI.PAPER))
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	middle.add_child(_result)
	middle.add_child(_name)
	_next = _arrow("›", 1)
	row.add_child(_next)
	_fast = UI.button("Fast finish", fast_requested.emit, "Primary", 54)
	_fast.focus_mode = FOCUS_NONE
	_fast.add_theme_font_size_override("font_size", 18)
	row.add_child(_fast)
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
	_result.text = result + ("   /   WATCHING" if not fast else "   /   FAST FORWARD")
	_name.text = target
	_previous.disabled = count < 2
	_next.disabled = count < 2
	_fast.visible = not online
	_fast.text = "Watch live" if fast else "Fast finish"
	show()
	# Setting Control.size after a bottom offset also moves the bottom edge.
	# Write both pairs from a single measurement, even on the first target.
	var extent := get_combined_minimum_size()
	var bottom := -Profile.safe_insets(self).w - 12
	offset_left = -extent.x * 0.5
	offset_right = extent.x * 0.5
	offset_top = bottom - extent.y
	offset_bottom = bottom
