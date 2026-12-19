extends HBoxContainer

signal changed

const UI := preload("res://client/ui/widgets.gd")
const Start := preload("res://client/game/start_rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Local := preload("res://client/driving/local_race.gd")
const TITLES := {
	"limit": "Race time limit",
	"duration": "Timed events",
	"grace": "After first finish",
	"interval": "Sudden Death",
	"countdown": "Countdown",
}
const CLOCKS := [0, 30, 60, 90, 120, 150, 180, 240, 300, 360, 480, 600, 900, 1200, 1800]
const STEPS := {
	"limit": CLOCKS, "duration": CLOCKS,
	"grace": [-1, 0, 5, 10, 15, 30, 45, 60, 90, 120],
	"interval": [5, 10, 15, 20, 30, 45, 60, 90, 120],
	"countdown": [1, 3, 5],
}

var settings := {}
var supported := true
var editing := ""
var _editable := false
var _human_count := 0
var _orders := []
var _lineup := []
var _selected := -1
var _names := PackedStringArray()
var _mode: HBoxContainer
var _positions: Array[Button] = []
var _timers := UI.column(9)
var _fields := {}
var _pad := UI.column(7)
var _display := UI.centered(UI.label("", 21, true, UI.HONEY))
var _digits := ""
var _use: Button


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size.y = 331
	var left := UI.column(8)
	for column in [left, _timers]:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 16, 0, 13))
		add_child(UI.expand(panel))
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		panel.add_child(column)
	_mode = UI.arrows("", _cycle_order.bind(-1), _cycle_order.bind(1), 18)
	_mode.name = "StartingGrid"
	_mode.get_node("Value").add_theme_color_override("font_color", UI.HONEY)
	left.add_child(_mode)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	for i in Crew.MAX_CARS:
		var b := UI.button("", _select.bind(i), "Quiet", 45)
		b.name = "Position%d" % (i + 1)
		b.add_theme_font_size_override("font_size", 17)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(UI.expand(b))
		_positions.append(b)
	for key in TITLES:
		var row := UI.row(7)
		row.add_child(UI.expand(UI.label(TITLES[key], 18, true, UI.PAPER)))
		for step in [-1, 1]:
			if step == 1:
				var value := UI.button("", _edit.bind(key), "Primary", 46)
				value.name = "Value"
				value.custom_minimum_size.x = 150
				value.add_theme_font_size_override("font_size", 17)
				row.add_child(value)
			var arrow := UI.button("‹" if step == -1 else "›", _step.bind(key, step), "Quiet", 46)
			arrow.name = "Previous" if step == -1 else "Next"
			arrow.custom_minimum_size.x = 48
			arrow.add_theme_font_size_override("font_size", 30)
			arrow.accessibility_name = "%s %s" % [arrow.name, TITLES[key]]
			row.add_child(arrow)
		row.name = key
		_fields[key] = row
		_timers.add_child(row)
	_build_pad()


func _build_pad() -> void:
	_timers.get_parent().add_child(_pad)
	_pad.alignment = BoxContainer.ALIGNMENT_CENTER
	_pad.hide()
	_pad.add_child(_display)
	var keys := GridContainer.new()
	keys.columns = 4
	_pad.add_child(keys)
	for digit in ["1", "2", "3", "Del", "4", "5", "6", "Clear", "7", "8", "9", "0"]:
		var b := UI.button(digit, _enter.bind(digit), "Quiet", 45)
		b.add_theme_font_size_override("font_size", 19)
		keys.add_child(UI.expand(b))
	var actions := UI.row()
	_pad.add_child(actions)
	_use = UI.button("Set time", _accept, "Primary", 46)
	for b in [UI.button("Back", close_pad, "Quiet", 46), UI.button("Default", _default_time, "Quiet", 46), _use]:
		b.add_theme_font_size_override("font_size", 17)
		actions.add_child(UI.expand(b))


