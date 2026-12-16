extends RefCounted
## A file name only supplies a fast local catalog hint. Playing, challenging
## and sharing always use a bounded, decoded Tape. No object deserialization.
const Data := preload("res://client/game/catalog.gd")
const Tape := preload("res://client/replay/tape.gd")
const Rules := preload("res://client/game/rules.gd")
const CAPACITY := 24
const BYTE_LIMIT := 96 * 1024 * 1024
const FULL := ERR_OUT_OF_MEMORY

var last_saved := ""
var imported: Tape
var _folder: String


func _init(folder := "replays") -> void:
	# Tests use their own disposable subdirectory.
	_folder = folder if folder.is_valid_identifier() else ""


static func save(tape: Tape) -> Error:
	if not tape:
		return ERR_INVALID_DATA
	var library := new()
	return library.import_bytes(tape.encode())


static func message(status: Error) -> String:
	match status:
		OK: return "Replay saved. Find it in Studio under Replays."
		FULL: return "Replay library full. Export and delete a replay to make room."
		ERR_INVALID_DATA: return "This replay is damaged or needs another game version."
		ERR_FILE_NOT_FOUND: return "This replay is no longer on this device."
		ERR_FILE_CANT_READ: return "Couldn’t read this file. Choose a .sdr replay up to %d MiB." % (Tape.MAX_BYTES / 1048576)
		_: return "Couldn’t save the replay. Check storage and file access."


static func _digest(bytes: PackedByteArray) -> String:
	var hasher := HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	hasher.update(bytes)
	return hasher.finish().hex_encode()


func _directory(create := false) -> DirAccess:
	var root := DirAccess.open("user://")
	if _folder.is_empty() or not root or root.is_link(_folder):
		return null
	if not root.dir_exists(_folder):
		if not create or root.make_dir(_folder) != OK:
			return null
	return root if root.change_dir(_folder) == OK else null


static func _parts(name: String) -> PackedStringArray:
	if not name.ends_with(".sdr") or name.length() > 215:
		return []
	var parts := name.trim_suffix(".sdr").split("-")
	if parts.size() != 3 or parts[0].length() != 13 or not parts[0].is_valid_int():
		return []
	if not parts[1].is_valid_identifier() or parts[2].length() != 64 or not parts[2].is_valid_hex_number():
		return []
	return parts


## A complete SD8 code can be 207 characters. Instead of making an
## overlong file name, read only a bounded prefix for these catalogue hints.
## Playback still validates the full file and its digest before use.
static func _track_hint(path: String, tag: String) -> String:
	if not tag.begins_with("ws8_"):
		return tag
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < Tape.HEADER:
		return ""
	var header := file.get_buffer(Tape.HEADER)
	if header.size() != Tape.HEADER or header.decode_u32(0) != Tape.MAGIC_8 or header[10] > Data.Blueprint.MAX_CODE:
		return ""
	var id := file.get_buffer(header[10]).get_string_from_ascii()
	return id if id.length() == header[10] and id.begins_with("SD8") and Data.storage_key(id) == tag else ""


## Never decode every replay per page.
func list() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var dir := _directory()
	if not dir or dir.list_dir_begin() != OK:
		return entries
	var name := dir.get_next()
	while not name.is_empty() and entries.size() < CAPACITY:
		var parts := _parts(name)
		if parts.size() and not dir.current_is_dir() and not dir.is_link(name):
			var path := dir.get_current_dir().path_join(name)
			entries.append({
				"name": name, "stamp": parts[0].to_int(), "track": _track_hint(path, parts[1]),
				"size": maxi(FileAccess.get_size(path), 0),
			})
		name = dir.get_next()
	dir.list_dir_end()
	entries.sort_custom(func(a, b): return a.stamp > b.stamp)
	return entries


static func read_file(path: String, limit := Tape.MAX_BYTES) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return PackedByteArray()
	var size := file.get_length()
	if size <= 0 or size > mini(limit, Tape.MAX_BYTES):
		return PackedByteArray()
	var bytes := file.get_buffer(size)
	return bytes if bytes.size() == size else PackedByteArray()


static func write_file(path: String, bytes: PackedByteArray) -> Error:
	if bytes.is_empty() or bytes.size() > Tape.MAX_BYTES:
		return ERR_INVALID_DATA
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return ERR_FILE_CANT_WRITE
	var written := file.store_buffer(bytes)
	file.flush()
	var ok := written and file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	return OK if ok else ERR_FILE_CANT_WRITE


func read(name: String) -> Tape:
	var parts := _parts(name)
	var dir := _directory()
	if parts.is_empty() or not dir or dir.is_link(name):
		return null
	var bytes := read_file(dir.get_current_dir().path_join(name))
	var tape := Tape.new()
	if bytes.is_empty() or _digest(bytes) != parts[2] or not tape.decode(bytes):
		return null
	return tape if Data.storage_key(tape.track.id) == parts[1] else null


func import_bytes(bytes: PackedByteArray) -> Error:
	last_saved = ""
	imported = null
	var verified := Tape.new()
	if bytes.is_empty() or bytes.size() > Tape.MAX_BYTES or not verified.decode(bytes):
		return ERR_INVALID_DATA
	var dir := _directory(true)
	if not dir:
		return ERR_CANT_CREATE
	var fingerprint := _digest(bytes)
	var entries := list()
	var used := 0
	for entry: Dictionary in entries:
		used += entry.size
		if entry.track == verified.track.id and entry.name.ends_with("-" + fingerprint + ".sdr") and (
			read_file(dir.get_current_dir().path_join(entry.name)) == bytes
		):
			last_saved = entry.name
			imported = verified
			return OK
	if entries.size() >= CAPACITY or used + bytes.size() > BYTE_LIMIT:
		return FULL
	# An incoming name, timestamp or driver label can never choose a path.
	var now := int(Time.get_unix_time_from_system() * 1000.)
	if entries.size():
		now = maxi(now, entries[0].stamp + 1)
	var name := "%013d-%s-%s.sdr" % [now, Data.storage_key(verified.track.id), fingerprint]
	if _parts(name).is_empty() or dir.file_exists(name) or dir.is_link(name):
		return ERR_CANT_CREATE
	var temp := name + ".part"
	if dir.file_exists(temp) or dir.is_link(temp):
		return ERR_CANT_CREATE
	var status := write_file(dir.get_current_dir().path_join(temp), bytes)
	if status == OK:
		status = dir.rename(temp, name)
	if status != OK:
		if dir.file_exists(temp):
			dir.remove(temp)
		return status
	last_saved = name
	imported = verified
	return OK


func erase(name: String) -> Error:
	var dir := _directory()
	if _parts(name).is_empty() or not dir or dir.is_link(name) or not dir.file_exists(name):
		return ERR_FILE_NOT_FOUND
	return dir.remove(name)


static func challengers(tape: Tape) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	if not tape or tape.start_ms > 200 or tape.mods & (Rules.DEATH | Rules.GARAGE):
		return choices
	var final: Dictionary = tape.at(tape.end_ms)
	for car: Dictionary in final.cars:
		if car.finish_ms <= 0:
			continue
		for driver: Dictionary in tape.players:
			if driver.id == car.id:
				choices.append({"driver": driver, "time": int(car.finish_ms)})
				break
	choices.sort_custom(func(a, b): return a.time < b.time)
	return choices
