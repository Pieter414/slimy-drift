extends PanelContainer
## Only the final confirmation mutates the library or sends a room preset.
signal closed
signal changed(id: String)
signal confirmed(options: Dictionary)

const UI := preload("res://client/ui/widgets.gd")
const Presets := preload("res://client/game/race_presets.gd")
const Preview := preload("res://client/ui/presets/preset_preview.gd")
const ALERT := Color("a33351")
var _heading := UI.label("", 32, true)
var _subtitle := UI.label("", 19, false, UI.SUBTLE)
var _entry := LineEdit.new()
var _field := UI.row(10)
var _clipboard := UI.button("Paste", _transfer, "", 53)
var _scroll := ScrollContainer.new()
var _text := UI.label("", 20)
var _notice := UI.label("", 18, true, ALERT)
var _cancel := UI.button("Cancel", back, "Quiet", 56)
var _submit := UI.button("Save", submit, "Primary", 56)
var _body := UI.column(12)
var _action := ""
var _original := ""
var _options := {}
var _previous := ""
var context := {}


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 24, 3, 24))
	add_child(_body)
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_heading)
	_body.add_child(_subtitle)
	_field.add_child(UI.expand(_entry))
	_field.add_child(_clipboard)
	_body.add_child(_field)
	_entry.name = "Input"
	_entry.custom_minimum_size.y = 53
	_entry.text_submitted.connect(func(_value): submit())
	_entry.clear_button_enabled = true
	_entry.add_theme_font_size_override("font_size", 20)
	_entry.text_changed.connect(func(_value): _notice.text = "")
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_text))
	_body.add_child(_scroll)
	_body.add_child(_notice)
	for label in [_subtitle, _text, _notice]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size.y = 46
	var actions := UI.row()
	_cancel.name = "Cancel"
	_submit.name = "Confirm"
	actions.add_child(UI.expand(_cancel))
	actions.add_child(UI.expand(_submit))
	_body.add_child(actions)
	_entry.focus_neighbor_bottom = _entry.get_path_to(_submit)


## A failed on-disk write must leave the current profile usable.
static func store(library: Dictionary) -> bool:
	var clean := Presets.sanitize(library)
	if library and not clean:
		return false
	var previous: Dictionary = Profile.race_presets
	Profile.race_presets = clean
	if Profile.save():
		return true
	Profile.race_presets = previous
	return false


func _free_name(title: String) -> String:
	for i in range(2, Presets.LIMIT + 3):
		var suffix := " %d" % i
		var option := title.left(Presets.NAME_LIMIT - suffix.length()).strip_edges() + suffix
		if Presets.index_of(Profile.race_presets, option) == -1:
			return option
	return ""


