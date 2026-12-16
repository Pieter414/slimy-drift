extends SceneTree
## Pure simulation. No rendered frames, network connections or save-file writes.
const Race := preload("res://client/driving/local_race.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")

var _failures := 0


func _initialize() -> void:
	# Abort cleanly if a script error interrupts the test routine.
	create_timer(440.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	# No arguments runs every test. CI distributes complete time trials
	# and grid tests modulo the shard count, never a fraction of a lap.
	var args := OS.get_cmdline_user_args()
	var shard := int(args[0]) if args.size() == 2 else 0
	var total := int(args[1]) if args.size() == 2 else 1
	if (not args.is_empty() and args.size() != 2) or shard < 0 or shard >= total:
		push_error("Expected a zero-based shard index and count")
		quit(1)
		return
	if shard == 0:
		_rules()
		_catalog()
		_ice_and_edges()
		_rival_speed()
		_rival_skills()
		_fuel_stops()
		_empty_tank_recovery()
		_contacts()
	var combinations := 0
	var index := -1
	for track in Data.tracks:
		for model in Data.cars:
			index += 1
			if index % total != shard:
				continue
			var solo := _race(track, model, 0, 1)
			_drive_to_finish(solo)
			var car: Dictionary = solo.cars[0]
			var budget := 180_000 if track in ["tide", "mesa", "grove"] else 240_000
			if solo.track.distance > 2500.0:
				budget = 285_000
			_check(car.finish_ms > 0 and car.finish_ms < budget, "time trial %s/%s" % [track, model])
			_check(car.recoveries == 0 and car.progress == 1, "clean lap %s/%s" % [track, model])
			combinations += 1
	var grids := 0
	for i in 3:
		if i % total == shard:
			_grid(["tide", "mesa", "grove"][i], i)
			grids += 1
	if _failures == 0:
		print("Solo passed. %d car/track combinations and %d ten-driver grids." % [combinations, grids])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, description: String) -> void:
	if not ok:
		push_error("Solo check failed at " + description)
		_failures += 1


func _race(track: String, car: String, rivals: int, level: int) -> Race:
	var player := {"id": 1, "name": "Driver", "car": car, "paint": 0, "online": true}
	return Race.new(Data.tracks[track], 1, player, rivals, level)


func _catalog() -> void:
	var averages := {"speed": 100.0 / 3.6, "accel": 5.0, "grip": 1.5, "turn": 2.0}
	for stat in averages:
		var sum := 0.0
		var distinct := {}
		for model in Data.cars.values():
			sum += model[stat]
			distinct[model[stat]] = true
		_check(is_equal_approx(sum / Data.cars.size(), averages[stat]), "average " + stat)
		_check(distinct.size() > 1, "individual car " + stat)


func _rules() -> void:
	var track: Dictionary = Data.tracks.tide
	var path: PackedVector2Array = track.path
	var s := Drive.grid(path, 1, track)
	for i in 10:
		_visit(s, track, 0)
		_visit(s, track, path.size() - 1)
	_check(s._gates == 1 and s.checkpoint == 0, "repeated reverse finish crossings")
	_visit(s, track, 80)
	_check(s._gates == 1, "skipping gates")
	s = Drive.grid(path, 1, track)
	for i in 2 * path.size() + 1:
		var finished := _visit(s, track, i % path.size())
		if i == path.size():
			_check(s.lap == 2 and not finished, "first lap")
		if i == 2 * path.size():
			_check(finished and s.progress == 2, "second lap")
	var race := _race("tide", "grt", 1, 1)
	race.reset_car()
	for tick in Race.COUNTDOWN:
		race.step(Vector2.DOWN, false)
	_check(race.cars[0].z == 5 and race.cars[0].recoveries == 0, "countdown lock")
	race.reset_car()
	race.reset_car()
	_check(race.cars[0].x == 0 and race.cars[0].recoveries == 1, "reset and cooldown")
	# Put both drivers just short of the final line with all seven other
	# checkpoints cleared. A prior recovery must not cost the first car the win.
	for car in race.cars:
		car._gates = Drive.GATES
		car._previous = 0.9999
		car.x = -2.5 if car.id == 1 else 2.5
		car.z = 0.049 if car.id == 1 else 0.052
		car.vz = -10
		car.near = Drive.nearest(car, path)
	race.step(Vector2.ZERO, false)
	_check(race.frame.phase == "results", "simultaneous finish")
	_check(race.cars[0].place == 1 and race.cars[1].place == 2, "first across wins")
	_check(race.cars[0].finish_ms == race.cars[1].finish_ms and race.cars[0].finish_ms == 5, "no added time")
	# Reverse two finishes that round to the same displayed millisecond.
	var photo := _race("tide", "grt", 1, 1)
	photo.skip_intro()
	for i in 180:
		photo.step(Vector2.ZERO, false)
	for car in photo.cars:
		car._gates = Drive.GATES
		car._previous = 0.9999
		car.x = -2.5 if car.id == 1 else 2.5
		car.z = 0.052 if car.id == 1 else 0.050
		car.vz = -10
		car.near = Drive.nearest(car, path)
	photo.step(Vector2.ZERO, false)
	_check(photo.cars[1].place == 1 and photo.cars[0].finish_ms == photo.cars[1].finish_ms, "photo finish")
	var parked := _race("tide", "grt", 0, 0)
	for tick in Race.COUNTDOWN + Race.LAP_SECONDS * 60:
		parked.step(Vector2.ZERO, false)
	_check(parked.frame.phase == "results" and parked.cars[0].finish_ms == -1, "timeout")


