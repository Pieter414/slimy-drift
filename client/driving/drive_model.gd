extends RefCounted
## Fixed-step XZ handling shared with server/drive.go. Yaw is Godot rotation.y.
## Use 1/60 s steps. Inputs are intentions, and the server owns race outcomes.

const Rules := preload("res://client/game/rules.gd")
const Mechanics := preload("res://client/driving/mechanics.gd")
const Roads := preload("res://client/driving/road_features.gd")
const Crossing := preload("res://client/driving/crossing.gd")
const Surface := preload("res://client/driving/surface.gd")
const AXLE := 1.35 # Distance from the center of mass to either axle, in meters.
const RADIUS := 1.05
const CAPSULE := [2.05, RADIUS] # Half length, radius of the rounded end.
const TINY_SCALE := 0.62
const LOW_GRAVITY := 11.0
const WEATHER_TICKS := 15 * 60
const TRANSITION_TICKS := 5 * 60
const WEATHER_LOSS := [0.0, 0.15, 0.32, 0.0, 0.0]
const GATES := 8
const SHOULDER := 2.6
const MIN_TAKEOFF := 8.0 # Forward speed in m/s, before the assist.
const FALL_TIME := 1.35
const GRAVITY := 20.0
const ROAD_GRAVITY := 2.0 # Gentler than airborne gravity so every car can climb.
const ICE_GRIP := 0.23
const BRAKE := 13.0 # m/s² before drag. Slow down well before a corner.
const HANDBRAKE_DRAG := 4.2 # m/s² at the rear wheels.
const LOCKED_DRIVE := [0.45, 0.65, 0.55] # RWD, FWD, AWD


