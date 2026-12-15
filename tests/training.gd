extends SceneTree
const Sim := preload("res://client/driving/local_race.gd")
const Data := preload("res://client/game/catalog.gd")
const Director := preload("res://client/driving/broadcast.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Crew := preload("res://client/game/crew.gd")
const Series := preload("res://client/game/series.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
var _failed := false


func _initialize() -> void:
	create_timer(75.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, expected: String) -> void:
	if not ok:
		_failed = true
		push_error("Practice/TV check failed, expected " + expected)


func _run() -> void:
	var driver := {"id": 1, "name": "Tester", "car": "grt", "paint": 1, "style": 0, "online": true}
	var config := {"drill": {"start": 7, "span": 2, "speed": 60}, "track": "tide", "laps": 2,
		"rounds": 1, "mods": 0, "drivers": [driver], "level": 1, "adaptive": false, "devices": [],
		"event": "", "bots": 0, "shared": false}
	var sim := Sim.new(Data.tracks.tide, 2, driver, 0, 1, false, config)
	for i in 180:
		sim.step(Vector2.ZERO, false)
	var car: Dictionary = sim.cars[0]
	var first := Vector2(car.x, car.z)
	_check(sim.frame.phase == "racing" and car.checkpoint == 7 and car.gate == 0, "rolling start from ring 7")
	_check(absf(Vector2(car.vx, car.vz).length() * 3.6 - 60.0) < 0.01, "entry speed")
	for i in 80:
		sim.step(Vector2.DOWN, false)
	sim.reset_car()
	_check(Vector2(car.x, car.z) == first and sim.frame.time_ms == 0 and sim.frame.drill.completed == 0, "recovery without a score")
	# Mimic crossing the next two gates. A run can wrap around the lap line.
	sim.frame.tick += 60
	car._gates += 2
	car._crossing = 1.0
	sim.drill.update(sim, false)
	_check(sim.frame.drill.best_ms == 1000 and car._gates == 8 and car.finish_ms == 0, "repeat after success")
	sim.frame.tick += 90
	car._gates += 2
	car._crossing = 1.0
	sim.drill.update(sim, false)
	_check(sim.frame.drill.best_ms == 1000 and sim.frame.drill.last_ms == 1500, "best run kept separately")
	var page := load("res://client/ui/drill_setup.gd").new() as Control
	page.course = "tide"
	root.add_child(page)
	page._adjust(0, -1)
	page._adjust(1, 1)
	_check(page.start == 7 and page.span == 2, "drill picker wraps")
	page.queue_free()
	var director := Director.new()
	var frame := {"tick": 540, "cars": [car, car.duplicate(true)]}
	var ids: Array[int] = [1, 2]
	frame.cars[1].id = 2
	frame.cars[1].place = 2
	_check(director.choose(frame, ids, 1) == 1, "respect the opening shot")
	frame.cars[1].crash = 1.0
	frame.tick += 200
	_check(director.choose(frame, ids, 1) == 2, "cut to a crash")
	director.enabled = false
	frame.tick += 800
	_check(director.choose(frame, ids, 1) == 1, "manual overrides direction")
	var record := {"left": 1., "right": 2., "at_ms": 210., "voted": 3., "votes": [1., 1., 0.]}
	_check(Protocol.valid_case(record, frame.cars), "correct court votes")
	record.voted = 1
	_check(not Protocol.valid_case(record, frame.cars), "duplicate votes rejected")
	var cup := Series.new({"rounds": 3, "track": "tide", "event": "teams"})
	var grid := [{"id": 1, "job": 1, "finish_ms": 20000, "place": 1}, {"id": 2, "job": 2, "finish_ms": 24000, "place": 2}]
	var seats := {1: {"name": "First"}, 2: {"name": "Second"}}
	cup.score(grid, seats)
	_check(cup.score(grid, seats).team_scores == [25, 18], "no duplicate credit")
	cup.advance()
	_check(cup.score(grid, seats).team_scores == [50, 36], "championship totals")
	await _drill_scene()
	await process_frame
	if not _failed:
		print("Rolling corner drills, repeat timing, TV cuts, team points and court validation passed")
	quit(int(_failed))


func _drill_scene() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.check_updates = false
	profile.tutorial_seen = true
	profile.track = "tide"
	profile.model = "grt"
	profile.rivals = 4
	profile.touch = 1
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var menu: Control = game.get_node("Menu")
	menu._solo()
	menu._drills()
	menu.drill_page.launch.emit({"start": 7, "span": 2, "speed": 60})
	while game._opening:
		await process_frame
	var race: Node = game._race
	_check(race != null, "launch from the drill picker")
	if race == null:
		game.queue_free()
		return
	race.set_physics_process(false)
	for i in 201:
		race._physics_process(1. / 60.)
	var sim: Sim = race._sim
	_check(sim.cars.size() == 1 and sim.frame.phase == "racing" and sim.frame.time_ms > 0, "solo drill has no bots")
	_check(not race._ghost and not race._tape and not race._eligible(), "drills stay out of records and replays")
	var hud: Control = race.get_node("%HUD")
	hud.local_roles = ["P1 drives  ·  P2 next"]
	hud.notify("SPLAT!")
	_check(hud._notice_center().y < hud._roles.position.y - 24., "hit notice clears local roles")
	hud.local_roles = []
	hud.shared = true
	hud.actions = 0
	hud.event_id = "relay"
	_check(hud._notice_center().y < hud._roles.position.y - 24., "hit notice clears waiting relay driver")
	hud.shared = false
	hud.event_id = ""
	hud.actions = Crew.ALL
	race._honk()
	_check(sim.cars[0].honks == 1, "practice horn")
	race._recover()
	_check(sim.frame.time_ms == 0 and sim.cars[0].checkpoint == 7, "restart at selected ring")
	race.toggle_pause()
	race._physics_process(1. / 60.)
	_check(race._paused and sim.frame.time_ms == 0, "pause freezes the drill")
	race.toggle_pause()
	race._physics_process(1. / 60.)
	_check(sim.frame.time_ms > 0, "drill resumes")
	race.quit_race.emit()
	_check(game._race == null and menu.visible and profile.rivals == 4, "leave without changing the normal grid")
	game.queue_free()
