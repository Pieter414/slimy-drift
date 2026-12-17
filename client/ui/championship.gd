extends Control
## One schedule editor for solo, couch and online. Rules and laps stay in
## race setup. Saving an order never mutates a live cup until Apply.
signal canceled
signal applied(order: Array)

const Plan := preload("res://client/game/cup_plan.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")
const Gallery := preload("res://client/ui/circuit_gallery.gd")
const LENGTHS := [3, 5, 10]
var order: Array = []
var playlist: Array = []
var knockout := false
var _options := {}
var _crew := "classic"
var _screen := false
var _event: HBoxContainer
var _format: Button
var _selected := 0
var _buttons: Array[Button] = []
var _slot := 0
var _left := UI.column(5)
var _title := UI.label("Championship creator", 34, true)
var _summary := UI.label("", 17, false, UI.SUBTLE)
var _label := UI.label("", 18, true, UI.PURPLE)
var _picture := TextureRect.new()
var _length: HBoxContainer
var _center := CenterContainer.new()
var _course := UI.button("", _browse, "Quiet", 48)
var _gallery: Gallery
var _file: HBoxContainer
var _load: Button
var _online := false
var _confirm := false


func _ready() -> void:
	theme = UI.STYLE
	name = "Championship"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_center)
	_center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 980
	card.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 25, 0, 24))
	_center.add_child(card)
	var body := UI.column(8)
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
	var right := UI.column(7)
	split.add_child(UI.expand(right))
	_length = UI.arrows("", _size.bind(-1), _size.bind(1))
	var top := UI.row(8)
	top.add_child(UI.expand(_length))
	_format = UI.button("Points", _toggle, "Quiet", 46)
	_format.custom_minimum_size.x = 174
	top.add_child(_format)
	right.add_child(top)
	_picture.custom_minimum_size.y = 115
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	right.add_child(_picture)
	_course.name = "BrowseCircuits"
	_course.tooltip_text = "Browse circuits for this round"
	UI.symbol(_course, "map")
	right.add_child(_course)
	right.add_child(UI.centered(_label))
	_event = UI.arrows("", _pick.bind(-1), _pick.bind(1), 18)
	_event.name = "RoundEvent"
	right.add_child(UI.labeled("Event", _event, 74))
	_file = UI.arrows("", _choose.bind(-1), _choose.bind(1))
	right.add_child(UI.labeled("Preset", _file, 98))
	var files := UI.row()
	_load = UI.button("Load", _restore, "Quiet", 48)
	files.add_child(UI.expand(_load))
	files.add_child(UI.expand(UI.button("Save order", _save, "Quiet", 48)))
	right.add_child(files)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size.y = 48
	body.add_child(_summary)
	var footer := UI.row()
	footer.add_child(UI.expand(UI.button("Cancel", back, "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("Random order", func(): applied.emit([]), "Quiet", 51)))
	footer.add_child(UI.expand(UI.button("Use schedule", func(): applied.emit(order.duplicate()), "Primary", 51)))
	body.add_child(footer)


func open(first: String, count: int, schedule: Array, online := false, options := {}, crew := "classic", shared_screen := false) -> void:
	_online = online
	_options = options.duplicate(true)
	_crew = crew
	_screen = shared_screen
	knockout = options.get("knockout", false)
	playlist = options.get("playlist", []).duplicate()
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
	while playlist.size() < count:
		playlist.append(_options.get("event", ""))
	playlist.resize(count)
	_selected = mini(_selected, count - 1)
	_buttons.clear()
	UI.clear(_left)
	for i in count:
		var button := UI.button("", _select.bind(i), "Quiet", 61)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 17)
		_left.add_child(button)
		_buttons.append(button)
	_refresh()
	UI.focus(gamepad_default())


func _refresh() -> void:
	_confirm = false
	for i in order.size():
		var entry := _buttons[i]
		entry.text = "  %02d     %s\n           %s" % [i + 1, Data.tracks[order[i]].name, Events.title(playlist[i])]
		entry.theme_type_variation = "Primary" if i == _selected else "Quiet"
	var id: String = order[_selected]
	_picture.texture = Data.preview(id)
	_length.get_node("Value").text = "%d races" % order.size()
	_course.text = Data.tracks[id].name + "    ›"
	_label.text = "Round %d    ·    %s" % [_selected + 1, Data.ROUTES[id]]
	_event.get_node("Value").text = Events.title(playlist[_selected])
	_format.disabled = _crew != "classic" or "teams" in playlist or "journey" in playlist
	_format.text = "Knockout" if knockout else "Points GP"
	_format.theme_type_variation = "Primary" if knockout else "Quiet"
	_format.tooltip_text = "Qualify by points, then win your semifinal and the final." if not _format.disabled else "Knockout needs individual cars and individual scoring."
	for key in ["Previous", "Next"]:
		_event.get_node(key).disabled = _options.get("event") == "journey"
	_load.disabled = _slot not in Profile.championships
	_file.get_node("Value").text = "Slot %d  ·  %s" % [_slot + 1,
		"Empty" if _load.disabled else "%d rounds" % Profile.championships[_slot].size()]
	_summary.text = "Choose a round, then its circuit and event. Only events compatible with your rules appear. Tap Points GP for knockout."
	if knockout:
		_summary.text = "Top four by points reach the semis. Beat your rival to reach the final. Everyone else can still race as a wildcard."
	elif _format.disabled:
		_summary.text = "Points GP. Knockout needs individual cars and scoring. Relay and Double Trouble require a shared car."
	if "journey" in playlist:
		_summary.text = "Impossible Journey carries damage between stages. Choose another event in race setup to mix the schedule."
	if _online and GameSession.cup.round > 1:
		_summary.text += " Changing the plan resets scores."


func _toggle() -> void:
	if not _format.disabled:
		knockout = not knockout
		_refresh()


func _allowed(id: String) -> bool:
	if id == "journey" or _options.get("event", "") == "journey":
		return id == _options.get("event", "")
	return Plan.available(id, _crew, _screen, knockout) and not (int(_options.get("mods", 0)) & Events.blocked(id, _crew in ["pairs", "trios"])) and (not _options.get("swap", false) or Events.allows_swap(id))


func _pick(direction: int) -> void:
	var index := Events.IDS.find(playlist[_selected])
	for step in Events.IDS.size():
		index = posmod(index + direction, Events.IDS.size())
		var id: String = Events.IDS[index]
		if _allowed(id):
			playlist[_selected] = id
			_refresh()
			_summary.text = Events.tip(id)
			if _online and GameSession.cup.round > 1:
				_summary.text += " Changing the plan resets scores."
			break


func apply_to(settings: Dictionary, routes: Array) -> void:
	settings.rounds = order.size()
	settings.schedule = routes.duplicate()
	settings.event = playlist[0]
	settings.erase("playlist")
	settings.erase("knockout")
	if playlist.count(playlist[0]) != playlist.size():
		settings.playlist = playlist.duplicate()
		if _online and settings.playlist == GameSession.options.get("playlist", []) and routes == GameSession.cup.get("schedule", []) and knockout == GameSession.options.get("knockout", false):
			settings.event = GameSession.options.event
	if knockout:
		settings.knockout = true


func _select(i: int) -> void:
	_selected = i
	_refresh()


func _size(direction: int) -> void:
	_resize(LENGTHS[posmod(LENGTHS.find(order.size()) + direction, LENGTHS.size())])


func _browse() -> void:
	if _gallery:
		return
	_center.hide()
	_gallery = Gallery.new()
	add_child(_gallery)
	var options := _options.duplicate()
	options.event = playlist[_selected]
	_gallery.open(order[_selected], GameSession.laps if _online else _options.get("laps", Profile.laps),
		options, true, false, true)
	_gallery.canceled.connect(_close_gallery)
	_gallery.selected.connect(func(id: String, _reverse: bool):
		if id in Data.tracks:
			order[_selected] = id
			_refresh()
		_close_gallery()
	)


func _close_gallery() -> void:
	_gallery.hide()
	_gallery.queue_free()
	_gallery = null
	_center.show()
	_course.grab_focus()


func _choose(direction: int) -> void:
	_slot = posmod(_slot + direction, 3)
	_refresh()


func _restore() -> void:
	if _slot not in Profile.championships:
		return
	var saved: Dictionary = Profile.cup_events.get(_slot, {})
	if saved:
		var prev := knockout
		knockout = saved.knockout
		if (knockout and _crew != "classic") or not saved.playlist.all(_allowed):
			knockout = prev
			_summary.text = "This plan needs a different crew, event or rule set. Try loading it with classic rules."
			return
		playlist = saved.playlist.duplicate()
	else:
		playlist.clear()
	order = Profile.championships[_slot].duplicate()
	_resize(order.size())


func _save() -> void:
	var saved := {"playlist": playlist.duplicate(), "knockout": knockout}
	if _slot in Profile.championships and not _confirm and (Profile.championships[_slot] != order or Profile.cup_events.get(_slot, {}) != saved):
		_summary.text = "Save again to replace slot %d." % [_slot + 1]
		_confirm = true
		return
	Profile.championships[_slot] = order.duplicate()
	Profile.cup_events[_slot] = saved
	Profile.save()
	_refresh()
	_summary.text = "Saved to slot %d. Load it from any race setup." % [_slot + 1]


func gamepad_default() -> Control:
	return _gallery.gamepad_default() if _gallery else _buttons[_selected]


func gamepad_cycle(direction: int) -> void:
	if _gallery:
		_gallery.gamepad_cycle(direction)
		return
	_select(posmod(_selected + direction, order.size()))
	gamepad_default().grab_focus()


func back() -> void:
	if _gallery:
		_gallery.back()
	else:
		canceled.emit()
