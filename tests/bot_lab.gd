extends SceneTree
## Navigate the actual menus, loader, cameras and podium without a study or a network.
const Heat := preload("res://client/lab/exhibition.gd")
const ExhibitionRace := preload("res://client/lab/exhibition_race.gd")
const Archive := preload("res://client/game/archive.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Library := preload("res://client/replay/library.gd")
const LabSectors := preload("res://client/ui/lab_sectors.gd")
const Packs := preload("res://tests/stage2_policy.gd")
const Presets := preload("res://client/game/race_presets.gd")
const Guide := preload("res://client/ui/field_guide.gd")
var _profile: Node
var _game: Node
var _menu: Control
var _lab: Control
var _before: PackedByteArray
var _failures := 0


class InvalidDriver extends Heat.Policy:
	func predict(_obs: PackedFloat32Array) -> PackedFloat32Array:
		return PackedFloat32Array([NAN])


func _initialize() -> void:
	create_timer(140.).timeout.connect(func(): push_error("Bot Lab timed out"); quit(1))
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error("Bot Lab: " + detail)
		_failures += 1


func _capture(stage: String) -> void:
	if not OS.get_cmdline_user_args().has("--captures") or DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "user://bot-lab-" + stage + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "capture " + stage)


func _run() -> void:
	seed(414)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.tutorial_seen = true
	_profile.check_updates = false
	_profile.reduced_motion = true
	_profile.track = "neon"
	_profile.model = "sprint"
	_profile.quick_race = Presets.starters()[0].options.duplicate(true)
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	_check(OS.has_feature("web") or OS.get_user_data_dir().get_file() == "Slimmy Drift Bot Lab",
		"separate desktop saves")
	_menu = _game.get_node("Menu")
	await process_frame
	_before = Archive.pack(Archive.collect(_profile))
	await _capture("home")
	var entry := _menu.find_child("BotLab", true, false)
	entry.grab_focus()
	_game._gamepad._press(_menu, JOY_BUTTON_A)
	await process_frame
	_lab = _game._lab
	_check(_lab and _game._controller_screen() == _lab and not _game._can_prompt(), "topmost setup")
	await _capture("setup")
	await _settings()
	await _watch()
	await _paired()
	await _drive()
	await _duels()
	_check(_before == Archive.pack(Archive.collect(_profile)), "no changes to profile, records or progression")
	_check(root.get_node("GameSession").state == "idle", "no room")
	_game._back()
	await process_frame
	_check(_game._lab == null and entry.has_focus() and _game._controller_screen() == _menu, "home focus")
	entry.pressed.emit()
	await process_frame
	_check(_game._lab.draft.policy.revision.is_empty() and _game._lab.draft.track == "tide", "forget pack on close")
	_game._back()
	_menu.find_child("Solo", true, false).pressed.emit()
	_check(_menu._page == "solo" and _menu.selected_track() == "neon", "separate Solo setup")
	_game.queue_free()
	for player: AudioStreamPlayer in root.get_node("Sound").find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	for i in 6:
		await process_frame
	print("Bot Lab menus, import, races, spectator and save isolation: %d failures" % _failures)
	quit(int(_failures > 0))


