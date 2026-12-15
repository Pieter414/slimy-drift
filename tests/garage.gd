extends SceneTree
## godot --headless --path . --script res://tests/garage.gd
const Career := preload("res://client/game/career.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Scaler := preload("res://client/game/resolution_scaler.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
var _failed := false
var _profile: Node


func _initialize() -> void:
	create_timer(25.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error("Garage failed at " + reason)
		_failed = true


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.model = "grt"
	_scaling()
	_styles()
	_results()
	await _preview()
	await _horns()
	if not _failed:
		print("Per-car styles, effects, progression, garage, custom horns and dynamic resolution passed")
	quit(1 if _failed else 0)


func _scaling() -> void:
	var scaler := Scaler.new()
	scaler.reset(.80, 60)
	for i in 30:
		scaler.sample(1. / 28.)
	scaler.sample(4.)
	_check(scaler.scale == .80, "ignore a one-off stall")
	for i in 90:
		scaler.sample(1. / 38.)
	_check(is_equal_approx(scaler.scale, .70), "lower only after sustained slow frames")
	for i in 600:
		scaler.sample(1. / 24.)
	_check(scaler.scale == .50, "3D resolution floor")
	for i in 3500:
		scaler.sample(1. / 60.)
	_check(scaler.scale == .80, "restore but never exceed manual setting")
	scaler.reset(.65, 30)
	for i in 600:
		scaler.sample(1. / 30.)
	_check(scaler.scale == .65, "respect a 30 FPS cap")
	var split := SubViewport.new()
	split.add_to_group("race_resolution")
	root.add_child(split)
	_profile.resolution = 1
	_profile.apply_graphics()
	_check(is_equal_approx(split.scaling_3d_scale, .80), "split-screen resolution")
	split.free()


func _styles() -> void:
	var loadout := 0
	for slot: String in Style.FIELDS:
		for choice in Style.count(slot):
			var code := Style.replace(loadout, slot, choice)
			_check(code >= 0 and code <= Style.MAX_STYLE, "style bounds")
			_check(Style.read(code, slot) == choice, "round trip " + slot)
			for other: String in Style.FIELDS:
				if other != slot:
					_check(Style.read(code, other) == Style.read(loadout, other), "overlapping style bits")
			loadout = code
	_check(Style.read(Style.MAX_STYLE, "number") == 0, "reserved number")
	_check(Style.horn("grt", Style.MAX_STYLE) == "grt", "reserved horn")
	_check(Style.count("horn") == Data.cars.size() + 1, "every horn and Stock selectable")
	_check(Style.horn("grt", 14 << 25) == "sting", "preserve last v5 horn")
	for id: String in Data.cars:
		var option := Style.HORNS.find(id)
		_check(option > 0 and Style.horn("grt", Style.replace(0, "horn", option)) == id, id + " horn")
	_check(Style.read(-1, "face") == 0, "invalid style")
	var car := Vehicle.new()
	root.add_child(car)
	var hashes := {}
	for slots in 128:
		car.setup("grt", Color.RED, true, slots)
		var geometry := car._jelly.mesh.surface_get_arrays(0)
		hashes[hash(geometry[Mesh.ARRAY_VERTEX])] = true
		_check(car.tag_height() > car._spec.mount.y + car._jelly.mesh.get_aabb().end.y, "label clearance")
	_check(hashes.size() == 128, "every hat, face and glasses combination has distinct geometry")
	_check(Vehicle.Jelly._outfits.size() <= Vehicle.Jelly.OUTFIT_LIMIT, "bounded outfit cache")
	for model: String in Data.cars:
		car.setup(model, Color.RED, false, loadout)
		_check(car._paint.get_shader_parameter("number") == 99, "custom race number")
		_check(car._paint.get_shader_parameter("livery") == 7, "animated livery")
		_check(car._paint.get_shader_parameter("sticker") == 3, "decal")
		_check(car._effects._rubber.get_shader_parameter("ink") == Style.TINTS[7], "skid mark tint")
		car.set_effects(false)
		car.set_effects(true)
		var smoke: Color = car._effects._smoke[0].color_ramp.colors[0]
		_check(Color(smoke, 1.) == Style.TINTS[7], "tire color after effects are reenabled")
	car.free()


func _driver(place: int, finish: int) -> Dictionary:
	return {
		"place": place, "finish_ms": finish, "hits": 2, "recoveries": 0, "drift": 2000, "lap": 2,
		"contacts": 4, "airtime_ms": 1250, "drift_ms": 822, "comeback": 3, "honks": 1,
	}


func _results() -> void:
	var career := Career.new()
	var captain := {"car": "grt", "name": "Private racer", "token": "not-for-disk"}
	var survival := Career.new()
	var survivor := _driver(1, 30000)
	survivor.merge({"lap": 1, "progress": 0., "checkpoint": 0}, true)
	survival.record("tide", 5, survivor, captain, 2, true)
	_check(survival.totals.wins == 1 and survival.totals.laps == 0, "Survival win is not five completed laps")
	survivor.merge({"lap": 3, "progress": 2.44, "checkpoint": 3}, true)
	survival.record("tide", 5, survivor, captain, 2, true)
	_check(survival.totals.laps == 2, "Credit only completed laps in a shortened race")
	survivor.merge({"lap": 5, "progress": 5., "checkpoint": 0}, true)
	survival.record("tide", 5, survivor, captain, 2, true)
	_check(survival.totals.laps == 7, "Credit every lap on a full finish")
	var first := career.record("tide", 2, _driver(1, 126021), captain, 1, false)
	_check(first.has("On the board") and not first.has("Victory lap"), "time trial unlocks")
	_check(career.totals.wins == 0 and career.totals.podiums == 0, "no unopposed wins")
	var again := career.record("tide", 2, _driver(1, -1), captain, 10, true)
	_check(again.is_empty() and career.totals.wins == 0 and career.totals.online == 0, "DNF")
	_check(career.totals.laps == 3 and career.totals.models == 1, "partial laps")
	for i in 45:
		captain.car = Data.cars.keys()[i % Data.cars.size()]
		career.record(Data.tracks.keys()[i % Data.tracks.size()], 1, _driver(1, 112000 + i), captain, 10, true)
	_check(career.history.size() == Career.HISTORY_LIMIT and career.history[0].time_ms == 112044, "history bound")
	_check(career.totals.wins == 45 and career.totals.tracks == Data.tracks.size(), "career totals")
	_check(career.totals.drift_ms == 822 and career.totals.honks == 47, "personal records and cumulative stats")
	for reward in Career.REWARDS:
		_check(career.earned(reward), "attainable reward " + reward.title)
	var disk := ConfigFile.new()
	career.save_to(disk)
	var text := disk.encode_to_text()
	_check(not text.contains("Private racer") and not text.contains("not-for-disk"), "personal results only")
	var saved := ConfigFile.new()
	_check(saved.parse(text) == OK, "valid career config")
	var copy := Career.new()
	copy.load_from(saved)
	_check(copy.totals == career.totals and copy.history == career.history, "career persistence")
	saved.set_value("career", "totals", {"laps": -1, "wins": "broken"})
	saved.set_value("career", "history", [null, {"track": "missing"}])
	copy.load_from(saved)
	_check(copy.totals.wins == 0 and copy.totals.laps == 0 and copy.history.is_empty(), "recover bad config")


func _check_first_pose(stage: Control) -> void:
	var slime: MeshInstance3D = stage._car._jelly
	_check(not slime.is_physics_interpolated_and_enabled(), "render-only turntable")
	var eye: Vector3 = stage._camera.global_position - slime.global_position
	var face := slime.global_basis.z
	_check(
		Vector2(eye.x, eye.z).normalized().dot(Vector2(face.x, face.z).normalized()) > .995,
		"slime faces the camera before the first frame"
	)


func _preview() -> void:
	root.size = Vector2i(1152, 720)
	var menu: Control = load("res://client/ui/menu.tscn").instantiate()
	root.add_child(menu)
	menu._begin("book")
	var stage: Control = menu.get_node("%Car")
	_check_first_pose(stage)
	var book: Control = load("res://client/ui/driver_book.gd").new()
	menu.get_node("%Page").add_child(book)
	book.open(stage, 0)
	book._step("number", -1)
	book._step("decal", 1)
	book.gamepad_cycle(1)
	stage._pivot.rotation.y = 1.34
	book._step("hat", -1)
	_check_first_pose(stage)
	_check(book._save.disabled and Style.read(stage._car._style, "hat") == 7, "locked preview")
	book._apply()
	_check(_profile.style == 0, "locked rewards cannot be equipped")
	book._step("hat", 2)
	book._tumble()
	await process_frame
	_check(stage._car._jelly._flying, "preview tumble")
	book.gamepad_cycle(1)
	book._step("smoke", 2)
	book._step("skid", 1)
	book._step("horn", 3)
	_check_first_pose(stage)
	await process_frame
	_check(stage._burnout != null and not book._save.disabled, "tire preview")
	book._apply()
	var equipped: int = _profile.style
	_check(Style.read(equipped, "hat") == 1 and Style.read(equipped, "number") == 99, "commit style")
	_profile.model = "bison"
	_check(_profile.style == 0, "independent cars")
	_profile.model = "grt"
	_check(_profile.style == equipped, "restore car")
	_profile.log_race("tide", 2, _driver(1, 110034), {"car": "grt"}, 10, true)
	menu._begin("book")
	var career: Control = load("res://client/ui/driver_book.gd").new()
	menu.get_node("%Page").add_child(career)
	career.open(stage, 3)
	for i in 3:
		await process_frame
		var panel: Control = career.find_child("CareerPanel", true, false)
		panel._step(1)
		await process_frame
		_check(root.get_visible_rect().encloses(menu.get_node("%Card").get_global_rect()), "career page bounds")
		career.gamepad_cycle(1)
	menu.free()


func _horns() -> void:
	var sound := root.get_node("Sound")
	sound._muted = false
	sound.begin_race("tide", "grt")
	var player := {"car": "grt", "style": Style.replace(0, "horn", 12)}
	sound.driver_horn(player)
	sound.driver_horn(player, Vector3.RIGHT * 6., Vector3.RIGHT, 9)
	_check(sound._horn.stream == sound._horns.pip, "local custom horn")
	_check(sound._sources[9].horn.stream == sound._horns.pip, "spatial custom horn")
	_check(sound._motor.stream == sound._engines.grt, "changing horn preserves engine")
	sound.end_race()
	sound._music.stop()
	await create_timer(.6).timeout
