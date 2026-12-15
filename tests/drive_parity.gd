extends SceneTree
## Launched by server/parity_test.go. Both engines replay the same inputs.
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")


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
	for track in Data.tracks.values():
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
		for index in replay.grades[track.id]:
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
		out[track.id] = samples
	var a := Drive.spawn(Vector2(0, 4), 0)
	var b := Drive.spawn(Vector2.ZERO, 0)
	a.mass = 1.4
	b.mass = 0.75
	a.vz = -37.0
	b.vz = -18.0
	Drive.collide(a, b)
	out.impact = [_sample(a), _sample(b)]
	print("PARITY ", JSON.stringify(out, "", true, true))
	quit()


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
	Drive.surface(s, track, Drive.nearest(s, track.path), 1.0/60.0)


func _sample(s: Dictionary) -> Array:
	return [
		s.x, s.z, s.vx, s.vz, s.yaw, s.yaw_rate, s.steer, s.drifting, int(s.braking),
		s.hits, s.spin, s.stun, s.crash, s.protect,
		s.y, s.vy, s.air, s.fall, s.pitch, int(s.offroad)
	]
