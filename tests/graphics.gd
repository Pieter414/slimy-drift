extends SceneTree
## Run with --headless for CI, or with a graphical driver to exercise
## Forward+ capability checks in addition to the Compatibility path.
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Finish := preload("res://client/world/surface_finish.gd")
const Lighting := preload("res://client/render/lighting.gd")
const Pipeline := preload("res://client/render/pipeline.gd")
const Archive := preload("res://client/game/archive.gd")
var _profile: Node
var _errors := 0


func _initialize() -> void:
	create_timer(90.).timeout.connect(func(): quit(1))
	_test.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		push_error("Graphics: " + message)
		_errors += 1


func _test() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.graphics_style = 0
	_profile.advanced_renderer = true
	_profile.bloom = true
	_profile.reduced_motion = false
	_profile.temporal_aa = true
	_profile.motion_blur = true
	_profile.quality = 2
	_profile.reflections = 0
	_profile.apply_graphics()
	await _settings()
	_showroom()
	_vehicles()
	await _tracks()
	_profile.graphics_style = 0
	_profile.quality = 2
	_profile.apply_graphics()
	_check(not root.use_taa and root.msaa_3d == Viewport.MSAA_4X, "restore multisampling")
	print("Graphics styles, controls, weather, camera and materials on %d circuits and %d vehicles, %d failures" % [
		Data.tracks.size(), Data.cars.size(), _errors])
	quit(1 if _errors else 0)


func _settings() -> void:
	_check(_profile.defaults.graphics_style == 0, "new and upgraded profiles start on Default")
	_check(_profile.reflection_level(0) == 0, "unchanged Default on phones")
	var panel: Control = load("res://client/ui/settings.tscn").instantiate()
	panel.allow_restore = false
	root.add_child(panel)
	await process_frame
	var choice := panel.find_child("graphics_style", true, false)
	var bloom := panel.find_child("bloom", true, false) as Button
	_check(choice.get_node("Default").button_pressed and not bloom.is_visible_in_tree(), "original style and scoped switches")
	choice.get_node("Realistic").pressed.emit()
	var lens := Camera3D.new()
	root.add_child(lens)
	Pipeline.camera(lens, _profile)
	_check(_profile.realistic() and choice.get_node("Realistic").button_pressed and bloom.is_visible_in_tree(), "choose realistic")
	_check(not panel.find_child("Renderer", true, false).get_node("Restart").visible, "no restart during gameplay")
	_check(root.use_taa == Pipeline.forward() and (lens.compositor != null) == Pipeline.forward(), "renderer capability guards")
	_check(not root.use_taa or root.msaa_3d == Viewport.MSAA_DISABLED, "no double AA")
	_check(_profile.reflection_level(0) == 1, "sky reflections on low Realistic")
	_profile.reflections = 1
	_check(_profile.reflection_level() == 0, "explicit reflections Off beats style and quality")
	_profile.reflections = 0
	bloom.pressed.emit()
	_check(not _profile.bloom, "bloom independent")
	_profile.reduced_motion = true
	Pipeline.camera(lens, _profile)
	_check(lens.compositor == null, "reduced motion cancels blur")
	_profile.reduced_motion = false
	if Pipeline.desktop():
		var toggle := panel.find_child("advanced_renderer", true, false) as Button
		toggle.pressed.emit()
		Pipeline.camera(lens, _profile)
		_check(choice.get_node("Realistic/Preview").texture == choice.COMPATIBILITY, "preview for the selected renderer")
		_check(not root.use_taa and not lens.compositor, "disabling advanced effects takes effect before restart")
		_check(not panel.find_child("temporal_aa", true, false).is_visible_in_tree(), "no unsupported options")
		var path := "user://renderer-test-%d.cfg" % OS.get_process_id()
		var config := ConfigFile.new()
		_check(Pipeline.save_renderer(true, path) == OK and config.load(path) == OK
			and config.get_value("rendering", "renderer/rendering_method", "") == "forward_plus", "next launch")
		config.clear()
		_check(Pipeline.save_renderer(false, path) == OK and config.load(path) == OK
			and not config.has_section("rendering"), "restore project renderer")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var archive := Archive.collect(_profile)
	_check(not archive.settings.has("graphics_style") and not archive.settings.has("advanced_renderer"), "renderer stays device-local")
	panel._request_reset()
	panel._reset_page()
	_check(not _profile.realistic() and _profile.bloom and _profile.advanced_renderer, "reset graphics page")
	panel.close()
	lens.free()
	await process_frame


