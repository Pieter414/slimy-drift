extends RefCounted
## A deterministic edit of the same bounded tape for all drivers. Scan
## raw rows without allocating a world or advancing the simulation.
const Rules := preload("res://client/game/rules.gd")
const CRASH_LIMIT := 5
const SPACING_MS := 3150


## Comedic cuts favor the car sent flying. Near misses and quiet tapes
## stay quiet. Compare row changes so a long tumble gets one nomination.
static func crashes(tape: RefCounted) -> Array[Dictionary]:
	var shots: Array[Dictionary] = []
	if tape.frames < 2:
		return shots
	if tape.highlight_ms >= 0:
		_nominate(shots, tape.highlight_id, tape.highlight_ms, 350, "PILE-UP")
	var raw: PackedByteArray = tape._raw
	var stride: int = tape._stride
	var recent := {}
	for i in range(1, tape.frames):
		var row := i * stride
		var ms := raw.decode_u32(row)
		if ms - raw.decode_u32(row - stride) > 350:
			recent.clear()
			continue
		for j in tape.players.size():
			var p: int = row + tape.ROW + j * tape.CAR
			var prev := p - stride
			var id: int = tape.players[j].id
			var fall := raw.decode_u16(p + 18) > 0 and raw.decode_u16(prev + 18) == 0
			var flip := absi(raw.decode_s16(p + 58)) > 7100 and absi(raw.decode_s16(prev + 58)) <= 7100
			var wheel := raw[p + 46] != 0 and raw[prev + 46] == 0
			var force := raw[p + 20]
			if force > 87 and force > raw[prev + 20] + 33 and not fall:
				recent[id] = ms
				_nominate(shots, id, ms, force, "BIG HIT")
			if not (wheel or flip or fall):
				continue
			var hit: int = recent.get(id, -5000)
			var chained := ms - hit < 1540
			var score := (530 if wheel else 480 if flip else 265) + (180 if chained else 0) + force
			var title := "LOOSE WHEEL" if wheel else "BARREL ROLL" if flip else "EXIT STAGE LEFT"
			_nominate(shots, id, hit if chained else ms, score, title)
	shots.sort_custom(func(a, b): return a.ms < b.ms)
	return shots


static func _nominate(shots: Array[Dictionary], id: int, ms: int, score: int, title: String) -> void:
	for shot in shots:
		if absi(shot.ms - ms) < SPACING_MS and score <= shot.score:
			return
	for i in range(shots.size() - 1, -1, -1):
		if absi(shots[i].ms - ms) < SPACING_MS:
			shots.remove_at(i)
	shots.append({"ms": ms, "id": id, "score": score, "title": title})
	shots.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.ms < b.ms))
	if shots.size() > CRASH_LIMIT:
		shots.pop_back()


static func select(tape: RefCounted) -> Array[Dictionary]:
	var shots: Array[Dictionary] = []
	if tape.frames < 2:
		return shots
	if tape.highlight_ms >= 0:
		shots.append({"title": "CRASH CAM", "id": tape.highlight_id, "ms": tape.highlight_ms})
	var photo := _photo(tape)
	var air := {"title": "BIG AIR", "duration": 550, "ms": -1}
	var dive := {"title": "OFF THE MAP", "duration": 300, "ms": -1}
	var raw: PackedByteArray = tape._raw
	# At most 3,600 rows. Long jumps still have many candidates.
	for i in range(0, tape.frames, maxi(1, ceili(tape.frames / 3600.))):
		var row: int = i * tape._stride
		var stamp := raw.decode_u32(row)
		for j in tape.players.size():
			var p: int = row + tape.ROW + j * tape.CAR
			var fall := raw.decode_u16(p + 18)
			var fly := raw.decode_u16(p + 16)
			if fall > dive.duration:
				dive.duration = fall
				dive.ms = stamp - fall + 180
				dive.id = tape.players[j].id
			elif fall == 0 and fly > air.duration:
				air.duration = fly
				air.ms = stamp - fly / 2
				air.id = tape.players[j].id
	if photo:
		shots.append(photo)
	for scene in [dive, air]:
		if scene.ms >= tape.start_ms and not shots.any(func(hit): return absi(hit.ms - scene.ms) < 2800):
			shots.append(scene)
	shots.sort_custom(func(a, b): return a.ms < b.ms)
	return shots


static func _photo(tape: RefCounted) -> Dictionary:
	if tape.mods & Rules.DEATH or tape.event in ["crown", "bounty", "tandem", "convoy", "chained", "arena", "seek", "infection", "cops"]:
		return {}
	var finishers: Array = tape.at(tape.end_ms).cars.filter(func(car): return car.finish_ms > 0)
	finishers.sort_custom(func(a, b): return a.place < b.place)
	var best := 501
	var shot := {}
	for i in range(1, finishers.size()):
		var a: Dictionary = finishers[i - 1]
		var b: Dictionary = finishers[i]
		var gap := int(b.finish_ms - a.finish_ms)
		if gap < 0 or gap >= best or a.finish_ms < tape.start_ms + 350 or b.finish_ms > tape.end_ms + 1:
			continue
		# A disconnected viewer may have missed the entire finish.
		var before: Dictionary = tape.at(a.finish_ms - 240)
		var visible := 0
		for car in before.cars:
			if car.id in [a.id, b.id] and not car.finish_ms and absf(car.z) < 26.0 and absf(car.x) < 12.0:
				visible += 1
		if visible == 2:
			shot = {"title": "PHOTO FINISH", "id": a.id, "ms": mini(b.finish_ms, tape.end_ms), "gap": gap}
			best = gap
			if i == 1:
				break
	return shot


## Automatic vertical edits include the strongest crashes, long jumps and
## tight finishes. Quiet races get a shot of the selected car at peak speed.
static func automatic(tape: RefCounted, focus_id: int) -> Array[Dictionary]:
	var clips := crashes(tape)
	if tape.frames < 2:
		return clips
	for extra in select(tape):
		if clips.size() == CRASH_LIMIT:
			break
		if not clips.any(func(hit): return absi(hit.ms - extra.ms) < SPACING_MS):
			clips.append(extra)
	if clips.is_empty():
		var slot := maxi(0, tape.players.find_custom(func(car): return car.id == focus_id))
		var best := -1
		var stamp: int = (tape.start_ms + tape.end_ms) / 2
		var bytes: PackedByteArray = tape._raw
		for i in range(0, tape.frames, maxi(1, tape.frames / 1800)):
			var row: int = i * tape._stride
			var p: int = row + tape.ROW + slot * tape.CAR
			var v := Vector2i(bytes.decode_s16(p + 6), bytes.decode_s16(p + 10))
			if v.length_squared() > best:
				best = v.length_squared()
				stamp = bytes.decode_u32(row)
		clips.append({"id": tape.players[slot].id, "ms": stamp, "title": "FLYING LAP"})
	clips.sort_custom(func(a, b): return a.ms < b.ms)
	return clips
