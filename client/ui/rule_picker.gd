extends CenterContainer
## Edit a private copy. The host commits every rule in one versioned command.
signal saved(options: Dictionary)
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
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
	"Coast to slow down. No handbrake.",
	"Elastic ropes link cars in pairs.",
	"Grow 10% with each hit, up to 50%.",
	"Steering flips after a countdown.",
	"Push cars away once every 5s.",
	"Online crews guide a blind steerer.",
	"Take the next car every lap.",
	"Lose a back wheel and pull right.",
	"Feel the road quake every 20s.",
	"Nearby cars pull you toward them.",
	"Keep rivals away without touching.",
	"Listen for rivals when they disappear.",
	"Leave slippery trails for followers.",
	"Bounce on touchdown after a jump.",
	"Lose road width with every lap.",
	"See only the next 32 metres.",
	"Drop crates into the racing line.",
	"Turn back at each lap line.",
	"Slow before standing water.",
	"Soft patches bog your tires down.",
	"Loose sand pulls you off line.",
	"Light cars drift farther in gusts.",
	"Leave a cracking span before it falls.",
	"Coast to save fuel. Stop at mint pads.",
	"Honk by a stranded car to pull it.",
	"Hard slides at speed can burst a tire.",
	"Drive by headlights after sunset.",
	"An equal new split every 15 seconds.",
	"Blind trios relay calls via the middle seat.",
	"Crew handles gears, cooling and repairs.",
	"Let a friend aim the chase camera.",
	"A spectator or bot calls disasters.",
]
const LEVELS := ["Chill", "Quick", "Wild"]
const Guide := preload("res://client/ui/field_guide.gd")
const PAGES := ["Classic", "Risk", "Chaos", "Road", "Crew", "Damage"]
const DAMAGE_PAGE := 5
const DAMAGE_INFO := [
	"Flying parts and battered bodywork. The car keeps its full performance.",
	"Hard hits can puncture a tire, bend the steering or send you rolling. Watch the engine heat.",
	"Tires wear faster and a hard impact can rip off a wheel. A missing wheel costs grip and speed.",
]
const PER_PAGE := 8

var editable := true
var guided := false
var mode := ""
var blocked := 0
var hint := ""
var _human_cars := 2
var _seats := 2
var _offline_bots := 0
var _event_id := ""
var _unavailable := 0
var _draft := {}
var _initial_rounds := 1
var _online := false
var _crew_online := false
var _page := 0
var _tabs: Array[Button] = []
var _rules: GridContainer
var _damage: VBoxContainer
var _presets: Array[Button] = []
var _damage_note: Label
var _pit_note: Label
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
	var header := UI.row(7)
	header.add_child(UI.expand(UI.label("Rules", 23, true)))
	for i in PAGES.size():
		var tab := UI.button(PAGES[i], _show_page.bind(i), "Quiet", 48)
		tab.name = "Page%d" % i
		tab.add_theme_font_size_override("font_size", 16)
		header.add_child(tab)
		_tabs.append(tab)
	_swap = UI.button("", _toggle_swap, "Quiet", 48)
	_swap.name = "HotSwap"
	_swap.add_theme_font_size_override("font_size", 17)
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
	_add_damage(content)
	var bottom := UI.row(11)
	_random = UI.button("Randomize", _shuffle, "", 54)
	_random.name = "Randomize"
	_random.tooltip_text = "Try a mix of two to four modifiers. Review before applying."
	_clear = UI.button("Clear modifiers", _clear_mods, "Quiet", 54)
	_cancel = UI.button("Cancel", back, "Quiet", 54)
	_apply = UI.button("Apply", _save, "Primary", 54)
	_apply.name = "Apply"
	var guide := UI.button("Field guide", func(): Guide.open(self, "damage" if _page == DAMAGE_PAGE else "bots"), "Quiet", 54)
	for button in [_random, _clear, guide, _cancel, _apply]:
		button.add_theme_font_size_override("font_size", 18)
		bottom.add_child(UI.expand(button))
	content.add_child(bottom)
	hide()