func open(draft: Dictionary, can_edit: bool) -> void:
	settings = Start.normalized(draft.get("start_rules", {}))
	_editable = can_edit and supported
	_selected = -1
	editing = ""


func refresh(draft: Dictionary, humans: int, bots: int, roster: Array, online: bool) -> void:
	var names := {}
	for i in mini(humans + bots, Crew.MAX_CARS):
		if i < roster.size():
			names[i + 1] = roster[i].name
		elif i < humans:
			names[i + 1] = "Driver %d" % (i + 1)
		else:
			names[i + 1] = "Bot %d" % (i - humans + 1) if online else Local.NAMES[i - humans]
	var labels := PackedStringArray(Crew.distinct_names(names).values())
	if labels != _names or _human_count != humans:
		_selected = -1
	_names = labels
	_human_count = humans
	_orders = Start.ORDERS.keys()
	if draft.rounds == 1:
		_orders.erase("reverse")
	var order: String = settings.get("order", "")
	var draw := order in ["random", "reverse"]
	_lineup = Start.lineup({} if draw else settings, _names.size(), humans)
	_mode.get_node("Value").text = Start.ORDERS[order]
	for action in ["Previous", "Next"]:
		_mode.get_node(action).disabled = not can_shuffle()
		_mode.get_node(action).accessibility_name = "%s grid order" % action
	for i in _positions.size():
		var b := _positions[i]
		b.visible = i < _lineup.size()
		if b.visible:
			var title := _names[_lineup[i]]
			if order == "random":
				title = "Draw at start"
			elif order == "reverse":
				title = "Previous #%d" % (_lineup.size() - i)
			elif _lineup[i] >= humans and not title.begins_with("Bot "):
				title += "  ·  Bot"
			b.text = "#%d     %s" % [i + 1, title]
			b.accessibility_name = "Starting position %d: %s" % [i + 1, title]
			b.tooltip_text = b.text
			b.theme_type_variation = &"Primary" if i == _selected else &"Quiet"
			b.disabled = not can_shuffle() or draw
	var events := Start.events_for(draft)
	_timers.visible = editing.is_empty()
	_pad.visible = not _timers.visible
	for key in _fields:
		var row: HBoxContainer = _fields[key]
		row.visible = Start.timer_available(key, events, draft.mods)
		for action in ["Previous", "Next", "Value"]:
			row.get_node(action).disabled = not _editable
		var value: Button = row.get_node("Value")
		value.text = _time_label(key, events, online)
		value.accessibility_name = TITLES[key] + ": " + value.text


func _time_label(key: String, events: Array, online: bool) -> String:
	var seconds: int = settings.get(key, Start.DEFAULTS[key])
	if key == "limit":
		return Start.clock(seconds) if seconds else "6:00 / lap"
	if key == "duration":
		if seconds:
			return Start.clock(seconds)
		if events.size() == 1 and events[0] in Start.Events.DURATIONS:
			return "Auto · " + Start.clock(Start.Events.DURATIONS[events[0]])
		return "Per event"
	if key == "grace":
		if seconds == -1:
			return "Full clock"
		if seconds == 0:
			if not online and "chained" in events and events.count("chained") != events.size():
				return "Per event"
			return "Auto · 30 s" if online or "chained" in events else "Auto · Full"
	return "%d s" % seconds


func hint() -> String:
	if not supported:
		return Start.UNSUPPORTED
	if not editing.is_empty():
		var bounds: Array = Start.RANGES[editing]
		return "Enter %d–%d seconds. Choose Default to restore the usual clock." % bounds
	if not _editable:
		return "The host sets the starting grid and timers. Each crew shares one position."
	if _selected >= 0:
		return "Select another position to swap with #%d, or select #%d again to cancel." % [_selected + 1, _selected + 1]
	match settings.get("order", ""):
		"reverse": return "Round one starts humans first. Each later round reverses the previous finish."
		"random": return "Draw a fresh grid at each start. Shuffle once makes a fixed grid you can edit."
	if _names.size() < 2:
		return "Add a rival to change the starting order. Select a time to enter exact seconds."
	return "Select two cars to swap their starts. Select a time for exact seconds, or use the arrows."