func _visit(s: Dictionary, track: Dictionary, index: int) -> bool:
	s._last_pos = Vector2(s.x, s.z)
	s._last_y = s.y
	s.x = track.path[index].x
	s.z = track.path[index].y
	s.y = track.heights[index]
	return Drive.update_progress(s, track, {"segment": index, "t": 0.0}, 2)


func _ice_and_edges() -> void:
	var s := Drive.spawn(Vector2.ZERO, 0)
	s.vz = -20
	var handbrake := s.duplicate()
	for i in 24:
		Drive.step(s, Data.cars.grt, 0, 1, false, Race.STEP)
		Drive.step(handbrake, Data.cars.grt, 0, 1, true, Race.STEP)
	_check(_side(s) > 6.0 and _side(handbrake) > 10.0, "slippery steering and handbrake")
	var brake := s.duplicate()
	var counter := s.duplicate()
	for i in 30:
		Drive.step(s, Data.cars.grt, 0, 0, false, Race.STEP)
		Drive.step(brake, Data.cars.grt, -1, 0, false, Race.STEP)
		Drive.step(counter, Data.cars.grt, 0, -1, false, Race.STEP)
	_check(_side(s) > 8 and _side(brake) < _side(s), "sideways carry and braking")
	_check(_side(counter) < 1.5, "countersteering catches the slide")
	for i in 90:
		Drive.step(s, Data.cars.grt, 0, 0, false, Race.STEP)
	_check(_side(s) > 3 and s.drifting > 0, "ice keeps sliding two seconds after release")
	var race := _race("tide", "grt", 0, 0)
	for tick in Race.COUNTDOWN + 110:
		race.step(Vector2.DOWN, false)
	s = race.cars[0]
	_check(s.gate == 1, "start gate")
	s.x = race.track.half_width + 1.0
	s.vx = 14
	race.step(Vector2.ZERO, false)
	_check(s.offroad and s.fall == 0 and s.vx > 0, "grass shoulder")
	for tick in 55:
		race.step(Vector2.ZERO, false)
	_check(s.fall > 0 and s.y < -2 and s.gate == 1, "unimpeded fall")
	for tick in 50:
		race.step(Vector2.ZERO, false)
	_check(s.recoveries == 1 and s.fall == 0 and s.gate == 1, "last valid ring")
	_check(Vector2(s.x, s.z).is_zero_approx() and s.protect > 0, "protected recovery")
	# Approach outside the ring. No recovery until actually crossing its plane.
	var missed := Drive.grid(race.track.path, 1, race.track)
	missed.x = race.track.half_width + 1
	for z in [0.25, -0.25]:
		missed._last_pos = Vector2(missed.x, missed.z)
		missed.z = z
		var near := Drive.nearest(missed, race.track.path)
		Drive.update_progress(missed, race.track, near, 1)
		_check(missed.recoveries == (0 if z > 0 else 1) and missed.gate == 0, "ring miss timing")


func _side(s: Dictionary) -> float:
	return absf(Vector2(s.vx, s.vz).dot(Vector2(cos(s.yaw), -sin(s.yaw))))