func _add_damage(content: VBoxContainer) -> void:
	_damage = UI.column(8)
	_damage.custom_minimum_size.y = 248
	_damage.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(_damage)
	_damage.add_child(UI.label("Vehicle damage", 24, true))
	var row := UI.row(12)
	_damage.add_child(row)
	for i in Rules.DAMAGE_LEVELS.size():
		var button := UI.button(Rules.DAMAGE_LEVELS[i], _set_damage.bind(i), "Quiet", 56)
		button.name = Rules.DAMAGE_LEVELS[i]
		button.tooltip_text = DAMAGE_INFO[i]
		row.add_child(UI.expand(button))
		_presets.append(button)
	_damage_note = UI.label("", 18)
	_damage.add_child(_damage_note)
	_damage.add_child(UI.label("Pit stop", 20, true))
	_pit_note = UI.label("", 17)
	_damage.add_child(_pit_note)


func _set_damage(level: int) -> void:
	if (_event_id == "journey" or _draft.mods & Rules.MECHANIC) and level == 0:
		return
	if editable and level >= 0 and level < Rules.DAMAGE_LEVELS.size():
		_draft.mods = (_draft.mods & Rules.MODIFIER_MASK) | (level * Rules.ARCADE)
		_refresh()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.07, 0.27, 0.77))


func _add_card(index: int) -> void:
	var toggle := UI.button("", _toggle.bind(index), "Quiet", 76)
	toggle.name = "Modifier%d" % index
	var pair := UI.row(4)
	pair.name = "Rule%d" % index
	_rules.add_child(UI.expand(pair))
	pair.add_child(UI.expand(toggle))
	var explain := UI.button("?", func(): Guide.open(self, "rule/%d" % index), "Quiet", 64)
	explain.custom_minimum_size.x = 47
	explain.accessibility_name = "Preview " + Rules.TITLES[index]
	explain.name = "Explain%d" % index
	explain.tooltip_text = explain.accessibility_name
	pair.add_child(explain)
	var layout := UI.row(10)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 18
	layout.offset_right = -14
	toggle.add_child(layout)
	var text := UI.column(-2)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_child(UI.label(Rules.TITLES[index], 22, true))
	var caption := UI.label(DESCRIPTIONS[index], 15, false, Color("584770"))
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(caption)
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


func set_grid(human_cars: int, seats: int, offline_bots := 0) -> void:
	if _human_cars == human_cars and _seats == seats and _offline_bots == offline_bots:
		return
	_human_cars = human_cars
	_seats = seats
	_offline_bots = offline_bots
	if visible and not _draft.is_empty():
		_refresh()


func _one_car() -> bool:
	return _human_cars + (int(_draft.bots) if _online else _offline_bots) < 2


func open(options: Dictionary, shared: bool, can_edit := true, online := false) -> void:
	_online = online
	_crew_online = online and shared and not guided
	editable = can_edit
	_draft = Rules.DEFAULT.merged(options, true)
	_event_id = _draft.get("event", "")
	_unavailable = blocked | Events.blocked(_event_id, shared and not guided)
	for id in _draft.get("playlist", []):
		_unavailable |= Events.blocked(id, shared and not guided)
	_unavailable |= Rules.crew_block(mode if not mode.is_empty() else ("pairs" if _crew_online else "classic"))
	if editable:
		_draft.mods &= ~_unavailable
		if not _crew_online:
			_draft.mods &= ~Rules.BLIND_DRIVER
	_page = 0
	while _page < DAMAGE_PAGE and _draft.mods != 0 and not (_draft.mods & _mask(_page)):
		_page += 1
	_initial_rounds = _draft.rounds
	if online and not _draft.has("level"):
		_draft.level = 1
	_swap.visible = shared and not guided and Events.allows_swap(_event_id)
	for id in _draft.get("playlist", []):
		_swap.visible = _swap.visible and Events.allows_swap(id)
	if not _swap.visible and editable:
		_draft.swap = false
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


func _mask(page: int) -> int:
	if page == DAMAGE_PAGE:
		return Rules.DAMAGE_MASK
	var bits := 0
	for index in range(page * PER_PAGE, (page + 1) * PER_PAGE):
		bits |= Rules.flag(index)
	return bits


