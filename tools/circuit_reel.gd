extends SceneTree
## Capture one clean three-second shot per circuit. From the repository root:
## godot --path . --script tools/circuit_reel.gd
## ffmpeg -f rawvideo -pixel_format rgb24 -video_size 1280x720 -framerate 30 \
##   -i build/circuits.rgb -c:v libx264 -crf 16 -pix_fmt yuv420p build/circuits.mp4
## Pass -- --proof for three PNGs per shot or -- <id> ... to choose the order.

const Catalog := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Effects := preload("res://client/world/surface_effects.gd")
const Convoy := preload("res://client/world/convoy.gd")
const SIZE := Vector2i(1280, 720)
const FRAMES := 90
const DEST := "res://build/circuits"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var courses: Array[String] = []
	var proof := false
	for key in OS.get_cmdline_user_args():
		if key == "--proof":
			proof = true
		elif key in Catalog.tracks:
			courses.append(key)
		else:
			push_error("Unknown circuit " + key)
			quit(1)
			return
	if courses.is_empty():
		courses.assign(Convoy.COURSES)
	if DisplayServer.get_name() == "headless":
		push_error("A graphical renderer is required to capture the drone camera.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(DEST) != OK:
		quit(1)
		return
	var raw: FileAccess
	if not proof:
		raw = FileAccess.open(DEST + ".rgb", FileAccess.WRITE)
		if raw == null:
			push_error("Could not open the video output.")
			quit(1)
			return

	var target := SubViewport.new()
	target.size = SIZE
	target.own_world_3d = true
	target.msaa_3d = Viewport.MSAA_4X
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var eye := Camera3D.new()
	eye.fov = 61.
	eye.far = 1600.
	eye.near = .3
	target.add_child(eye)
	for id: String in courses:
		var track: Dictionary = Catalog.tracks[id]
		var scene := Circuit.new()
		scene.build(track, 2)
		var surfaces := Effects.new()
		scene.add_child(surfaces)
		surfaces.build(track, 0)
		target.add_child(scene)
		var shot: Array = Vistas.shots(id)[1]
		for frame in FRAMES:
			if proof and frame not in [0, 45, 89]:
				continue
			var t := lerpf(.13, .87, frame / float(FRAMES - 1))
			eye.position = shot[0].lerp(shot[1], t)
			eye.look_at(shot[2].lerp(shot[3], t))
			eye.reset_physics_interpolation()
			scene.tick(93 + frame * 2, true)
			surfaces.tick(93 + frame * 2, true)
			if frame == 0:
				await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image := target.get_texture().get_image()
			if proof:
				var path := DEST.path_join("%s-%02d.png" % [id, frame])
				if image.save_png(path) != OK:
					quit(1)
					return
			else:
				image.convert(Image.FORMAT_RGB8)
				if not raw.store_buffer(image.get_data()):
					push_error("Could not write video frames.")
					quit(1)
					return
		scene.free()
		print("Captured " + id)
	if raw:
		raw.close()
	quit()
