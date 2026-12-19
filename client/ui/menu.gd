extends Control
signal play_solo
signal play_online
signal open_story
signal open_lab
signal open_friends
signal open_replays
signal open_settings
signal open_guide
signal open_workshop
signal garage_closed

const Lane := preload("res://client/ui/pit_lane.gd")
const Ticket := preload("res://client/ui/race_button.gd")
const Brief := preload("res://client/ui/race_brief.gd")
const Gallery := preload("res://client/ui/circuit_gallery.gd")
const PresetLibrary := preload("res://client/ui/presets/preset_library.gd")
const Quick := preload("res://client/game/quick_race.gd")
const StartRules := preload("res://client/game/start_rules.gd")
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
## The Solo draft lives in Profile. A local course change must never rewrite
## the opening race of a Solo GP, even when leaving through seat setup.
var _local_grid := {}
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
var gallery: Gallery
var presets: PresetLibrary
var _preset_button: Button
var _brief: Brief
var _choosing_driver := false
var _driver: Button
var _assist: Button
var _quick: Ticket
var _hero_extra: Control
var _from_profile := false
var _sky := ShaderMaterial.new()
var _fade: Tween
var _favorite: Button
var _keys := preload("res://client/ui/navigation_strip.gd").new()
var _input_kind := ""


func _ready() -> void:
	add_child(picker)
	add_child(_keys)
	_keys.attach(%Card)
	$Stage.visibility_changed.connect(_navigation)
	picker.saved.connect(_save_rules)
	picker.canceled.connect(_close_rules)
	_sky.shader = preload("res://client/ui/sunset.gdshader")
	%Logo.move_to_front()
	resized.connect(_layout)
	Profile.changed.connect(_preferences_changed)
	_home()


func navigation(kind: String) -> void:
	_input_kind = kind
	_navigation()


func _navigation() -> void:
	_keys.display(_input_kind if $Stage.is_visible_in_tree() else "", _page)


func _preferences_changed() -> void:
	if _page == "home":
		_layout()
		if _quick:
			_quick.queue_redraw()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var home := _page == "home"
	var car: Control = %Car
	var span := minf(size.x - safe.x - safe.z - 30., 1510.)
	var margin := (size.x - span) * .5
	var width := clampf(span*.38, 397., 460.) if home else clampf(span*.45, 475., 560.)
	var gap := 32.
	var left := span - width - gap
	var height := minf(680., size.y-safe.y-safe.w)
	%Layout.add_theme_constant_override("separation", int(gap))
	%Hero.custom_minimum_size = Vector2(left,height)
	%Card.custom_minimum_size.x = width
	%Logo.visible = home
	if home:
		var logo_w := minf(.62 * left, 277. if Profile.show_fps else 333.)
		%Logo.size = Vector2(logo_w,logo_w*.525)
		%Logo.position = Vector2(6.,42. if Profile.show_fps else 0.)
		car.position = Vector2(-margin, -(size.y-height)*.5)
		car.size = size
		var center := (margin + left*.495)/size.x
		car.promenade(true, center)
		_sky.set_shader_parameter("aspect",size.x/size.y)
		_sky.set_shader_parameter("sun",Vector2(center+.136,.235))
		if _quick:
			_quick.position = Vector2(0, height - 81.)
			_quick.size = Vector2(minf(378., left - 18.), 80.)
	else:
		car.position = Vector2(0., height * .03)
		car.size = Vector2(left, height*.80 if _page in ["garage","solo"] else height*.95)
		if _advice:
			_advice.custom_minimum_size = Vector2(left,108.)
			_advice.set_anchors_preset(PRESET_BOTTOM_WIDE)
			_advice.offset_left = 0.
			_advice.offset_right = 0.
			_advice.grow_vertical = GROW_DIRECTION_BEGIN
			_advice.offset_top = -108.
			_advice.offset_bottom = 0.
		if _hero_extra:
			_hero_extra.size = Vector2(left,height)


