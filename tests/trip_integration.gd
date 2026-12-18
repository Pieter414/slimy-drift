extends SceneTree
## Exercise actual scene transitions, including the existing solo loader,
## alongside progression and backup round trips. Never touch the real save.
const Trip := preload("res://client/story/road_trip.gd")
const Library := preload("res://client/game/race_presets.gd")
const Archive := preload("res://client/game/archive.gd")
const Data := preload("res://client/game/catalog.gd")
const Quick := preload("res://client/game/quick_race.gd")
var _profile: Node
var _game: Node
var _failures := 0


func _initialize() -> void:
	create_timer(90.).timeout.connect(func(): push_error("Trip integration timeout"); quit(1))
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error("Trip integration failed at " + label)


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.tutorial_seen = true
	_profile.check_updates = false
	_profile.reduced_motion = true
	_profile.model = "grt"
	_profile.track = "neon"
	_profile.driver_name = "Pilot"
	_profile.quick_race = Library.starters()[0].options.duplicate(true)
	_archive()
	await _navigation()
	await _results()
	_game.queue_free()
	await process_frame
	if not _failures:
		print("Trip navigation, isolation, podium, retries, series and save transfer passed")
	quit(int(_failures > 0))


func _archive() -> void:
	var p := _profile
	p.story = Trip.sanitize({"medals": {"first_day": 7}, "car": "comet", "resume": "ice_order"})
	p.race_presets = {}
	_check(Library.put(p.race_presets, "Weekend cup", Library.starters()[0].options), "save preset")
	Library.toggle_star(p.race_presets, "sunday")
	var data := Archive.collect(p)
	var bytes := Archive.pack(data)
	var read := Archive.read(p, bytes)
	_check(read.get("story") == p.story and read.get("race_presets") == p.race_presets, "typed transfer")
	var corrupt := data.duplicate(true)
	corrupt.story.medals[Trip.LAST] = 1
	_check(Archive.read(p, Archive.pack(corrupt)).is_empty(), "reject dangling stop")
	corrupt = data.duplicate(true)
	corrupt.race_presets.items[0].options.server = "ws://private.invalid"
	_check(Archive.read(p, Archive.pack(corrupt)).is_empty(), "reject foreign preset fields")
	var old := data.duplicate(true)
	old.erase("story")
	old.erase("race_presets")
	var path := "user://trip-undo-%s.sdsave" % OS.get_process_id()
	_check(Archive.restore(p, Archive.pack(old), path) == OK, "pre-trip backup")
	_check(p.race_presets.is_empty() and p.story == Trip.sanitize({}), "older save defaults")
	if FileAccess.file_exists(path):
		_check(Archive.restore(p, FileAccess.get_file_as_bytes(path), path) == OK, "undo")
		_check(p.story == data.story and p.race_presets == data.race_presets, "rollback")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var loaded: Node = p.get_script().new()
	loaded.persistent = false
	loaded._saved.set_value("driver", "story", data.story)
	loaded._saved.set_value("driver", "race_presets", data.race_presets)
	root.add_child(loaded)
	_check(loaded.story == data.story and loaded.race_presets == data.race_presets, "restart")
	loaded.free()
	p.story = Trip.sanitize({})


