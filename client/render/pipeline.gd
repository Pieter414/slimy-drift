extends RefCounted
## Local presentation only. Godot selects the renderer before autoloads run.
## The current renderer can always switch looks, including during a race.
const STARTUP := "user://slimmy-renderer.cfg"
const MSAA := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]


static func desktop() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web") and not OS.has_feature("mobile")


static func forward() -> bool:
	return desktop() and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and RenderingServer.get_rendering_device() != null


static func fallback() -> bool:
	# Don't tell a driver to restart again when Godot already tried Forward+
	# and the adapter needed Compatibility instead.
	return not forward() and ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method") == "forward_plus"


static func save_renderer(enable: bool, path := STARTUP) -> Error:
	# This dedicated local file never accepts data from an archive or a room.
	if not desktop() or (not enable and not FileAccess.file_exists(path)):
		return OK
	var config := ConfigFile.new()
	if enable:
		config.set_value("rendering", "renderer/rendering_method", "forward_plus")
	return config.save(path)


static func advanced(profile: Node) -> bool:
	return profile.realistic() and profile.advanced_renderer and forward()


static func viewport(view: Viewport, profile: Node) -> void:
	var temporal: bool = profile.temporal_aa and advanced(profile)
	# TAA already covers edges. Never pay for both full-size AA paths.
	if view.use_taa != temporal:
		view.use_taa = temporal
	var samples: Viewport.MSAA = Viewport.MSAA_DISABLED if temporal else MSAA[profile.quality]
	if view.msaa_3d != samples:
		view.msaa_3d = samples


static func camera(lens: Camera3D, profile: Node) -> void:
	var blur: bool = profile.motion_blur and not profile.reduced_motion and advanced(profile)
	if blur and not lens.compositor:
		# Web and GLES builds never need to load a RenderingDevice shader.
		lens.compositor = load("res://client/render/shutter.gd").make()
	elif not blur and lens.compositor:
		lens.compositor = null