func _begin(id: String) -> void:
	for modal in [_browser, gallery, presets]:
		if modal:
			modal.queue_free()
			$Stage.show()
	_browser = null
	_choosing_driver = false
	gallery = null
	presets = null
	for old in [_advice,_quick,_hero_extra]:
		if old:
			%Hero.remove_child(old)
			old.queue_free()
	_advice = null
	_quick = null
	_hero_extra = null
	_page = id
	_navigation()
	_swatches.clear()
	_favorite = null
	UI.clear(%Page)
	var home := id == "home"
	var panel := UI.shape(Color.TRANSPARENT,0) if home else UI.STYLE.get_stylebox("panel","PanelContainer")
	%Card.add_theme_stylebox_override("panel",panel)
	%Page.add_theme_constant_override("separation", 11 if home else 10)
	$Background.stretch_mode = TextureRect.STRETCH_SCALE if home else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	$Background.material = _sky if home else null
	$Background.modulate = Color.WHITE if home else Color("d1bff6")
	if not home:
		%Car.promenade(false)
	%Car.visible = id != "solo"
	_layout()
	if _fade:
		_fade.kill()
	%Card.modulate.a = 1.
	if not Profile.reduced_motion:
		%Card.modulate.a = .54
		_fade = create_tween()
		_fade.tween_property(%Card,"modulate:a",1.,.135)


func _home(focus_story := false) -> void:
	_local = false
	_from_profile = false
	_begin("home")
	var theme_id: String = Data.route(Profile.track).get("theme",Profile.track)
	var colors := Lane.colors(theme_id)
	for i in 3:
		_sky.set_shader_parameter(["zenith","horizon","glow"][i],Color(colors[i]))
	%Car.display()
	var strip := UI.row(10)
	var card := Ticket.new("Progress",Profile.driver_name if Profile.driver_name else "Your career",
		"", "trophy",UI.NIGHT,64,_career)
	card.show_xp(Profile.career.level(),float(Profile.career.xp()%Profile.career.Progression.LEVEL_XP)/Profile.career.Progression.LEVEL_XP)
	strip.add_child(UI.expand(card))
	var friends := Ticket.new("Friends","Friends","","friends",UI.NIGHT,64,open_friends.emit,18)
	friends.custom_minimum_size.x = 142
	strip.add_child(friends)
	%Page.add_child(strip)
	var solo := Ticket.new("Solo","Race","Solo, practice and GP" if Profile.handheld else "Solo, local play and GP",
		"flag",UI.HONEY,95,_solo,36)
	%Page.add_child(solo)
	var online := Ticket.new("Online","Multiplayer","Create or join a room","online",UI.PURPLE,86,play_online.emit,30)
	%Page.add_child(online)
	var trip := preload("res://client/story/road_trip.gd").progress(Profile.story)
	var label := "The world's worst road trip"
	if trip.main:
		label = "%d%%  ·  %d/40 stops  ·  %d/20 detours" % [trip.percent, trip.main, trip.side]
	var story := Ticket.new("Story", "Story Mode", label,
		"map", UI.MINT, 86, open_story.emit, 30)
	%Page.add_child(story)
	UI.focus(story if focus_story else solo)
	var other := UI.row(11)
	var bay := Ticket.new("Garage","Garage","","garage",UI.PAPER,72,garage,23)
	var settings := Ticket.new("Settings","Settings","","settings",UI.PAPER,72,open_settings.emit,23)
	other.add_child(UI.expand(bay))
	other.add_child(UI.expand(settings))
	%Page.add_child(other)
	var tools := UI.row(11)
	tools.add_child(UI.expand(Ticket.new("Studio","Studio","Replays & tracks","studio",UI.PAPER,76,_studio,23)))
	tools.add_child(UI.expand(Ticket.new("BotLab","Bot Lab","Test Stage 2","practice",Color("ffad99"),76,open_lab.emit,23)))
	%Page.add_child(tools)
	var help := UI.row(11)
	help.add_child(UI.expand(Ticket.new("Guide","How to play","","help",UI.NIGHT,58,open_guide.emit,19)))
	help.add_child(UI.expand(Ticket.new("FieldGuide","Field guide","","guide",UI.NIGHT,58,_guide,19)))
	%Page.add_child(help)
	var recall := _recall()
	var event := Events.title(recall.event)
	var caption := "%s  ·  %s" % [Data.route(recall.track).name,event]
	if recall.rounds > 1:
		caption = "%s  ·  %d races" % [Data.route(recall.track).name,recall.rounds]
	_quick = Ticket.new("QuickRace","Quick Race",caption,"bolt",UI.NIGHT,80,_quick_start,25)
	%Hero.add_child(_quick)
	_layout()
	for button in %Page.find_children("*","Button",true,false):
		button.focus_entered.connect(%Car.react)
		button.mouse_entered.connect(%Car.react)
	_quick.focus_entered.connect(%Car.react)
	solo.focus_neighbor_bottom = solo.get_path_to(online)
	online.focus_neighbor_top = online.get_path_to(solo)
	online.focus_neighbor_bottom = online.get_path_to(story)
	story.focus_neighbor_top = story.get_path_to(online)
	story.focus_neighbor_bottom = story.get_path_to(bay)
	bay.focus_neighbor_top = bay.get_path_to(story)
	settings.focus_neighbor_top = settings.get_path_to(story)
	bay.focus_neighbor_right = bay.get_path_to(settings)
	settings.focus_neighbor_left = settings.get_path_to(bay)


