extends ColorRect
## The release check runs in the background. A result can wait for the home
## screen without interrupting a race, tutorial, connection attempt or menu.
const UI := preload("res://client/ui/widgets.gd")
const ReleaseCheck := preload("res://client/game/release_check.gd")
var feed := ReleaseCheck.new()
var _safe: Callable
var _pending := ""
var _previous: Control
var _message: Label


func _ready() -> void:
	name = "UpdateNotice"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(.09, .04, .22, .78)
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	set_process(false)
	add_child(feed)


func start(can_prompt: Callable) -> void:
	_safe = can_prompt
	if not Profile.check_updates or not feed.available():
		return
	# Web's first idle tick can include the entire cold load. Starting the
	# six-second HTTP timer in _ready can expire it before the first fetch.
	# Wait through one full frame without delaying the menu or tutorial.
	for _frame in 2:
		await get_tree().process_frame
	if not Profile.check_updates or feed.manual:
		return
	feed.checked.connect(_available, CONNECT_ONE_SHOT)
	feed.check()


func _available(tag: String, _status: String) -> void:
	if tag.is_empty() or tag == Profile.skipped_release:
		return
	_pending = tag
	set_process(true)


func _process(_delta: float) -> void:
	if not Profile.check_updates or feed.manual or _pending.is_empty():
		set_process(false)
	elif _safe.is_valid() and _safe.call():
		set_process(false)
		_prompt()


func _prompt() -> void:
	_previous = get_viewport().gui_get_focus_owner()
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 540
	center.add_child(card)
	var lines := UI.column(15)
	card.add_child(lines)
	var title := UI.centered(UI.label("Update available", 35, true, UI.MINT))
	title.add_theme_stylebox_override("normal", UI.shape(UI.NIGHT, 16, 0, 16))
	lines.add_child(title)
	var version := UI.centered(UI.label("v%s    to    %s" % [feed.current.trim_prefix("v"), _pending], 24, true, UI.PURPLE))
	version.add_theme_stylebox_override("normal", UI.shape(UI.SOFT, 15, 0, 9))
	lines.add_child(version)
	_message = UI.centered(UI.label("Playing online? Make sure your friends and the room server use the same version.", 20))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_message)
	var visit := UI.symbol(UI.button("Update via GitHub", _visit, "Primary", 58), "online")
	visit.name = "OpenRelease"
	lines.add_child(visit)
	var options := UI.row()
	var later := UI.button("Remind me later", back, "Quiet", 50)
	var skip := UI.button("Skip this version", _skip, "Quiet", 50)
	later.name = "Later"
	skip.name = "Skip"
	for button in [later, skip]:
		button.add_theme_font_size_override("font_size", 19)
		options.add_child(UI.expand(button))
	lines.add_child(options)
	# Trap directional and Tab focus inside the overlay.
	var buttons := [visit, later, skip]
	for i in 3:
		var item: Button = buttons[i]
		item.focus_next = item.get_path_to(buttons[(i + 1) % 3])
		item.focus_previous = item.get_path_to(buttons[(i + 2) % 3])
		item.focus_neighbor_top = item.get_path_to(later if i == 0 else visit)
		item.focus_neighbor_bottom = item.focus_neighbor_top
		item.focus_neighbor_left = item.get_path_to(skip if i == 1 else later)
		item.focus_neighbor_right = item.get_path_to(later if i == 2 else skip)
	show()
	later.grab_focus()


func _visit() -> void:
	if feed.open_release(_pending):
		back()
	else:
		_message.text = "Open github.com/slimmy-drift/slimy-drift/releases in your browser."


func _skip() -> void:
	Profile.skipped_release = _pending
	Profile.save()
	back()


func back() -> void:
	_pending = ""
	hide()
	if is_instance_valid(_previous) and _previous.is_visible_in_tree():
		_previous.grab_focus()
