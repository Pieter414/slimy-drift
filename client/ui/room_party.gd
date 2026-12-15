extends "res://client/ui/room_page.gd"
## Split-screen room setup. The primary driver's saved profile is never
## replaced by a guest's session-only name, car or controls.
const LocalParty := preload("res://client/network/local_party.gd")
const Couch := preload("res://client/driving/couch.gd")
const WIDTHS := [50, 202, 191, 307, 150]
const COLORS := [UI.HONEY, UI.MINT, Color("ffa9db"), Color("99ddff")]

var party: LocalParty
var _count: int
var _drivers: Array[Dictionary] = []
var _devices: Array[int] = []
var _rows: Array[HBoxContainer] = []
var _names: Array[LineEdit] = []
var _pads: Array[HBoxContainer] = []
var _cars: Array[HBoxContainer] = []
var _paints: Array[Button] = []
var _count_ui: HBoxContainer
var _info: Label
var _apply: Button
var _remove: Button


func _build() -> void:
	heading.text = "Split screen online"
	detail.text = "Classic   ·   Each local driver takes one seat in this room."
	_count = mini(party.max_seats(), maxi(2, party.guests.size() + 1))
	_devices.assign(party.devices)
	var line := UI.row(16)
	line.add_child(UI.label("Local drivers", 21, true))
	_count_ui = UI.arrows("", _resize.bind(-1), _resize.bind(1))
	_count_ui.custom_minimum_size.x = 192
	line.add_child(_count_ui)
	line.add_child(UI.expand(UI.label("Two can share a keyboard. Add a pad for each extra driver.", 17, false, UI.SUBTLE)))
	content.add_child(line)
	var titles := UI.row(8)
	var captions := ["", "Name", "Controls", "Car", "Paint"]
	for i in captions.size():
		var title := UI.centered(UI.label(captions[i], 17, true, UI.SUBTLE))
		title.custom_minimum_size.x = WIDTHS[i]
		titles.add_child(title)
	content.add_child(titles)
	for i in LocalParty.MAX_LOCAL:
		_build_driver(i)
	_info = UI.centered(UI.label("", 17, false, UI.SUBTLE))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(850, 60)
	content.add_child(_info)
	var footer := UI.row(12)
	_remove = UI.button("Remove guests", _remove_guests, "Quiet")
	_remove.visible = not party.guests.is_empty()
	footer.add_child(UI.expand(_remove))
	_apply = UI.button("Add drivers", _submit, "Primary")
	footer.add_child(UI.expand(_apply))
	content.add_child(footer)
	Input.joy_connection_changed.connect(_hotplug)


func _build_driver(i: int) -> void:
	var driver := {}
	if i <= party.guests.size():
		var id := party.primary.player_id if i == 0 else party.guests[i - 1].player_id
		driver = party.seat(id).duplicate()
	if driver.is_empty():
		var model: String = Data.cars.keys()[i]
		driver = {"name": "P%d" % (i + 1), "car": model, "paint": int(Data.cars[model].paint)}
	_drivers.append(driver)
	var row := UI.row(8)
	row.name = "Driver%d" % (i + 1)
	_rows.append(row)
	content.add_child(row)
	var badge := UI.centered(UI.label("P%d" % (i + 1), 18, true))
	badge.add_theme_stylebox_override("normal", UI.shape(COLORS[i], 12))
	badge.custom_minimum_size.x = WIDTHS[0]
	row.add_child(badge)
	var nickname := LineEdit.new()
	nickname.text = driver.name
	nickname.max_length = 16
	nickname.editable = i > party.guests.size()
	nickname.focus_mode = Control.FOCUS_ALL if nickname.editable else Control.FOCUS_NONE
	nickname.custom_minimum_size.x = WIDTHS[1]
	nickname.add_theme_font_size_override("font_size", 18)
	nickname.text_changed.connect(func(_value): refresh())
	_names.append(nickname)
	row.add_child(nickname)
	var pad := _selector(_device.bind(i, -1), _device.bind(i, 1), WIDTHS[2])
	_pads.append(pad)
	row.add_child(pad)
	var car := _selector(_car.bind(i, -1), _car.bind(i, 1), WIDTHS[3])
	for direction in ["Previous", "Next"]:
		car.get_node(direction).disabled = i == 0
	_cars.append(car)
	row.add_child(car)
	var paint := UI.button("", _paint.bind(i), "Quiet", 46)
	paint.custom_minimum_size.x = WIDTHS[4]
	paint.add_theme_font_size_override("font_size", 17)
	paint.disabled = i == 0
	_paints.append(paint)
	row.add_child(paint)


