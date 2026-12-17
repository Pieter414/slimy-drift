extends RefCounted
## Bloop's solo campaign. A save contains small IDs and star masks. Rebuild
## routes, race settings, cars and rewards from the itinerary on every load.
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
const Stops := preload("res://client/story/itinerary.gd")
const Goal := preload("res://client/story/goals.gd")
const FIRST := "first_day"
const LAST := "check_in"
const STARTER := "sprint"
const MAIN_COUNT := 40
const SIDE_COUNT := 20
const ASSIST_AFTER := 2
const _STAR_COUNT := [0, 1, 0, 2, 0, 2, 0, 3]
static var _book := {}
static var _chapters := []
static var _routes := []


static func _static_init() -> void:
	# The route is in prerequisite order, including the optional shortcuts.
	# Both middle jobs open at once. The player picks which car to earn first.
	var previous := ""
	for index in Stops.CHAPTERS.size():
		var cards: Array = Stops.chapter(index)
		var rows := []
		for i in cards.size():
			var stop: Dictionary = cards[i]
			var needs := []
			match i:
				0:
					if previous:
						needs.append(previous)
				1, 2: needs.append(cards[0].id)
				3: needs.assign([cards[1].id, cards[2].id])
				4:
					needs.append(cards[3].id)
					previous = stop.id
				_: needs.append(stop.unlock)
			var chapter: Dictionary = Stops.CHAPTERS[index]
			var goals := []
			for check in stop.checks:
				goals.append(Goal.label(check))
				check.make_read_only()
			var schedule: Array = stop.get("schedule", [])
			stop.merge({
				"chapter": index, "side": i >= 5, "requires": needs, "goals": goals,
				"rival": chapter.rival if i == 4 else "",
				"assist_goal": Goal.label(Goal.easier(stop.checks[0])),
				"rewards": [stop.reward] if stop.has("reward") else [],
				"event": "", "mods": 0, "car": "", "bots": 0, "level": 0, "laps": 1,
				"schedule": [], "rounds": maxi(1, schedule.size()),
			})
			for value in stop.values():
				if value is Array:
					value.make_read_only()
			stop.make_read_only()
			_book[stop.id] = stop
			_routes.append(stop)
			rows.append(stop)
		rows.make_read_only()
		_chapters.append(rows)
	_chapters.make_read_only()
	_routes.make_read_only()
	_book.make_read_only()


static func chapters() -> Array:
	return Stops.CHAPTERS


static func ending() -> Array:
	return Stops.ENDING


static func missions(chapter := -1) -> Array:
	if chapter == -1:
		return _routes
	return _chapters[chapter] if chapter >= 0 and chapter < _chapters.size() else []


static func mission(id: String) -> Dictionary:
	return _book.get(id, {})


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == int(value)


