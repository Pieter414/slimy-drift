extends ColorRect
## Device-local replays. Imported recordings pass the same validation as
## local ones, before appearing in the library or creating a ghost.
signal closed
signal play(tape: Tape)
signal challenge(tape: Tape, driver_id: int)

const Library := preload("res://client/replay/library.gd")
const Tape := preload("res://client/replay/tape.gd")
const Transfer := preload("res://client/replay/transfer.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const UI := preload("res://client/ui/widgets.gd")
const GhostSetup := preload("res://client/ui/ghost_setup.gd")
const PER_PAGE := 4
enum { BROWSE, DELETE, IMPORT, EXPORT, GHOST }

var library := Library.new()
var _transfer := Transfer.new()
var _entries: Array[Dictionary] = []
var _index := 0
var _mode := BROWSE
var _tape: Tape
var _working := false
var _leave_after_read := false
var reopen := ""
var _worker: Thread
var _count := UI.label("", 17, true, UI.MINT)
var _cards := UI.column(9)
var _pager: HBoxContainer
var _detail := UI.column(11)
var _status := UI.centered(UI.label("", 17, false, UI.SUBTLE))
var _import: Button
var _export: Button
var _delete: Button


func _ready() -> void:
	name = "ReplayLibrary"
	theme = UI.STYLE
	color = Color(.09, .04, .22, .54)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_transfer)
	_transfer.selected.connect(_import_bytes)
	_transfer.status.connect(_show_status)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "LibraryCard"
	panel.custom_minimum_size.x = 1000
	center.add_child(panel)
	var stack := UI.column(12)
	panel.add_child(stack)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 16, 0, 12))
	stack.add_child(header)
	var head := UI.row(14)
	header.add_child(head)
	var mark := TextureRect.new()
	mark.texture = UI.icon("replay")
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.modulate = UI.HONEY
	head.add_child(mark)
	head.add_child(UI.expand(UI.label("Race replays", 31, true, UI.PAPER)))
	head.add_child(_count)
	_import = _action("Import", _share.bind(false))
	head.add_child(_import)
	head.add_child(UI.symbol(_action("Back", back), "back"))
	var body := UI.row(23)
	stack.add_child(body)
	var left := UI.column(12)
	left.custom_minimum_size.x = 392.
	body.add_child(left)
	_cards.custom_minimum_size.y = 347.
	left.add_child(_cards)
	_pager = UI.arrows("", gamepad_cycle.bind(-1), gamepad_cycle.bind(1), 19)
	_pager.name = "Pager"
	left.add_child(_pager)
	var files := UI.row(10)
	_export = _action("Export", _share.bind(true))
	_delete = _action("Delete", _confirm)
	files.add_child(UI.expand(_export))
	files.add_child(UI.expand(_delete))
	left.add_child(files)
	var preview := PanelContainer.new()
	preview.name = "Details"
	preview.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 21, 0, 17))
	body.add_child(UI.expand(preview))
	preview.add_child(_detail)
	# Quiet controls normally have the same lavender as this panel.
	_detail.theme = UI.STYLE.duplicate()
	_detail.theme.set_stylebox("normal", "Quiet", UI.shape(UI.PAPER, 14, 0, 6))
	_detail.alignment = BoxContainer.ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 25
	stack.add_child(_status)
	_refresh(reopen)


func _action(title: String, handler: Callable, kind := "Quiet") -> Button:
	var item := UI.button(title, handler, kind, 49)
	item.add_theme_font_size_override("font_size", 20)
	if not title.is_empty():
		item.name = title.replace(".", "").to_pascal_case()
	return item


func back() -> void:
	if _working:
		if _mode == BROWSE:
			# The user should not have to press Back twice just because
			# the selected recording is large. Don't block on a worker.
			_leave_after_read = true
			_show_status("Returning to Studio…")
		return
	if _mode != BROWSE:
		_transfer.cancel()
		_browse()
		return
	closed.emit()


func gamepad_cycle(direction: int) -> void:
	if _working or _mode != BROWSE:
		return
	var total := _pages()
	if total < 2:
		return
	_choose(posmod(_index / PER_PAGE + direction, total) * PER_PAGE)
	_pager.get_node("Previous" if direction < 0 else "Next").grab_focus()


func _pages() -> int:
	return maxi(1, ceili(float(_entries.size()) / PER_PAGE))


func _refresh(saved := "", validated: Tape = null) -> void:
	_entries = library.list()
	var used := 0
	for i in _entries.size():
		used += _entries[i].size
		if _entries[i].name == saved:
			_index = i
	_count.text = "%d / %d saved  ·  %.1f / %d MiB" % [
		_entries.size(), Library.CAPACITY, used / 1048576., Library.BYTE_LIMIT / 1048576,
	]
	await _choose(clampi(_index, 0, maxi(0, _entries.size() - 1)), validated)


