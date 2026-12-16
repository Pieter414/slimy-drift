extends SceneTree
## Refresh a circuit card from the landmark shot of its drone introduction.
## Use a graphical renderer, after importing the project. Give explicit IDs
## or "all". Use --scratch to leave the tracked previews alone.
## godot --path . --script tools/render_previews.gd -- neon paris
## godot --path . --script tools/render_previews.gd -- --scratch all
const Catalog := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Motion := preload("res://client/world/course_motion.gd")
const SIZE := Vector2i(720, 360)
const TIMING := {"paris": 0., "fuji": 1.}


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	var destination := "res://client/world/previews"
	var ids: Array = []
	for arg in OS.get_cmdline_user_args():
		if arg == "--scratch":
			destination = "res://build/track-previews"
		elif arg == "all":
			ids = Catalog.tracks.keys()
		elif not Catalog.tracks.has(arg):
			push_error("Unknown track %s" % arg)
			quit(1)
			return
		elif arg not in ids:
			ids.append(arg)
	if ids.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Use a graphical Godot build and pass -- [--scratch] <track IDs or all>")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		push_error("Cannot create %s" % destination)
		quit(1)
		return

	var target := SubViewport.new()
	target.size = SIZE * 2
	target.own_world_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	target.msaa_3d = Viewport.MSAA_4X
	root.add_child(target)
	var camera := Camera3D.new()
	camera.fov = 65.
	camera.far = 1600.
	camera.near = .3
	target.add_child(camera)
	for id: String in ids:
		var world := Circuit.generate(Catalog.tracks[id])
		world.set_quality(2)
		Motion.new(world).tick(183)
		target.add_child(world)
		var shot: Array = Vistas.shots(id)[1]
		var t: float = TIMING.get(id, .5)
		camera.global_position = shot[0].lerp(shot[1], t)
		camera.look_at(shot[2].lerp(shot[3], t))
		camera.reset_physics_interpolation()
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := target.get_texture().get_image()
		image.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		var path := destination.path_join(id + ".png")
		var result := image.save_png(path)
		world.free()
		if result != OK:
			push_error("Cannot save %s (%s)" % [path, error_string(result)])
			quit(1)
			return
		print(path)
	quit()