func _guide() -> void:
	Guide.open(self, "resume")


func _studio() -> void:
	_begin("studio")
	_header("Studio")
	%Car.display(true)
	var library := Ticket.new("Replays","Replays","Watch, edit and relive a race","replay",UI.PURPLE,98,open_replays.emit)
	%Page.add_child(library)
	%Page.add_child(Ticket.new("Workshop","Track workshop","Build, test and share a circuit","workshop",UI.HONEY,98,open_workshop.emit))
	UI.focus(library)


func _recall() -> Dictionary:
	var last := Quick.read(Profile.quick_race, Profile.circuits)
	if last:
		return last
	return {"track": Profile.track, "laps": Profile.laps, "bots": Profile.rivals,
		"level": Profile.difficulty,"adaptive": Profile.adaptive,"event":"","rounds":1,"mods":0}


func _quick_start() -> void:
	if _page != "home":
		return
	var last := _recall()
	_local = false
	_options = Quick.options(last)
	Profile.track = last.track
	Profile.laps = last.laps
	Profile.rivals = last.bots
	Profile.difficulty = last.level
	# Recall race-specific catch-up without silently editing Driving settings.
	_options.adaptive = last.adaptive
	play_solo.emit()


func _career() -> void:
	_from_room = false
	_from_profile = true
	_book(3)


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
		if _local_grid.is_empty():
			_local_grid = {"track": Profile.track, "laps": Profile.laps, "level": Profile.difficulty}
		elif _local_grid.track not in Data.tracks and _local_grid.track not in Profile.circuits:
			_local_grid.track = "tide"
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
		CupPlan.normalize(_local_options)
	_brief = Brief.new()
	_hero_extra = _brief
	%Hero.add_child(_brief)
	_layout()
	_course = Courses.new()
	_course.selected.connect(_choose_course)
	_brief.setup(_course,_browse_circuits)
	var heading := UI.row(8)
	heading.add_child(UI.expand(UI.label("Local play" if local else "Solo race",32,true)))
	if not local and not Profile.handheld:
		var couch := UI.symbol(UI.button("Local play", _couch, "Quiet", 48), "local", UI.PURPLE)
		couch.name = "Local"
		couch.add_theme_font_size_override("font_size",17)
		heading.add_child(couch)
	heading.add_child(UI.button("Back", back, "Quiet", 48))
	%Page.add_child(heading)
	_section("Event")
	_event = UI.button("", _events, "", 53)
	_event.name = "Event"
	UI.symbol(_event,"flag",UI.PAPER)
	_event.add_theme_font_size_override("font_size", 20)
	var event_row := UI.row(9)
	event_row.add_child(UI.expand(_event))
	if not local:
		var drill := UI.button("Practice", _drills, "Quiet", 53)
		drill.add_theme_font_size_override("font_size", 18)
		drill.name = "Practice"
		event_row.add_child(drill)
	%Page.add_child(event_row)
	_section("Rules")
	_rules = UI.symbol(UI.button("", _edit_rules, "Quiet", 51),"rules",UI.PURPLE)
	_rules.name = "RaceRules"
	_rules.add_theme_font_size_override("font_size", 17)
	_rules.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var line := UI.row(9)
	_preset_button = UI.button("Presets", _show_presets, "", 51)
	_preset_button.name = "Presets"
	_preset_button.add_theme_font_size_override("font_size", 18)
	_preset_button.tooltip_text = "Try a starter race, save this setup or import a race code."
	line.add_child(_preset_button)
	line.add_child(UI.expand(_rules))
	_plan = UI.button("Plan GP", _plan_cup, "Quiet", 51)
	_plan.name = "PlanGP"
	_plan.add_theme_font_size_override("font_size", 18)
	line.add_child(_plan)
	%Page.add_child(line)
	_section("Drivers")
	_driver = UI.button("Change seats" if local else Data.cars[Profile.model].name,
		_couch if local else _select_driver, "Quiet", 50)
	_driver.name = "Driver"
	_driver.clip_text = true
	UI.symbol(_driver,"local" if local else "garage",UI.PURPLE)
	var seats := UI.row(9)
	seats.add_child(UI.expand(_driver))
	_assist = UI.button("", _toggle_assist, "Quiet",50)
	_assist.name = "Adaptive"
	_assist.add_theme_font_size_override("font_size",17)
	seats.add_child(_assist)
	%Page.add_child(seats)
	_rivals = UI.arrows("", _change_rivals.bind(-1), _change_rivals.bind(1))
	%Page.add_child(UI.labeled("Rivals", _rivals))
	_level = UI.arrows("", _change_level.bind(-1), _change_level.bind(1))
	%Page.add_child(UI.labeled("Rival style", _level))
	_best = UI.centered(UI.label("", 17, false, UI.SUBTLE))
	_best.clip_text = true
	%Page.add_child(_best)
	var start := UI.symbol(UI.button("Start race", play_solo.emit, "Primary", 63),"play")
	start.name = "Start"
	%Page.add_child(start)
	UI.focus(start)
	_choose_course(selected_track(), _lap_count())


