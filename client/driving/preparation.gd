extends Node3D
## Draw the grid behind the loader before the solo clock or online Ready.
## Each group gets a separate render so first-use shader work is spread out.
const Circuit := preload("res://client/world/circuit.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const RoadLight := preload("res://client/vehicles/road_light.gd")
const Surface := preload("res://client/driving/surface.gd")
const SPRAY := preload("res://client/world/spray.gdshader")
const Data := preload("res://client/game/catalog.gd")
const GridCache := preload("res://client/driving/grid_cache.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Weather := preload("res://client/world/weather.gd")
const Rules := preload("res://client/game/rules.gd")
const MESH_BUDGET_US := 5000

signal loaded
signal progress(label: String, fraction: float)

var track_id := ""
var complete := false
var reverse := false
var two_way := false
var mods := 0
var cache: GridCache
var warm_models: Array = []
var _circuit: Circuit


func prepare(id: String, model: String, paint: int, backwards := false, style := 0, paired := false) -> void:
	track_id = id
	reverse = backwards
	two_way = paired
	var track := Data.two_way(id, reverse) if paired else Data.route(id, reverse)
	# Present the loading state even when a procedural fallback is needed.
	await get_tree().process_frame
	await get_tree().process_frame
	var started := Time.get_ticks_msec()
	var prepared: PackedScene
	if cache:
		var path := GridCache.path_for(id, reverse, paired)
		progress.emit("Opening the course", .08)
		while cache.pending(path):
			await get_tree().process_frame
		prepared = cache.take(path)
	_circuit = Circuit.new()
	add_child(_circuit)
	await _circuit.build_loading(track, Profile.quality, prepared, progress.emit)
	prepared = null
	_circuit.set_quality(Profile.quality, Profile.render_level(Profile.shadows),
		Profile.reflection_level(), Profile.particle_level())
	var built := Time.get_ticks_msec()
	var groups := _group_scenery()
	var spawn_y: float = track.heights[0]
	progress.emit("Painting the sky", 0.2)
	await get_tree().process_frame
	var camera := Camera3D.new()
	Profile.Pipeline.camera(camera, Profile)
	add_child(camera)
	var sign_z := -1.0 if reverse else 1.0
	camera.position = Vector3(0.0, spawn_y + 4.0, 12.0 * sign_z)
	camera.rotation.y = PI if reverse else 0.0
	camera.rotation.x = -0.23
	camera.current = true
	for i in groups.size():
		# Yield after changing the status and again after the first draw.
		var label: String = ["Building the hills", "Icing the road", "Planting the scenery", "Lighting the rings"][i]
		progress.emit(label, 0.29 + i * 0.09)
		await get_tree().process_frame
		for piece: GeometryInstance3D in groups[i]:
			piece.show()
		await get_tree().process_frame

	# An open grid still has to admit a final new driver up to Ready.
	# Offline and replay rosters can skip the rest of the garage.
	var models := Data.cars.keys() if warm_models.is_empty() else warm_models
	if not warm_models.is_empty():
		Vehicle.release_except(warm_models)
	var cars := models.filter(func(id): return not Vehicle.mesh_ready(id))
	var slice := Time.get_ticks_usec()
	for i in cars.size():
		Vehicle.prepare_meshes(cars[i])
		if Time.get_ticks_usec() - slice >= MESH_BUDGET_US:
			progress.emit("Fitting the wheels", 0.57 + 0.14 * (i + 1) / cars.size())
			await get_tree().process_frame
			slice = Time.get_ticks_usec()
	var vehicle := Vehicle.new()
	add_child(vehicle)
	vehicle.set_effects(Profile.effects, Profile.particle_level())
	vehicle.setup(model, Data.PAINTS[paint], false, style)
	_circuit.apply_reflections(vehicle._paint)
	vehicle.rotation.y = camera.rotation.y
	vehicle.position = Vector3(0, spawn_y, 5 * sign_z)
	progress.emit("Waking the co-driver", 0.75)
	await get_tree().process_frame
	if Profile.effects:
		progress.emit("Testing the tires", 0.81)
		await get_tree().process_frame
		for i in 3:
			vehicle.position.z -= 0.35 * sign_z
			vehicle.animate(1.0 / 60.0, 18, 0.3, 1, 0, true)
		await get_tree().process_frame
		vehicle.crash(0.7)
	await _warm_driving(camera, track, vehicle)
	progress.emit("Drawing the starting grid", 0.86)
	await get_tree().process_frame
	await get_tree().process_frame
	await _warm_flyover(camera, track)
	camera.free()
	vehicle.free()
	hide()
	complete = true
	if OS.is_debug_build():
		print("Grid loaded in %d ms (track %d ms)" % [Time.get_ticks_msec() - started, built - started])
	loaded.emit()


## Draw only the effects this circuit can use, while the loader still
## covers them. WebGL links each light and render-target variant on demand.
func _warm_driving(camera: Camera3D, track: Dictionary, vehicle: Vehicle) -> void:
	var burst: Node3D
	var sky := RoadLight.new()
	var state := {"id": 1, "vx": 0., "vz": 18., "braking": true}
	if Profile.effects and Profile.particle_level() > 0:
		progress.emit("Checking the roadside", .83)
		await get_tree().process_frame
		# Brake lights and indicators use the same glow even in daylight.
		vehicle.surroundings(sky, state, 1. / 60., true)
		if _circuit.props:
			burst = _circuit.props.preview_fragments(vehicle.position)
		if OS.has_feature("web") and (mods & Rules.SURFACES or track.id in Surface.NATIVE):
			# Only a shader draw is needed. The temporary grid car owns it.
			var spray := MeshInstance3D.new()
			var paint := ShaderMaterial.new()
			paint.shader = SPRAY
			spray.mesh = BoxMesh.new()
			spray.material_override = paint
			spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vehicle.add_child(spray)
		await get_tree().process_frame
	if Profile.mirror and OS.has_feature("web"):
		progress.emit("Adjusting the mirror", .84)
		await get_tree().process_frame
		await _warm_mirror(camera)

	# Headlights only spill onto the road in tunnels, mist, rain and darkness.
	sky.setup(_circuit)
	sky.sync({"tick": 0}, mods, 1, 1)
	var tunnels: PackedByteArray = track.get("tunnels", PackedByteArray())
	var dark: bool = sky.night or tunnels.has(1) or track.get("timeline", 0) != 0
	if dark or mods & (Rules.WEATHER | Rules.FOG | Rules.DIRECTOR):
		progress.emit("Testing headlights", .85)
		await get_tree().process_frame
		sky.night = true
		vehicle.surroundings(sky, state, 1. / 60., true)
		await get_tree().process_frame
	if burst:
		burst.hide()


## The mirror uses a separate tone-mapping pass. A one-frame thumbnail
## exercises the real road and car shaders without allocating a full mirror.
func _warm_mirror(camera: Camera3D) -> void:
	var mirror := SubViewport.new()
	mirror.set_disable_input(true)
	mirror.size = Vector2i(72, 20)
	mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(mirror)
	var lens := Camera3D.new()
	mirror.add_child(lens)
	lens.global_transform = camera.global_transform
	lens.current = true
	await get_tree().process_frame
	mirror.free()


func _warm_flyover(camera: Camera3D, track: Dictionary) -> void:
	# The grid camera culls most of the level. The first aerial draw and
	# weather shaders can otherwise stall a cold phone after it sends Ready.
	progress.emit("Checking the flyover", 0.90)
	Vistas.configure_lens(camera)
	for shot in Vistas.shots(track.id, reverse, track):
		Vistas.aim(camera, shot)
		camera.reset_physics_interpolation()
		await get_tree().process_frame
	if track.get("timeline", 0) or mods & (Rules.WEATHER | Rules.FOG | Rules.NIGHT | Rules.DIRECTOR):
		progress.emit("Checking the forecast", 0.93)
		var preview := Weather.new()
		add_child(preview)
		preview.setup(_circuit, mods)
		# Exercise both the clear sky and the first visible precipitation.
		await get_tree().process_frame
		if track.get("timeline", 0) or mods & Rules.WEATHER:
			preview.tick(1, 0.0)
			await get_tree().process_frame
		preview.free()
		# Let the temporary emitter leave the tree before the race adds its own.
		await get_tree().process_frame


func _group_scenery() -> Array:
	var groups := [[], [], [], []]
	for piece: GeometryInstance3D in _circuit.find_children("*", "GeometryInstance3D", true, false):
		if not piece.is_visible_in_tree():
			continue
		var index := 0
		if piece is MultiMeshInstance3D:
			index = 2
		elif piece is Label3D or piece.name == &"CheckpointRings":
			index = 3
		elif piece.name in [&"Surface", &"Lagoon"]:
			index = 1
		piece.hide()
		groups[index].append(piece)
	return groups


func take_track() -> Circuit:
	if not complete:
		return null
	var result := _circuit
	remove_child(result)
	_circuit = null
	return result
