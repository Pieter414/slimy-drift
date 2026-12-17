extends Node3D
## The simulation runs on the circuit's horizontal projection. Sample the
## surface under each car for pitch, wheel travel and the chase camera.
signal hit(id: int, power: float)
signal landed(id: int, power: float)
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
const EventStage := preload("res://client/world/event_stage.gd")
var _stage: EventStage
var _platform := false
var _twin := false
const RuleFX := preload("res://client/driving/rule_fx.gd")
const Data := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const RoadSurface := preload("res://client/driving/road_surface.gd")
const FinishRoll := preload("res://client/driving/finish_roll.gd")
const Patches := preload("res://client/driving/surface.gd")
const SurfaceEffects := preload("res://client/world/surface_effects.gd")
const RoadLight := preload("res://client/vehicles/road_light.gd")
var _lighting := RoadLight.new()
const DisasterStage := preload("res://client/world/disaster_stage.gd")
var _disasters: DisasterStage
var _patches: SurfaceEffects
var _tunnels := PackedByteArray()
var _verge := 0.
const CORNERS := [Vector2(-.86, -1.35), Vector2(.86, -1.35), Vector2(-.86, 1.35), Vector2(.86, 1.35)]
const CENTER_HEIGHT := 0.72

var vehicles := {}
var story_driver := 0
var road := {}
var layers: Dictionary[int, int] = {}
var invisible := false
var surface: RoadSurface
var size_factor := 1.0
var _motion := {}
var _track: Dictionary
var _rolls: Dictionary[int, FinishRoll] = {}
var _ghost: Vehicle
var _circuit: Circuit
var _bounces := {}
var _mods := 0
var _starting_models: Array[String] = []
var _slots := {}
var _active := {}
var _fx: RuleFX
var _save_detail := false
var _eye := Vector2.ZERO
var _detail_phase := 0


func setup(track: Dictionary, players: Array[Dictionary], circuit: Circuit, mods := 0) -> void:
	_circuit = circuit
	_track = track
	surface = RoadSurface.new(track)
	_tunnels = track.get("tunnels", PackedByteArray())
	_verge = track.half_width
	_lighting.setup(circuit)
	if mods & Rules.SURFACES or track.id in Patches.NATIVE:
		_patches = SurfaceEffects.new()
		add_child(_patches)
		_patches.build(track, mods)
	_mods = mods
	_sync_players(players)
	if mods & (Rules.SHARED_FATE | Rules.EXPLOSIVE_HORN | Rules.PADS | Rules.TOW | Rules.CARGO | Rules.SLIME | Rules.SHRINKING):
		_fx = RuleFX.new()
		add_child(_fx)
		_fx.setup(mods, players, track, circuit, surface)
	if mods & (Rules.BREAKAWAY | Rules.DIRECTOR):
		_disasters = DisasterStage.new()
		add_child(_disasters)
		_disasters.setup(track, mods, circuit)
	Profile.changed.connect(_effects)


func _sync_players(players: Array[Dictionary]) -> void:
	_starting_models.clear()
	_slots.clear()
	for p in players:
		Sound.warm_vehicle(p.car, p.get("style", 0))
		_slots[p.id] = _starting_models.size()
		_starting_models.append(p.car)
		if vehicles.has(p.id):
			continue
		var car := Vehicle.new()
		car.name = "Car%d" % p.id
		add_child(car)
		# A captain can be seat 20. Reserve layer 1 for the circuit and
		# allocate one bit per physical car, independent of seat numbering.
		var layer := 2
		while layers.find_key(layer) != null:
			layer <<= 1
		layers[p.id] = layer
		vehicles[p.id] = car
		_install(p)
		_motion[p.id] = {"velocity": Vector3.ZERO, "crash": 0.0, "recoveries": 0, "air": 0.0}