func selected_track() -> String:
	return _local_grid.track if _local else Profile.track


func _lap_count() -> int:
	return _local_grid.laps if _local else Profile.laps


func _section(title: String) -> void:
	var row := UI.row(10)
	row.add_child(UI.label(title.to_upper(), 16, true, UI.PURPLE))
	var line := ColorRect.new()
	line.color = Color(UI.PURPLE,.18)
	line.custom_minimum_size.y = 2.
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(UI.expand(line))
	%Page.add_child(row)


func _select_driver() -> void:
	if not _local:
		_choosing_driver = true
		_browse()


func _assist_value() -> bool:
	var options := _local_options if _local else _options
	return options.get("adaptive", Profile.adaptive)


func _toggle_assist() -> void:
	if _local:
		_local_options.adaptive = not _assist_value()
	else:
		Profile.adaptive = not _assist_value()
		_options.erase("adaptive")
	_update_rivals()


func _show_presets() -> void:
	if presets or (_local and Profile.handheld):
		return
	var config := race_config()
	config.adaptive_requested = _assist_value()
	var current := PresetLibrary.Preview.snapshot(config, _plan_mode())
	$Stage.hide()
	presets = PresetLibrary.new()
	add_child(presets)
	presets.canceled.connect(_close_presets)
	presets.applied.connect(_apply_preset)
	presets.open(current, {"scope": "local" if _local else "solo", "mode": _plan_mode(),
		"seats": _seats.devices.size() if _local else 1, "handheld": Profile.handheld, "circuits": Profile.circuits})


