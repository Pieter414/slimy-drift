extends SceneTree
## End-to-end offline navigation. Exercise real controllers, simulation ticks,
## courses and replay playback without ever saving to a developer's library.
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Awards := preload("res://client/game/awards.gd")
const Series := preload("res://client/game/series.gd")
const Couch := preload("res://client/driving/couch.gd")
const Local := preload("res://client/driving/local_race.gd")
const Tape := preload("res://client/replay/tape.gd")
var _app: Node
var _menu: Control
var _profile: Node
var _failed := false


func _initialize() -> void:
	create_timer(80).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error("Offline event failed at " + what)
		_failed = true


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.tutorial_seen = true
	_profile.track = "aurora"
	_profile.laps = 2
	_profile.rivals = 0
	root.size = Vector2i(1152, 720)
	_app = load("res://client/main.tscn").instantiate()
	root.add_child(_app)
	_menu = _app.get_node("Menu")
	await _navigation()
	_series()
	_survival()
	await _split()
	await _shared()
	await _replay()
	_app.queue_free()
	await process_frame
	await process_frame
	if not _failed:
		print("Offline GP, survival, awards, split controls, local swap, crash cam, playback and friend challenge passed")
	quit(1 if _failed else 0)


func _fits(label: String) -> void:
	await process_frame
	await process_frame
	var card: Control = _menu.get_node("%Card")
	var rect := card.get_global_rect()
	_check(rect.position.y >= 0 and rect.end.y <= 720 and rect.end.x <= 1152, label + " card bounds " + str(rect))


func _navigation() -> void:
	await _fits("home")
	_menu.garage()
	await _fits("garage")
	for index in [0, 3]:
		_menu._book(index)
		_check(_menu._page == "book", "garage sections")
		await _fits("driver book")
		_menu.gamepad_cycle(1)
		_app._back()
		_check(_menu._page == "garage", "garage restored")
	_menu.back()
	_menu._solo()
	await _fits("solo")
	_menu._plan_cup()
	_menu.planner._size(1)
	_menu.planner.applied.emit([])
	_check(_menu.race_config().rounds == 5 and not _menu.race_config().schedule, "random order keeps the GP length")
	_menu._options.rounds = 1
	_menu._edit_rules()
	_check(_app._controller_screen() == _menu.picker, "rule picker receives input")
	_menu.picker._toggle(6)
	_app._back()
	_check(_menu.race_config().mods == 0, "cancel leaves race unchanged")
	_menu.back()


func _series() -> void:
	var config: Dictionary = _menu.race_config()
	var roster := {1: {"id": 1, "name": "A", "car": "bison"}, 2: {"id": 2, "name": "B", "car": "rocket"}}
	for count in [1, 3, 5, 10]:
		config.rounds = count
		var event := Series.new(config)
		_check(event.course().id == _profile.track, "selected opener")
		var played := {}
		for i in count:
			_check(not event.course().id in played, "unique GP round")
			played[event.course().id] = true
			_check(not event.advance(), "no advance before results")
			var winner := {
				"id": 1, "place": 1, "finish_ms": 30000, "victims": 1, "contacts": 4,
				"airtime_ms": 2100, "honks": 3, "drift_ms": 5200, "comeback": 1, "recoveries": 2,
			}
			var out := {"id": 2, "place": 2, "finish_ms": -1}
			var cars := [out, winner]
			var awards := Awards.tally(cars, roster)
			_check(awards.size() == 8 and awards[7].name == "A", "all eight race awards")
			event.score(cars, roster)
			var cup := event.score(cars, roster)
			if count > 1:
				_check(cup.standings[0].points == 25 * (i + 1) and cup.standings[1].points == 0, "idempotent scoring")
			_check(event.advance() == (i + 1 < count), "series completion")