func practice_grid(players: Array[Dictionary]) -> void:
	for id in vehicles.keys():
		if not players.any(func(p): return p.id == id):
			var car: Vehicle = vehicles[id]
			remove_child(car)
			car.queue_free()
			for group in [road, _motion, _active, _bounces, _rolls, layers, vehicles]:
				group.erase(id)
	_sync_players(players)


func _install(player: Dictionary) -> void:
	var car: Vehicle = vehicles[player.id]
	car.set_effects(Profile.effects, Profile.particle_level())
	car.setup(player.car, Data.PAINTS[player.paint], false, player.get("style", 0))
	if player.id == story_driver:
		# Bloop travels with the driver even after a random garage swap.
		car.tint_passenger(Color("a0f868"), Color("38dec3"))
	if _mods & Rules.MISSING_WHEEL:
		car.set_missing_wheel(true)
	_apply_quality(player.id, car)
	_active[player.id] = player.car


func set_event(id: String, track: Dictionary) -> void:
	_platform = Events.platform(id)
	_twin = id == "double"
	if id in ["", "wrong_way", "relay", "double", "journey"]:
		return
	_stage = EventStage.new()
	add_child(_stage)
	_stage.create(id, track)


func prepare_frame(frame: Dictionary, roster: Dictionary, focus_id: int) -> void:
	if _disasters:
		_disasters.sync(frame)
	_lighting.sync(frame, _mods, focus_id, 1 if Profile.handheld else mini(3, Profile.quality + 1))
	_save_detail = false
	if Profile.handheld and Profile.auto_resolution and (Profile.quality == 0 or Profile.mobile_scale() < .9):
		for state in frame.cars:
			if state.id == focus_id:
				_eye = Vector2(state.x, state.z)
				_save_detail = true
				_detail_phase ^= 1
				break
	invisible = Rules.invisible(int(frame.tick) - 540, _mods) and frame.phase == "racing"
	if _mods & Rules.INVISIBLE:
		for state in frame.cars:
			state._invisible = invisible
	# A custom drawbridge moves even with one test driver. Use the same
	# clock as the painted deck, including a replay or a practice rewind.
	var moving: bool = surface.authored_decks or frame.cars.size() > 1
	surface.elapsed = maxi(0, int(frame.get("render_tick", frame.tick)) - 540) if moving else -1
	if _patches:
		_patches.tick(maxi(0, int(frame.get("render_tick", frame.tick)) - 540), frame.cars.size() > 1)
		if _platform:
			_patches.hide()
	if not _mods & Rules.MUSICAL_CARS:
		return
	for state in frame.cars:
		var i := Rules.model_index(_slots[state.id], _starting_models.size(), state.lap, _mods)
		var player: Dictionary = roster[state.id]
		player.car = _starting_models[i]
		if _active[state.id] != player.car:
			_install(player)
			vehicles[state.id].reset_physics_interpolation()
		if state.id == focus_id:
			Sound.update_model(player.car)


func camera_mask(mask: int, id: int, cockpit: bool) -> int:
	# Keep the per-screen checkpoint and scenery bits. A hidden car's
	# shadows, smoke, panels and slime must vanish from that view too.
	const CAR_BITS := (1 << 11) - 2
	var own := layers.get(id, 0) as int
	var cars := own if invisible else CAR_BITS
	return (mask & ~CAR_BITS) | (cars & ~own if cockpit else cars)


func draw_links(frame: Dictionary) -> void:
	if _stage:
		_stage.sync(frame, self, _mods)
	if _fx:
		_fx.update(frame, vehicles)


func _effects() -> void:
	for id: int in vehicles:
		_apply_quality(id, vehicles[id])


func _apply_quality(id: int, car: Vehicle) -> void:
	car.set_effects(Profile.effects, Profile.particle_level())
	if _circuit:
		_circuit.apply_reflections(car._paint)
	# New emitters must share the car layer after a mid-race quality
	# change. Otherwise the driver sees their own exhaust in the mirror.
	for part in car.find_children("*", "VisualInstance3D", true, false):
		part.layers = layers[id]