func show_action(action: String, title: String, options: Dictionary) -> void:
	_action = action
	_original = title
	_options = options.duplicate(true)
	_scroll.scroll_vertical = 0
	_text.text = Preview.details(options, action in ["details", "preview"]) if options else ""
	_field.visible = action in ["save", "rename", "duplicate", "share", "import", "preview"]
	_entry.editable = action != "share"
	_entry.clear_button_enabled = _entry.editable
	_entry.max_length = Presets.CODE_LIMIT if action in ["share", "import"] else Presets.NAME_LIMIT
	_entry.placeholder_text = "Preset name"
	_entry.text = title
	_clipboard.visible = action == "import" and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	_notice.text = ""
	_notice.add_theme_color_override("font_color", ALERT)
	_submit.visible = action != "details"
	_submit.text = "Save"
	_cancel.text = "Back" if action in ["details", "share"] else "Cancel"
	match action:
		"save":
			_heading.text = "Save current setup"
			_subtitle.text = "Save the rules you brought into Presets. To edit a race, apply it, change the setup and save under the same name."
		"duplicate":
			_heading.text = "Duplicate preset"
			_subtitle.text = "Give this copy a name. The original stays in your library."
			_entry.text = _free_name(title)
		"preview":
			_heading.text = "Preview imported race"
			_subtitle.text = "Check the setup, then save to My races. Your current race stays as it is."
			if Presets.index_of(Profile.race_presets, title) != -1:
				_entry.text = _free_name(title)
			var result := Preview.resolve(options, context)
			_notice.text = result.block if result.block else result.note
		"rename":
			_heading.text = "Rename preset"
			_subtitle.text = "Choose a new name for “%s”." % title
			_submit.text = "Rename"
		"delete":
			_heading.text = "Delete preset?"
			_subtitle.text = "“%s” will be removed from My races and Starred. This cannot be undone." % title
			_submit.text = "Delete"
		"replace":
			_heading.text = "Replace preset?"
			_subtitle.text = "Replace “%s” with the setup below? This cannot be undone." % title
			_submit.text = "Replace"
		"share":
			_heading.text = "Share “%s”" % title
			_subtitle.text = "Send the code to a friend. It includes the name, rules and course, including any Workshop layout. No room or driver data."
			_entry.text = Presets.export_code(title, options)
			_submit.text = "Copy code"
			_submit.visible = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
			if not _submit.visible:
				_notice.text = "Select the code and use your device’s copy command."
				_entry.select_all()
		"import":
			_heading.text = "Import a preset"
			_subtitle.text = "Paste a race code from a friend. Check the preview before saving."
			_entry.placeholder_text = "SR1.…"
			_submit.text = "Preview"
			_text.text = "Ask your friend to choose Presets, select a race and press Share.\n\nRoom invitations and Workshop codes have their own screens."
		"room":
			_heading.text = "Apply “%s”?" % title
			_subtitle.text = "This restarts the cup, clears votes and resets ready checks. Switching crew modes also regroups the drivers."
			_submit.text = "Apply to room"
		"details":
			_heading.text = title
			_subtitle.text = "Scroll for driving tips. Use Page Up / Down or the controller bumpers."
			if Profile.handheld:
				_subtitle.text = "Swipe up for the route, goals and driving tips."
	_entry.accessibility_name = "Race code" if action in ["share", "import"] else "Preset name"
	_entry.caret_column = 0
	if _field.visible and _entry.editable:
		_entry.select_all()
	if options and options.track not in Presets.Data.tracks:
		_text.text += "\n\nIncludes a Workshop layout. Applying it offline uses a Workshop slot if the track is new."
	UI.focus(gamepad_default())


func _transfer() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return
	if _action == "share":
		DisplayServer.clipboard_set(_entry.text)
		_notice.add_theme_color_override("font_color", UI.PURPLE)
		_notice.text = "Code copied. Your friend can paste it in Presets → Import."
	else:
		var pasted := DisplayServer.clipboard_get()
		if pasted.length() > Presets.CODE_LIMIT:
			_notice.text = "That code is too long. Check that you copied only the race code."
			return
		_notice.text = ""
		_entry.text = pasted.strip_edges()
		_entry.caret_column = 0
		UI.focus(_submit)


func submit() -> void:
	match _action:
		"room":
			confirmed.emit(_options)
			return
		"share":
			_transfer()
			return
		"import":
			var item := Presets.import_code(_entry.text)
			if item:
				show_action("preview", item.name, item.options)
			else:
				_notice.text = "Invalid or incomplete race code. Copy the whole SR1 code and try again."
			return
		"details":
			return
	var library: Dictionary = Profile.race_presets.duplicate(true)
	var title := _entry.text.strip_edges()
	if _action == "delete":
		Presets.remove(library, _original)
	elif not Presets.valid_name(title):
		_notice.text = "Enter a name of 1 to %d visible characters." % Presets.NAME_LIMIT
		return
	elif _action == "rename":
		if not Presets.rename(library, _original, title):
			_notice.text = "This name is already in My races. Choose another."
			return
	elif _action == "duplicate" and Presets.index_of(library, title) != -1:
		_notice.text = "Give the duplicate a new name. This name is already in My races."
		return
	elif _action != "replace" and Presets.index_of(library, title) != -1:
		_previous = _action
		show_action("replace", title, _options)
		return
	elif not Presets.put(library, title, _options, _action == "replace"):
		_notice.text = "My races is full. Delete a preset or use an existing name to replace it."
		return
	if not store(library):
		_notice.text = "Could not save changes on this device. Check the available storage."
		return
	changed.emit("" if _action == "delete" else Presets.key(title))


func back() -> void:
	if _entry.has_focus() and DisplayServer.virtual_keyboard_get_height() > 0:
		_entry.release_focus()
	elif _action == "replace":
		show_action(_previous, _original, _options)
	else:
		closed.emit()


func gamepad_default() -> Control:
	if _field.visible and _entry.editable:
		return _entry
	return _submit if _action in ["room", "share"] and _submit.visible else _cancel


func gamepad_cycle(direction: int) -> void:
	_scroll.scroll_vertical += direction * floori(_scroll.size.y * .7)
