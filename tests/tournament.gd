extends SceneTree
## Keep the championship editor, profile backups and client bracket in
## sync with the same seeded five-car contest in server/tournament_test.go.
const Series := preload("res://client/game/series.gd")
const Plan := preload("res://client/game/cup_plan.gd")
const Rules := preload("res://client/game/rules.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Archive := preload("res://client/game/archive.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		push_error("Tournament · " + note)
		failures += 1


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.check_updates = false
	profile.championships.clear()
	profile.cup_events.clear()
	root.size = Vector2i(1152, 720)
	var planner: Control = load("res://client/ui/championship.gd").new()
	root.add_child(planner)
	var opts := Rules.DEFAULT.duplicate()
	opts.merge({"level": 1, "mode": "classic", "track": "tide"})
	planner.open("tide", 3, [], false, opts)
	planner._toggle()
	planner.playlist = ["", "sabotage", "wrong_way"]
	planner.order = ["tide", "puncak", "banjir"]
	planner._select(1)
	await process_frame
	await process_frame
	_check(planner._center.get_child(0).size.y <= 720, "fit the planner")
	planner._course.pressed.emit()
	planner._gallery._preview("sakura")
	planner.back()
	_check(not planner._gallery and planner.order[1] == "puncak", "back keeps the draft round")
	planner._course.pressed.emit()
	planner._gallery._preview("puncak")
	planner._gallery._apply.pressed.emit()
	_check(not planner._gallery and planner._center.visible, "select returns to championship")
	_check(not planner._allowed("double") and not planner._allowed("teams"), "unsupported brackets")
	planner._save()
	var saved := Archive.read(profile, Archive.pack(Archive.collect(profile)))
	_check(saved.get("cup_events", {}).get("0") == {"playlist": planner.playlist, "knockout": true}, "backup plan")
	planner._pick(1)
	planner._restore()
	_check(planner.playlist[1] == "sabotage", "restored leg")
	planner.apply_to(opts, planner.order)
	_check(Protocol.valid_options(opts) and Rules.minimum_laps(opts) == 2, "mixed prerequisites")
	var invalid := opts.merged({"mods": Rules.TOW}, true)
	_check(not Protocol.valid_options(invalid), "incompatible later leg")
	var changed := {"event": "", "playlist": ["seek", "", "double"], "mods": 0}
	_check(not Plan.includes_event(changed, "seek", 2) and Plan.includes_event(changed, "double", 2), "only upcoming screen and crew restrictions")
	_check(not Plan.needs_rival(changed, 1).is_empty() and Plan.needs_rival(changed, 2).is_empty(), "dropping a rival after the last required leg")
	var series := Series.new(opts)
	var roster := {}
	for i in 5:
		roster[i + 1] = {"name": "P%d" % (i + 1)}
	var times := [[1,2,3,4,5], [4,2,3,1,5], [3,2,5,4,1]]
	for step in 3:
		var cars := []
		for i in 5:
			cars.append({"id": i + 1, "place": times[step][i], "finish_ms": times[step][i] * 1000})
		_check(series.config.event == opts.playlist[step] and series.course().id == opts.schedule[step], "event and course")
		var cup := series.score(cars, roster)
		_check(series.score(cars, roster) == cup, "idempotent")
		var wire: Dictionary = JSON.parse_string(JSON.stringify(cup))
		wire.knockout = true
		_check(Protocol._valid_cup(wire), "validate bracket")
		_check(cup.bracket.semis == [1,4,2,3] and "Bye" not in Plan.status(cup), "seed order")
		if step == 1:
			_check(cup.bracket.final == [4,2], "semis")
		if step == 2:
			_check(cup.bracket.winner == 2 and "P2" in Plan.status(cup), "wildcard race winner")
		_check(series.advance() == (step < 2), "next round")
		_check(opts.event == "", "original plan unchanged")
		wire.bracket.final = [5, 5]
		_check(not Protocol._valid_cup(wire), "duplicate finalist")
	planner.queue_free()
	await process_frame
	print("Mixed Grands Prix, saved plans, byes, wildcards and knockout scoring · %d failures" % failures)
	quit(int(failures != 0))
