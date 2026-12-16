extends ColorRect
## A small, controller-only editor for online play without a physical keyboard.
signal closed(saved: bool)
const UI := preload("res://client/ui/widgets.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._:"
var _field: LineEdit
var _preview: Label
var _keys: GridContainer
var _lower := false
var _value := ""
var _masked := false
var _count := UI.label("", 17, true, UI.MINT)
var _extra := ""


func open(field: LineEdit) -> void:
	_field = field
	_value = field.text
	_masked = field.secret
	color = Color(UI.INK, 0.81)
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	center.add_child(card)
	var column := UI.column(12)
	card.add_child(column)
	var code := field.name == "InviteCode"
	var title := field.accessibility_name if field.accessibility_name else field.placeholder_text
	if code:
		title = "Room code"
	elif field.name == "Server":
		title = "Server host"
	elif title.is_empty():
		title = "Private key" if _masked else "Edit text"
	var head := UI.row(10)
	var caption := UI.label(title, 27, true)
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(UI.expand(caption))
	var clear := UI.symbol(UI.button("Clear", _clear, "Quiet", 44), "close")
	head.add_child(clear)
	column.add_child(head)
	var display := PanelContainer.new()
	display.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 14, 0, 11))
	column.add_child(display)
	var line := UI.row()
	display.add_child(line)
	_preview = UI.label("", 24, true, UI.PAPER)
	_preview.clip_text = true
	line.add_child(UI.expand(_preview))
	line.add_child(_count)
	_refresh()
	_keys = GridContainer.new()
	_keys.columns = 8
	_keys.add_theme_constant_override("h_separation", 8)
	_keys.add_theme_constant_override("v_separation", 8)
	column.add_child(_keys)
	for letter in Protocol.CODE_ALPHABET if code else LETTERS:
		var key := UI.button(letter, _type.bind(letter), "Quiet", 49)
		key.custom_minimum_size.x = 65
		_keys.add_child(key)
	if not code:
		var row := UI.row()
		row.add_child(UI.expand(UI.button("Y   Case", _case, "Quiet", 46)))
		_extra = "/" if field.name == "Server" else " "
		var shortcut_hint := "RB   /" if _extra == "/" else "RB   Space"
		row.add_child(UI.expand(UI.button(shortcut_hint, _type.bind(_extra), "Quiet", 46)))
		column.add_child(row)
	var footer := UI.row()
	footer.add_child(UI.expand(UI.button("B   Cancel", close, "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("X   Delete", _erase, "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("Start   Done", _save, "Primary", 51)))
	column.add_child(footer)
	_keys.get_child(0).grab_focus()


func valid_field() -> bool:
	return is_instance_valid(_field) and _field.is_visible_in_tree() and _field.editable


func shortcut(button: JoyButton) -> bool:
	match button:
		JOY_BUTTON_B: close()
		JOY_BUTTON_X: _erase()
		JOY_BUTTON_RIGHT_SHOULDER:
			if _extra:
				_type(_extra)
		JOY_BUTTON_Y: _case()
		JOY_BUTTON_START: _save()
		_: return false
	return true


func _case() -> void:
	if _field.name == "InviteCode":
		return
	_lower = not _lower
	for key in _keys.get_children():
		key.text = key.text.to_lower() if _lower else key.text.to_upper()


func _type(letter: String) -> void:
	if _field.max_length == 0 or _value.length() < _field.max_length:
		_value += letter.to_lower() if _lower else letter
		_refresh()


func _clear() -> void:
	_value = ""
	_refresh()
	_keys.get_child(0).grab_focus()


func _erase() -> void:
	_value = _value.left(-1)
	_refresh()


func _refresh() -> void:
	# A controller overlay is visible to everyone sharing the display.
	var suffix := "•".repeat(mini(_value.length(), 22)) if _masked else _value.right(22)
	_preview.text = ("…" if _value.length() > 22 else "") + suffix + "|"
	_count.text = "%d / %d" % [_value.length(), _field.max_length] if _field.max_length > 0 else ""


func _save() -> void:
	if valid_field():
		_field.text = _value
		_field.caret_column = _value.length()
		_field.text_changed.emit(_value)
	close(true)


func close(saved := false) -> void:
	hide()
	_value = ""
	closed.emit(saved)
	queue_free()
