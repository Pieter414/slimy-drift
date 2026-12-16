extends SceneTree
## godot --headless --path . --script res://tests/garage.gd
const Career := preload("res://client/game/career.gd")
const Archive := preload("res://client/game/archive.gd")
const Data := preload("res://client/game/catalog.gd")
const Guide := preload("res://client/game/garage_guide.gd")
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
	_progression()
	await _browse()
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
	_check(Style.horn("grt", 24 << 25) == "chair", "preserve last v6 horn")
	_check(Style.horn("grt", 47 << 25) == "flint", "preserve last v7 horn")
	for index in range(25, 32):
		_check(Style.horn("grt", index << 25) == "grt", "preserve v6 reserved codes")
	for index in range(48, 64):
		_check(Style.horn("grt", index << 25) == "grt", "preserve v7 reserved codes")
	_check(Style.horn("grt", Style.HORN_BANK) == "avanzo", "second bank")
	_check(Style.horn("grt", Style.replace(loadout, "horn", 24)) == "chair", "reset second bank")
	_check(int(JSON.parse_string(JSON.stringify(Style.MAX_STYLE))) == Style.MAX_STYLE, "exact style limit")
	_check(int(JSON.parse_string(JSON.stringify(loadout))) == loadout, "exact style in JSON")
	_check(Style.plate(loadout) == "ZZ99" and Style.offset(loadout) == Vector2(-1., -1.),
		"plate lettering and placement offsets")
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
		var trim: MeshInstance3D = car._body.get_node("CustomTrim")
		_check(trim.mesh.get_surface_count() == 1 and trim.material_override == car._paint,
			model + " plate, wing and kit share a surface")
		_check(car._wheels.mesh != Vehicle._rims[model], model + " stock wheels on custom car")
		_check(car._paint.get_shader_parameter("number") == 99, "custom race number")
		_check(car._paint.get_shader_parameter("livery") == 7, "animated livery")
		_check(car._paint.get_shader_parameter("sticker") == 3, "decal")
		_check(car._effects._rubber.get_shader_parameter("ink") == Style.TINTS[7], "skid mark tint")
		car.set_effects(false)
		car.set_effects(true)
		var smoke: Color = car._effects._smoke[0].color_ramp.colors[0]
		_check(Color(smoke, 1.) == Style.TINTS[7], "tire color after effects are reenabled")
	car.free()


func _progression() -> void:
	var p := Career.Progression.new()
	var result := _driver(1, 105600)
	p.finish("flint", _driver(2, -1), 1, 0)
	_check(p.mastery("flint") == [0, 0, 0] and p._bonus == 0, "no DNF mastery")
	p.finish("flint", result, 1, 0)
	_check(p.task(0, 0).progress == 1400 and p._bonus == 100, "paid daily bonus")
	for i in 6:
		p.finish("flint", result, 1, 0)
	_check(p._bonus == 450 and p.task(1, 0).progress == 7, "one payment per task")
	_check(p.mastered("flint") and p.completed() == 1, "bounded car mastery")
	_check(p.task(0, 1).progress == 0 and p.task(1, 3).progress == 7, "independent UTC rollover")
	_check(p.task(1, 4).progress == 0, "weekly on Monday")
	p.finish("flint", result, 2, 1)
	p.finish("flint", result, 2, 0)
	_check(p._bonus == 550, "moving the clock backwards did not repay")
	var career := Career.new()
	career.progress = p
	_check(career.level() == 2 and career.xp() == 700, "challenge and mastery XP")
	var meteor := Style.replace(0, "rim", 3)
	_check(career.wearable(meteor, "flint") == meteor and career.wearable(meteor, "grt") == 0,
		"mastery belongs to one car")
	var cfg := ConfigFile.new()
	career.save_to(cfg)
	var restored := Career.new()
	restored.load_from(cfg)
	_check(restored.progress.snapshot() == p.snapshot(), "challenge persistence")
	var data := Archive.collect(_profile).duplicate(true)
	data.progress = p.snapshot()
	data.settings.garage_scene = 3
	data.styles.flint = Style.replace(Style.replace(meteor, "move_y", 3), "horn", Style.HORNS.find("desk"))
	var backup := Archive.read(_profile, Archive.pack(data))
	_check(backup.get("progress") == p.snapshot() and backup.styles.flint == data.styles.flint
		and backup.settings.garage_scene == 3, "validated career archive and high style bits")
	for attack in [{"cars": {"unknown": [3, 3000, 1]}}, {"cars": {"grt": [4, 1, 0]}},
			{"counts": [99999999, 0]}, {"bonus": 0.5}, {"periods": ["Jan", 1]}, {"extra": "id"}]:
		data.progress = p.snapshot()
		data.progress.merge(attack, true)
		_check(Archive.read(_profile, Archive.pack(data)).is_empty(), "bad progression data")
	data.erase("progress")
	data.keys = data.keys.duplicate()
	for action in ["shift_up", "shift_down"]:
		data.keys.erase(action)
	for option in ["garage_scene", "handheld_rumble", "transmission", "countersteer", "suspension"]:
		data.settings.erase(option)
	_check(not Archive.read(_profile, Archive.pack(data)).is_empty(), "legacy profile")
	# v6 keys had a different hash even for an unchanged street layout.
	var old_course := "SD6030404040404040447220e6122126e30586e581458620f455a0c02"
	data.track = "tide"
	data.circuits = [old_course]
	data.times = {"records": {"tide_ice6_4b9daebf_1": 73540}, "adaptive_records": {}, "rivals_records": {}}
	var key := old_course + "_ice6_dff22d5f_3"
	data.times.rivals_records[key] = 210861
	var old := Archive.read(_profile, Archive.pack(data))
	_check(not old.is_empty() and old.times.rivals_records.get(key) == 210861
		and not old.times.records.has(Data.tracks.tide.record_id + "_1"), "preserve v6 times separately")
	_check(not old.is_empty() and old.keys.has("shift_up") and old.keys.has("shift_down")
		and old.keys.shift_up != old.keys.shift_down, "v6 profiles gain two distinct gear controls")
	data.times.records["tide_ice7_1fa24aac_2"] = 105782
	data.times.rivals_records[old_course + "_ice7_f8c38902_3"] = 203815
	old = Archive.read(_profile, Archive.pack(data))
	_check(not old.is_empty() and old.times.records.get("tide_ice7_1fa24aac_2") == 105782
		and old.times.rivals_records.get(old_course + "_ice7_f8c38902_3") == 203815
		and not old.times.records.has(Data.tracks.tide.record_id + "_2"), "preserve v7 times separately")
	_check(Archive.Legacy.record_id_7(Data.two_way("dino", true)) == "dino_ice7_6894dd1d"
		and Archive.Legacy.record_id_7(Data.two_way(old_course)) == old_course + "_ice7_1a2cbfdc",
		"v7 two-way replay fingerprints")
	var previous: String = Data.tracks.tide.layout_id + "_3"
	data.times.records[previous] = 220100
	old = Archive.read(_profile, Archive.pack(data))
	_check(not old.is_empty() and old.times.records.get(previous) == 220100
		and not old.times.records.has(Data.tracks.tide.record_id + "_3"), "retain pre-handbrake times separately")
	data.times.records["tide_ice6_4b9daebe_1"] = 1
	_check(Archive.read(_profile, Archive.pack(data)).is_empty(), "unknown historical fingerprint")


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
	var awards := survival.record("tide", 5, survivor, captain, 2, true)
	_check(survival.totals.laps == 7, "Credit every lap on a full finish")
	_check(awards.has(Career.MASTERY_TITLE), "first car mastery is announced")
	awards = survival.record("tide", 5, survivor, captain, 2, true)
	_check(not awards.has(Career.MASTERY_TITLE), "no duplicate mastery announcements")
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


