extends "res://client/ui/room_page.gd"
## The entire draft and its controller live only while this page is open.
signal launch(heat: Heat)

const Heat := preload("res://client/lab/exhibition.gd")
const Policy := preload("res://client/lab/policy.gd")
const Transfer := preload("res://client/replay/transfer.gd")
const Gallery := preload("res://client/ui/gallery.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const Circuits := preload("res://client/ui/circuit_gallery.gd")
const Garage := preload("res://client/ui/garage_browser.gd")
const Photos := preload("res://client/ui/trip/trip_layout.gd")
const Postcard := preload("res://client/ui/circuit_postcard.gd")
const MODES := ["Race Stage 2", "Race Pro", "Race both", "Watch bots"]
var draft := Heat.Draft.new()
var picker: Gallery
var _transfer := Transfer.new()
var _modes: Array[Button] = []
var _art := Postcard.new()
var _track := UI.button("", _circuits, "", 52)
var _direction := UI.button("", _reverse, "Quiet", 52)
var _distance := UI.centered(UI.label("", 17, true, UI.SUBTLE))
var _match := UI.button("Match cars", _match_cars, "Quiet", 44)
var _cars: Array[Button] = []
var _drivers: Array[Label] = []
var _lanes: Array[Label] = []
var _pace := UI.button("Solo pace", _contact.bind(false), "", 50)
var _traffic := UI.button("Contact", _contact.bind(true), "", 50)
var _rules := UI.centered(UI.label("", 16, false, UI.SUBTLE))
var _policy := UI.label("", 21, true, UI.PAPER)
var _info := UI.label("", 16, false, UI.MINT)
var _import := UI.button("Import .sdbot", _transfer.choose, "Quiet", 50)
var _demo := UI.button("Use demo", _use_demo, "Quiet", 50)
var _start := UI.button("", _launch, "Primary", 62)
var _tip := UI.label("", 17, true, UI.SUBTLE)


func _build() -> void:
	name = "BotLab"
	heading.text = "Bot Lab"
	detail.text = "Stage 2   ·   One lap offline   ·   No records, rewards or replays"
	close_button.text = "Home"
	var help := UI.symbol(UI.button("", func(): Guide.open(self, "bot_lab"), "Quiet", 51), "help")
	help.name = "LabGuide"
	help.accessibility_name = "Bot Lab guide"
	help.tooltip_text = help.accessibility_name
	help.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.size_flags_vertical = SIZE_SHRINK_CENTER
	close_button.add_sibling(help)
	help.get_parent().move_child(help, close_button.get_index())
	var modes := UI.row(8)
	for i in MODES.size():
		var button := UI.button(MODES[i], _select.bind(i), "Quiet", 54)
		button.name = Heat.Mode.keys()[i]
		button.add_theme_font_size_override("font_size", 21)
		modes.add_child(UI.expand(button))
		_modes.append(button)
	content.add_child(modes)
	var body := UI.row(22)
	content.add_child(body)
	var course := UI.column(9)
	course.size_flags_stretch_ratio = .78
	body.add_child(UI.expand(course))
	var selector := UI.row(7)
	_track.name = "Circuit"
	_track.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_track.add_theme_font_size_override("font_size", 20)
	_direction.name = "Direction"
	_direction.add_theme_font_size_override("font_size", 18)
	selector.add_child(UI.expand(UI.symbol(_track, "map", UI.PAPER)))
	selector.add_child(_direction)
	course.add_child(selector)
	course.add_child(_art)
	var browse := UI.button("", _circuits)
	browse.name = "BrowseCircuits"
	browse.focus_mode = FOCUS_NONE
	browse.tooltip_text = "Browse circuits"
	browse.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	browse.add_theme_stylebox_override("hover", UI.shape(Color(UI.HONEY, .15), 0))
	browse.add_theme_stylebox_override("pressed", UI.shape(Color(UI.INK, .32), 0))
	_art.add_child(browse)
	browse.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	course.add_child(_distance)
	_build_grid(body)
	_build_import()
	var footer := UI.row(16)
	_tip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tip.accessibility_live = AccessibilityServer.LIVE_POLITE
	footer.add_child(UI.expand(_tip))
	_start.name = "Launch"
	_start.custom_minimum_size.x = 293
	footer.add_child(_start)
	content.add_child(footer)


func _build_grid(body: HBoxContainer) -> void:
	var grid := UI.column(7)
	body.add_child(UI.expand(grid))
	var top := UI.row(7)
	top.add_child(UI.expand(UI.label("Starting grid", 22, true)))
	var swap := UI.button("Swap lanes", _swap, "Quiet", 44)
	swap.name = "Swap"
	_match.name = "Match"
	for button in [_match, swap]:
		button.add_theme_font_size_override("font_size", 17)
		top.add_child(button)
	grid.add_child(top)
	var cars := UI.column(6)
	cars.custom_minimum_size.y = 3 * 58 + 2 * 6
	cars.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.add_child(cars)
	for seat in Heat.Seat.size():
		var row := UI.row(9)
		var color := Panel.new()
		color.custom_minimum_size = Vector2(14, 34)
		color.size_flags_vertical = SIZE_SHRINK_CENTER
		color.add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[Heat.PAINTS[seat]], 7, 2))
		row.add_child(color)
		var driver := UI.label("", 19, true)
		driver.custom_minimum_size.x = 156
		row.add_child(driver)
		_drivers.append(driver)
		var car := UI.button("", _garage.bind(seat), "Quiet", 58)
		car.name = Heat.Seat.keys()[seat] + "Car"
		car.expand_icon = true
		car.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		car.add_theme_constant_override("icon_max_width", 76)
		car.add_theme_font_size_override("font_size", 18)
		UI.tint(car, Color.WHITE)
		row.add_child(UI.expand(car))
		_cars.append(car)
		var lane := UI.centered(UI.label("", 17, true, UI.SUBTLE))
		lane.custom_minimum_size.x = 50
		row.add_child(lane)
		_lanes.append(lane)
		cars.add_child(row)
	var style := UI.row(8)
	_pace.name = "Pace"
	_traffic.name = "Contact"
	for button in [_pace, _traffic]:
		button.add_theme_font_size_override("font_size", 20)
		style.add_child(UI.expand(button))
	grid.add_child(style)
	grid.add_child(_rules)


