extends Control
signal play_solo
signal play_online
signal open_replays
signal open_settings
signal open_guide
signal open_workshop
signal garage_closed

const CupPlan := preload("res://client/game/cup_plan.gd")
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Courses := preload("res://client/ui/course_picker.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const RulePicker := preload("res://client/ui/rule_picker.gd")
const Events := preload("res://client/driving/events.gd")
const EventPicker := preload("res://client/ui/event_picker.gd")
const Rules := preload("res://client/game/rules.gd")
const Planner := preload("res://client/ui/championship.gd")
const CouchSetup := preload("res://client/ui/couch_setup.gd")
const License := preload("res://client/ui/license.gd")
const DriverBook := preload("res://client/ui/driver_book.gd")
const GarageBrowser := preload("res://client/ui/garage_browser.gd")
const GarageGuide := preload("res://client/game/garage_guide.gd")
const DIFFICULTY := ["Chill", "Quick", "Wild"]
var planner: Planner
var _plan: Button
var picker := RulePicker.new()
var _page := "home"
var _local := false
var _seats := {}
var _options := Rules.DEFAULT.duplicate()
var _local_options := Rules.DEFAULT.duplicate()
var _rules: Button
var _event: Button
var event_picker: EventPicker
var drill_page: Control
var _drill_request := {}
var _local_rivals := -1
var _from_room := false
var _course: Courses
var _best: Label
var _rivals: HBoxContainer
var _level: HBoxContainer
var _swatches: Array[Button] = []
var _model: HBoxContainer
var _stats: VBoxContainer
var _paint_name: Label
var _advice: PanelContainer
var _browser: GarageBrowser


func _ready() -> void:
	add_child(picker)
	picker.saved.connect(_save_rules)
	picker.canceled.connect(_close_rules)
	resized.connect(_layout)
	_home()


func _layout() -> void:
	var portrait := size.y > size.x
	%Layout.vertical = portrait
	%Layout.add_theme_constant_override("separation", 2 if portrait else 54)
	%Hero.add_theme_constant_override("separation", -18 if portrait else -38)
	%Logo.visible = not portrait or _page == "home"
	%Logo.custom_minimum_size = Vector2(456, 196) if portrait else Vector2(560, 272)
	%Car.custom_minimum_size = Vector2(456, 268) if portrait else Vector2(560, 365)
	if _page in ["garage", "browse"]:
		%Logo.custom_minimum_size.y = 209
		%Hero.add_theme_constant_override("separation", -17)


func _begin(id: String) -> void:
	if _advice:
		%Hero.remove_child(_advice)
		_advice.queue_free()
		_advice = null
	_browser = null
	_page = id
	_swatches.clear()
	UI.clear(%Page)
	%Page.add_theme_constant_override("separation", 16 if id == "home" else 11)
	_layout()


func _home() -> void:
	_local = false
	_begin("home")
	%Car.display()
	%Page.add_child(UI.centered(UI.label("Let’s race!", 39, true)))
	var car_name := UI.centered(UI.label(_profile_name(), 20, false, UI.SUBTLE))
	%Page.add_child(car_name)
	var solo := _icon_button("Solo race", "flag", _solo, "Primary", 67)
	solo.name = "Solo"
	%Page.add_child(solo)
	UI.focus(solo)
	var online := _icon_button("Play online", "globe", play_online.emit, "", 67)
	online.name = "Online"
	%Page.add_child(online)
	var other := UI.row(12)
	other.add_child(UI.expand(_icon_button("Garage", "garage", garage, "Quiet", 55)))
	other.add_child(UI.expand(_icon_button("Settings", "settings", open_settings.emit, "Quiet", 55)))
	%Page.add_child(other)
	var party := UI.row(12)
	if not Profile.handheld:
		var couch := _icon_button("Local play", "gamepad", _couch, "Quiet", 55)
		couch.name = "Local"
		party.add_child(UI.expand(couch))
	var replay := _icon_button("Replays", "replay", open_replays.emit, "Quiet", 55)
	replay.name = "Replays"
	party.add_child(UI.expand(replay))
	%Page.add_child(party)
	var guide := UI.button("How to play", open_guide.emit, "Quiet", 49)
	guide.name = "Guide"
	guide.add_theme_font_size_override("font_size", 19)
	var more := UI.row(12)
	var workshop := UI.button("Track workshop", open_workshop.emit, "Quiet", 49)
	workshop.name = "Workshop"
	workshop.add_theme_font_size_override("font_size", 19)
	more.add_child(UI.expand(workshop))
	more.add_child(UI.expand(guide))
	%Page.add_child(more)
	var book := UI.button("Field guide    ·    Events & rules", func(): Guide.open(self, "event/"), "Quiet", 48)
	book.name = "FieldGuide"
	%Page.add_child(book)


func _profile_name() -> String:
	return "%s   ·   %s" % [Data.cars[Profile.model].name, Data.PAINT_NAMES[Profile.paint]]


func _icon_button(title: String, icon_id: String, handler: Callable, kind: String, height: int) -> Button:
	var b := UI.button(title, handler, kind, height)
	b.icon = load("res://client/ui/art/" + icon_id + ".svg")
	b.add_theme_constant_override("h_separation", 12)
	return b


func _header(title: String) -> void:
	var h := UI.row()
	h.add_child(UI.expand(UI.label(title, 34, true)))
	h.add_child(UI.button("Back", back, "Quiet", 46))
	%Page.add_child(h)


func _couch() -> void:
	if Profile.handheld:
		_home()
		return
	_begin("seats")
	_header("Local play")
	var setup := CouchSetup.new()
	%Page.add_child(setup)
	setup.open(%Car, _seats)
	setup.configured.connect(func(seats):
		_seats = seats
		_solo(true)
	)


func _solo(local := false) -> void:
	local = local and not Profile.handheld
	_local = local
	_begin("solo")
	%Page.add_theme_constant_override("separation", 8)
	if local:
		%Car.display(false, _seats.drivers[0])
		_local_rivals = mini(Profile.rivals if _local_rivals < 0 else _local_rivals, _max_rivals())
	else:
		%Car.display()
	if local and not _seats.shared:
		_local_options.swap = false
		if _local_options.get("event") in ["relay", "double"]:
			Events.choose(_local_options, "")
	elif local:
		if _local_options.get("event") == "double" and _seats.devices.size() != 2:
			Events.choose(_local_options, "", true)
		_local_options.mods &= ~Events.blocked(_local_options.get("event", ""), true)
	if local:
		var mode := _plan_mode()
		for id in _local_options.get("playlist", []):
			if not CupPlan.available(id, mode, true, false):
				_local_options.erase("playlist")
				break
			_local_options.mods &= ~Events.blocked(id, _seats.shared)
		if mode != "classic":
			_local_options.erase("knockout")
	_header("Local play" if local else "Solo race")
	_course = Courses.new()
	%Page.add_child(_course)
	_course.selected.connect(_choose_course)
	_course._preview.custom_minimum_size.y = 94
	_event = UI.button("", _events, "", 46)
	_event.name = "Event"
	_event.add_theme_font_size_override("font_size", 20)
	var event_row := UI.row(7)
	event_row.add_child(UI.expand(_event))
	if not local:
		var drill := UI.button("Practice", _drills, "Quiet", 46)
		drill.add_theme_font_size_override("font_size", 17)
		drill.name = "Practice"
		event_row.add_child(drill)
	%Page.add_child(event_row)
	_rules = UI.button("Race rules", _edit_rules, "Quiet", 47)
	_rules.name = "RaceRules"
	_rules.add_theme_font_size_override("font_size", 19)
	var line := UI.row(8)
	line.add_child(UI.expand(_rules))
	_plan = UI.button("Plan GP", _plan_cup, "Quiet", 47)
	_plan.add_theme_font_size_override("font_size", 18)
	line.add_child(_plan)
	%Page.add_child(line)
	_rivals = UI.arrows("", _change_rivals.bind(-1), _change_rivals.bind(1))
	%Page.add_child(UI.labeled("Rivals", _rivals))
	_level = UI.arrows("", _change_level.bind(-1), _change_level.bind(1))
	%Page.add_child(UI.labeled("Rival style", _level))
	_best = UI.centered(UI.label("", 18, false, UI.SUBTLE))
	%Page.add_child(_best)
	var start := UI.button("Start race", play_solo.emit, "Primary", 63)
	start.name = "Start"
	%Page.add_child(start)
	UI.focus(start)
	_choose_course(Profile.track, Profile.laps)


func _max_rivals() -> int:
	return Crew.MAX_CARS - (_seats.devices.size() if _local and not _seats.shared else 1)


func _plan_mode() -> String:
	if not _local or not _seats.shared:
		return "classic"
	return "pairs" if _seats.devices.size() == 2 else "trios"


func _plan_cup() -> void:
	$Stage.hide()
	planner = Planner.new()
	add_child(planner)
	var settings := _local_options if _local else _options
	planner.canceled.connect(_close_plan)
	planner.applied.connect(func(order: Array):
		planner.apply_to(settings, order)
		if CupPlan.needs_rival(settings):
			if not _local:
				Profile.rivals = maxi(1, Profile.rivals)
			elif _seats.shared:
				_local_rivals = maxi(1, _local_rivals)
		if order:
			_choose_course(order[0], Profile.laps)
		else:
			_update_rivals()
		_close_plan()
	)
	planner.open(Profile.track, settings.rounds, settings.get("schedule", []), false, settings, _plan_mode(), _local)


func _close_plan() -> void:
	planner.queue_free()
	planner = null
	$Stage.show()
	_plan.grab_focus()


func _drills() -> void:
	if _local or drill_page:
		return
	drill_page = preload("res://client/ui/drill_setup.gd").new()
	drill_page.course = Profile.track
	drill_page.canceled.connect(_close_drill)
	drill_page.launch.connect(func(selection: Dictionary):
		_drill_request = selection
		_close_drill()
		play_solo.emit()
		_drill_request = {}
	)
	$Stage.hide()
	add_child(drill_page)


func _close_drill() -> void:
	drill_page.queue_free()
	drill_page = null
	$Stage.show()
	UI.focus(_event)


func _events() -> void:
	$Stage.hide()
	var opts := _local_options if _local else _options
	event_picker = EventPicker.new()
	event_picker.current = opts.get("event", "")
	event_picker.shared = _local and _seats.shared
	event_picker.pairs = event_picker.shared and _seats.devices.size() == 2
	event_picker.couch = _local
	event_picker.canceled.connect(_close_event)
	event_picker.selected.connect(func(id: String):
		if opts.get("event", "") != id:
			opts.erase("playlist")
		Events.choose(opts, id, _local and _seats.shared)
		CupPlan.normalize(opts)
		if Events.needs_rivals(id) and (not _local or _seats.shared):
			if _local:
				_local_rivals = maxi(1, _local_rivals)
			else:
				Profile.rivals = maxi(1, Profile.rivals)
		_close_event()
		_update_rivals()
	)
	add_child(event_picker)


func _close_event() -> void:
	event_picker.queue_free()
	event_picker = null
	$Stage.show()
	_event.grab_focus()


func _edit_rules() -> void:
	$Stage.hide()
	var opts := _local_options if _local else _options
	var config := race_config()
	picker.set_grid(config.drivers.size(), maxi(1, config.devices.size()), config.bots)
	picker.open(opts, config.shared)


func _save_rules(options: Dictionary) -> void:
	CupPlan.normalize(options)
	if options.get("schedule", []).size() != options.rounds:
		options.erase("schedule")
	if _local:
		_local_options = options
	else:
		_options = options
	_close_rules()
	_update_rivals()


func _close_rules() -> void:
	$Stage.show()
	_rules.grab_focus()


func race_config() -> Dictionary:
	var config: Dictionary = (_local_options if _local else _options).duplicate()
	config.track = Profile.track
	config.laps = Profile.laps
	config.bots = _local_rivals if _local else Profile.rivals
	config.level = Profile.difficulty
	config.adaptive = Profile.adaptive and not Events.platform(config.get("event", ""))
	if config.get("playlist", []):
		config.adaptive_requested = Profile.adaptive
	config.shared = _local and _seats.shared
	config.swap = config.shared and config.swap
	config.devices = _seats.devices.duplicate() if _local else []
	config.drivers = _seats.drivers.duplicate(true) if _local else [{
		"id": 1, "online": true, "car": Profile.model, "paint": Profile.paint,
		"style": Profile.style, "name": Profile.driver_name if Profile.driver_name else "You",
	}]
	if config.shared:
		config.drivers[0].name = "P1 + P2" if config.devices.size() == 2 else "P1 + P2 + P3"
		config.drivers[0].member_names = config.drivers[0].name.split(" + ")
		config.drivers.resize(1)
	if not _drill_request.is_empty() and not _local:
		config.merge({"drill": _drill_request, "bots": 0, "rounds": 1, "adaptive": false,
			"laps": 2, "swap": false, "event": "", "mods": 0, "schedule": []}, true)
	CupPlan.normalize(config)
	return config


func _change_rivals(direction: int) -> void:
	if _local:
		_local_rivals = posmod(_local_rivals + direction, _max_rivals() + 1)
	else:
		Profile.rivals = posmod(Profile.rivals + direction, Crew.MAX_CARS)
	_update_rivals()


func _change_level(direction: int) -> void:
	Profile.difficulty = posmod(Profile.difficulty + direction, 3)
	_update_rivals()


func _update_rivals() -> void:
	var config := race_config()
	var minimum := Rules.minimum_laps(config)
	Profile.laps = maxi(Profile.laps, minimum)
	_course.display(Profile.track, Profile.laps, true, minimum, config.get("event", ""))
	var bots := int(config.bots)
	var id: String = config.get("event", "")
	_event.text = "Event   ·   " + Events.title(id)
	_event.tooltip_text = Events.tip(id)
	var missing: bool = CupPlan.needs_rival(config) != "" and bots + config.drivers.size() < 2
	%Page.get_node("Start").disabled = missing
	var time_trial: bool = not _local and id.is_empty() and not config.mods
	_rivals.get_node("Value").text = str(bots) if bots else ("Time trial" if time_trial else "None")
	_level.get_node("Value").text = DIFFICULTY[Profile.difficulty] if bots else "Off"
	for key in ["Previous", "Next"]:
		_level.get_node(key).disabled = bots == 0
	var adaptive: bool = config.adaptive and (bots > 0 or config.drivers.size() > 1)
	var record := Profile.best_time(Profile.track, Profile.laps, adaptive, bots > 0)
	var rule := "Adaptive" if adaptive else ("Fixed" if bots or _local else "Time trial")
	var series := "GP × %d" % config.rounds if config.rounds > 1 else "Single"
	if config.get("knockout", false):
		series = "KO × %d" % config.rounds
	elif config.get("playlist", []):
		series = "Mix × %d" % config.rounds
	var names := Rules.names(config.mods)
	if config.swap:
		names.append("Hot Swap")
	_rules.text = "Rules  ·  %s  ·  %s" % [series, "%d active" % names.size() if names else "Classic"]
	_rules.tooltip_text = ", ".join(names)
	if names:
		_best.text = "  ·  ".join(names.slice(0, 2)) + ("  +%d" % (names.size() - 2) if names.size() > 2 else "")
	elif _local:
		_best.text = "%s   ·   %s" % [rule, "Shared car" if config.shared else "Split screen"]
	else:
		_best.text = rule + "   ·   " + ("Best " + Data.format_time(record) if record else "Brake early on ice.")
	if missing:
		_best.text = "Add a rival for " + CupPlan.needs_rival(config)
	elif Events.platform(id):
		_best.text = Events.title(id) + "   ·   Adaptive off"
	elif id != "":
		_best.text = Events.title(id) + ("   ·   No lap records" if not _local else "   ·   Local play")
	Profile.update()


func _choose_course(track: String, laps: int) -> void:
	var opts := _local_options if _local else _options
	if opts.get("schedule", []):
		if track in Data.tracks:
			opts.schedule[0] = track
		else:
			opts.erase("schedule")
	Profile.track = track
	Profile.laps = laps
	_update_rivals()


func _license() -> void:
	Sound.stop_preview()
	_begin("license")
	_header("Racing license")
	var card := License.new()
	%Page.add_child(card)
	card.display(Profile.driver_name, Profile.license_card())
	for key in ["color", "title"]:
		var choices: Array = License.PALETTE if key == "color" else License.TITLES
		var field: String = "license_" + key
		var pair := UI.arrows(choices[Profile.get(field)], func(): pass, func(): pass, 18)
		for side in ["Previous", "Next"]:
			var change := -1 if side == "Previous" else 1
			pair.get_node(side).pressed.connect(func():
				var index := posmod(Profile.get(field) + change, choices.size())
				Profile.set(field, index)
				pair.get_node("Value").text = choices[index]
				card.display(Profile.driver_name, Profile.license_card())
				Profile.update()
			)
		%Page.add_child(pair)
	var share := UI.button("", func(): pass, "Quiet", 48)
	share.text = "Show in rooms   ·   " + ("On" if Profile.share_license else "Off")
	share.pressed.connect(func():
		Profile.share_license = not Profile.share_license
		share.text = "Show in rooms   ·   " + ("On" if Profile.share_license else "Off")
		Profile.update()
	)
	%Page.add_child(share)
	var info := UI.label("Share these stats with everyone in your room through Live garage.", 17, false, UI.SUBTLE)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Page.add_child(info)
	%Page.add_child(UI.button("Done", back, "Primary"))


func _book(tab: int) -> void:
	Sound.stop_preview()
	_begin("book")
	var book := DriverBook.new()
	%Page.add_child(book)
	book.open(%Car, tab)
	book.closed.connect(func(): garage(_from_room))


func garage(from_room := false) -> void:
	_from_room = from_room
	_begin("garage")
	var header := UI.row()
	header.add_child(UI.expand(UI.label("Garage", 34, true)))
	var browse := UI.button("Browse", _browse, "Quiet", 46)
	browse.name = "Browse"
	header.add_child(browse)
	header.add_child(UI.button("Back", back, "Quiet", 46))
	%Page.add_child(header)
	_model = UI.arrows("", _cycle.bind(-1), _cycle.bind(1), 22)
	%Page.add_child(_model)
	_stats = UI.column(5)
	%Page.add_child(_stats)
	_paint_name = UI.label("", 19, true, UI.SUBTLE)
	%Page.add_child(_paint_name)
	var paints := UI.row(5)
	for index in Data.PAINTS.size():
		var swatch := UI.button("", _repaint.bind(index), "", 43)
		swatch.accessibility_name = Data.PAINT_NAMES[index]
		swatch.tooltip_text = Data.PAINT_NAMES[index]
		swatch.custom_minimum_size.x = 38
		_swatches.append(swatch)
		paints.add_child(swatch)
	%Page.add_child(paints)
	var listen := UI.row(10)
	var rev := UI.button("Rev engine", func(): Sound.preview_engine(Profile.model), "Quiet", 47)
	var horn := UI.button("Test horn", func(): Sound.driver_horn({"car": Profile.model, "style": Profile.style}), "Quiet", 47)
	listen.add_child(UI.expand(rev))
	listen.add_child(UI.expand(horn))
	%Page.add_child(listen)
	var customize := UI.row()
	customize.add_child(UI.expand(UI.button("Customize", _book.bind(0), "Quiet", 47)))
	customize.add_child(UI.expand(UI.button("Career", _book.bind(3), "Quiet", 47)))
	var license_button := UI.button("License", _license, "Quiet", 47)
	license_button.name = "License"
	customize.add_child(UI.expand(license_button))
	for button in customize.get_children():
		button.add_theme_font_size_override("font_size", 18)
	%Page.add_child(customize)
	var select := UI.button("Use this car", _choose, "Primary", 59)
	%Page.add_child(select)
	UI.focus(select)
	_refresh_car()


func _browse() -> void:
	Sound.stop_preview()
	_begin("browse")
	_header("Browse cars")
	_browser = GarageBrowser.new()
	%Page.add_child(_browser)
	_browser.previewed.connect(_preview_model)
	_browser.picked.connect(_select_model)
	_browser.open(Profile.model)
	_tip(Profile.model)


func _preview_model(id: String) -> void:
	var paint := Profile.paint if id == Profile.model else int(Data.cars[id].paint)
	%Car.display(true, {"car": id, "paint": paint, "style": Profile.style_for(id)})
	_tip(id)


func _select_model(id: String) -> void:
	if Profile.model != id:
		Profile.model = id
		Profile.paint = int(Data.cars[id].paint)
	garage(_from_room)


func _tip(id: String) -> void:
	if not _advice:
		_advice = PanelContainer.new()
		_advice.name = "Advice"
		_advice.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 3, 16))
		_advice.custom_minimum_size.x = 495
		_advice.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		%Hero.add_child(_advice)
		var lines := UI.column(3)
		_advice.add_child(lines)
		lines.add_child(UI.centered(UI.label("", 19, true, UI.PURPLE)))
		var tip := UI.centered(UI.label("", 19))
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(tip)
	var drive: String = ["Rear", "Front", "All"][int(Data.cars[id].layout)]
	var text: VBoxContainer = _advice.get_child(0)
	text.get_child(0).text = "%s   ·   %s-wheel drive" % [Data.cars[id].name, drive]
	text.get_child(1).text = GarageGuide.TIPS[id]


