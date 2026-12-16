extends SceneTree
## Replay format, interpolation, recording from actual race signals and imports.
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Race := preload("res://client/driving/local_race.gd")
const Rules := preload("res://client/game/rules.gd")
const Reel := preload("res://client/replay/reel.gd")
const Tape := preload("res://client/replay/tape.gd")

var _errors := 0


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	var bytes := _round_trip()
	_validate(bytes)
	_legacy()
	_current()
	_local()
	_shortcuts()
	_high_summits()
	_wide_shoulder()
	_finish_photo()
	_late_join()
	# The largest allowed race fits without relying on compression.
	var metadata := Tape.HEADER + Tape.DIGEST + 510 + 10 * (Tape.PREFIX + 64 * 4 + 255)
	_check(metadata + Tape.MAX_FRAMES * (Tape.ROW + 10 * Tape.CAR) <= Tape.MAX_BYTES, "size bound")
	if _errors == 0:
		print("Replay recording, seeking, highlights and safe imports passed")
	quit(int(_errors > 0))


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error("Replay test failed: " + what)
		_errors += 1


## Real recordings made by the v0.5.0 and v0.7.0 encoders. The latter
## cover stock and Workshop fingerprints. Studio also checks SDR2.
func _legacy() -> void:
	var original := Marshalls.base64_to_raw(
		"U0RSMdjZIWsCAAQSAAEBAP////90aWRldGlkZV9pY2U1XzA1NGMwZTc4AQEDAxIAAABTAAAAbwAAAGwAAABncnQAAAAAA"
		+ "ACX/wAA+gAAAAAAAAAAAAAAAAAAAAAAAAABAAABAAAAAAAAAAAAAAAAAAAAAGQAAAAAAJf/AAD6AAAAAAAAAAAAAAAAAA"
		+ "AAAAAAAAEAAAEAAAAAAAAAAAAAAAAAAAAABUqB6OWyzVtVXle0e4/DJSCu2n93G6M1E+DCiGDchtk=")
	var stock := Marshalls.base64_to_raw(
		"U0RSM7jZIWsCAAQSAAIBAP////8AAAAGdGlkZXRpZGVfaWNlN18xZmEyNGFhYwECAwUFAAAAAAAIAE0AAABpAAAAYQAAA"
		+ "GZsaW50AAAAAAAAl/8AAPoAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAQAAAAAAAAAAAAAAAAAAAAAAAQIAAwAqAAAAWAIAAA"
		+ "AAABwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZAAAAAAAl/8AAPoAAAAAAAAAAAAAAAAAAAAAAAAAAQAAAQAAAAA"
		+ "AAAAAAAAAAAAAAAAAAQIAAwAqAAAAWAIAAAAAABwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAw2p6iI9XyeenADKf"
		+ "uZx5t2kdRGdIlDLFGgBr2ggXswc=")
	var workshop := Marshalls.base64_to_raw(
		"U0RSM7jZIWsCADlHAAIBAP////8AAAAGU0Q2MDMwNDA0MDQwNDA0MDQwNDQ3MjIwZTYxMjIxMjZlMzA1ODZlNTgxNDU4N"
		+ "jIwZjQ1NWEwYzAyU0Q2MDMwNDA0MDQwNDA0MDQwNDQ3MjIwZTYxMjIxMjZlMzA1ODZlNTgxNDU4NjIwZjQ1NWEwYzAyX2"
		+ "ljZTdfZjhjMzg5MDIBAgMFBQAAAAAACABNAAAAaQAAAGEAAABmbGludAAAAAAAAJf/WAL6AAAAAAAAAAAAAAAAAAAAAAA"
		+ "AAAEAAAEAAAAAAAAAAAAAAAAAAAAAAAECAAMAKgAAAFgCAAAAAAAcAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGQA"
		+ "AAAAAJf/WAL6AAAAAAAAAAAAAAAAAAAAAAAAAAEAAAEAAAAAAAAAAAAAAAAAAAAAAAECAAMAKgAAAFgCAAAAAAAcAAAAA"
		+ "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAPUP63bOEiZcxPl4qs9Z+ctsxi8aIvN7ScyESMvkWrJb")
	for data in [original, stock, workshop]:
		var tape := Tape.new()
		_check(tape.decode(data), "restore archived race")
		if not tape.frames:
			continue
		var replay := Tape.new()
		_check(replay.decode(tape.encode()), "re-export legacy race")
		if data == original:
			_check(tape.players[0].style == 18, "v5 style")
			continue
		var s: Dictionary = replay.at(0).cars[0]
		_check(s.flat == 1 and s.lost == 2 and s.job == 3 and s.until == 600 and s.meter == 42, "v7 state")
		_check(tape.event == "delivery" and tape.players[0].style == (1 << 51) + 5, "v7 style")
		var altered: PackedByteArray = data.slice(0, data.size() - Tape.DIGEST)
		var car_prefix: int = 24 + data[10] + data[11]
		altered[car_prefix + 10] |= 16
		altered.append_array(Tape._checksum(altered))
		_check(not Tape.new().decode(altered), "v7 cannot carry a 53rd style bit")


