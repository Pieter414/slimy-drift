extends SceneTree
## Regression tests for platform gating, remote crew authority, haptic routing
## and every selectable event, including its visual state on a saved timeline.
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Crew := preload("res://client/game/crew.gd")
const Local := preload("res://client/driving/local_race.gd")
const Pad := preload("res://client/driving/pad_rumble.gd")
const Rules := preload("res://client/game/rules.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Tape := preload("res://client/replay/tape.gd")
const DRIVER := {"id": 1, "name": "Pilot", "car": "fridge", "paint": 2, "online": true, "style": (1 << 50) + 18}
var errors := 0
var pulses: Array = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, title: String) -> void:
	if not ok:
		errors += 1
		push_error(title)


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.handheld = true
	profile.tutorial_seen = true
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var menu := game.get_node("Menu")
	check(not menu.find_child("Local", true, false), "phone must not offer split screen")
	menu._couch()
	check(menu._page == "home" and not menu._local, "phone must reject alternate local entry")
	menu._solo(true)
	check(not menu._local and menu.race_config().devices.is_empty(), "solo unaffected")
	_rule_grid(menu, profile)
	menu._choose_course("tide", 1)
	var two_laps := Rules.DEFAULT.duplicate()
	two_laps.mods = Rules.DOUBLE_BACK
	menu._save_rules(two_laps)
	check(menu.race_config().laps == 2, "lap-specific modifiers require a second lap")
	menu._course._cycle_laps(-1)
	check(menu.race_config().laps == 5, "skip unsupported one-lap selection in the cycle")
	menu._events()
	var chooser: Control = menu.event_picker
	chooser._select(Events.IDS.find("relay"))
	check(chooser._apply.disabled, "no solo baton")
	chooser._select(Events.IDS.find("arena"))
	chooser._apply.pressed.emit()
	check(menu.race_config().event == "arena" and menu.race_config().bots > 0, "arena needs another car")
	menu._choose_course("tide", 1)
	check(not menu._course._lap_row.get_parent().visible, "timed arena does not advertise laps")
	check(not menu.race_config().adaptive and profile.adaptive, "platform suspends catch-up without changing profile")
	menu.play_solo.emit()
	while game._opening:
		await process_frame
	var race: Node = game._race
	race.set_physics_process(false)
	race._skip_intro()
	for i in 201:
		race._physics_process(1. / 60.)
	var fleet := race.get_node("Fleet")
	check(fleet._platform and fleet._stage.visible and is_equal_approx(fleet.vehicles[1].position.y, Events.deck(race._sim.track) + .022), "wheels on disc")
	check(not race.get_node("%Controls")._allowed("reset"), "no arena recovery shortcut")
	var hud := race.get_node("%HUD")
	hud.online = true
	hud.shared = true
	hud.guided = true
	hud.is_pilot = true
	hud.actions = Crew.ALL
	hud._process(.016)
	check(hud.blind() and hud._blindfold.tunnel and not hud._map.visible, "blind driver tunnel")
	hud.is_pilot = false
	hud.actions = 0
	hud.event_id = ""
	hud._process(.016)
	check(not hud.blind() and hud._map.visible, "navigator has full view")
	game.queue_free()
	await process_frame
	_haptics()
	_guided()
	for event in Events.IDS:
		_exercise(event)
	print("Checked all events, mobile eligibility, guided seats and feedback")
	quit(1 if errors else 0)


func _rule_grid(menu: Node, profile: Node) -> void:
	profile.adaptive = true
	profile.rivals = 0
	menu._edit_rules()
	var picker: Control = menu.picker
	for i in 24:
		picker._shuffle()
		check(not (picker._draft.mods & (Rules.RIVAL_MODS | Rules.BLIND_DRIVER)), "solo roll demands other players")
	picker._clear_mods()
	picker._toggle(2)
	check(picker._hint.text.contains("Rivals"), "solo rule picker must explain how to add a rival")
	picker._save()
	var start: Button = menu.get_node("%Page/Start")
	check(start.disabled and menu._best.text.contains("Bumper Cars"), "one car cannot play Bumper Cars")
	menu._change_rivals(1)
	check(not start.disabled, "adding a rival unlocks Bumper Cars")
	menu._change_rivals(-1)
	menu._save_rules(Rules.DEFAULT.duplicate())
	check(not start.disabled, "clearing modifier allows time trials")
	for bit in [Rules.BUMPER, Rules.DEATH, Rules.SHARED_FATE, Rules.GROWING, Rules.EXPLOSIVE_HORN,
		Rules.MUSICAL_CARS, Rules.MAGNET, Rules.REPULSION, Rules.INVISIBLE, Rules.SLIME, Rules.CARGO]:
		check(Events.needs_rivals("delivery", bit), "rival-dependent modifier %d" % bit)
	for id in ["", "delivery", "lava", "relay"]:
		check(not Events.needs_rivals(id, Rules.DOUBLE_BACK), "one car allowed for " + id)
	for id in ["seek", "arena"]:
		var options := Rules.DEFAULT.merged({"mode": "pairs", "event": id, "mods": Rules.BLIND_DRIVER}, true)
		check(Protocol.valid_options(options), "platform allows blind steering")
		options.swap = true
		check(not Protocol.valid_options(options), "no platform handoff")
		options.swap = false
		for bit in [Rules.BOUNCY, Rules.GRAVITY, Rules.REVERSE, Rules.DOUBLE_BACK, Rules.SHRINKING]:
			options.mods = bit
			check(not Protocol.valid_options(options), "platform rejected circuit-only modifier")
	for mode in ["classic", "guided", "guided3", "pairs", "trios"]:
		var options := Rules.DEFAULT.merged({"mode": mode, "mods": Rules.NO_BRAKES}, true)
		var shared: bool = mode in ["pairs", "trios"]
		check(Protocol.valid_options(options) != shared, "only split controls require brakes")
		options.event = "relay"
		check(Protocol.valid_options(options) == shared, "relay has one driver and needs a crew")
		Events.choose(options, "", shared)
		check(Protocol.valid_options(options), "leaving relay normalizes split controls")
		options.mods = Rules.BLIND_DRIVER
		check(Protocol.valid_options(options) == shared, "Blind Driver requires split controls")
	check(Rules.status({"flat": 1}, 720, Rules.ARCADE, true) == "Puncture!", "no platform repair prompt")
	var result := Events.outcome("tandem", [{"place": 1, "job": 1, "meter": 129, "finish_ms": 1200},
		{"place": 2, "job": 1, "meter": 129, "finish_ms": 1200}])
	check(result.contains("129 pts") and not result.contains("wins"), "co-op tandem reports the score without a fictional opposing team")