func _cycle(step: int) -> void:
	Sound.stop_preview()
	Profile.model = Data.next_key(Data.cars, Profile.model, step)
	Profile.paint = int(Data.cars[Profile.model].paint)
	_refresh_car()


func gamepad_cycle(direction: int) -> void:
	if _page == "garage":
		_cycle(direction)
	elif _page == "browse":
		_browser.page(direction)
	elif _page == "license":
		garage(_from_room)
	elif _page == "book":
		%Page.get_child(0).gamepad_cycle(direction)


func _repaint(index: int) -> void:
	Profile.paint = index
	_refresh_car()


func _refresh_car() -> void:
	Sound.warm_vehicle(Profile.model, Profile.style_for(Profile.model))
	%Car.display(true)
	_tip(Profile.model)
	var model: Dictionary = Data.cars[Profile.model]
	_model.get_node("Value").text = model.name
	UI.clear(_stats)
	var index := Data.cars.keys().find(Profile.model) + 1
	var caption := "%s   ·   %d / %d" % [Data.TYPES[Profile.model], index, Data.cars.size()]
	_stats.add_child(UI.centered(UI.label(caption, 19, true, UI.PURPLE)))
	_stat("Top speed", model.speed / Data.maxima.speed, "%d km/h" % roundi(model.speed * 3.6))
	_stat("Acceleration", model.accel / Data.maxima.accel, "%.2f m/s²" % model.accel)
	_stat("Steering", model.turn / Data.maxima.turn, "%.2f" % model.turn)
	_stat("Grip", model.grip / Data.maxima.grip, "%.2f" % model.grip)
	_stat("Mass", model.mass / Data.maxima.mass, "%d kg" % roundi(model.mass * 1000))
	_paint_name.text = "Paint   ·   " + Data.PAINT_NAMES[Profile.paint]
	for i in _swatches.size():
		var box := UI.shape(Data.PAINTS[i], 14, 4 if i == Profile.paint else 1)
		for state in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(state, box)
		_swatches[i].text = "•" if i == Profile.paint else ""
		_swatches[i].add_theme_color_override("font_color", UI.INK)