func _current() -> void:
	var tape := Tape.new()
	var track: Dictionary = Data.tracks.tide
	var flags := Rules.DIRECTOR | Rules.FUEL | Rules.TOW
	tape.begin(track, 2, flags, [{"id": 1, "name": "Taro", "car": "grt", "paint": 2, "style": (1 << 53) - 1}], "haunted")
	var s := Drive.grid(track.path, 1, track)
	var d := {"id": 19, "points": 52, "hazard": "herd", "start": 540, "end": 1140, "ready": 1740}
	s.merge({"job": 19, "flat": 4, "narrow": 4, "lost": 4, "opposite": true,
		"meter": 1111111, "until": 109600, "service": 1200, "cool": 480, "view": 2,
		"burst": 120, "tow": 29, "towing": 240, "fuel": 73.5, "auto_drive": true,
		"distance_m": 812, "_mission": 15}, true)
	for i in 6:
		s.lap = 1 if i < 3 else 2
		s.z = 5. - i
		tape.capture({"tick": 540 + i * 6, "time_ms": i * 100, "cars": [s],
			"phase": "results" if i == 5 else "racing", "director": d})
	var decoded := Tape.new()
	_check(decoded.decode(tape.encode()), "SDR4")
	if not decoded.frames:
		return
	var frame := decoded.at(500)
	var car: Dictionary = frame.cars[0]
	_check(decoded.mods == flags and frame.director == d and decoded.players[0].style == (1 << 53) - 1, "SDR4 header")
	for key in ["job", "flat", "narrow", "lost", "opposite", "meter", "until", "service", "cool", "view", "burst",
		"tow", "towing", "fuel", "auto_drive", "distance_m"]:
		_check(s[key] == car[key], "SDR4 " + key)
	_check(not car.has("_mission"), "private objective not recorded")
	_check(decoded.at(90).cars[0].echoes.is_empty() and car.echoes.size() == 1 and car.echoes[0][2] == 3., "past lap reconstruction")
	_check(is_equal_approx(decoded.at(350).cars[0].echoes[0][2], 4.5), "past lap interpolation")


func _wide_shoulder() -> void:
	var plan := preload("res://client/game/blueprint.gd").new()
	plan.width = 2
	var track := Data.route(plan.code())
	var state := Drive.spawn(Vector2(12.22948, -119.4435), 0.0)
	state.id = 1
	var near := Drive.nearest(state, track.path)
	state.y = Drive._elevation(track, near)
	Drive.surface(state, track, near, 1.0 / 60.0)
	_check(absf(near.offset) > 8.9 and state.air == 0.0, "Wide Workshop grass is still drivable")
	var tape := Tape.new()
	tape.begin(track, 1, 0, [{"id": 1, "name": "Kit", "car": "grt", "paint": 0}])
	for i in 3:
		tape.capture({"tick": 540 + i * 6, "time_ms": i * 100, "cars": [state]})
	_check(Tape.new().decode(tape.encode()), "Grounded near edge of Wide Workshop road")


