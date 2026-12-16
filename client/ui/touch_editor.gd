extends Control
## Full-size layout editor with a private trial. Changes stay here until Save.
signal closed

const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const Display := preload("res://client/driving/touch_display.gd")
const Trial := preload("res://client/ui/touch_trial.gd")
const HISTORY_LIMIT := 32
const MODES := ["Buttons", "360° joystick", "Steering wheel", "Slide", "Gyro"]
const NAMES := {
	"left": "Left", "right": "Right", "reset": "Recover", "horn": "Horn",
	"gas": "Gas", "brake": "Brake", "drift": "Drift", "gyro": "Center gyro",
	"stick": "Joystick", "slide": "Slider", "wheel": "Wheel",
}
const NONE := -2
const FIELD := Color("453576")
const SKY := Color("38285f")
var _mode := 0
var _bounds: Array[Rect2]
var _zones: Array[Rect2]
var _stock := {}
var _buttons := {}
var _draft := {}
var _selected := "gas"
var _finger := NONE
var _offset := Vector2.ZERO
var _before: Rect2
var _drag_start := {}
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _history := UI.row(12)
var _undo_button: Button
var _redo_button: Button
var _test_button: Button
var _test: Trial
var _layer := Control.new()
var _display := Display.new()
var _top := PanelContainer.new()
var _inspector := PanelContainer.new()
var _choice: HBoxContainer
var _percent: Label
var _smaller: Button
var _bigger: Button
var _reset: Button
var _message: Label
var _outline := UI.shape(Color(UI.MINT, .20), 29, 3)
var _field := UI.shape(FIELD, 24, 2)
var _font := UI.STYLE.get_font("font", "Heading")


func _ready() -> void:
	name = "TouchEditor"
	theme = UI.STYLE
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_mode = Profile.mobile_control
	_draft = Profile.touch_layouts.duplicate(true)
	_outline.border_color = UI.MINT
	_field.border_color = Color(UI.PAPER, .28)
	_display.gyro_caption = "Center gyro"
	_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_toolbar()
	_details()
	resized.connect(_layout)
	_layout()


func _toolbar() -> void:
	_top.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 0, 16))
	add_child(_top)
	var row := UI.row(12)
	_top.add_child(row)
	var title := UI.column(2)
	row.add_child(UI.expand(title))
	title.add_child(UI.label("Touch layout   ·   " + MODES[_mode], 25, true))
	title.add_child(UI.label("Drag a control or use the arrows. Resize with − or +.", 17, false, UI.SUBTLE))
	var reset := UI.button("Reset layout", _reset_layout, "Quiet", 56)
	reset.name = "ResetLayout"
	var back := UI.button("Cancel", close, "Quiet", 56)
	back.name = "Cancel"
	var save := UI.button("Save", _save, "Primary", 56)
	save.name = "Save"
	for button in [reset, back, save]:
		button.custom_minimum_size.x = 144
		button.add_theme_font_size_override("font_size", 19)
		row.add_child(button)
	save.grab_focus()
	add_child(_history)
	_undo_button = UI.button("Undo", _undo, "Quiet", 52)
	_redo_button = UI.button("Redo", _redo, "Quiet", 52)
	_test_button = UI.button("Try controls", _trial, "Primary", 52)
	for button in [_undo_button, _redo_button, UI.button("Swap sides", _swap_sides, "Quiet", 52), _test_button]:
		button.name = button.text.replace(" ", "")
		button.custom_minimum_size.x = 146
		button.add_theme_font_size_override("font_size", 19)
		_history.add_child(button)


func _details() -> void:
	_inspector.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 24, 0, 16))
	add_child(_inspector)
	var column := UI.column(10)
	_inspector.add_child(column)
	column.add_child(UI.centered(UI.label("SELECTED CONTROL", 16, true, UI.SUBTLE)))
	_choice = UI.arrows("", _cycle.bind(-1), _cycle.bind(1), 20)
	column.add_child(_choice)
	var row := UI.row(8)
	column.add_child(row)
	_smaller = UI.button("−", _resize.bind(-5), "", 55)
	_smaller.name = "Smaller"
	_smaller.accessibility_name = "Decrease control size"
	_bigger = UI.button("+", _resize.bind(5), "", 55)
	_bigger.name = "Larger"
	_bigger.accessibility_name = "Increase control size"
	_percent = UI.centered(UI.label("", 25, true, UI.PURPLE))
	for button in [_smaller, _bigger]:
		button.custom_minimum_size.x = 62
		button.add_theme_font_size_override("font_size", 26)
	row.add_child(_smaller)
	row.add_child(UI.expand(_percent))
	row.add_child(_bigger)
	var arrows := UI.row(8)
	for item in [["←", "Left", Vector2.LEFT], ["↑", "Up", Vector2.UP], ["↓", "Down", Vector2.DOWN], ["→", "Right", Vector2.RIGHT]]:
		var step := UI.button(item[0], _nudge.bind(item[2]), "Quiet", 52)
		step.name = "Nudge" + item[1]
		step.accessibility_name = "Move control " + item[1].to_lower()
		step.add_theme_font_size_override("font_size", 24)
		arrows.add_child(UI.expand(step))
	column.add_child(arrows)
	_reset = UI.button("Reset control", _reset_selected, "Quiet", 50)
	_reset.name = "ResetControl"
	_reset.add_theme_font_size_override("font_size", 18)
	column.add_child(_reset)
	_message = UI.centered(UI.label("", 17, true, UI.HONEY))
	_message.mouse_filter = MOUSE_FILTER_IGNORE
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_message)


