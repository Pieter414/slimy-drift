extends SceneTree
## Launched by server/parity_test.go. Both engines replay the same inputs.
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Chaos := preload("res://client/driving/chaos.gd")


func _initialize() -> void:
	var replay: Dictionary = JSON.parse_string(OS.get_environment("SLIMMY_PARITY_INPUTS"))
	var out := {}
	for model in Data.cars.values():
		var state := Drive.spawn(Vector2.ZERO, 0.0)
		var samples: Array = []
		for part in replay.segments:
			for tick in int(part.frames):
				Drive.step(state, model, part.throttle, part.steer, part.handbrake, 1.0 / 60.0)
			samples.append(_sample(state))
		out[model.id] = samples
	for id: String in replay.grades:
		var track := Data.route(id.trim_suffix("/reverse"), id.ends_with("/reverse"))
		var path: PackedVector2Array = track.path
		var state := Drive.grid(path, 8, track)
		var samples := [_sample(state)]
		state.x = track.half_width + 1.0
		state.vx = 20.0
		state.vz = -16.0
		var near := Drive.nearest(state, path, floori(path.size() * 0.5))
		Drive.surface(state, track, near, 1.0/60.0)
		samples.append(_sample(state))
		for tick in 45:
			_tick(state, track)
		samples.append(_sample(state))
		Drive.reset_car(state, track)
		samples.append(_sample(state))
		for index in replay.grades[id]:
			state = _approach(track.points, int(index), 12.0)
			for tick in 12:
				_tick(state, track)
				if tick in [5, 11]:
					samples.append(_sample(state))
		for lip in track.ramps:
			var i := int(lip)
			for trial in [["grt", 10.0], ["bison", 12.0], ["bison", 16.5], ["bison", 19.0], ["grt", 26.0]]:
				state = _approach(track.points, i, trial[1])
				for tick in 127:
					_tick(state, track, trial[0])
					if tick in [0, 22, 75, 126]:
						samples.append(_sample(state))
		state = _approach(track.points, int(track.ramps[0]), 24.0)
		for tick in 90:
			Drive.step(state, Data.cars.grt, 0.0, 0.0, false, 1.0 / 60.0, Rules.GRAVITY, tick)
			_surface(state, track)
			if tick in [0, 22, 75, 89]:
				samples.append(_sample(state))
		out[id] = samples
	var a := Drive.spawn(Vector2(0, 4), 0)
	var b := Drive.spawn(Vector2.ZERO, 0)
	a.mass = 1.4
	b.mass = 0.75
	a.vz = -37.0
	b.vz = -18.0
	Drive.collide(a, b)
	out.impact = [_sample(a), _sample(b)]
	for delay in [0, 149, 150]:
		var victim := b.duplicate()
		for i in delay:
			Drive.step(victim, Data.cars.grt, 0, 0, false, 1.0 / 60.0)
		Drive._begin_fall(victim, -1.0, 1.0 / 60.0)
		out.impact.append(_sample(victim))
	var weather := Drive.spawn(Vector2.ZERO, 0.0)
	out.weather = []
	for stage in 5:
		for i in 120:
			Drive.step(weather, Data.cars.grt, 0.8, 0.15, i >= 97, 1.0 / 60.0,
				Rules.ICE | Rules.WEATHER, 900 * stage + i)
		out.weather.append(_sample(weather))
	out.fronts = []
	for stage in range(1, 6):
		var boundary := stage * Drive.WEATHER_TICKS
		for tick in [boundary - 1, boundary]:
			for speed in [3.0, 8.0, 12.0, 17.0]:
				var state := Drive.spawn(Vector2.ZERO, 0.0)
				state.vx = 1.0
				state.vz = -speed
				Drive.step(state, Data.cars.grt, 0.6, 0.85, false, 1.0 / 60.0,
					Rules.ICE | Rules.WEATHER, tick)
				out.fronts.append(_sample(state))
	out.bumpers = []
	for z in [4.0, 2.5, 2.4]:
		a = Drive.spawn(Vector2(0, z), 0)
		b = Drive.spawn(Vector2.ZERO, 0)
		a._mods = Rules.TINY | Rules.BUMPER
		b._mods = a._mods
		a.mass = 1.4
		b.mass = 0.75
		a.vz = -30.0
		b.vz = 25.0 if z == 2.4 else -18.0
		Drive.collide(a, b)
		out.bumpers.append(_sample(a))
		out.bumpers.append(_sample(b))
	_chaos(out)
	_mechanics(out)
	_conditions(out)
	print("PARITY ", JSON.stringify(out, "", true, true))
	quit()


