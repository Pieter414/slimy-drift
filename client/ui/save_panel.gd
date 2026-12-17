extends VBoxContainer
signal restored
const UI := preload("res://client/ui/widgets.gd")
const CloudPanel := preload("res://client/ui/cloud_panel.gd")
const Archive := preload("res://client/game/archive.gd")
const FileTransfer := preload("res://client/replay/transfer.gd")
const Library := preload("res://client/replay/library.gd")
var _folder := UI.column(10)
var _cloud := CloudPanel.new()
var _tabs := UI.row(7)
var _transfer := FileTransfer.new()
var _note: Label
var _actions := UI.column(10)
var _review := UI.column(10)
var _summary: Label
var _confirm: Button
var _undo: Button
var _pending := PackedByteArray()
var _origin: Control


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_transfer.description = "profile"
	_transfer.prefix = "SLIMMY-PROFILE:"
	_transfer.extension = "sdsave"
	_transfer.limit = Archive.MAX_BYTES
	add_child(_transfer)
	_transfer.selected.connect(_preview)
	_transfer.status.connect(_status)
	add_child(_tabs)
	for item in [["Files", "files"], ["Cloud", "cloud"], ["Friends", "friends"]]:
		var button := UI.button(item[0], _select.bind(item[1]), "Quiet", 48)
		button.add_theme_font_size_override("font_size", 18)
		_tabs.add_child(UI.expand(button))
	add_child(_folder)
	add_child(_cloud)
	_cloud.preview.connect(func(bytes):
		_select("files")
		_preview(bytes)
	)
	_select("files")
	_folder.add_child(UI.label("Take your garage with you", 24, true))
	_note = UI.label("", 17, false, UI.SUBTLE)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_folder.add_child(_note)
	_status("Your backup includes your name, career, story, presets, garage, times, settings, Workshop and cups. Share replays separately. Keep backups private.")
	_folder.add_child(_actions)
	if FileTransfer.can_pick():
		var files := UI.row()
		files.add_child(UI.expand(UI.button("Export .sdsave", _export, "Primary", 52)))
		files.add_child(UI.expand(UI.button("Import .sdsave", _transfer.choose, "", 52)))
		_actions.add_child(files)
	if FileTransfer.can_copy():
		var codes := UI.row()
		codes.add_child(UI.expand(UI.button("Copy backup", _copy, "Quiet", 48)))
		codes.add_child(UI.expand(UI.button("Paste backup", _transfer.paste, "Quiet", 48)))
		_actions.add_child(codes)
	_undo = UI.button("Restore previous profile", _previous, "Quiet", 48)
	_actions.add_child(_undo)
	_undo.visible = FileAccess.file_exists(Archive.PREVIOUS)
	_folder.add_child(_review)
	_summary = UI.label("", 19, true)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_review.add_child(_summary)
	var controls := UI.row()
	var cancel := UI.button("Cancel", _cancel, "Quiet")
	controls.add_child(UI.expand(cancel))
	_confirm = UI.button("Replace profile", _restore, "Primary")
	controls.add_child(UI.expand(_confirm))
	_review.add_child(controls)
	_review.hide()


func _select(id: String) -> void:
	var names := ["files", "cloud", "friends"]
	for i in names.size():
		_tabs.get_child(i).theme_type_variation = &"Primary" if id == names[i] else &"Quiet"
	_folder.visible = id == "files"
	_cloud.visible = not _folder.visible
	if _cloud.visible:
		_cloud.page(id)


func _status(message: String) -> void:
	_note.text = message


func _export() -> void:
	_transfer.export_file(Archive.pack(Archive.collect(Profile)), "Slimmy-Drift-%s.sdsave" % Time.get_date_string_from_system())


func _copy() -> void:
	_transfer.copy(Archive.pack(Archive.collect(Profile)))


func _previous() -> void:
	_preview(Library.read_file(Archive.PREVIOUS, Archive.MAX_BYTES))


func _preview(bytes: PackedByteArray) -> void:
	var data := Archive.read(Profile, bytes)
	if data.is_empty():
		_status("Invalid or damaged backup. Your current profile is unchanged.")
		return
	_origin = get_viewport().gui_get_focus_owner()
	_pending = bytes
	_summary.text = "%s   ·   %s\n%d races   ·   %d wins   ·   %d custom tracks" % [
		data.name if data.name else "Driver", Archive.Data.cars[data.car].name,
		data.totals.races, data.totals.wins, data.circuits.size()
	]
	var trip := Archive.RoadTrip.progress(data.story)
	_summary.text += "\nRoad Trip  %d%%   ·   %d stars   ·   %d saved presets" % [
		trip.percent, trip.stars, data.race_presets.get("items", []).size(),
	]
	_status("Replace this device’s progress and settings? Your current profile will be saved here as a backup. Server address and privacy choices stay on this device.")
	if Profile.voice_mode == 2 and Profile.keys.talk != data.keys.talk:
		_summary.text += "\nThe talk key will change to %s. Proximity chat will switch to Listen." % OS.get_keycode_string(data.keys.talk)
	_actions.hide()
	_review.show()
	_confirm.get_parent().get_child(0).grab_focus()


func _cancel() -> void:
	_pending = PackedByteArray()
	_review.hide()
	_actions.show()
	_status("Profile unchanged.")
	if is_instance_valid(_origin) and _origin.is_visible_in_tree():
		_origin.grab_focus()


func _restore() -> void:
	var was_talking := Profile.voice_mode == 2
	var result := Archive.restore(Profile, _pending)
	_cancel()
	if result == OK:
		_undo.show()
		_status("Garage restored. You can switch back to your previous profile below.")
		if was_talking and Profile.voice_mode == 1:
			_status("Garage restored. Your talk key changed. Turn Hold to talk back on in Audio when ready.")
		restored.emit()
	else:
		_status("Couldn’t restore the backup. Check the file and free space.")