func _survival() -> void:
	var config: Dictionary = _menu.race_config()
	var saved: String = config.drivers[0].car
	var event := Local.new(Data.route("caldera", true), 1, config.drivers[0], 2, 1, true,
		{"mods": Rules.DEATH | Rules.GARAGE | Rules.REVERSE})
	_check(saved == config.drivers[0].car and event.players[0].car != event.players[1].car, "random garage is temporary")
	event.frame.phase = "racing"
	event.frame.tick = Local.COUNTDOWN + 1799
	event.step(Vector2.ZERO, false)
	_check(event.cars[2].finish_ms < 0 and event.cars[2].place == 3, "first knockout")
	event.frame.tick += 1799
	event.step(Vector2.ZERO, false)
	_check(event.frame.phase == "results" and event.cars[0].finish_ms == 60000, "last survivor")
	_check(event.cars[1].place == 2 and event.cars[2].place == 3, "elimination order")


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.pressed = down
	event.keycode = code
	event.physical_keycode = code
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _launch() -> Node:
	_app._begin(false)
	return await _loaded()


func _loaded() -> Node:
	while _app._opening:
		await process_frame
	var race: Node = _app._race
	race.set_physics_process(false)
	if not race.watching_replay():
		race._skip_intro()
		race._sim.frame.tick = Local.COUNTDOWN - 1
		race._physics_process(Local.STEP)
	return race


func _split() -> void:
	_menu._couch()
	await _fits("local play")
	var setup: Control = _menu.get_node("%Page").get_child(1)
	setup._change_count(1)
	setup._change_count(1)
	await _fits("four players")
	setup._change_count(1)
	setup._devices.assign([Couch.WASD, Couch.ARROWS])
	setup._refresh()
	setup._accept()
	_menu._edit_rules()
	_menu.picker._draft.mods = Rules.WEATHER | Rules.REVERSE | Rules.TINY
	_menu.picker._draft.rounds = 3
	_menu.picker._save()
	var race := await _launch()
	var opener: String = race._sim.track.id
	_check(race._split.visible and not race.get_node("%HUD").visible and root.disable_3d, "two active views")
	_check(race._weather and race._sim.track.reverse and race.get_node("Fleet").size_factor < 1, "modifiers active")
	_key(KEY_W, true)
	_key(KEY_LEFT, true)
	_key(KEY_COMMA, true)
	race._physics_process(Local.STEP)
	_check(race._sim._inputs[0] == Vector2.DOWN and race._sim._inputs[1] == Vector2.LEFT, "independent inputs")
	_check(race._sim.cars[1].honks == 1 and race._driver.honks == 0, "independent horns")
	for code in [KEY_W, KEY_LEFT, KEY_COMMA]:
		_key(code, false)
	race._driver._finish_tick = 2.
	Local._finish(race._driver, 34)
	race._physics_process(Local.STEP)
	_check(not race._sim.frame.resolving and not race._results, "other player still racing")
	race._sim.cars[1]._finish_tick = 3.
	Local._finish(race._sim.cars[1], 50)
	race._physics_process(Local.STEP)
	race._physics_process(3.)
	_check(race._results and race.series.standings[0].points == 25, "first round recorded")
	_app._restart()
	race = await _loaded()
	_check(race._sim.track.id != opener and race.series.current == 1, "second GP course loaded")
	_app._restart()
	race = await _loaded()
	_check(race.series.current == 1 and race.series.standings[0].points == 25, "restarting before finish")
	_app._quit_race()
	_check(not root.disable_3d and _menu._local, "split exit restores viewport and setup")


