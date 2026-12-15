extends CenterContainer
## Edit a private copy. The host commits every rule in one versioned command.
signal saved(options: Dictionary)
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Rules := preload("res://client/game/rules.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const DESCRIPTIONS := [
	"Even less grip on every bend.",
	"Float farther over gaps and cliffs.",
	"Triple the force of hard impacts.",
	"Shrink the cars and their hitboxes.",
	"Draw a new car at the starting grid.",
	"Every 30s the last car is out.",
	"Drive backward on a rebuilt course.",
	"Rain, snow, fog and gusts of wind.",
]
const LEVELS := ["Chill", "Quick", "Wild"]

var editable := true
var _draft := {}
var _initial_rounds := 1
var _online := false
var _rules: GridContainer
var _counts: HBoxContainer
var _mode: HBoxContainer
var _level: HBoxContainer
var _swap: Button
var _hint: Label
var _random: Button
var _clear: Button
var _cancel: Button
var _apply: Button
var _cards: Array[Button] = []


func _ready() -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 998
	add_child(panel)
	var content := UI.column(13)
	panel.add_child(content)
	var header := UI.row()
	header.add_child(UI.expand(UI.label("Race rules", 34, true)))
	_swap = UI.button("", _toggle_swap, "Quiet", 48)
	_swap.name = "HotSwap"
	_swap.tooltip_text = "Rotate teammates’ controls three seconds after each lap."
	header.add_child(_swap)
	content.add_child(header)
	var settings := UI.row(22)
	_mode = UI.arrows("", _rounds.bind(-1), _rounds.bind(1), 19)
	_counts = UI.arrows("", _bots.bind(-1), _bots.bind(1), 19)
	_level = UI.arrows("", _difficulty.bind(-1), _difficulty.bind(1), 19)
	_mode.name = "Series"
	_counts.name = "Bots"
	_level.name = "Level"
	var series := UI.labeled("Series", _mode, 64)
	series.size_flags_stretch_ratio = 1.33
	settings.add_child(UI.expand(series))
	settings.add_child(UI.expand(UI.labeled("Bots", _counts, 47)))
	settings.add_child(UI.expand(UI.labeled("Style", _level, 51)))
	content.add_child(settings)
	_hint = UI.centered(UI.label("", 17, true, UI.SUBTLE))
	_hint.clip_text = true
	content.add_child(_hint)
	_rules = GridContainer.new()
	_rules.columns = 2
	_rules.add_theme_constant_override("h_separation", 14)
	_rules.add_theme_constant_override("v_separation", 11)
	content.add_child(_rules)
	for i in Rules.TITLES.size():
		_add_card(i)
	var bottom := UI.row(11)
	_random = UI.button("Randomize", _shuffle, "", 54)
	_random.name = "Randomize"
	_random.tooltip_text = "Try a mix of two to four modifiers. Review before applying."
	_clear = UI.button("Clear modifiers", _clear_mods, "Quiet", 54)
	_cancel = UI.button("Cancel", back, "Quiet", 54)
	_apply = UI.button("Apply", _save, "Primary", 54)
	_apply.name = "Apply"
	for button in [_random, _clear, _cancel, _apply]:
		bottom.add_child(UI.expand(button))
	content.add_child(bottom)
	hide()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.07, 0.27, 0.77))


func _add_card(index: int) -> void:
	var toggle := UI.button("", _toggle.bind(index), "Quiet", 76)
	toggle.name = "Modifier%d" % index
	_rules.add_child(UI.expand(toggle))
	var layout := UI.row(10)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 18
	layout.offset_right = -14
	toggle.add_child(layout)
	var text := UI.column(-2)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_child(UI.label(Rules.TITLES[index], 22, true))
	text.add_child(UI.label(DESCRIPTIONS[index], 16, false, Color("584770")))
	layout.add_child(UI.expand(text))
	var state := UI.centered(UI.label("", 15, true))
	state.name = "Status"
	state.custom_minimum_size = Vector2(57, 32)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	layout.name = "Caption"
	layout.add_child(state)
	for item in toggle.find_children("*", "Control", true, false):
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards.append(toggle)


