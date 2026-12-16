extends SceneTree
## Six three-second cuts. Use a local room server only: set SLIMMY_SERVER_URL
## to its ws://127.0.0.1:<port>/ws URL before running the graphical Godot CLI.
## godot --path . --script tools/workshop_reel.gd
## ffmpeg -f rawvideo -pixel_format rgb24 -video_size 1280x720 -framerate 30 \
##   -i build/workshop-montage.rgb -c:v libx264 -crf 15 -pix_fmt yuv420p build/workshop-montage.mp4
## Pass -- --proof for a contact sheet without the full RGB file.

const Data := preload("res://client/game/catalog.gd")
const Sync := preload("res://client/network/workshop_sync.gd")
const Session := preload("res://client/network/game_session.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Local := preload("res://client/driving/local_race.gd")
const Road := preload("res://client/driving/road_events.gd")
const Circuit := preload("res://client/world/circuit.gd")
const FRAMES := 90
const SAMPLES := [2, 29, 58, 86]
const TILE := Vector2i(384, 216)
const BASE := "res://build/workshop-montage"
const ROUTES := [
	["Sticky mud", "puncak", 901, ["rover", "brio"], [1, 2], 11.],
	["Rising flood", "banjir", 549, ["bajaj", "skiff"], [4, 1], 12.],
	["Loose sand", "bromo", 366, ["oleng", "paje"], [7, 3], 12.],
]
var _proof: Image
var _raw: FileAccess
var _table: FileAccess
var _host: Session
var _guest: Session
var _other := Sync.new()
var _app: Node
var _errors: Array[String] = []
var _frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		_fail("Run with a graphical renderer and an isolated loopback room server.")
		return
	create_timer(120.).timeout.connect(_fail.bind("Timed out during capture"))
	root.size = Vector2i(1280, 720)
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.voice_mode = 0
	profile.check_updates = false
	profile.vsync = false
	profile.show_fps = false
	profile.quality = 2
	profile.effects = true
	profile.particles = 3
	profile.resolution = 2
	profile.auto_resolution = false
	profile.mirror = false
	profile.touch = 2
	profile.model = "fit"
	profile.paint = 1
	profile.apply_graphics()
	root.msaa_3d = Viewport.MSAA_4X
	root.get_node("Sound")._muted = true
	Engine.max_fps = 30
	var params := OS.get_cmdline_user_args()
	_proof = Image.create(TILE.x * SAMPLES.size(), TILE.y * 6, false, Image.FORMAT_RGB8)
	if "--proof" not in params:
		_raw = FileAccess.open(BASE + ".rgb", FileAccess.WRITE)
		if not _raw:
			_fail(FileAccess.get_open_error())
			return
	_table = FileAccess.open(BASE + ".tsv", FileAccess.WRITE)
	if not _table:
		_fail(FileAccess.get_open_error())
		return
	_table.store_line("frame\tseconds\tevent\ttrack\taction_frame")
	await _workshop()
	if _errors:
		return
	Engine.max_fps = 120
	for shot in ROUTES:
		await _surface(shot)
	if _raw:
		_raw.close()
	_table.close()
	if _frames != 6 * FRAMES or _proof.save_jpg(BASE + "-proof.jpg", .95) != OK:
		_fail("Incomplete reel")
		return
	quit()


func _fail(message: Variant) -> void:
	_errors.append(str(message))
	push_error("Workshop reel: " + str(_errors))
	quit(1)


func _until(why: String, condition: Callable) -> bool:
	var end := Time.get_ticks_msec() + 11000
	while not condition.call() and not _errors:
		if Time.get_ticks_msec() >= end:
			_fail(why)
			return false
		_other.poll()
		await process_frame
	if _errors:
		_fail(why)
	return _errors.is_empty()


func _save() -> void:
	await RenderingServer.frame_post_draw
	var sample := SAMPLES.find(_frames % FRAMES)
	if sample != -1 or _raw:
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		if image.get_size() != Vector2i(1280, 720) or (_raw and not _raw.store_buffer(image.get_data())):
			_fail("Cannot write frame " + str(_frames))
			return
		if sample != -1:
			image.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
			_proof.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(sample, _frames / FRAMES) * TILE)
	_frames += 1


