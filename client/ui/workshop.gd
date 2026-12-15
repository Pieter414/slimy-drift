extends Control
## Track workshop. Only a completed, solo validation run can publish an edit.
signal closed
signal trial(id: String)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Plan := preload("res://client/game/blueprint.gd")
const Map := preload("res://client/ui/workshop_map.gd")
var plan := Plan.new()
var board := Map.new()
var _controls := UI.column(7)
var _info := UI.label("", 17, true, UI.MINT)
var _status := UI.label("", 17, false, UI.PAPER)
var _tabs: Array[Button] = []
var _adjust := {}
var _drive: Button
var _undo: Button
var _before: Array[String] = []
var _import: LineEdit
var _slot := 0
var _ring := 1
var _tab := 0
var _publish: Button
var _copy: Button
var _test := ""


func _ready() -> void:
	name = "Workshop"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("171332")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(margin)
	var safe := Profile.safe_insets(self)
	for i in 4:
		margin.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][i], int(safe[i]) + 6)
	var stack := UI.column(12)
	margin.add_child(stack)
	var header := UI.row(15)
	stack.add_child(header)
	header.add_child(UI.label("Track workshop", 34, true, UI.PAPER))
	header.add_child(UI.expand(_info))
	_undo = _button("Undo", _revert)
	header.add_child(_undo)
	header.add_child(_button("Back", back))
	var columns := UI.row(18)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(columns)
	board.plan = plan
	columns.add_child(UI.expand(board))
	board.picked.connect(_select_pin)
	board.started.connect(_save_step)
	board.moved.connect(_move)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 420
	panel.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 24, 0, 20))
	columns.add_child(panel)
	var right := UI.column(11)
	panel.add_child(right)
	var tabs := UI.row(6)
	for title in ["Road", "Course", "Share"]:
		var b := _button(title, _show_tab.bind(_tabs.size()))
		_tabs.append(b)
		tabs.add_child(UI.expand(b))
	right.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	right.add_child(scroll)
	scroll.add_child(UI.expand(_controls))
	_drive = _button("Test lap", _test_drive, "Primary", 58)
	_drive.name = "Test"
	right.add_child(_drive)
	_status.clip_text = true
	stack.add_child(_status)
	if Profile.draft:
		plan.read(Profile.draft)
	_show_tab(0)


func _button(title: String, handler: Callable, kind := "Quiet", height := 45) -> Button:
	var b := UI.button(title, handler, kind, height)
	b.add_theme_font_size_override("font_size", 19)
	return b


func _hint(text: String) -> void:
	var hint := UI.label(text, 17, false, UI.SUBTLE)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls.add_child(hint)


func _choice(label: String, key: String) -> void:
	var arrows := UI.arrows("", _step.bind(key, -1), _step.bind(key, 1), 18)
	_adjust[key] = arrows.get_node("Value")
	_controls.add_child(UI.labeled(label, arrows, 116))


func _show_tab(index: int) -> void:
	_tab = index
	for i in _tabs.size():
		_tabs[i].theme_type_variation = "Primary" if i == index else "Quiet"
	UI.clear(_controls)
	_adjust.clear()
	board.ring = _ring if index == 1 else -1
	if index == 0:
		_hint("Drag a numbered handle or use the arrows. The checkered grid stays fixed.")
		_choice("Handle", "pin")
		_choice("East", "x")
		_choice("South", "z")
		_choice("Height", "height")
		_choice("Next span", "gap")
		var actions := UI.row()
		actions.add_child(UI.expand(_button("Insert after", _insert)))
		actions.add_child(UI.expand(_button("Remove", _remove)))
		_controls.add_child(actions)
	elif index == 1:
		_choice("Scenery", "theme")
		_choice("Road width", "width")
		_choice("Checkpoint", "ring")
		_choice("Ring offset", "shift")
		_hint("Mint rings count in order. Orange ramps lead into gaps. The longest gap needs a fast, straight approach.")
		_controls.add_child(_button("Reset to starter loop", _reset))
	else:
		_hint("Saved tracks appear after the last circuit in solo, local play and online rooms. Paste a code below to add a friend’s track.")
		_publish = _button("Save to my circuits", _save_code)
		_controls.add_child(_publish)
		_copy = _button("Copy track code", _copy_code)
		_controls.add_child(_copy)
		_choice("Library", "slot")
		var actions := UI.row()
		actions.add_child(UI.expand(_button("Load", _open_slot)))
		actions.add_child(UI.expand(_button("Remove", _erase_slot)))
		_controls.add_child(actions)
		_import = LineEdit.new()
		_import.max_length = 129
		_import.placeholder_text = "Paste a friend’s SD6 code"
		_import.custom_minimum_size.y = 49
		_import.add_theme_font_size_override("font_size", 18)
		_controls.add_child(_import)
		_controls.add_child(_button("Import circuit", _read_code))
	_refresh()


