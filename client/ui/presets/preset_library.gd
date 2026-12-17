extends ColorRect
## Shared by Solo, Local play and a room. Browsing and changing routes
## affect only the preview until Apply, Duplicate or Share is chosen.
signal canceled
signal applied(options: Dictionary)

const UI := preload("res://client/ui/widgets.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const Postcard := preload("res://client/ui/circuit_postcard.gd")
const Presets := preload("res://client/game/race_presets.gd")
const Preview := preload("res://client/ui/presets/preset_preview.gd")
const Tile := preload("res://client/ui/presets/preset_tile.gd")
const Dialog := preload("res://client/ui/presets/preset_dialog.gd")
const TABS := ["Starters", "My races", "Starred", "Slots"]
const CHOICES := ["Original", "Keep mine", "Shuffle"]
const MUTED := Color("d1c9f5")
const PANEL := Color("332953")
const DIFFICULTIES := {"Easy": UI.MINT, "Medium": UI.HONEY, "Hard": Color("ffac61"), "Extreme": UI.CORAL}

var context := {}
var _current := {}
var _starters := Presets.starters()
var _legacy := []
var _tab := 0
var _choice := 0
var _shown := {}
var _draft := {}
var _result := {}
var _items := []
var _shell := UI.column(14)
var _tabs := UI.row(6)
var _list := UI.column(7)
var _scroll := ScrollContainer.new()
var _tray := UI.column(12)
var _details := UI.column(7)
var _panel := PanelContainer.new()
var _empty := UI.column(18)
var _empty_hint := UI.centered(UI.label("", 21, true, UI.PAPER))
var _empty_action := UI.button("Browse starters", _empty_pressed, "Primary", 55)
var _mascot := TextureRect.new()
var _dialog := Dialog.new()
var _count := UI.centered(UI.label("", 16, true, UI.SUBTLE))
var _title := UI.label("", 26, true, UI.PAPER)
var _difficulty := UI.centered(UI.label("", 16, true))
var _card := Postcard.new()
var _course := UI.label("", 17, true, UI.PAPER)
var _summary := UI.label("", 19, true, UI.MINT)
var _hint := UI.label("", 18, false, UI.PAPER)
var _rules := UI.label("", 17, true, MUTED)
var _status := UI.label("", 17, true, UI.HONEY)
var _choice_row := UI.row(8)
var _tools := UI.row(8)
var _actions := UI.row(9)
var _favorite := UI.button("", _star, "Quiet", 46)
var _save := UI.button("Save setup", _save_current, "", 52)
var _apply := UI.button("Apply preset", _use, "Primary", 54)
var _rename := UI.button("Rename", _edit.bind("rename"), "Quiet", 46)
var _delete := UI.button("Delete", _edit.bind("delete"), "Quiet", 46)
var _return_to: Control


func _ready() -> void:
	theme = UI.STYLE
	name = "PresetLibrary"
	color = Color(UI.NIGHT, .95)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_shell)
	add_child(_dialog)
	_dialog.hide()
	_dialog.closed.connect(_close_dialog)
	_dialog.changed.connect(_changed)
	_dialog.confirmed.connect(_confirm_room)
	_build_header()
	var body := UI.row(16)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_shell.add_child(body)
	var tray := PanelContainer.new()
	tray.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 0, 13))
	body.add_child(UI.expand(tray))
	tray.add_child(_tray)
	_build_list()
	_panel.add_theme_stylebox_override("panel", UI.shape(PANEL, 22, 0, 15))
	_panel.size_flags_stretch_ratio = 1.19
	body.add_child(UI.expand(_panel))
	_panel.add_child(_details)
	_panel.add_child(_empty)
	_empty.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.add_child(_empty_hint)
	_empty.add_child(_empty_action)
	_empty_action.size_flags_horizontal = SIZE_SHRINK_CENTER
	_empty_action.custom_minimum_size.x = 240
	_build_detail()
	resized.connect(_layout)
	_shell.minimum_size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var room := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var factor := minf(1., minf(room.x / 1050., room.y / 655.))
	if factor <= 0.:
		return
	for pane in [_shell, _dialog]:
		var cap := Vector2(1360, 820) if pane == _shell else Vector2(820, 620)
		pane.size = (room / factor).min(cap).floor()
		pane.scale = Vector2.ONE * factor
		pane.position = (Vector2(safe.x, safe.y) + (room - pane.size * factor) * .5).round()


