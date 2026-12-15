extends RefCounted
## One offline event. Retry never scores twice, and changing the next
## circuit does not change the roster or write into saved preferences.
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")
var config: Dictionary
var course_ids: Array = []
var current := 0
var standings: Array[Dictionary] = []
var _scored := -1


func _init(options: Dictionary) -> void:
	config = options.duplicate(true)
	var schedule: Array = config.get("schedule", [])
	if schedule.size() == config.rounds and config.rounds > 1:
		course_ids = schedule.duplicate()
		course_ids[0] = config.track
		return
	var pool := Data.tracks.keys()
	pool.erase(config.track)
	pool.shuffle()
	course_ids.append(config.track)
	course_ids.append_array(pool.slice(0, config.rounds - 1))


func course() -> Dictionary:
	return Data.route(course_ids[current], bool(config.mods & Rules.REVERSE))


func has_next() -> bool:
	return current + 1 < course_ids.size()


func advance() -> bool:
	if not has_next() or _scored != current:
		return false
	current += 1
	return true


func score(cars: Array, roster: Dictionary) -> Dictionary:
	if course_ids.size() == 1:
		return {}
	if current != _scored:
		_scored = current
		for car in cars:
			var slot := standings.find_custom(func(row): return row.id == car.id)
			if slot < 0:
				slot = standings.size()
				standings.append({"id": car.id, "name": roster[car.id].name, "points": 0, "wins": 0})
			if car.finish_ms > 0:
				standings[slot].points += Rules.POINTS[car.place - 1]
				if car.place == 1:
					standings[slot].wins += 1
		standings.sort_custom(func(a, b):
			if a.points != b.points:
				return a.points > b.points
			return a.wins > b.wins if a.wins != b.wins else a.id < b.id
		)
	return {"round": current + 1, "rounds": course_ids.size(), "standings": standings.duplicate(true)}