func _build_import() -> void:
	_transfer.extension = "sdbot"
	_transfer.description = "Stage 2 driver"
	_transfer.limit = Policy.MAX_BYTES
	_transfer.selected.connect(_load_policy)
	_transfer.status.connect(_error)
	add_child(_transfer)
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 15, 0, 13))
	content.add_child(band)
	var row := UI.row(12)
	band.add_child(row)
	var text := UI.column(1)
	text.add_child(_policy)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_info)
	row.add_child(UI.expand(text))
	_import.name = "Import"
	_import.disabled = not Transfer.can_pick()
	_import.tooltip_text = "Choose a numeric policy pack, up to 32 KiB."
	_demo.name = "Demo"
	for button in [_demo, _import]:
		button.add_theme_font_size_override("font_size", 19)
		row.add_child(button)


func refresh() -> void:
	var selected := draft.policy.kind in Policy.ACTORS and not draft.policy.diagnostic
	_modes[Heat.Mode.DUEL].text = "Race Speed Demon" if selected else MODES[Heat.Mode.DUEL]
	for i in _modes.size():
		_mark(_modes[i], draft.mode == i)
	var route := Data.route(draft.track, draft.reverse)
	_track.text = route.name
	_track.tooltip_text = "Choose circuit: " + route.name
	_direction.text = "Reverse" if draft.reverse else "Forward"
	UI.symbol(_direction, "back" if draft.reverse else "arrow")
	_art.show_track(route)
	_distance.text = "%.2f km   ·   %s   ·   %s" % [route.distance / 1000., Data.jump_count(route), Data.ROUTES[route.id]]
	var grid := draft.grid()
	var slots := draft.slots()
	for seat in _cars.size():
		var car := _cars[seat]
		car.get_parent().visible = seat in grid
		if seat not in grid:
			continue
		var id := draft.models[seat]
		_drivers[seat].text = draft.label(seat)
		_drivers[seat].tooltip_text = draft.label(seat)
		_lanes[seat].text = Heat.LANES[slots.find(str(grid.find(seat)))]
		car.text = Data.cars[id].name
		car.icon = Photos.car_photo(id)
		car.tooltip_text = "Change car for %s: %s" % [draft.label(seat), car.text]
		car.accessibility_name = car.tooltip_text
	_match.tooltip_text = "Use %s for every driver" % Data.cars[draft.models[grid[0]]].name
	_mark(_pace, draft.pace)
	_mark(_traffic, not draft.pace)
	_rules.text = "Independent runs. No contact or moving hazards." if draft.pace else "Live traffic, collisions and moving hazards."
	_policy.text = "Stage 2   /   " + draft.policy.label()
	if not draft.policy.revision:
		_policy.text += "   ·   No pack loaded"
	_info.text = draft.policy.description() if not _import.disabled else "File picker unavailable on this device. Untrained demo only."
	_info.tooltip_text = _info.text
	_demo.visible = not draft.policy.revision.is_empty()
	var watch := draft.mode == Heat.Mode.WATCH
	_start.text = "Watch race" if watch else "Start race"
	UI.symbol(_start, "play" if watch else "flag")
	_tip.add_theme_color_override("font_color", UI.SUBTLE)
	_tip.text = _watch_hint() if watch else "Factory car specs   ·   No catch-up boost"
	if draft.mode == Heat.Mode.PRO:
		_tip.text = "You vs. the original Quick Pro. The Stage 2 driver sits out."
	_tip.tooltip_text = _tip.text