func _build_header() -> void:
	var row := UI.row(11)
	_shell.add_child(row)
	var title := UI.label("Race presets", 32, true, UI.PAPER)
	row.add_child(UI.expand(title))
	_save.name = "SaveSetup"
	_save.tooltip_text = "Save the setup you brought here from the previous screen."
	row.add_child(UI.symbol(_save, "save", UI.PAPER))
	var load_code := UI.button("Import", _show_dialog.bind("import", "", {}), "Quiet", 52)
	load_code.name = "Import"
	row.add_child(load_code)
	var help := UI.symbol(UI.button("", func(): Guide.open(self, "race_presets"), "Quiet", 52), "help")
	help.accessibility_name = "Learn about race presets"
	help.custom_minimum_size.x = 55
	row.add_child(help)
	row.add_child(UI.symbol(UI.button("Back", back, "Quiet", 52), "back"))
	_save.add_theme_font_size_override("font_size", 20)
	_link_row(row)


func _build_list() -> void:
	_tray.add_child(_tabs)
	for i in TABS.size():
		var tab := UI.button(TABS[i], _switch.bind(i), "Quiet", 48)
		tab.name = TABS[i].replace(" ", "")
		tab.add_theme_font_size_override("font_size", 17)
		_tabs.add_child(UI.expand(tab))
	_link_row(_tabs)
	_tray.add_child(_scroll)
	_tray.add_child(_mascot)
	_mascot.size_flags_vertical = SIZE_EXPAND_FILL
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.texture = preload("res://client/ui/art/mascot.svg")
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_list))
	_tray.add_child(_count)


func _build_detail() -> void:
	var heading := UI.row(9)
	_details.add_child(heading)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(UI.expand(_title))
	_difficulty.size_flags_vertical = SIZE_SHRINK_CENTER
	heading.add_child(_difficulty)
	_favorite.name = "Favorite"
	_favorite.custom_minimum_size.x = 51
	heading.add_child(_favorite)
	_details.add_child(_card)
	_card.custom_minimum_size.y = 126
	_card.add_child(_course)
	_course.add_theme_stylebox_override("normal", UI.shape(Color(UI.NIGHT, .93), 9, 0, 8))
	_course.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	_course.grow_vertical = GROW_DIRECTION_BEGIN
	_course.offset_left = 9
	_course.offset_bottom = -9
	_details.add_child(_choice_row)
	for i in CHOICES.size():
		var pick := UI.button(CHOICES[i], _route.bind(i), "Quiet", 46)
		pick.name = CHOICES[i].replace(" ", "")
		pick.add_theme_font_size_override("font_size", 17)
		_choice_row.add_child(UI.expand(pick))
	_details.add_child(_summary)
	for line in [_hint, _rules, _status]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.max_lines_visible = 2
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_details.add_child(line)
	_details.add_child(_tools)
	var info := UI.button("Details", _edit.bind("details"), "Quiet", 46)
	var copy := UI.button("Duplicate", _edit.bind("duplicate"), "Quiet", 46)
	for button in [info, copy, _rename, _delete]:
		button.name = button.text
		button.add_theme_font_size_override("font_size", 17)
		_tools.add_child(UI.expand(button))
	_delete.add_theme_color_override("font_color", Color("a33351"))
	_details.add_child(_actions)
	var share := UI.button("Share", _edit.bind("share"), "", 54)
	share.name = "Share"
	share.add_theme_font_size_override("font_size", 20)
	_actions.add_child(UI.symbol(share, "copy", UI.PAPER))
	_apply.name = "Apply"
	_actions.add_child(UI.expand(UI.symbol(_apply, "check")))
	for row in [_choice_row, _tools, _actions]:
		_link_row(row)
	share.focus_neighbor_top = share.get_path_to(info)
	_apply.focus_neighbor_top = _apply.get_path_to(copy)
	for i in _tools.get_child_count():
		var button := _tools.get_child(i) as Button
		button.focus_neighbor_top = button.get_path_to(_choice_row.get_child(mini(i, 2)))
		button.focus_neighbor_bottom = button.get_path_to(share if i == 0 else _apply)


## Wide buttons can overlap the horizontal bounds of two neighbors in
## another row. Explicit links keep the D-pad inside the row.
func _link_row(row: HBoxContainer) -> void:
	var previous: Button
	for item in row.get_children():
		if item is Button:
			if previous:
				previous.focus_neighbor_right = previous.get_path_to(item)
				item.focus_neighbor_left = item.get_path_to(previous)
			previous = item


