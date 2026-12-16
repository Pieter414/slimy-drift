extends SceneTree
const Archive := preload("res://client/game/archive.gd")
const Plan := preload("res://client/game/blueprint.gd")
const Transfer := preload("res://client/replay/transfer.gd")
var failed := false


class FailedSave extends "res://client/game/profile.gd":
	func save() -> bool:
		return false


func _initialize() -> void:
	create_timer(14.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error("Profile transfer failed at " + why)


func _disk_keys(p: Node) -> void:
	for key in [null, KEY_UP, KEY_ESCAPE, KEY_UNKNOWN, "V", KEY_S, KEY_J]:
		var loaded: Node = p.get_script().new()
		loaded.persistent = false
		loaded._saved.set_value("settings", "voice_mode", 2)
		loaded._saved.set_value("keys", "gas", KEY_V)
		if key != null:
			loaded._saved.set_value("keys", "talk", key)
		root.add_child(loaded)
		_check(loaded.keys.gas == KEY_V and loaded.can_bind(loaded.keys.talk), "preserved driving key")
		_check(loaded.keys.values().count(loaded.keys.talk) == 1, "no shared mic key")
		_check(loaded.voice_mode == (2 if key is int and key == KEY_J else 1), "only a confirmed key can transmit")
		loaded.free()
	var future: Node = p.get_script().new()
	future.persistent = false
	future._saved.set_value("settings", "voice_mode", 99)
	future._saved.set_value("keys", "talk", KEY_V)
	root.add_child(future)
	_check(future.voice_mode == 0, "unknown voice preference")
	future.free()


func _talk_key(p: Node, path: String) -> void:
	var backup := Archive.collect(p).duplicate(true)
	p.voice_mode = 2
	_check(Archive.restore(p, Archive.pack(backup), path) == OK and p.voice_mode == 2, "same key retains consent")
	backup.keys.talk = KEY_J
	var bytes := Archive.pack(backup)
	_check(Archive.restore(p, bytes, path) == OK and p.keys.talk == KEY_J and p.voice_mode == 1, "new key needs consent")
	_check(Archive.restore(p, FileAccess.get_file_as_bytes(path), path) == OK and p.voice_mode == 1, "undo never arms mic")
	p.voice_mode = 0
	_check(Archive.restore(p, bytes, path) == OK and p.voice_mode == 0, "changed key while off")
	p.voice_mode = 2
	p.bind("talk", KEY_V)
	_check(p.voice_mode == 2, "explicit talk rebinding")
	p.bind("gas", KEY_V)
	_check(p.voice_mode == 1 and p.keys.talk == KEY_W, "implicit talk swap")
	p.set_bindings(p.DEFAULT_KEYS.duplicate())
	var broken := FailedSave.new()
	broken.persistent = false
	root.add_child(broken)
	broken.voice_mode = 2
	_check(Archive.restore(broken, bytes, path) == ERR_FILE_CANT_WRITE, "profile write failure")
	_check(broken.voice_mode == 2 and broken.keys.talk == KEY_V, "rollback retains original consent")
	broken.free()


func _run() -> void:
	var p := root.get_node("Profile")
	p.persistent = false
	_disk_keys(p)
	p.driver_name = "Mochi ねこ"
	p.share_license = true
	p.voice_mode = 2
	p.touch_layouts = {"1": {"stick": [0, 8.0, 1.0, 110]}}
	p.pad.assign("gas", JOY_BUTTON_A)
	p.pad.trigger_zone = 13
	p.pad.set_curve("ab123defacabc123", [.1, -.9, .9, .1, .97, .04, .94])
	p._saved.set_value("driver", "server", "private.example")
	p._saved.set_value("private", "session", "private-secret")
	p.circuits.append(Plan.new().code())
	var custom := Plan.new()
	custom.timeline = 0x88d1
	custom.set_marker(0, 33) # A tunnel with blossoms.
	var extended := custom.code()
	p.circuits.append(extended)
	p.draft = extended
	p.certified = extended
	p.record_result(extended, 1, 54321)
	p.track = p.circuits[0]
	var circuit: String = p.track
	p.record_result(circuit, 1, 10000)
	p.record_result(circuit, 1, 11000, true)
	p.record_result(circuit, 1, 12000, false, true)
	p.championships[1] = ["tide", "grove", "mesa"]
	p.record_result("tide", 3, 254321)
	p.log_race("tide", 2, {"place":1, "finish_ms":223345, "drift":20, "hits":3,
		"recoveries":0}, {"car":"grt"}, 3, true, "Online")
	p.style = 1
	var source := Archive.collect(p)
	var bytes := Archive.pack(source)
	var txt := bytes.get_string_from_utf8()
	_check(not txt.contains("ab123defacabc123") and not txt.contains("calibration"), "hardware stays local")
	_check(not txt.contains("voice_mode") and not txt.contains("share_license") and not txt.contains("private"), "privacy")
	var got := Archive.read(p, bytes)
	_check(got.pad.gas == JOY_BUTTON_A and got.trigger_zone == 13, "controller bindings")
	var legacy := source.duplicate(true)
	legacy.erase("pad")
	legacy.erase("trigger_zone")
	_check(Archive.read(p, Archive.pack(legacy)).pad == p.pad.buttons, "keep bindings on old backup")
	for code in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_X, .1, "A", 255]:
		var invalid := source.duplicate(true)
		invalid.pad.gas = code
		_check(Archive.read(p, Archive.pack(invalid)).is_empty(), "controller conflict or reserved input")
	_check(not got.is_empty() and got.name == p.driver_name and got.totals.wins == 1, "round trip")
	_check(Transfer.parse_code(Transfer.code(bytes)) == bytes, "clipboard encoding")
	for key in [KEY_NONE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ESCAPE, KEY_UNKNOWN, KEY_MASK_CTRL | KEY_V]:
		var edited := source.duplicate(true)
		edited.keys.talk = key
		_check(Archive.read(p, Archive.pack(edited)).is_empty(), "reserved or invalid talk key")
	for mutation in [{"settings": {"voice_mode": 2}}, {"keys": {}},
			{"keys": source.keys.merged({"talk": source.keys.gas}, true)}, {"touch": {"k": []}},
			{"history": [{}]}, {"circuits": ["bad"]}, {"times": {}}, {"name": "x\ny"},
			{"totals": {"races": -1}}, {"styles": {"grt": Archive.Style.MAX_STYLE + 1}}]:
		_check(Archive.read(p, Archive.pack(source.merged(mutation, true))).is_empty(), "rejected malformed backup")
	var bad := bytes.duplicate()
	bad[-1] ^= 1
	_check(Archive.read(p, bad).is_empty(), "checksum")
	var path := "user://test-profile-%d.sdsave" % OS.get_process_id()
	p.driver_name = "B"
	p.voice_mode = 0
	p.share_license = false
	p.career = Archive.Book.new()
	p.circuits.clear()
	p.draft = ""
	p.certified = ""
	p.track = "tide"
	p.championships.clear()
	for section in Archive.SECTIONS:
		p._saved.erase_section(section)
	_check(Archive.restore(p, bytes, path) == OK, "restore")
	_check(p.track.begins_with("SD6") and p.career.history.size() == 1 and p.style == 1, "workshop, career and style")
	_check(p.best_time("tide", 3) == 254321 and p.championships.has(1) and p.touch_layouts.has("1"), "best time, cups and controls")
	_check(not p.share_license and not p.voice_mode and p._saved.get_value("driver", "server") == "private.example", "device preferences")
	_check(extended in p.circuits and p.draft == extended and p.certified == extended
		and p.best_time(extended, 1) == 54321, "SD8 forecast, markers and shortened record keys")
	_check(p.best_time(circuit, 1) == 10000 and p.best_time(circuit, 1, true) == 11000
		and p.best_time(circuit, 1, false, true) == 12000, "transferred Workshop records")
	if FileAccess.file_exists(path):
		var undo := FileAccess.get_file_as_bytes(path)
		_check(Archive.restore(p, undo, path) == OK and p.driver_name == "B" and p.best_time("tide", 3) == 0, "undo")
		_check(p.add_circuit(circuit) and p.best_time(circuit, 1) == 0 and p.best_time(circuit, 1, true) == 0
			and p.best_time(circuit, 1, false, true) == 0, "no previous profile times after adding the circuit again")
		p.circuits.clear()
		_talk_key(p, path)
		DirAccess.remove_absolute(path)
	var settings: Control = load("res://client/ui/settings.tscn").instantiate()
	root.add_child(settings)
	settings._select(5)
	var panel: Control = settings.get_node("%Controls").get_child(0)
	panel._preview(bytes)
	_check(panel._review.visible and p.driver_name == "B", "confirmation")
	panel._cancel()
	_check(not panel._review.visible and p.driver_name == "B", "cancel")
	p.voice_mode = 2
	p.bind("talk", KEY_J)
	panel._preview(bytes)
	_check(panel._summary.text.contains("Listen") and p.voice_mode == 2, "new talk key warning")
	panel._cancel()
	_check(p.voice_mode == 2 and p.keys.talk == KEY_J, "cancel retains consent")
	settings.close()
	await process_frame
	if not failed:
		print("Account-free save, privacy, validation, restore, undo and cancel passed")
	quit(int(failed))
