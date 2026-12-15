extends SceneTree
## One world, independent cameras, progress rings and HUDs, even when only
## one driver is still racing. Teardown must also support full-screen replays.
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Drive := preload("res://client/driving/drive_model.gd")
var _failed := false


func _initialize() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	_test.call_deferred()


func _test() -> void:
	var track := Data.route("tide", true)
	var circuit = load("res://client/world/circuit.gd").new()
	var fleet = load("res://client/driving/fleet.gd").new()
	var players: Array[Dictionary] = []
	var frame := {"phase": "countdown", "tick": 418, "time_ms": -2033, "remaining_ms": 2033, "cars": []}
	for i in 6:
		var car: Dictionary = Data.cars.values()[i]
		players.append({"id": i + 1, "name": "P%d" % (i + 1), "car": car.id, "paint": car.paint, "online": true})
		frame.cars.append(Drive.grid(track.path, i + 1, track))
	root.add_child(circuit)
	circuit.build(track, 0)
	root.add_child(fleet)
	fleet.setup(track, players, circuit)
	for car in frame.cars:
		fleet.move_car(car, 1.0 / 60)
	var profile := root.get_node("Profile")
	var saved_camera: int = profile.camera
	var rear: Array[bool] = [false, true, false, false]
	var original: MeshInstance3D = circuit.find_child("CheckpointRings", true, false)
	var before := original.layers
	var initial := root.disable_3d
	for count in range(2, 5):
		var split = load("res://client/ui/split_screen.gd").new()
		root.add_child(split)
		split.setup(circuit, fleet, track, players, count, 3, Rules.DEATH | Rules.WEATHER | Rules.REVERSE)
		split.tick(frame, 1.0 / 60, rear)
		await process_frame
		_check(split._views.size() == count and root.disable_3d, "Disable duplicate 3D pass")
		_check(get_nodes_in_group("race_resolution").size() == count, "Independent view targets")
		for i in count:
			var pane = split._views[i]
			_check(pane.screen.find_world_3d() == root.find_world_3d(), "One shared world")
			_check(pane.screen.get_camera_3d() == pane.lens and pane.lens._rear == rear[i], "Individual look back")
			_check(pane.screen.scaling_3d_scale == root.scaling_3d_scale, "Inherit graphics scale")
			_check(pane.rings.mesh == original.mesh and pane.rings.material_override != original.material_override,
				"Reuse mesh with private shader state")
			_check(pane.lens.cull_mask & original.layers == 0, "Ignore primary rings")
			_check(pane.get_rect().size.x > 400 and pane.get_rect().size.y > 260, "Usable panel size")
			for j in count:
				var rival = split._views[j]
				_check(bool(pane.lens.cull_mask & rival.rings.layers) == (i == j), "Isolated highlighted gates")
				if i != j:
					_check(not pane.get_rect().intersects(rival.get_rect()), "No overlapping tiles")
		split.cycle_camera(1)
		_check(split._views[1].lens.mode_override != saved_camera and split._views[0].lens.mode_override == saved_camera
			and profile.camera == saved_camera, "Per-player camera settings")
		frame.phase = "racing"
		frame.tick = 2310
		frame.time_ms = 29500
		frame.remaining_ms = 100000
		frame.cars[0].gate = 4
		frame.cars[1].gate = 2
		split.tick(frame, 1.0 / 60, rear)
		_check(split._views[0].rings.material_override.get_shader_parameter("next_gate") == 4
			and split._views[1].rings.material_override.get_shader_parameter("next_gate") == 2, "Independent progress")
		var dash = split._views[0].dash
		dash._approach({"segment": int(track.ramps.front()) - 1, "t": 0}, 0)
		_check(not dash._jump.is_empty() and not dash._jump_ok, "Low-speed warning")
		dash._approach({"segment": int(track.ramps.front()) - 1, "t": 0}, 50)
		_check(dash._jump_ok, "Enough forward momentum for the jump")
		frame.cars[0].finish_ms = 28500
		split.tick(frame, 1.0 / 60, rear)
		_check(split._views[0].target == 2 and dash._driver.id == 1 and dash._view.id == 2,
			"Watch leader while retaining P1 result")
		frame.cars[1].finish_ms = -1
		split.tick(frame, 1.0 / 60, rear)
		_check(split._views[0].target == 3 and split._views[1].target == 3, "Move on from eliminated target")
		frame.cars[0].finish_ms = 0
		frame.cars[1].finish_ms = 0
		split.hide()
		_check(root.disable_3d == initial and original.layers == before, "Replay restores root lens and rings")
		split.show()
		_check(root.disable_3d and original.layers != before, "Resume split view")
		split.queue_free()
		await process_frame
		_check(root.disable_3d == initial and original.layers == before, "Leave without residue")
	fleet.queue_free()
	circuit.queue_free()
	await process_frame
	if not _failed:
		print("Independent split views, controls, HUDs, checkpoint gates, spectating and replay teardown passed")
	quit(1 if _failed else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
