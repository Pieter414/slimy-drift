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
const PracticeRun := preload("res://client/replay/practice_run.gd")
const Road := preload("res://client/driving/road_events.gd")
const Chain := preload("res://client/driving/chain.gd")
const Series := preload("res://client/game/series.gd")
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
	var config: Dictionary = menu.race_config()
	var garage: String = config.drivers[0].car
	game._series = Series.new(config)
	for rule in ["kiri", "convoy", ""]:
		game._series.config.event = rule
		var model: String = {"kiri": "angkot", "convoy": "oleng", "": garage}[rule]
		check(game._selected_car().car == model, "forced loading model for " + rule)
		check(game._series.config.drivers[0].car == garage, "event leaves the roster untouched")
	check(Events.grid_model("convoy", garage, false) == garage, "only one convoy truck")
	game._series = null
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
	check(hud._assignment_box().end.y <= hud.size.y * .46, "pilot assignment covers the visor")
	hud.is_pilot = false
	hud.actions = 0
	hud.event_id = ""
	hud.special_role = "Messenger"
	hud._process(.016)
	check(hud.blind() and not hud._blindfold.tunnel and not hud._map.visible, "Messenger must not see the route")
	hud.special_role = "Navigator"
	hud._process(.016)
	check(not hud.blind() and hud._map.visible, "navigator has full view")
	game.queue_free()
	await process_frame
	_haptics()
	_guided()
	_bounty_tile()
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


func _bounty_tile() -> void:
	var race := Local.new(Data.route("tide"), 1, DRIVER, 2, 1, false, {"event": "bounty", "mods": 0})
	var screen := Control.new()
	root.add_child(screen)
	screen.size = Vector2(1152, 720)
	var tile := Control.new()
	screen.add_child(tile)
	tile.size = Vector2(574, 358)
	var dash := load("res://client/ui/split_hud.gd").new() as Control
	tile.add_child(dash)
	dash.setup(1, race.track, race.players, 1, 0)
	dash.connection = "20 ms"
	dash.private_objective = "0   ·   Hit Pilot"
	dash.private_target = 1
	race.frame.event = "bounty"
	var guest: Dictionary = race.cars[1]
	guest.erase("_mission")
	guest.erase("_target_name")
	var road := {"segment": 0, "t": 0., "tangent": Vector2.UP}
	dash.sync(guest, guest, race.frame, road, .016)
	check(dash._objective() == dash.private_objective and dash._map._mark.visible, "online guest sees bounty objective and reticle")
	check(dash._map._mark.position == dash._map._dots[1].position, "guest reticle points to assigned car")
	guest.finish_ms = 1
	dash.sync(guest, race.cars[0], race.frame, road, .016)
	check(dash._objective().is_empty() and not dash._map._mark.visible, "watching a rival must hide missions")
	screen.free()


