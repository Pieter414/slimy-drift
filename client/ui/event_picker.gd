extends "res://client/ui/room_page.gd"
## Guests and drivers can explore every event without changing the grid.
## Only an explicit Select commits the highlighted event to the caller.
signal selected(event: String)
const Events := preload("res://client/driving/events.gd")
const Notes := preload("res://client/help/race_notes.gd")
const Preview := preload("res://client/help/preview.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const PER_PAGE := 8
const SYMBOLS := {
	"": "flag", "wrong_way": "race", "potato": "time", "cops": "driving",
	"arena": "garage", "infection": "heart", "delivery": "workshop", "tandem": "race",
	"relay": "controls", "lava": "wave", "seek": "search", "teams": "friends",
	"chained": "local", "kiri": "garage", "haunted": "replay", "sabotage": "bolt",
	"double": "controls", "crown": "trophy", "convoy": "driving", "bounty": "star",
	"boss": "bolt", "journey": "cup",
}
var current := ""
var shared := false
var pairs := false
var editable := true
var couch := false
var _grid := GridContainer.new()
var _apply := UI.button("Select event", _choose, "Primary", 54)
var _hint := UI.label("", 17, true, UI.PURPLE)
var _cards: Array[Button] = []
var _title := UI.label("", 25, true, UI.PAPER)
var _preview := Preview.new()
var _explain := UI.label("", 17, false, UI.PAPER)
var _steps := UI.label("", 16, false, UI.MINT)
var _pages := UI.arrows("", _turn.bind(-1), _turn.bind(1), 18)
var _pause := UI.button("Pause", _toggle_preview, "Quiet", 45)
var _handheld := false


func _build() -> void:
	name = "EventPicker"
	var profile := get_node("/root/Profile")
	_handheld = profile.handheld
	heading.text = "Choose an event" if editable else "Browse events"
	detail.text = "Current event   ·   " + Events.title(current)
	close_button.text = "Back"
	var body := UI.row(16)
	content.add_child(body)
	var list := UI.column(10)
	list.custom_minimum_size = Vector2(470, 438)
	body.add_child(UI.expand(list))
	list.add_child(_pages)
	for button in ["Previous", "Next"]:
		_pages.get_node(button).accessibility_name = button + " event page"
	_grid.columns = 2
	_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 9)
	_grid.add_theme_constant_override("v_separation", 10)
	list.add_child(_grid)
	for i in Events.IDS.size():
		_add_card(i)

	var theater := PanelContainer.new()
	theater.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 18, 0, 13))
	body.add_child(theater)
	var right := UI.column(7)
	right.custom_minimum_size.x = Preview.W
	theater.add_child(right)
	right.add_child(_preview)
	var title := UI.row(9)
	title.add_child(UI.expand(_title))
	_title.accessibility_live = AccessibilityServer.LIVE_POLITE
	_pause.custom_minimum_size.x = 93
	_pause.add_theme_font_size_override("font_size", 17)
	_pause.accessibility_name = "Pause preview"
	title.add_child(_pause)
	right.add_child(title)
	for line: Label in [_explain, _steps]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(line)
	if not _preview.playing:
		_pause.text = "Play"
		_pause.accessibility_name = "Play preview"

	var row := UI.row(17)
	var guide := UI.button("Field guide", func(): Guide.open(self, "event/" + current), "Quiet", 54)
	row.add_child(UI.symbol(guide, "guide"))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 55
	_hint.accessibility_live = AccessibilityServer.LIVE_POLITE
	row.add_child(UI.expand(_hint))
	row.add_child(_apply)
	_apply.custom_minimum_size.x = 223
	_apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(row)
	_select(maxi(0, Events.IDS.find(current)))


