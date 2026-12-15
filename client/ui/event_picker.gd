extends "res://client/ui/room_page.gd"
## One tap to preview the objective, a second explicit action to commit it.
signal selected(event: String)
const Events := preload("res://client/driving/events.gd")
const CATEGORIES := ["Race", "Head-on", "Survival", "Chase", "Arena", "Tag", "Cargo", "Skill", "Co-op", "Survival", "Tag", "Teams"]
var current := ""
var shared := false
var editable := true
var couch := false
var _grid := GridContainer.new()
var _apply := UI.button("Select", _choose, "Primary", 54)
var _hint := UI.label("", 19, false)
var _cards: Array[Button] = []


func _build() -> void:
	name = "EventPicker"
	heading.text = "Choose an event" if editable else "Race event"
	close_button.text = "Back"
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 10)
	content.add_child(_grid)
	for i in Events.IDS.size():
		var card := UI.button(Events.TITLES[i], _select.bind(i), "Quiet", 77)
		card.name = "event_" + Events.IDS[i]
		card.add_theme_font_size_override("font_size", 21)
		card.accessibility_name = Events.TITLES[i] + ". " + Events.HELP[i]
		card.tooltip_text = Events.HELP[i]
		card.disabled = not editable
		var strip := ColorRect.new()
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.color = [UI.MINT, UI.HONEY, Color("ff859a")][i % 3]
		strip.position = Vector2(22, 60)
		strip.size = Vector2(35 + 8 * (i / 3), 4)
		card.add_child(strip)
		_grid.add_child(UI.expand(card))
		_cards.append(card)
	var row := UI.row(22)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(540, 65)
	row.add_child(UI.expand(_hint))
	row.add_child(_apply)
	_apply.custom_minimum_size.x = 208
	_apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(row)
	_select(Events.IDS.find(current))


func _select(index: int) -> void:
	current = Events.IDS[index]
	for i in _cards.size():
		_cards[i].theme_type_variation = &"Primary" if i == index else &"Quiet"
	detail.text = "%s    /    %s" % [CATEGORIES[index].to_upper(), Events.title(current)]
	_hint.text = Events.HELP[index]
	_apply.visible = editable
	_apply.disabled = not editable
	if current == "relay" and not shared:
		_hint.text = "Relay needs a shared car. Pick Pairs or Trios online, or share a car in desktop Local play."
		_apply.disabled = true
	elif current == "seek" and couch:
		_hint.text = "Hide and Seek needs private screens. Choose solo or a room with friends."
		_apply.disabled = true


func _choose() -> void:
	if editable and not _apply.disabled:
		selected.emit(current)


func gamepad_default() -> Control:
	return _cards[Events.IDS.find(current)] if editable and _cards else close_button


func gamepad_cycle(direction: int) -> void:
	if editable:
		_select(posmod(Events.IDS.find(current) + direction, Events.IDS.size()))
		gamepad_default().grab_focus()
