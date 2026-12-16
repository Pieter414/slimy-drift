extends Node
## Pick one user-chosen replay or export one copy. Browser reads are capped
## before FileReader allocates an ArrayBuffer. No scripts or URLs come from a file.
signal selected(data: PackedByteArray)
signal status(text: String)

const Tape := preload("res://client/replay/tape.gd")
const Library := preload("res://client/replay/library.gd")
const PREFIX := "SLIMMY-REPLAY:"
const TYPE := "application/octet-stream"
var extension := "sdr"
var description := "replay"
var prefix := PREFIX
var limit := Tape.MAX_BYTES
var _dialog: FileDialog
var _input: JavaScriptObject
var _reader: JavaScriptObject
var _callbacks: Array[JavaScriptObject] = []
var _clipboard_callbacks: Array[JavaScriptObject] = []


static func can_pick() -> bool:
	if OS.has_feature("web"):
		return Engine.has_singleton("JavaScriptBridge")
	return DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) or OS.has_feature("pc")


static func can_copy() -> bool:
	if OS.has_feature("web"):
		var navigator := JavaScriptBridge.get_interface("navigator")
		return navigator != null and navigator.clipboard != null
	return DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)


func choose() -> void:
	if OS.has_feature("web"):
		_web_pick()
	else:
		_native_dialog()