func _shared() -> void:
	_menu.back()
	var setup: Control = _menu.get_node("%Page").get_child(1)
	setup._toggle()
	setup._accept()
	_menu._edit_rules()
	_menu.picker._draft.mods = 0
	_menu.picker._draft.rounds = 1
	_menu.picker._draft.swap = true
	_menu.picker._save()
	var race := await _launch()
	_check(race._sim.cars.size() == 1 and race._radio != null, "two seats share one race car")
	_key(KEY_LEFT, true)
	_key(KEY_W, true)
	race._physics_process(Local.STEP)
	_check(race._sim._inputs[0] == Vector2(-1, 1), "each owns three controls")
	race._driver.swap_tick = race._sim.frame.tick + 180
	race._sync_radio()
	_check(race._radio.visible, "swap warning")
	race._sim.frame.tick += 179
	race._physics_process(Local.STEP)
	_check(race._sim._inputs[0] == Vector2.ZERO and not race._radio.visible, "old input released")
	_key(KEY_W, false)
	_key(KEY_LEFT, false)
	_key(KEY_UP, true)
	_key(KEY_A, true)
	race._physics_process(Local.STEP)
	_check(race._sim._inputs[0] == Vector2(-1, 1), "new roles active")
	_key(KEY_UP, false)
	_key(KEY_A, false)
	var trio := Couch.new([-1, -2, 0], true)
	var roles := trio.masks.duplicate()
	for i in 3:
		_check((trio.masks[0] | trio.masks[1] | trio.masks[2]) == Crew.ALL, "all six actions present")
		trio.rotate()
	_check(roles == trio.masks, "trio rotates back after three passes")
	_app._quit_race()
	_menu._home()


func _replay() -> void:
	_menu._solo()
	_profile.rivals = 1
	var race := await _launch()
	var sim: Local = race._sim
	for tick in 156:
		if tick == 60:
			sim.cars[0].hits += 1
			sim.cars[1].crash = 1.
			sim.cars[1].x = sim.cars[0].x + 1.5
			sim.cars[1].z = sim.cars[0].z
		if tick == 92:
			race._honk()
		race._physics_process(Local.STEP)
	for car in sim.cars:
		car._finish_tick = 160 + car.id
		Local._finish(car, 2500 + car.id)
	race._physics_process(Local.STEP)
	var tape: Tape = race._tape
	_check(race._ending and race._ending._next == "HIGHLIGHTS" and not race.watching_replay(),
		"announce the reel before jumping to playback")
	race._physics_process(1.)
	_check(race._ending and not race.get_node("%Panel").visible, "summary stays visible before highlights")
	race._physics_process(2.)
	_check(race.watching_replay() and tape.highlight_ms > 0, "automatic highlight")
	if race.watching_replay():
		for i in 550:
			if not race.watching_replay():
				break
			race._physics_process(Local.STEP)
	_check(not race.watching_replay() and race.get_node("%Panel").visible, "highlight restores results")
	var total: int = _profile.career.totals.races
	race._play_replay(false)
	race._director.seek(1555)
	race._director._cycle_speed()
	race._director._cycle_lens()
	race._director.gamepad_cycle(1)
	race._director.toggle()
	race._physics_process(Local.STEP)
	_check(race._director.time_ms == 1555 and race._director.paused, "replay pause, seek and view")
	_app._back()
	_check(not race.watching_replay(), "close replay")
	_app._quit_race()
	_menu._home()
	_menu._studio()
	_menu.find_child("Replays", true, false).pressed.emit()
	_app._load_replay(tape)
	race = await _loaded()
	_check(race.watching_replay() and _profile.career.totals.races == total, "library grants no credit")
	_app._back()
	_check(_app._library != null and _app._race == null, "back to library")
	_app._load_replay(tape, 2)
	race = await _loaded()
	_check(race.challenge == 2 and race._sim.cars.size() == 1 and not race._eligible(), "noncolliding friend ghost")
	_check(not race._guest_ghost.is_empty() and race._guest_ghost.time == 2502, "target time")
	var hud := race.get_node("%HUD")
	_check(hud._ghost_time == Data.format_time(2502) and hud._ghost_label.begins_with("Chase "),
		"challenge target occupies the empty standings slot")
	hud.set_ghost_target("W".repeat(26), 60000)
	_check(hud._ghost_label.ends_with("…") and not hud._ghost_bounds.intersects(hud._mirror_bounds),
		"long ghost target fits below mirror")
	_app._quit_race()
	_app._back()
	# Back also works while a saved recording is still being validated.
	for frame in 120:
		if not _app._library:
			break
		await process_frame
	_check(_menu._page == "studio" and not _app._library, "one Back returns to Studio")
	_app._back()
	_check(_menu._page == "home", "return home from Studio")