func _showroom() -> void:
	var stage: SubViewportContainer = load("res://client/ui/showroom.gd").new()
	root.add_child(stage)
	var base: Environment = stage._air.environment
	_profile.graphics_style = 1
	_profile.update()
	_check(stage._air.environment != base and stage._air.environment.sky != null, "studio image lighting")
	for room in [1, 2, 3, 0]:
		stage.scenery(room)
		var platform: MeshInstance3D = stage._plinth.get_child(1)
		var coat := platform.material_override as StandardMaterial3D
		_check(coat and coat.normal_enabled and coat.albedo_color == platform.mesh.material.albedo_color, "garage tint %d" % room)
		_check((stage._decor.material_override != null) == (room > 0), "garage scenery %d" % room)
	_profile.graphics_style = 0
	_profile.update()
	_check(stage._air.environment == base and not stage._plinth.get_child(1).material_override, "garage reset")
	stage.free()


func _vehicles() -> void:
	_profile.graphics_style = 1
	_profile.apply_graphics()
	var car := Vehicle.new()
	root.add_child(car)
	for id: String in Data.cars:
		car.setup(id, Color.RED)
		_check(car._paint.get_shader_parameter("grain_map") is Texture2D, id + " finish texture")
		var jelly := car._jelly.material_override as ShaderMaterial
		_check(jelly.get_shader_parameter("grain_map") is Texture2D, id + " slime texture")
		for missing in [true, false]:
			car.set_missing_wheel(missing)
			var shadow: ShaderMaterial = car._shadow.material_override
			_check(shadow.get_shader_parameter("contact_count") == car._wheels.visible_instance_count, id + " wheel contact count")
		car.set_airborne(2.)
		_check(not car._shadow.visible, id + " no floating contact shadow")
		car.set_airborne(0.)
		_check(car._shadow.visible, id + " landing restores shadow")
	car.free()
	_profile.graphics_style = 0
	_profile.apply_graphics()


func _tracks() -> void:
	var listeners: int = _profile.changed.get_connections().size()
	var weather := load("res://client/world/weather.gd") as GDScript
	for id: String in Data.tracks:
		var circuit := Circuit.new()
		root.add_child(circuit)
		var route := Data.route(id)
		var record: String = route.record_id
		circuit.build(route, 2)
		var view := circuit._view
		var sky: WorldEnvironment = view.get_node("Sky")
		var original := sky.environment
		var basis := view.light.basis
		var power := view.light.light_energy
		var road := view._road
		var rain: Control = weather.new()
		root.add_child(rain)
		rain.setup(circuit, Rules.WEATHER | Rules.DIRECTOR)
		rain.tick(320, 0., "storm")
		var current: ShaderMaterial = view.get_node("Surface").material_override
		var range_in_storm := sky.environment.fog_depth_end
		_profile.graphics_style = 1
		circuit.set_quality(2, 2, 2, 3)
		var lit := sky.environment
		var material := lit.sky.sky_material as ShaderMaterial
		_check(lit.sky != original.sky and lit.ambient_light_source == Environment.AMBIENT_SOURCE_SKY, id + " local environment")
		var kind := Lighting.probe(id, bool(material.get_shader_parameter("night")))
		var probe := material.get_shader_parameter("light_probe") as Texture2D
		_check(probe != null and probe.resource_path == Lighting.PANORAMAS % kind, id + " image lighting")
		_check(lit.glow_enabled and lit.tonemap_mode != Environment.TONE_MAPPER_LINEAR and lit.ssr_enabled == Pipeline.forward(), id + " post effects")
		_check(lit.fog_depth_end == range_in_storm and current.get_shader_parameter("precipitation") == Vector2.RIGHT, id + " same weather")
		_check(road.shader == current.shader and current.shader != Finish.ROAD and current.get_shader_parameter("detail_map") is Texture2D, id + " both road layers")
		_check(view.get_node("Terrain").material_override != null, id + " terrain")
		_check(original.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED and not original.glow_enabled, id + " baked resources unchanged")
		_profile.advanced_renderer = false
		circuit.set_quality(2, 2, 2, 3)
		_check(not sky.environment.ssao_enabled and not sky.environment.ssr_enabled, id + " advanced effects off")
		_check(sky.environment.sky == lit.sky, id + " keep filtered radiance on a post-process switch")
		_profile.advanced_renderer = true
		rain.tick(320, 0., "night")
		_profile.bloom = false
		circuit.set_quality(0, 0, 0, 1)
		_check(not sky.environment.glow_enabled and not sky.environment.ssao_enabled and not sky.environment.ssr_enabled
			and sky.environment.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED, id + " overrides respected")
		_check(sky.environment.sky.sky_material.get_shader_parameter("night") and not view.light.shadow_enabled, id + " keep blackout during changes")
		_profile.bloom = true
		_profile.graphics_style = 0
		circuit.set_quality(2, 2, 2, 3)
		rain.free()
		_check(road.shader == Finish.ROAD and view.get_node("Surface").material_override == road and view.get_node("Terrain").material_override == null, id + " restored materials")
		_check(original == sky.environment and view.light.basis == basis and view.light.light_energy == power, id + " original lighting")
		_check(route.record_id == record, id + " unchanged handling revision")
		circuit.free()
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
	_check(_profile.changed.get_connections().size() == listeners, "no stale scene listeners")
