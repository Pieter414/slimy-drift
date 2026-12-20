extends PanelContainer
## Race controls are released while watching. This bar only changes camera
## targets or the rate of an offline simulation after the player finishes.
signal cycle_requested(direction: int)
signal fast_requested
signal direction_toggled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Stage2Pilot := preload("res://client/lab/stage2_pilot.gd")
var _row: HBoxContainer
var _middle: VBoxContainer
var _name: Label
var _result: Label
var _tracking: Label
var _previous: Button
var _next: Button
var _fast: Button
var _director: Button
var directing := true
var _fast_finish := false
var _bot_only := false


func _ready() -> void:
	theme = UI.STYLE
	add_theme_stylebox_override("panel", UI.shape(Color(UI.NIGHT, .96), 22, 0, 11))
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BEGIN
	_row = UI.row(12)
	add_child(_row)
	_previous = _arrow("‹", -1)
	_row.add_child(_previous)
	_middle = UI.column(0)
	_row.add_child(_middle)
	var target := UI.row(6)
	_middle.add_child(target)
	_tracking = UI.label("Watching", 16, true, UI.MINT)
	target.add_child(_tracking)
	_result = UI.centered(UI.label("", 15, true, UI.SOFT))
	_result.clip_text = true
	_name = UI.centered(UI.label("", 21, true, UI.PAPER))
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target.add_child(_name)
	_middle.add_child(_result)
	_next = _arrow("›", 1)
	_row.add_child(_next)
	_director = UI.button("Auto", direction_toggled.emit, "Quiet", 54)
	_director.name = "Director"
	_director.focus_mode = FOCUS_NONE
	_director.custom_minimum_size.x = 98
	_director.accessibility_name = "Auto director"
	_director.add_theme_font_size_override("font_size", 18)
	_director.tooltip_text = "Auto director   ·   Tab or Y. Pick a driver to stay with them."
	_row.add_child(_director)
	_fast = UI.button("Fast finish", fast_requested.emit, "Primary", 54)
	_fast.focus_mode = FOCUS_NONE
	_fast.tooltip_text = "Skip ahead while the other drivers finish."
	_fast.add_theme_font_size_override("font_size", 18)
	_row.add_child(_fast)
	get_viewport().size_changed.connect(_fit)
	hide()


func _arrow(symbol: String, direction: int) -> Button:
	var b := UI.button(symbol, cycle_requested.emit.bind(direction), "Quiet", 58)
	b.custom_minimum_size.x = 64
	b.add_theme_font_size_override("font_size", 34)
	b.focus_mode = FOCUS_NONE
	b.accessibility_name = "Next driver" if direction > 0 else "Previous driver"
	b.tooltip_text = b.accessibility_name
	return b


func follow(me: Dictionary, target: String, count: int, online: bool, fast: bool) -> void:
	_bot_only = not online and me.get("id", 1) == 0
	var result := "You  #%d   ·   %s" % [me.place, Data.format_time(me.finish_ms)]
	if me.get("id", 1) == 0:
		result = "Spectator"
	elif me.finish_ms < 0:
		result = "You  #%d   ·   Out" % me.place
	_result.text = result
	_tracking.text = "Fast" if fast else "Watching"
	_fast_finish = fast
	_name.text = target
	_name.tooltip_text = target
	_previous.disabled = count < 2
	_next.disabled = count < 2
	_director.visible = count > 1
	_director.text = "Auto" if directing else "Manual"
	_director.theme_type_variation = &"" if directing else &"Quiet"
	_director.accessibility_description = "Automatic camera changes on" if directing else "Following " + target
	_fast.visible = not online
	show()
	_fit()


## In a bot-only heat the spectator has no personal result. Show the current
## request after the pilot's safety checks, before the speed cap and steering.
func lab_driver(pilot: Stage2Pilot) -> void:
	if not pilot:
		_result.text = "Original Quick Pro"
	elif pilot.degraded:
		_result.text = "Stock fallback"
	elif pilot.policy.mode == "direct":
		var axes := pilot.direct_axes
		var steering := roundi(axes.x * 100.)
		var turn := "Center" if not steering else "%s %d%%" % ["L" if steering < 0 else "R", absi(steering)]
		var pedal := "Gas" if axes.y >= 0 else "Brake"
		_result.text = "%s  %s %.0f%%%s" % [turn, pedal, absf(axes.y) * 100., "  Drift" if pilot.handbrake else ""]
	elif pilot.speed_bias == 0.0 and pilot.line_offset == 0.0:
		_result.text = "Stock plan"
	else:
		var target := "Target %+.1f%%" % (pilot.speed_bias * 100.)
		if pilot.policy.mode == "line":
			target += "  Line %+.2f m" % pilot.line_offset
		_result.text = target


func _fit() -> void:
	if not visible:
		return
	# Leave both side instruments clear, including the wider offline
	# toolbar with both Fast finish and the automatic director enabled.
	var safe := Profile.safe_insets(self)
	var width := get_viewport_rect().size.x - 2. * maxf(safe.x, safe.z)
	var compact := width < 1190.0
	var narrow := width < 1060.0
	_row.add_theme_constant_override("separation", 6 if compact else 12)
	_previous.custom_minimum_size.x = 54 if narrow else 64
	_next.custom_minimum_size.x = _previous.custom_minimum_size.x
	_director.custom_minimum_size.x = 84 if narrow else 98
	_middle.custom_minimum_size.x = 168 if narrow else (230 if compact else 302)
	if _bot_only:
		_result.add_theme_font_size_override("font_size", 12 if narrow else 15)
	_tracking.add_theme_font_size_override("font_size", 14 if narrow else 16)
	_name.custom_minimum_size.x = minf(96. if narrow else (145. if compact else 216.),
		_name.get_theme_font("font").get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 2.)
	_fast.text = ("Live" if _fast_finish else "Fast") if narrow else ("Watch live" if _fast_finish else "Fast finish")
	# Setting Control.size after a bottom offset also moves the bottom edge.
	# Write both pairs from a single measurement, even on the first target.
	var extent := get_combined_minimum_size()
	var bottom := -safe.w - 12
	offset_left = -extent.x * 0.5
	offset_right = extent.x * 0.5
	offset_top = bottom - extent.y
	offset_bottom = bottom