func _navigation() -> void:
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	await process_frame
	var initial: Dictionary = _profile.quick_race.duplicate(true)
	var menu := _game.get_node("Menu")
	menu.find_child("Story", true, false).pressed.emit()
	await process_frame
	_check(_game._controller_screen() == _game._trip and not _game._can_prompt(), "board focus")
	_game._trip.closed.emit()
	await process_frame
	_check(_game._trip == null and _game._controller_screen() == menu, "back to home")
	_game._open_trip(Trip.FIRST)
	_game._trip.depart.emit(Trip.LAST, "grt", false)
	_check(_game._trip != null and not _game._opening, "locked departure")
	_game._trip.depart.emit(Trip.FIRST, "sprint", false)
	_check(_game._opening and _game.get_node("%Loading").visible, "loader")
	_game._cancel_preparation()
	await process_frame
	_check(not _game._opening and _game._trip != null and _game._race == null, "canceled trip")
	_game._trip.practice.emit(Trip.FIRST, "sprint")
	_check(_game._controller_screen() == _game._trip_drill, "practice focus")
	_game._back()
	_check(_game._trip_drill == null and _game._trip.visible, "close practice")
	_game._trip.practice.emit(Trip.FIRST, "sprint")
	_game._trip_drill._launch()
	await _wait_for_grid()
	_check(_game._race._sim.frame.has("drill") and _game._race._story.is_empty(), "plain drill")
	_game._quit_race()
	await process_frame
	_check(_game._trip and not _game._trip.after_win and _profile.story.medals.is_empty(), "practice earns nothing")
	_game._trip.depart.emit(Trip.FIRST, "sprint", false)
	await _wait_for_grid()
	var race: Node = _game._race
	_check(race._story.id == Trip.FIRST and not race._eligible() and not race._ghost, "story isolation")
	_check(race._sim.players[1].name == "Mochi" and race._sim.players[0].car == "sprint", "authored grid")
	_check(race.get_node("%HUD/MissionGoal").text == "Reach the finish", "goal in HUD")
	_check(race.get_node("Fleet").story_driver == 1, "Bloop")
	_check(_profile.model == "grt" and _profile.track == "neon" and initial == _profile.quick_race, "no setup leakage")
	race.toggle_pause()
	_check(race._paused and race.get_node("%Panel").visible, "pause")
	race.toggle_pause()
	_complete(race)
	_check(race.story_result.first and _profile.story.medals.first_day == 7, "first award")
	var panel := race.get_node("%Panel")
	_check(panel._pages[0].name == "TripReport" and panel.gamepad_default().text == "Continue", "default report")
	var before: int = _profile.career.history.size()
	race._show_results()
	_check(_profile.career.history.size() == before, "award once")
	panel._rematch.pressed.emit()
	await process_frame
	_check(_game._trip and _game._trip.after_win and _game._series == null, "return to trip")
	_game._trip.closed.emit()
	await process_frame
	_check(Trip.progress(_profile.story).main == 1 and Data.cars.size() == 60, "ordinary garage unaffected")
	_check(not Quick.capture(Trip.config(_profile.story, Trip.FIRST), []), "no Quick Race snapshot")


func _wait_for_grid() -> void:
	while _game._opening:
		await process_frame
	_game._race.set_physics_process(false)


func _complete(race: Node, player_place := 1) -> void:
	var frame: Dictionary = race._sim.frame
	frame.time_ms = 123000
	frame.phase = "results"
	for car in frame.cars:
		car.place = player_place if car.id == 1 else (1 if car.id == player_place else car.id)
		car.finish_ms = 78000 + car.place * 3000
		car.lap = 1
	race._show_results()
	race._physics_process(3.)


func _results() -> void:
	var medals := {}
	for stop in Trip.missions():
		if stop.id not in [Trip.LAST, "petal_post"] and stop.chapter <= 1:
			medals[stop.id] = 7
	_profile.story = Trip.sanitize({"medals": medals, "fails": {"petal_post": 1}})
	_game._open_trip("petal_post")
	_game._trip.depart.emit("petal_post", "tofu", false)
	await _wait_for_grid()
	_complete(_game._race)
	_check(not _game._race.story_result.passed and Trip.can_assist(_profile.story, "petal_post"), "assist after two misses")
	_game._race.get_node("%Panel")._exit.pressed.emit()
	await process_frame
	_game._trip.depart.emit("petal_post", "tofu", true)
	await _wait_for_grid()
	_complete(_game._race)
	_check(Trip.assisted(_profile.story, "petal_post") and Trip.stars(_profile.story, "petal_post") == 1, "assisted cap")
	_game._quit_race()
	await process_frame
	for stop in Trip.missions():
		if not stop.side and stop.id != Trip.LAST:
			medals[stop.id] = 7
	_profile.story = Trip.sanitize({"medals": medals})
	_game._trip.depart.emit(Trip.LAST, "sprint", false)
	for round_index in 3:
		await _wait_for_grid()
		var race: Node = _game._race
		_check(race._sim.track.id == ["tide", "sakura", "bali"][round_index], "fixed series order")
		_complete(race)
		if round_index < 2:
			_check(not race.story_result and not Trip.earned(_profile.story, Trip.LAST, 0), "no early finale")
			race.get_node("%Panel")._rematch.pressed.emit()
		else:
			_check(race.story_result.first and Trip.progress(_profile.story).percent == 100, "final standings")
			_game._quit_race()
	await process_frame