func _apply_preset(options: Dictionary) -> void:
	if _local and Profile.handheld:
		_close_presets()
		return
	if options.track not in Data.tracks and not Profile.add_circuit(options.track):
		return
	var settings := Quick.options(options)
	settings.swap = options.swap
	# Applying a preset changes this race without editing Driving settings.
	settings.adaptive = options.adaptive
	if _local:
		_local_options = settings
		_local_rivals = options.bots
		_local_grid.level = options.level
	else:
		_options = settings
		Profile.rivals = options.bots
		Profile.difficulty = options.level
	_choose_course(options.track, options.laps)
	_close_presets()


func _close_presets() -> void:
	presets.hide()
	presets.queue_free()
	presets = null
	$Stage.show()
	UI.focus(_preset_button)


func _browse_circuits() -> void:
	if gallery:
		return
	$Stage.hide()
	gallery = Gallery.new()
	add_child(gallery)
	gallery.canceled.connect(_close_gallery)
	gallery.selected.connect(_pick_route)
	gallery.open(selected_track(), _lap_count(), _local_options if _local else _options)


func _pick_route(track_id: String, reverse: bool) -> void:
	var options := _local_options if _local else _options
	options.mods = options.mods | Rules.REVERSE if reverse else options.mods & ~Rules.REVERSE
	_choose_course(track_id, _lap_count())
	_close_gallery()


func _close_gallery() -> void:
	gallery.queue_free()
	gallery = null
	$Stage.show()
	UI.focus(_course.browse)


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
		CupPlan.normalize(settings)
		if CupPlan.needs_rival(settings):
			if not _local:
				Profile.rivals = maxi(1, Profile.rivals)
			elif _seats.shared:
				_local_rivals = maxi(1, _local_rivals)
		if order:
			_choose_course(order[0], _lap_count())
		else:
			_update_rivals()
		_close_plan()
	)
	planner.open(selected_track(), settings.rounds, settings.get("schedule", []), false,
		settings.merged({"laps": _lap_count()}, true), _plan_mode(), _local)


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
	picker.set_grid(config.drivers.size(), maxi(1, config.devices.size()), config.bots, config.drivers)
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


func _solo_driver() -> Dictionary:
	return {
		"id": 1, "online": true, "car": Profile.model, "paint": Profile.paint,
		"style": Profile.style, "name": Profile.driver_name if Profile.driver_name else "You",
	}


## Drills, Workshop laps and ghost challenges use the garage driver alone.
func single_car_config(track: String, laps: int, mods := 0) -> Dictionary:
	return {
		"track": track, "laps": laps, "drivers": [_solo_driver()], "devices": [], "shared": false,
		"bots": 0, "level": Profile.difficulty, "adaptive": false, "rounds": 1, "schedule": [],
		"event": "", "mods": mods, "swap": false,
	}


func race_config() -> Dictionary:
	if not _drill_request.is_empty() and not _local:
		return single_car_config(Profile.track, 2).merged({"drill": _drill_request})
	var config: Dictionary = (_local_options if _local else _options).duplicate()
	config.track = selected_track()
	config.laps = _lap_count()
	config.bots = _local_rivals if _local else Profile.rivals
	config.level = _local_grid.level if _local else Profile.difficulty
	var catch_up := _assist_value()
	config.adaptive = catch_up and not Events.platform(config.get("event", ""))
	if config.get("playlist", []):
		config.adaptive_requested = catch_up
	config.shared = _local and _seats.shared
	config.swap = config.shared and config.swap
	config.devices = _seats.devices.duplicate() if _local else []
	config.drivers = _seats.drivers.duplicate(true) if _local else [_solo_driver()]
	if config.shared:
		config.drivers[0].name = "P1 + P2" if config.devices.size() == 2 else "P1 + P2 + P3"
		config.drivers[0].member_names = config.drivers[0].name.split(" + ")
		config.drivers.resize(1)
	CupPlan.normalize(config)
	return config