func _choose(index: int, validated: Tape = null) -> void:
	if _working:
		return
	_transfer.cancel()
	_index = index
	_mode = BROWSE
	_draw_list()
	_tape = validated
	if not _entries.is_empty() and not _tape:
		var item := _entries[index]
		_tape = await _work(library.read.bind(item.name), item.size)
		if _leave_after_read:
			_leave_after_read = false
			closed.emit()
			return
	reopen = "" if _entries.is_empty() else _entries[_index].name
	_browse()


## The slowest case is a half-hour 10-car race. Decode it away from the
## render thread on native builds. Give single-thread Web a frame to paint.
func _work(task: Callable, bytes: int) -> Variant:
	if bytes < 128 * 1024:
		return task.call()
	_working = true
	_export.disabled = true
	_delete.disabled = true
	_import.disabled = true
	_title("Checking replay…")
	_show_status("Verifying the recording and circuit.")
	await get_tree().process_frame
	await get_tree().process_frame
	if _leave_after_read:
		_working = false
		return null
	if not OS.has_feature("web"):
		_worker = Thread.new()
	var result: Variant
	if _worker and _worker.start(task) == OK:
		while _worker.is_alive():
			await get_tree().process_frame
		result = _worker.wait_to_finish()
	else:
		result = task.call()
	_worker = null
	_working = false
	_import.disabled = false
	return result


func _exit_tree() -> void:
	if _worker and _worker.is_started():
		_worker.wait_to_finish()


func _draw_list() -> void:
	UI.clear(_cards)
	_pager.get_node("Value").text = "%d  /  %d" % [1 + _index / PER_PAGE, _pages()]
	for key in ["Previous", "Next"]:
		_pager.get_node(key).disabled = _pages() < 2
	if _entries.is_empty():
		_cards.alignment = BoxContainer.ALIGNMENT_CENTER
		_cards.add_child(UI.centered(UI.label("No saved races yet", 25, true)))
		_cards.add_child(UI.centered(UI.label("Finish a race and choose Save replay.", 19)))
		return
	_cards.alignment = BoxContainer.ALIGNMENT_BEGIN
	var first := _index / PER_PAGE * PER_PAGE
	for i in range(first, mini(_entries.size(), first + PER_PAGE)):
		var entry := _entries[i]
		var route: Dictionary = Data.route(entry.track)
		var title: String = route.get("name", "Unknown circuit")
		var time := Time.get_datetime_string_from_unix_time(entry.stamp / 1000, true).left(16) + " UTC"
		var selected := i == _index
		var tile := _action("", _choose.bind(i), "Primary" if selected else "Quiet")
		tile.name = "Replay%d" % i
		tile.accessibility_name = title + ", " + time
		tile.custom_minimum_size.y = 80
		_cards.add_child(tile)
		var row := UI.row(13)
		tile.add_child(row)
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.offset_left = 13
		row.offset_right = -10
		row.offset_top = 10
		row.offset_bottom = -10
		if route:
			var poster := _poster(route.id, 60)
			poster.custom_minimum_size.x = 106
			row.add_child(poster)
		var labels := UI.column(0)
		labels.alignment = BoxContainer.ALIGNMENT_CENTER
		var caption := UI.label(title, 20, true)
		caption.clip_text = true
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		labels.add_child(caption)
		labels.add_child(UI.label(time, 16))
		row.add_child(UI.expand(labels))
		for child: Control in tile.find_children("*", "Control", true, false):
			child.mouse_filter = MOUSE_FILTER_IGNORE


func _poster(id: String, height: int) -> TextureRect:
	var image := TextureRect.new()
	image.custom_minimum_size.y = height
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture = Data.preview(id)
	return image


func _title(value: String) -> void:
	UI.clear(_detail)
	_detail.add_child(UI.centered(UI.label(value, 29, true, UI.PURPLE)))


func _caption(text: String, bold := false) -> void:
	var label := UI.centered(UI.label(text, 19, bold))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(label)


func _show_status(text: String) -> void:
	_status.text = text


