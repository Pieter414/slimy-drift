extends VBoxContainer
## Customize a single car or review the local driver's career. Locked styles
## can be tried on. Only the explicit save action commits changes to the garage.
signal closed

const UI := preload("res://client/ui/widgets.gd")
const Showroom := preload("res://client/ui/showroom.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const CareerPanel := preload("res://client/ui/career_panel.gd")
const TABS := ["Body", "Slime", "Effects", "Stats", "Unlocks", "History"]
const SLOTS := [
	["livery", "decal", "number"],
	["hat", "face", "glasses"],
	["smoke", "skid", "horn"],
]
const TIPS := [
	"Drag the car to see both doors.",
	"Each car has its own slime outfit.",
	"Smoke and skid colors appear on slides.",
]
var _showroom: Showroom
var _tab := 0
var _draft := 0
var _preview := 0
var _tabs := UI.row(8)
var _form := UI.column(12)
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
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(390, 506)
	var editing := tab < 3
	var head := UI.row()
	head.add_child(UI.expand(UI.label("Customize" if editing else "Career", 34, true)))
	var close := _action("Back", back)
	close.name = "Back"
	head.add_child(close)
	add_child(head)
	var offset := 0 if editing else 3
	for i in 3:
		var index := i + offset
		var button := _action(TABS[index], _select.bind(index))
		button.name = TABS[index]
		_tabs.add_child(UI.expand(button))
	add_child(_tabs)
	add_child(_form)
	if editing:
		var footer := UI.row(10)
		var reset := _action("Reset style", _reset)
		reset.name = "ResetStyle"
		footer.add_child(reset)
		_save = _action("Save style", _apply, "Primary")
		_save.name = "SaveStyle"
		footer.add_child(UI.expand(_save))
		add_child(footer)
	else:
		_showroom.display(true)
	_select(tab)
	UI.focus(_tabs.get_child(tab % 3))


func back() -> void:
	Sound.stop_preview()
	_showroom.display(true)
	closed.emit()


func gamepad_cycle(direction: int) -> void:
	var offset := 0 if _tab < 3 else 3
	_select(offset + posmod(_tab + direction, 3))
	_tabs.get_child(_tab % 3).grab_focus()


func _select(tab: int) -> void:
	Sound.stop_preview()
	_tab = tab
	for i in 3:
		_tabs.get_child(i).theme_type_variation = "" if i == tab % 3 else "Quiet"
	UI.clear(_form)
	_choices.clear()
	if _tab >= 3:
		var panel := CareerPanel.new()
		_form.add_child(panel)
		panel.open(_tab - 3)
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


func _step(slot: String, step: int) -> void:
	# Only the last inspected slot may temporarily include a locked choice.
	var index := posmod(Style.read(_preview, slot) + step, Style.count(slot))
	_preview = Style.replace(_draft, slot, index)
	var lock := Profile.career.requirement(slot, index)
	if lock.is_empty():
		_draft = _preview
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
		tip = "Turn on Tire effects in Display to see these colors during races."
	if not lock.is_empty():
		tip = "Preview only  ·  " + lock.goal + " to unlock."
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
	Profile.update()
	back()
