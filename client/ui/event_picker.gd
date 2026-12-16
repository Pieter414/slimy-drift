extends "res://client/ui/room_page.gd"
## Guests and drivers can explore every event without changing the grid.
## Only an explicit Select commits the highlighted event to the caller.
signal selected(event: String)
const Events := preload("res://client/driving/events.gd")
const Notes := preload("res://client/help/race_notes.gd")
const Preview := preload("res://client/help/preview.gd")
const PER_PAGE := 8
var current := ""
var shared := false
var pairs := false
var editable := true
var couch := false
var _grid := GridContainer.new()
var _apply := UI.button("Select", _choose, "Primary", 54)
var _hint := UI.label("", 17, true, UI.PURPLE)
var _cards: Array[Button] = []
var _title := UI.label("", 26, true)
var _preview := Preview.new()
var _explain := UI.label("", 18)
var _steps := UI.label("", 17, false, UI.SUBTLE)
var _pages := UI.arrows("", _turn.bind(-1), _turn.bind(1), 18)
var _pause := UI.button("Pause preview", _toggle_preview, "Quiet", 45)


func _build() -> void:
	name = "EventPicker"
	heading.text = "Choose an event" if editable else "Browse events"
	close_button.text = "Back"
	var body := UI.row(23)
	content.add_child(body)
	var list := UI.column(11)
	list.custom_minimum_size = Vector2(433, 393)
	body.add_child(UI.expand(list))
	list.add_child(_pages)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 10)
	list.add_child(_grid)
	for i in Events.IDS.size():
		var card := UI.button(Events.TITLES[i], _select.bind(i), "Quiet", 72)
		card.name = "event_" + Events.IDS[i]
		card.add_theme_font_size_override("font_size", 17)
		card.accessibility_name = Events.TITLES[i] + ". " + Events.HELP[i]
		card.tooltip_text = Events.HELP[i]
		_grid.add_child(UI.expand(card))
		_cards.append(card)
	var right := UI.column(7)
	right.custom_minimum_size = Vector2(Preview.W, 393)
	body.add_child(right)
	right.add_child(_preview)
	right.add_child(_title)
	for line: Label in [_explain, _steps]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(line)
	var row := UI.row(16)
	row.add_child(_pause)
	_pause.custom_minimum_size.x = 159
	_pause.add_theme_font_size_override("font_size", 17)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 55
	row.add_child(UI.expand(_hint))
	row.add_child(_apply)
	_apply.custom_minimum_size.x = 181
	_apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(row)
	_select(maxi(0, Events.IDS.find(current)))


func _turn(direction: int) -> void:
	var pages := ceili(float(_cards.size()) / PER_PAGE)
	_select(posmod(Events.IDS.find(current) / PER_PAGE + direction, pages) * PER_PAGE)


func _toggle_preview() -> void:
	_preview.pause(_preview.playing)
	_pause.text = "Play preview" if not _preview.playing else "Pause preview"


func _select(index: int) -> void:
	if index < 0 or index >= Events.IDS.size():
		return
	current = Events.IDS[index]
	var page := index / PER_PAGE
	for i in _cards.size():
		_cards[i].theme_type_variation = &"Primary" if i == index else &"Quiet"
		_cards[i].visible = i / PER_PAGE == page
	var entry := Notes.event_entry(current)
	_pages.get_node("Value").text = "Events %02d–%02d  of  %d" % [
		page * PER_PAGE + 1, mini(_cards.size(), (page + 1) * PER_PAGE), _cards.size()]
	detail.text = entry.badge
	_preview.show_demo(current)
	_title.text = entry.title
	_explain.text = entry.brief
	_steps.text = entry.tip
	_apply.visible = editable
	_apply.disabled = not editable
	_hint.text = "Preview only. Select to change the race." if editable else "Preview only. The room host picks the event."
	if current == "relay" and not shared:
		_hint.text = "Relay needs a shared car. Pick Pairs or Trios online, or share a car in desktop Local play."
		_apply.disabled = true
	elif current == "double" and not (shared and pairs):
		_hint.text = "Double Trouble needs Pairs with two drivers per car or two people sharing one car on desktop."
		_apply.disabled = true
	elif current == "seek" and couch:
		_hint.text = "Hide and Seek needs private screens. Choose solo or a room with friends."
		_apply.disabled = true
	elif current in ["haunted", "sabotage"]:
		_hint.text = "Needs a second lap. A one-lap race will switch to two."
	elif current == "journey":
		_hint.text = "Choose a series of at least three races with Arcade or Hardcore damage."


func _choose() -> void:
	if editable and not _apply.disabled:
		selected.emit(current)


func gamepad_default() -> Control:
	return _cards[Events.IDS.find(current)] if _cards else close_button


func gamepad_cycle(direction: int) -> void:
	_select(posmod(Events.IDS.find(current) + direction, Events.IDS.size()))
	gamepad_default().grab_focus()