static func _map(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _mask(state: Dictionary, id: String) -> int:
	var bits: Variant = _map(state.get("medals")).get(id)
	return int(bits) if _whole(bits, 1, 7) and int(bits) & 1 else 0


static func earned(state: Dictionary, id: String, index: int) -> bool:
	return index >= 0 and index < 3 and _book.has(id) and bool(_mask(state, id) & (1 << index))


static func stars(state: Dictionary, id: String) -> int:
	return _STAR_COUNT[_mask(state, id)] if _book.has(id) else 0


static func assisted(state: Dictionary, id: String) -> bool:
	return stars(state, id) == 1 and is_same(_map(state.get("assisted")).get(id), true)


static func available(state: Dictionary, id: String) -> bool:
	if id not in _book:
		return false
	for key: String in _book[id].requires:
		if not earned(state, key, 0):
			return false
	return true


static func locked_reason(state: Dictionary, id: String) -> String:
	if id not in _book:
		return "Unknown stop"
	var todo := PackedStringArray()
	for key: String in _book[id].requires:
		if not earned(state, key, 0):
			todo.append(_book[key].title)
	return "Clear %s first" % " and ".join(todo) if todo else ""


static func _assist_changes(stop: Dictionary) -> bool:
	return stop.assist_goal != stop.goals[0] or (stop.bots > 0 and stop.level > 0)


static func can_assist(state: Dictionary, id: String) -> bool:
	if not available(state, id) or not _assist_changes(_book[id]):
		return false
	var attempts: Variant = _map(state.get("fails")).get(id)
	return assisted(state, id) or (not earned(state, id, 0) and _whole(attempts, ASSIST_AFTER, ASSIST_AFTER))


## Only visit known IDs, in graph order. Never import a dangling completion,
## a bonus star without the finish star, or a favorite from a locked garage.
static func sanitize(raw: Variant) -> Dictionary:
	var input := _map(raw)
	var clean := {"medals": {}, "assisted": {}, "fails": {}, "car": STARTER, "resume": FIRST}
	var flags := _map(input.get("assisted"))
	var attempts := _map(input.get("fails"))
	for stop: Dictionary in _routes:
		var id: String = stop.id
		if not available(clean, id):
			continue
		var bits := _mask(input, id)
		if bits:
			clean.medals[id] = bits
			if bits == 1 and is_same(flags.get(id), true) and _assist_changes(stop):
				clean.assisted[id] = true
			if input.get("car") is String and input.car in stop.rewards:
				clean.car = input.car
		elif _assist_changes(stop) and _whole(attempts.get(id), 1, ASSIST_AFTER):
			clean.fails[id] = int(attempts[id])
	if input.get("resume") is String and available(clean, input.resume):
		clean.resume = input.resume
	else:
		clean.resume = next_id(clean)
	return clean


static func progress(state: Dictionary) -> Dictionary:
	return _progress(sanitize(state))


static func _progress(checked: Dictionary) -> Dictionary:
	var info := {"main": 0, "side": 0, "percent": 0, "stars": 0, "chapters": 0,
		"cars": [STARTER], "tracks": []}
	for stop: Dictionary in _routes:
		if not available(checked, stop.id):
			continue
		for track in (stop.schedule if stop.schedule else [stop.track]):
			if track not in info.tracks:
				info.tracks.append(track)
		if stop.id not in checked.medals:
			continue
		info["side" if stop.side else "main"] += 1
		info.stars += stars(checked, stop.id)
		info.cars.append_array(stop.rewards)
		if stop.rival:
			info.chapters += 1
	info.percent = int(info.main) * 100 / MAIN_COUNT
	return info


static func cars(state: Dictionary, id: String) -> Array:
	return _cars(sanitize(state), id)


static func _cars(clean: Dictionary, id: String) -> Array:
	if not available(clean, id):
		return []
	var stop := mission(id)
	var unlocked := [STARTER]
	for key in clean.medals:
		unlocked.append_array(_book[key].rewards)
	if stop.car:
		return [stop.car] if stop.car in unlocked else []
	return unlocked


static func next_id(state: Dictionary) -> String:
	# Side trips never prevent check-in. After the credits, point to missing
	# postcards before suggesting a replay of the final race.
	for side in [false, true]:
		for stop: Dictionary in _routes:
			if stop.side == side and not earned(state, stop.id, 0) and available(state, stop.id):
				return stop.id
	return LAST


static func _rivals(stop: Dictionary) -> Dictionary:
	var names := []
	var models := []
	var rivals: Array = stop.get("cast", [])
	if stop.rival:
		rivals = [stop.chapter]
		if stop.id == LAST:
			rivals.append_array(range(stop.chapter))
	for index in rivals:
		names.append(Stops.CHAPTERS[index].rival)
		models.append(Stops.CHAPTERS[index].model)
	for name in Stops.FRIENDS:
		if names.size() >= stop.bots:
			break
		if name not in names:
			names.append(name)
	return {"story_rivals": names, "story_models": models}


## Produce a fresh Series configuration. Do not consult the user's last race
## or change their normal car, roster, modifiers, championship or HUD setup.
static func config(
	state: Dictionary, id: String, car := "", driver_name := "You", style := 0, assist := false
) -> Dictionary:
	var clean := sanitize(state)
	var options := _cars(clean, id)
	if options.is_empty() or (assist and not can_assist(clean, id)):
		return {}
	var stop := mission(id)
	# Hiders follow arena cover at every difficulty. Assist reduces their
	# number in this race without changing the original stop or room rules.
	if assist and stop.event == "seek":
		stop = stop.merged({"bots": Goal.easier(stop.checks[0])[1]}, true)
	if car.is_empty():
		car = stop.car if stop.car else clean.car
	if car not in options:
		return {}
	var adaptive: bool = stop.bots > 0 and not Events.platform(stop.event)
	var name := driver_name.strip_edges().left(16).strip_edges()
	var driver := {"id": 1, "name": name if name else "You",
		"online": true, "car": car, "paint": int(Data.cars[car].paint), "style": clampi(style, 0, Style.MAX_STYLE)}
	var options_out := {
		"story_id": id, "story_assist": assist, "track": stop.track, "event": stop.event,
		"mods": stop.mods, "bots": stop.bots, "level": 0 if assist else stop.level,
		"laps": stop.laps, "rounds": stop.rounds, "schedule": stop.schedule.duplicate(),
		"mode": "classic", "swap": false, "adaptive": adaptive, "shared": false,
		"devices": [], "drivers": [driver],
	}
	options_out.merge(_rivals(stop))
	return options_out


static func objective(options: Dictionary, driver: Dictionary = {}) -> String:
	var stop: Dictionary = _book.get(options.get("story_id"), {})
	if stop.is_empty():
		return ""
	var check: Array = stop.checks[0]
	if options.get("story_assist", false):
		check = Goal.easier(check)
	return Goal.hud(check, driver)


static func _valid_config(state: Dictionary, options: Dictionary) -> bool:
	if options.get("story_id") is not String or options.get("story_assist") is not bool:
		return false
	var drivers: Variant = options.get("drivers")
	if drivers is not Array or drivers.size() != 1 or drivers[0] is not Dictionary:
		return false
	var driver: Dictionary = drivers[0]
	if driver.get("car") is not String or driver.get("name") is not String or driver.get("style") is not int:
		return false
	# Reconstruct the entire grid. This excludes additions such as a drill,
	# replay, custom playlist or second local seat, even if the track matches.
	return options == config(state, options.story_id, driver.car, driver.name, driver.style, options.story_assist)


static func _valid_final(frame: Dictionary, cup: Dictionary, grid: Dictionary) -> bool:
	if frame.get("phase") != "results" or frame.get("cars") is not Array or frame.cars.size() != grid.bots + 1:
		return false
	var places := {}
	for i in frame.cars.size():
		var driver := _map(frame.cars[i])
		if driver.get("id") != i + 1 or not _whole(driver.get("place"), 1, frame.cars.size()):
			return false
		if int(driver.place) in places or not _whole(driver.get("finish_ms"), -1, 360000 * grid.laps) or driver.finish_ms == 0:
			return false
		places[int(driver.place)] = true
		if grid.event == "teams" and driver.get("job") != 1 + i % 2:
			return false
	for stat in ["recoveries", "hits", "drift", "drift_ms", "air_distance", "honks", "meter", "job"]:
		if frame.cars[0].has(stat) and not _whole(frame.cars[0][stat], 0, 100000000):
			return false
	if grid.rounds == 1:
		return cup.is_empty()
	if cup.get("round") != grid.rounds or cup.get("rounds") != grid.rounds or cup.get("standings") is not Array:
		return false
	if cup.standings.size() != frame.cars.size():
		return false
	var ids := {}
	var previous: int = Rules.POINTS[0] * grid.rounds
	for row in cup.standings:
		if row is not Dictionary or not _whole(row.get("id"), 1, frame.cars.size()) or int(row.id) in ids:
			return false
		var car: Dictionary = frame.cars[int(row.id) - 1]
		var points: int = Rules.POINTS[int(car.place) - 1] if car.finish_ms > 0 else 0
		var ceiling: int = Rules.POINTS[0] * (grid.rounds - 1) + points
		if not _whole(row.get("points"), points, mini(previous, ceiling)):
			return false
		previous = int(row.points)
		ids[int(row.id)] = true
	return true


## All awards come from a completed local grid. Incomplete rounds, ordinary
## races and stale configurations cannot unlock a car or advance the trip.
static func result(state: Dictionary, options: Dictionary, frame: Dictionary, cup: Dictionary = {}) -> Dictionary:
	var clean := sanitize(state)
	if not _valid_config(clean, options):
		return {}
	var id: String = options.story_id
	var stop := mission(id)
	if not _valid_final(frame, cup, options):
		return {}
	var aid: bool = options.story_assist
	var before := _progress(clean)
	var bits := _mask(clean, id)
	var score := Goal.score(stop.checks, frame.cars, cup, aid)
	var passed := score > 0
	var first := passed and bits == 0
	var driver: Dictionary = frame.cars[0]
	if not stop.car:
		clean.car = options.drivers[0].car
	if passed:
		clean.medals[id] = bits | score
		clean.fails.erase(id)
		if aid and first:
			clean.assisted[id] = true
		elif not aid:
			clean.assisted.erase(id)
	elif not bits and _assist_changes(stop):
		clean.fails[id] = mini(ASSIST_AFTER, int(clean.fails.get(id, 0)) + 1)
	clean.resume = next_id(clean) if passed else id
	var line: String = stop.after if passed else stop.tip
	if not passed and driver.get("recoveries", 0) >= 5:
		line = "Bloop: Have you considered public transportation?"
	var after := _progress(clean)
	return {
		"state": clean, "id": id, "passed": passed, "score": score, "stars": _STAR_COUNT[score],
		"first": first, "line": line, "next_id": clean.resume,
		"new_cars": after.cars.filter(func(k): return k not in before.cars),
		"new_tracks": after.tracks.filter(func(k): return k not in before.tracks),
	}