func _exercise(id: String) -> void:
	var flags := Rules.WEATHER | Rules.ARCADE
	var course := Events.route("tide", id, flags)
	var laps := 2 if id in ["sabotage", "haunted"] else 1
	var race := Local.new(course, laps, DRIVER, 3, 1, false, {"event": id, "mods": flags})
	var a := race.cars[0]
	var b := race.cars[1]
	var tape := Tape.new()
	tape.begin(course, laps, flags, race.players, id)
	race.sample.connect(tape.capture)
	race.skip_intro()
	for i in 234:
		race.step(Vector2(0, 1.), false)
	check(race.frame.phase == "racing", "start " + id)
	var decoded := Tape.new()
	check(decoded.decode(tape.encode()) and decoded.event == id and decoded.players[0].style == DRIVER.style, "SDR4 " + id)
	if decoded.frames:
		var frame := decoded.at(250)
		check(frame.cars[1].opposite == (id == "wrong_way"), "direction restored " + id)
		var trial := PracticeRun.new(decoded, 1, decoded.end_ms)
		for step in 70:
			trial.step(Vector2(0., .91), false, 0)
		check(trial.frame.time_ms > decoded.end_ms and trial.cars[1].id == b.id, "take control " + id)
		check(trial.course_for(trial.cars[1]).reverse == (id == "wrong_way"), "trial route " + id)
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
		"chained":
			a.x = b.x - 16.
			a.y = b.y - 6.
			a.air = 1.
			a.protect = 0.
			b.protect = 0.
			check(Chain.pull(a, b) > 0 and a.vy > 0, "spring works above the ground")
			a._gates = 2
			b._gates = 3
			a.x = b.x + 52.
			Chain.inputs(race)
			check(b._gates == 2 and a.x != b.x and a.until > race.frame.tick, "recall to distinct lanes")
		"kiri":
			check(race.players.all(func(p): return p.car == "angkot"), "required passenger shuttles")
			a.vz = 0.
			a.vx = 8.86
			Road.gate(race, a, 1)
			Road.gate(race, a, 3)
			a.vx = 8.91
			Road.gate(race, a, 5)
			check(a.meter == 1 and a.job == 2, "completed one ride and missed a pickup")
			a.job = 1
		"haunted":
			a._gates = 9
			a.x = 31.
			b.x = -1.
			b.y = 0.
			b.z = 0.
			b.vx = 7.
			b.vz = 0.
			b.protect = 0.
			race._echoes[0]._laps[0] = PackedVector4Array([Vector4.ZERO, Vector4(.1, 0., 0., 0.)])
			race._echoes[0].run(race, a)
			check(a.echoes.size() == 1 and b.contacts > 0, "ghost is solid")
			check(Protocol.valid_echoes(a.echoes) and not Protocol.valid_echoes([[0, 0, INF, 0]]), "bounded echo poses")
		"sabotage":
			a.gate = 4
			a.near.offset = -1.
			race.blast(a.id)
			check(a._mission == 7 and not a.job, "hidden left trap")
			Road.gate(race, a, 8)
			var trap := Road.trap(course, 4, 1)
			a.x = trap.origin.x
			a.z = trap.origin.z
			a.y = trap.origin.y
			Road.spring_traps(race)
			check(a.job == 4 and a.meter == 1 and a.until > race.frame.tick and a.crash > 0., "active trap, own goal")
		"double":
			var pair := [{"id": 1, "team": 1, "online": true}, {"id": 2, "team": 1, "online": true}]
			check(Crew.axle_mask(pair, 1) == Crew.FRONT_AXLE and Crew.axle_mask(pair, 2) == Crew.REAR_AXLE, "separate steering")
			pair[0].online = false
			check(Crew.axle_mask(pair, 2) == Crew.ALL, "remaining driver takes over")
		"crown":
			var p := Road.crown_pose(course, race.frame.tick).origin
			a.x = p.x
			a.y = p.y
			a.z = p.z
			a.vx = 4.
			Events.resolve(race)
			check(a.job == 1 and a.meter == 1, "catch moving crown")
			race._event_rules.hit(id, race.frame.tick + 75, a, b)
			check(a.job == 0 and b.job == 1, "steal crown")
		"convoy":
			check(race.players[0].car == "oleng" and a.job == 1 and b.job == 2, "truck and raider")
			race._event_rules.hit(id, race.frame.tick, a, b)
			Events.resolve(race)
			check(a.meter == b.meter and b.meter <= 88, "cargo hit shown on both teams")
		"bounty":
			var victim: Dictionary = race.cars[a._mission - 1]
			race._event_rules.hit(id, race.frame.tick, a, victim)
			victim.offroad = true
			Events.resolve(race)
			check(a.meter == 1 and a._mission not in [victim.id, a.id], "bounty gives a fresh target")
		"boss":
			race.frame.tick = Road.GREEN + 60 * 16
			b.progress = 0.
			Events.resolve(race)
			check(a.job == 4 and b.job == 4 and a.until > race.frame.tick, "catch costs one shared heart")
		"journey":
			var options := {"track": "tide", "mods": 0, "rounds": 1, "event": "", "swap": false}
			Events.choose(options, id)
			var series := Series.new(options)
			a.wear = 65.
			a.flat = 2
			series.score([a], {1: DRIVER})
			check(series.advance() and series.config.mods & Rules.ARCADE and series.config.stage == 2, "three stages with damage")
			var next := Local.new(series.course(), 1, DRIVER, 0, 1, false, series.config)
			check(next.cars[0].wear == 65. and next.cars[0].flat == 2, "carry wear into next stage")
	if id in ["chained", "kiri", "haunted", "sabotage", "double", "crown", "convoy", "bounty", "boss", "journey"]:
		check(Events.status(id, a, race.frame.tick) != "", "live objective " + id)
		_draw_objectives(race)
	if id == "chained":
		_chain_finish(race)


func _chain_finish(race: Local) -> void:
	# Match TestKnockoutChainedFinal. The first chain finishes .01 tick
	# sooner even though both teams' times round to the same millisecond.
	race.frame.tick = Local.COUNTDOWN + 6001
	for i in race.cars.size():
		var car := race.cars[i]
		car.progress = 1.
		car._finish_tick = [6000.01, 5940., 5880., 6000.02][i]
		Local._finish(car, [100000, 99000, 98000, 100000][i])
		Chain.results(race)
		if i == 0:
			check(not car.has("_chain_tick"), "no team time until everyone finishes")
	Chain.results(race)
	var ranked := race.cars.duplicate()
	ranked.sort_custom(Local._ahead)
	for i in ranked.size():
		ranked[i].place = i + 1
		check(ranked[i].finish_ms == 100000 and ranked[i].id == [2, 1, 3, 4][i], "chain time, then personal finish")
	var bracket := Series.Plan.empty_bracket()
	bracket.final = [1, 2]
	Series.Plan.score(bracket, 0, [], ranked)
	check(bracket.winner == 2, "individual crossing decides a same-chain Knockout final")


func _draw_objectives(race: Local) -> void:
	var fleet: Node = load("res://client/driving/fleet.gd").new()
	root.add_child(fleet)
	fleet.setup(race.track, race.players, null)
	fleet.set_event(race.event, race.track)
	fleet.draw_links(race.frame)
	if race.event in ["chained", "kiri", "haunted", "sabotage", "crown", "convoy", "boss"]:
		check(fleet._stage._road_stage != null, "stage " + race.event)
	if race.event == "boss":
		for look in ["train", "slime", "dino"]:
			var pursuer: Node = load("res://client/world/pursuer.gd").new()
			fleet.add_child(pursuer)
			pursuer.build(look, race.track)
			pursuer.update(race.frame.tick, race.cars[0])
			check(pursuer.visible and pursuer._body.mesh != null, "boss appearance " + look)
	fleet.free()