func _rival_speed() -> void:
	# A fast and a slow choice exercise matching in both directions.
	var catalog := Data.cars.duplicate(true)
	for model in ["rocket", "bison"]:
		for level in 3:
			var race := _race("tide", model, 9, level)
			var bots := race._pilots
			_check(bots[0].caution < bots[2].caution and bots[2].caution < bots[1].caution,
				"pro, midfield and rookie in style %d" % level)
			for tick in Race.COUNTDOWN + 1:
				race.step(Vector2.DOWN, false)
			if level != Pilot.WILD:
				var straight := _race("tide", model, 9, level)
				for tick in Race.COUNTDOWN + 120:
					straight.step(Vector2.DOWN, false)
				_check(straight.cars.all(func(s): return s.hits == 0), "matched grid holds its lanes")
			for i in range(1, race.cars.size()):
				var rival := race._models[i]
				var player: Dictionary = catalog[model]
				var label := "%s style %d seat %d" % [model, level, i + 1]
				_check(rival.speed == player.speed and rival.accel == player.accel, "matched engine " + label)
				_check(rival.grip == catalog[rival.id].grip and rival.mass == catalog[rival.id].mass, "chassis " + label)
				_check(race._inputs[i].y == 1.0, "launch at green " + label)
				# On the empty start straight a driver already at 97% of
				# top speed should keep the accelerator down in every style.
				var s := race.cars[i]
				s.vz = -player.speed * 0.97
				var axes := race._pilots[i - 1].input_for(s, rival, Race.STEP)
				_check(axes.y == 1.0, "no cruise cap " + label)
	_check(Data.cars == catalog, "solo engine matching left the multiplayer catalog intact")


func _rival_skills() -> void:
	# Repeat one lane in one car, so a softer corner entry is the only
	# difference. The reference pilot for normal time trials stays neutral.
	var previous := 0
	var lead := INF
	for index in [0, 2, 1]:
		var race := _race("tide", "grt", 0, 1)
		var pilot := Pilot.new(1, 1, race.track)
		pilot.set_grid(index, 3)
		_drive_to_finish(race, pilot)
		var car := race.cars[0]
		_check(car.recoveries == 0 and car.finish_ms > previous + 1000,
			"clean, distinct lap for rival %d at %d ms" % [index, car.finish_ms])
		previous = car.finish_ms
		# The same driver must also anticipate a moving target in Arena.
		var target := Drive.spawn(Vector2(0, -8), 0)
		target.id = 2
		target.vx = 5.0
		var hunter := Drive.spawn(Vector2.ZERO, 0)
		hunter.id = 1
		var chase := Race.Events.chase("arena", 0, hunter, [hunter, target], Vector2.ZERO, pilot.caution)
		_check(chase.y == 1.0 and chase.x >= 0.0 and chase.x < lead, "interception by rival %d" % index)
		lead = chase.x


func _fuel_stops() -> void:
	# Cover the four switchbacks where aiming directly past the hoop
	# used to carry a low-fuel pilot beyond the service area.
	for id in ["fuji", "himalaya", "kitchen", "amalfi"]:
		var reverse: bool = id in ["kitchen", "amalfi"]
		var mods := Rules.FUEL | (Rules.REVERSE if reverse else 0)
		var driver := {"id": 1, "name": "Driver", "car": "grt", "paint": 0, "online": true}
		var race := Race.new(Data.route(id, reverse), 2, driver, 0, 1, false, {"mods": mods})
		var pilot := Pilot.new(1, 1, race.track)
		var car := race.cars[0]
		car.fuel = 31.0
		for tick in Race.COUNTDOWN + 130 * 60:
			var axes := Vector2.ZERO
			if race.frame.phase == "racing":
				axes = pilot.input_for(car, Data.cars.grt, Race.STEP, [], 2)
			race.step(axes, car.pit > 0 and car.fuel < Pilot.FUEL_RESERVE)
			if car.fuel > 80.0:
				break
		_check(car.fuel == 100.0 and car.handbrake and car.recoveries == 0, "fuel pad on " + id)


