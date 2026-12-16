extends CenterContainer
## The same race ticket stays in view while the driver changes the grid.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const Course := preload("res://client/ui/course_picker.gd")
var _paper := PanelContainer.new()
var _caption := UI.label("Circuit", 26, true)
var _direction := UI.button("",func(): pass,"Quiet",46)
var _summary := UI.label("", 21, true, UI.PAPER)
var _note := UI.label("", 17, false, Color("ded5fb"))
var _flags := UI.label("", 17, true, UI.MINT)
var _rules := UI.label("", 17, false, UI.PAPER)
var _course: Course


func setup(course: Course, browse: Callable) -> void:
	add_child(_paper)
	_paper.add_theme_stylebox_override("panel", UI.shape(UI.PAPER,22,2,21))
	resized.connect(func(): _paper.custom_minimum_size.x = size.x)
	_paper.custom_minimum_size.x = size.x
	var content := UI.column(12)
	_paper.add_child(content)
	var top := UI.row()
	content.add_child(top)
	var label := TextureRect.new()
	label.texture = UI.icon("map")
	label.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	label.modulate = UI.PURPLE
	top.add_child(label)
	top.add_child(UI.expand(_caption))
	_direction.pressed.connect(browse)
	top.add_child(_direction)
	_course = course
	content.add_child(_course)
	_course.browse.pressed.connect(browse)
	_course._preview.custom_minimum_size.y = 235.
	_course._caption.add_theme_font_size_override("font_size",17)
	var summary := PanelContainer.new()
	summary.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT,16,0,17))
	content.add_child(summary)
	var lines := UI.column(5)
	summary.add_child(lines)
	for line: Label in [_flags,_summary,_note,_rules]:
		line.clip_text = true
		lines.add_child(line)
	_note.custom_minimum_size.y = 51.
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.max_lines_visible = 2
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rules.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rules.add_theme_color_override("font_color",UI.HONEY)


func present(config: Dictionary, adaptive: bool, names: PackedStringArray, event: String) -> void:
	var arena := Events.platform(event)
	var count: int = config.drivers.size() + config.bots
	var rule := "Adaptive" if adaptive else ("Fixed pace" if count > 1 else "Solo")
	var direction := "Reverse" if config.mods & Rules.REVERSE else "Forward"
	var distance := "%s %s" % [Profile.laps, "lap" if Profile.laps == 1 else "laps"]
	_direction.text = "Browse scenery" if arena else "Browse circuits"
	_course._title.text = Data.route(Profile.track).name + ("    /    " + direction if direction == "Reverse" else "")
	_caption.text = "Scenery" if arena else "Circuit"
	_flags.text = "%d %s    /    %s    /    %s" % [count, "car" if count == 1 else "cars",
		"Timed" if arena else distance, rule]
	_summary.text = Events.title(event)
	_note.text = Events.tip(event)
	_note.tooltip_text = _note.text
	_rules.text = "  ·  ".join(names) if names else "Classic rules"
	_rules.tooltip_text = _rules.text
	_rules.accessibility_name = _rules.text