func _conditions(out: Dictionary) -> void:
	const DT := 1.0 / 60.0
	out.conditions = []
	# Enter reserve and burst a high-speed tire on each surface, including
	# a gust, storm and the custom weather timeline boundary.
	for id in ["becak", "grt", "oleng"]:
		for patch in 4:
			var state := Drive.spawn(Vector2.ZERO, 0.)
			state.fuel = .12
			state.burst = 116
			state.vx = -9. if patch % 2 else 9.
			state.vz = -31.
			state._patch = patch
			for tick in 120:
				var mods := Rules.WIND | Rules.FUEL | Rules.BLOWOUT
				if tick >= 60:
					mods |= Rules.STORM_FORCE
				Drive.step(state, Data.cars[id], .85, .37, tick < 8, DT, mods, 1020 + tick, 4 << 3)
				if tick in [3, 9, 35, 89, 119]:
					out.conditions.append(_sample(state))
	var track: Dictionary = Data.tracks.tide
	var parked := Drive.spawn(Vector2.ZERO, 0.)
	parked.x = track.half_width + .75
	parked.flat = 3
	parked.burst = 120
	parked.vz = -.19
	for tick in 120:
		Drive.step(parked, Data.cars.grt, 0., 0., true, DT, Rules.FUEL | Rules.BLOWOUT)
		_surface(parked, track)
		if tick >= 118:
			out.conditions.append(_sample(parked))


func _chaos(out: Dictionary) -> void:
	const DT := 1.0 / 60.0
	const MODS := Rules.NO_BRAKES | Rules.RANDOM_STEERING | Rules.MISSING_WHEEL | Rules.WEATHER
	out.controls = []
	for tick in [0, 616, 617, 796, 797, 1200, 2450, 3940]:
		var state := Drive.spawn(Vector2.ZERO, 0)
		state.vx = 2.0
		state.vz = -16.0
		state.dirt = 87
		state.draft = 74
		for i in 20:
			Drive.step(state, Data.cars.grt, 1.0, .45, true, DT, MODS, tick + i)
			if i == 7:
				Drive.step(state, Data.cars.grt, -1.0, .35, false, DT, MODS, tick + i)
		out.controls.append(_sample(state))
	var a := Drive.spawn(Vector2.ZERO, 0)
	var b := Drive.spawn(Vector2.ZERO, 0)
	a.merge({"mass": 1.3, "hits": 4, "_forklift": true, "z": 4.85, "vz": -22.0, "_mods": Rules.GROWING}, true)
	b.merge({"mass": .84, "vz": -12.0, "_mods": Rules.GROWING}, true)
	Drive.collide(a, b)
	out.forks = [_sample(a), _sample(b)]
	out.capsules = []
	for mode in [0, Rules.TINY, Rules.GROWING, Rules.TINY | Rules.GROWING]:
		var small := Drive.spawn(Vector2.ZERO, 0)
		var large := Drive.spawn(Vector2.ZERO, 0)
		small.hits = 5
		Drive.step(small, Data.cars.chair, 0, 0, false, DT, mode)
		Drive.step(large, Data.cars.bus, 0, 0, false, DT, mode)
		small.z = 3.85
		small.vz = -16.0
		Drive.collide(small, large)
		out.capsules.append(_sample(small))
		out.capsules.append(_sample(large))
	var tail := Drive.spawn(Vector2(-.5, 12), 0)
	var lead := Drive.spawn(Vector2.ZERO, 0)
	var extra := Drive.spawn(Vector2(8, -9), 0)
	tail.merge({"id": 2, "mass": Data.cars.grt.mass, "vz": -15.0}, true)
	lead.merge({"id": 19, "mass": Data.cars.fork.mass, "vz": -18.0}, true)
	extra.merge({"id": 29, "mass": Data.cars.bison.mass, "vx": 16.0}, true)
	var cars := [tail, lead, extra]
	for i in 18:
		Chaos.interactions(cars, Rules.SHARED_FATE | Rules.EXPLOSIVE_HORN)
	out.rope = cars.map(_sample)
	Chaos.blast(lead, cars, 540)
	out.pulse = cars.map(_sample)
	var track: Dictionary = Data.tracks.tide.duplicate()
	out.coast = []
	for vertical in [-3.0, -7.0, -13.0]:
		var landing := _approach(track.points, 6, 20)
		landing.air = 0.9
		landing.vy = vertical
		Drive.step(landing, Data.cars.grt, 0, 0, false, DT, Rules.NO_BRAKES)
		Drive.surface(landing, track, Drive.nearest(landing, track.path), DT)
		out.coast.append(_sample(landing))
	for kind in ["rock", "train", "traffic", "rotor", "bridge", "crumble"]:
		track.hazards = [{"kind": kind, "index": 6, "period": 600, "phase": 150 if kind == "rotor" else 300}]
		var state := _approach(track.points, 6, 18)
		var samples := []
		for tick in 65:
			Drive.step(state, Data.cars.grt, 0, 0, false, DT, 0, tick)
			Drive.surface(state, track, Drive.nearest(state, track.path), DT, true)
			if tick % 16 == 0:
				samples.append(_sample(state))
		out["hazard_" + kind] = samples