func _empty_tank_recovery() -> void:
	# Refuel on the shoulder of the last cleared hoop. Test both slopes
	# and include the final gate, where a normal approach would skip pits.
	for example in [["stomach", "bajaj", 1, 4], ["neon", "fridge", 2, 2], ["fuji", "tofu", 2, 8]]:
		var id := str(example[0])
		var model := str(example[1])
		var reverse := id != "stomach"
		var mods := Rules.FUEL | (Rules.REVERSE if reverse else 0)
		var driver := {"id": 1, "name": "Driver", "car": model, "paint": 0, "online": true}
		var race := Race.new(Data.route(id, reverse), 1, driver, 0, 1, false, {"mods": mods})
		var pilot := Pilot.new(example[2], 1, race.track)
		var car := race.cars[0]
		for tick in Race.COUNTDOWN:
			race.step(Vector2.ZERO, false)
		car._gates = example[3]
		car.fuel = 0.0
		Drive.reset_car(car, race.track, true)
		for tick in 22 * 60:
			var axes := pilot.input_for(car, Data.cars[model], Race.STEP)
			race.step(axes, car.pit > 0 and car.fuel < Pilot.FUEL_RESERVE)
			if car.fuel == 100.0:
				break
		_check(car.fuel == 100.0 and car.handbrake and car.recoveries == 1, "empty tank on " + id)
		_check(car._gates == example[3], "no gate credit for refuelling on " + id)


func _contacts() -> void:
	for level in [0, 2]:
		var race := _race("tide", "grt", 1, level)
		var impact := false
		for tick in Race.COUNTDOWN + 245:
			race.step(Vector2(0, 1), false)
			if race.cars[1].hits > 0 and race.cars[0].crash > 0:
				impact = true
		_check(impact == (level == 2), "opening shoulder check at level %d" % level)
		_check(race.cars[1].hits <= 1, "repeated impact protection")
	# A player who's slow off the line on Chill shouldn't be immediately stunned.
	var delayed := _race("tide", "grt", 9, 0)
	var peak := 0.0
	for tick in Race.COUNTDOWN + 240:
		delayed.step(Vector2.ZERO, false)
		peak = maxf(peak, delayed.cars[0].crash)
	_check(peak == 0.0, "Chill opening pileup")
	# Give a Wild rival a clear closing run at the player's rear bumper.
	var chase := _race("tide", "grt", 1, 2)
	for tick in Race.COUNTDOWN + 10:
		chase.step(Vector2.ZERO, false)
	for car in chase.cars:
		car.x = 1.0
		car.z = -25.0 if car.id == 1 else -18.0
		car.vz = -14.0 if car.id == 1 else -26.0
		car.near = Drive.nearest(car, chase.track.path)
	for tick in 25:
		chase.step(Vector2.ZERO, false)
	_check(chase.cars[1].hits == 1 and chase.cars[0].crash > 0, "rear hit")


func _drive_to_finish(race: Race, pilot: Pilot = null) -> bool:
	if pilot == null:
		pilot = Pilot.new(1, 1, race.track)
	var model: Dictionary = Data.cars[race.players[0].car]
	var player: Dictionary = race.cars[0]
	var waiting := false
	var finish := 0
	var jumps := 0
	for tick in Race.COUNTDOWN + Race.LAP_SECONDS * 60:
		var axes := Vector2.ZERO
		if race.frame.phase == "racing" and player.finish_ms == 0:
			axes = pilot.input_for(player, model, Race.STEP)
		race.step(axes, false)
		if player.air > 0 and player.air <= Race.STEP and player.fall == 0:
			jumps += 1
		if race.frame.resolving:
			if not waiting:
				waiting = true
				finish = player.finish_ms
			_check(player.finish_ms == finish and finish > 0, "player time changed")
		if race.frame.phase == "results":
			if race.cars.size() == 1:
				_check(jumps == race.track.ramps.size(), "ramp launches on " + race.track.id)
			return waiting
	_check(false, "missing results")
	return waiting


func _grid(track: String, level: int) -> void:
	var race := _race(track, "grt", 9, level)
	var waited := _drive_to_finish(race)
	var ordered := race.cars.duplicate()
	ordered.sort_custom(func(a, b): return a.place < b.place)
	var times: Array[int] = []
	var hits := 0
	for i in ordered.size():
		var car: Dictionary = ordered[i]
		_check(car.place == i + 1, "unique places on " + track)
		_check(car.finish_ms > 0, "driver %d failed to finish %s" % [car.id, track])
		if i > 0:
			_check(car.finish_ms >= ordered[i - 1].finish_ms, "finish order on " + track)
		times.append(car.finish_ms)
		hits += int(car.hits)
	if level == 0:
		_check(waited, "wait for trailing Chill drivers")
	print("Grid %s, level %d, hits %d, times %s" % [track, level, hits, times])
