extends SceneTree
## godot --headless --path . --script res://tests/weather.gd

const Circuit := preload("res://client/world/circuit.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const STEP := 1. / 60.
var _failed := false


func _initialize() -> void:
	create_timer(20.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error("Weather failed at " + reason)
		_failed = true


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	var circuit := Circuit.new()
	root.add_child(circuit)
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	for id in ["tide", "aurora"]:
		profile.quality = 2
		circuit.build(Data.route(id), 2)
		var sky: WorldEnvironment = circuit.get_node("Scenery/Sky")
		var sun: DirectionalLight3D = circuit.get_node("Scenery/KeyLight")
		var surface: MeshInstance3D = circuit.get_node("Scenery/Surface")
		var pavement := surface.get_active_material(0)
		var base := sky.environment
		var brightness := sun.light_energy
		var horizon := base.fog_depth_end
		var weather := load("res://client/world/weather.gd").new() as Control
		canvas.add_child(weather)
		weather.setup(circuit)
		var storm: MultiMeshInstance3D = circuit.get_node("Storm")
		var air := sky.environment
		_check(base != air and not storm.visible, "isolate baked material during flyover")
		_check(weather.mouse_filter == Control.MOUSE_FILTER_IGNORE, "touch pass-through")
		weather.tick(-110, STEP)
		_check(not storm.visible and air.fog_depth_end == horizon, "clear countdown")
		weather.tick(0, STEP)
		_check(not storm.visible and sun.light_energy == brightness, "clear start")
		var fade := Drive.TRANSITION_TICKS
		weather.tick(fade / 2, STEP)
		var road: ShaderMaterial = surface.get_active_material(0)
		_check(road != pavement and road.get_shader_parameter("precipitation") == Vector2(.5, 0.),
			"local road glint follows grip")
		var halfway := air.fog_depth_end
		weather.tick(fade, STEP)
		var rain := air.fog_depth_end
		_check(sun.light_energy < brightness and rain > 100. and halfway == (horizon + rain) * .5, "rain")
		var full := storm.multimesh.visible_instance_count
		profile.particles = 1
		weather.tick(fade, STEP)
		_check(not storm.visible and storm.multimesh.visible_instance_count == 0,
			"turn off particles without a change in weather")
		_check(air.fog_depth_end == rain and road.get_shader_parameter("precipitation") == Vector2.RIGHT,
			"disabling particles preserves visibility and wet asphalt")
		profile.particles = 3
		profile.quality = 0
		weather.tick(fade, STEP)
		_check(storm.visible and storm.multimesh.visible_instance_count == full, "weather override high")
		circuit.set_quality(0, 2, 0, 3)
		_check(road.get_shader_parameter("reflection_quality") == 0 and
			pavement.get_shader_parameter("reflection_quality") == 0, "active and resting reflection override")
		circuit.set_quality(0, 2, 2, 3)
		_check(road.get_shader_parameter("reflection_quality") == 2 and
			pavement.get_shader_parameter("reflection_quality") == 2, "restore reflections during weather")
		profile.particles = 0
		profile.quality = 0
		weather.tick(fade + 200, STEP)
		_check(storm.multimesh.visible_instance_count < full, "low quality reduces density")
		var period := Drive.WEATHER_TICKS
		weather.tick(period, STEP)
		_check(air.fog_depth_end == rain, "smooth transition at state boundary")
		weather.tick(period + fade, STEP)
		_check(storm.visible and air.fog_depth_end < rain and road.get_shader_parameter("precipitation") == Vector2(0, 1), "snow")
		weather.tick(period * 2 + fade, STEP)
		_check(not storm.visible and air.fog_depth_end < 90., "fog")
		var windy := period * 3 + fade
		weather.tick(windy, STEP)
		var gust: Vector4 = storm.material_override.get_shader_parameter("gust")
		_check(storm.visible and Vector2(gust.z, gust.w).is_equal_approx(Drive.wind(windy)), "wind vector")
		weather.tick(period * 4 + fade, STEP)
		_check(not storm.visible and air.fog_depth_end == horizon and sun.light_energy == brightness,
			"clear sky restores circuit lighting")
		weather.tick(period * 5 + fade, STEP)
		_check(storm.visible and air.fog_depth_end == rain, "rain returns")
		weather.tick(windy, STEP)
		_check(storm.material_override.get_shader_parameter("gust") == gust, "deterministic replay wind")
		weather.free()
		await process_frame
		_check(sky.environment == base and base.fog_depth_end == horizon and sun.light_energy == brightness,
			"rematch restores original resources")
		_check(not circuit.has_node("Storm"), "no particle leaks")
		_check(surface.get_active_material(0) == pavement, "rematch restores original asphalt")
	for id in ["sakura", "fuji", "caldera"]:
		circuit.build(Data.route(id), 2)
		var emitter: MultiMeshInstance3D = circuit._view._ambient
		_check(is_instance_valid(emitter), id + " ambient emitter")
		if not emitter:
			continue
		circuit.set_quality(2, 0, 0, 0)
		_check(not emitter.visible and emitter.multimesh.visible_instance_count == 0, id + " ambient off")
		circuit.set_quality(0, 0, 0, 1)
		_check(emitter.is_visible_in_tree() and emitter.multimesh.visible_instance_count > 0 and
			emitter.multimesh.visible_instance_count < emitter.multimesh.instance_count, id + " sparse")
		circuit.set_quality(0, 0, 0, 3)
		_check(emitter.is_visible_in_tree() and emitter.multimesh.visible_instance_count ==
			emitter.multimesh.instance_count, id + " dense")
	canvas.free()
	circuit.free()
	await _warmup()
	if not _failed:
		print("Weather phases, shared camera effects and circuit restoration passed")
	quit(1 if _failed else 0)


func _warmup() -> void:
	var preparation := load("res://client/driving/preparation.gd")
	var rules := load("res://client/game/rules.gd")
	var profile := root.get_node("Profile")
	profile.particles = 3
	for cancel in [true, false]:
		var stage: Node3D = preparation.new()
		root.add_child(stage)
		stage.mods = rules.WEATHER
		stage.prepare("dino", "grt", 0, true)
		var original: Material
		var overview := false
		var rain := false
		while not stage.complete:
			await process_frame
			var camera := root.get_camera_3d()
			if not camera or not stage.is_ancestor_of(camera):
				continue
			if not original:
				original = stage._circuit.get_node("Scenery/Surface").get_active_material(0)
			if camera.far == 1600. and camera.fov == 65.:
				overview = true
			var storm: MultiMeshInstance3D = stage._circuit.get_node_or_null("Storm")
			if storm and storm.is_visible_in_tree():
				rain = true
				if cancel:
					break
		_check(overview and rain, "overview and rain drew behind the loader")
		if cancel:
			_check(not stage.complete, "cancellation before Ready")
			var emitter: WeakRef = weakref(stage._circuit.get_node("Storm"))
			stage.queue_free()
			await process_frame
			_check(not emitter.get_ref(), "cancel frees the temporary emitter")
		else:
			var course: Node3D = stage.take_track()
			_check(not course.has_node("Storm"), "no leftover emitter when Ready")
			var surface: MeshInstance3D = course.get_node("Scenery/Surface")
			_check(original != null and surface.get_active_material(0) == original,
				"staged asphalt restored before Ready")
			course.free()
			stage.free()