func _browse() -> void:
	var menu: Control = load("res://client/ui/menu.tscn").instantiate()
	root.add_child(menu)
	_profile.model = "grt"
	_profile.paint = 5
	menu.garage(true)
	for id: String in Data.cars:
		_check(not Guide.TIPS.get(id, "").is_empty(), id + " garage advice")
	_check(Guide.TIPS.size() == Data.cars.size(), "advice for unknown model")
	menu.find_child("Browse", true, false).pressed.emit()
	await process_frame
	var list: Control = menu._browser
	var shown := {}
	for i in ceili(float(Data.cars.size()) / list.PER_PAGE):
		await process_frame
		for button: Button in list._rows.get_children():
			var id := String(button.name)
			_check(id in Data.cars and not shown.has(id), "browse duplicate " + id)
			shown[id] = true
		menu.gamepad_cycle(1)
	_check(shown.size() == Data.cars.size() and list._page == 0, "garage pagination wraps")
	list._sort(1)
	_check(list._ids.front() == "desk", "newest first")
	list._sort(2)
	_check(list._ids.front() == "egg", "fastest first")
	list._preview("egg")
	await process_frame
	_check(_profile.model == "grt" and list._stage._car._spec.id == "egg",
		"3D preview leaves room car untouched")
	_check(root.get_visible_rect().encloses(list._shell.get_global_rect()), "car index fits")
	_check(root.get_visible_rect().encloses(list._advice.get_global_rect()), "driving advice fits")
	menu.back()
	_check(_profile.paint == 5 and _profile.model == "grt" and menu._from_room and menu._page == "garage",
		"back restores model, paint and lobby path")
	menu._browse()
	menu._browser._sort(1)
	menu._browser._rows.get_child(0).pressed.emit()
	_check(_profile.model == "grt" and _profile.paint == 5, "tile previews until confirmed")
	menu._browser._apply.pressed.emit()
	_check(_profile.model == "desk" and _profile.paint == int(Data.cars.desk.paint),
		"select browsed car and its factory color")
	menu.free()
	_profile.model = "grt"
	_profile.paint = 0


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
	book.gamepad_cycle(1)
	book._step("kit", 1)
	book._step("wing", 1)
	book._step("rim", 1)
	for i in 3:
		book._scenery(1)
		_check(stage._decor.visible and stage._decor.mesh != null, "garage diorama")
	_check(_profile.garage_scene == 0, "unsaved background was not committed")
	book.gamepad_cycle(1)
	book._step("first", 2)
	book._step("second", 10)
	_check(book._plate.text == "BJ99", "personalized plate")
	book.gamepad_cycle(1)
	var original := stage._car as Node3D
	book._place(7, 3)
	_check(original == stage._car and Style.offset(stage._car._style) == Vector2(-1., -1.),
		"live placement keeps the preview car")
	await process_frame
	var finger := InputEventScreenTouch.new()
	finger.index = 4
	finger.pressed = true
	finger.position = Vector2.ONE
	book._pad._gui_input(finger)
	_check(Style.offset(stage._car._style) == Vector2(-3., 2.), "touch placement")
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = book._pad.size - Vector2.ONE
	book._pad._gui_input(drag)
	_check(Style.offset(stage._car._style) == Vector2(4., -1.), "drag reaches last cell")
	finger.pressed = false
	book._pad._gui_input(finger)
	_check(root.get_visible_rect().encloses(menu.get_node("%Card").get_global_rect()), "placement controls fit")
	book._apply()
	var equipped: int = _profile.style
	_check(_profile.garage_scene == 3 and Style.plate(equipped) == "BJ99", "save plate and diorama")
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
	for i in 4:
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