func open(current: Dictionary, grid: Dictionary, room_slot := -1) -> void:
	context = grid
	_current = Presets.checked(current)
	_save.disabled = _current.is_empty()
	_legacy.clear()
	var slots := Presets.Social.load_slots()
	for i in slots.size():
		var options := Presets.checked(slots[i])
		if options:
			_legacy.append({"name": "Room slot %d" % (i + 1), "options": options,
				"id": "room/%d" % i, "difficulty": "Room"})
	for i in 3:
		if i in Profile.championships:
			var plan := Preview.from_plan(Profile.championships[i], Profile.cup_events.get(i, {}))
			if plan:
				_legacy.append({"name": "GP plan %d" % (i + 1), "options": plan, "id": "gp/%d" % i,
					"difficulty": "Plan", "tip": "Saved GP route and events with three Quick bots. Adjust the setup after applying."})
	if room_slot >= 0:
		var id := "room/%d" % room_slot
		_switch(3, id)
		if _shown.get("id") == id and not _apply.disabled:
			_use()
	else:
		_switch(0)


func _switch(tab: int, selected := "") -> void:
	_tab = tab
	for i in TABS.size():
		_tabs.get_child(i).theme_type_variation = "" if i == tab else "Quiet"
	UI.clear(_list)
	_scroll.scroll_vertical = 0
	var library: Dictionary = Profile.race_presets
	var mine := []
	for entry in library.get("items", []):
		mine.append({"name": entry.name, "id": Presets.key(entry.name), "options": entry.options, "difficulty": "Custom"})
	match tab:
		0:
			_items = _starters
			_count.text = "%d starters   ·   Choose a race to preview" % _items.size()
		1:
			_items = mine
			_count.text = "%d / %d saved   ·   Save setup to add a race" % [mine.size(), Presets.LIMIT]
			_empty_hint.text = "Your races live here.\n\nChoose Save setup to keep the current settings or import a friend’s code."
			_empty_action.text = "Save setup" if _current else "Browse starters"
		2:
			_items = (_starters + mine).filter(func(item): return item.id in library.get("stars", []))
			_count.text = "%d starred" % _items.size()
			_empty_hint.text = "Your favorites in one place\n\nUse the star beside a race title to pin it here."
			_empty_action.text = "Browse starters"
		3:
			_items = _legacy
			_count.text = "Copies from Invite and Plan GP"
			_empty_hint.text = "Your four room slots and three GP plans appear here when filled.\n\nSave them from Invite or Plan GP."
			_empty_action.text = "Back to setup"
	_shown = {}
	_details.visible = not _items.is_empty()
	_empty.visible = not _details.visible
	_scroll.visible = _details.visible
	_mascot.visible = _empty.visible
	var previous: Tile
	for item in _items:
		var tile := Tile.new()
		_list.add_child(tile)
		tile.build(item)
		tile.focus_entered.connect(_select.bind(item))
		tile.pressed.connect(_choose.bind(item))
		if previous:
			tile.focus_neighbor_top = tile.get_path_to(previous)
			previous.focus_neighbor_bottom = previous.get_path_to(tile)
		else:
			tile.focus_neighbor_top = tile.get_path_to(_tabs.get_child(tab))
		previous = tile
		tile.focus_neighbor_right = tile.get_path_to(_apply)
	if _items:
		select(_items[0].id if selected == "" else selected)
		if _shown.is_empty():
			select(_items[0].id)
	UI.focus(gamepad_default())


func _empty_pressed() -> void:
	if _tab == 1 and _current:
		_save_current()
	elif _tab == 3:
		back()
	else:
		_switch(0)


## Also used to return to a newly created preset after closing the editor.
func select(id: String) -> void:
	for i in _items.size():
		if _items[i].id == id:
			_select(_items[i])
			_reveal.call_deferred(id)
			return


func _reveal(id: String) -> void:
	# A second tab change can replace the whole list before layout runs.
	if _shell.is_visible_in_tree() and _shown.get("id") == id:
		_scroll.ensure_control_visible(gamepad_default())


func _select(item: Dictionary) -> void:
	if item.id == _shown.get("id"):
		return
	_shown = item
	var custom: bool = item.id.begins_with("mine/")
	_rename.visible = custom
	_delete.visible = custom
	_favorite.visible = _tab != 3
	_title.text = item.name
	_title.tooltip_text = item.name
	_difficulty.text = item.difficulty
	_difficulty.add_theme_stylebox_override("normal", UI.shape(DIFFICULTIES.get(item.difficulty, UI.SOFT), 9, 0, 7))
	_mark()
	_route(0)


func _choose(item: Dictionary) -> void:
	_select(item)
	var target: Control = _apply if not _apply.disabled else _choice_row.get_child(0)
	if get_viewport().gui_get_focus_owner() is Tile:
		target.grab_focus()
	else:
		UI.focus(target)


