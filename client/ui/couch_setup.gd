extends VBoxContainer
## Seat assignments live only for this session. Keep the profile car intact.
signal configured(settings: Dictionary)
const UI := preload("res://client/ui/widgets.gd")
const Couch := preload("res://client/driving/couch.gd")
const Data := preload("res://client/game/catalog.gd")
var _showroom: Control
var _shared := false
var _count := 2
var _devices: Array[int] = []
var _cars: Array[Dictionary] = []
var _mode: HBoxContainer
var _seats: HBoxContainer
var _rows: Array[HBoxContainer] = []
var _models: Array[HBoxContainer] = []
var _hint: Label
var _go: Button


func open(showroom: Control, config: Dictionary) -> void:
	_showroom = showroom
	_shared = config.get("shared", false)
	_devices.assign(config.get("devices", []))
	_count = maxi(2, _devices.size())
	_cars.assign(config.get("drivers", []).duplicate(true))
	add_theme_constant_override("separation", 10)
	_mode = UI.arrows("", _toggle, _toggle)
	add_child(UI.labeled("Mode", _mode, 87))
	_seats = UI.arrows("", _change_count.bind(-1), _change_count.bind(1))
	add_child(UI.labeled("Players", _seats, 87))
	var titles := UI.row()
	titles.add_child(UI.label("     ", 17))
	for title in ["Controls", "Car"]:
		titles.add_child(UI.expand(UI.centered(UI.label(title, 17, true, UI.SUBTLE))))
	add_child(titles)
	for i in 4:
		if i >= _cars.size():
			var default_id: String = Data.cars.keys()[i]
			_cars.append({
				"id": i + 1, "name": "P%d" % (i + 1), "online": true,
				"car": Profile.model if i == 0 else default_id,
				"paint": Profile.paint if i == 0 else int(Data.cars[default_id].paint),
				"style": Profile.style if i == 0 else 0,
			})
		var row := UI.row(8)
		row.name = "Seat%d" % (i + 1)
		add_child(row)
		row.add_child(UI.label("P%d" % (i + 1), 18, true, UI.PURPLE))
		var pad := _arrows(_device.bind(i, -1), _device.bind(i, 1))
		_rows.append(pad)
		pad.size_flags_stretch_ratio = 0.76
		row.add_child(UI.expand(pad))
		var model := _arrows(_car.bind(i, -1), _car.bind(i, 1))
		_models.append(model)
		row.add_child(UI.expand(model))
	_hint = UI.centered(UI.label("", 16, false, UI.SUBTLE))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(370, 82)
	add_child(_hint)
	_go = UI.button("Choose circuit", _accept, "Primary", 56)
	_go.name = "ChooseCircuit"
	add_child(_go)
	Input.joy_connection_changed.connect(_hotplug)
	_refresh()
	_showroom.display(true, _cars[0])
	UI.focus(_go)


func _arrows(prev: Callable, next: Callable) -> HBoxContainer:
	var field := UI.arrows("", prev, next, 16)
	field.add_theme_constant_override("separation", 3)
	for direction in ["Next", "Previous"]:
		field.get_node(direction).custom_minimum_size = Vector2(34, 44)
	return field


func _toggle() -> void:
	_shared = not _shared
	_count = mini(_count, 3) if _shared else _count
	_refresh()
	_showroom.display(true, _cars[0])


func _change_count(step: int) -> void:
	_count = 2 + posmod(_count - 2 + step, 2 if _shared else 3)
	_refresh()


func _hotplug(_id: int, _connected: bool) -> void:
	_refresh.call_deferred()


func _device(index: int, step: int) -> void:
	var values := Couch.available()
	var next := values[posmod(values.find(_devices[index]) + step, values.size())]
	var other := _devices.find(next)
	if other >= 0:
		_devices[other] = _devices[index]
	_devices[index] = next
	_refresh()


func _car(index: int, step: int) -> void:
	var driver := _cars[index]
	driver.car = Data.next_key(Data.cars, driver.car, step)
	driver.paint = Profile.paint if driver.car == Profile.model else int(Data.cars[driver.car].paint)
	driver.style = Profile.style_for(driver.car)
	_showroom.display(true, driver)
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	_mode.get_node("Value").text = "Share one car" if _shared else "Split screen"
	_seats.get_node("Value").text = str(_count)
	var values := Couch.available()
	_devices.resize(_count)
	# New seats use an unassigned pad first, then a keyboard half.
	for i in _count:
		if _devices[i] not in values or _devices.find(_devices[i]) != i:
			_devices[i] = Couch.NONE
	for i in _count:
		if _devices[i] == Couch.NONE:
			for device in values:
				if device not in _devices:
					_devices[i] = device
					break
	_go.disabled = Couch.NONE in _devices
	for i in 4:
		_rows[i].get_parent().visible = i < _count
		if i >= _count:
			continue
		var slot := 0 if _shared else i
		var text := Couch.label(_devices[i])
		_rows[i].get_node("Value").text = text if _devices[i] != Couch.NONE else "Missing"
		_rows[i].tooltip_text = text
		_models[i].get_node("Value").text = Data.cars[_cars[slot].car].name
		_models[i].tooltip_text = Data.cars[_cars[slot].car].name
		for direction in ["Next", "Previous"]:
			_models[i].get_node(direction).disabled = _shared and i != 0
	var lines := PackedStringArray()
	if _go.disabled:
		lines.append("Connect another gamepad to fill each seat.")
	elif _shared:
		lines.append_array(Couch.new(_devices, true).labels())
	else:
		lines.append("Drift  /  Recover  /  Horn  /  Camera  /  Look back")
		if Couch.WASD in _devices:
			lines.append("WASD     Space  /  R  /  H  /  C  /  Q")
		if Couch.ARROWS in _devices:
			lines.append("Arrows     Period  /  Slash  /  Comma  /  M  /  N")
		if _devices.any(func(d): return d >= 0):
			var pad := Profile.pad
			lines.append("Pad    %s / %s / %s / %s / %s" % [pad.label("drift"), pad.label("reset"),
				pad.label("horn"), pad.label("camera"), pad.label("rear")])
	_hint.text = "\n".join(lines)


func _accept() -> void:
	if not _go.disabled:
		configured.emit({"shared": _shared, "devices": _devices.duplicate(), "drivers": _cars.slice(0, _count)})
