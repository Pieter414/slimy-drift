extends SceneTree
## Exercise the actual background reader, cancellation and handheld render
## paths without changing a player's saved settings or relying on wall FPS.
const Cache := preload("res://client/driving/grid_cache.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Scaler := preload("res://client/game/resolution_scaler.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
var _profile: Node
var _errors := PackedStringArray()


func _initialize() -> void:
	create_timer(45.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(value: bool, why: String) -> void:
	if not value:
		_errors.append(why)


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.handheld = true
	_profile.quality = 0
	_profile.resolution = 1
	_profile.auto_resolution = true
	_profile.apply_graphics()
	_scaling()
	_mirror()
	_fleet()
	_memory_pressure()
	await _background()
	await _cancel_generation()
	for error in _errors:
		push_error(error)
	if _errors.is_empty():
		print("Background grid, cancellation, handheld resolution, full-rate mirror and rival visibility passed")
	quit(0 if _errors.is_empty() else 1)


func _scaling() -> void:
	var scaler := Scaler.new()
	scaler.reset(.80, 60, true)
	for i in 14:
		scaler.sample(1. / 27.)
	scaler.sample(1.)
	_check(scaler.scale == .8, "Handheld one-off stall altered resolution")
	for i in 29:
		scaler.sample(1. / 27.)
	_check(is_equal_approx(scaler.scale, .65), "Severe sustained pressure was ignored")
	for i in 241:
		scaler.sample(1. / 60.)
	_check(is_equal_approx(scaler.scale, .65), "Transient headroom caused resolution churn")
	for i in 120:
		scaler.sample(1. / 60.)
	_check(is_equal_approx(scaler.scale, .70), "Handheld resolution did not recover gradually")
	scaler.reset(.8, 60, true)
	for i in 72:
		scaler.sample(1. / 30. if i % 3 == 0 else 1. / 120.)
	_check(is_equal_approx(scaler.scale, .70), "Unsteady 60 fps average hid persistent missed frames")


func _memory_pressure() -> void:
	var cache := Cache.new()
	cache.compact = true
	root.add_child(cache)
	_check(cache._models.size() <= 4, "Pocket garage loaded all stock meshes at idle")
	var car := Vehicle.new()
	root.add_child(car)
	car.setup("grt", Color.BLUE)
	Vehicle.prepare_meshes("bison")
	Vehicle.release_except(["grt"])
	_check(not Vehicle.mesh_ready("bison") and Vehicle.mesh_ready("grt"), "Unused car retained")
	cache.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
	_check(not Vehicle.mesh_ready("grt") and car._body.mesh != null, "Pressure lost active vehicle or did not trim cache")
	_check(cache._pressure, "Idle requests continued after low-memory warning")
	car.animate(1. / 60., 18., .1, 0., 0., false)
	car.free()
	cache.free()


func _mirror() -> void:
	var mirror: SubViewport = load("res://client/driving/rear_mirror.gd").new()
	var camera := Camera3D.new()
	camera.name = "Lens"
	mirror.add_child(camera)
	root.add_child(mirror)
	mirror.follow({"yaw": 0., "recoveries": 0}, Vector3.ZERO, 0., 1. / 60., 2)
	_profile._scaler.scale = .50
	_profile._apply_scale()
	_check(mirror.size.x < 288 and mirror.size.x * 5 == mirror.size.y * 18, "Mobile mirror budget or aspect")
	_check(mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Reduced mirror refresh rate")
	_profile.mirror_quality = 3
	mirror.configure()
	_check(mirror.size == Vector2i(576, 160), "Manual mirror tier was overridden")
	_profile.mirror_quality = 0
	_profile.auto_resolution = false
	_profile.apply_graphics()
	_check(mirror.size == Vector2i(288, 80), "Turning Auto off kept a low mirror size")
	_profile.auto_resolution = true
	mirror.free()


func _fleet() -> void:
	var track := Data.route("tide")
	var fleet: Node3D = load("res://client/driving/fleet.gd").new()
	var circuit := Circuit.new()
	root.add_child(fleet)
	var players: Array[Dictionary] = [{"id": 1, "car": "grt", "paint": 0}, {"id": 2, "car": "bison", "paint": 1}]
	fleet.setup(track, players, circuit)
	var a := Drive.spawn(track.path[0], 0.)
	var b := Drive.spawn(track.path[0], 0.)
	a.id = 1
	b.id = 2
	var frame := {"cars": [a, b], "phase": "racing", "tick": 600}
	var distant := Vector2.ZERO
	for point: Vector2 in track.path:
		if point.distance_to(track.path[0]) > 60.:
			distant = point
			break
	b.z = distant.y
	for i in 4:
		b.x = distant.x + i * .1
		fleet.prepare_frame(frame, {}, 1)
		fleet.move_car(b, 1. / 60., false)
		var car: Node3D = fleet.vehicles[2]
		_check(car.visible and is_equal_approx(car.position.x, float(b.x)), "Far car transform missed an update")
	_check(fleet._motion[2].detail_dt > 0., "Distant detail ran every tick")
	b.x = a.x
	b.z = a.z + 4.
	fleet.prepare_frame(frame, {}, 1)
	fleet.move_car(b, 1. / 60., false)
	_check(fleet._motion[2].detail_dt == 0., "Approaching rival remained in distant detail")
	fleet.free()
	circuit.free()


func _background() -> void:
	var cache := Cache.new()
	root.add_child(cache)
	var path := Cache.path_for("tide", false, false)
	var reverse := Cache.path_for("tide", true, false)
	_check(path != reverse and not path.is_empty(), "Reverse bake path")
	_check(Cache.path_for("tide", false, true).is_empty() and Cache.path_for("SD6custom", false, false).is_empty(),
		"Unbaked routes used stock geometry")
	cache.candidate = func(): return path
	cache._process(.01)
	_check(cache._loading.is_empty() and cache._completed.is_empty(), "Selection debounce")
	# Make a car eligible on the same frame that starts reading the course.
	cache._pause_meshes = 0.
	for i in 50:
		cache._process(.01)
		if not cache._loading.is_empty():
			break
	if ResourceLoader.exists(path) and not OS.has_feature("web"):
		_check(cache._loading == path, "Menu did not request the selected course")
		_check(cache._next_car == 0, "Car meshes started while the course was loading")
		_check(cache.pending("") or cache._loading.is_empty(), "Procedural grid bypassed an active course load")
	cache.candidate = Callable()
	# Select a different direction while the first asynchronous request
	# may still be running. Only the requested direction can be taken.
	while cache.pending(reverse):
		await process_frame
	_check(cache.take(path) == null, "Cancelled course leaked into the new grid")
	cache.candidate = func(): return reverse
	for i in 50:
		cache._process(.01)
	_check(cache._next_car > 0 and Vehicle.mesh_ready(cache._models[0]), "Menu did not warm the stock garage")
	var result := cache.take(reverse)
	if ResourceLoader.exists(reverse) and not OS.has_feature("web"):
		_check(result != null, "The native preload did not transfer its PackedScene")
		if result:
			var view := result.instantiate()
			_check(view.has_runtime_handles(), "Native preload lost runtime handles")
			view.free()
	_check(cache.take(reverse) == null, "Packed scene handed out twice")
	cache.free()


func _cancel_generation() -> void:
	var course := Circuit.new()
	root.add_child(course)
	var phases := PackedStringArray()
	course.build_loading(Data.two_way("tide"), 0, null, func(label, _p): phases.append(label))
	var draft: WeakRef = weakref(course._draft)
	await process_frame
	_check(phases.size() >= 2 and course._view == null, "Two-way geometry blocked the loading screen")
	course.free()
	await process_frame
	_check(draft.get_ref() == null, "Cancelling left an orphaned procedural course")