func _settings() -> void:
	var draft: Heat.Draft = _lab.draft
	_check(draft.mode == Heat.Mode.WATCH and draft.pace and "Untrained" in _lab._info.text, "honest demo")
	var touch: int = _profile.touch
	_profile.touch = 1
	_lab.refresh()
	_check("Fast finish" in _lab._tip.text and "Tab" not in _lab._tip.text, "touch spectators get tap controls")
	_profile.touch = touch
	_lab.refresh()
	var help := _lab.find_child("LabGuide", true, false)
	help.grab_focus()
	help.pressed.emit()
	await process_frame
	var guide: Guide = _game._controller_screen()
	_check(guide._heading.text == "Bot Lab" and "Speed Demon" in guide._advice.text, "contextual help")
	await _capture("guide")
	_game._back()
	await process_frame
	_check(help.has_focus() and _game._controller_screen() == _lab, "guide returns to setup")
	_game._gamepad._press(_lab, JOY_BUTTON_RIGHT_SHOULDER)
	_check(draft.mode == Heat.Mode.DUEL and _lab.gamepad_default().has_focus(), "wrap mode with shoulder")
	_lab._modes[Heat.Mode.PRO].pressed.emit()
	_check(not _lab._cars[Heat.Seat.BOT].is_visible_in_tree(), "Pro alone")
	_lab._modes[Heat.Mode.BOTH].pressed.emit()
	_lab.draft.track = "stomach"
	_lab.draft.models[Heat.Seat.YOU] = "evo"
	_lab._transfer._accept(Packs.actor("ppo-speed", {"profile": "least_cautious", "diagnostic": true}))
	await _capture("long-names")
	_lab._demo.pressed.emit()
	_lab.draft.models[Heat.Seat.YOU] = "grt"
	_lab.refresh()
	_lab.find_child("BrowseCircuits", true, false).pressed.emit()
	await process_frame
	var tracks: Control = _lab.picker
	_check(tracks == _game._controller_screen() and tracks._cards.size() == Data.tracks.size()
		and not tracks._favorite.visible, "catalog circuits only")
	tracks._preview("mesa")
	tracks._direction.pressed.emit()
	tracks._apply.pressed.emit()
	await process_frame
	_check(draft.track == "mesa" and draft.reverse and _lab._track.has_focus(), "route and focus")
	_lab._cars[Heat.Seat.PRO].pressed.emit()
	await process_frame
	_check(_lab.picker == _game._controller_screen() and not _lab.picker._favorite.visible
		and _lab.picker.preview_paint == Heat.PAINTS[Heat.Seat.PRO], "temporary garage")
	_lab.picker._preview("tofu")
	_lab.picker._apply.pressed.emit()
	await process_frame
	_check(draft.models == ["grt", "grt", "tofu"] and _lab._cars[Heat.Seat.PRO].has_focus(), "independent vehicle")
	_lab._cars[Heat.Seat.BOT].pressed.emit()
	_lab.picker._preview("bus")
	_game._back()
	_check(_lab.picker == null and draft.models[Heat.Seat.BOT] == "grt", "cancel car preview")
	_lab._traffic.pressed.emit()
	_lab.find_child("Swap", true, false).pressed.emit()
	_check(not draft.pace and draft.slots() == "210" and _lab._lanes[Heat.Seat.PRO].text == "Left", "swap bots")
	await _capture("both")
	_lab._match.pressed.emit()
	_check(draft.models == ["grt", "grt", "grt"], "one-click matching")
	_lab._pace.pressed.emit()
	_lab._modes[Heat.Mode.WATCH].pressed.emit()
	_lab._cars[Heat.Seat.PRO].pressed.emit()
	_lab.picker.picked.emit("tofu")
	_import()
	var loading := _game.get_node("%Loading")
	_lab._start.pressed.emit()
	_check(loading.visible and _game._controller_screen() == loading and _game._opening, "loader takes control")
	_check(_game._stage.warm_models == ["grt", "tofu"] and _game._stage.reverse, "stage exact grid")
	_game._back()
	await process_frame
	_check(_lab.visible and draft.track == "mesa" and draft.reverse and not _game._series
		and not _game._stage and not _game._opening and _lab._start.has_focus(), "cancel returns to draft")


func _import() -> void:
	var path := "user://synthetic-%d.sdbot" % OS.get_process_id()
	var file := Packs.actor("ppo-line", {"diagnostic": true})
	_check(Library.write_file(path, file) == OK, "write temporary fixture")
	_lab._transfer._picked(path, PackedByteArray())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var policy: Heat.Policy = _lab.draft.policy
	_check(policy.diagnostic and "Diagnostic" in _lab._info.text and _lab._demo.visible, "diagnostic detail")
	_check("Speed Demon" not in _lab._modes[Heat.Mode.DUEL].text, "diagnostic stays distinct from selection")
	file[-1] ^= 1
	_lab._transfer._accept(file)
	_check(_lab.draft.policy == policy and "unchanged" in _lab._tip.text, "damaged import preserves model")
	file.resize(Heat.Policy.MAX_BYTES + 1)
	_lab._transfer._accept(file)
	_check(_lab.draft.policy == policy and ".sdbot" in _lab._tip.text and "32 KiB" in _lab._tip.text, "size error")
	_lab._demo.pressed.emit()
	_check(_lab.draft.policy.revision.is_empty() and not _lab._demo.visible, "unload")


func _grid() -> Node:
	while _game._opening:
		await process_frame
	var race: Node = _game._race
	race.set_physics_process(false)
	_check(race._sim is ExhibitionRace and not race.online and not _lab.visible, "staged exhibition")
	_check(not race._eligible() and not race._ghost and not race._tape and not race.couch, "no records or tape")
	_check(not race._watch.visible, "camera tools hidden during intro")
	race._flight.skip_requested.emit()
	while race._sim.frame.phase == "countdown":
		race._sim.step(Vector2.ZERO, false)
	race._physics_process(1. / 60.)
	return race


