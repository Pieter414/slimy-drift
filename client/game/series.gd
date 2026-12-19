extends RefCounted
## One offline event. Retry never scores twice, and changing the next
## circuit does not change the roster or write into saved preferences.
const Plan := preload("res://client/game/cup_plan.gd")
const Events := preload("res://client/driving/events.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")
var recap := preload("res://client/game/friendship.gd").new()
var config: Dictionary
var course_ids: Array = []
var current := 0
var standings: Array[Dictionary] = []
var _scored := -1
var _teams := [0, 0]
var _bracket := Plan.empty_bracket()
var _next_condition := {}
var _finish_order := []


func _init(options: Dictionary) -> void:
	config = options.duplicate(true)
	config.erase("previous_finish")
	if config.get("playlist", []):
		_select_leg()
	if config.get("event") == "journey":
		config.stage = 1
		config.condition = {}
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


func _select_leg() -> void:
	config.event = config.playlist[current]
	if config.has("adaptive_requested"):
		config.adaptive = config.adaptive_requested and not Events.platform(config.event)


func course() -> Dictionary:
	return Events.route(course_ids[current], config.get("event", ""), config.mods)


func has_next() -> bool:
	return current + 1 < course_ids.size()


func advance() -> bool:
	if not has_next() or _scored != current:
		return false
	current += 1
	if config.get("start_rules", {}).get("order") == "reverse":
		config.previous_finish = _finish_order
	if config.get("playlist", []):
		_select_leg()
	if config.get("event") == "journey":
		config.stage = current + 1
		config.condition = _next_condition.duplicate(true)
	return true


func score(cars: Array, roster: Dictionary) -> Dictionary:
	if course_ids.size() == 1:
		return {}
	if current != _scored:
		_scored = current
		if config.get("start_rules", {}).get("order") == "reverse":
			_finish_order = range(cars.size())
			for car in cars:
				_finish_order[car.place - 1] = car.id - 1
		for car in cars:
			if config.get("event") == "journey":
				var wear := {}
				for key in RoadEvents.CONDITION:
					wear[key] = car.get(key, 0)
				_next_condition[car.id] = wear
			var slot := standings.find_custom(func(row): return row.id == car.id)
			if slot < 0:
				slot = standings.size()
				standings.append({"id": car.id, "name": roster[car.id].name, "points": 0, "wins": 0})
			if car.finish_ms > 0:
				var points: int = Rules.POINTS[car.place - 1]
				standings[slot].points += points
				if config.get("event") == "teams" and not config.get("playlist", []) and car.get("job") in [1, 2]:
					_teams[car.job - 1] += points
				if car.place == 1:
					standings[slot].wins += 1
		standings.sort_custom(func(a, b):
			if a.points != b.points:
				return a.points > b.points
			return a.wins > b.wins if a.wins != b.wins else a.id < b.id
		)
		if config.get("knockout", false):
			Plan.score(_bracket, course_ids.size() - current - 1, standings, cars)
	var cup := {"round": current + 1, "rounds": course_ids.size(), "standings": standings.duplicate(true)}
	if config.get("event") == "teams" and not config.get("playlist", []):
		cup.team_scores = _teams.duplicate()
	if config.get("knockout", false):
		cup.bracket = _bracket.duplicate(true)
		cup.played = course_ids.slice(0, current + 1)
	return cup