func _selector(prev: Callable, next: Callable, width: int) -> HBoxContainer:
	var pair := UI.arrows("", prev, next, 16)
	pair.custom_minimum_size.x = width
	pair.add_theme_constant_override("separation", 3)
	for direction in ["Previous", "Next"]:
		pair.get_node(direction).custom_minimum_size.x = 36
	return pair


func _hotplug(_id: int, _connected: bool) -> void:
	refresh.call_deferred()


func _resize(step: int) -> void:
	_count = 2 + posmod(_count - 2 + step, maxi(1, party.max_seats() - 1))
	refresh()


func _device(i: int, direction: int) -> void:
	var available: Array = party.available.call()
	var device: int = available[posmod(available.find(_devices[i]) + direction, available.size())]
	var other := _devices.find(device)
	if other >= 0:
		_devices[other] = _devices[i]
	_devices[i] = device
	refresh()


func _car(i: int, direction: int) -> void:
	var driver := _drivers[i]
	driver.car = Data.next_key(Data.cars, driver.car, direction)
	driver.paint = int(Data.cars[driver.car].paint)
	refresh()


func _paint(i: int) -> void:
	_drivers[i].paint = (int(_drivers[i].paint) + 1) % Data.PAINTS.size()
	refresh()


func refresh() -> void:
	if not is_inside_tree():
		return
	var available: Array = party.available.call()
	_devices.resize(_count)
	for i in _count:
		if _devices[i] not in available or _devices.find(_devices[i]) != i:
			_devices[i] = Couch.NONE
	var error := ""
	for i in LocalParty.MAX_LOCAL:
		_rows[i].visible = i < _count
		if i >= _count:
			continue
		if _devices[i] == Couch.NONE:
			for device in available:
				if device not in _devices:
					_devices[i] = device
					break
		var driver := _drivers[i]
		driver.name = _names[i].text.strip_edges()
		if driver.name.is_empty():
			error = "Enter a name for each driver."
		_pads[i].get_node("Value").text = Couch.label(_devices[i]) if _devices[i] != Couch.NONE else "Missing"
		_cars[i].get_node("Value").text = Data.cars[driver.car].name
		_cars[i].tooltip_text = Data.cars[driver.car].name
		_paints[i].text = Data.PAINT_NAMES[driver.paint]
		_paints[i].add_theme_color_override("font_color", UI.INK)
		_paints[i].add_theme_color_override("font_disabled_color", UI.INK)
		for state in ["normal", "disabled", "hover", "pressed"]:
			_paints[i].add_theme_stylebox_override(state, UI.shape(Data.PAINTS[driver.paint], 13, 2 if state in ["hover", "pressed"] else 0))
	if _count > party.max_seats():
		error = "There are too few room slots. Choose fewer drivers."
	elif Couch.NONE in _devices:
		error = "Connect another controller or reduce the number of drivers."
	elif party.guests.any(func(s): return s.state != "in_room"):
		error = "Waiting for guests to connect…"
	_count_ui.get_node("Value").text = str(_count)
	for direction in ["Previous", "Next"]:
		_count_ui.get_node(direction).disabled = party.max_seats() == 2 and _count == 2
	_apply.text = "Apply changes" if not party.guests.is_empty() else "Add drivers"
	_apply.disabled = not error.is_empty()
	_info.text = error if error else "Change P1’s car in Garage. Guest names stay fixed until they leave.\nReady all starts loading for this screen. Only P1 earns profile rewards."


func _submit() -> void:
	if _apply.disabled:
		return
	if party.configure(_devices, _drivers.slice(0, _count)):
		back()
	else:
		_info.text = "Room changed. Check the seats and try again."


func _remove_guests() -> void:
	if party.configure([Couch.WASD], [_drivers[0]]):
		back()


func gamepad_default() -> Control:
	if not _apply.disabled:
		return _apply
	return close_button if _count_ui.get_node("Next").disabled else _count_ui.get_node("Next")


func gamepad_cycle(direction: int) -> void:
	_resize(direction)