func _refresh() -> void:
	var id := plan.code()
	Profile.draft = id
	var track := Data.route(id)
	board.route = track
	board.queue_redraw()
	_undo.disabled = _before.is_empty()
	_drive.disabled = track.is_empty()
	if track.is_empty():
		plan.build()
		_info.text = "Adjust the road"
		_status.text = plan.error
	else:
		_info.text = "%s   ·   %.2f km   ·   %s" % [track.name, track.distance * .001, Data.jump_count(track)]
		_status.text = "Lap verified. Share this code or select your circuit in race setup." if _verified() else "Drive one lap through every ring to unlock this layout. Changes stay in your draft."
	if _tab == 0:
		var p: Array = plan.pins[board.selected]
		_adjust.pin.text = "%d / %d" % [board.selected + 1, plan.pins.size()]
		_adjust.x.text = "%+d m" % p[0]
		_adjust.z.text = "%+d m" % p[2]
		_adjust.height.text = "%d m" % p[1]
		_adjust.gap.text = ["Road", "Jump", "Long gap"][p[3]]
	elif _tab == 1:
		_adjust.theme.text = ["Harbor", "Pines", "Canyon"][plan.theme]
		_adjust.width.text = "%.1f m" % (2. * Plan.WIDTHS[plan.width])
		_adjust.ring.text = "Ring %d" % _ring
		_adjust.shift.text = "%+d m" % (plan.shifts[_ring - 1] * 2)
	else:
		_publish.disabled = not _verified() or id in Profile.circuits
		_publish.text = "Saved to my circuits" if id in Profile.circuits else "Save to my circuits"
		_copy.disabled = not _verified()
		if Profile.circuits.is_empty():
			_adjust.slot.text = "Empty"
		else:
			_slot = posmod(_slot, Profile.circuits.size())
			_adjust.slot.text = Data.route(Profile.circuits[_slot]).name


func _verified() -> bool:
	return plan.code() in Profile.circuits or plan.code() == Profile.certified


func _select_pin(index: int) -> void:
	board.selected = index
	if _tab != 0:
		_show_tab(0)
	else:
		_refresh()


func _save_step() -> void:
	if _before.is_empty() or _before.back() != plan.code():
		_before.append(plan.code())
		if _before.size() > 32:
			_before.pop_front()


func _revert() -> void:
	if not _before.is_empty():
		plan.read(_before.pop_back())
		board.selected = mini(board.selected, plan.pins.size() - 1)
		_refresh()


func _move(x: int, z: int) -> void:
	var pin: Array = plan.pins[board.selected]
	if pin[0] != x or pin[2] != z:
		pin[0] = x
		pin[2] = z
		_refresh()


func _step(key: String, direction: int) -> void:
	if key not in ["slot", "ring", "pin"]:
		_save_step()
	var pin: Array = plan.pins[board.selected]
	match key:
		"pin": board.selected = posmod(board.selected + direction, plan.pins.size())
		"x": pin[0] = clampi(pin[0] + direction * 4, -220, 220)
		"z": pin[2] = clampi(pin[2] + direction * 4, -220, 220)
		"height": pin[1] = clampi(pin[1] + direction, 6, 48)
		"gap": pin[3] = posmod(pin[3] + direction, 3)
		"theme": plan.theme = posmod(plan.theme + direction, 3)
		"width": plan.width = posmod(plan.width + direction, 3)
		"ring":
			_ring = 1 + posmod(_ring - 1 + direction, 7)
			board.ring = _ring
		"shift": plan.shifts[_ring - 1] = clampi(plan.shifts[_ring - 1] + direction, -4, 4)
		"slot": _slot += direction
	_refresh()


func _insert() -> void:
	if plan.pins.size() >= Plan.MAX_PINS:
		_status.text = "This loop already has 18 handles."
		return
	_save_step()
	var i := board.selected
	var a: Array = plan.pins[i]
	var b: Array = plan.pins[i + 1] if i + 1 < plan.pins.size() else Plan.END
	plan.pins.insert(i + 1, [roundi((a[0] + b[0]) / 8.) * 4, (a[1] + b[1]) / 2,
		roundi((a[2] + b[2]) / 8.) * 4, 0])
	_select_pin(i + 1)


func _remove() -> void:
	if plan.pins.size() <= Plan.MIN_PINS:
		_status.text = "Keep at least four handles."
		return
	_save_step()
	plan.pins.remove_at(board.selected)
	_select_pin(mini(board.selected, plan.pins.size() - 1))


func _reset() -> void:
	_save_step()
	plan = Plan.new()
	board.plan = plan
	board.selected = 0
	_refresh()


func _test_drive() -> void:
	if not _drive.disabled:
		_test = plan.code()
		Profile.save()
		trial.emit(_test)


func finish(id: String, time: int) -> void:
	if time > 0 and id == _test and id == plan.code():
		Profile.certified = id
		Profile.save()
		_show_tab(2)


func _save_code() -> void:
	if not _verified() or plan.code() in Profile.circuits:
		return
	if not Profile.add_circuit(plan.code()):
		_status.text = "Library full. Remove one of the 12 circuits to make room."
		return
	_slot = Profile.circuits.size() - 1
	_refresh()


func _copy_code() -> void:
	if not _verified():
		return
	_import.text = plan.code()
	_import.select_all()
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(plan.code())
		_status.text = "Code copied. Send it to a friend to import in Track workshop."
	else:
		_status.text = "Select the code above and copy it to share."


func _read_code() -> void:
	var code := _import.text.strip_edges()
	if not Data.valid_route(code) or not code.begins_with("SD6"):
		_status.text = "Invalid track code. Paste the entire SD6 code, including the last two digits."
		return
	if not Profile.add_circuit(code):
		_status.text = "Library full. Remove a circuit before importing."
		return
	_slot = Profile.circuits.find(code)
	_open_slot()
	_import.clear()
	_status.text = "Circuit imported and ready to race."


func _open_slot() -> void:
	if Profile.circuits:
		_save_step()
		plan.read(Profile.circuits[_slot])
		board.selected = 0
		_refresh()


func _erase_slot() -> void:
	if Profile.circuits:
		var id: String = Profile.circuits[_slot]
		Profile.circuits.remove_at(_slot)
		if Profile.track == id:
			Profile.track = "tide"
		Profile.save()
		_refresh()


func gamepad_cycle(direction: int) -> void:
	_show_tab(posmod(_tab + direction, 3))
	_tabs[_tab].grab_focus()


func back() -> void:
	Profile.save()
	closed.emit()