func open(options: Dictionary, shared: bool, can_edit := true, online := false) -> void:
	_online = online
	editable = can_edit
	_draft = Rules.DEFAULT.merged(options, true)
	_initial_rounds = _draft.rounds
	if online and not _draft.has("level"):
		_draft.level = 1
	_swap.visible = shared
	_swap.disabled = not editable
	_counts.get_parent().visible = online
	_level.get_parent().visible = online
	_cancel.text = "Cancel" if editable else "Done"
	_random.visible = editable
	_clear.visible = editable
	_apply.visible = editable
	_refresh()
	show()
	UI.focus(gamepad_default())


func _refresh() -> void:
	_mode.get_node("Value").text = "Single race" if _draft.rounds == 1 else "GP · %d races" % _draft.rounds
	_counts.get_node("Value").text = str(_draft.bots) if _draft.bots else "Off"
	_level.get_node("Value").text = LEVELS[_draft.get("level", 1)]
	for name_in_row in ["Next", "Previous"]:
		_mode.get_node(name_in_row).disabled = not editable
		_counts.get_node(name_in_row).disabled = not editable
		_level.get_node(name_in_row).disabled = not editable or not _draft.bots
	_swap.text = "Hot Swap  ·  " + ("On" if _draft.swap else "Off")
	_swap.theme_type_variation = &"Primary" if _draft.swap else &"Quiet"
	var notes := PackedStringArray()
	if _draft.rounds != _initial_rounds and _initial_rounds > 1:
		notes.append("Changing series resets GP points.")
	elif _draft.rounds > 1:
		notes.append("Finish each race for GP points.")
	if _online:
		notes.append("Bots fill open grid spots.")
	if _swap.visible:
		notes.append("Hot Swap rotates controls every lap.")
	if notes.is_empty():
		notes.append("Mix any modifiers. Each race keeps the same rules until the finish.")
	_hint.text = "  ".join(notes)
	_clear.disabled = _draft.mods == 0
	for i in _cards.size():
		var button := _cards[i]
		var active := bool(_draft.mods & (1 << i))
		button.disabled = not editable
		button.theme_type_variation = &"Primary" if active else &"Quiet"
		button.add_theme_stylebox_override("disabled", UI.shape(UI.HONEY if active else UI.SOFT, 16))
		var status: Label = button.get_node("Caption/Status")
		status.text = "ON" if active else "OFF"
		status.add_theme_color_override("font_color", Color.WHITE if active else UI.SUBTLE)
		status.add_theme_stylebox_override("normal", UI.shape(UI.INK if active else UI.PAPER, 12))
		button.accessibility_name = "%s %s. %s" % [Rules.TITLES[i], status.text, DESCRIPTIONS[i]]


func _rounds(direction: int) -> void:
	var cycles := Protocol.ROUNDS
	_draft.rounds = cycles[posmod(cycles.find(_draft.rounds) + direction, cycles.size())]
	_refresh()


func _bots(direction: int) -> void:
	_draft.bots = posmod(_draft.bots + direction, Protocol.MAX_BOTS + 1)
	_refresh()


func _difficulty(direction: int) -> void:
	_draft.level = posmod(_draft.level + direction, LEVELS.size())
	_refresh()


func _toggle(index: int) -> void:
	_draft.mods ^= 1 << index
	_refresh()


func _toggle_swap() -> void:
	_draft.swap = not _draft.swap
	_refresh()


func _clear_mods() -> void:
	_draft.mods = 0
	_refresh()


func _shuffle() -> void:
	# Show the draw to the host before sending it. The same draft works offline.
	var indexes := range(Rules.TITLES.size())
	var previous: int = _draft.mods
	while _draft.mods == previous:
		indexes.shuffle()
		_draft.mods = 0
		for i in randi_range(2, 4):
			_draft.mods |= 1 << indexes[i]
	_refresh()


func _save() -> void:
	if editable:
		hide()
		saved.emit(_draft.duplicate())


func back() -> void:
	hide()
	canceled.emit()


func gamepad_default() -> Control:
	return _cards[0] if editable else _cancel


func gamepad_cycle(direction: int) -> void:
	if editable:
		var selected := _cards.find(get_viewport().gui_get_focus_owner())
		_cards[posmod(selected + direction, _cards.size())].grab_focus()
