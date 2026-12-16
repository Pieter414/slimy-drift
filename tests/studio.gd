extends SceneTree
## Camera, cut, desktop container and headless replay integration. No
## interactive file dialogs, live room, external encoder or GPU required.
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Tape := preload("res://client/replay/tape.gd")
const Reel := preload("res://client/replay/reel.gd")
const Path := preload("res://client/replay/camera_path.gd")
const Writer := preload("res://client/replay/movie_writer.gd")
const FilmAudio := preload("res://client/replay/film_audio.gd")
const Impact := preload("res://client/replay/impact.gd")
const Run := preload("res://client/replay/practice_run.gd")

var _failed := false
var _closed := false


func _initialize() -> void:
	create_timer(35.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		push_error("Studio failed at " + why)
		_failed = true


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.camera = 0
	root.size = Vector2i(1152, 720)
	_path()
	_movie()
	_moment()
	_old_format()
	var tape := _tape()
	_reel(tape)
	await _play(tape)
	if not _failed:
		print("Replay camera paths, crash analysis, What If, split views, Court and stereo AVI passed")
	quit(int(_failed))


## Recorded on v0.6 using the stock Workshop loop, an Office Chair and
## the last v6 horn. Do not regenerate this fixture from the new encoder.
func _old_format() -> void:
	var recording := Marshalls.base64_to_raw(
		"U0RSMreJIWsCADlHAAEBAP////8AU0Q2MDMwNDA0MDQwNDA0MDQwNDQ3MjIwZTYxMjIxMjZlMzA1ODZlNTgxNDU4Nj"
		+ "IwZjQ1NWEwYzAyU0Q2MDMwNDA0MDQwNDA0MDQwNDQ3MjIwZTYxMjIxMjZlMzA1ODZlNTgxNDU4NjIwZjQ1NWEwYzAy"
		+ "X2ljZTZfZGZmMjJkNWYBAQMFAAAAMFIAAABhAAAAZQAAAGNoYWlyAAAAAAAAl/9YAvoAAAAAAAAAAAAAAAAAAAAAAA"
		+ "AAAQAAAQAAAAAAAAAAAAAAAAAAAABkAAAAAACX/1gC+gAAAAAAAAAAAAAAAAAAAAAAAAABAAABAAAAAAAAAAAAAAAA"
		+ "AAAAAI5Mh2ctscXPBVCPptPl/cVj4qUhUnO48gnv8yZuBiCt")
	var tape := Tape.new()
	_check(tape.decode(recording), "restore original v6 Workshop replay")
	if tape.frames != 2:
		return
	_check(tape.players[0].style == 24 << 25 and tape.players[0].name == "Rae", "legacy horn and name")
	_check(tape._read_car(Tape.ROW, 1).lost == 0, "older replays start with attached wheels")
	_check(Tape.new().decode(tape.encode()), "convert legacy recording to current format")


func _path() -> void:
	var path := Path.new()
	var a := Transform3D(Basis(Vector3.UP, deg_to_rad(175.)), Vector3.ZERO)
	var b := Transform3D(Basis(Vector3.UP, deg_to_rad(-175.)), Vector3.RIGHT * 10.)
	_check(path.sample(1).is_empty(), "empty path")
	_check(path.put(800, b, 60.) and path.put(100, a, 20.), "out of order keys")
	_check(path.sample(0).ms == 100 and path.sample(999).ms == 800, "path endpoints")
	var midpoint := path.sample(450)
	_check(midpoint.pose.origin.is_equal_approx(Vector3.RIGHT * 5.) and midpoint.pose.basis.z.z < -.99,
		"interpolate position and shortest yaw arc")
	_check(is_equal_approx(midpoint.fov, 41.), "clamp zoom and interpolate")
	_check(path.put(100, b, 70.) and path.keys.size() == 2, "replace key")
	_check(path.nearby(100, -1).ms == 800 and path.nearby(800, 1).ms == 100, "wraparound keys")
	_check(path.remove(800) and not path.remove(801), "remove only the selected key")
	for i in range(1, Path.LIMIT):
		path.put(100 + i * 100, a, 42.)
	_check(not path.put(99999, a, 35.) and path.put(100, a, 35.), "bounded path")


func _movie() -> void:
	var writer := Writer.new()
	var dest := "user://movie-test-%d.avi" % OS.get_process_id()
	_check(writer.begin(dest + ".bad", false) == ERR_INVALID_PARAMETER, "extension enforcement")
	_check(writer.begin(dest, false) == OK, "staging open")
	var staging := writer._staging
	_check(writer.append(Image.create(8, 8, false, Image.FORMAT_RGB8)) != OK, "frame dimensions")
	writer.cancel()
	_check(not FileAccess.file_exists(staging), "cancel removes only staging file")
	for portrait: bool in [false, true]:
		var target := Writer.PORTRAIT if portrait else Writer.LANDSCAPE
		var image := Image.create(target.x, target.y, false, Image.FORMAT_RGB8)
		_check(writer.begin(dest, portrait) == OK, "movie destination")
		for i in 3:
			image.fill(Color.from_hsv(i * .18, .7, .9))
			_check(writer.append(image) == OK, "stream frame")
		_check(writer.finish() == OK, "finish and close movie")
		var data := FileAccess.get_file_as_bytes(dest)
		_check(data.slice(0, 4).get_string_from_ascii() == "RIFF" and data.decode_u32(4) == data.size() - 8,
			"RIFF length")
		_check(data.decode_u32(48) == 3 and data.decode_u32(64) == target.x and data.decode_u32(68) == target.y,
			"AVI stream shape")
		var idx := data.size() - 8 - 3 * Writer.INDEX_ENTRY
		_check(data.slice(idx, idx + 4).get_string_from_ascii() == "idx1", "keyframe index")
		for i in 3:
			var entry := idx + 8 + i * Writer.INDEX_ENTRY
			var offset := writer._movi + data.decode_u32(entry + 8)
			var length := data.decode_u32(entry + 12)
			_check(data.decode_u32(offset + 4) == length and offset % 2 == 0, "JPEG chunk size and padding")
			var photo := Image.new()
			_check(photo.load_jpg_from_buffer(data.slice(offset + 8, offset + 8 + length)) == OK
				and photo.get_size() == target, "decode every indexed frame")
		DirAccess.remove_absolute(dest)


func _tape() -> Tape:
	var tape := Tape.new()
	var track := Data.route("tide", false)
	var roster := [
		{"id": 1, "car": "trans", "name": "Sky", "paint": 0},
		{"id": 2, "car": "bajaj", "name": "Pepper", "paint": 3},
	]
	tape.begin(track, 1, 0, roster)
	var cars := [Drive.grid(track.path, 1, track), Drive.grid(track.path, 2, track)]
	for i in 321:
		cars[0].crash = .74 if i % 42 == 10 else 0.
		cars[1].roll = 2.37 if i == 52 else 0.
		cars[1].lost = 3 if i >= 94 else 0
		tape.capture({"time_ms": 500 + 100 * i, "tick": 570 + i * 6, "cars": cars})
	tape.capture({"time_ms": 32534, "tick": 2492, "phase": "results", "cars": cars})
	return tape


func _moment() -> void:
	var tape := Tape.new()
	var track := Data.route("tide", false)
	var roster := [
		{"id": 4, "car": "grt", "name": "Driver One", "paint": 0},
		{"id": 17, "car": "bajaj", "name": "Driver Two", "paint": 3},
	]
	var by_id := {4: roster[0], 17: roster[1]}
	tape.begin(track, 1, 0, roster)
	var cars := [Drive.grid(track.path, 1, track), Drive.grid(track.path, 2, track)]
	for i in 5:
		var hit := i >= 3
		cars[0].id = 4
		cars[0].x = 0.
		cars[0].yaw = 0.
		cars[0].z = -12. - i * .5
		cars[0].vz = -18. if hit else -5.
		cars[0].crash = .8 if i == 3 else 0.
		cars[1].id = 17
		cars[1].x = 0.
		cars[1].z = -4. - i * 1.96
		cars[1].vz = -6. if hit else -20.
		cars[1].hits = int(hit)
		if i == 1:
			tape.horn(17)
		tape.capture({"time_ms": 500 + 100 * i, "tick": 570 + i * 6, "cars": cars})
	var info := Impact.inspect(tape, {"ms": 800, "id": 4, "title": "BIG HIT"})
	_check(info.direction == "Rear" and info.other == 17 and info.closing == 54, "relative impact analysis")
	_check(info.speed == 18 and info.after == 65 and info.delta == 47 and info.power == 80, "impact strength")
	var run := Run.new(tape, 0, 800)
	_check(run.origin == 500 and not run._live.has(1), "partial recording branch with sparse ids")
	for i in 60:
		run.step(Vector2(0., .5), false, 0)
	_check(run._live.has(1) and run.frame.time_ms == 1500, "traffic continues beyond tape")
	var mixer := FilmAudio.new(root.get_node("Sound"))
	var writer := Writer.new()
	var dest := "user://movie-audio-%d.avi" % OS.get_process_id()
	var photo := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	_check(writer.begin(dest, false, true) == OK, "stereo open")
	_check(writer.append(photo) == ERR_INVALID_PARAMETER, "missing stereo block rejected")
	for i in 9:
		var ms := 500. + i * 1000. / Writer.FPS
		var block := mixer.block(tape, tape.at(ms), by_id, 4, Vector3.RIGHT, ms)
		_check(block.size() == Writer.AUDIO_BYTES and block.count(0) < block.size() / 2, "audible engine")
		if i == 3:
			_check(mixer._clips.size() == 1, "horn cue")
		if i == 8:
			_check(mixer._clips.size() >= 2, "impact cue")
		_check(writer.append(photo, block) == OK, "store one PCM block per frame")
	_check(writer.finish() == OK, "close stereo AVI")
	var data := FileAccess.get_file_as_bytes(dest)
	_check(data.decode_u32(56) == 2, "two AVI streams")
	var index := data.size() - 8 - 18 * Writer.INDEX_ENTRY
	for i in 9:
		var entry := index + 8 + (2 * i + 1) * Writer.INDEX_ENTRY
		var sample := writer._movi + data.decode_u32(entry + 8)
		_check(data.slice(sample, sample + 4).get_string_from_ascii() == "01wb" and
			data.decode_u32(sample + 4) == Writer.AUDIO_BYTES, "synchronized audio index")
	DirAccess.remove_absolute(dest)


func _reel(tape: Tape) -> void:
	var shots := Reel.crashes(tape)
	_check(shots.size() == Reel.CRASH_LIMIT and shots == Reel.crashes(tape), "deterministic crash edit")
	_check(shots.any(func(hit): return hit.id == 2 and hit.title == "LOOSE WHEEL"), "detached tyre priority")
	for i in range(1, shots.size()):
		_check(shots[i].ms - shots[i - 1].ms >= Reel.SPACING_MS, "no overlapping cuts")
	_check(Reel.crashes(Tape.new()).is_empty(), "quiet tape")


func _play(tape: Tape) -> void:
	var track := tape.track
	var circuit = load("res://client/world/circuit.gd").new()
	var fleet = load("res://client/driving/fleet.gd").new()
	var camera = load("res://client/driving/chase_camera.gd").new()
	var director = load("res://client/replay/director.gd").new()
	var players: Array[Dictionary] = []
	for player: Dictionary in tape.players:
		players.append(player.merged({"online": true}))
	root.add_child(circuit)
	circuit.build(track, 0)
	root.add_child(fleet)
	fleet.setup(track, players, circuit)
	root.add_child(camera)
	root.add_child(director)
	var initial := tape._raw.duplicate()
	director.start(tape, false, 1, fleet, camera, circuit, null)
	director.seek(tape.end_ms)
	director.frame_requested.emit(-1)
	_check(director.paused and director.time_ms == 32500, "previous recorded frame")
	director.frame_requested.emit(1)
	_check(director.time_ms == 32534, "irregular final interval")
	director.seek(529.)
	director.frame_requested.emit(-1)
	_check(director.time_ms == 500, "partial replay offset")
	director._open_studio()
	var studio: Control = director._studio
	for tab in studio.TABS.size():
		studio._select(tab)
		await process_frame
		await process_frame
		_check(root.get_visible_rect().encloses(studio._box.get_global_rect()), "studio tab bounds")
		_check(not studio._box.get_global_rect().intersects(director._panel.get_global_rect()), "seek bar clear")
	studio._select(0)
	studio._act("fly")
	var facing: Basis = camera.global_basis
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	finger.index = 3
	studio._unhandled_input(finger)
	var turn := InputEventScreenDrag.new()
	turn.relative = Vector2(49, 37)
	turn.index = 2
	studio._unhandled_input(turn)
	_check(camera.global_basis == facing, "ignore a different finger")
	turn.index = 3
	studio._unhandled_input(turn)
	_check(not camera.global_basis.is_equal_approx(facing), "native touch free look")
	finger.pressed = false
	studio._unhandled_input(finger)
	var origin: Vector3 = camera.global_position
	studio._act("rise")
	studio._act("aim")
	_check(camera.global_position.y > origin.y, "free flight")
	studio._select(1)
	studio._act("add")
	director.seek(2100)
	studio._act("forward")
	studio._act("add")
	_check(director._keys_ms == PackedInt32Array([500, 2100]), "camera keys on the seek bar")
	studio._act("run")
	director.tick(.5)
	_check(not director.paused and director.time_ms == 1000 and camera.global_transform.is_finite(), "path clock")
	director.tick(2.)
	_check(director.paused and director.time_ms == 2100, "path auto-pause")
	studio._select(2)
	_check(director._keys_ms.is_empty(), "camera markers stay on the path tab")
	studio._act("light")
	studio._act("blur")
	studio._act("brighter")
	_check(studio.rig._fill.visible and studio.rig._filter.visible, "photo look")
	studio._act("reset")
	_check(not studio.rig._fill.visible and not studio.rig._filter.visible, "restore look")
	studio._select(3)
	studio._saving(true)
	studio._count(60, 120)
	_check(studio._progress.visible and studio._progress.ratio == .5, "export progress reflects completed frames")
	studio._saving(false)
	studio._act("format")
	_check(studio.output.portrait, "vertical target")
	# Cancel from the save callback, before the render thread draws.
	studio.output.started.connect(studio.output.cancel, CONNECT_ONE_SHOT)
	studio.output.photo()
	_check(not studio.output.busy and not studio.output._target and not studio._status.visible,
		"cancel restores the editor and drops the capture viewport")
	studio._act("preview")
	_check(director.in_reel(), "funny crash edit")
	for i in 380:
		director.tick(.1)
	_check(not director.in_reel() and director.paused and director._start == tape.start_ms,
		"reel exits to full replay")
	studio._select(4)
	studio._act("next_hit")
	_check(studio._meter.visible and director.time_ms == studio._incident.ms, "inspect impact sample")
	studio._act("compare")
	_check(director._duel.other != director.focus_id() and studio.output.compare != null,
		"independent comparison cameras")
	director._select_car(1)
	_check(director._duel.other != director.focus_id(), "switching primary never duplicates camera")
	studio._act("cut")
	for i in 64:
		director.tick(.05)
	_check(director.in_reel() and camera.global_transform.is_finite(), "slow contact pass")
	studio._act("cut")
	studio._act("compare")
	_check(not director._duel and not studio.output.compare and director.paused, "end comparison")
	director.seek(10200)
	studio._act("compare")
	studio._act("what_if")
	_check(director.driving() and not studio.visible and not director._duel, "enter isolated practice")
	var branch = director._practice.run
	_check(branch.origin == 5200 and branch.frame.time_ms == 5200, "rewind five seconds")
	var driver: Dictionary = branch.cars[branch.index]
	var before := Vector2(driver.x, driver.z)
	for i in 90:
		branch.step(Vector2(.31, 1.), false, 0)
	director.tick(.01)
	_check(Vector2(driver.x, driver.z).distance_to(before) > 1., "live driving physics")
	director._practice._restart()
	_check(branch.frame.time_ms == 5200 and is_equal_approx(branch.cars[branch.index].x, before.x),
		"repeat from snapshot")
	director.end_drive()
	_check(not director.driving() and director.paused and director.time_ms == 10200 and director._duel != null
		and studio.visible, "restore studio and both cameras")
	_check(tape._raw == initial, "movie controls never alter tape")
	director.free()
	director = load("res://client/replay/director.gd").new()
	root.add_child(director)
	director.close_requested.connect(func(): _closed = true)
	director.start(tape, false, 1, fleet, camera, circuit, null)
	director.start_case(5300, 2)
	_check(director.focus_id() == 2 and director.time_ms == 3300 and director._end == 8300, "court window")
	director.tick(5.)
	_check(_closed, "court automatic return")
	director.free()
	camera.free()
	fleet.free()
	circuit.free()
