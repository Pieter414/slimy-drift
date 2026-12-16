extends Control
## Replay tools live in the corner of the image. The two aspect guides
## match the camera's vertical field of view and the export target.
const UI := preload("res://client/ui/widgets.gd")
const TABS := ["Fly", "Path", "Photo", "Save", "Hits"]
const TOOLS := [
	[
		[["fly", "Fly free"], ["aim", "Aim at car"]],
		[["left", "Left"], ["forward", "Fwd"], ["back", "Back"], ["right", "Right"]],
		[["rise", "Rise"], ["drop", "Drop"], ["out", "Zoom −"], ["in", "Zoom +"]],
		[["prior", "‹ Frame"], ["next", "Frame ›"]],
	],
	[
		[["add", "Add key"], ["remove", "Delete key"]],
		[["prev_key", "‹ Key"], ["next_key", "Key ›"]],
		[["run", "Run path"], ["edit", "Fly free"]],
	],
	[
		[["light", "Light"], ["dimmer", "EV −"], ["brighter", "EV +"]],
		[["near", "Nearer"], ["focus", "Auto"], ["far", "Farther"]],
		[["blur", "Blur"], ["reset", "Reset look"]],
		[["snap", "Save photo"]],
	],
	[
		[["format", "16:9"], ["png", "Save PNG"]],
		[["length", "5 sec"], ["avi", "Export AVI"]],
		[["preview", "Crash reel"], ["reel", "Reel to AVI"]],
		[["sound", "Audio on"], ["short", "Auto vertical clip"]],
	],
	[
		[["prior_hit", "‹ Hit"], ["data", "Show data"], ["next_hit", "Hit ›"]],
		[["cut", "Watch cut"], ["what_if", "What If?"]],
		[["compare", "Compare"], ["other", "Other car ›"]],
		[["card", "Save highlight card"]],
	],
]
const HELP := {
	"prior_hit": "Jump to the previous crash, roll or fall.",
	"next_hit": "Jump to the next crash, roll or fall.",
	"data": "Show impact direction, relative speed and the recorded strength of this hit.",
	"cut": "Replay this moment in slow motion with a moving camera.",
	"what_if": "Take control five seconds before this moment. Practice only. The original race stays saved.",
	"compare": "Follow a second driver alongside the current camera. Photos and videos can use both views.",
	"other": "Choose the second driver. Use the bottom arrows to switch the main driver.",
	"card": "Save a PNG with car, circuit and stats for this moment. Driver names stay private.",
	"short": "Automatically edit a portrait video from crashes, big jumps or a close finish.",
	"sound": "Add game sounds to exported videos. Voice chat is never included.",
}
var _director: Control
var _box := PanelContainer.new()
var _tabs := UI.row(4)
var _tools := UI.column(6)
var _buttons := {}
var _tab := 0
var _tip := UI.centered(UI.label("", 16, true, UI.PURPLE))
var _show: Button
var _status := PanelContainer.new()
var _frames := UI.label("", 19, true)
var _cancel: Button
var _portrait := false
var _split := false


func prepare(director: Control) -> void:
	_director = director
	name = "ReplayStudio"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_box.name = "Tools"
	_box.custom_minimum_size.x = 366
	_box.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 20, 3, 11))
	add_child(_box)
	var stack := UI.column(7)
	_box.add_child(stack)
	var title := UI.row(6)
	title.add_child(UI.expand(UI.label("Studio", 25, true)))
	title.add_child(_button("Hide UI", _fold.bind(true)))
	title.add_child(_button("Done", dismiss, "Primary"))
	stack.add_child(title)
	for i in TABS.size():
		_tabs.add_child(UI.expand(_button(TABS[i], _select.bind(i))))
	stack.add_child(_tabs)
	stack.add_child(_tools)
	# Give the wrapped copy a real width even on the first layout pass.
	# A provisional zero-width label can otherwise make the panel many
	# screens tall until the first tab switch.
	_tip.custom_minimum_size = Vector2(336., 54.)
	_tip.max_lines_visible = 3
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_tip)
	_show = _button("Show UI", _fold.bind(false))
	_show.hide()
	add_child(_show)
	_status.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 20, 3, 10))
	var actions := UI.row(9)
	actions.add_child(_frames)
	_cancel = _button("Cancel", _act.bind("cancel"))
	actions.add_child(_cancel)
	_status.add_child(actions)
	_status.hide()
	add_child(_status)
	resized.connect(_align)
	_align()


func _button(title: String, callback: Callable, kind := "Quiet") -> Button:
	var b := UI.button(title, callback, kind, 44)
	b.add_theme_font_size_override("font_size", 16)
	return b


func _select(index: int) -> void:
	_tab = index
	_buttons.clear()
	UI.clear(_tools)
	for i in _tabs.get_child_count():
		_tabs.get_child(i).theme_type_variation = "" if i == index else "Quiet"
	for row in TOOLS[index]:
		var line := UI.row(5)
		_tools.add_child(line)
		for item in row:
			var b := _button(item[1], _act.bind(item[0]))
			b.name = item[0]
			b.tooltip_text = HELP.get(item[0], "")
			_buttons[item[0]] = b
			line.add_child(UI.expand(b))
	_refresh()
	_box.reset_size()
	_box.reset_size.call_deferred()


func _align() -> void:
	var safe := Profile.safe_insets(self)
	_box.position = Vector2(safe.x + 11., safe.y + 9.)
	_show.position = _box.position
	_status.position = _box.position
	queue_redraw()


func _fold(hidden: bool) -> void:
	_box.visible = not hidden
	_director._panel.visible = not hidden
	_show.visible = hidden
	UI.focus(_show if hidden else _tabs.get_child(_tab))


func dismiss() -> void:
	_fold(false)
	hide()
	UI.focus(_director._studio_button)


func _saving(progress: bool) -> void:
	_director.editing_file = progress
	_box.visible = not progress
	_show.hide()
	_director._panel.visible = not progress
	_status.visible = progress
	queue_redraw()
	if progress:
		_frames.text = "Preparing image…"
		UI.focus(_cancel)
	else:
		UI.focus(_tabs.get_child(_tab))


func _draw() -> void:
	if not visible or _status.visible or _split:
		return
	var ratio := 9. / 16. if _portrait else 16. / 9.
	var mask := Color(.035, .023, .11, .82)
	if size.x > size.y * ratio:
		var w := (size.x - size.y * ratio) * .5
		draw_rect(Rect2(0., 0., w, size.y), mask)
		draw_rect(Rect2(size.x - w, 0., w, size.y), mask)


func _act(_id: String) -> void:
	pass


func _refresh() -> void:
	pass
