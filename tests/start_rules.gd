extends SceneTree

const Start := preload("res://client/game/start_rules.gd")
const Series := preload("res://client/game/series.gd")
const Race := preload("res://client/driving/local_race.gd")
const Tape := preload("res://client/replay/tape.gd")
const DRIVER := {"id": 1, "name": "Lime", "car": "grt", "paint": 2, "online": true}
const FRIEND := {"id": 2, "name": "Pip", "car": "sprint", "paint": 1, "online": true}
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(413)
	root.get_node("Profile").persistent = false
	_grid()
	_series()
	_lights()
	_deadlines()
	_grace()
	_elimination()
	_records()
	_long_replay()
	print("Starting positions, GP reversal, countdown, deadlines, eliminations and replays: %d failures" % _errors)
	quit(int(_errors > 0))


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_errors += 1


func _race(settings: Dictionary, event := "", bots := 0, mods := 0) -> Race:
	return Race.new(Race.Data.tracks.tide, 1, DRIVER, bots, 1, false,
		{"event": event, "mods": mods, "start_rules": settings}, [FRIEND])


func _grid() -> void:
	_check(Start.lineup({"order": "humans_last"}, 5, 2) == [2, 3, 4, 0, 1], "preserve human order at rear")
	var custom := {"order": "custom", "slots": "3201"}
	_check(Start.lineup(custom, 2, 2) == [0, 1], "filter absent slots")
	_check(Start.lineup(custom, 6, 2) == [3, 2, 0, 1, 4, 5], "append extra cars")
	var draws := []
	for i in 6:
		var draw := Start.lineup({"order": "random"}, 10, 2)
		draws.append(draw.duplicate())
		draw.sort()
		_check(draw == range(10), "draw each car exactly once")
	_check(draws.count(draws[0]) < draws.size(), "fresh draw on restart")
	for event in ["", "wrong_way", "seek", "arena", "tandem", "chained", "teams", "convoy", "potato", "infection"]:
		var ordinary := _race({}, event, 2)
		var race := _race(custom, event, 2)
		_check(race.players == ordinary.players, event + ": stable roster and models")
		for i in 4:
			var car := race.cars[i]
			var slot: int = custom.slots.find(str(i))
			var expected := ordinary.cars[slot]
			_check(car.id == i + 1 and car.job == ordinary.cars[i].job, event + ": stable roles")
			_check(car.place == slot + 1 and car.x == expected.x and car.z == expected.z
				and car.yaw == expected.yaw and car.opposite == expected.opposite, event + ": physical start")
		race.frame.tick = Race.COUNTDOWN - 1
		for i in 2:
			race.step(Vector2.ZERO, false)
		_check(race.cars[0].place == 3, event + ": preserve start rank until movement")
		if event == "wrong_way":
			for tick in 300:
				race.step(Vector2.ZERO, false)
			_check(race.cars[2]._gates > 0 and race.cars[3]._gates > 0, "bots take the correct opposing routes")


func _series() -> void:
	var config := {"track": "tide", "rounds": 3, "mods": 0, "playlist": ["", "arena", ""],
		"start_rules": {"order": "reverse", "limit": 100, "duration": 42}}
	var gp := Series.new(config)
	var roster := {}
	for leg in 3:
		var race := Race.new(gp.course(), 1, DRIVER, 2, 1, false, gp.config)
		var expected: Array = [[1, 2, 3], [2, 1, 3], [1, 3, 2]][leg]
		_check(race.cars.map(func(s): return s.place) == expected, "reverse previous finish, leg %d" % leg)
		race.frame.tick = Race.COUNTDOWN - 1
		race.step(Vector2.ZERO, false)
		_check(race.frame.remaining_ms == (42000 if leg == 1 else 100000), "mixed GP clock")
		for player in race.players:
			roster[player.id] = player
		for car in race.cars:
			car.place = [[2, 3, 1], [3, 1, 2], [1, 2, 3]][leg][car.id - 1]
			car.finish_ms = -1 if car.place == 3 else car.place * 1000
		var result := gp.score(race.cars, roster)
		race.cars.reverse()
		_check(gp.score(race.cars, roster) == result, "duplicate results leave points and order intact")
		_check(gp.advance() == (leg < 2), "advance GP")
	_check(not config.has("previous_finish"), "no results in saved options")
	var rematch := Series.new(gp.config)
	var opener := Race.new(rematch.course(), 1, DRIVER, 2, 1, false, rematch.config)
	_check(opener.cars.map(func(s): return s.place) == [1, 2, 3], "restart GP with a fresh first grid")


func _lights() -> void:
	var lights: Node2D = load("res://client/ui/grid_signal.gd").new()
	root.add_child(lights)
	for seconds in [1, 3, 5]:
		var race := _race({"countdown": seconds})
		for i in Race.COUNTDOWN - seconds * 60 - 1:
			race.step(Vector2.ZERO, false)
		_check(race.frame.phase == "intro", "complete flyover")
		race.step(Vector2.ZERO, false)
		var skipped := _race({"countdown": seconds})
		skipped.skip_intro()
		_check(skipped.frame.tick == race.frame.tick and skipped.frame.time_ms == -seconds * 1000, "skip to first beat")
		for beat in range(seconds, 0, -1):
			lights.sync(Vector2.ZERO, race.frame, true)
			_check(race.frame.phase == "countdown" and lights.visible and lights._beat == beat, "beat %d" % beat)
			for i in 60:
				race.step(Vector2.ZERO, false)
		lights.sync(Vector2.ZERO, race.frame, true)
		_check(lights._beat == 0 and race.frame.tick == 540 and race.frame.phase == "racing"
			and race.frame.remaining_ms == 360000, "green flag and default race clock")
	lights.free()