func _haptics() -> void:
	var h := Pad.new()
	h._phone = func(duration, strength): pulses.append([duration, strength])
	var driver := {"id": 3, "finish_ms": 0}
	h.impact(1, 1.)
	h.tick(.016, 0, -1, driver, null, [driver], 90)
	check(pulses.is_empty(), "spectated crash must not vibrate")
	h.impact(3, 1.)
	h.tick(.016, 0, -1, driver, null, [driver], 90)
	h.impact(3, .9)
	h.tick(.016, 0, -1, driver, null, [driver], 90)
	check(pulses.size() == 1 and pulses[0][0] > 90, "one pulse per impact")
	h.impact(3, .6, true)
	h.tick(.4, 0, -1, driver, null, [driver], 50)
	check(pulses.size() == 2 and pulses[1][0] < pulses[0][0], "soft landing")
	h.impact(3, 1.)
	h.tick(.5, 0, -1, driver, null, [driver], 0)
	check(pulses.size() == 2, "phone rumble off")


func _guided() -> void:
	var seats := [
		{"id": 2, "team": 2, "controls": 63, "online": false},
		{"id": 8, "team": 2, "controls": 0, "online": true},
		{"id": 1, "team": 2, "controls": 0, "online": true},
	]
	check(Crew.valid("guided3", seats) and Crew.effective(seats, 8) == 0, "no takeover by navigator")
	seats[0].online = true
	check(Crew.effective(seats, 2) == 63 and Crew.effective(seats, 1) == 0, "pilot resumed")
	seats[1].controls = 1
	check(not Crew.valid("guided", seats), "tampered controls")


func _exercise(id: String) -> void:
	var flags := Rules.WEATHER | Rules.ARCADE
	var course := Events.route("tide", id, flags)
	var race := Local.new(course, 1, DRIVER, 3, 1, false, {"event": id, "mods": flags})
	var a := race.cars[0]
	var b := race.cars[1]
	var tape := Tape.new()
	tape.begin(course, 1, flags, race.players, id)
	race.sample.connect(tape.capture)
	race.skip_intro()
	for i in 234:
		race.step(Vector2(0, 1.), false)
	check(race.frame.phase == "racing", "start " + id)
	var decoded := Tape.new()
	check(decoded.decode(tape.encode()) and decoded.event == id and decoded.players[0].style == DRIVER.style, "SDR3 " + id)
	if decoded.frames:
		var frame := decoded.at(250)
		check(frame.cars[1].opposite == (id == "wrong_way"), "direction restored " + id)
	match id:
		"wrong_way":
			check(a.z > 0 and b.z < 0 and b.opposite and not a.opposite, "opposed starts")
			race.reset_car(1)
			check(b.z < 0 and cos(b.yaw) < 0., "opposed recovery")
		"arena":
			b.x = 42.
			race.step(Vector2.ZERO, false)
			check(b.finish_ms == -1, "shrinking floor")
		"seek":
			check(bool(race.mods & Rules.TINY), "hiders and seekers use small hulls")
			check(Vector2(a.vx, a.vz).length() <= .01, "seeker cannot move early")
			race.frame.tick = 1800
			b.x = a.x
			b.z = a.z
			Events.resolve(race)
			check(b.finish_ms == -1, "tagged hider")
		"potato":
			race._event_rules.hit(id, 650, a, b)
			check(a.job == 0 and b.job == 1, "hot potato transferred")
		"infection":
			race._event_rules.hit(id, 650, a, b)
			check(a.job == 1 and b.job == 1, "infection spread")
		"delivery":
			race.reset_car(0)
			check(a.meter == 60, "fragile cargo")
		"tandem":
			a.drifting = 1.
			b.drifting = 1.
			Events.resolve(race)
			check(a.meter > 0 and b.meter == a.meter, "tandem points")
		"lava":
			a.progress = .6
			race.frame.tick = 3600
			Events.resolve(race)
			check(b.finish_ms < 0 and a.finish_ms > 0, "lava winner")
		"teams":
			check(a.job == 1 and b.job == 2, "squad teams")
