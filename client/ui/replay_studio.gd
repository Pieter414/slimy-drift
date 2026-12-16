extends Control
## Replay tools live in the corner of the image. The two aspect guides
## match the camera's vertical field of view and the export target.
const UI := preload("res://client/ui/widgets.gd")
const TABS := ["Fly", "Path", "Photo", "Save", "Hits"]
const TIPS := [
	"Move the camera or advance one frame at a time.",
	"Save camera keys and play the path between them.",
	"Choose light, focus and exposure for a photo.",
	"Make a photo, a video or a crash reel.",
	"Inspect impacts, compare drivers or take the wheel.",
]
const FEATURED := ["fly", "add", "snap", "avi", "what_if"]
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
	"fly": "Switch between free flight and following the driver.",
	"aim": "Point the camera at the current driver.",
	"forward": "Move the camera forward.",
	"back": "Move the camera back.",
	"left": "Move the camera left.",
	"right": "Move the camera right.",
	"rise": "Raise the camera.",
	"drop": "Lower the camera.",
	"in": "Zoom in.",
	"out": "Zoom out.",
	"prior": "Step to the previous recorded frame  ·  comma",
	"next": "Step to the next recorded frame  ·  period",
	"add": "Save or replace the camera pose at this time.",
	"remove": "Delete the camera key at this time.",
	"prev_key": "Go to the previous camera key.",
	"next_key": "Go to the next camera key.",
	"run": "Follow a path through at least two camera keys.",
	"edit": "Fly the camera freely before adding a key.",
	"light": "Cycle the fill light.",
	"dimmer": "Reduce exposure by a quarter stop.",
	"brighter": "Increase exposure by a quarter stop.",
	"near": "Focus closer.",
	"focus": "Reset focus to follow the car.",
	"far": "Focus farther away.",
	"blur": "Change background blur.",
	"reset": "Restore lighting, focus and exposure.",
	"snap": "Save a clean PNG without the editor.",
	"format": "Switch between landscape and portrait.",
	"png": "Save the current frame as a PNG.",
	"length": "Choose how many seconds to export from this point.",
	"avi": "Save video starting at the current frame.",
	"preview": "Play a sequence of recorded crashes.",
	"reel": "Save the crash reel as a video.",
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
var _tip := UI.centered(UI.label("", 16, false, UI.SUBTLE))
var _progress := ProgressBar.new()
var _compact := false
var _show: Button
var _status := PanelContainer.new()
var _frames := UI.label("", 19, true, UI.PAPER)
var _cancel: Button
var _portrait := false
var _split := false


func prepare(director: Control) -> void:
	_director = director
	name = "ReplayStudio"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_box.name = "Tools"
	_box.custom_minimum_size.x = 398
	var shell := UI.shape(Color(UI.NIGHT, .97), 23, 0, 11)
	shell.shadow_size = 12
	shell.shadow_color = Color(UI.NIGHT, .28)
	_box.add_theme_stylebox_override("panel", shell)
	add_child(_box)
	var stack := UI.column(8)
	_box.add_child(stack)
	var title := UI.row(7)
	var icon := TextureRect.new()
	icon.texture = UI.icon("studio")
	icon.modulate = UI.MINT
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.add_child(icon)
	title.add_child(UI.expand(UI.label("Studio", 25, true, UI.PAPER)))
	title.add_child(_button("Hide UI", _fold.bind(true)))
	title.add_child(_button("Done", dismiss, "Primary"))
	stack.add_child(title)
	for i in TABS.size():
		var tab := _button(TABS[i], _select.bind(i))
		tab.name = TABS[i]
		tab.tooltip_text = TIPS[i]
		tab.accessibility_description = TIPS[i]
		_tabs.add_child(UI.expand(tab))
	stack.add_child(_tabs)
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 16, 0, 10))
	stack.add_child(paper)
	var controls := UI.column(8)
	paper.add_child(controls)
	controls.add_child(_tools)
	# Give wrapped copy a width before the first container pass.
	_tip.custom_minimum_size = Vector2(346., 50.)
	_tip.max_lines_visible = 3
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(_tip)
	_show = _button("Show UI", _fold.bind(false))
	_show.hide()
	add_child(_show)
	_status.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 20, 0, 14))
	var saving := UI.column(10)
	_status.add_child(saving)
	var actions := UI.row(14)
	actions.add_child(_frames)
	_cancel = _button("Cancel", _act.bind("cancel"))
	actions.add_child(_cancel)
	saving.add_child(actions)
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 8.
	_progress.add_theme_stylebox_override("background", UI.shape(Color("514569"), 4))
	_progress.add_theme_stylebox_override("fill", UI.shape(UI.MINT, 4))
	saving.add_child(_progress)
	_status.hide()
	add_child(_status)
	resized.connect(_align)
	_align()


func _button(title: String, callback: Callable, kind := "Quiet") -> Button:
	var b := UI.button(title, callback, kind, 39 if _compact else 44)
	b.add_theme_font_size_override("font_size", 16)
	return b


func _select(index: int) -> void:
	_tab = index
	_buttons.clear()
	UI.clear(_tools)
	for i in _tabs.get_child_count():
		_tabs.get_child(i).theme_type_variation = "Primary" if i == index else "Quiet"
	for row in TOOLS[index]:
		var line := UI.row(6)
		_tools.add_child(line)
		for item in row:
			var b := _button(item[1], _act.bind(item[0]), "" if item[0] == FEATURED[index] else "Quiet")
			b.name = item[0]
			b.tooltip_text = HELP[item[0]]
			b.accessibility_description = b.tooltip_text
			_buttons[item[0]] = b
			line.add_child(UI.expand(b))
	_refresh()
	_box.reset_size()
	_box.reset_size.call_deferred()


func _align() -> void:
	var safe := Profile.safe_insets(self)
	_compact = size.y - safe.y - safe.w < 610.
	_box.position = Vector2(safe.x + 11., safe.y + 6.)
	_show.position = _box.position
	_status.position = _box.position
	_tip.add_theme_font_size_override("font_size", 14 if _compact else 16)
	_tools.add_theme_constant_override("separation", 4 if _compact else 6)
	for button: Button in _box.find_children("*", "Button", true, false):
		button.custom_minimum_size.y = 39 if _compact else 44
	_box.reset_size.call_deferred()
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
		_progress.hide()
		_progress.value = 0.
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