func add_ghost(model: String) -> void:
	_ghost = Vehicle.new()
	_ghost.name = "PersonalBest"
	add_child(_ghost)
	_ghost.setup(model, Color.WHITE, true)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.34, 1.0, 0.83, 0.30)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for piece in _ghost.find_children("*", "GeometryInstance3D", true, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if piece.name == "ContactShadow":
			piece.hide()
		else:
			piece.material_override = mat
	_ghost.hide()


func move_ghost(pose: Dictionary, driver: Dictionary, challenge := false) -> void:
	if not _ghost:
		return
	_ghost.visible = (challenge or Profile.show_ghost) and not pose.is_empty() and Vector2(
		pose.x - driver.x, pose.z - driver.z
	).length_squared() > 2.5
	if _ghost.visible:
		_ghost.transform = _project(0, pose).scaled_local(Vector3.ONE * size_factor)


func _project(id: int, s: Dictionary, factor := 1.0) -> Transform3D:
	var hint: int = road[id].segment if id in road else -1
	var near := surface.sample(Vector2(s.x, s.z), hint, s.get("y", INF) if s.air == 0.0 else INF)
	if _platform:
		near.height = s.y
		near.slope = 0.
		near.tangent = Drive.forward(s.yaw)
	var height: float = near.height
	var slope: float = near.slope
	var normal := Vector3(-near.tangent.x * slope, 1, -near.tangent.y * slope).normalized()
	var heading := Drive.forward(s.yaw)
	var forward := Vector3(heading.x, 0, heading.y).slide(normal).normalized()
	near.grade = slope * heading.dot(near.tangent)
	road[id] = near
	var pose := Basis(forward.cross(normal), normal, -forward)
	if s.air > 0:
		# A spinning body can rotate through a complete forward somersault.
		pose = Basis.from_euler(Vector3(s.pitch, s.yaw, s.fall * 6.0))
		height = s.y
	if s.fall > 0:
		return _tumble(id, s, pose, factor)
	_bounces.erase(id)
	if s.get("roll", 0.0) != 0.0:
		# Rotate around the center of mass, not the bottoms of the tires.
		var center := Vector3(s.x, height + CENTER_HEIGHT * factor, s.z)
		pose = pose * Basis(Vector3.BACK, s.roll)
		return Transform3D(pose, center - pose.y * CENTER_HEIGHT * factor)
	return Transform3D(pose, Vector3(s.x, height + 0.022, s.z))


## Draw a single rebound without modifying the server's airborne trajectory.
## Use the center of the chassis as its pivot so an upside-down car lands on
## its roof. Once it hits, drag slows the horizontal slide.
func _tumble(id: int, s: Dictionary, pose: Basis, factor: float) -> Transform3D:
	var center := Vector3(s.x, s.y + CENTER_HEIGHT * factor, s.z)
	var bounce: Dictionary = _bounces.get(id, {})
	var age := 0.0
	if not bounce.is_empty():
		age = maxf(0.0, s.fall - bounce.time)
		if age > 0.001:
			var travel := (1.0 - exp(-4.0 * age)) / (4.0 * age)
			center.x = lerpf(bounce.point.x, center.x, travel)
			center.z = lerpf(bounce.point.z, center.z, travel)
	var hit := _circuit.valley_surface(center)
	if not hit.is_empty():
		var up: Vector3 = hit.normal
		var axes := (pose.inverse() * up).abs()
		var radius := (0.22 + axes.dot(Vector3(0.71, 0.5, 1.57))) * factor
		var floor_y: float = hit.position.y + radius / maxf(0.65, up.y)
		if bounce.is_empty() and center.y <= floor_y:
			var kick := clampf(-s.get("vy", -11.0) * 0.56, 3.5, 9.0)
			bounce = {"point": center, "time": s.fall, "speed": kick, "y": floor_y}
			_bounces[id] = bounce
		if not bounce.is_empty():
			var arc: float = bounce.y + age * (bounce.speed - 0.5 * Drive.GRAVITY * age)
			center.y = maxf(floor_y, arc)
	return Transform3D(pose, center - pose.y * CENTER_HEIGHT * factor)


func _contacts(transform_on_road: Transform3D, near: Dictionary, factor: float) -> Vector4:
	var heights := Vector4.ZERO
	if absf(near.slope) < 0.003:
		return heights
	for k in 4:
		var corner: Vector2 = CORNERS[k]
		var p := transform_on_road * Vector3(corner.x, 0, corner.y)
		# The stripes are paint. Treating each as a raised bump made the
		# suspension oscillate continuously even out on the grass.
		var h := surface.height_at(Vector2(p.x, p.z), near.segment)
		heights[k] = clampf((h + 0.022 - p.y) / factor, -0.13, 0.13)
	return heights


func cut() -> void:
	# A replay seek is a cut, never a high-speed physical displacement.
	road.clear()
	_rolls.clear()
	if _circuit and _circuit.props:
		_circuit.props.reset()
	if _patches:
		_patches.cut()
	_bounces.clear()
	if _fx:
		_fx.cut()
	if _ghost:
		_ghost.hide()
	for id in vehicles:
		_motion[id] = {"velocity": Vector3.ZERO, "crash": 0.0, "recoveries": 0, "air": 0.0}
		vehicles[id].finish_opacity = 1.
		vehicles[id].repair()
		vehicles[id].reset_physics_interpolation()


func advance_finish(frame: Dictionary, laps: int, dt: float, tape: RefCounted = null) -> void:
	if _platform:
		return
	for s in frame.cars:
		# Timeouts, eliminations and mode-specific wins away from the
		# finish line must never move a car to the start of the circuit.
		if s.finish_ms <= 0 or s.gate != 1 or s.progress < laps:
			# A shared objective can retire the whole crew after one
			# teammate already crossed. Stop that shot on the same tick.
			if not _rolls.is_empty() and _rolls.erase(s.id):
				vehicles[s.id].finish_opacity = 1.
				_motion[s.id].erase("finished")
			continue
		var id: int = s.id
		var prev: Dictionary = _motion[id]
		var age := (int(frame.time_ms) - int(s.finish_ms)) * .001
		if not prev.get("finished", false):
			prev.finished = true
			var velocity: Vector3 = prev.velocity
			var last: Vector3 = vehicles[id].position
			if tape:
				# Seek or export at any frame rate. The last sample before
				# a finish interpolates to zero, so read a little earlier.
				for earlier in tape.at(s.finish_ms - 150).cars:
					if earlier.id == id:
						velocity = Vector3(earlier.vx, earlier.vy, earlier.vz)
						break
				last = Vector3(s.x, s.y, s.z)
			elif id not in road or age > .5 or last.distance_to(Vector3(s.x, s.y, s.z)) > 9.:
				continue # A late join or resume missed this crossing.
			_rolls[id] = FinishRoll.new(_track, s, velocity, last)
		var roll := _rolls.get(id) as FinishRoll
		if roll and roll.age < FinishRoll.END:
			# Local presentation time continues when the server clock stops.
			roll.sample(age if tape else roll.age + dt)


func finish_shot(id: int) -> FinishRoll:
	var roll := _rolls.get(id) as FinishRoll
	return roll if roll and roll.age < FinishRoll.HOLD else null


func presented(state: Dictionary) -> Dictionary:
	return _rolls[state.id].pose if state.id in _rolls else state


func move_car(s: Dictionary, dt: float, is_local := true) -> void:
	var car: Vehicle = vehicles[s.id]
	# Let drivers behind see the crossing, then clear the road. A selected
	# replay subject or a driver waiting on reconnects stays in view.
	if s.id in _rolls:
		var roll := _rolls[s.id]
		s = roll.pose
		car.finish_opacity = 1. if is_local else 1. - smoothstep(FinishRoll.HOLD, FinishRoll.END, roll.age)
		car.visible = car.finish_opacity > 0.
	else:
		car.visible = is_local or s.finish_ms == 0
	if not car.visible:
		return
	var prev: Dictionary = _motion[s.id]
	var first: bool = s.id not in road
	var bounced := _bounces.has(s.id)
	var factor := size_factor * Rules.scale_for(_mods, int(s.get("hits", 0)))
	var pose := _project(s.id, s, factor)
	var near: Dictionary = road[s.id]
	s._tunnel = not _platform and not _tunnels.is_empty() and _tunnels[near.segment] != 0 and not near.get("shortcut", false) and s.fall == 0.
	s._surface = _patches.sample(near) if _patches and s.air == 0. else Patches.DRY
	if _patches:
		var speed := Vector2(s.vx, s.vz).length()
		var marks := int(s._surface) if Profile.effects and not invisible and not first and s.recoveries == prev.recoveries else 0
		_patches.trail(s.id, layers[s.id], marks, pose, speed, dt)
		if s._surface:
			pose.origin.y += _patches.displace(near, s._surface, Data.cars[_active[s.id]].mass, speed)
	car.transform = pose.scaled_local(Vector3.ONE * factor)
	# On phones keep every rival, tag, contact cue, root transform and
	# camera at full rate. Far away we can skip four road queries and
	# stagger the small suspension, tyre and slime animations.
	var distant := _save_detail and not is_local and _eye.distance_squared_to(Vector2(s.x, s.z)) > 52.0 * 52.0
	if not bounced and s.id in _bounces:
		var strength: float = _bounces[s.id].speed / 9.0
		car.crash(strength)
		landed.emit(s.id, strength)
	var reset: bool = first or s.recoveries != prev.recoveries
	var serviced: bool = s.get("pit", 0) == 120 and int(prev.get("pit", 0)) < 120
	if serviced:
		car.repair()
	prev.pit = s.get("pit", 0)
	if reset:
		if not first:
			car.repair()
		car.reset_physics_interpolation()
	var velocity := Vector3(s.vx, s.vy, s.vz)
	if Profile.effects and _circuit and _circuit.props:
		# Off the asphalt, a hard swipe can clip a verge marker before the
		# center of the chassis has tipped over the edge. No collision wall.
		var swipe := not _platform and absf(near.offset) >= _verge and velocity.length_squared() > 81.
		if s.fall > 0 or swipe:
			_circuit.props.knock(car.position + car.basis.y * CENTER_HEIGHT * factor, velocity, s.fall > 0.)
	var local := pose.basis.inverse() * velocity
	var change: Vector3 = pose.basis.inverse() * (velocity - prev.velocity)
	var acceleration := clampf(-change.z / (dt * 18.0), -1, 1)
	if s.crash > prev.crash + 0.08:
		car.crash(s.crash, change)
		hit.emit(s.id, s.crash)
	if s.air > 0:
		car.set_airborne(maxf(0.08, absf(s.y - road[s.id].height)))
	else:
		car.set_airborne(0.0)
		car.set_wheel_heights(Vector4.ZERO if distant or s._surface else _contacts(car.transform, road[s.id], factor))
		if prev.air > 0.05 and not reset:
			var power := clampf((s.vy - prev.velocity.y) / 12.0, 0.25, 1.0)
			car.landing(power)
			landed.emit(s.id, power)
	car.surroundings(_lighting, s, dt, not invisible)
	car.set_condition(s, not reset)
	if _twin:
		car.rear_steering = (int(s.get("job", 10)) - 10) * .1
	if distant and not reset and (int(s.id) & 1) == _detail_phase:
		prev.detail_dt = dt
	else:
		var elapsed := dt if reset else dt + float(prev.get("detail_dt", 0.0))
		prev.detail_dt = 0.0
		car.animate(elapsed, -local.z, s.steer, signf(local.x) * s.drifting, acceleration, s.braking, local.x)
	prev.velocity = velocity
	prev.crash = s.crash
	prev.recoveries = s.recoveries
	prev.air = s.air
