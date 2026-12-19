extends SceneTree
## Drive the actual scenes. CI uses the headless display, which keeps the
## player's own settings and records out of the run.
const Data := preload("res://client/game/catalog.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const Ghost := preload("res://client/driving/ghost.gd")
const Crew := preload("res://client/game/crew.gd")
const Tape := preload("res://client/replay/tape.gd")

var _errors := 0
var _game: Node
var _profile: Node


func _initialize() -> void:
	create_timer(65.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	_check(
		AudioServer.get_bus_effect_count(0) > 0
		and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter
		and AudioServer.is_bus_effect_enabled(0, 0),
		"master limiter for simultaneous collisions"
	)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.model = "grt"
	_profile.touch = 1
	_profile.laps = 1
	_profile.rivals = 0
	_profile.track = "tide"
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	await process_frame
	var menu: Control = _game.get_node("Menu")
	_check(_game._tutorial != null and not _profile.tutorial_seen, "first launch guide")
	var guide: Control = _game._tutorial
	_check(not menu.get_node("Stage").is_visible_in_tree(), "no keyboard focus behind guide")
	guide._next.pressed.emit()
	guide._next.pressed.emit()
	_check(guide._page == 2, "three short lessons")
	guide._next.pressed.emit()
	_check(_game._tutorial == null and _profile.tutorial_seen and menu.get_node("Stage").visible, "guide completed")
	menu.find_child("Guide", true, false).pressed.emit()
	_check(_game._tutorial != null, "reopen guide")
	_game._back()
	menu.garage()
	menu._cycle(1)
	menu._repaint(4)
	menu._choose()
	_check(_profile.model == "sprint" and _profile.paint == 4, "garage")
	_game._settings()
	var settings: Control = _game._options
	for i in settings.TABS.size():
		settings._select(i)
		var fields := settings.get_node("%Controls")
		if settings.TABS[i] == "Saves":
			_check(fields.get_child_count() == 1 and fields.get_child(0).get_script() == settings.SavePanel
				and fields.get_child(0)._actions.get_child_count() > 0, "save transfer controls")
		else:
			_check(fields.get_child_count() >= 4, "settings tab " + settings.TABS[i])
	settings._select(2)
	settings._listen("gas")
	var key := InputEventKey.new()
	key.keycode = KEY_P
	key.pressed = true
	root.push_input(key, true)
	_check(_profile.keys.gas == KEY_P, "rebind")
	settings._reset_keys()
	_game._back()
	_check(not _game._options and _profile.keys.gas == KEY_W, "settings close")
	menu.find_child("Solo", true, false).pressed.emit()
	menu.find_child("Start", true, false).pressed.emit()
	var loading: Control = _game.get_node("%Loading")
	var cancel: Button = loading.get_node("Cancel")
	_check(loading.visible and cancel.is_visible_in_tree(), "loading screen appears immediately")
	for i in 5:
		await process_frame
	cancel.pressed.emit()
	_check(not _game._opening and not _game._stage and menu.visible and not loading.visible, "cancel solo")
	await process_frame
	menu.find_child("Start", true, false).pressed.emit()
	while _game._opening:
		await process_frame
	var race: Node = _game._race
	race.set_physics_process(false)
	_check(not menu.visible and race._driver.id == 1, "solo")
	var hud := race.get_node("%HUD")
	var mirror := race.get_node("Mirror") as SubViewport
	var lens := mirror.get_node("Lens") as Camera3D
	_check(race._flight.visible and race._flight._lens.current and not hud.visible, "solo map flyover")
	for i in 129:
		race._physics_process(1.0 / 60.0)
	_check(race._flight._shot == 1 and race._driver.z == 5.0, "second drone shot, grid locked")
	race._flight.skip_requested.emit()
	_check(not race._flight.visible and race._sim.frame.time_ms == -3000, "skip to countdown")
	_check(hud.show_mirror and hud.mirror == mirror.get_texture(), "default mirror")
	_check(lens.get_cull_mask_value(1) and not lens.get_cull_mask_value(2), "mirror hides own car")
	_check(lens.get_world_3d() == race.get_world_3d(), "shared mirror environment")
	_profile.mirror = false
	_profile.update()
	race._visuals(1.0 / 60.0)
	_check(not hud.show_mirror and mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "disable mirror")
	_profile.mirror = true
	_profile.update()
	race._visuals(1.0 / 60.0)
	_check(hud.show_mirror and mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "full rate mirror")
	var approach := {"segment": int(race._sim.track.ramps[0]) - 2, "t": 0.5, "tangent": Vector2.UP}
	hud.approach(approach, Vector2.RIGHT * 25.0)
	_check(hud._to_lip in [4, 5] and not hud._on_pace, "sideways speed cannot clear a gap")
	hud.approach(approach, Vector2.UP * 20.0)
	_check(hud._on_pace and hud._target_speed == 47, "forward jump cue with hatchback assist")
	race._driver.mass = Data.cars.bison.mass
	hud.approach(approach, Vector2.UP * 12.0)
	_check(hud._on_pace and hud._target_speed == 43, "heavy car has a lower target")
	var built_in_target: float = hud._jumps[0].target
	hud._jumps[0].target = 10.4
	hud.approach(approach, Vector2.UP * 7.95)
	_check(not hud._on_pace and hud._target_speed == 29, "heavy car still needs minimum takeoff speed")
	hud._jumps[0].target = built_in_target
	race._driver.mass = Data.cars.sprint.mass
	_game._back()
	race._physics_process(1.0 / 60)
	_check(race._sim.frame.tick == race._sim.INTRO, "pause stops the solo clock")
	_game._back()
	var controls: Control = race.get_node("%Controls")
	controls._pointer(0, controls._areas.left.get_center(), true)
	controls._pointer(1, controls._areas.gas.get_center(), true)
	controls._pointer(2, controls.size * 0.5, true)
	controls.poll()
	_check(controls.axes.x < 0 and controls.axes.y == 1 and controls.drifting, "three independent touches")
	race._cycle()
	controls.poll()
	_check(controls.axes.x < 0 and controls.axes.y == 1, "camera keeps held inputs")
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	controls.poll()
	_check(controls.axes == Vector2.ZERO and not controls.drifting, "neutral when backgrounded")
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	controls.set_actions(Crew.LEFT | Crew.RIGHT | Crew.RECOVER)
	controls._pointer(0, controls._areas.gas.get_center(), true)
	controls._pointer(1, controls.size * 0.5, true)
	controls._pointer(2, controls._areas.right.get_center(), true)
	controls.poll()
	_check(controls.axes == Vector2.RIGHT and not controls.drifting, "touch role filters gas and drift")
	controls.set_actions(Crew.GAS | Crew.LEFT)
	controls._pointer(1, controls._areas.gas.get_center(), true)
	controls._pointer(0, controls._areas.brake.get_center(), true)
	controls.poll()
	_check(controls.axes == Vector2.DOWN, "unassigned brake cannot cancel gas")
	for i in 180:
		race._sim.step(Vector2.ZERO, false)
	_check(race._sim.frame.phase == "racing", "start")
	controls._pointer(0, controls._areas.reset.get_center(), true)
	race._recover()
	_check(race._driver.recoveries == 0, "recover requires permission")
	controls.set_actions(Crew.ALL)
	race._recover()
	_check(race._driver.recoveries == 1, "recover")
	var pilot := Pilot.new(1, 1, race._sim.track)
	var car: Dictionary = Data.cars[_profile.model]
	for i in race._sim.LAP_SECONDS * 60:
		var axes := pilot.input_for(race._driver, car, 1.0 / 60)
		race._sim.step(axes, false)
		if i % 6 == 0 or race._sim.frame.phase == "results":
			race._visuals(0.1)
			race._events()
		if race._sim.frame.phase == "results":
			break
	_check(race._finish.active and race._record and not race._results, "time trial finish shot before results")
	var final_tick: int = race._sim.frame.tick
	var finish_ms: int = race._driver.finish_ms
	var frames: int = race._tape.frames
	for i in 120:
		race._physics_process(1.0 / 60)
	_check(race._ending and not race._results, "time trial summary before standings")
	race._physics_process(3.)
	_check(race._sim.frame.tick == final_tick and race._driver.finish_ms == finish_ms and race._tape.frames == frames,
		"finish shot never extends the race or recording")
	_check(race._results and race._record and race._driver.finish_ms > 0, "finish")
	_check(race.get_node("%Panel").visible and not race.get_node("%HUD").visible, "scoreboard")
	var recording: Tape = race._tape
	race.get_node("%Panel").retry.emit()
	while _game._opening:
		await process_frame
	_check(_game._race and _game._race._sim.frame.tick <= 3, "retry")
	_wipeout(_game._race)
	var old_hud: Control = _game._race.get_node("%HUD")
	_game._race.quit_race.emit()
	old_hud._rank = Rect2()
	_profile.changed.emit()
	_check(not old_hud.is_inside_tree() and old_hud._rank == Rect2(), "ignore layout after quitting")
	_check(not _game._race and menu.visible, "quit")
	_game._back()
	_game._online_menu()
	_check(_game._lobby.visible, "invite form")
	_game._back()
	_check(not _game._lobby and menu.visible, "main menu")
	await _studio_clocks(menu, recording)
	_replay()
	await process_frame
	if _errors == 0:
		print("Scene and playback tests passed")
	quit(1 if _errors else 0)


func _studio_clocks(menu: Control, recording: Tape) -> void:
	var custom := {"countdown": 5, "limit": 30}
	menu._options.start_rules = custom
	menu._studio()
	for mode in ["Replays", "Workshop"]:
		menu.find_child(mode, true, false).pressed.emit()
		if mode == "Replays":
			_game._library.challenge.emit(recording, 1)
		else:
			_game._workshop._test_drive()
		while _game._opening:
			await process_frame
		var race: Node = _game._race
		race.set_physics_process(false)
		race._skip_intro()
		_check(race._sim.frame.time_ms == -3000, "default countdown in " + mode)
		for i in race._sim.COUNTDOWN - race._sim.frame.tick:
			race._sim.step(Vector2.ZERO, false)
		_check(race._sim.frame.remaining_ms == 360000, "default race limit in " + mode)
		race.quit_race.emit()
		_game._back()
		await process_frame
	_check(menu.race_config().get("start_rules") == custom, "Studio leaves Solo settings intact")


func _wipeout(race: Node) -> void:
	race.set_physics_process(false)
	race._skip_intro()
	var fleet := race.get_node("Fleet")
	var driver: Dictionary = race._driver
	var car: Node3D = fleet.vehicles[driver.id]
	var bounced := false
	for i in 180:
		race._sim.step(Vector2.ZERO, false)
	for i in 300:
		race._sim.step(Vector2(-1 if i >= 32 else 0, 1), false)
		var altitude: float = driver.y
		race._visuals(1.0 / 60.0)
		_check(car.transform.is_finite() and driver.y == altitude, "visual pose leaves simulation intact")
		if fleet._bounces.has(driver.id):
			var center: Vector3 = car.position + car.basis.y * fleet.CENTER_HEIGHT
			var surface: Dictionary = race.circuit.valley_surface(center)
			_check(center.y >= surface.position.y, "tumble above terrain")
			bounced = true
		if driver.recoveries:
			break
	_check(bounced and driver.recoveries == 1 and fleet._bounces.is_empty(), "bounce and recover")
	var props = race.circuit.props
	props.step(2.0)
	var prop = props._cells.values().front().front()
	props.knock(prop.rest.origin, Vector3.RIGHT * 14.0)
	_check(prop.age == 0.0, "knock loose scenery aside")
	props.step(2.0)
	_check(props._moving.is_empty() and prop.age < 0, "restore scenery for the next lap")


func _replay() -> void:
	var ghost := Ghost.new("tide", 1)
	var file := "user://test-ghost-%d.bin" % OS.get_process_id()
	ghost._filename = file
	var s := {"x": 1.0, "z": 0.0, "yaw": PI - 0.1, "recoveries": 0, "finish_ms": 0,
		"y": 0.0, "pitch": 0.0, "air": 0.0, "fall": 0.0}
	ghost.record(s, 0)
	s.x = 5
	s.y = 1.0
	s.air = 0.1
	s.yaw = -PI + 0.1
	ghost.record(s, 100)
	s.recoveries = 1
	s.x = 50
	ghost.record(s, 200)
	ghost.write("grt")
	_check(ghost.read(), "load ghost")
	var pose := ghost.at(50)
	_check(is_equal_approx(pose.y, 0.5) and is_equal_approx(pose.air, 0.05), "airborne ghost")
	_check(is_equal_approx(pose.x, 3) and absf(absf(pose.yaw) - PI) < 0.01, "pose interpolation")
	_check(ghost.at(150).x == 5.0 and ghost.at(200).x == 50.0, "teleport at the recovery time")
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string("incomplete ghost")
	broken.close()
	_check(not ghost.read(), "reject corrupt replay")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _check(condition: bool, description: String) -> void:
	if not condition:
		push_error("Play check failed at " + description)
		_errors += 1
