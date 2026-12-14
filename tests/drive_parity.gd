extends SceneTree
## Launched by server/parity_test.go. Both engines replay the same inputs.
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")


func _initialize() -> void:
	var segments: Array = JSON.parse_string(OS.get_environment("SLIMMY_PARITY_INPUTS"))
	var out := {}
	for model in Data.cars.values():
		var state := Drive.spawn(Vector2.ZERO, 0.0)
		var samples: Array = []
		for part in segments:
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
		for lip in track.ramps:
			var i := int(lip)
			var tangent := (path[i + 1] - path[i]).normalized()
			state = Drive.spawn(path[i] - tangent * 0.1, atan2(-tangent.x, -tangent.y))
			state.vx = tangent.x * 26
			state.vz = tangent.y * 26
			for tick in 76:
				_tick(state, track)
				if tick in [0, 22, 75]:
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


func _tick(s: Dictionary, track: Dictionary) -> void:
	Drive.step(s, Data.cars.grt, 0, 0, false, 1.0/60.0)
	Drive.surface(s, track, Drive.nearest(s, track.path), 1.0/60.0)


func _sample(s: Dictionary) -> Array:
	return [
		s.x, s.z, s.vx, s.vz, s.yaw, s.yaw_rate, s.steer, s.drifting, int(s.braking),
		s.hits, s.spin, s.stun, s.crash, s.protect,
		s.y, s.vy, s.air, s.fall, s.pitch, int(s.offroad)
	]
