extends VBoxContainer
## Customize a single car or review the local driver's career. Locked styles
## can be tried on. Only the explicit save action commits changes to the garage.
signal closed

const UI := preload("res://client/ui/widgets.gd")
const Showroom := preload("res://client/ui/showroom.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const CareerPanel := preload("res://client/ui/career_panel.gd")
const Pad := preload("res://client/ui/sticker_pad.gd")
const TABS := ["Body", "Slime", "Effects", "Stats", "Unlocks", "History", "Trim", "Plate", "Stickers", "Goals"]
const CUSTOMIZE := [0, 1, 2, 6, 7, 8]
const CAREER := [3, 4, 5, 9]
const SLOTS := {
	0: ["livery", "decal", "number"],
	1: ["hat", "face", "glasses"],
	2: ["smoke", "skid", "horn"],
	6: ["kit", "wing", "rim"],
	7: ["first", "second", "number"],
	8: ["decal", "move_x", "move_y"],
}
const TIPS := {
	0: "Drag the car to see both doors.",
	1: "Each car has its own slime outfit.",
	2: "Smoke and skid colors appear on slides.",
	6: "These parts change the look of the car. Handling stays the same.",
	7: "Add initials to print your race number on the plate.",
	8: "Drag the dot to place a sticker on both sides.",
}
var _showroom: Showroom
var _tab := 0
var _draft := 0
var _preview := 0
var _tabs := GridContainer.new()
var _order: Array
var _form := UI.column(9)
var _scene := 0
var _pad: Pad
var _plate: Label
var _hint: Label
var _save: Button
var _choices := {}


func _action(title: String, handler: Callable, kind := "Quiet") -> Button:
	var button := UI.button(title, handler, kind, 48)
	button.add_theme_font_size_override("font_size", 19)
	return button


func open(showroom: Showroom, tab := 0) -> void:
	name = "DriverBook"
	_showroom = showroom
	_draft = Profile.style
	_scene = Profile.garage_scene
	add_theme_constant_override("separation", 11)
	custom_minimum_size = Vector2(390, 506)
	var editing := tab in CUSTOMIZE
	var head := UI.row()
	head.add_child(UI.expand(UI.label("Customize" if editing else "Career", 34, true)))
	var close := _action("Back", back)
	close.name = "Back"
	head.add_child(close)
	add_child(head)
	_order = CUSTOMIZE if editing else CAREER
	_tabs.columns = 3 if editing else 4
	_tabs.add_theme_constant_override("h_separation", 6)
	for index: int in _order:
		var button := _action(TABS[index], _select.bind(index))
		button.custom_minimum_size.y = 44
		if not editing:
			button.add_theme_font_size_override("font_size", 17)
		button.name = TABS[index]
		_tabs.add_child(UI.expand(button))
	add_child(_tabs)
	add_child(_form)
	if editing:
		var footer := UI.row(10)
		var reset := _action("Reset style", _reset)
		reset.name = "ResetStyle"
		footer.add_child(reset)
		_save = UI.symbol(_action("Save style", _apply, "Primary"), "check")
		_save.name = "SaveStyle"
		footer.add_child(UI.expand(_save))
		add_child(footer)
	else:
		_showroom.display(true)
	_select(tab)
	UI.focus(_tabs.get_child(_order.find(tab)))


func back() -> void:
	Sound.stop_preview()
	_showroom.display(true)
	closed.emit()


func gamepad_cycle(direction: int) -> void:
	var index := posmod(_order.find(_tab) + direction, _order.size())
	_select(_order[index])
	_tabs.get_child(index).grab_focus()


func _select(tab: int) -> void:
	Sound.stop_preview()
	_tab = tab
	_pad = null
	_plate = null
	for i in _order.size():
		_tabs.get_child(i).theme_type_variation = "" if _order[i] == tab else "Quiet"
	UI.clear(_form)
	_choices.clear()
	if _tab in CAREER:
		var panel := CareerPanel.new()
		_form.add_child(panel)
		panel.open(CAREER.find(_tab))
		return
	_form.add_child(UI.centered(UI.label(Data.cars[Profile.model].name, 23, true, UI.PURPLE)))
	for slot: String in SLOTS[_tab]:
		var choice := UI.arrows("", _step.bind(slot, -1), _step.bind(slot, 1), 18)
		choice.name = slot
		choice.get_node("Previous").accessibility_name = "Previous " + Style.CAPTIONS[slot]
		choice.get_node("Next").accessibility_name = "Next " + Style.CAPTIONS[slot]
		_choices[slot] = choice.get_node("Value")
		_form.add_child(UI.labeled(Style.CAPTIONS[slot], choice, 100))
	if tab == 0:
		var jump := UI.row()
		jump.add_child(UI.expand(_action("−10", _step.bind("number", -10))))
		jump.add_child(UI.expand(_action("+10", _step.bind("number", 10))))
		_form.add_child(UI.labeled("Tens", jump, 100))
	elif tab == 1:
		_form.add_child(_action("Try a tumble", _tumble))
	elif tab == 2:
		_form.add_child(_action("Test horn", _honk))
	elif tab == 6:
		var room := UI.arrows("", _scenery.bind(-1), _scenery.bind(1), 17)
		room.name = "Decor"
		_form.add_child(UI.labeled("Garage", room, 100))
		_scenery(0)
	elif tab == 7:
		_plate = UI.centered(UI.label("", 24, true, UI.INK))
		_plate.add_theme_stylebox_override("normal", UI.shape(UI.HONEY, 12, 2, 5))
		_form.add_child(_plate)
	elif tab == 8:
		_pad = Pad.new()
		_pad.moved.connect(_place)
		_form.add_child(_pad)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 16, 0, 7))
	_hint = UI.centered(UI.label("", 17, true, UI.PURPLE))
	_hint.name = "Tip"
	_hint.custom_minimum_size.y = 44
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hint)
	_form.add_child(box)
	_preview = _draft
	_refresh()