func can_shuffle() -> bool:
	return _editable and _names.size() > 1 and editing.is_empty()


func _cycle_order(direction: int) -> void:
	if not can_shuffle():
		return
	var current := _orders.find(settings.get("order", ""))
	var key: String = _orders[posmod(current + direction, _orders.size())]
	_selected = -1
	settings.erase("slots")
	if key == "custom":
		_set_custom(_lineup)
		return
	if key:
		settings.order = key
	else:
		settings.erase("order")
	changed.emit()


func _select(index: int) -> void:
	if not can_shuffle() or _positions[index].disabled:
		return
	if _selected == -1 or _selected == index:
		_selected = index if _selected == -1 else -1
		changed.emit()
		return
	var previous: int = _lineup[_selected]
	_lineup[_selected] = _lineup[index]
	_lineup[index] = previous
	_set_custom(_lineup)


func shuffle_once() -> void:
	if not can_shuffle():
		return
	var grid := _lineup.duplicate()
	while grid == _lineup:
		grid.shuffle()
	_set_custom(grid)


func _set_custom(grid: Array) -> void:
	settings.order = "custom"
	settings.slots = "".join(grid.map(func(i): return str(i)))
	_selected = -1
	changed.emit()


func reset() -> void:
	if _editable:
		settings.clear()
		_selected = -1
		changed.emit()


func _step(key: String, direction: int) -> void:
	if not _editable:
		return
	var values: Array = STEPS[key]
	var current: int = settings.get(key, Start.DEFAULTS[key])
	var index := values.find(current)
	if index < 0:
		index = values.bsearch(current) - (1 if direction > 0 else 0)
	_set_time(key, values[posmod(index + direction, values.size())])


func _set_time(key: String, seconds: int) -> void:
	if seconds == Start.DEFAULTS[key]:
		settings.erase(key)
	else:
		settings[key] = seconds
	changed.emit()


func _edit(key: String) -> void:
	if not _editable:
		return
	if key == "countdown":
		_step(key, 1)
		return
	_selected = -1
	editing = key
	_enter("Clear")
	changed.emit()
	_pad.get_child(1).get_child(0).grab_focus()


func _enter(digit: String) -> void:
	if digit == "Clear":
		_digits = ""
	elif digit == "Del":
		_digits = _digits.left(-1)
	elif _digits.length() < 4:
		_digits += digit
	var seconds := int(_digits)
	var limits: Array = Start.RANGES[editing]
	_use.disabled = seconds < limits[0] or seconds > limits[1]
	_display.text = "%s   ·   %s s   ·   %s" % [TITLES[editing], _digits if _digits else "–", Start.clock(seconds)]


func _unhandled_key_input(event: InputEvent) -> void:
	if editing.is_empty() or not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if not focus or not _pad.is_ancestor_of(focus) or get_tree().has_group("field_guide"):
		return
	if event.keycode == KEY_BACKSPACE:
		_enter("Del")
	elif event.unicode >= 48 and event.unicode <= 57:
		_enter(String.chr(event.unicode))
	else:
		return
	if not _use.disabled:
		_use.grab_focus()
	elif not get_viewport().gui_get_focus_owner():
		_pad.get_child(1).get_child(0).grab_focus()
	get_viewport().set_input_as_handled()


func _default_time() -> void:
	_set_time(editing, Start.DEFAULTS[editing])
	close_pad()


func _accept() -> void:
	if not _use.disabled:
		_set_time(editing, int(_digits))
		close_pad()


func close_pad() -> void:
	var field: HBoxContainer = _fields[editing]
	editing = ""
	changed.emit()
	field.get_node("Value").grab_focus()
