extends SceneTree
## File and UI round trips in a fresh test directory. No native dialogs,
## clipboard access, browser, network requests or user replay files.
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Tape := preload("res://client/replay/tape.gd")
const Library := preload("res://client/replay/library.gd")
const Transfer := preload("res://client/replay/transfer.gd")
const Rules := preload("res://client/game/rules.gd")
var _failed := false
var _profile: Node
var _folder := "test_replays_%d_%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
var _lib := Library.new(_folder)
var _played: Tape
var _ghost := 0
var _closed := false


func _initialize() -> void:
	create_timer(30.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error("Replay library failed at " + reason)
		_failed = true


static func _record(id: String, count := 25, mods := 0, offset := 0, finished := true) -> Tape:
	var track := Data.route(id, bool(mods & Rules.REVERSE))
	var tape := Tape.new()
	tape.begin(track, 2, mods, [
		{"id": 1, "name": "Nia", "car": "grt", "paint": 1, "token": "private-data"},
		{"id": 8, "name": "Jun", "car": "tofu", "paint": 0, "style": 3},
	])
	var first := Drive.grid(track.path, 1, track)
	var second := Drive.grid(track.path, 2, track)
	second.id = 8
	first.place = 2
	second.place = 1
	for i in count:
		var final := i == count - 1
		var ms := i * 100 + offset
		if final:
			first.finish_ms = ms if finished else -1
			second.finish_ms = ms - 45 if finished else -1
		first.z -= .01
		second.z -= .01
		tape.capture({
			"tick": 540 + i * 6, "time_ms": ms, "phase": "results" if final else "racing",
			"cars": [first, second],
		})
	return tape


func _storage() -> void:
	var bytes := _record("tide").encode()
	_check(_lib.list().is_empty(), "clean library")
	_check(_lib.import_bytes(bytes) == OK and _lib.list().size() == 1, "first save")
	var name := _lib.last_saved
	_check(not name.contains("Nia") and not name.contains("Jun"), "opaque local paths")
	var tape := _lib.read(name)
	_check(tape != null and tape.encode() == bytes and not tape.players[0].has("token"), "verified round trip")
	_check(_lib.import_bytes(bytes) == OK and _lib.last_saved == name and _lib.list().size() == 1,
		"duplicate import opens the existing recording")
	_check(_lib.erase("../" + name) != OK and _lib.read("user://replays/" + name) == null, "no arbitrary paths")
	_check(_lib.read(name) != null, "invalid delete preserves original")
	var broken := bytes.duplicate()
	broken[3] ^= 1
	_check(_lib.import_bytes(broken) == ERR_INVALID_DATA and _lib.list().size() == 1, "corrupt file rejected")
	var huge := PackedByteArray()
	huge.resize(Tape.MAX_BYTES + 1)
	_check(_lib.import_bytes(huge) == ERR_INVALID_DATA, "oversized buffer")
	var path := "user://" + _folder + "/" + name
	_check(Library.write_file(path, huge) == ERR_INVALID_DATA and _lib.read(name) != null,
		"refuse oversized export before opening a file")
	_check(Library.write_file(path, broken) == OK and _lib.read(name) == null, "changed file rechecked")
	_check(_lib.erase(name) == OK and _lib.erase(name) != OK, "delete invalid replay once")
	var long_track := "SD80304040404040404000000422a0c2000471c0c20004e120c2000560c0c20005e0b0c200067100c20006e1a0c200073280c200076380c200076480c200073580c20006e660c200067700c20005e750c200056740c20004e6e0c200047640c200042560c200094"
	var workshop := _record(long_track).encode()
	_check(long_track.length() == Data.Blueprint.MAX_CODE, "maximum-length SD8 fixture")
	_check(_lib.import_bytes(workshop) == OK, "save full workshop replay")
	var short_name := _lib.last_saved
	_check(short_name.length() < 150 and Data.route(long_track).record_id.length() < 80,
		"bounded ghost and replay filenames")
	_check(_lib.list()[0].track == long_track and _lib.read(short_name).track.id == long_track,
		"resolve full blueprint from bounded tape header")
	_check(_lib.import_bytes(workshop) == OK and _lib.last_saved == short_name, "reuse workshop replay")
	_check(_lib.erase(short_name) == OK, "erase workshop replay")
	var code := Transfer.code(bytes)
	_check(Transfer.parse_code(code) == bytes, "portable code round trip")
	for invalid in ["", "unrelated", Transfer.PREFIX + "$bad", Transfer.PREFIX + "A=BC", code + "++"]:
		_check(Transfer.parse_code(invalid).is_empty(), "invalid clipboard data")
	var rivals := Library.challengers(tape)
	_check(rivals.size() == 2 and rivals[0].driver.id == 8, "finisher order and sparse IDs")
	for blocked in [
		_record("mesa", 10, Rules.DEATH), _record("tide", 10, Rules.GARAGE),
		_record("aurora", 10, 0, 300), _record("bali", 10, 0, 0, false),
	]:
		_check(Library.challengers(blocked).is_empty(), "watch-only races")
	for i in Library.CAPACITY:
		_check(_lib.import_bytes(_record("tide", 30 + i).encode()) == OK, "bounded store")
	_check(_lib.import_bytes(bytes) == Library.FULL and _lib.list().size() == Library.CAPACITY,
		"full library never evicts a replay")
	_empty()


func _empty() -> void:
	for entry in _lib.list():
		_check(_lib.erase(entry.name) == OK, "cleanup")


func _layout(ui: Control) -> void:
	for i in 4:
		await process_frame
	var card: PanelContainer = ui.find_child("LibraryCard", true, false)
	_check(root.get_visible_rect().encloses(card.get_global_rect()), "landscape safe card")
	for button: Button in card.find_children("*", "Button", true, false):
		_check(card.get_global_rect().encloses(button.get_global_rect()), "action bounds " + button.name)


func _screen() -> void:
	var page := load("res://client/ui/replay_library.gd").new() as Control
	page.library = _lib
	root.add_child(page)
	page.closed.connect(func(): _closed = true)
	page.play.connect(func(tape): _played = tape)
	page.challenge.connect(func(tape, id): _played = tape; _ghost = id)
	await _layout(page)
	_check(page._export.disabled and page._delete.disabled, "empty actions disabled")
	page._import.pressed.emit()
	page._import_bytes(PackedByteArray([3]))
	_check(_lib.list().is_empty() and not page._status.text.is_empty(), "failed import stays safe")
	var bytes := _record("aurora", 2060, Rules.WEATHER | Rules.REVERSE).encode()
	await page._import_bytes(bytes)
	await _layout(page)
	_check(not page._working and page._tape.track.reverse and page._entries.size() == 1, "threaded import")
	page.find_child("WatchReplay", true, false).pressed.emit()
	_check(_played and _played.encode() == bytes, "play signal")
	var busy := load("res://client/ui/replay_library.gd").new() as Control
	busy.library = _lib
	root.add_child(busy)
	busy.closed.connect(func(): _closed = true)
	_check(busy._working, "large recording decodes asynchronously")
	busy.back()
	for i in 5:
		await process_frame
	_check(_closed and not busy._working, "Back during initial replay read is remembered")
	busy.free()
	_closed = false
	page._export.pressed.emit()
	await _layout(page)
	page.back()
	page.find_child("GhostRace", true, false).pressed.emit()
	await _layout(page)
	var setup: Control = page.find_child("GhostSetup", true, false)
	setup._choose(1)
	page.back()
	_check(_profile.model == "grt", "cancel car choice")
	page._ghost()
	setup = page.find_child("GhostSetup", true, false)
	setup._cycle(1)
	setup._choose(1)
	setup.find_child("StartGhost", true, false).pressed.emit()
	_check(_ghost == 1 and _profile.model != "grt" and _played.track.id == "aurora", "challenge with chosen car")
	page.back()
	page._delete.pressed.emit()
	await _layout(page)
	page.back()
	_check(_lib.list().size() == 1, "cancel deletion")
	page._delete.pressed.emit()
	page.find_child("DeleteForever", true, false).pressed.emit()
	_check(_lib.list().is_empty(), "confirmed deletion")
	for id in ["sakura", "monaco", "fuji", "aurora", "grove"]:
		_check(_lib.import_bytes(_record(id, 30, 255).encode()) == OK, "list entry")
	await page._refresh(_lib.last_saved)
	await _layout(page)
	_check(page.find_child("GhostRace", true, false).disabled, "watch-only notice")
	page.gamepad_cycle(1)
	await _layout(page)
	_check(page._index == 4, "shoulder page")
	page.back()
	_check(_closed, "library closes")
	page.free()


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.model = "grt"
	root.size = Vector2i(1152, 720)
	if DirAccess.dir_exists_absolute("user://" + _folder):
		quit(1)
		return
	_storage()
	await _screen()
	_empty()
	_check(DirAccess.remove_absolute("user://" + _folder) == OK, "no leftover files")
	if not _failed:
		print("Replay storage, transfer, bounds, ghost setup and confirmation passed")
	quit(1 if _failed else 0)