func _chapter(title: String, route: String, action: int) -> void:
	var first := _frames - FRAMES
	var line := "%d\t%.3f\t%s\t%s\t%d" % [first, first / 30., title, route, first + action]
	print(line)
	_table.store_line(line)


func _workshop() -> void:
	_host = root.get_node("GameSession")
	_guest = Session.new()
	root.add_child(_guest)
	_guest.error_received.connect(_errors.append)
	_host.error_received.connect(_errors.append)
	_app = load("res://client/main.tscn").instantiate()
	root.add_child(_app)
	_app._online_menu()
	var lobby: Control = _app._lobby
	lobby.get_node("%PlayerName").text = "Mochi"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("Create room", _host.is_host):
		return
	_guest.join_room("Nori", _host.room_code, "egg", 2)
	if not await _until("Both seats", func(): return _guest.players.size() == 2 and _host.players.size() == 2):
		return
	var plan := Data.Blueprint.new()
	plan.read(load("res://client/ui/workshop.gd").DEMOS[2][2])
	plan.set_marker(0, 0)
	plan.set_marker(4, 0)
	_host.set_circuit(plan.code(), 1)
	if not await _until("Select example", func(): return _host.track_id == plan.code()):
		return
	lobby._edit_track.pressed.emit()
	if not await _until("Open drawing", func(): return lobby._page and _guest.sheet.has("track")):
		return
	_other.start(_guest)
	_other.test.connect(func(): _guest.practice(true))
	var page: Control = lobby._page
	page._show_tab(page.PIECES)
	for _j in 4:
		await RenderingServer.frame_post_draw
	for i in FRAMES:
		match i:
			6: page._step("deck", 1)
			20:
				plan.read(_other.value)
				plan.set_marker(0, 33)
				_other.value = plan.code()
			31: page._select_pin(4)
			38:
				plan.read(_other.value)
				plan.set_marker(4, 4 | 3 << 8)
				_other.value = plan.code()
			50: page._step("position", 1)
			62: page._step("phase", 1)
			72:
				plan.read(_other.value)
				plan.set_marker(4, plan.marker(4) | 224)
				_other.value = plan.code()
			81: page._drive.grab_focus()
		_other.poll()
		await _save()
	_chapter("Live workshop", "Storm train", 38)
	if not await _until("Shared road", func(): return _other.value == page.plan.code() and not _other.dirty() and not page._sync.dirty()):
		return
	page._view()
	var preview: Control = page._page
	if not await _until("Build preview", func(): return preview._loaded):
		return
	preview.set_process(false)
	preview.gamepad_cycle(2)
	var entrance: int = preview._views[preview._index].index
	for i in FRAMES:
		preview._time = 21. + i / 30.
		preview._process(0.)
		# Dolly through the actual preview, following the sampled centerline.
		var along := i / float(FRAMES - 1) * 13.
		var j := entrance + floori(along) - 9
		var path: Variant = preview._path
		var eye: Camera3D = preview._camera
		var piece := fmod(along, 1.)
		eye.position = path.at(j, .2, 4.1).lerp(path.at(j + 1, .2, 4.1), piece)
		eye.look_at(path.at(j + 10, 0., 2.1).lerp(path.at(j + 11, 0., 2.1), piece))
		eye.reset_physics_interpolation()
		await _save()
	_chapter("Tunnel preview", "Storm train", 46)
	preview.back()
	page._drive.pressed.emit()
	if not await _until("Shared test", func(): return _app._race and not _app._opening and _app._race.practice and _app._race._roster.size() == 2):
		return
	var controls: Control = _app._race.get_node("%Controls")
	for i in FRAMES + 20:
		if i % 2 == 0:
			_guest.drive(1., 0., false)
		if i == 10:
			controls._focused = true
			controls._analog.y = .9
		if i == 48:
			_guest.honk()
		if i < 20:
			await RenderingServer.frame_post_draw
		else:
			await _save()
	_chapter("Test together", "Storm train", 28)
	if _host.phase != "practice" or _guest.phase != "practice":
		_fail("Live peers disconnected")
		return
	_guest.leave_room()
	_host.leave_room()
	_guest.queue_free()
	_app.queue_free()
	await process_frame
	await process_frame