func _watch_hint() -> String:
	if Profile.has_touch_controls():
		return "Tap arrows to follow a car   ·   Auto switches cars   ·   Fast finish speeds up"
	if not Input.get_connected_joypads().is_empty():
		return "LB / RB switch drivers   ·   Y toggles auto camera   ·   A toggles speed"
	return "Arrows switch drivers   ·   Tab toggles auto camera   ·   Space toggles speed"


func _mark(button: Button, active: bool) -> void:
	button.theme_type_variation = &"" if active else &"Quiet"
	button.accessibility_description = "Selected" if active else ""


func _select(mode: Heat.Mode) -> void:
	draft.mode = mode
	refresh()


func _reverse() -> void:
	draft.reverse = not draft.reverse
	refresh()


func _swap() -> void:
	draft.swapped = not draft.swapped
	refresh()


func _match_cars() -> void:
	var grid := draft.grid()
	for seat: int in grid:
		draft.models[seat] = draft.models[grid[0]]
	refresh()


func _contact(enabled: bool) -> void:
	draft.pace = not enabled
	refresh()


func _use_demo() -> void:
	draft.policy = Policy.new()
	refresh()
	_import.grab_focus()


func _load_policy(bytes: PackedByteArray) -> void:
	var policy := Policy.new()
	var result := policy.read(bytes)
	if result != OK:
		_error("Incompatible game or driver version." if result == ERR_UNAVAILABLE
			else "Invalid .sdbot file. Check the original export.")
		return
	draft.policy = policy
	refresh()
	_import.grab_focus()


func _error(message: String) -> void:
	_tip.text = message + " Driver unchanged."
	_tip.tooltip_text = _tip.text
	_tip.add_theme_color_override("font_color", Color("a51b3e"))


func _circuits() -> void:
	var gallery := Circuits.new()
	_open_picker(gallery, _track)
	gallery.selected.connect(func(id: String, reverse: bool):
		draft.track = id
		draft.reverse = reverse
		_close_picker(_track)
	)
	gallery.open(draft.track, 1, {"mods": Rules.REVERSE if draft.reverse else 0})


func _garage(seat: int) -> void:
	var garage := Garage.new()
	garage.preview_paint = Heat.PAINTS[seat]
	_open_picker(garage, _cars[seat])
	garage.picked.connect(func(id: String):
		draft.models[seat] = id
		_close_picker(_cars[seat])
	)
	garage.open(draft.models[seat])


func _open_picker(page: Gallery, button: Button) -> void:
	_page_frame.hide()
	picker = page
	page.catalog_only = true
	page.canceled.connect(_close_picker.bind(button))
	add_child(page)


func _close_picker(button: Button) -> void:
	picker.hide()
	picker.queue_free()
	picker = null
	_page_frame.show()
	refresh()
	button.grab_focus()


func _launch() -> void:
	_transfer.cancel()
	launch.emit(Heat.new(draft))


func resume() -> void:
	show()
	refresh()
	_start.grab_focus()


func back() -> void:
	if picker:
		picker.back()
	else:
		_transfer.cancel()
		canceled.emit()


func gamepad_default() -> Control:
	return _modes[draft.mode]


func gamepad_cycle(direction: int) -> void:
	_select(posmod(draft.mode + direction, _modes.size()))
	gamepad_default().grab_focus()