func _stat(caption: String, fraction: float, value: String) -> void:
	var line := UI.row()
	var key := UI.label(caption, 18)
	key.custom_minimum_size.x = 120
	line.add_child(key)
	var progress := ProgressBar.new()
	progress.custom_minimum_size.y = 13
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.show_percentage = false
	progress.add_theme_stylebox_override("background", UI.shape(UI.SOFT, 6))
	progress.add_theme_stylebox_override("fill", UI.shape(UI.PURPLE, 6))
	progress.value = fraction * 100
	line.add_child(UI.expand(progress))
	var number := UI.label(value, 18, true)
	number.custom_minimum_size.x = 92
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(number)
	_stats.add_child(line)


func _choose() -> void:
	Sound.stop_preview()
	Profile.update()
	if _from_room:
		garage_closed.emit()
	else:
		_home()


func back() -> void:
	if drill_page:
		_close_drill()
	elif event_picker:
		_close_event()
	elif planner:
		planner.back()
	elif picker.visible:
		picker.back()
	elif _page == "browse":
		garage(_from_room)
	elif _page == "license":
		garage(_from_room)
	elif _page == "book":
		%Page.get_child(0).back()
	elif _page == "solo" and _local:
		_couch()
	elif _page == "garage":
		_choose()
	elif _page != "home":
		_home()