func _deadlines() -> void:
	for event in ["", "arena", "seek", "tandem", "infection", "crown", "bounty"]:
		var race := _race({"limit": 31, "duration": 30}, event)
		var ms := 31000 if event == "" else 30000
		if event == "arena":
			race.cars[1].x = 0.
			race.cars[1].z = 0.
		for i in Race.COUNTDOWN + ms * 60 / 1000 - 1:
			race.step(Vector2.ZERO, false)
		_check(race.frame.phase == "racing" and race.frame.remaining_ms == 17, event + ": last live tick")
		race.step(Vector2.ZERO, false)
		_check(race.frame.phase == "results" and race.frame.time_ms == ms and race.frame.remaining_ms == 0,
			event + ": expire at the configured time")
		var a := int(race.cars[0].finish_ms)
		var b := int(race.cars[1].finish_ms)
		if event == "":
			_check(a == -1 and b == -1, "timeout is not a lap finish")
		elif event in ["arena", "seek", "infection"]:
			_check(a == -1 and b == ms, event + ": survival winner")
		else:
			_check(a == ms and b == ms, event + ": score all contestants")


func _cross(race: Race, slot: int) -> void:
	var car := race.cars[slot]
	car._gates = Race.Drive.GATES
	car._previous = .99999
	car.z = .05
	car.vz = -12.
	race.step(Vector2.ZERO, false)
	_check(car.finish_ms > 0, "cross finish line")


func _grace() -> void:
	for grace in [0, -1, 5, 120]:
		var settings := {"limit": 60}
		if grace:
			settings.grace = grace
		var race := _race(settings)
		race.frame.tick = Race.COUNTDOWN - 1
		race.step(Vector2.ZERO, false)
		_cross(race, 0)
		_check(race.frame.remaining_ms == (5000 if grace == 5 else 59983), "offline grace %d" % grace)
		if grace == 5:
			_check(Start.show_deadline(race.frame), "show the shortened deadline")
			for i in 300:
				race.step(Vector2.ZERO, false)
			_check(race.frame.phase == "results" and race.cars[1].finish_ms == -1, "grace expires")
		var chain := _race(settings, "chained", 2)
		chain.frame.tick = Race.COUNTDOWN - 1
		chain.step(Vector2.ZERO, false)
		_cross(chain, 0)
		_check(chain.frame.remaining_ms == 59983, "wait for the chain")
		_cross(chain, 1)
		var expected := 30000 if grace == 0 else (5000 if grace == 5 else 59967)
		_check(chain.frame.remaining_ms == expected, "chain grace %d" % grace)
	var grace_only := _race({"grace": 75})
	grace_only.frame.tick = Race.COUNTDOWN - 1
	grace_only.step(Vector2.ZERO, false)
	_check(not Start.show_deadline(grace_only.frame), "ordinary clock before the first qualifying finish")
	_cross(grace_only, 0)
	_check(Start.show_deadline(grace_only.frame) and grace_only.frame.remaining_ms == 75000,
		"surface grace longer than the usual final warning")


func _elimination() -> void:
	var race := _race({"interval": 5, "order": "custom", "slots": "10"}, "", 0, Race.Rules.DEATH)
	for i in Race.COUNTDOWN + 299:
		race.step(Vector2.ZERO, false)
	_check(race.frame.phase == "racing", "no early elimination")
	race.step(Vector2.ZERO, false)
	_check(race.frame.phase == "results" and race.cars[0].finish_ms == -1
		and race.cars[1].finish_ms == 5000, "eliminate last on the configured beat")


func _records() -> void:
	var profile := root.get_node("Profile")
	var best: int = profile.best_time("tide", 1)
	var scene: Node = load("res://client/driving/race.tscn").instantiate()
	scene.series = Series.new({"track": "tide", "laps": 1, "rounds": 1, "drivers": [DRIVER],
		"devices": [], "shared": false, "bots": 0, "level": 1, "mods": 0, "adaptive": false,
		"start_rules": {"limit": 75}})
	root.add_child(scene)
	var race: Race = scene._sim
	race.frame.tick = Race.COUNTDOWN - 1
	race.step(Vector2.ZERO, false)
	_cross(race, 0)
	scene._events()
	_check(not scene._ghost and not scene._record and profile.best_time("tide", 1) == best,
		"a custom Solo clock cannot replace a time-trial record or ghost")
	scene.free()


func _long_replay() -> void:
	var race := _race({"limit": 1800, "order": "humans_last"})
	var tape := Tape.new()
	tape.begin(race.track, 1, 0, race.players)
	race.sample.connect(tape.capture)
	race.frame.tick = Race.COUNTDOWN - 1
	race.step(Vector2.ZERO, false)
	race.frame.tick = Race.COUNTDOWN + 1800 * 60 - 1
	race.step(Vector2.ZERO, false)
	var saved := Tape.new()
	_check(saved.decode(tape.encode()) and saved.end_ms == 1800000 and saved.laps == 1,
		"one-lap replay can use the full thirty-minute limit")
