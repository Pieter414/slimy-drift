extends Control
signal play_solo
signal play_online
signal open_settings
signal open_guide
signal garage_closed

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Courses := preload("res://client/ui/course_picker.gd")
const DIFFICULTY := ["Chill", "Quick", "Wild"]
var _page := "home"
var _from_room := false
var _course: Courses
var _best: Label
var _rivals: HBoxContainer
var _level: HBoxContainer
var _swatches: Array[Button] = []
var _model: HBoxContainer
var _stats: VBoxContainer
var _paint_name: Label


func _ready() -> void:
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


func _begin(id: String) -> void:
	_page = id
	_swatches.clear()
	UI.clear(%Page)
	%Page.add_theme_constant_override("separation", 16 if id == "home" else 11)
	_layout()


func _home() -> void:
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
	var guide := UI.button("How to play", open_guide.emit, "Quiet", 49)
	guide.name = "Guide"
	guide.add_theme_font_size_override("font_size", 19)
	%Page.add_child(guide)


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


func _solo() -> void:
	_begin("solo")
	%Car.display()
	_header("Solo race")
	_course = Courses.new()
	%Page.add_child(_course)
	_course.selected.connect(_choose_course)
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


func _change_rivals(direction: int) -> void:
	Profile.rivals = posmod(Profile.rivals + direction, Crew.MAX_CARS)
	_update_rivals()


func _change_level(direction: int) -> void:
	Profile.difficulty = posmod(Profile.difficulty + direction, 3)
	_update_rivals()


func _update_rivals() -> void:
	_rivals.get_node("Value").text = str(Profile.rivals) if Profile.rivals else "Time trial"
	_level.get_node("Value").text = DIFFICULTY[Profile.difficulty] if Profile.rivals else "Solo"
	for key in ["Previous", "Next"]:
		_level.get_node(key).disabled = Profile.rivals == 0
	var adaptive: bool = Profile.adaptive and Profile.rivals > 0
	var record := Profile.best_time(Profile.track, Profile.laps, adaptive)
	var rule := "Adaptive" if adaptive else ("Fixed" if Profile.rivals else "Time trial")
	_best.text = rule + "   ·   " + ("Best " + Data.format_time(record) if record else "Brake early on ice.")
	Profile.update()


func _choose_course(track: String, laps: int) -> void:
	Profile.track = track
	Profile.laps = laps
	_course.display(track, laps)
	_update_rivals()


func garage(from_room := false) -> void:
	_from_room = from_room
	_begin("garage")
	_header("Garage")
	_model = UI.arrows("", _cycle.bind(-1), _cycle.bind(1), 24)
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
	var horn := UI.button("Test horn", func(): Sound.horn(Profile.model), "Quiet", 47)
	listen.add_child(UI.expand(rev))
	listen.add_child(UI.expand(horn))
	%Page.add_child(listen)
	var select := UI.button("Use this car", _choose, "Primary", 59)
	%Page.add_child(select)
	UI.focus(select)
	_refresh_car()


func _cycle(step: int) -> void:
	Sound.stop_preview()
	Profile.model = Data.next_key(Data.cars, Profile.model, step)
	Profile.paint = int(Data.cars[Profile.model].paint)
	_refresh_car()


func gamepad_cycle(direction: int) -> void:
	if _page == "garage":
		_cycle(direction)


func _repaint(index: int) -> void:
	Profile.paint = index
	_refresh_car()


func _refresh_car() -> void:
	%Car.display(true)
	var model: Dictionary = Data.cars[Profile.model]
	_model.get_node("Value").text = model.name
	UI.clear(_stats)
	_stats.add_child(UI.centered(UI.label(Data.TYPES[Profile.model], 19, true, UI.PURPLE)))
	_stat("Top speed", model.speed / Data.maxima.speed, "%d km/h" % roundi(model.speed * 3.6))
	_stat("Acceleration", model.accel / Data.maxima.accel, "%.1f m/s²" % model.accel)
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
	if _page == "garage":
		_choose()
	elif _page != "home":
		_home()