func _layout() -> void:
	if _finger != NONE:
		_end_drag(true)
	var safe := Profile.safe_insets(self)
	_bounds = Layout.touch_bounds(size, safe, _mode, Profile.touch_inset)
	_zones = Layout.zones(size, safe, _bounds)
	_stock = Layout.areas(_bounds, _mode)
	_buttons = Layout.customized(_bounds, _zones, _mode, _draft)
	_display.manual = Profile.transmission != 0
	_display.layout(_layer, _buttons, _bounds[0].size.x / Layout.WIDTH, _stock)
	for key in _buttons:
		_display.update(key, true, false, Vector2.ZERO, Crew.ALL, Vector2.ZERO)
	var available := size.x - safe.x - safe.z
	_top.size = Vector2(minf(available, 1120), 94)
	_top.position = Vector2((size.x - _top.size.x) * .5, safe.y)
	_history.size = Vector2(620, 52)
	_history.position = Vector2((size.x - _history.size.x) * .5, _top.position.y + _top.size.y + 14)
	var width := minf(304, _zones[1].position.x - _zones[0].end.x - 22)
	_inspector.size = Vector2(width, 308)
	_inspector.position = ((size - _inspector.size) * 0.5 + Vector2(0, 16)).round()
	_inspector.position.y = maxf(_inspector.position.y, _history.position.y + _history.size.y + 14)
	_message.position = _inspector.position + Vector2(0, _inspector.size.y + 12)
	_message.size = Vector2(width, 62)
	_refresh()


func _size_percent() -> int:
	return roundi(100.0 * _buttons[_selected].size.x / _stock[_selected].size.x)


func _refresh(message := "") -> void:
	_message.text = message
	_undo_button.disabled = _past.is_empty()
	_redo_button.disabled = _future.is_empty()
	_choice.get_node("Value").text = NAMES[_selected]
	var percent := _size_percent()
	_percent.text = "%d%%" % percent
	_smaller.disabled = percent <= Layout.MIN_SIZE
	_bigger.disabled = percent >= Layout.MAX_SIZE
	_reset.disabled = _buttons[_selected].is_equal_approx(_stock[_selected])
	queue_redraw()


func _cycle(step: int) -> void:
	var keys := _stock.keys()
	_end_drag()
	_selected = keys[posmod(keys.find(_selected) + step, keys.size())]
	_refresh()


func _side(point: Vector2) -> int:
	return int(point.x > (_zones[0].end.x + _zones[1].position.x) * .5)


func _snapshot() -> Dictionary:
	# Edits are replaced as a set, never modified in place.
	return {"layout": _draft.get(str(_mode), {}), "selected": _selected}


func _remember(snapshot: Dictionary) -> void:
	if snapshot.layout == _draft.get(str(_mode), {}):
		return
	if _past.size() == HISTORY_LIMIT:
		_past.pop_front()
	_past.append(snapshot)
	_future.clear()


func _write(edits: Dictionary) -> void:
	if edits.is_empty():
		_draft.erase(str(_mode))
	else:
		_draft[str(_mode)] = edits


func _history_step(source: Array[Dictionary], target: Array[Dictionary]) -> void:
	if _finger != NONE or source.is_empty():
		return
	target.append(_snapshot())
	var state: Dictionary = source.pop_back()
	_selected = state.selected
	_write(state.layout)
	_layout()


func _undo() -> void:
	_history_step(_past, _future)


func _redo() -> void:
	_history_step(_future, _past)


func _apply(area: Rect2) -> void:
	if _buttons[_selected].is_equal_approx(area):
		return
	var before := _snapshot()
	_buttons[_selected] = area
	_display.place(_selected, area, _stock[_selected])
	var edits := Layout.pack(_bounds, _mode, _buttons)
	_write(edits)
	if _finger == NONE:
		_remember(before)
	_refresh()


func _nudge(direction: Vector2) -> void:
	_end_drag()
	var current: Rect2 = _buttons[_selected]
	var wanted := Rect2(current.position + direction * 6. * _display.scale, current.size)
	var placed := Layout.place(_buttons, _selected, wanted, _zones[_side(current.get_center())], _display.scale)
	if placed.has_area() and not current.is_equal_approx(placed):
		_apply(placed)
	else:
		_refresh("No room in that direction.")