func _refresh() -> void:
	var level := Rules.damage_level(_draft.mods)
	_damage.visible = _page == DAMAGE_PAGE
	_damage_note.text = DAMAGE_INFO[level]
	_pit_note.text = ("No service pads on this platform. Damage lasts until the finish." if Events.platform(_event_id)
		else "Stop on a mint service pad beside a checkpoint for two seconds to repair your car.")
	for index in _presets.size():
		var preset := _presets[index]
		preset.disabled = not editable or (index > 0 and bool(_unavailable & (index * Rules.ARCADE)))
		if (_event_id == "journey" or _draft.mods & Rules.MECHANIC) and index == 0:
			preset.disabled = true
		preset.theme_type_variation = &"Primary" if index == level else &"Quiet"
		preset.add_theme_stylebox_override("disabled", UI.shape(UI.HONEY if index == level else UI.SOFT, 16))
		preset.accessibility_name = "%s damage%s" % [preset.name, ", selected" if index == level else ""]
	for index in _tabs.size():
		var tab := _tabs[index]
		var selected := Rules.names(_draft.mods & _mask(index)).size()
		tab.text = "%s %d" % [PAGES[index], selected] if index != DAMAGE_PAGE else Rules.DAMAGE_LEVELS[level]
		tab.theme_type_variation = &"Primary" if index == _page else &"Quiet"
		tab.accessibility_name = "%s modifiers, %d enabled" % [PAGES[index], selected]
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
	if _page == 1 and not _crew_online:
		notes = PackedStringArray(["Blind Driver needs an online crew. Musical Cars changes models on lap 2."])
	if _page == 1 and _unavailable & Rules.NO_BRAKES:
		notes = PackedStringArray(["Split controls keep brake and drift available to every crew."])
	if _page == 2:
		notes = PackedStringArray(["Magnet Cars and Repulsion together attract at range and repel up close."])
	if _page == 3:
		notes = PackedStringArray(["Flood, Mud and Sand affect different stretches. Tap ? to preview any rule."])
	if _page == 4:
		notes = PackedStringArray(["Trust Fall needs Pairs or Trios. Broken Telephone needs Blind trios. Tap ? to see roles."])
	if _draft.mods & Rules.CREW_EXTRAS:
		notes = PackedStringArray(["Crew challenges replace Hot Swap, Blind Driver and each other."])
		if _draft.mods & Rules.TELEPHONE:
			notes = PackedStringArray(["Teams of three. The navigator calls the messenger who repeats it to the driver."])
		if _draft.mods & Rules.MECHANIC:
			notes = PackedStringArray(["The driver gets the wheel. Remote Mechanic needs Arcade or Hardcore damage."])
	if _page == DAMAGE_PAGE and not (_draft.mods & Rules.MECHANIC):
		notes = PackedStringArray(["Every car shares the same damage level."])
	if Events.platform(_event_id):
		notes = PackedStringArray(["This platform has no laps, jumps or pit stops."])
		if _event_id == "seek":
			notes.append("Tiny Trouble is automatic.")
	if Rules.minimum_laps(_draft) > 1:
		notes = PackedStringArray(["Lap changes are active. Races will use at least two laps."])
	if _event_id == "journey":
		notes = PackedStringArray(["Race at least three stages. Damage carries over until you repair on a mint pad."])
	if not hint.is_empty():
		notes = PackedStringArray([hint])
	if _one_car() and Events.needs_rivals(_event_id, _draft.mods):
		var action := "Add a bot above or invite another crew" if _online else "Increase Rivals on the setup screen"
		notes = PackedStringArray(["%s needs two cars. %s." % [Events.rival_requirement(_event_id, _draft.mods), action]])
	if _seats < 2 and (_event_id == "relay" or Rules.needs_crew(_draft)):
		notes = PackedStringArray(["Invite a teammate to share the car. Bots drive their own cars."])
	if notes.is_empty():
		notes.append("Mix any modifiers. Each race keeps the same rules until the finish.")
	_hint.text = "  ".join(notes)
	_clear.disabled = _draft.mods == 0
	for i in _cards.size():
		var button := _cards[i]
		var flag := Rules.flag(i)
		var automatic := _event_id == "seek" and flag == Rules.TINY
		var active := automatic or bool(_draft.mods & flag)
		var incompatible := bool(_unavailable & flag) or (guided and flag == Rules.BLIND_DRIVER)
		var locked := incompatible or (flag == Rules.BLIND_DRIVER and not _crew_online)
		button.get_parent().visible = i / PER_PAGE == _page
		button.visible = i / PER_PAGE == _page
		button.disabled = not editable or automatic or (locked and not active)
		button.theme_type_variation = &"Primary" if active else &"Quiet"
		button.add_theme_stylebox_override("disabled", UI.shape(UI.HONEY if active else UI.SOFT, 16))
		var status: Label = button.get_node("Caption/Status")
		status.text = "ON" if active else "OFF"
		if automatic:
			status.text = "AUTO"
		elif locked:
			status.text = "N/A" if incompatible else ("CREW" if not active else "IDLE")
		elif _one_car() and not active and flag & Rules.RIVAL_MODS:
			status.text = "2 CARS"
		status.add_theme_color_override("font_color", Color.WHITE if active else UI.SUBTLE)
		status.add_theme_stylebox_override("normal", UI.shape(UI.INK if active else UI.PAPER, 12))
		button.accessibility_name = "%s %s. %s" % [Rules.TITLES[i], status.text, DESCRIPTIONS[i]]


