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
		_check(storm.visible and air.fog_depth_end < horizon, "ease in during countdown")
		weather.tick(0, STEP)
		var rain := air.fog_depth_end
		_check(sun.light_energy < brightness and rain > 100., "rain at green")
		var full := storm.multimesh.visible_instance_count
		profile.quality = 0
		weather.tick(200, STEP)
		_check(storm.multimesh.visible_instance_count < full, "low quality reduces density")
		var period := Drive.WEATHER_TICKS
		weather.tick(period, STEP)
		_check(air.fog_depth_end == rain, "smooth transition at state boundary")
		weather.tick(period + 90, STEP)
		_check(storm.visible and air.fog_depth_end < rain, "snow")
		weather.tick(period * 2 + 90, STEP)
		_check(not storm.visible and air.fog_depth_end < 90., "fog")
		var windy := period * 3 + 90
		weather.tick(windy, STEP)
		var gust: Vector4 = storm.material_override.get_shader_parameter("gust")
		_check(storm.visible and Vector2(gust.z, gust.w).is_equal_approx(Drive.wind(windy)), "wind vector")
		weather.tick(period * 4 + 90, STEP)
		_check(not storm.visible and air.fog_depth_end == horizon and sun.light_energy == brightness,
			"clear sky restores circuit lighting")
		weather.tick(period * 5 + 90, STEP)
		_check(storm.visible and air.fog_depth_end == rain, "rain returns")
		weather.free()
		await process_frame
		_check(sky.environment == base and base.fog_depth_end == horizon and sun.light_energy == brightness,
			"rematch restores original resources")
		_check(not circuit.has_node("Storm"), "no particle leaks")
	canvas.free()
	circuit.free()
	if not _failed:
		print("Weather phases, shared camera effects and circuit restoration passed")
	quit(1 if _failed else 0)