func _mechanics(out: Dictionary) -> void:
	const DT := 1.0 / 60.0
	const MODS := Rules.HARDCORE | Rules.EARTHQUAKE | Rules.SLIME | Rules.CARGO
	out.setups = []
	for tune in 54:
		var car: Dictionary = Data.cars[["rotary", "civic", "grt"][tune % 3]]
		var state := Drive.spawn(Vector2.ZERO, 0)
		state.tune = tune
		state.vx = 10.0
		state.vz = -14.0
		for tick in 72:
			Drive.step(state, car, .89, .42, tick < 13, DT, MODS, 1060 + tick)
			if tick % 24 == 23:
				out.setups.append(_sample(state))
	out.damage = []
	for mods in [0, Rules.ARCADE, Rules.HARDCORE]:
		var state := Drive.spawn(Vector2.ZERO, 0)
		state._mods = mods
		state.vz = -16.0
		Drive._impact(state, .95, -4, .3)
		out.damage.append(_sample(state))
		for tick in 54:
			Drive.step(state, Data.cars.grt, 1.0, 0.0, false, DT, mods)
			if tick % 18 == 17:
				out.damage.append(_sample(state))
	var track: Dictionary = Data.tracks.tide
	out.repair = []
	var parked := Drive.spawn(Vector2.ZERO, 0)
	parked.x = track.half_width + .75
	parked._mods = Rules.HARDCORE
	Drive._impact(parked, .91, 1.5, .2)
	for tick in 120:
		Drive.step(parked, Data.cars.grt, 0.0, 0.0, false, DT, Rules.HARDCORE)
		_surface(parked, track)
		if tick >= 118:
			out.repair.append(_sample(parked))
	out.springs = []
	for i in 3:
		var landing := _approach(track.points, 6, 15)
		landing.tune = i * 18
		landing.air = .2
		landing.vy = -8.0
		Drive.step(landing, Data.cars.grt, 0.0, 0.0, false, DT, Rules.BOUNCY)
		_surface(landing, track)
		out.springs.append(_sample(landing))


func _approach(points: Array, i: int, speed: float) -> Dictionary:
	# Both simulations must start with the same velocity, including at
	# distant locations where Vector2 would round the initial heading.
	var dx: float = points[i + 1][0] - points[i][0]
	var dz: float = points[i + 1][2] - points[i][2]
	var length := sqrt(dx * dx + dz * dz)
	var state := Drive.spawn(Vector2.ZERO, atan2(-dx, -dz))
	state.x = points[i][0] - 0.1 * dx / length
	state.z = points[i][2] - 0.1 * dz / length
	state.y = points[i][1]
	state.vx = speed * dx / length
	state.vz = speed * dz / length
	return state


func _tick(s: Dictionary, track: Dictionary, model := "grt") -> void:
	Drive.step(s, Data.cars[model], 0, 0, false, 1.0/60.0)
	_surface(s, track)


func _surface(s: Dictionary, track: Dictionary) -> void:
	# Match the client fast path. The Go side deliberately checks against a
	# full search so this also flags an invalid neighborhood optimization.
	var near := Drive.nearest(s, track.path, s.get("_hint", -1))
	s._hint = near.segment
	Drive.surface(s, track, near, 1.0 / 60.0)


func _sample(s: Dictionary) -> Array:
	return [
		s.x, s.z, s.vx, s.vz, s.yaw, s.yaw_rate, s.steer, s.drifting, int(s.braking),
		s.hits, s.spin, s.stun, s.crash, s.protect,
		s.y, s.vy, s.air, s.fall, s.pitch, int(s.offroad),
		s.contacts, s.victims, s._victim_left, s.dirt, s.draft, s.tune,
		s.temp, s.wear, s.heat, s.flat, s.lost, s.pull, s.roll, s.pit, s.slime,
		s.streak, s.narrow, s.fuel, s.burst, s.tow, s.towing,
	] + ([0, 0, 0, 0, 0] if s.debris.is_empty() else s.debris) + (
		[0, 0, 0, 0, 0, 0] if s.trail.is_empty() else s.trail)