func _high_summits() -> void:
	# Real v0.8.0 recordings of Pasar Malam used to be rejected at 200 m.
	# Exercise every layout and switch back to a low course between runs.
	for track: Dictionary in Data.tracks.values() + Data.reversed.values() + [Data.tracks.tide]:
		var index := 0
		for i in track.heights.size():
			if track.heights[i] > track.heights[index]:
				index = i
		var state := Drive.grid(track.path, 1, track)
		state.x = track.path[index].x
		state.z = track.path[index].y
		for valid in [true, false]:
			var tape := Tape.new()
			tape.begin(track, 1, Rules.REVERSE if track.reverse else 0, [
				{"id": 1, "car": "oleng", "name": "Sari", "paint": 0},
			])
			state.y = track.heights[index] if valid else (210.0 if track.id == "tide" else 400.0)
			for i in 3:
				tape.capture({"time_ms": i * 100, "tick": 540 + i * 6, "cars": [state]})
			_check(Tape.new().decode(tape.encode()) == valid, "summit validation on " + track.id)


func _shortcuts() -> void:
	for track in Data.tracks.values() + Data.reversed.values():
		for lane in track.get("shortcuts", []):
			var tape := Tape.new()
			tape.begin(track, 1, Rules.REVERSE if track.reverse else 0, [
				{"id": 1, "car": "chair", "name": "Pip", "paint": 0},
			])
			var state := Drive.grid(track.path, 1, track)
			var a: Vector2 = track.path[int(lane.from)]
			var b: Vector2 = track.path[int(lane.to)]
			var count := ceili(a.distance_to(b) / 1.8)
			for i in count + 1:
				var point := a.lerp(b, float(i) / count)
				state.x = point.x
				state.y = track.heights[int(lane.from)]
				state.z = point.y
				tape.capture({"time_ms": i * 100, "tick": 540 + i * 6, "cars": [state]})
			_check(Tape.new().decode(tape.encode()), "shortcut playback on " + track.id)


func _finish_photo() -> void:
	var track: Dictionary = Data.tracks.tide
	var tape := Tape.new()
	tape.begin(track, 1, 0, [
		{"id": 1, "car": "peel", "name": "Pip", "paint": 0},
		{"id": 2, "car": "rsr", "name": "Dew", "paint": 3},
	])
	var cars := [Drive.grid(track.path, 1, track), Drive.grid(track.path, 2, track)]
	for i in 12:
		for j in 2:
			cars[j].z = maxf(0.0, 7.0 + j - i)
			if i >= 7 + j:
				cars[j].finish_ms = 700 + j * 100
		tape.capture({"time_ms": i * 100, "tick": 540 + 6 * i, "cars": cars})
	var shots := Reel.select(tape)
	_check(shots.size() == 1 and shots[0].get("gap") == 100 and shots[0].id == 1, "photo finish")
	tape.mods = Rules.DEATH
	_check(Reel.select(tape).is_empty(), "no false elimination photo")


