extends RefCounted
## A deterministic edit of the same bounded tape for all drivers. Scan
## raw rows without allocating a world or advancing the simulation.
const Rules := preload("res://client/game/rules.gd")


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
	if tape.mods & Rules.DEATH:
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
