extends SceneTree
## Put real cars one step short of a completed lap. Exercise the handoff
## while the simulation and the presentation run on different clocks.
const Series := preload("res://client/game/series.gd")
const Local := preload("res://client/driving/local_race.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Roll := preload("res://client/driving/finish_roll.gd")
const Rules := preload("res://client/game/rules.gd")
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.camera = 0
	profile.reduced_motion = false
	_routes()
	_handoff()
	profile.reduced_motion = true
	_split()
	_terminal()
	await process_frame
	if not _errors:
		print("Finish rollout, late arrivals, spectator handoff, split screen, replay cuts and results passed")
	quit(1 if _errors else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors += 1
		push_error(message)


func _routes() -> void:
	for id in Data.tracks:
		for course: Dictionary in [Data.route(id), Data.route(id, true), Data.two_way(id)]:
			var path: PackedVector2Array = course.path
			var direction := (path[1] - path[-1]).normalized()
			var state := {"opposite": bool(course.get("two_way", false))}
			if state.opposite:
				direction = -direction
			state.yaw = atan2(-direction.x, -direction.y)
			var road := Vector3(direction.x, 0., direction.y)
			var shot := Roll.new(course, state, road * 42., Vector3(path[0].x, 0., path[0].y) + road * 4.)
			shot.sample(Roll.END)
			var near := Drive.nearest(shot.pose, path)
			_check(near.segment >= 0 and absf(near.offset) < .1 and is_finite(shot.pose.y), "stay on the road at " + id)
			for i in course.ramps.size():
				_check(near.segment < course.ramps[i] or near.segment >= course.landings[i], "stop before first jump at " + id)


func _scene(split := false, reverse := false) -> Node:
	var drivers := [{"id": 1, "name": "Pilot", "car": "grt", "paint": 2, "online": true}]
	if split:
		drivers.append({"id": 2, "name": "Partner", "car": "sprint", "paint": 3, "online": true})
	var race: Node = load("res://client/driving/race.tscn").instantiate()
	race.series = Series.new({
		"track": "tide", "laps": 1, "rounds": 1, "drivers": drivers, "shared": false,
		"devices": [-1, -2] if split else [], "bots": 0 if split else 1,
		"mods": Rules.REVERSE if reverse else 0, "level": 1, "adaptive": false,
	})
	root.add_child(race)
	race.set_physics_process(false)
	race._sim.frame.phase = "racing"
	race._sim.frame.tick = Local.COUNTDOWN + 5400
	race._sim.frame.time_ms = 90000
	_place(race, 0, .12)
	_place(race, 1, 62.)
	race._visuals(Local.STEP)
	return race


func _place(race: Node, slot: int, back: float) -> void:
	var s: Dictionary = race._sim.cars[slot]
	var path: PackedVector2Array = race._sim.track.path
	var ahead := (path[1] - path[-1]).normalized()
	var at := path[0] - ahead * back + Vector2(-ahead.y, ahead.x) * (1.8 if slot else -1.8)
	s.x = at.x
	s.z = at.y
	s.yaw = atan2(-ahead.x, -ahead.y)
	s.vx = ahead.x * 20.
	s.vz = ahead.y * 20.
	s.near = Drive.nearest(s, path)
	s.y = Drive._elevation(race._sim.track, s.near)
	s._gates = Drive.GATES
	s._previous = Drive.progress(path, s.near)
	s.gate = 0
	s.checkpoint = 7
	s.progress = s._previous


func _handoff() -> void:
	var race := _scene()
	var fleet := race.get_node("Fleet")
	var car: Node3D = fleet.vehicles[1]
	var origin := car.position
	var camera := race.get_node("Chase")
	var initial_x: float = camera.position.x
	race._physics_process(Local.STEP)
	var driver: Dictionary = race._driver
	var time: int = driver.finish_ms
	_check(time > 0 and driver.place == 1 and race._finished, "order locked on the crossing tick")
	_check(race._finish.active and race._view.id == 1 and not race._watch.visible, "own finish before spectating")
	_check(not race.get_node("%Controls").visible and not race.get_node("%HUD").visible, "quiet shot without inputs")
	var official := Vector2(driver.x, driver.z)
	for i in 70:
		race._physics_process(Local.STEP)
	_check(car.visible and car.position.distance_to(origin) > 10. and absf(initial_x - camera.position.x) > 1.,
		"camera eases towards the side as the car rolls beyond the line")
	_check(driver.vx == 0. and driver.vz == 0. and Vector2(driver.x, driver.z) == official
		and driver.finish_ms == time and race._sim.frame.time_ms > time, "race continues with finisher out of play")
	for i in 54:
		race._physics_process(Local.STEP)
	_check(race._view.id == 2 and race._watch.visible and not race._finish.active, "follow the unfinished rival")
	_check(car.visible and car.finish_opacity > 0. and car.finish_opacity < 1., "retire gradually for other drivers")
	for i in 40:
		race._physics_process(Local.STEP)
	_check(not car.visible and driver.finish_ms == time and not race._results, "stationary snapshots never restart the shot")
	fleet.cut()
	_check(car.finish_opacity == 1. and not fleet.finish_shot(1), "cut clears visual history")
	fleet.advance_finish(race._sim.frame, 1, Local.STEP)
	_check(not fleet.finish_shot(1), "a late join does not replay the finish")
	_replay(race, time)
	race.free()


func _replay(race: Node, time: int) -> void:
	var fleet := race.get_node("Fleet")
	var tape: RefCounted = race._tape
	var early: Dictionary = tape.at(time + 300)
	var later: Dictionary = tape.at(time + 1950)
	fleet.cut()
	fleet.advance_finish(early, 1, Local.STEP, tape)
	_check(fleet.finish_shot(1) != null, "finish visible in a replay")
	fleet.advance_finish(later, 1, Local.STEP, tape)
	fleet.move_car(later.cars[0], Local.STEP, false)
	var position: Vector3 = fleet.vehicles[1].position
	fleet.cut()
	fleet.advance_finish(later, 1, Local.STEP, tape)
	fleet.move_car(later.cars[0], Local.STEP, false)
	_check(fleet.vehicles[1].position.is_equal_approx(position) and fleet.vehicles[1].finish_opacity < 1.,
		"seeking into a replay agrees with playback")
	_check(later.cars[0].z != position.z and tape.at(time + 1950).cars[0].z == later.cars[0].z,
		"the recording keeps the original finishing pose")


func _split() -> void:
	var race := _scene(true, true)
	var first: Control = race._split._views[0]
	var second: Control = race._split._views[1]
	var camera_x: float = first.lens.position.x
	var before: float = race._sim.cars[1].z
	for i in 70:
		race._physics_process(Local.STEP)
	_check(first.target == 1 and first.finish.active and not second.finish.active and second.target == 2,
		"only the crossing player's tile celebrates")
	_check(absf(first.lens.position.x - camera_x) < .1 and race.get_node("Fleet").vehicles[1].position.z > 10.,
		"reduced motion holds a steady lens in reverse")
	_check(race._sim.cars[1].z > before, "other player can continue driving")
	for i in 40:
		race._physics_process(Local.STEP)
	_check(first.target == 2 and first.dash._driver.id == 1 and second.target == 2, "split spectator handoff")
	_place(race, 1, .1)
	race._visuals(Local.STEP)
	race._physics_process(Local.STEP)
	_check(first.finish.active and second.finish.active and not race._results, "both tiles watch the final driver")
	for i in 110:
		race._physics_process(Local.STEP)
	_check(race._ending != null and race._ending._personal.is_empty(), "one neutral summary for split screen")
	race._physics_process(3.)
	_check(race._results and not race._split.visible, "one board after the last local driver")
	race.free()


func _terminal() -> void:
	var race := _scene()
	_place(race, 1, .15)
	race._visuals(Local.STEP)
	race._physics_process(Local.STEP)
	var fleet := race.get_node("Fleet")
	_check(race._sim.frame.phase == "results" and not race._results and fleet.vehicles[2].visible,
		"photo finish shows both cars")
	race.toggle_pause()
	_check(not race._paused, "no retry menu between final crossing and award")
	for i in 120:
		race._physics_process(Local.STEP)
	_check(race._ending != null and not race._results and not race.watching_replay(), "summary after the last finish shot")
	race._physics_process(3.)
	_check(race._results and race._driver.place == 1 and race._sim.cars[1].place == 2, "unchanged photo order")
	race.free()
	race = _scene()
	for s in race._sim.cars:
		Local._finish(s, -1)
	race._physics_process(Local.STEP)
	_check(race._ending and race._ending._result == "No finishers" and race._ending._time.is_empty()
		and race._ending._personal == "YOU   DNF", "no winner or invented time if everyone times out")
	race._physics_process(3.)
	_check(race._results and not race._finish.active, "DNF needs no invented crossing")
	race.free()
	for mine in [0, 1]:
		race = _scene()
		Local._finish(race._sim.cars[mine], 88000)
		Local._finish(race._sim.cars[1 - mine], -1)
		race._physics_process(Local.STEP)
		var ending: Control = race._ending
		_check(ending and ending._counts == "1 / 2 FINISHED     ·     1 DNF" and ending._time == Data.format_time(88000),
			"timeout reports only the actual finisher and DNF count")
		_check(ending and ending._personal == ("YOU   #1" if mine == 0 else "YOU   DNF"), "personal result follows own seat")
		var tick: int = race._sim.frame.tick
		var frames: int = race._tape.frames
		var press := InputEventJoypadButton.new()
		press.button_index = JOY_BUTTON_A
		press.pressed = true
		ending._input(press)
		race._physics_process(.75)
		_check(not race._results and race._ending == ending, "finish input cannot accidentally dismiss the summary")
		race._show_results()
		_check(race._ending == ending, "duplicate finish keeps the same card")
		ending._input(press)
		race._physics_process(Local.STEP)
		_check(race._results and not race._ending and race._sim.frame.tick == tick and race._tape.frames == frames,
			"accept skips only the summary and cannot advance the race or tape")
		race.free()