func _show_page(index: int) -> void:
	_page = index
	_refresh()


func _rounds(direction: int) -> void:
	var cycles := Protocol.ROUNDS
	_draft.rounds = cycles[posmod(cycles.find(_draft.rounds) + direction, cycles.size())]
	if _event_id == "journey" and _draft.rounds == 1:
		_draft.rounds = 3 if direction > 0 else 10
	_refresh()


func _bots(direction: int) -> void:
	_draft.bots = posmod(_draft.bots + direction, Protocol.MAX_BOTS + 1)
	_refresh()


func _difficulty(direction: int) -> void:
	_draft.level = posmod(_draft.level + direction, LEVELS.size())
	_refresh()


func _toggle(index: int) -> void:
	if not editable or _cards[index].disabled:
		return
	var bit := Rules.flag(index)
	if not (_draft.mods & bit):
		if bit & (Rules.CREW_EXTRAS | Rules.BLIND_DRIVER):
			_draft.mods &= ~(Rules.CREW_EXTRAS | Rules.BLIND_DRIVER)
		if bit & Rules.CREW_EXTRAS:
			_draft.swap = false
		if bit == Rules.MECHANIC and not (_draft.mods & Rules.DAMAGE_MASK):
			_draft.mods |= Rules.ARCADE
	_draft.mods ^= bit
	_refresh()


func _toggle_swap() -> void:
	if not editable or not _swap.visible:
		return
	_draft.swap = not _draft.swap
	if _draft.swap:
		_draft.mods &= ~Rules.CREW_EXTRAS
	_refresh()


func _clear_mods() -> void:
	_draft.mods = (_draft.mods & Rules.DAMAGE_MASK) if _event_id == "journey" else 0
	_refresh()


func _shuffle() -> void:
	# Show the draw to the host before sending it. The same draft works offline.
	var skip := Rules.RIVAL_MODS if _one_car() else 0
	if _seats % 3 != 0:
		skip |= Rules.TELEPHONE
	if _seats < 2:
		skip |= Rules.BLIND_DRIVER | Rules.CREW_EXTRAS
	var indexes := range(Rules.TITLES.size()).filter(func(i): return not _cards[i].disabled and not (Rules.flag(i) & skip))
	if indexes.is_empty():
		return
	var previous: int = _draft.mods
	for attempt in 10:
		indexes.shuffle()
		_draft.mods &= Rules.DAMAGE_MASK
		for i in mini(indexes.size(), randi_range(2, 4)):
			var mask: int = _draft.mods | Rules.flag(indexes[i])
			if Rules.valid_roles(mask, _draft.swap):
				_draft.mods = mask
		if _draft.mods != previous:
			break
	_refresh()


func _save() -> void:
	if editable:
		hide()
		saved.emit(_draft.duplicate())


func back() -> void:
	hide()
	canceled.emit()


func gamepad_default() -> Control:
	for card in _cards:
		if card.visible and not card.disabled:
			return card
	return _tabs[_page]


func gamepad_cycle(direction: int) -> void:
	if editable:
		var selected := _cards.find(get_viewport().gui_get_focus_owner())
		if selected == -1:
			selected = _page * PER_PAGE - direction
		var next := posmod(selected + direction, _cards.size())
		for step in _cards.size():
			if not _cards[next].disabled:
				break
			next = posmod(next + direction, _cards.size())
		_show_page(next / PER_PAGE)
		if _cards[next].disabled:
			_tabs[_page].grab_focus()
		else:
			_cards[next].grab_focus()
	else:
		_show_page(posmod(_page + direction, _tabs.size()))
		_tabs[_page].grab_focus()
