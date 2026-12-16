extends "res://client/ui/room_page.gd"
## A single turntable, even in a twenty-seat room. Keep the selected owner's
## car in view as other drivers change their loadouts or leave the room.
const License := preload("res://client/ui/license.gd")
const Showroom := preload("res://client/ui/showroom.gd")
const Style := preload("res://client/game/driver_style.gd")
var _card := License.new()
var _view: Button
var _cars := {}
var _buttons: Dictionary[int, Button] = {}
var _current := 0
var _shown := []
var _list := UI.column(8)
var _preview := Showroom.new()
var _title := UI.centered(UI.label("", 26, true))
var _spec := UI.centered(UI.label("", 18, true, UI.PURPLE))
var _kit := UI.centered(UI.label("", 17, false, UI.SUBTLE))
var _owner := UI.centered(UI.label("", 21, true))
var _scroll := ScrollContainer.new()


func _build() -> void:
	name = "RoomGarage"
	heading.text = "Live garage"
	var layout := UI.row(18)
	content.add_child(layout)
	var left := UI.column(7)
	left.size_flags_stretch_ratio = 1.27
	layout.add_child(UI.expand(left))
	_preview.custom_minimum_size = Vector2(0, 307)
	left.add_child(_preview)
	left.add_child(_card)
	_card.visible = false
	left.add_child(_title)
	left.add_child(_spec)
	left.add_child(_kit)
	_kit.clip_text = true
	_owner.clip_text = true
	_owner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	left.add_child(_owner)
	var listen := UI.row(10)
	listen.add_child(UI.expand(UI.button("Rev engine", _engine, "Quiet", 51)))
	listen.add_child(UI.expand(UI.button("Try horn", _horn, "Quiet", 51)))
	_view = UI.button("License", _toggle_view, "Quiet", 51)
	listen.add_child(UI.expand(_view))
	left.add_child(listen)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.y = 465
	layout.add_child(UI.expand(_scroll))
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 6)
	_scroll.add_child(UI.expand(margin))
	margin.add_child(_list)
	_current = GameSession.player_id
	tree_exiting.connect(Sound.stop_preview)


func refresh() -> void:
	var players := GameSession.players
	detail.text = "Select a driver. Each crew races its captain’s car."
	if GameSession.options.mods & Rules.GARAGE:
		detail.text = "Random Garage is on. The grid draws new cars at the start."
	elif GameSession.mode == "classic":
		detail.text = "Select any car to spin it, rev the engine or test its horn."
	var owners := {}
	_cars.clear()
	for person in players + GameSession.bots:
		owners[person.id] = person.name
		_cars[person.id] = person
	var names := Crew.distinct_names(owners)
	for id in _buttons.keys():
		if not _cars.has(id):
			_list.remove_child(_buttons[id])
			_buttons[id].queue_free()
			_buttons.erase(id)
	var ids := _cars.keys()
	for i in ids.size():
		var id: int = ids[i]
		var person: Dictionary = _cars[id]
		if not _buttons.has(id):
			var button := UI.button("", _select.bind(id), "Quiet", 66)
			button.name = "Driver%d" % id
			button.add_theme_font_size_override("font_size", 17)
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_list.add_child(button)
			_buttons[id] = button
			var chip := Panel.new()
			chip.name = "Paint"
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
			chip.offset_left = -47
			chip.offset_right = -17
			chip.offset_top = -15
			chip.offset_bottom = 15
			button.add_child(chip)
		var row := _buttons[id]
		_list.move_child(row, i)
		var role := ""
		if id > Crew.MAX_PLAYERS:
			role = "Bot"
		elif not person.online:
			role = "Offline"
		elif Crew.guided(GameSession.mode):
			role = "Blind driver" if person.id == person.team else "Navigator"
		elif GameSession.options.get("event") == "relay":
			role = "First driver" if person.id == person.team else "Relay driver"
		elif GameSession.options.get("event") == "double":
			role = "Front axle" if person.id == person.team else "Rear axle"
		elif GameSession.mode != "classic":
			role = "Captain" if person.id == person.team else "Co-driver"
		if id == GameSession.player_id:
			role = "You" if role.is_empty() else "You · " + role
		row.text = "%s\n%s" % [names[id], Data.cars[person.car].name]
		if not role.is_empty():
			row.text += "  ·  " + role
		row.tooltip_text = row.text
		row.get_node("Paint").add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[person.paint], 13, 2))
	_select(_current if _cars.has(_current) else GameSession.player_id)


func _select(id: int) -> void:
	_current = id
	for key in _buttons:
		_buttons[key].theme_type_variation = &"Primary" if key == id else &"Quiet"
	var owner: Dictionary = _cars[id]
	var model: Dictionary = Data.cars[owner.car]
	var style := int(owner.get("style", 0))
	_owner.text = owner.name
	_view.visible = owner.has("card")
	if _view.visible:
		_card.display(owner.name, owner.card)
	elif _card.visible:
		_toggle_view()
	var appearance := [owner.car, owner.paint, style]
	if _shown == appearance:
		return
	_shown = appearance
	Sound.stop_preview()
	_preview.display(true, owner)
	_title.text = model.name + "   ·   " + Data.PAINT_NAMES[owner.paint]
	_spec.text = "%s   ·   %d km/h   ·   %d kg" % [
		Data.TYPES[owner.car], roundi(model.speed * 3.6), roundi(model.mass * 1000),
	]
	var details := PackedStringArray()
	for key in ["livery", "hat", "face", "glasses"]:
		var pick := Style.read(style, key)
		if pick > 0:
			details.append(Style.CHOICES[key][pick])
	var number := Style.read(style, "number")
	if number > 0:
		details.append("#%02d" % number)
	_kit.text = "Factory look" if details.is_empty() else "  ·  ".join(details)


func _toggle_view() -> void:
	_card.visible = not _card.visible
	_preview.visible = not _card.visible
	_view.text = "Car" if _card.visible else "License"


func _engine() -> void:
	Sound.preview_engine(_cars[_current].car)


func _horn() -> void:
	Sound.driver_horn(_cars[_current])


func gamepad_default() -> Control:
	return _buttons.get(_current, close_button)


func gamepad_cycle(direction: int) -> void:
	var ids := _cars.keys()
	_select(ids[posmod(ids.find(_current) + direction, ids.size())])
	gamepad_default().grab_focus()
