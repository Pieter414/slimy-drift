extends SceneTree
## Verify the itinerary as a playable graph, the local scoring boundary and
## the small campaign save. No rendered frames, network or profile writes.
## Pass -- --tour for the longer test driving every stop from a fresh save.
const Trip := preload("res://client/story/road_trip.gd")
const Goal := preload("res://client/story/goals.gd")
const Race := preload("res://client/driving/local_race.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Events := preload("res://client/driving/events.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Series := preload("res://client/game/series.gd")
const QuickRace := preload("res://client/game/quick_race.gd")
const Archive := preload("res://client/game/archive.gd")
const Social := preload("res://client/network/social.gd")
const DETOUR_CARS := {
	"pier_pressure": "brick", "croissant": "comet", "hot_plate": "bison", "cold": "bison", "moonwalk": "bison",
}

var _failures := 0


func _initialize() -> void:
	create_timer(1800.0 if "--tour" in OS.get_cmdline_user_args() else 90.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		push_error("Story check failed at " + reason)


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	var old_story: Dictionary = profile.story.duplicate(true)
	var clean := Trip.sanitize(null)
	_defaults(clean)
	_save_validation(clean)
	_replays(clean)
	_assist()
	_measurements()
	var complete := _journey(clean)
	_championship(complete)
	_archive(profile, complete)
	_check(profile.story == old_story, "pure trip API")
	if "--tour" in OS.get_cmdline_user_args():
		_tour(clean)
	else:
		_drive(clean, Trip.FIRST)
		_drive(complete, "fetch")
	if not _failures:
		print("Story passed. Eight chapters, 60 missions, friend settings, saves, retries, live laps and finale.")
	quit(0 if not _failures else 1)


func _defaults(clean: Dictionary) -> void:
	var p := Trip.progress(clean)
	_check(p.cars == ["sprint"] and p.tracks == ["tide"] and p.percent == 0, "starting collection")
	_check(Trip.chapters().size() == 8 and Trip.missions().size() == 60, "campaign size")
	_check(Trip.mission("missing").is_empty() and Trip.missions(8).is_empty(), "unknown stop")
	_check(Trip.cars(clean, Trip.LAST).is_empty() and Trip.config(clean, Trip.LAST).is_empty(), "locked stop")
	_check(Trip.config(clean, Trip.FIRST, "egg").is_empty(), "locked car")
	var style := 1 << 52
	var custom := Trip.config(clean, Trip.FIRST, "sprint", "  ABCDEFGHIJKLMNO P  ", style)
	_check(custom.drivers[0].name == "ABCDEFGHIJKLMNO" and custom.drivers[0].style == style, "cosmetic identity")
	_check(Trip.result(clean, custom, _grid(custom)).passed, "driver remains eligible after name shortening")
	_check(not Trip.earned(clean, "missing", 0) and Trip.stars(clean, "missing") == 0, "unknown star")
	var options := Trip.config(clean, Trip.FIRST)
	_check(options.track == Data.tracks.keys()[0] and options.drivers[0].car == "sprint", "Tidepool Bay opener")
	_check(options.mode == "classic" and options.event == "" and options.mods == 0, "plain first race")
	_check(options.rounds == 1 and options.laps == 1 and not options.swap, "single lap")
	_check(Trip.missions().filter(func(m): return Trip.available(clean, m.id)).size() == 1, "one entry")
	_check(Trip.ending()[-1].contains("Recalculating"), "trip ending")


func _save_validation(clean: Dictionary) -> void:
	for invalid in [null, 5, "fake", {"medals": []}, {"medals": {"unknown": 7, "check_in": 7}},
			{"car": "derby", "resume": "ice_age", "token": "ignore", "fails": {"gate_closed": 2}}]:
		_check(Trip.sanitize(invalid) == clean, "unknown, malformed or out-of-order save")
	for bits in [-1, 0, 2, 4, 6, 8, "1", true, 1.5, INF, NAN, {}, []]:
		_check(Trip.sanitize({"medals": {"first_day": bits}}) == clean, "bad bits %s" % str(bits))
	var raw := {
		"medals": {"first_day": 1.0, "wrong_lane": 5, "port_authority": 7, "last_boarding": 7},
		"fails": {"wrong_lane": 2, "ice_order": 100}, "car": "civic", "resume": "wrong_exit",
		"assisted": {"first_day": true, "wrong_lane": true}, "extra": true,
	}
	var checked := Trip.sanitize(raw)
	_check(checked.medals == {"first_day": 1, "wrong_lane": 5}, "missing fork prerequisite")
	_check(checked.assisted.is_empty() and checked.fails.is_empty() and not checked.has("extra"), "drop impossible flags")
	_check(checked.car == Trip.STARTER and checked.resume == "ice_order", "repair dangling car and resume")
	_check(Trip.config(raw, "wrong_exit", "civic").is_empty(), "forged progress cannot launch")


func _grid(config: Dictionary) -> Dictionary:
	var cars := []
	for n in config.bots + 1:
		cars.append({
			"id": n + 1, "place": n + 1, "finish_ms": 43000 + n,
			"recoveries": 0, "drift": 9999, "drift_ms": 5000, "air_distance": 220,
			"job": 1 + n % 2 if config.event == "teams" else 3, "meter": 2000, "hits": 3, "honks": 3,
		})
	return {"cars": cars, "phase": "results"}


func _replays(clean: Dictionary) -> void:
	var options := Trip.config(clean, Trip.FIRST)
	var frame := _grid(options)
	for extra in [{"mods": 1}, {"devices": [0]}, {"trial": true}, {"drill": {"gate": 3}},
			{"track": "grove"}, {"laps": 2}, {"drivers": []}, {"drivers": [{"id": 1, "car": "egg"}]},
			{"story_assist": true}, {"story_id": Trip.LAST}, {"story_rivals": []}, {"replay": true}]:
		_check(Trip.result(clean, options.merged(extra, true), frame).is_empty(), "altered rules %s" % str(extra))
	_check(Trip.result(clean, Social.sanitize(options), frame).is_empty(), "no room result")
	for phase in ["intro", "countdown", "racing"]:
		_check(Trip.result(clean, options, frame.merged({"phase": phase}, true)).is_empty(), "unfinished " + phase)
	for extra in [{"id": 2}, {"finish_ms": 0}, {"finish_ms": 400000}, {"place": 2}, {"recoveries": -1}, {"meter": "100"}]:
		var bad := frame.duplicate(true)
		bad.cars[0].merge(extra, true)
		_check(Trip.result(clean, options, bad).is_empty(), "inconsistent final grid")
	frame.cars[0].recoveries = 1
	var podium := Trip.result(clean, options, frame)
	_check(podium.first and podium.score == 3 and podium.stars == 2, "one optional star")
	_check(podium.new_cars == ["comet"] and podium.new_tracks.has("mesa") and podium.new_tracks.has("grove"), "fork rewards")
	_check(Trip.available(podium.state, "tow_path") and not Trip.available(podium.state, "port_authority"), "early shortcut")
	frame.cars[0].recoveries = 0
	frame.cars[0].place = 4
	frame.cars[3].place = 1
	var tidy := Trip.result(podium.state, options, frame)
	_check(not tidy.first and tidy.score == 5 and tidy.stars == 2, "run-specific result")
	_check(tidy.new_cars.is_empty() and tidy.new_tracks.is_empty(), "no duplicate reward")
	_check(Trip.earned(tidy.state, Trip.FIRST, 2) and Trip.stars(tidy.state, Trip.FIRST) == 3, "independent best stars")
	frame.cars[0].finish_ms = -1
	var dnf := Trip.result(tidy.state, options, frame)
	_check(not dnf.passed and dnf.score == 0 and dnf.state.medals == tidy.state.medals, "DNF keeps medals")
	_check(clean.medals.is_empty() and podium.state.medals.first_day == 3, "earlier state unchanged")


func _assist() -> void:
	var id := "last_boarding"
	var state := Trip.sanitize({"medals": {"first_day": 1, "wrong_lane": 1, "ice_order": 1, "port_authority": 1}})
	var options := Trip.config(state, id, "pip")
	var frame := _grid(options)
	frame.cars[0].place = 4
	frame.cars[3].place = 1
	for i in Trip.ASSIST_AFTER:
		_check(Trip.config(state, id, "pip", "You", 0, true).is_empty(), "early assist")
		var loss := Trip.result(state, options, frame)
		_check(not loss.passed and not Trip.available(loss.state, "wrong_exit"), "missed goal")
		state = Trip.sanitize(JSON.parse_string(JSON.stringify(loss.state)))
	_check(Trip.can_assist(state, id), "assist after repeated misses")
	var assist := Trip.config(state, id, "pip", "You", 0, true)
	_check(assist.level < options.level and Trip.objective(assist) == Trip.mission(id).assist_goal, "assist rules")
	frame.cars[0].finish_ms = -1
	_check(not Trip.result(state, assist, frame).passed, "no assisted DNF")
	frame.cars[0].finish_ms = 5
	var result := Trip.result(state, assist, frame)
	_check(result.score == 1 and Trip.assisted(result.state, id), "assisted clear earns one star")
	_check(result.state.car == "pip" and result.state.fails.is_empty() and result.next_id == "wrong_exit", "chapter transition")
	var replay := Trip.result(result.state, options, _grid(options))
	_check(replay.score == 7 and not Trip.assisted(replay.state, id), "unassisted replay")


func _measurements() -> void:
	var slide := ["drift_ms", 1800]
	_check(Goal.hud(slide, {"drift_ms": 1783}) == "Best slide  1.7 / 1.8 s", "never round into a star")
	_check(Goal.hud(slide, {"drift_ms": 1800}) == "Best slide  1.8 / 1.8 s", "show a completed slide")
	var cars := [{"id": 1, "finish_ms": 30000, "meter": 179, "drift": 200, "recoveries": 0}]
	var checks := [["crown", 3], ["time", 30], ["drift", 200]]
	_check(Goal.score(checks, cars, {}, false) == 0, "no bonus without objective")
	cars[0].meter += 1
	_check(Goal.score(checks, cars, {}, false) == 7, "60 simulation ticks per second")
	cars[0].finish_ms += 1
	_check(Goal.score(checks, cars, {}, false) == 5, "time is precise to the millisecond")
	var team := _grid({"bots": 5, "event": "teams"})
	team.cars[2].finish_ms = -1
	team.cars[4].finish_ms = -1
	_check(Goal.score([Goal.TEAM, Goal.WIN, Goal.CLEAN], team.cars, {}, false) == 0, "team loss despite individual win")


func _journey(start: Dictionary) -> Dictionary:
	var state := start
	var seen := {}
	var extras := []
	var bosses := []
	for i in Trip.chapters().size():
		var jobs := Trip.missions(i)
		var chapter: Dictionary = Trip.chapters()[i]
		_check(chapter.rival not in bosses and chapter.model in Data.cars, chapter.title)
		bosses.append(chapter.rival)
		_check(jobs[4].rival == chapter.rival, "chapter finale")
		# Choose the right branch first, complete the other one, leave side
		# jobs untouched until the credits. A side car must never be mandatory.
		for n in [0, 2, 1, 3, 4]:
			var id: String = jobs[n].id
			_check(not seen.has(id) and not jobs[n].side, "main " + id)
			seen[id] = true
			if n == 2:
				_check(Trip.available(state, jobs[1].id), "both branches unlocked")
			if n == 1:
				_check(not Trip.available(state, jobs[3].id) and Trip.locked_reason(state, jobs[3].id).contains(jobs[1].title), "join condition")
			state = _clear(state, id)
		_check(Trip.progress(state).chapters == i + 1, "stamp earned")
		extras.append_array(jobs.slice(5))
	var p := Trip.progress(state)
	_check(p.main == 40 and p.percent == 100 and p.side == 0 and p.stars == 120, "optional jobs never gate ending")
	_check(p.tracks.size() == 40 and Data.tracks.keys().all(func(t): return t in p.tracks), "all circuits")
	_check(p.cars.size() == 40 and extras.size() == 20, "side garage")
	for stop in extras:
		_check(stop.side and not seen.has(stop.id) and Trip.next_id(state) == stop.id, "extra " + stop.id)
		seen[stop.id] = true
		state = _clear(state, stop.id)
	p = Trip.progress(state)
	_check(p.percent == 100 and p.side == 20 and p.stars == 180, "full passport")
	_check(p.cars.size() == 60 and Data.cars.keys().all(func(car): return car in p.cars), "all cars")
	_check(Trip.next_id(state) == Trip.LAST, "finale replay")
	return state


func _clear(state: Dictionary, id: String) -> Dictionary:
	var stop := Trip.mission(id)
	var options := Trip.config(state, id)
	_check(options and stop.title and stop.phone and stop.tip and stop.after, "launch " + id)
	_check(stop.goals.size() == 3 and "" not in stop.goals and stop.assist_goal, "labels " + id)
	_check(Trip.objective(options) == stop.goals[0], "HUD goal " + id)
	_check(options.story_rivals.size() == options.bots, "bot labels " + id)
	if id == "lost_remote":
		var missed := state.duplicate(true)
		missed.fails[id] = Trip.ASSIST_AFTER
		var easier := Trip.config(missed, id, "", "You", 0, true)
		_check(easier.bots == 1 and easier.story_rivals.size() == 1 and _race(Series.new(easier)).cars.size() == 2,
			"one hider in assisted Hide and Seek")
		_check(Trip.objective(easier) == "Tag one hider" and Trip.result(missed, easier, _grid(easier)).score == 1,
			"one hider earns a single star")
		_check(stop.bots == 2 and Trip.result(missed, options, _grid(easier)).is_empty(),
			"one hider cannot count for the regular challenge")
	if stop.rival:
		_check(options.story_rivals[0] == stop.rival, "featured rival " + id)
	var room := Social.sanitize(options)
	_check(room and room.mode == "classic" and Social.valid_rules(room) and room.bots <= 8, "friend setup " + id)
	_check(not room.has("story_id") and not room.has("drivers") and not room.has("story_rivals"), "clean room " + id)
	_check(QuickRace.capture(options, []).is_empty() and QuickRace.read(room, []), "legal solo without overwriting Quick Race " + id)
	var gp := Series.new(options)
	var result := {}
	while true:
		var race := _race(gp)
		_check(race.track.id == gp.course_ids[gp.current] and race.event == stop.event, "course " + id)
		_check(race.players[0].car in Trip.cars(state, id), "garage " + id)
		var roster := {}
		for driver in race.players:
			roster[driver.id] = driver
		var frame := _grid(options)
		var cup := gp.score(frame.cars, roster)
		result = Trip.result(state, gp.config, frame, cup)
		if not gp.has_next():
			break
		_check(not result and gp.advance(), "intermediate round must not score " + id)
	_check(result.passed and result.first and result.score == 7, "three goals " + id)
	_check(result.new_cars == stop.rewards and result.line == stop.after, "prize " + id)
	var restored := Trip.sanitize(JSON.parse_string(JSON.stringify(result.state)))
	_check(restored == result.state, "save roundtrip " + id)
	return restored


func _race(gp: Series) -> Race:
	var cfg := gp.config
	return Race.new(gp.course(), cfg.laps, cfg.drivers[0], cfg.bots, cfg.level, cfg.adaptive, cfg)


func _championship(state: Dictionary) -> void:
	var options := Trip.config(state, Trip.LAST)
	var gp := Series.new(options)
	var roster := {}
	for n in options.bots + 1:
		roster[n + 1] = {"name": "Racer %d" % n}
	# Two ninth places then a win in Bali are only sixth overall.
	for i in 2:
		var previous := _grid(options)
		previous.cars[0].place = 9
		previous.cars[8].place = 1
		gp.score(previous.cars, roster)
		gp.advance()
	var frame := _grid(options)
	var cup := gp.score(frame.cars, roster)
	var loss := Trip.result(state, options, frame, cup)
	_check(cup.standings[5].id == 1 and not loss.passed, "GP points decide the finale")
	_check(Trip.result(state, options, frame).is_empty(), "standings required")
	var bad := cup.duplicate(true)
	bad.standings[0].points = 100
	_check(Trip.result(state, options, frame, bad).is_empty(), "impossible points")
	bad = cup.duplicate(true)
	bad.standings[0].id = bad.standings[1].id
	_check(Trip.result(state, options, frame, bad).is_empty(), "duplicate finalist")


func _tour(start: Dictionary) -> void:
	var state := start
	for stop in Trip.missions():
		var result := _drive(state, stop.id)
		if not result.get("passed", false):
			return
		state = result.state
		print("Drove %s, %d/3 stars" % [stop.id, result.stars])
	var passport := Trip.progress(state)
	_check(passport.percent == 100 and passport.side == 20 and passport.cars.size() == 60, "live passport")
	print("Full tour. %d stops, %d detours, %d stars." % [passport.main, passport.side, passport.stars])


func _drive(state: Dictionary, id: String) -> Dictionary:
	var stop := Trip.mission(id)
	var car: String = stop.car if stop.car else DETOUR_CARS.get(id, Trip.STARTER)
	var options := Trip.config(state, id, car)
	if not options:
		_check(false, "car unavailable at " + id)
		return {}
	var gp := Series.new(options)
	while true:
		seed(1) # Reproducible Bounty Hunter target and Race Director.
		var race := _race(gp)
		_lap(race, id)
		var roster := {}
		for driver in race.players:
			roster[driver.id] = driver
		var cup := gp.score(race.cars, roster)
		var result := Trip.result(state, options, race.frame, cup)
		if not gp.has_next():
			_check(result and result.passed and race.cars[0].finish_ms > 0, "live simulation " + id)
			return result
		_check(not result, "no award between live rounds")
		if not gp.advance():
			_check(false, "cannot advance series")
			break
	return {}


func _lap(race: Race, id: String) -> void:
	var skill := 2 if id in DETOUR_CARS or id in ["undercover", "pair_delivery"] else 1
	var pilot := Pilot.new(1, skill, race.track)
	var driver: Dictionary = race.cars[0]
	race.skip_intro()
	for tick in Race.COUNTDOWN + Race.LAP_SECONDS * race.laps * 60:
		var axes := Vector2.ZERO
		var drift := false
		if race.frame.phase == "racing" and driver.finish_ms == 0:
			var elapsed: int = race.frame.tick - Race.COUNTDOWN
			if not Events.platform(race.event):
				axes = pilot.input_for(driver, race._model(0), Race.STEP, race.cars, race.laps)
			axes = Events.chase(race.event, race.frame.tick + 1, driver, race.cars, axes)
			axes = RoadEvents.pilot(race, driver, axes)
			if race.mods & Rules.FUEL:
				drift = driver.fuel < Pilot.FUEL_RESERVE and driver.pit > 0
			# Use only the same controls available to the player. A pilot
			# following the fastest line would actively avoid a required hit.
			match race.event:
				"arena":
					if elapsed % 185 == 0:
						race.blast(1)
				"tandem":
					var partner: Dictionary = race.cars[1]
					if driver.progress > partner.progress + .001 and elapsed > 250:
						axes.y = minf(axes.y, -.4)
					drift = partner.drifting > .1
				"potato", "infection":
					if elapsed < 135 and driver.hits == 0:
						var steer_at := 31 if race.event == "potato" else 26
						axes = Vector2(1.0 if elapsed > steer_at else 0.0, 1.0)
		race.step(axes, drift)
		if race.frame.phase == "results":
			break


func _archive(profile: Node, complete: Dictionary) -> void:
	var save := Archive.collect(profile)
	save.story = complete
	var read := Archive.read(profile, Archive.pack(save))
	_check(read and read.story == complete, "archive restore")
	save.story = {"medals": {"check_in": 7}}
	_check(not Archive.read(profile, Archive.pack(save)), "damaged backup rejected")
	save.erase("story")
	read = Archive.read(profile, Archive.pack(save))
	_check(read and read.story == Trip.sanitize({}), "old backup starts fresh trip")