func _route(index: int) -> void:
	_choice = index
	var source: Dictionary = _shown.options
	# Save setup keeps the whole GP. Keep mine uses the circuit actually
	# selected in the lobby, including later rounds and voting overrides.
	var keep := Preview.with_track(source, context.get("current_track", _current.get("track", "")))
	var keep_button := _choice_row.get_child(1) as Button
	keep_button.disabled = keep.is_empty()
	keep_button.tooltip_text = "Scheduled cups need a built-in track." if keep_button.disabled else "Use your current track for the opening race."
	for i in CHOICES.size():
		_choice_row.get_child(i).theme_type_variation = "" if i == index else "Quiet"
	match index:
		0: _draft = source.duplicate(true)
		1: _draft = keep
		2: _draft = Preview.shuffle(source, _draft.get("track", source.track))
	_result = Preview.resolve(_draft, context)
	var options: Dictionary = _result.options
	var track := Presets.Data.route(options.track, bool(options.mods & Presets.Rules.REVERSE))
	_card.show_track(track)
	_course.text = track.name
	_course.reset_size()
	_summary.text = Preview.summary(options)
	_hint.text = _shown.get("tip", Presets.Events.tip(options.event)) if index == 0 else Presets.Events.tip(options.event)
	_rules.text = Preview.rules(options)
	_rules.tooltip_text = _rules.text
	_status.text = _result.block if _result.block else _result.note
	_status.tooltip_text = _status.text
	_status.visible = not _status.text.is_empty()
	_apply.disabled = not _result.block.is_empty()
	_apply.text = "Apply to room" if context.scope == "room" else "Apply preset"
	for tile: Tile in _list.get_children():
		tile.focus_neighbor_right = tile.get_path_to(_choice_row.get_child(0) if _apply.disabled else _apply)
		if tile.id == _shown.id:
			for row in [_choice_row, _tools, _actions]:
				var first := row.get_child(0) as Button
				first.focus_neighbor_left = first.get_path_to(tile)


func _mark() -> void:
	var stars: Array = Profile.race_presets.get("stars", [])
	var saved: bool = _shown.id in stars
	for tile: Tile in _list.get_children():
		tile.mark(tile.id == _shown.id, tile.id in stars)
	UI.symbol(_favorite, "star_fill" if saved else "star", UI.PURPLE)
	_favorite.tooltip_text = "Remove star" if saved else "Star this race"
	_favorite.accessibility_name = _favorite.tooltip_text


func _star() -> void:
	var library: Dictionary = Profile.race_presets.duplicate(true)
	Presets.toggle_star(library, _shown.id)
	if not Dialog.store(library):
		_status.text = "Could not save this change on your device."
		_status.show()
	elif _tab == 2:
		_switch(2)
	else:
		_mark()


func _use() -> void:
	if _apply.disabled:
		return
	if context.scope == "room":
		_show_dialog("room", _shown.name, _result.options)
	else:
		applied.emit(_result.options.duplicate(true))


func _confirm_room(options: Dictionary) -> void:
	applied.emit(options.duplicate(true))


func _save_current() -> void:
	if _current:
		_show_dialog("save", "", _current)


func _edit(action: String) -> void:
	var options: Dictionary = _shown.options if action in ["delete", "rename"] else _draft
	if action == "details" and not _result.block:
		options = _result.options
	_show_dialog(action, _shown.name, options)


func _show_dialog(action: String, title: String, options: Dictionary) -> void:
	_return_to = get_viewport().gui_get_focus_owner()
	_shell.hide()
	_dialog.show()
	_dialog.context = context
	_dialog.show_action(action, title, options)


func _close_dialog() -> void:
	_dialog.hide()
	_shell.show()
	if is_instance_valid(_return_to) and _return_to.is_visible_in_tree():
		_return_to.grab_focus()
	elif _shown:
		_reveal.call_deferred(_shown.id)
	_return_to = null


func _changed(id: String) -> void:
	_return_to = null
	_close_dialog()
	_switch(1, id)


func gamepad_default() -> Control:
	if _dialog.visible:
		return _dialog.gamepad_default()
	for tile: Tile in _list.get_children():
		if tile.id == _shown.id:
			return tile
	return _tabs.get_child(_tab)


func gamepad_cycle(direction: int) -> void:
	if _dialog.visible:
		_dialog.gamepad_cycle(direction)
	else:
		_switch(posmod(_tab + direction, TABS.size()))
		gamepad_default().grab_focus()


func back() -> void:
	if _dialog.visible:
		_dialog.back()
	else:
		canceled.emit()