func _add_card(i: int) -> void:
	var id: String = Events.IDS[i]
	var row: Array = Notes.EVENT[id]
	var warning := _requirement(id)
	var card := UI.button("", _activate.bind(i), "Quiet", 82)
	card.name = "event_" + id
	card.size_flags_vertical = SIZE_EXPAND_FILL
	card.accessibility_name = "%s. %s. %s" % [Events.TITLES[i], row[1], Events.HELP[i]]
	card.tooltip_text = warning if warning else Events.HELP[i]
	card.focus_entered.connect(_select.bind(i))
	_grid.add_child(UI.expand(card))
	_cards.append(card)
	var info := UI.row(9)
	card.add_child(info)
	info.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	info.offset_left = 12
	info.offset_right = -9
	var plate := PanelContainer.new()
	plate.size_flags_vertical = SIZE_SHRINK_CENTER
	plate.custom_minimum_size = Vector2(40., 40.)
	plate.add_theme_stylebox_override("panel", UI.shape(UI.INK, 12, 0, 7))
	info.add_child(plate)
	var mark := TextureRect.new()
	mark.texture = UI.icon("lock" if warning else SYMBOLS[id])
	mark.modulate = Color("ffa1ae") if warning else UI.MINT
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plate.add_child(mark)
	var words := UI.column(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UI.label(Events.TITLES[i], 17, true))
	var caption := UI.label(row[1], 15, false, Color("51466e"))
	words.add_child(caption)
	info.add_child(UI.expand(words))
	for item in card.find_children("*", "Control", true, false):
		item.mouse_filter = MOUSE_FILTER_IGNORE


func _activate(index: int) -> void:
	_select(index)
	# Arrow-key and controller users can cross to the action directly,
	# without previewing a different card on the way to the footer.
	if _cards[index].has_focus() and not _cards[index].is_hovered():
		(_pause if _apply.disabled else _apply).grab_focus()


func _turn(direction: int) -> void:
	var pages := ceili(float(_cards.size()) / PER_PAGE)
	_select(posmod(Events.IDS.find(current) / PER_PAGE + direction, pages) * PER_PAGE)


func _toggle_preview() -> void:
	_preview.pause(_preview.playing)
	_pause.text = "Play" if not _preview.playing else "Pause"
	_pause.accessibility_name = _pause.text + " preview"


func _requirement(id: String) -> String:
	if id == "relay" and not shared:
		return "Choose Pairs or Trios in an online room to share a car." if _handheld else (
			"Relay needs a shared car. Pick Pairs or Trios online, or share a car in Local play.")
	if id == "double" and not (shared and pairs):
		return "Double Trouble needs Pairs with two drivers per car." if _handheld else (
			"Choose Pairs with two drivers per car, or share one car between two people in Local play.")
	if id == "seek" and couch:
		return "Hide and Seek needs private screens. Choose solo or a room with friends."
	return ""


func _select(index: int) -> void:
	if index < 0 or index >= Events.IDS.size():
		return
	current = Events.IDS[index]
	var page := index / PER_PAGE
	for i in _cards.size():
		_cards[i].theme_type_variation = &"Primary" if i == index else &"Quiet"
		_cards[i].visible = i / PER_PAGE == page
	var entry := Notes.event_entry(current)
	_pages.get_node("Value").text = "Events %d–%d of %d" % [
		page * PER_PAGE + 1, mini(_cards.size(), (page + 1) * PER_PAGE), _cards.size()]
	_preview.show_demo(current)
	_title.text = entry.title
	_explain.text = entry.brief
	_steps.text = "Tip   ·   " + entry.tip
	var warning := _requirement(current)
	_apply.visible = editable
	_apply.disabled = not editable or not warning.is_empty()
	_apply.text = "Unavailable" if warning else "Select event"
	_apply.accessibility_name = "Select " + entry.title
	_hint.add_theme_color_override("font_color", Color("a22f50") if warning else UI.PURPLE)
	if warning:
		_hint.text = warning
	elif not editable:
		_hint.text = "Preview only. The room host chooses the event."
	elif current in ["haunted", "sabotage"]:
		_hint.text = "This event needs at least two laps. A one-lap race will switch to two."
	elif current == "journey":
		_hint.text = "Race a series of at least three stages with Arcade or Hardcore damage."
	else:
		_hint.text = "Preview any event here before changing the race."


func _choose() -> void:
	if editable and not _apply.disabled:
		selected.emit(current)


func gamepad_default() -> Control:
	return _cards[Events.IDS.find(current)] if _cards else close_button


func gamepad_cycle(direction: int) -> void:
	_select(posmod(Events.IDS.find(current) + direction, Events.IDS.size()))
	gamepad_default().grab_focus()