func _change_rivals(direction: int) -> void:
	if _local:
		_local_rivals = posmod(_local_rivals + direction, _max_rivals() + 1)
	else:
		Profile.rivals = posmod(Profile.rivals + direction, Crew.MAX_CARS)
	_update_rivals()


func _change_level(direction: int) -> void:
	if _local:
		_local_grid.level = posmod(_local_grid.level + direction, 3)
	else:
		Profile.difficulty = posmod(Profile.difficulty + direction, 3)
	_update_rivals()


func _update_rivals() -> void:
	var config := race_config()
	var minimum := Rules.minimum_laps(config)
	config.laps = maxi(config.laps, minimum)
	if _local:
		_local_grid.laps = config.laps
	else:
		Profile.laps = config.laps
	_course.display(config.track, config.laps, true, minimum, config.get("event", ""), config.get("start_rules", {}))
	var bots := int(config.bots)
	var id: String = config.get("event", "")
	_event.text = Events.title(id)
	var font := UI.STYLE.get_font("font","Heading")
	var span := font.get_string_size(_event.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_event.add_theme_font_size_override("font_size", mini(20, floori(20. * 225. / maxf(1., span))))
	_assist.disabled = Events.platform(id) or (bots == 0 and config.drivers.size() == 1)
	_assist.text = "Adaptive  " + ("Off" if _assist.disabled or not _assist_value() else "On")
	_assist.tooltip_text = "Trailing cars gain grip, steering and speed."
	_event.tooltip_text = Events.tip(id)
	var missing: bool = CupPlan.needs_rival(config) != "" and bots + config.drivers.size() < 2
	%Page.get_node("Start").disabled = missing
	var time_trial: bool = not _local and id.is_empty() and not config.mods and not config.get("start_rules", {})
	_rivals.get_node("Value").text = str(bots) if bots else ("Time trial" if time_trial else "None")
	_level.get_node("Value").text = DIFFICULTY[config.level] if bots else "Off"
	for key in ["Previous", "Next"]:
		_level.get_node(key).disabled = bots == 0
	var adaptive: bool = config.adaptive and (bots > 0 or config.drivers.size() > 1)
	var record := Profile.best_time(config.track, config.laps, adaptive, bots > 0)
	var rule := "Adaptive" if adaptive else ("Fixed" if bots or _local else "Time trial")
	var series := "GP × %d" % config.rounds if config.rounds > 1 else "Single"
	if config.get("knockout", false):
		series = "KO × %d" % config.rounds
	elif config.get("playlist", []):
		series = "Mix × %d" % config.rounds
	var names := Rules.names(config.mods)
	names.append_array(StartRules.summary(config.get("start_rules", {})))
	if config.swap:
		names.append("Hot Swap")
	_rules.text = "%s  ·  %s" % [series, "%d active" % names.size() if names else "Classic"]
	_brief.present(config, adaptive, names, id)
	_rules.tooltip_text = ", ".join(names)
	if names:
		_best.text = "Custom rules   ·   No lap records"
	elif _local:
		_best.text = "%s   ·   %s" % [rule, "Shared car" if config.shared else "Split screen"]
	else:
		_best.text = rule + "   ·   Best " + Data.format_time(record) if record else "Brake early and steer into the slide."
	if missing:
		_best.text = "Add a rival for " + CupPlan.needs_rival(config)
	elif Events.platform(id):
		_best.text = Events.title(id) + "   ·   Adaptive off"
	elif id != "":
		_best.text = "No lap records for this event" if not _local else "Local play"
	Profile.update()


func _choose_course(track: String, laps: int) -> void:
	var opts := _local_options if _local else _options
	if opts.get("schedule", []):
		if track in Data.tracks:
			opts.schedule[0] = track
		else:
			opts.erase("schedule")
	if _local:
		_local_grid.track = track
		_local_grid.laps = laps
	else:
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
	book.closed.connect(func():
		if _from_profile:
			_home()
		else:
			garage(_from_room)
	)


func garage(from_room := false) -> void:
	_from_room = from_room
	_from_profile = false
	_begin("garage")
	var header := UI.row()
	header.add_child(UI.expand(UI.label("Garage", 34, true)))
	_favorite = UI.button("", _toggle_favorite, "Quiet", 48)
	_favorite.name = "FavoriteCar"
	_favorite.custom_minimum_size.x = 50.
	header.add_child(_favorite)
	var browse := UI.button("Browse", _browse, "Quiet", 48)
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
	listen.add_child(UI.expand(UI.symbol(rev, "race", UI.PURPLE)))
	listen.add_child(UI.expand(UI.symbol(horn, "audio", UI.PURPLE)))
	horn.pressed.connect(%Car.react)
	rev.pressed.connect(%Car.react)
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
	%Page.add_child(UI.symbol(select,"check"))
	UI.focus(select)
	_refresh_car()


func _toggle_favorite() -> void:
	Profile.toggle_favorite(Profile.model, true)
	_mark_favorite()
	%Car.react()


func _mark_favorite() -> void:
	var starred := Profile.model in Profile.favorite_cars
	_favorite.theme_type_variation = &"Primary" if starred else &"Quiet"
	UI.symbol(_favorite, "star_fill" if starred else "star")
	_favorite.accessibility_name = "Remove favorite" if starred else "Add favorite"
	_favorite.tooltip_text = _favorite.accessibility_name


func _browse() -> void:
	if _browser:
		return
	Sound.stop_preview()
	$Stage.hide()
	_page = "browse"
	_browser = GarageBrowser.new()
	add_child(_browser)
	_browser.picked.connect(_select_model)
	_browser.canceled.connect(_select_model.bind(Profile.model))
	_browser.open(Profile.model)


func _select_model(id: String) -> void:
	_browser.queue_free()
	_browser = null
	if Profile.model != id:
		Profile.model = id
		Profile.paint = int(Data.cars[id].paint)
	$Stage.show()
	if _choosing_driver:
		_choosing_driver = false
		_page = "solo"
		_driver.text = Data.cars[id].name
		_update_rivals()
		_driver.grab_focus()
	else:
		garage(_from_room)


func _tip(id: String) -> void:
	if not _advice:
		_advice = PanelContainer.new()
		_advice.name = "Advice"
		_advice.size = Vector2(476,108)
		_advice.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 18, 0, 14))
		_advice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_advice.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		%Hero.add_child(_advice)
		var lines := UI.column(3)
		_advice.add_child(lines)
		lines.add_child(UI.centered(UI.label("", 19, true, UI.MINT)))
		var tip := UI.centered(UI.label("", 18, false, UI.PAPER))
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(tip)
	var drive: String = ["Rear", "Front", "All"][int(Data.cars[id].layout)]
	var text: VBoxContainer = _advice.get_child(0)
	text.get_child(0).text = "%s   ·   %s-wheel drive" % [Data.cars[id].name, drive]
	text.get_child(1).text = GarageGuide.TIPS[id]
	_layout()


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
	_mark_favorite()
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
	if Profile.reduced_motion:
		progress.value = fraction * 100
	else:
		progress.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(
			progress, "value", fraction * 100, .26
		)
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
	if presets:
		presets.back()
	elif gallery:
		gallery.back()
	elif drill_page:
		_close_drill()
	elif event_picker:
		_close_event()
	elif planner:
		planner.back()
	elif picker.visible:
		picker.back()
	elif _browser:
		_browser.back()
	elif _page == "license":
		garage(_from_room)
	elif _page == "book":
		%Page.get_child(0).back()
	elif _page == "solo" and _local:
		_couch()
	elif _page == "seats":
		_solo()
	elif _page == "garage":
		_choose()
	elif _page != "home":
		_home()
