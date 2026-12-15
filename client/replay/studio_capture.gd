extends Node
## A second lens shares the active replay world. Its target has no canvas
## controls, so saving never records overlays, names, calls or microphones.
signal started
signal ended(message: String)
signal progress(count: int, limit: int)
signal movie_selected(path: String, reel: bool)

const Writer := preload("res://client/replay/movie_writer.gd")
const Transfer := preload("res://client/replay/transfer.gd")
var busy := false
var portrait := false
var _source: Camera3D
var _target: SubViewport
var _lens: Camera3D
var _writer: Writer
var _dialog: FileDialog
var _pending: Image
var _reel := false
var _generation := 0


static func can_movie() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web") and not OS.has_feature("mobile")


func setup(source: Camera3D) -> void:
	_source = source


func _make_target() -> void:
	_target = SubViewport.new()
	_target.size = Writer.PORTRAIT if portrait else Writer.LANDSCAPE
	_target.world_3d = _source.get_world_3d()
	_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_target.msaa_3d = _source.get_viewport().msaa_3d
	add_child(_target)
	_lens = Camera3D.new()
	_lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_target.add_child(_lens)
	_lens.make_current()


func _request() -> void:
	_lens.global_transform = _source.global_transform
	_lens.near = _source.near
	_lens.far = _source.far
	_lens.cull_mask = _source.cull_mask
	_lens.fov = _source.fov
	_target.render_target_update_mode = SubViewport.UPDATE_ONCE


func _begin_capture() -> int:
	# A cancel followed by another save can occur before post-draw resumes.
	# Never let a suspended photo consume the next clip's viewport or writer.
	_generation += 1
	var generation := _generation
	busy = true
	_make_target()
	started.emit()
	return generation


func photo() -> void:
	if busy or _dialog:
		return
	var generation := _begin_capture()
	if not busy or _generation != generation:
		return
	_request()
	await RenderingServer.frame_post_draw
	if not busy or _generation != generation:
		return
	_pending = _target.get_texture().get_image()
	_drop_target()
	busy = false
	if not _pending or _pending.is_empty():
		ended.emit("No picture. Check the renderer and try again.")
	elif OS.has_feature("web"):
		JavaScriptBridge.download_buffer(_pending.save_png_to_buffer(), _suggest("png"), "image/png")
		_pending = null
		ended.emit("PNG download requested.")
	else:
		_pick("png")


func choose_movie(reel: bool) -> void:
	if busy or _dialog or not can_movie():
		return
	_reel = reel
	_pick("avi")


func _suggest(extension: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	return "Slimmy-Drift-" + stamp + "." + extension


func _pick(extension: String) -> void:
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dialog.title = "Save replay photo" if extension == "png" else "Save silent replay video"
	_dialog.add_filter("*." + extension, "PNG image" if extension == "png" else "Motion JPEG video",
		"image/png" if OS.get_name() == "Android" else "")
	if OS.has_feature("pc"):
		var target := OS.SYSTEM_DIR_PICTURES if extension == "png" else OS.SYSTEM_DIR_MOVIES
		var folder := OS.get_system_dir(target)
		if not DirAccess.dir_exists_absolute(folder):
			folder = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if DirAccess.dir_exists_absolute(folder):
			_dialog.current_dir = folder
	_dialog.current_file = _suggest(extension)
	_dialog.canceled.connect(cancel, CONNECT_ONE_SHOT)
	_dialog.file_selected.connect(_selected.bind(extension), CONNECT_ONE_SHOT)
	add_child(_dialog)
	_dialog.popup_centered_clamped(Vector2i(860, 536), .88)


func _selected(path: String, extension: String) -> void:
	_close_dialog()
	if not path.begins_with("content://") and path.get_extension().to_lower() != extension:
		_pending = null
		ended.emit("Use a file name ending in ." + extension)
		return
	if _pending:
		var file := FileAccess.open(path, FileAccess.WRITE)
		var ok := false
		if file:
			var data := _pending.save_png_to_buffer()
			if not data.is_empty():
				file.store_buffer(data)
				file.flush()
				ok = file.get_error() == OK
			file.close()
		_pending = null
		ended.emit("Photo saved." if ok else "Photo could not be saved. Check storage and permissions.")
	elif extension == "avi":
		movie_selected.emit(path, _reel)


func record(path: String, seconds: int, advance: Callable) -> void:
	if busy or _dialog or not can_movie():
		return
	_writer = Writer.new()
	if _writer.begin(path, portrait) != OK:
		_writer.cancel()
		_writer = null
		ended.emit("Choose a writable .avi file.")
		return
	var limit := clampi(seconds * Writer.FPS, 1, Writer.MAX_FRAMES)
	var generation := _begin_capture()
	for i in limit:
		if not busy or _generation != generation:
			return
		_request()
		await RenderingServer.frame_post_draw
		if not busy or _generation != generation:
			return
		var image := _target.get_texture().get_image()
		var err := _writer.append(image)
		if err != OK:
			_writer.cancel()
			_writer = null
			_drop_target()
			busy = false
			var full := "Clip exceeded 256 MiB. Try a shorter shot."
			ended.emit(full if err == ERR_OUT_OF_MEMORY else "Video failed. Check storage and permissions.")
			return
		progress.emit(_writer.frames, limit)
		if not busy or _generation != generation:
			return
		if i + 1 == limit or not advance.call(1. / Writer.FPS):
			break
	if not busy or _generation != generation:
		return
	var saved := _writer.finish() == OK
	_writer = null
	_drop_target()
	busy = false
	ended.emit("Video saved." if saved else "Could not finish the video. Check storage and permissions.")


func _drop_target() -> void:
	if _target:
		_target.queue_free()
		_target = null
		_lens = null


func _close_dialog() -> void:
	if _dialog:
		_dialog.queue_free()
		_dialog = null


func cancel() -> void:
	_cleanup()
	ended.emit("Save canceled.")


func _cleanup() -> void:
	busy = false
	if _writer:
		_writer.cancel()
		_writer = null
	_close_dialog()
	_drop_target()
	_pending = null


func _exit_tree() -> void:
	_cleanup()