func _browse() -> void:
	_mode = BROWSE
	_export.disabled = not _tape
	_delete.disabled = _entries.is_empty()
	_show_status("Stored on this device. Export a replay to keep a copy or send it to a friend.")
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		_show_status("Browser storage is temporary. Export your replays before closing the page.")
	if _entries.is_empty():
		_title("Race a friend’s ghost")
		_detail.add_child(_poster("tide", 183))
		_caption("Import a .sdr file to watch the race or compete against a finisher’s ghost.")
		_detail.add_child(_action("Import replay", _share.bind(false), "Primary"))
		UI.focus(_import)
		return
	if not _tape:
		_title("Replay unavailable")
		_caption("This recording is damaged or was saved with a different version of the game.")
		_show_status("You can remove this entry with Delete.")
		UI.focus(_import)
		return
	_title(_tape.track.name)
	_detail.add_child(_poster(_tape.track.id, 176))
	var cars := _tape.players.size()
	_caption("%s  ·  %d lap%s  ·  %d car%s" % [
		Data.format_time(_tape.end_ms - _tape.start_ms), _tape.laps, "s" if _tape.laps != 1 else "",
		cars, "s" if cars != 1 else "",
	], true)
	var rules := Rules.names(_tape.mods)
	var summary := Events.title(_tape.event)
	if rules:
		summary += "   ·   " + ("  ·  ".join(rules) if rules.size() <= 2 else "%d active modifiers" % rules.size())
	_caption(summary)
	if rules.size() > 2:
		_detail.get_child(-1).tooltip_text = "\n".join(rules)
	var buttons := UI.row()
	var view := UI.symbol(_action("Watch replay", _watch, "Primary"), "play")
	var ghost := _action("Ghost race", _ghost, "")
	ghost.disabled = Library.challengers(_tape).is_empty()
	if ghost.disabled:
		_show_status("Ghost races need a finisher and the start of the race. Sudden Death and Random Garage are watch-only.")
	buttons.add_child(UI.expand(view))
	buttons.add_child(UI.expand(ghost))
	_detail.add_child(buttons)
	UI.focus(view)


func _watch() -> void:
	if _tape and not _working:
		play.emit(_tape)


func _ghost() -> void:
	if not _tape or _working:
		return
	var rivals := Library.challengers(_tape)
	if rivals.is_empty():
		return
	_mode = GHOST
	_title("Ghost challenge")
	var setup := GhostSetup.new()
	_detail.add_child(setup)
	setup.open(rivals)
	setup.canceled.connect(back)
	setup.chosen.connect(func(id: int): challenge.emit(_tape, id))
	_show_status("Race one recorded driver on %s. Ghosts can’t collide with you." % _tape.track.name)


func _confirm() -> void:
	if _working or _entries.is_empty():
		return
	_mode = DELETE
	_title("Delete replay?")
	var entry := _entries[_index]
	var title: String = Data.route(entry.track).get("name", "Unknown circuit")
	_caption(title, true)
	_caption("Saved %s UTC" % Time.get_datetime_string_from_unix_time(entry.stamp / 1000, true))
	_caption("This removes the recording from this device. You can’t undo it.")
	var cancel := _action("Keep replay", back, "Primary")
	_detail.add_child(cancel)
	var remove := _action("Delete forever", _remove.bind(entry.name))
	remove.add_theme_stylebox_override("normal", UI.shape(Color("ffdce2"), 14, 0, 6))
	_detail.add_child(remove)
	_show_status("Any copies you already exported will stay where you saved them.")
	cancel.grab_focus()


func _remove(file: String) -> void:
	if _mode != DELETE or _entries[_index].name != file:
		return
	var result := library.erase(file)
	await _refresh()
	_show_status("Replay deleted." if result == OK else "Couldn’t remove that replay.")


func _share(exporting: bool) -> void:
	if _working or (exporting and not _tape):
		return
	_mode = EXPORT if exporting else IMPORT
	_title("Share replay" if exporting else "Import replay")
	if exporting:
		_caption("%s  ·  %.2f MiB" % [_tape.track.name, _entries[_index].size / 1048576.], true)
		_caption("Replays include driver names, cars and race action. Share them only with people you trust.")
	else:
		_caption("Choose a compatible Slimmy Drift replay. Files can be up to %d MiB." % (Tape.MAX_BYTES / 1048576))
	var first: Button
	if Transfer.can_pick():
		first = _action("Save .sdr file", _export_file, "Primary") if exporting else _action(
			"Choose .sdr file", _transfer.choose, "Primary")
		_detail.add_child(first)
	if Transfer.can_copy():
		var button := _action("Copy replay code", _copy) if exporting else _action("Paste replay code", _transfer.paste)
		_detail.add_child(button)
		if not first:
			first = button
	if not first:
		_caption("This device doesn’t support replay transfers.")
	var cancel := _action("Cancel", back)
	_detail.add_child(cancel)
	_show_status("Files stay on this device until you share them.")
	UI.focus(first if first else cancel)


func _export_file() -> void:
	if _mode == EXPORT and _tape:
		var name := "slimmy-%s-%s.sdr" % [Data.storage_key(_tape.track.id), _entries[_index].stamp]
		_transfer.export_file(_tape.encode(), name)


func _copy() -> void:
	if _mode == EXPORT and _tape:
		_transfer.copy(_tape.encode())


func _import_bytes(bytes: PackedByteArray) -> void:
	if _mode != IMPORT or _working:
		return
	var result: Error = await _work(library.import_bytes.bind(bytes), bytes.size())
	if result != OK:
		_share(false)
		_export.disabled = not _tape
		_delete.disabled = _entries.is_empty()
		_show_status(Library.message(result))
		return
	var duplicate := _entries.any(func(entry): return entry.name == library.last_saved)
	_refresh(library.last_saved, library.imported)
	library.imported = null
	_show_status("Already saved. Showing your existing replay." if duplicate else "Replay imported.")