func _swap_sides() -> void:
	_end_drag()
	var swapped := Layout.swap_sides(_bounds, _zones, _mode, _buttons)
	if swapped.is_empty():
		_refresh("Shrink a control to make room for the swap.")
		return
	var reduced := false
	for key in swapped:
		if swapped[key].size.x < _buttons[key].size.x - .01:
			reduced = true
	var before := _snapshot()
	_write(Layout.pack(_bounds, _mode, swapped))
	_remember(before)
	_layout()
	if reduced:
		_refresh("Some controls were made smaller to fit.")


func _resize(by: int) -> void:
	_end_drag()
	var current: Rect2 = _buttons[_selected]
	var percent := clampi(_size_percent() + by, Layout.MIN_SIZE, Layout.MAX_SIZE)
	var extent: Vector2 = _stock[_selected].size * (percent * .01)
	var wanted := Rect2(current.get_center() - extent * .5, extent)
	var placed := Layout.place(_buttons, _selected, wanted, _zones[_side(current.get_center())], _display.scale)
	if placed.has_area():
		_apply(placed)
	else:
		_refresh("Move another control to make room.")


func _reset_selected() -> void:
	_end_drag()
	var original: Rect2 = _stock[_selected]
	var placed := Layout.place(_buttons, _selected, original, _zones[_side(original.get_center())], _display.scale)
	if placed.is_equal_approx(original):
		_apply(placed)
	else:
		_refresh("Move the control in its old spot first.")


func _reset_layout() -> void:
	_end_drag()
	var before := _snapshot()
	_draft.erase(str(_mode))
	_remember(before)
	_layout()


func _trial() -> void:
	if is_instance_valid(_test):
		return
	_end_drag()
	for part in [_top, _history, _layer, _inspector, _message]:
		part.hide()
	_test = Trial.new()
	_test.pad.trial_layouts = _draft.duplicate(true)
	_test.closed.connect(func():
		_test = null
		for part in [_top, _history, _layer, _inspector, _message]:
			part.show()
		_layout()
		_test_button.grab_focus()
	)
	add_child(_test)
	queue_redraw()


func back() -> void:
	if is_instance_valid(_test):
		_test.close()
	else:
		close()


func _save() -> void:
	_end_drag()
	Profile.touch_layouts = Layout.clean_layouts(_draft)
	Profile.update()
	close()


func close() -> void:
	if is_queued_for_deletion():
		return
	hide()
	queue_free()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_instance_valid(_test):
		return
	if event is InputEventScreenTouch:
		_pointer(event.index, make_canvas_position_local(event.position), event.pressed, event.canceled)
	elif event is InputEventScreenDrag and event.index == _finger:
		_pointer(event.index, make_canvas_position_local(event.position), true)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_pointer(-1, make_canvas_position_local(event.position), event.pressed)
		elif event is InputEventMouseMotion and _finger == -1:
			_pointer(-1, make_canvas_position_local(event.position), bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT))


func _pointer(id: int, point: Vector2, down: bool, cancelled := false) -> void:
	if _finger == NONE:
		if not down or cancelled:
			return
		for key in _buttons:
			if _buttons[key].has_point(point):
				_selected = key
				_before = _buttons[key]
				_drag_start = _snapshot()
				_offset = point - _before.position
				_finger = id
				_refresh()
				break
	if _finger != id:
		return
	get_viewport().set_input_as_handled()
	if cancelled:
		_end_drag(true)
		return
	var desired := Rect2(point - _offset, _before.size)
	var placed := Layout.place(_buttons, _selected, desired, _zones[_side(point)], _display.scale)
	if placed.has_area():
		_apply(placed)
	else:
		_refresh("That side needs more space.")
	if not down:
		_end_drag()


func _end_drag(cancelled := false) -> void:
	if _finger == NONE:
		return
	if cancelled:
		_apply(_before)
		_write(_drag_start.layout)
	else:
		_remember(_drag_start)
	_finger = NONE
	_drag_start = {}
	_refresh()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_end_drag(true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SKY)
	if _zones.is_empty():
		return
	var mid := size.x * .5
	var road := PackedVector2Array([
		Vector2(mid - 86, 0), Vector2(mid + 86, 0),
		Vector2(mid + size.x * .37, size.y), Vector2(mid - size.x * .37, size.y),
	])
	draw_colored_polygon(road, UI.INK)
	for edge in [0, 1]:
		draw_line(road[edge], road[3 - edge], Color(UI.MINT, .52), 4, true)
	if is_instance_valid(_test):
		return
	draw_dashed_line(Vector2(mid, 0), Vector2(mid, size.y), Color(UI.PAPER, .24), 5, 25)
	for side in 2:
		var rect := _zones[side]
		draw_style_box(_field, rect)
		draw_string(_font, rect.position + Vector2(4, -12), "LEFT SIDE" if side == 0 else "RIGHT SIDE",
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8, 16, UI.PAPER)
	var picked: Rect2 = _buttons[_selected]
	draw_style_box(_outline, picked.grow(5))
