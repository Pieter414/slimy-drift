extends SceneTree
## Two 4-second cuts of the actual podium UI, one tight and one with the bill.
## Godot --resolution 1280x720 --audio-driver Dummy --fixed-fps 30 --script tools/capture_podium.gd
## ffmpeg -framerate 30 -i build/garage8/podium/%04d.png -pix_fmt yuv420p podium.mp4
## Use build/garage8/results/%04d.png for the full race results.
const UI := preload("res://client/ui/widgets.gd")
const Stage := preload("res://client/ui/victory_stage.gd")
const Claims := preload("res://client/game/claims.gd")
const SIZE := Vector2i(1280, 720)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.effects = true
	root.size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(512, 288)
	RenderingServer.set_default_clear_color(UI.INK)
	var frame := {"phase": "results", "cars": []}
	var roster := {}
	for i in 3:
		roster[i + 1] = {"id": i + 1, "name": ["Mochi", "Bloop", "Miso"][i],
			"car": ["grt", "tofu", "brick"][i], "paint": [1, 0, 4][i]}
		frame.cars.append({"id": i + 1, "place": i + 1, "hits": 9 - i, "drift": 2810 - i * 473,
			"impacts": [0, 2, 4, 5], "air_distance": 76 - i, "longest_fall": 34,
			"recoveries": 3 + i, "finish_ms": 162427 + i * 1142})
	var claims := Claims.compile(frame.cars, roster, {})
	var podium := Stage.new()
	podium.rows = claims
	podium.size = Vector2(SIZE) / 2.5
	root.add_child(podium)
	await _capture(podium, "podium")
	podium.queue_free()
	await process_frame
	root.content_scale_size = SIZE
	var panel: ColorRect = load("res://client/ui/race_panel.gd").new()
	panel.color = Color(.097, .05, .23, .68)
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.results(frame, frame.cars[0], roster, false, false, {"claims": claims})
	panel.gamepad_cycle(1)
	await _capture(panel._pages[1]._scene, "results")
	panel.queue_free()
	await process_frame
	quit()


func _capture(stage: Stage, name: String) -> void:
	var folder := "res://build/garage8/%s" % name
	DirAccess.make_dir_recursive_absolute(folder)
	stage.set_process(false)
	for i in 3:
		await process_frame
	var preview := "--preview" in OS.get_cmdline_user_args()
	for i in 120:
		if preview and i not in [7, 45, 91]:
			continue
		stage.clock = .15 + i / 30.0
		stage.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img.get_size() != SIZE or img.save_png(folder + "/%04d.png" % i) != OK:
			push_error("Could not render %s frame %d" % [name, i])
			quit(1)
			return
	print("Captured ", name, " in ", folder)