func _surface(shot: Array) -> void:
	var track := Data.route(shot[1])
	var road := Circuit.new()
	road.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(road)
	road.build(track, 2)
	road.set_quality(2, 2, 2, 3)
	var roster := {}
	for id: int in [1, 2]:
		roster[id] = {"id": id, "name": ["Mochi", "Nori"][id - 1],
			"car": shot[3][id - 1], "paint": shot[4][id - 1], "online": true}
	var rivals: Array[Dictionary] = [roster[2]]
	var race := Local.new(track, 2, roster[1], 0, 1, false, {}, rivals)
	race.frame.phase = "racing"
	race.frame.tick = Local.COUNTDOWN + 480
	var fleet: Node3D = load("res://client/driving/fleet.gd").new()
	fleet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(fleet)
	fleet.setup(track, race.players, road)
	var pilots: Array[Pilot] = []
	for slot in 2:
		var state := race.cars[slot]
		var progress: float = (float(shot[2]) - 2.2 - slot * 1.8) / track.path.size()
		var pose := Road.path_pose(track, progress)
		var lane := 1.22 if slot else -1.22
		var point := pose.origin + pose.basis.x * lane
		state.x = point.x
		state.z = point.z
		state.y = point.y
		state.yaw = pose.basis.get_euler().y
		state.vx = -pose.basis.z.x * shot[5]
		state.vz = -pose.basis.z.z * shot[5]
		state.protect = 0.
		state.near = Drive.nearest(state, track.path)
		state._previous = progress
		state._gates = 1 + floori(progress * Drive.GATES)
		state.gate = state._gates % Drive.GATES
		state.checkpoint = (state._gates - 1) % Drive.GATES
		state.lap = 1
		pilots.append(Pilot.new(slot + 1, 1, track))
	road.set_next_gate(race.cars[0].gate)
	var lens := Camera3D.new()
	lens.far = 1500.
	lens.fov = 54.
	lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(lens)
	lens.current = true
	var action := -1
	var guide := Road.path_pose(track, float(shot[2]) / track.path.size()).basis
	for i in FRAMES:
		for _step in 2:
			var first := pilots[0].input_for(race.cars[0], Data.cars[roster[1].car], Local.STEP)
			var second := pilots[1].input_for(race.cars[1], Data.cars[roster[2].car], Local.STEP)
			race.set_local(1, second, false)
			race.step(first, false)
		road.tick(race.frame.tick - Local.COUNTDOWN, true)
		fleet.prepare_frame(race.frame, roster, 1)
		for car: Dictionary in race.cars:
			fleet.move_car(car, Local.STEP * 2.)
			if action == -1 and car._surface:
				action = i
		var pos: Vector3 = fleet.vehicles[1].position
		var other: Vector3 = fleet.vehicles[2].position
		var t := i / float(FRAMES - 1)
		var target := pos.lerp(other, .32) + Vector3.UP * .9
		var offset := Vector3(-5. + 7. * t, 5.1 - t, 9.8)
		if track.id == "banjir":
			var fall := smoothstep(.57, .98, t)
			offset = Vector3(5.4 - 5.1 * t + 6.6 * fall, 1.86 + 2.7 * t, -8.9 + 2.8 * fall)
		elif track.id == "bromo":
			offset = Vector3(-8.7 + 3.8 * t, 6.6 + 2.6 * t, 2.5 + 4. * t)
		lens.position = target + guide * offset
		lens.look_at(target)
		if i == 0:
			for _j in 4:
				await RenderingServer.frame_post_draw
		await _save()
	if action < 0:
		_fail("No wheel contact on " + track.id)
		return
	_chapter(shot[0], track.name, action)
	print("End offsets ", race.cars[0].near.offset, " / ", race.cars[1].near.offset)
	lens.free()
	fleet.free()
	road.free()