func _round_trip() -> PackedByteArray:
	var tape := Tape.new()
	var roster := [
		{"id": 3, "car": "grt", "name": "芽 + Léo", "paint": 2, "style": 0x1fffffff,
			"online": true, "token": "never store this"},
		{"id": 24, "car": "skiff", "name": "Fizz", "paint": 8},
	]
	var course := Data.route("caldera", true)
	tape.begin(course, 3, Rules.REVERSE | Rules.TINY | 0x8100, roster)
	roster[0].name = "mutated"
	_check(tape.players[0].size() == 6 and not tape.players[0].has("token") and tape.players[0].name == "芽 + Léo", "roster whitelist")
	var a := Drive.grid(course.path, 1, course)
	var b := Drive.grid(course.path, 2, course)
	a.id = 3
	b.id = 24
	a.x = 1.0
	b.x = 5.0
	a.yaw = PI - 0.05
	var frame := {"tick": 537, "time_ms": -50, "cars": [b, a], "phase": "countdown"}
	tape.capture(frame)
	_check(tape.frames == 0 and tape.at(0).is_empty(), "countdown filtered")
	frame.phase = "racing"
	frame.tick = 540
	frame.time_ms = 0
	tape.capture(frame)
	tape.horn(3)
	tape.horn(55) # Watcher or unknown ID.
	frame.tick = 543
	frame.time_ms = 50
	tape.capture(frame)
	_check(tape.frames == 1, "20 Hz feed decimated")
	a.x = 3.0
	a.yaw = -PI + 0.05
	a.hits = 1
	a.crash = 0.6
	b.crash = 0.95
	frame.tick = 546
	frame.time_ms = 100
	tape.capture(frame)
	var half: Dictionary = tape.at(50.0).cars[0]
	_check(half.id == 3 and is_equal_approx(half.x, 2.0), "sparse IDs and interpolation")
	_check(absf(absf(half.yaw) - PI) < 0.001, "yaw follows shortest arc")
	_check(tape.highlight_id == 24 and tape.highlight_ms == 100, "contact victim selected")
	frame.tick = 552
	frame.time_ms = 200
	b.air = 0.2
	b.fall = 0.2
	var point: Vector2 = course.path[course.path.size() / 8]
	a.x = point.x
	a.z = point.y
	a.recoveries = 1
	tape.capture(frame)
	var reset: Dictionary = tape.at(200).cars[0]
	_check(tape.at(199.9).cars[0].x == 3.0 and Vector2(reset.x, reset.z).distance_to(point) < 0.02, "recovery cut")
	tape.horn(24)
	frame.phase = "results"
	a.finish_ms = -1
	a.place = 2
	b.finish_ms = 199
	b.place = 1
	tape.capture(frame)
	_check(tape.frames == 3 and tape.end_ms == 200, "same tick final replaces last sample")
	var bytes := tape.encode()
	var read := Tape.new()
	_check(read.decode(bytes), "round trip")
	_check(read.encode() == bytes and read.start_ms == 0, "stable encoding")
	_check(read.date.ends_with("Z") and read.date == tape.date, "UTC date persisted")
	_check(read.track.reverse and read.track.record_id == course.record_id, "reverse layout")
	_check(read.players == tape.players and read.mods == tape.mods and read.laps == 3, "metadata")
	_check(read.highlight_ms == 100 and read.highlight_id == 24, "highlight persisted")
	_check(read.horns_between(0, 100) == [3] and read.horns_between(100, 200) == [24], "horns")
	_check(read.horns_between(0, 200) == [3, 24] and read.horns_between(200, 0).is_empty(), "seek")
	var final: Dictionary = read.at(9999)
	_check(final.cars[1].place == 1 and final.cars[0].finish_ms == -1, "results and clamping")
	return bytes


