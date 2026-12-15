extends VBoxContainer
## A challenge applies the chosen garage car only when the driver starts it.
signal canceled
signal chosen(driver_id: int)
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Showroom := preload("res://client/ui/showroom.gd")

var _rivals: Array[Dictionary]
var _index := 0
var _model := ""
var _rival: Label
var _target: Label
var _car: Label
var _view := Showroom.new()


func open(rivals: Array[Dictionary]) -> void:
	name = "GhostSetup"
	_rivals = rivals
	_model = Profile.model
	add_theme_constant_override("separation", 8)
	var names := UI.arrows("", _cycle.bind(-1), _cycle.bind(1), 20)
	names.name = "RecordedDriver"
	_rival = names.get_node("Value")
	for key in ["Previous", "Next"]:
		names.get_node(key).disabled = rivals.size() < 2
	add_child(UI.labeled("Ghost", names, 98))
	_target = UI.centered(UI.label("", 18, true, UI.PURPLE))
	add_child(_target)
	_view.custom_minimum_size.y = 159
	add_child(_view)
	var cars := UI.arrows("", _choose.bind(-1), _choose.bind(1), 19)
	cars.name = "ChooseCar"
	_car = cars.get_node("Value")
	add_child(UI.labeled("Your car", cars, 98))
	var actions := UI.row()
	var cancel := UI.button("Cancel", canceled.emit, "Quiet", 49)
	var race := UI.button("Race ghost", _start, "Primary", 49)
	race.name = "StartGhost"
	actions.add_child(UI.expand(cancel))
	actions.add_child(UI.expand(race))
	add_child(actions)
	_cycle(0)
	_choose(0)
	UI.focus(race)


func _cycle(direction: int) -> void:
	_index = posmod(_index + direction, _rivals.size())
	var rival := _rivals[_index]
	_rival.text = rival.driver.name
	_rival.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rival.tooltip_text = rival.driver.name
	_target.text = "%s   ·   %s" % [Data.cars[rival.driver.car].name, Data.format_time(rival.time)]


func _paint() -> int:
	return Profile.paint if _model == Profile.model else int(Data.cars[_model].paint)


func _choose(direction: int) -> void:
	_model = Data.next_key(Data.cars, _model, direction)
	_car.text = Data.cars[_model].name
	_view.display(true, {"car": _model, "paint": _paint(), "style": Profile.style_for(_model)})


func _start() -> void:
	Profile.paint = _paint()
	Profile.model = _model
	Profile.update()
	chosen.emit(_rivals[_index].driver.id)
