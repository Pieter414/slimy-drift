extends CenterContainer
## One schedule editor for solo, couch and online. Rules and laps stay in
## race setup. Saving an order never mutates a live cup until Apply.
signal canceled
signal applied(order: Array)

const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")
const LENGTHS := [3, 5, 10]
var order: Array = []
var _selected := 0
var _buttons: Array[Button] = []
var _slot := 0
var _left := UI.column(5)
var _title := UI.label("Championship creator", 34, true)
var _summary := UI.label("", 17, false, UI.SUBTLE)
var _label := UI.label("", 18, true, UI.PURPLE)
var _picture := TextureRect.new()
var _length: HBoxContainer
var _course: HBoxContainer
var _file: HBoxContainer
var _load: Button
var _online := false
var _confirm := false


func _ready() -> void:
	theme = UI.STYLE
	name = "Championship"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 980
	card.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 25, 0, 24))
	add_child(card)
	var body := UI.column(12)
	card.add_child(body)
	body.add_child(_title)
	var split := UI.row(25)
	body.add_child(split)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(404, 436)
	scroll.add_child(UI.expand(_left))
	split.add_child(scroll)
	var right := UI.column(9)
	split.add_child(UI.expand(right))
	_length = UI.arrows("", _size.bind(-1), _size.bind(1))
	right.add_child(UI.labeled("Rounds", _length, 98))
	_picture.custom_minimum_size.y = 145
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	right.add_child(_picture)
	_course = UI.arrows("", _change.bind(-1), _change.bind(1))
	right.add_child(_course)
	right.add_child(UI.centered(_label))
	_file = UI.arrows("", _choose.bind(-1), _choose.bind(1))
	right.add_child(UI.labeled("Preset", _file, 98))
	var files := UI.row()
	_load = UI.button("Load", _restore, "Quiet", 48)
	files.add_child(UI.expand(_load))
	files.add_child(UI.expand(UI.button("Save order", _save, "Quiet", 48)))
	right.add_child(files)
	body.add_child(_summary)
	var footer := UI.row()
	footer.add_child(UI.expand(UI.button("Cancel", back, "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("Random order", func(): applied.emit([]), "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("Use schedule", func(): applied.emit(order.duplicate()), "Primary", 51)))
	body.add_child(footer)


func open(first: String, count: int, schedule: Array, online := false) -> void:
	_online = online
	if count not in LENGTHS:
		count = 3
	order = schedule.duplicate() if schedule.size() == count else []
	if order.is_empty() and first in Data.tracks:
		order.append(first)
	_resize(count)


func _resize(count: int) -> void:
	for id in Data.tracks:
		if id not in order and order.size() < count:
			order.append(id)
	order.resize(count)
	_selected = mini(_selected, count - 1)
	_buttons.clear()
	UI.clear(_left)
	for i in count:
		var button := UI.button("", _select.bind(i), "Quiet", 46)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 20)
		_left.add_child(button)
		_buttons.append(button)
	_refresh()
	UI.focus(gamepad_default())


func _refresh() -> void:
	_confirm = false
	for i in order.size():
		var entry := _buttons[i]
		entry.text = "  %02d     %s" % [i + 1, Data.tracks[order[i]].name]
		entry.theme_type_variation = "Primary" if i == _selected else "Quiet"
	var id: String = order[_selected]
	_picture.texture = Data.preview(id)
	_length.get_node("Value").text = "%d races" % order.size()
	_course.get_node("Value").text = Data.tracks[id].name
	_label.text = "Round %d    ·    %s" % [_selected + 1, Data.ROUTES[id]]
	_load.disabled = _slot not in Profile.championships
	_file.get_node("Value").text = "Slot %d  ·  %s" % [_slot + 1,
		"Empty" if _load.disabled else "%d rounds" % Profile.championships[_slot].size()]
	_summary.text = "Choose a round, then change its circuit. Laps and race rules apply to every round."
	if _online and GameSession.cup.round > 1:
		_summary.text = "Changing the running order starts a fresh championship and clears the standings."


func _select(i: int) -> void:
	_selected = i
	_refresh()


func _size(direction: int) -> void:
	_resize(LENGTHS[posmod(LENGTHS.find(order.size()) + direction, LENGTHS.size())])


func _change(direction: int) -> void:
	order[_selected] = Data.next_key(Data.tracks, order[_selected], direction)
	_refresh()


func _choose(direction: int) -> void:
	_slot = posmod(_slot + direction, 3)
	_refresh()


func _restore() -> void:
	if _slot not in Profile.championships:
		return
	order = Profile.championships[_slot].duplicate()
	_resize(order.size())


func _save() -> void:
	if _slot in Profile.championships and not _confirm and Profile.championships[_slot] != order:
		_summary.text = "Save again to replace slot %d." % [_slot + 1]
		_confirm = true
		return
	Profile.championships[_slot] = order.duplicate()
	Profile.save()
	_refresh()
	_summary.text = "Saved to slot %d. Load it from any race setup." % [_slot + 1]


func gamepad_default() -> Control:
	return _buttons[_selected]


func gamepad_cycle(direction: int) -> void:
	_select(posmod(_selected + direction, order.size()))
	gamepad_default().grab_focus()


func back() -> void:
	canceled.emit()