func _key(race: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	_send(race, event)


func _button(race: Node, code: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	_send(race, event)


func _send(race: Node, event: InputEvent) -> void:
	event.pressed = true
	race.set_physics_process(true)
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	race.set_physics_process(false)


func _watch() -> void:
	_lab._start.pressed.emit()
	var race := await _grid()
	var sim: ExhibitionRace = race._sim
	_check(race._id == 0 and race._driver.id == 0 and race._view.id == 1 and not race._actions
		and sim.human_count == 0 and sim.cars.size() == 2, "observer without a seat or room actions")
	_check(race._watch.visible and not race.get_node("%Controls")._enabled
		and race.get_node("%HUD").spectating and race._watch._fast.visible, "offline spectator toolbar")
	_check(race._watch._result.text == "Stock plan", "guarded start uses the base pilot")
	race._recover()
	race._honk()
	_check(sim.cars[0].recoveries == 0 and sim.cars[0].honks == 0 and sim.cars[0].tune == 0, "no driver input")
	for i in 100:
		sim.step(Vector2.ZERO, false)
	race._physics_process(1. / 60.)
	await _capture("watch")
	_key(race, KEY_RIGHT)
	_check(race._view.id == 2 and race._watch._name.text == "Pro" and not race._broadcast.enabled, "manual camera")
	race._physics_process(sim.STEP)
	_check(race._watch._result.text == "Original Quick Pro", "readout follows the manual camera")
	_key(race, KEY_TAB)
	_check(race._broadcast.enabled, "auto camera")
	race._watch._previous.pressed.emit()
	_check(race._view.id == 1 and race._driver.id == 0, "touch camera leaves identity intact")
	_button(race, JOY_BUTTON_RIGHT_SHOULDER)
	_check(race._view.id == 2 and not race._broadcast.enabled, "controller camera change")
	_button(race, JOY_BUTTON_Y)
	_check(race._broadcast.enabled, "controller director")
	_button(race, JOY_BUTTON_A)
	_check(sim.fast_finish, "controller fast finish")
	_button(race, JOY_BUTTON_A)
	_key(race, KEY_SPACE)
	var tick := int(sim.frame.tick)
	race._physics_process(1. / 60.)
	_check(sim.fast_finish and sim.frame.tick > tick + 1, "fast watch")
	race._watch._fast.pressed.emit()
	_check(not sim.fast_finish, "watch live")
	race._cycle()
	_check(race.get_node("Chase").mode_override == (_profile.camera + 1) % 4, "temporary camera")
	_game._back()
	var panel := race.get_node("%Panel")
	tick = sim.frame.tick
	race._physics_process(1. / 60.)
	_check(race._paused and tick == sim.frame.tick and _game._controller_screen() == panel, "pause freezes both bots")
	panel.resume.emit()
	_complete(race)
	_check(panel._pages.size() == 1 and "Untrained" in panel._hint.text and panel._exit.text == "Bot Lab",
		"observer finish with driver identity")
	_check("(reverse)" in panel._hint.text, "board identifies reverse route")
	_check(not panel.find_child("SwapLanes", true, false), "different cars cannot form a matched pair")
	await _board_layout(panel)
	await _capture("standings")
	panel._rematch.pressed.emit()
	race = await _grid()
	_check(race._id == 0 and race._sim != sim and race._sim.track.reverse and race._sim.players[1].car == "tofu"
		and race._sim.cars[0]._start_place == 2, "fresh rematch preserves settings")
	race.toggle_pause()
	race.get_node("%Panel").leave.emit()
	await process_frame
	_check(_lab.visible and _lab._start.has_focus() and not _game._race, "pause to setup")


func _readout(bar: Control) -> void:
	var draft := Heat.Draft.new()
	_check(draft.policy.read(Packs.actor("ppo-line")) == OK, "readout fixture")
	var pilot := ExhibitionRace.new(Heat.new(draft)).challenger
	pilot.speed_bias = -.08
	pilot.line_offset = .75
	bar.lab_driver(pilot)
	_check(bar._result.text == "Target -8.0%  Line +0.75 m", "tactical request units and signs")
	await _fits_readout(bar._result)
	await _capture("target")
	_check(draft.policy.read(Packs.actor("direct")) == OK, "direct readout fixture")
	pilot.direct_axes = Vector2(-1., -1.)
	pilot.handbrake = true
	bar.lab_driver(pilot)
	_check(bar._result.text == "L 100%  Brake 100%  Drift", "direct readout and handbrake")
	await _fits_readout(bar._result)
	pilot.direct_axes.x = 1.
	bar.lab_driver(pilot)
	_check(bar._result.text.begins_with("R 100%"), "right steering")
	await _fits_readout(bar._result)
	pilot.direct_axes.x = 0.
	bar.lab_driver(pilot)
	_check(bar._result.text.begins_with("Center"), "straight steering")
	await _fits_readout(bar._result)
	pilot.direct_axes = Vector2(0., .5)
	pilot.handbrake = false
	bar.lab_driver(pilot)
	_check("Gas 50%" in bar._result.text and not "Drift" in bar._result.text, "release handbrake")
	pilot.degraded = true
	bar.lab_driver(pilot)
	_check(bar._result.text == "Stock fallback", "failed action clears direct readout")


func _fits_readout(label: Label) -> void:
	await process_frame
	var font := label.get_theme_font("font")
	var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	_check(label.size.x >= width, "readout fits: %s vs %s" % [label.size.x, width])
	_check(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= 168., "narrow readout: " + label.text)


func _finish_frame(race: Node, second := false) -> void:
	# A synthetic final frame exercises both podium paths without a lap evaluation.
	var frame: Dictionary = race._sim.frame
	frame.time_ms = 123000
	frame.phase = "results"
	for car in frame.cars:
		car.place = frame.cars.size() + 1 - car.id
		car.finish_ms = 120000 + car.place * 1000
		if second:
			car.place = car.id
			car.finish_ms = 120500 if car.id == 1 else 122200
		car.progress = 1.
		race._sim._launches[car.id] = race._sim.track.ramps.size()
		var times: PackedInt32Array = race._sim.crossings[car.id]
		for i in Drive.GATES:
			times.append(roundi(car.finish_ms * (i + 1) / float(Drive.GATES)))
		if car.place == 2:
			times[2] -= 400
		if car.place == 3:
			car.finish_ms = -1
			times.resize(4)
	race._events()
	race._show_results()
	race._physics_process(3.)


func _complete(race: Node) -> void:
	_finish_frame(race)
	var panel := race.get_node("%Panel")
	var sectors := panel.find_child("Sectors", true, false)
	_check(sectors.get_child(9).text.begins_with("Pro") and sectors.get_child(10).text == "15.125"
		and sectors.get_child(19).text == "15.250", "splits follow standings")
	_check(sectors.get_child(9).text.ends_with("Left") and sectors.get_child(18).text.ends_with("Right")
		and sectors.get_child(21).text == "14.850" and sectors.get_child(21).tooltip_text.begins_with("Fastest")
		and sectors.get_child(12).tooltip_text.is_empty(), "lane and quickest sector follow the right driver")
	if race._sim.cars.size() == 3:
		_check(sectors.get_child(-1).text == "—" and sectors.get_child(31).text == "15.375", "partial DNF")
	_check(race._results and panel.visible and not panel._save.visible and not panel._replay.visible
		and not panel._highlight.visible and race.series.recap.current.is_empty(), "standings without replay or recap")
	_check(_before == Archive.pack(Archive.collect(_profile)), "profile untouched after finish")


func _paired() -> void:
	_lab._match.pressed.emit()
	_lab._transfer._accept(Packs.actor("ppo-line", {"profile": "least_cautious"}))
	_lab._start.pressed.emit()
	var race := await _grid()
	var driver: Heat.Policy = race._sim.challenger.policy
	_check(race._watch._name.text == "Speed Demon", "selected opponent on camera")
	await _capture("selected")
	await _readout(race._watch)
	_complete(race)
	var panel := race.get_node("%Panel")
	var swap := panel.find_child("SwapLanes", true, false)
	_check(swap != null and not panel.find_child("BothLanes", true, false), "offer a matched run")
	await _capture("swap")
	swap.grab_focus()
	_game._gamepad._press(panel, JOY_BUTTON_A)
	race = await _grid()
	_check(race._sim.challenger.policy == driver and race._sim.track.reverse
		and race._sim.cars[0]._start_place == 1 and not _lab.draft.swapped, "swap only the starting lanes")
	_finish_frame(race, true)
	panel = race.get_node("%Panel")
	var paired := panel.find_child("BothLanes", true, false)
	_check(paired and not panel.find_child("SwapLanes", true, false), "second finish shows combined times")
	_check(panel.find_child("Headline", true, false).text == "Second race complete!", "distinct second heat")
	_check(panel.find_child("Winner", true, false).title == "RACE 2 WINNER", "podium names the second heat")
	_check(panel.find_child("Headline", true, false).get_parent().get_child(-1).text
		== "Both lanes   ·   Speed Demon by 0.700 s", "heading gives the aggregate result")
	var values := []
	for cell in paired.get_children():
		values.append(cell.text)
	_check(values.slice(5) == [
		"Speed Demon", "2:00.500", "2:02.000", "4:02.500", "—",
		"Pro", "2:01.000", "2:02.200", "4:03.200", "+0.700",
	], "both lanes follow the driver when the finishing order flips")
	_check("Speed Demon" in paired.get_child(8).tooltip_text, "fastest across both starts")
	await _board_layout(panel)
	await _capture("paired")
	panel._rematch.pressed.emit()
	_check(_game._series.previous_ms.is_empty() and _game._opening, "ordinary rematch clears comparison")
	race = await _grid()
	race._sim.reset_car(1)
	_finish_frame(race)
	panel = race.get_node("%Panel")
	_check(not panel.find_child("BothLanes", true, false) and not panel.find_child("SwapLanes", true, false)
		and "No comparison" in panel._hint.text, "a reset leaves the race standings and explains the missing pair")
	await _board_layout(panel)
	panel._exit.pressed.emit()
	await process_frame
	_check(_lab.visible and _lab.draft.policy == driver and not _lab.draft.swapped, "return to swapped grid")
	_lab.find_child("Swap", true, false).pressed.emit()
	_compare_totals()


func _compare_totals() -> void:
	var rows: Array[Dictionary] = [
		{"name": "Pro", "start_place": 1, "crossings": [], "time_ms": 120000, "previous_ms": 122000},
		{"name": "Speed Demon", "start_place": 2, "crossings": [], "time_ms": 121000, "previous_ms": 120000},
	]
	for tie in [false, true]:
		if tie:
			rows[1].previous_ms += 1000
		var table := LabSectors.new(rows)
		var times := table.get_node("BothLanes")
		if tie:
			_check(LabSectors.combined_result(rows).ends_with("Tie"), "a tie has no overall winner")
			_check(times.get_child(9).text == "Tie" and times.get_child(14).text == "Tie"
				and times.get_child(13).tooltip_text.is_empty(), "identical totals do not award a lead")
		else:
			_check(LabSectors.combined_result(rows).ends_with("Speed Demon by 1.000 s"), "second race runner-up wins overall")
			_check(times.get_child(9).text == "+1.000" and "Speed Demon" in times.get_child(13).tooltip_text,
				"second heat winner can lose on combined time")
		table.free()


func _board_layout(panel: Control) -> void:
	for i in 4:
		await process_frame
	var hint: Label = panel._hint
	_check(hint.is_visible_in_tree() and hint.get_visible_line_count() == hint.get_line_count()
		and hint.size.y >= hint.get_line_height(), "route and driver summary is readable")
	var sectors: GridContainer = panel.find_child("Sectors", true, false)
	for cell: Label in sectors.get_children():
		var font := cell.get_theme_font("font")
		var width := font.get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cell.get_theme_font_size("font_size")).x
		_check(cell.size.x >= width, "clipped sector label: " + cell.text)
	_check(panel.get_global_rect().encloses(panel._card.get_global_rect()), "standings fit on screen")


func _drive() -> void:
	_lab._modes[Heat.Mode.BOTH].pressed.emit()
	_lab._direction.pressed.emit()
	_lab._traffic.pressed.emit()
	_lab._transfer._accept(Packs.actor("clone", {"diagnostic": true}))
	await _capture("import")
	_lab._start.pressed.emit()
	var race := await _grid()
	_check(race._id == 1 and race._driver == race._view and race._sim.cars.size() == 3 and not race._watch.visible
		and race.get_node("%Controls")._enabled and not race._sim.solo_pace, "human driving with contact")
	_check(race._sim.challenger.policy == _lab.draft.policy and race._sim.players[2].name == "Pro", "loaded rival")
	race._recover()
	race._honk()
	_check(race._driver.recoveries == 1 and race._driver.honks == 1 and race._sim.cars[1].recoveries == 0,
		"recover and horn on the local car only")
	_complete(race)
	var panel := race.get_node("%Panel")
	_check("Diagnostic" in panel._hint.text and "Contact" in panel._hint.text, "identified diagnostic board")
	_check(not panel.find_child("SwapLanes", true, false), "no paired runs in Contact")
	await _board_layout(panel)
	await _capture("contact")
	panel._exit.pressed.emit()
	await process_frame
	_check(_lab.visible and _lab.draft.policy.diagnostic and _game._series == null, "preserve active pack")


func _duels() -> void:
	var handheld: bool = _profile.handheld
	_profile.handheld = true
	_lab._track.pressed.emit()
	_lab.picker.selected.emit("port", false)
	_lab._modes[Heat.Mode.PRO].pressed.emit()
	_lab._start.pressed.emit()
	var race := await _grid()
	_check(not race._sim.challenger and race._sim.players[1].name == "Pro" and race.circuit._hazards._active,
		"original Pro with moving hazards")
	race.toggle_pause()
	race.get_node("%Panel").retry.emit()
	race = await _grid()
	_check(not race._sim.challenger and race._sim.cars.size() == 2, "restart Pro duel")
	_human_finish(race)
	race.get_node("%Panel")._exit.pressed.emit()
	await process_frame
	_profile.handheld = handheld
	_lab._modes[Heat.Mode.DUEL].pressed.emit()
	_lab._pace.pressed.emit()
	_lab._transfer._accept(Packs.actor("ppo-speed"))
	_check(_lab._modes[Heat.Mode.DUEL].text == "Race Speed Demon" and "Selected" in _lab._info.text,
		"selected actor has a distinct race button")
	_lab._start.pressed.emit()
	race = await _grid()
	_check(not race.circuit._hazards._active and race._sim.challenger and race._sim.players[1].name == "Speed Demon",
		"selected actor duel with hazard visuals disabled")
	race._sim.challenger.policy = InvalidDriver.new()
	for i in Heat.Policy.TICKS:
		race._physics_process(1. / 60.)
	_check(race.get_node("%HUD").display_name(2) == "Stock fallback" and "Discard" in race._sim.summary(),
		"visible fallback status")
	race._sim.frame.tick = race._sim._frame_limit - 1
	race._physics_process(1. / 60.)
	race._physics_process(3.)
	var panel := race.get_node("%Panel")
	_check(panel.visible and "Stock fallback" in panel._hint.text and "Discard" in panel._hint.text,
		"timeout retains fallback warning")
	await _board_layout(panel)
	panel._exit.pressed.emit()
	await process_frame


func _human_finish(race: Node) -> void:
	var sim: ExhibitionRace = race._sim
	var car: Dictionary = race._driver
	var path: PackedVector2Array = sim.track.path
	var ahead := (path[1] - path[-1]).normalized()
	var point := path[0] - ahead * .1
	car.x = point.x
	car.z = point.y
	car.y = sim.track.heights[0]
	car.yaw = atan2(-ahead.x, -ahead.y)
	car.vx = ahead.x * 20.
	car.vz = ahead.y * 20.
	car.near = Drive.road_project(car, sim.track)
	car._previous = Drive.progress(path, car.near)
	car._gates = Drive.GATES
	car._race_ticks = 4800
	sim.frame.tick = sim.COUNTDOWN + car._race_ticks
	for i in range(1, Drive.GATES):
		sim.crossings[car.id].append(i * 10000)
	race._physics_process(sim.STEP)
	var time: int = car.finish_ms
	_check(time > 80000 and sim.frame.resolving and race._finished and not race._results, "human finishes first")
	for i in 135:
		race._physics_process(sim.STEP)
	_check(race._watch.visible and race._view.id == 2 and race._watch._name.text == "Pro"
		and not race.get_node("%Controls")._enabled, "watch Pro after finishing")
	_check("You" in race._watch._result.text, "a finisher keeps their own result while watching")
	_key(race, KEY_SPACE)
	_check(sim.fast_finish and sim.frame.remaining_ms > 200000, "fast finish without shortening the deadline")
	sim.frame.tick = sim._frame_limit - 1
	race._physics_process(sim.STEP)
	race._physics_process(3.)
	_check(race._results and not race._record and car.finish_ms == time and race._driver.id == 1
		and sim.cars[1].finish_ms == -1, "spectating preserves the human finish without rewards")