func export_file(data: PackedByteArray, suggested: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(data, suggested, _media_type())
		status.emit("Download requested. Check your browser’s downloads.")
	else:
		_native_dialog(data, suggested)


func _media_type() -> String:
	return "image/png" if extension == "png" else TYPE


func _native_dialog(data := PackedByteArray(), suggested := "") -> void:
	if _dialog:
		return
	var save := not data.is_empty()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = ("Export " if save else "Import ") + description
	_dialog.add_filter("*." + extension, "Slimmy Drift " + description, _media_type() if OS.get_name() == "Android" else "")
	if OS.has_feature("pc"):
		var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if DirAccess.dir_exists_absolute(downloads):
			_dialog.current_dir = downloads
	_dialog.current_file = suggested
	_dialog.canceled.connect(_dismiss, CONNECT_ONE_SHOT)
	_dialog.file_selected.connect(_picked.bind(data), CONNECT_ONE_SHOT)
	add_child(_dialog)
	_dialog.popup_centered_clamped(Vector2i(850, 520), .86)


func _dismiss() -> void:
	if _dialog:
		_dialog.queue_free()
		_dialog = null


func _picked(path: String, data: PackedByteArray) -> void:
	_dismiss()
	if data.is_empty():
		_accept(Library.read_file(path, limit))
		return
	# SAF picks an opaque document URI. On desktops keep the exact confirmed
	# destination and avoid silently changing a different file's extension.
	if not path.begins_with("content://") and path.get_extension().to_lower() != extension:
		status.emit("Choose a file name ending in .%s." % extension)
		return
	var result := Library.write_file(path, data)
	var msg := "Replay exported. Send the .sdr file to a friend." if extension == "sdr" else "Profile backup exported."
	if extension == "png":
		msg = "Friendship report saved."
	status.emit(msg if result == OK else "Couldn’t export. Check storage and file access.")


func _accept(data: PackedByteArray) -> void:
	if data.is_empty() or data.size() > limit:
		status.emit(Library.message(ERR_FILE_CANT_READ) if extension == "sdr" else "Choose a valid .sdsave file up to 128 KiB.")
	else:
		selected.emit(data)


func _web_pick() -> void:
	_clear_web()
	var document := JavaScriptBridge.get_interface("document")
	if not document:
		status.emit("File selection is unavailable in this browser.")
		return
	_input = document.createElement("input")
	_input.type = "file"
	_input.accept = "." + extension + "," + TYPE
	_input.hidden = true
	_input.onchange = _callback(_web_file)
	_input.oncancel = _callback(_web_cancel)
	document.body.appendChild(_input)
	_input.click()


func _callback(method: Callable) -> JavaScriptObject:
	var handle := JavaScriptBridge.create_callback(method)
	_callbacks.append(handle)
	return handle


func _web_file(_args: Array) -> void:
	if not _input or not _input.files.length:
		_clear_web()
		return
	var file: JavaScriptObject = _input.files.item(0)
	if not file or file.size <= 0 or file.size > limit:
		_web_error([])
		return
	_reader = JavaScriptBridge.create_object("FileReader")
	_reader.onload = _callback(_web_loaded)
	_reader.onerror = _callback(_web_error)
	_reader.onabort = _callback(_web_cancel)
	_reader.readAsArrayBuffer(file)


func _web_loaded(_args: Array) -> void:
	if not _reader:
		return
	var buffer: JavaScriptObject = _reader.result
	var data := PackedByteArray()
	if buffer and JavaScriptBridge.is_js_buffer(buffer) and buffer.byteLength <= limit:
		data = JavaScriptBridge.js_buffer_to_packed_byte_array(buffer)
	_clear_web()
	_accept(data)


func _web_error(_args: Array) -> void:
	_clear_web()
	status.emit(Library.message(ERR_FILE_CANT_READ) if extension == "sdr" else "Choose a valid .sdsave file up to 128 KiB.")


func _web_cancel(_args: Array) -> void:
	_clear_web()


func _clear_web() -> void:
	if _reader:
		_reader.onload = null
		_reader.onerror = null
		_reader.onabort = null
		if _reader.readyState == 1:
			_reader.abort()
		_reader = null
	if _input:
		_input.onchange = null
		_input.oncancel = null
		_input.remove()
		_input = null
	_callbacks.clear()


func cancel() -> void:
	_clear_web()
	_clipboard_callbacks.clear()
	_dismiss()


func _exit_tree() -> void:
	_clear_web()
	_clipboard_callbacks.clear()


## Portable offline fallback for platforms without a native document picker.
## The clipboard is touched only on an explicit Copy or Paste button press.
static func code(data: PackedByteArray) -> String:
	if data.is_empty() or data.size() > Tape.MAX_BYTES:
		return ""
	return PREFIX + Marshalls.raw_to_base64(data)


static func parse_code(value: String) -> PackedByteArray:
	if value.length() > PREFIX.length() + 4 * ceili(Tape.MAX_BYTES / 3.):
		return PackedByteArray()
	if not value.begins_with(PREFIX):
		return PackedByteArray()
	var payload := value.substr(PREFIX.length())
	if payload.is_empty() or payload.length() % 4 != 0:
		return PackedByteArray()
	# Marshalls reports malformed Base64 as an engine error. Reject illegal
	# characters and padding before touching the decoder.
	var raw := payload.trim_suffix("=").trim_suffix("=")
	if RegEx.create_from_string("[^A-Za-z0-9+/]").search(raw):
		return PackedByteArray()
	var data := Marshalls.base64_to_raw(payload)
	return data if data.size() <= Tape.MAX_BYTES else PackedByteArray()


func copy(data: PackedByteArray) -> void:
	var text := prefix + Marshalls.raw_to_base64(data) if data.size() <= limit else ""
	if OS.has_feature("web"):
		var clipboard: JavaScriptObject = JavaScriptBridge.get_interface("navigator").clipboard
		_wait_for_clipboard(clipboard.writeText(text), _copied)
	else:
		DisplayServer.clipboard_set(text)
		_copied([])


func _copied(_args: Array) -> void:
	_clipboard_callbacks.clear()
	status.emit("Code copied. Send it as plain text to a friend." if extension == "sdr" else "Backup copied. Keep this code private.")


func paste() -> void:
	if OS.has_feature("web"):
		var clipboard: JavaScriptObject = JavaScriptBridge.get_interface("navigator").clipboard
		_wait_for_clipboard(clipboard.readText(), _pasted)
	else:
		_pasted([DisplayServer.clipboard_get()])


func _pasted(args: Array) -> void:
	_clipboard_callbacks.clear()
	var data := PackedByteArray()
	if args.size() and args[0] is String and args[0].length() <= prefix.length() + 4 * ceili(limit / 3.0) and args[0].begins_with(prefix):
		data = parse_code(PREFIX + args[0].trim_prefix(prefix))
	if data.is_empty():
		status.emit("Copy a Slimmy Drift %s code first." % description)
	else:
		_accept(data)


func _wait_for_clipboard(promise: JavaScriptObject, done: Callable) -> void:
	# Browsers require a user gesture and can decline clipboard permission.
	var ok := JavaScriptBridge.create_callback(done)
	var denied := JavaScriptBridge.create_callback(_clipboard_denied)
	_clipboard_callbacks.assign([ok, denied])
	promise.then(ok, denied)


func _clipboard_denied(_args: Array) -> void:
	_clipboard_callbacks.clear()
	status.emit("Clipboard unavailable. Try a .%s file instead." % extension)