static func forward(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


static func grade_acceleration(slope: float) -> float:
	# Horizontal component of the downhill pull, with slope = tan(angle).
	return -ROAD_GRAVITY * slope / (1.0 + slope * slope)


# Match server/drive.go. Race ticks start at zero on the green light.
static func weather(race_tick: int, timeline := 0) -> int:
	var step := maxi(0, race_tick) / WEATHER_TICKS % 5
	return (timeline >> (step * 3)) & 7 if timeline else (step + 1) % 5


static func previous_weather(race_tick: int, timeline := 0) -> int:
	return weather(race_tick - WEATHER_TICKS, timeline) if race_tick >= WEATHER_TICKS else 0


static func weather_blend(race_tick: int) -> float:
	return smoothstep(0.0, float(TRANSITION_TICKS), float(maxi(0, race_tick) % WEATHER_TICKS))


static func wind(race_tick: int) -> Vector2:
	var t := race_tick / 60.0
	return Vector2(1.14 * sin(t * 1.25), 0.84 * cos(t * 0.9))


static func _right(direction: Vector2) -> Vector2:
	return Vector2(-direction.y, direction.x)


static func spawn(position: Vector2, yaw: float) -> Dictionary:
	var impacts := PackedInt32Array()
	impacts.resize(30) # Index 0 unused, 20 possible captain IDs and nine bots.
	return {
		"x": position.x, "z": position.y, "yaw": yaw,
		"y": 0.0, "vy": 0.0, "pitch": 0.0, "air": 0.0, "fall": 0.0, "offroad": false,
		"_last_pos": position, "_last_y": 0.0,
		"vx": 0.0, "vz": 0.0, "steer": 0.0, "yaw_rate": 0.0,
		"spin": 0.0, "stun": 0.0, "protect": 0.0, "crash": 0.0,
		"drifting": 0.0, "braking": false, "hits": 0, "mass": 1.0,
		"drift": 0, "lap": 1, "checkpoint": 0, "gate": 0, "progress": 0.0,
		"recoveries": 0, "finish_ms": 0, "place": 1,
		"contacts": 0, "victims": 0, "airtime_ms": 0, "drift_ms": 0, "honks": 0,
		"impacts": impacts, "air_distance": 0, "longest_fall": 0,
		"dirt": 0, "draft": 0, "blast_tick": 0,
		"tune": 0, "heat": 0.0, "temp": 0.0, "wear": 0.0, "roll": 0.0,
		"fuel": 0.0, "tow": 0, "towing": 0, "burst": 0,
		"flat": 0, "lost": 0, "pull": 0.0, "pit": 0, "slime": 0,
		"streak": 0, "debris": [], "trail": [], "narrow": 0,
		"_air_distance": 0.0, "_fall_peak": 0.0,
		"_victim_left": 0.0, "_drift_ticks": 0, "_air_ticks": 0, "_mods": 0,
		"_gates": 0, "_previous": 0.99, "_points": 0.0, "_reset_wait": 0.0,
	}


static func grid(path: PackedVector2Array, id: int, track: Dictionary = {}) -> Dictionary:
	var tangent := (path[1] - path[0]).normalized()
	var row := floori((id - 1) * 0.5)
	var origin := path[0] - tangent * (5.0 + 6.0 * row)
	var pos := origin + _right(tangent) * (2.1 if id % 2 == 0 else -2.1)
	var state := spawn(pos, atan2(-tangent.x, -tangent.y))
	state.id = id
	state.place = id
	var near := nearest(state, path)
	state._previous = progress(path, near)
	if not track.is_empty():
		state.y = _elevation(track, near)
	return state


static func step(
	s: Dictionary, car: Dictionary, throttle: float, steer: float, handbrake: bool, dt: float,
	mods := 0, race_tick := 0, timeline := 0
) -> void:
	s._mods = mods
	s._elapsed = race_tick
	s._forklift = car.get("id", "") == "fork"
	s._fridge = car.get("id", "") == "fridge"
	var rear_turn := float(s.get("_rear_turn", 0.0))
	if mods & Rules.RANDOM_STEERING and Rules.inverted(race_tick):
		steer *= -1.0
		rear_turn *= -1.0
	if mods & Rules.NO_BRAKES:
		handbrake = false
	s._victim_left = maxf(0.0, s.get("_victim_left", 0.0) - dt)
	s.mass = car.mass
	s._capsule = car.get("capsule", CAPSULE)
	s._last_pos = Vector2(s.x, s.z)
	s._last_y = s.y
	var tune := int(s.get("tune", 0))
	if mods & (Rules.DAMAGE_MASK | Rules.CARGO | Rules.SLIME | Rules.EARTHQUAKE | Rules.QUAKE_FORCE):
		Mechanics.tick(s, car, throttle)
	s.protect = maxf(0.0, s.protect - dt)
	s.stun = maxf(0.0, s.stun - dt)
	s._reset_wait = maxf(0.0, s.get("_reset_wait", 0.0) - dt)
	if s.protect < 0.2:
		s.crash = maxf(0.0, s.crash - 3.5 * dt)
	if s.air > 0.0:
		s.streak = 0
		if s.fall <= 0.0:
			s._air_ticks = int(s.get("_air_ticks", 0)) + 1
			s.airtime_ms = int(s._air_ticks) * 1000 / 60
			s._air_distance = s.get("_air_distance", 0.0) + sqrt(s.vx * s.vx + s.vz * s.vz) * dt
			s.air_distance = roundi(s._air_distance)
		s._drift_ticks = 0
		# A small amount of midair attitude control, but no tire forces.
		var air_steer := 0.0 if s.fall > 0.0 else (steer - rear_turn) * 0.45
		s.yaw_rate = lerpf(s.yaw_rate, -air_steer, 1.0 - exp(-4.0 * dt))
		s.yaw = wrapf(s.yaw + (s.yaw_rate + s.spin) * dt, -PI, PI)
		s.x += dt * s.vx
		s.z += dt * s.vz
		s.drifting = 0.0
		s.braking = false
		return
	var stunned: bool = s.stun > 0.0
	if stunned:
		throttle *= 0.2
		steer *= 0.2
		rear_turn *= 0.2
		handbrake = false
	var response := 19.0 if absf(steer) < 0.01 else 13.0
	s.steer += (clampf(steer + s.get("pull", 0.0), -1.0, 1.0) - s.steer) * (1.0 - exp(-response * dt))

	# The parking brake locks all four tires at service speed.
	if s.get("pit", 0) > 0 and handbrake and throttle == 0.0:
		s.vx *= .76
		s.vz *= .76
		if s.vx * s.vx + s.vz * s.vz < .04 * .04:
			s.vx = 0.0
			s.vz = 0.0
	# Car coordinates. The rightward yaw convention here is inverted on output.
	var fx := -sin(s.yaw)
	var fz := -cos(s.yaw)
	var longitudinal: float = fx * s.vx + fz * s.vz
	var lateral: float = -fz * s.vx + fx * s.vz
	var omega: float = -s.yaw_rate
	var speed := absf(longitudinal)
	if mods & Rules.NO_BRAKES and throttle * longitudinal < 0.0 and speed > 0.25:
		throttle = 0.0
	var patch := int(s.get("_patch", Surface.DRY))
	s.dirt = Rules.DIRT_TICKS if s.offroad or patch == Surface.MUD else maxi(0, int(s.get("dirt", 0)) - 1)
	var motion := sqrt(longitudinal * longitudinal + lateral * lateral)
	var sliding := handbrake and motion > 4.0
	var opposite := throttle * longitudinal < 0.0
	s.braking = handbrake or opposite
	var accel: float = car.accel
	var top: float = car.speed
	var drive := throttle * (accel if throttle > 0.0 else accel * 0.60)
	if opposite:
		drive = BRAKE * throttle
	elif throttle > 0.0 and (tune % 6 != 0 or mods & (Rules.DAMAGE_MASK | Rules.BLOWOUT)):
		drive *= Mechanics.torque(s, motion, top)
	if mods & Rules.FUEL:
		s.fuel = Mechanics._gauge(s.fuel - 0.016 * absf(throttle))
		if s.fuel <= 0.0 and not opposite:
			drive *= .34 * clampf((9.0 - motion) * .5, 0.0, 1.0)
	if mods & Rules.BLOWOUT and not s.flat and not s.lost:
		if motion >= .75 * top and (absf(lateral) > 6.0 or sliding):
			s.burst = mini(120, s.burst + 1)
			if s.burst == 120:
				s.flat = 4 if lateral > 0.0 else 3
				s.spin += 1.9 if lateral >= 0.0 else -1.9
				longitudinal *= .84
				lateral *= .84
				s.crash = maxf(s.crash, .72)
		else:
			s.burst = maxi(0, s.burst - 1)
	# Rear lock reduces engine thrust and its limiter together. Both brakes
	# have less bite along the length of the car during a broadside slide.
	var power := throttle
	var lock := 0.0
	if handbrake:
		var brake_bite := 1.0 - 0.5 * clampf((absf(lateral) - 1.0) / 7.0, 0.0, 1.0)
		lock = HANDBRAKE_DRAG * brake_bite
		if opposite:
			drive *= brake_bite
		else:
			var traction: float = LOCKED_DRIVE[int(car.get("layout", 0))]
			drive *= traction
			power *= traction
	var drag := accel * pow(motion / top, 3) * (0.10 + 0.90 * maxf(0.0, power))
	if longitudinal <= 0.0:
		# A spin can send the car backwards faster than reverse gear. The
		# gear limit cuts reverse thrust without instantly arresting the slide.
		var reverse := minf(1.0, pow(motion / 12.0, 3))
		drag = -accel * (0.60 * maxf(0.0, -power) * reverse + 0.02 * speed / 12.0)
	var thrust := drive - clampf(drag, -40.0, 40.0)
	var surface_loss := 0.0
	if patch:
		var resistance := Surface.resistance(patch, race_tick, car.mass, motion)
		thrust -= longitudinal * resistance.x
		surface_loss = resistance.y
	if s.get("draft", 0) > 0 and throttle > 0.0 and not opposite and not s.offroad:
		thrust += throttle * 1.65 * s.draft / Rules.DRAFT_TICKS
	if s.offroad:
		if not opposite:
			thrust -= drive * 0.45
		thrust -= longitudinal * 0.43
	var next_speed := longitudinal + thrust * dt
	if handbrake:
		# Apply weight transfer without braking past a standstill.
		next_speed -= clampf(next_speed, -lock * dt, lock * dt)
		thrust = (next_speed - longitudinal) / dt
	var transfer := clampf(-thrust * signf(longitudinal) * Mechanics.TRANSFER[tune / 18], -0.085, 0.105)

	# Single-track tire model. Front and rear contact velocities include yaw.
	# Braking shifts load forward. The handbrake cuts rear cornering grip.
	var rolling := maxf(5.0, speed)
	var rack: float = car.turn * 2.0 * AXLE / maxf(8.0, speed) / (1.0 + 0.40 * pow(speed / top, 2))
	var wheel: float = s.steer * minf(0.58, rack)
	var back_wheel: float = rear_turn * minf(0.58, rack)
	var front_slip := atan2(lateral + AXLE * omega - wheel * longitudinal, rolling)
	var rear_slip := atan2(lateral - AXLE * omega - back_wheel * longitudinal, rolling)
	var grip: float = car.grip * ICE_GRIP * (1.0 - surface_loss) * (0.18 if stunned else 1.0)
	# Keep enough traction to crawl out of a hairpin after a spin.
	var slip_factor := clampf((motion - 9.0) / 7.0, 0.0, 1.0)
	if mods & Rules.ICE:
		grip *= 1.0 - 0.82 * slip_factor
	if s.get("slime", 0) > 0:
		grip *= 1.0 - 0.84 * clampf(motion / 8.0, 0.0, 1.0) * minf(1.0, float(s.slime) / 45.0)
	if s.dirt > 0 and not s.offroad:
		grip *= 1.0 - 0.24 * slip_factor * s.dirt / Rules.DIRT_TICKS
	var wind_factor := 0.0
	if mods & Rules.STORM_FORCE:
		grip *= 1.0 - .24 * slip_factor
		wind_factor = 1.7
	elif timeline or mods & Rules.WEATHER:
		var stage := weather(race_tick, timeline)
		var prev := previous_weather(race_tick, timeline)
		var blend := weather_blend(race_tick)
		grip *= 1.0 - lerpf(WEATHER_LOSS[prev], WEATHER_LOSS[stage], blend) * slip_factor
		wind_factor = lerpf(float(prev == 4), float(stage == 4), blend)
	if opposite:
		grip *= 1.25
	if s.offroad:
		grip *= 1.5
	var bite := Mechanics.axle_grip(s, int(car.get("layout", 0)), throttle, lateral, transfer)
	var front := -grip * clampf(front_slip * rolling, -9.0, 9.0) * bite.x
	var rear := -grip * clampf(rear_slip * rolling, -9.0, 9.0) * bite.y
	if mods & Rules.MISSING_WHEEL:
		rear *= 0.52
	if sliding:
		front *= 0.68
		rear *= 0.05

	# Let the chassis keep rotating after a flick. The driver must catch
	# the slide. Locking the rear wheels lets the nose rotate past sideways.
	var target := (wheel - back_wheel) * longitudinal / (2.0 * AXLE)
	if mods & Rules.MISSING_WHEEL:
		target += 0.085 * maxf(0.0, throttle) * clampf(longitudinal / 12.0, -1.0, 1.0)
	if sliding:
		target = s.steer * car.turn * 1.40 * minf(1.0, motion / 12.0)
	var slip_ratio := clampf(lateral / rolling, -1.2, 1.2)
	var assist: float = slip_ratio * absf(slip_ratio) * (0.0 if sliding else Mechanics.ASSIST[tune / 6 % 3])
	omega += dt * ((front - rear) * 0.19 + (target - omega) * 6.8 + assist)
	s.yaw_rate = -omega
	s.yaw = wrapf(s.yaw + (s.yaw_rate + s.spin) * dt, -PI, PI)
	s.spin *= exp(-5.0 * dt)
	longitudinal = next_speed
	# Brake to a stop before switching direction under engine power.
	if opposite and longitudinal * throttle > 0.0:
		longitudinal = 0.0
	var losses := 0.18 if absf(throttle) < 0.01 else 0.0
	if mods & Rules.NO_BRAKES and throttle == 0.0:
		# Lower gearing lets drivers lift well before a corner.
		losses += 1.6 * minf(1.0, motion / 6.0)
	longitudinal = move_toward(longitudinal, 0.0, dt * (losses + absf(front * wheel) * 0.18))
	var side_energy := lateral * lateral
	lateral += dt * (front + rear) * 0.5
	if throttle > 0.0 and longitudinal > 0.0 and not s.offroad:
		# Keep a powered drift alive without creating energy from a slide.
		var retained := 0.72 if sliding else 0.45
		longitudinal = sqrt(longitudinal * longitudinal + retained * maxf(0.0, side_energy - lateral * lateral))
	s.vx = fx * longitudinal - fz * lateral
	s.vz = fz * longitudinal + fx * lateral
	if mods & Rules.WIND:
		var pulse := clampf((race_tick % 600 - 300) / 300.0, 0.0, 1.0)
		wind_factor += 3.6 * pow(sin(PI * pulse), 2.0) / maxf(.7, s.mass)
	if wind_factor > 0.0:
		var gust := wind(race_tick) * wind_factor * clampf((motion - 4.0) / 8.0, 0.0, 1.0) * dt
		s.vx += gust.x
		s.vz += gust.y
	s.x += dt * s.vx
	s.z += dt * s.vz
	# Broadside slides have almost no forward speed. Use travel speed to
	# keep the skid effects and scoring alive through a spin.
	var travel := sqrt(s.vx * s.vx + s.vz * s.vz)
	var slip := atan2(absf(lateral), maxf(1.0, absf(longitudinal)))
	s.drifting = clampf((slip - 0.11) / 0.45, 0.0, 1.0) if travel > 6.0 and not stunned else 0.0
	s.streak = int(s.get("streak", 0)) + 1 if s.drifting > 0.12 else 0
	s._points = s.get("_points", s.drift) + s.drifting * travel * 10.0 * dt * Rules.combo(s)
	s.drift = int(s._points)
	if s.drifting > 0.0:
		s._drift_ticks = int(s.get("_drift_ticks", 0)) + 1
		s.drift_ms = maxi(s.get("drift_ms", 0), int(s._drift_ticks) * 1000 / 60)
	else:
		s._drift_ticks = 0


static func nearest(s: Dictionary, path: PackedVector2Array, hint: int = -1) -> Dictionary:
	var pos := Vector2(s.x, s.z)
	var best := INF
	var index := 0
	var t := 0.0
	var point := Vector2.ZERO
	var tangent := Vector2.ZERO
	var local := hint >= 0 and hint < path.size()
	var edge := false
	for j in (9 if local else path.size()):
		var i := posmod(hint + j - 4, path.size()) if local else j
		var a := path[i]
		var line := path[(i + 1) % path.size()] - a
		var u := clampf((pos - a).dot(line) / line.length_squared(), 0.0, 1.0)
		var sample := a + line * u
		var distance := pos.distance_squared_to(sample)
		if distance < best:
			best = distance
			edge = j == 0 or j == 8
			index = i
			t = u
			point = sample
			tangent = line.normalized()
	if local and (edge or best > 144.0):
		return nearest(s, path)
	return {
		"segment": index, "point": point, "tangent": tangent, "t": t,
		"offset": (pos - point).dot(_right(tangent)),
	}


static func road_project(s: Dictionary, track: Dictionary, hint := -1) -> Dictionary:
	var path: PackedVector2Array = track.path
	var near := nearest(s, path, hint)
	# At a flyover an initial prediction may not have a previous segment.
	# Resolve a vertical ambiguity from the server's progress on this lap.
	if absf(_elevation(track, near) - s.y) > 9.0 and s.air == 0.0:
		var index := posmod(floori(s.progress * path.size()), path.size())
		var candidate := nearest(s, path, index)
		if absf(_elevation(track, candidate) - s.y) < absf(_elevation(track, near) - s.y):
			near = candidate
	if track.has("shortcuts"):
		var pos := Vector2(s.x, s.z)
		var shortcut := Roads.shortcut(track, pos, hint)
		if not shortcut.is_empty() and pos.distance_squared_to(shortcut.point) < pos.distance_squared_to(near.point):
			return shortcut
	return near


static func progress(path: PackedVector2Array, near: Dictionary) -> float:
	return fposmod((near.segment + near.t) / float(path.size()), 1.0)


static func _elevation(track: Dictionary, near: Dictionary) -> float:
	var heights: PackedFloat32Array = track.heights
	return lerpf(heights[near.segment], heights[(near.segment + 1) % heights.size()], near.t)


static func update_progress(s: Dictionary, track: Dictionary, near: Dictionary, laps: int) -> bool:
	# First cross the start line, then visit each gate in order and moving forward.
	var path: PackedVector2Array = track.path
	var raw := progress(path, near)
	var previous: float = s._previous
	var delta := wrapf(raw - previous, -0.5, 0.5)
	var next: float = float(s._gates % GATES) / GATES
	if absf(delta) < 0.05 and absf(wrapf(raw - next, -0.5, 0.5)) < 0.01:
		# Use the same plane as the visible hoop. Interpolate through it to
		# distinguish a near miss on the grass from an actual crossing.
		var i := roundi(next * path.size())
		var normal := (path[(i + 1) % path.size()] - path[i - 1]).normalized()
		var begin: Vector2 = s._last_pos - path[i]
		var end := Vector2(s.x, s.z) - path[i]
		var a := begin.dot(normal)
		var b := end.dot(normal)
		if a < 0.0 and b >= 0.0:
			var t := -a / (b - a)
			var side := begin.lerp(end, t).dot(_right(normal))
			# Car center is 0.9 m above its wheels. Ring center is 2.1 m up.
			var y: float = lerpf(s._last_y, s.y, t) - track.heights[i] - 1.2
			var radius: float = track.half_width + 0.5
			if side * side + y * y > radius * radius:
				reset_car(s, track, true)
				return false
			s._gates += 1
			s.gate = s._gates % GATES
			s._crossing = t
	s._previous = raw
	var cleared := maxi(0, s._gates - 1)
	s.lap = mini(laps, 1 + floori(float(cleared) / GATES))
	s.checkpoint = cleared % GATES
	var offset := wrapf(raw - float(s.checkpoint) / GATES, -0.5, 0.5)
	var fraction := clampf(offset, 0.0, 1.0 / GATES) if s._gates > 0 else 0.0
	s.progress = minf(laps, float(cleared) / GATES + fraction)
	return cleared >= laps * GATES


static func turn_around(s: Dictionary) -> void:
	# The same start plane is shared by both directions of Double Back.
	s.vx = -s.vx
	s.vz = -s.vz
	s.yaw = wrapf(s.yaw + PI, -PI, PI)
	s.spin = 0.0
	s.steer = 0.0
	s.yaw_rate = 0.0
	s.protect = maxf(s.protect, 0.85)
	s._previous = 0.0
	s.progress = float(maxi(0, s._gates - 1) / GATES)


static func reset_car(s: Dictionary, track: Dictionary, automatic := false) -> void:
	if (s.get("_reset_wait", 0.0) > 0.0 and not automatic) or s.finish_ms != 0:
		return
	var path: PackedVector2Array = track.path
	var cleared := maxi(0, s._gates - 1)
	var point := path[(cleared % GATES) * (path.size() / GATES)]
	if s._gates == 0:
		point -= (path[1] - path[0]).normalized() * 5.0
	s.x = point.x
	s.z = point.y
	var near := nearest(s, path)
	s.near = near
	s.y = _elevation(track, near)
	s._last_pos = point
	s._last_y = s.y
	s.yaw = atan2(-near.tangent.x, -near.tangent.y)
	for key in ["vx", "vz", "vy", "air", "fall", "pitch", "steer", "yaw_rate", "spin", "stun", "crash", "drifting"]:
		s[key] = 0.0
	s.offroad = false
	s.braking = false
	s.progress = float(cleared) / GATES
	s.protect = 1.25
	s.recoveries += 1
	s._victim_left = 0.0
	s.dirt = 0
	s.draft = 0
	s.roll = 0.0
	s.pit = 0
	s.tow = 0
	s.towing = 0
	s.slime = 0
	s.streak = 0
	s._drift_ticks = 0
	s._reset_wait = 2.0
	s._previous = progress(path, near)


static func _impact(s: Dictionary, power: float, spin: float, stun: float) -> void:
	s.crash = power
	s.spin = spin
	s.stun = stun
	s.protect = 0.50
	Mechanics.damage(s, power, spin)


static func _begin_fall(s: Dictionary, offset: float, dt: float) -> void:
	if s.get("_victim_left", 0.0) > 0.00001:
		s.victims = int(s.get("victims", 0)) + 1
		s._victim_left = 0.0
	s.air = maxf(s.air, dt)
	s.fall = dt
	s.offroad = false
	s.crash = 1.0
	s.spin = -7.5 if offset < -0.01 else 7.5
	s.vy = minf(2.5, s.vy)


# A near miss can cross the bank and drop below it in one tick. Check the
# wheel height at the crossing before letting the car land on the deck.
static func _hit_bank(
	s: Dictionary, point: Vector2, normal: Vector2, height: float, offset: float, dt: float
) -> bool:
	var pos := Vector2(s.x, s.z)
	var last: Vector2 = s._last_pos
	var before := (last - point).dot(normal)
	var after := (pos - point).dot(normal)
	if before >= 0.0 or after < 0.0 or lerpf(s._last_y, s.y, -before / (after - before)) >= height:
		return false
	if s.fall == 0.0:
		_begin_fall(s, offset, dt)
	# A short jump bounces off the cliff face into the gap.
	var velocity := Vector2(s.vx, s.vz)
	pos -= normal * (1.25 * after)
	velocity -= normal * (1.25 * velocity.dot(normal))
	s.x = pos.x
	s.z = pos.y
	s.vx = velocity.x
	s.vz = velocity.y
	return true


# The weakest launch stays above the landing for about a second. Give
# short approaches one push at the lip, leaving faster runs unchanged.
static func ramp_target(span: float) -> float:
	return span + 0.4


static func ramp_boost_limit(mass: float) -> float:
	return 1.5 + 3.0 * clampf(mass - 1.0, 0.0, 0.4)


static func jump_kmh(target: float, mass: float) -> int:
	# Even the strongest boost only applies after a valid takeoff.
	return ceili(maxf(MIN_TAKEOFF, target - ramp_boost_limit(mass)) * 3.6)


# Subtract the original coordinates before converting to float32. Rounding
# distant endpoints first skews the bank normal and the rebound velocity.
static func _ramp_tangent(points: Array, index: int) -> Vector2:
	var a: Array = points[index]
	var b: Array = points[(index + 1) % points.size()]
	return Vector2(b[0] - a[0], b[2] - a[2]).normalized()


# Keep the path for guidance across a gap, but ignore all the intermediate
# heights. The missing road spans both grass shoulders as well.
static func _ramp_contact(
	s: Dictionary, track: Dictionary, near: Dictionary, along: float, dt: float
) -> bool:
	var path: PackedVector2Array = track.path
	var heights: PackedFloat32Array = track.heights
	var ramps: Array = track.get("ramps", [])
	var landings: Array = track.get("landings", [])
	for index in ramps.size():
		var lip := int(ramps[index])
		var bank := lip if landings.is_empty() else int(landings[index])
		if near.segment < lip - 1 or near.segment > bank:
			continue
		var pos := Vector2(s.x, s.z)
		var last: Vector2 = s._last_pos
		var tangent := _ramp_tangent(track.points, lip)
		var before := (last - path[lip]).dot(tangent)
		var after := (pos - path[lip]).dot(tangent)
		if (
			s.air == 0.0 and along >= MIN_TAKEOFF and absf(near.offset) <= track.half_width * Rules.lane_ratio(s)
			and before <= 0.0 and after >= 0.0 and after > before
		):
			if bank != lip:
				var span := path[lip].distance_to(path[bank])
				var boost := clampf(ramp_target(span) - along, 0.0, ramp_boost_limit(s.mass))
				s.vx += tangent.x * boost
				s.vz += tangent.y * boost
				along += boost
			s.air = dt
			s.y = heights[lip]
			s.vy = 10.2 if track.get("two_way", false) else clampf(along * 0.28, 5.5, 9.0)
			s.offroad = false
			s.pitch = atan2(s.vy, along)
			return true
		if bank == lip:
			continue
		var normal := _ramp_tangent(track.points, bank)
		if s.air > 0.0 and absf(near.offset) <= track.half_width + SHOULDER:
			if _hit_bank(s, path[bank], normal, heights[bank], near.offset, dt):
				return true
			if _hit_bank(s, path[lip], -tangent, heights[lip], near.offset, dt):
				return true
		if after < 0.0 or (pos - path[bank]).dot(normal) >= 0.0:
			continue
		if s.fall == 0.0:
			if s.air == 0.0 or s.y <= heights[bank]:
				_begin_fall(s, near.offset, dt)
			else:
				s.pitch = atan2(s.vy, maxf(8.0, Vector2(s.vx, s.vz).length()))
		return true
	return false


static func _bridge(
	s: Dictionary, track: Dictionary, near: Dictionary, along: float, index: int,
	clock: float, dt: float
) -> bool:
	if clock < 0.28 or clock >= 0.72:
		return false
	var path: PackedVector2Array = track.path
	var pos := Vector2(s.x, s.z)
	var last: Vector2 = s._last_pos
	var tangent := _ramp_tangent(track.points, index)
	var after := (pos - path[index]).dot(tangent)
	var before := (last - path[index]).dot(tangent)
	if s.air == 0.0 and absf(near.offset) <= track.half_width:
		if after >= 0.0 and before <= 0.0 and after > before and along >= MIN_TAKEOFF:
			s.air = dt
			s.y = track.heights[index] + 1.0
			s.vy = 8.6
			s.offroad = false
			s.pitch = atan2(s.vy, along)
			return true
		if after < 0.0:
			var length := path[index].distance_to(path[index - 2])
			s.y = _elevation(track, near) + Roads.lift(path, index, pos)
			s.vy = along / length
			s.pitch = atan(forward(s.yaw).dot(tangent) / length)
			s.offroad = false
			return true
	if clock < 0.35 or clock >= 0.65 or after < 0.0:
		return false
	var bank := index + Roads.GAP_SPAN
	var normal := _ramp_tangent(track.points, bank)
	if s.air > 0.0 and _hit_bank(s, path[bank], normal, track.heights[bank], near.offset, dt):
		return true
	if (pos - path[bank]).dot(normal) >= 0.0:
		return false
	if s.air == 0.0 or s.y <= track.heights[bank]:
		_begin_fall(s, near.offset, dt)
	else:
		s.pitch = atan2(s.vy, maxf(8.0, Vector2(s.vx, s.vz).length()))
	return true


static func _hazard_contact(
	s: Dictionary, track: Dictionary, near: Dictionary, along: float, dt: float
) -> bool:
	for hazard in track.hazards:
		var i := int(hazard.index)
		if near.segment < i - 2 or near.segment > i + Roads.GAP_SPAN:
			continue
		var clock := Roads.clock(hazard, s._elapsed)
		if hazard.kind in ["bridge", "crumble"]:
			if _bridge(s, track, near, along, i, clock, dt):
				return true
			continue
		if s.air > 0.0 or s.protect > 0.0:
			continue
		var tangent := _ramp_tangent(track.points, i)
		if hazard.get("mirrored", false):
			tangent = -_ramp_tangent(track.points, i - 1)
		var relative := Vector2(s.x, s.z) - Vector2(track.path[i])
		var size := Rules.scale_for(s._mods, s.hits) * (TINY_SCALE if s._mods & Rules.TINY else 1.0)
		var direction := Roads.obstacle(hazard.kind, clock, tangent.dot(relative), tangent.cross(relative), size)
		if direction:
			var power := clampf(0.36 + absf(along) * 0.025, 0.36, 1.0)
			var shove := _right(tangent) * direction * (3.0 + 3.0 * power)
			s.vx = s.vx * 0.62 + shove.x
			s.vz = s.vz * 0.62 + shove.y
			_impact(s, power, -direction * 3.5 * power, 0.15 * power)
	return false


static func surface(s: Dictionary, track: Dictionary, near: Dictionary, dt: float, hazards := false) -> void:
	s._patch = Surface.DRY
	var height := _elevation(track, near)
	var i: int = near.segment
	var slope := 0.0
	if track.has("slopes"):
		slope = track.slopes[i]
	else:
		# Synthetic test and preview surfaces may not have a catalog entry.
		var path: PackedVector2Array = track.path
		var j := (i + 1) % path.size()
		slope = (track.heights[j] - track.heights[i]) / path[i].distance_to(path[j])
	var shortcut := bool(near.get("shortcut", false))
	if shortcut:
		height = near.height
		slope = 0.0
	var velocity := Vector2(s.vx, s.vz)
	var along := velocity.dot(near.tangent)
	var offset := absf(near.offset)
	if s.air > 0.0:
		s.air += dt
		var down := LOW_GRAVITY if int(s.get("_mods", 0)) & Rules.GRAVITY else GRAVITY
		if hazards and track.get("id") == "orbit" and int(s.get("_elapsed", 0)) % 720 >= 360:
			down = minf(down, 15.0)
		s.vy -= down * dt
		s.y += s.vy * dt
		if s.fall > 0.0:
			s.fall += dt
			s.pitch = wrapf(s.pitch - 5.5 * dt, -PI, PI)
	if (hazards or track.has("theme")) and not shortcut and s.fall == 0.0 and track.has("hazards") and _hazard_contact(s, track, near, along, dt):
		return
	if (not shortcut and _ramp_contact(s, track, near, along, dt)) or s.fall > 0.0:
		return
	if s.air > 0.0 and s.y > height:
		s.pitch = atan2(s.vy, maxf(8.0, velocity.length()))
		return
	# No barriers. Once the wheels lose the last strip of grass, the car
	# tumbles until the authoritative race restores its last validated gate.
	var effects := int(s.get("_mods", 0))
	if effects & Crossing.MASK and not shortcut and track.get("incident_spans", {}).has(i):
		var span: Vector2i = track.incident_spans[i]
		if Crossing.broken(span.y, s._elapsed, effects) and offset <= track.half_width:
			_begin_fall(s, near.offset, dt)
			return
		var size := (TINY_SCALE if effects & Rules.TINY else 1.0) * Rules.scale_for(effects, s.hits)
		var response := Crossing.shove(s, track, span, size)
		if response.x > 0.0:
			_impact(s, response.x, response.y, .38)
			if s.air > 0.0:
				return
	if offset > track.half_width + SHOULDER:
		_begin_fall(s, near.offset, dt)
		return
	Mechanics.repair(s, track, near, SHOULDER)
	if not shortcut and s.air == 0.0 and offset <= track.half_width and (hazards or int(s.get("_mods", 0)) & Rules.SURFACES):
		s._patch = Surface.patch(track, i, int(s.get("_mods", 0)), hazards)
	# Pull along the road even while sliding sideways or reversing. Fade
	# below walking pace so a stopped car stays put at a checkpoint.
	if not shortcut and s.air == 0.0 and track.road_accel[i] != 0.0:
		var change: float = track.road_accel[i] * minf(1.0, velocity.length() / 2.0) * dt
		s.vx += near.tangent.x * change
		s.vz += near.tangent.y * change
		along += change
	if int(s.get("_mods", 0)) & Rules.NO_BRAKES and s.air > 0.0 and s.vy < -4.0:
		# The suspension absorbs speed on hard landings after fast jumps.
		var retained := maxf(0.5, 1.0 + 0.045 * s.vy)
		s.vx *= retained
		s.vz *= retained
		along *= retained
	if int(s.get("_mods", 0)) & Rules.BOUNCY and s.air > 0.0 and s.vy - along * slope < -4.0:
		var restitution: float = Mechanics.REBOUND[int(s.get("tune", 0)) / 18]
		s.y = height
		s.air = dt
		s.vy = minf(6.0, (along * slope - s.vy) * restitution)
		s.pitch = atan2(s.vy, maxf(8.0, Vector2(s.vx, s.vz).length()))
		return
	s.air = 0.0
	s.y = height
	s.vy = along * slope
	s.pitch = atan(slope * forward(s.yaw).dot(near.tangent))
	s.offroad = s.get("pit", 0) == 0 and offset > track.half_width * Rules.lane_ratio(s)


static func collide(a: Dictionary, b: Dictionary) -> float:
	var mods := int(a.get("_mods", 0))
	var base := TINY_SCALE if mods & Rules.TINY else 1.0
	var size_a := base * Rules.scale_for(mods, a.hits)
	var size_b := base * Rules.scale_for(mods, b.hits)
	if a.fall > 0.0 or b.fall > 0.0 or a.protect > 0.5 or b.protect > 0.5 or absf(a.y - b.y) > 1.55 * maxf(size_a, size_b):
		return 0.0
	# Short wheelbases and the bus override the stock two-metre spine.
	# Scale the spine and bumper together for Tiny and Growing Cars.
	var dimensions_a: Array = a.get("_capsule", CAPSULE)
	var dimensions_b: Array = b.get("_capsule", CAPSULE)
	var bumper_a: float = dimensions_a[1] * size_a
	var bumper_b: float = dimensions_b[1] * size_b
	var spine_a: float = dimensions_a[0] * size_a - bumper_a
	var spine_b: float = dimensions_b[0] * size_b - bumper_b
	if a.get("_fridge", false) and a.drifting > 0.35:
		bumper_a += 0.55 * size_a
	if b.get("_fridge", false) and b.drifting > 0.35:
		bumper_b += 0.55 * size_b
	var delta := Vector2(b.x - a.x, b.z - a.z)
	var reach := spine_a + spine_b + bumper_a + bumper_b
	if delta.length_squared() > reach * reach:
		return 0.0
	var fa := forward(a.yaw)
	var fb := forward(b.yaw)
	var closest := delta
	for end in [-1.0, 1.0]:
		var offset: Vector2 = delta - fa * (end * spine_a)
		var candidate := offset - fb * clampf(fb.dot(offset), -spine_b, spine_b)
		if candidate.length_squared() < closest.length_squared():
			closest = candidate
		offset = delta + fb * (end * spine_b)
		candidate = offset - fa * clampf(fa.dot(offset), -spine_a, spine_a)
		if candidate.length_squared() < closest.length_squared():
			closest = candidate
	var overlap := bumper_a + bumper_b - closest.length()
	if overlap <= 0.0:
		return 0.0
	var normal := closest.normalized() if closest.length_squared() > 0.000001 else delta.normalized()
	if normal.is_zero_approx():
		normal = Vector2.RIGHT
	var share: float = b.mass / (a.mass + b.mass)
	a.x -= normal.x * overlap * share
	a.z -= normal.y * overlap * share
	b.x += normal.x * overlap * (1.0 - share)
	b.z += normal.y * overlap * (1.0 - share)
	var approach_a := Vector2(a.vx, a.vz).dot(normal)
	var approach_b := -Vector2(b.vx, b.vz).dot(normal)
	var closing := approach_a + approach_b
	if closing <= 0.0:
		return 0.0
	var hard: bool = closing >= 3.0 and a.protect <= 0.0 and b.protect <= 0.0
	var power := clampf((closing - 1.5) / 13.5, 0.18, 1.0) if hard else 0.0
	var impulse := closing * (1.17 + 0.74 * power)
	if hard and mods & Rules.BUMPER:
		impulse *= 3.0
	a.vx -= normal.x * impulse * share
	a.vz -= normal.y * impulse * share
	b.vx += normal.x * impulse * (1.0 - share)
	b.vz += normal.y * impulse * (1.0 - share)
	if hard:
		if approach_a * a.mass >= approach_b * b.mass:
			_ram(a, b, normal, power)
		else:
			_ram(b, a, -normal, power)
	if mods & Rules.BUMPER:
		for car in [a, b]:
			var speed := sqrt(car.vx * car.vx + car.vz * car.vz)
			if speed > 65.0:
				car.vx *= 65.0 / speed
				car.vz *= 65.0 / speed
	return power


static func _ram(attacker: Dictionary, victim: Dictionary, normal: Vector2, power: float) -> void:
	var side := _right(forward(victim.yaw)).dot(normal)
	var direction := -1.0 if side > 0.0 else 1.0
	var shove := clampf(attacker.mass / victim.mass, 0.65, 1.65) * power
	if int(attacker.get("_mods", 0)) & Rules.BUMPER:
		shove *= 3.0
	var kick := _right(normal) * (direction * 4.5 * shove)
	victim.vx += kick.x
	victim.vz += kick.y
	if attacker.get("_forklift", false) and forward(attacker.yaw).dot(normal) > 0.6 and victim.air == 0.0:
		victim.air = 1.0 / 60.0
		victim.vy = 4.5 + 5.0 * power
	attacker.hits += 1
	attacker.contacts = int(attacker.get("contacts", 0)) + 1
	victim.contacts = int(victim.get("contacts", 0)) + 1
	victim._victim_left = 2.5
	_impact(attacker, 0.65 * power, -direction * power, 0.045 + 0.055 * power)
	_impact(victim, power, direction * minf(8.2, 1.1 + 4.8 * shove), 0.12 + 0.22 * power)