func _validate(bytes: PackedByteArray) -> void:
	var read := Tape.new()
	_check(read.decode(bytes), "good before invalid inputs")
	var corrupt := bytes.duplicate()
	corrupt[0] ^= 1
	_check(not read.decode(corrupt), "invalid header")
	corrupt = bytes.duplicate()
	corrupt[40] ^= 1
	_check(not read.decode(corrupt), "checksum mismatch")
	_check(not read.decode(bytes.slice(0, 18)) and not read.decode(bytes.slice(0, -1)), "truncated")
	var huge := PackedByteArray()
	huge.resize(Tape.MAX_BYTES + 1)
	_check(not read.decode(huge), "size cap")
	# Recompute a valid digest on every malformed payload. A checksum alone
	# should never allow arbitrary metadata, bogus ranks or out-of-range reads.
	var first := Tape.HEADER + bytes[10] + bytes[11]
	var second := first + Tape.PREFIX + 4 * bytes[first + 2] + bytes[first + 3]
	var stride := Tape.ROW + 2 * Tape.CAR
	var row := bytes.size() - Tape.DIGEST - 3 * stride
	var car := row + Tape.ROW
	for pair in [
		[8, 1], [8, 255], [10, 255], [11, 255], [12, 0], [13, 6], [14, 11], [15, 11],
		[16, 55], [Tape.HEADER, 0], [first - 1, 0], [first, 30], [first + 1, 9],
		[first + 2, 255], [first + 3, 255], [first + 10, 255], [first + 11, 255], [first + 15, 255],
		[24, 255], [25, 255], [row + 6, 1], [row + 9, 1],
		[second - 1, 63], [second, 3], [row + 4, 255], [row + stride, 0],
		[car + 21, 128], [car + 23, 8], [car + 24, 0], [car + 25, 8], [car + 26, 8],
		[car + 27, 2], [car + 42, 128],
		[car + 44, 54], [car + 45, 255], [car + 47, 201], [car + 48, 121], [car + 49, 30],
		[car + 53, 255], [car + 57, 255], [car + 79, 241], [car + 33, 1], [car + 41, 255], [car + 17, 255], [car + 19, 255],
		[car + 1, 120], [car + 3, 127], [car + 7, 127], [car + 13, 127], [car + 29, 1],
		[car + 35, 1], [car + 39, 255], [car + 43, 255], [car + stride * 2 + 28, 0],
	]:
		corrupt = bytes.slice(0, bytes.size() - Tape.DIGEST)
		corrupt[pair[0]] = pair[1]
		corrupt.append_array(Tape._checksum(corrupt))
		_check(not read.decode(corrupt), "malformed field " + str(pair))
	_check(read.encode() == bytes, "failed import does not corrupt open replay")


func _local() -> void:
	var driver := {"id": 1, "car": "tofu", "name": "Solo", "paint": 2}
	var race := Race.new(Data.tracks.tide, 1, driver, 1, 1, true, {"mods": Rules.DEATH})
	var tape := Tape.new()
	tape.begin(race.track, 1, race.mods, race.players)
	race.sample.connect(tape.capture)
	race.skip_intro()
	for i in 1980:
		race.step(Vector2.ZERO, false)
	_check(tape.end_ms == 30000 and tape.frames == 301, "all local samples through finish")
	_check(tape.highlight_ms == -1 and tape.highlight_id == 0, "no spurious local hit")
	var read := Tape.new()
	_check(read.decode(tape.encode()), "local recording valid")
	_check(read.at(30000).cars[0].finish_ms != 0, "local terminal frame recorded")


func _late_join() -> void:
	var tape := Tape.new()
	tape.begin(Data.tracks.tide, 1, 0, [{"id": 1, "car": "tofu", "name": "Solo", "paint": 2}])
	var s := Drive.grid(Data.tracks.tide.path, 1, Data.tracks.tide)
	s.x = -1.0
	s.hits = 4
	tape.capture({"tick": 840, "time_ms": 5000, "cars": [s]})
	_check(tape.encode().is_empty(), "one sample cannot be played")
	s.x = 30.0
	s.crash = 1.0
	s.fall = 0.2
	s.air = 0.2
	tape.capture({"tick": 960, "time_ms": 7000, "cars": [s]})
	_check(tape.start_ms == 5000 and tape.at(0).time_ms == 5000, "late start")
	_check(tape.at(6500).cars[0].x == -1.0, "no shortcut across disconnect")
	_check(tape.highlight_ms == -1, "fall without contact is not a highlight")
	s.finish_ms = -1
	tape.capture({"phase": "results", "tick": 961, "time_ms": 7016, "cars": [s]})
	_check(tape.frames == 3 and Tape.new().decode(tape.encode()), "subsample final frame")