func _scenery(direction: int) -> void:
	_scene = posmod(_scene + direction, Showroom.Room.NAMES.size())
	_form.find_child("Decor", true, false).get_node("Value").text = Showroom.Room.NAMES[_scene]
	_showroom.scenery(_scene)


func _place(x: int, y: int) -> void:
	# Moving a decal on a stock car immediately previews a star.
	if not Style.read(_draft, "decal"):
		_draft = Style.replace(_draft, "decal", 1)
	_draft = Style.replace(Style.replace(_draft, "move_x", x), "move_y", y)
	_preview = _draft
	_refresh()


func _step(slot: String, step: int) -> void:
	# Only the last inspected slot may temporarily include a locked choice.
	var index := posmod(Style.read(_preview, slot) + step, Style.count(slot))
	_preview = Style.replace(_draft, slot, index)
	var lock := Profile.career.requirement(slot, index, Profile.model)
	if lock.is_empty():
		_draft = _preview
		if slot in ["move_x", "move_y"] and not Style.read(_draft, "decal"):
			_place(Style.read(_draft, "move_x"), Style.read(_draft, "move_y"))
			return
	_refresh(lock)
	if slot == "horn":
		_honk()


func _refresh(lock: Dictionary = {}) -> void:
	for slot: String in _choices:
		var index := Style.read(_preview, slot)
		var label: Label = _choices[slot]
		match slot:
			"number":
				label.text = "#%d" % index if index else "Stock"
			"horn":
				label.text = Data.cars[Style.HORNS[index]].name if index else "Stock"
				label.add_theme_font_size_override("font_size", 14 if label.text.length() > 17 else 18)
			"first", "second":
				label.text = Style.INITIALS[index] if index else "Blank"
			_:
				label.text = Style.CHOICES[slot][index]
		label.add_theme_color_override("font_color", UI.INK)
		if lock.get("slot") == slot:
			label.add_theme_color_override("font_color", Color("b03c62"))
		if slot in ["smoke", "skid"]:
			var tint: Color = Style.TINTS[index] if index else UI.PAPER
			label.add_theme_stylebox_override("normal", UI.shape(tint.lightened(.18), 12, 0, 3))
	var tip: String = TIPS[_tab]
	if _tab == 2 and not Profile.effects:
		tip = "Turn on Tire effects in Graphics to see these colors during races."
	if not lock.is_empty():
		tip = "Preview only  ·  " + lock.goal + " to unlock."
	if _pad:
		_pad.select(Style.offset(_preview))
	if _plate:
		var text := Style.plate(_preview)
		_plate.text = "Stock" if text.is_empty() else text
	_hint.text = tip
	_save.disabled = not lock.is_empty()
	_showroom.preview(_preview, _tab)


func _tumble() -> void:
	_showroom._car.crash(.51, Vector3(.9, 0, .31))
	Sound.effect("spring", .48)


func _honk() -> void:
	Sound.driver_horn({"car": Profile.model, "style": _preview})


func _reset() -> void:
	_draft = 0
	_preview = 0
	_refresh()


func _apply() -> void:
	if _save.disabled:
		return
	Profile.style = _draft
	Profile.garage_scene = _scene
	Profile.update()
	back()
