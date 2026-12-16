extends SceneTree
## Exercises the 0.6 options, effects and physical outcomes without imports,
## a live connection or any change to the player's local preferences.
const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")
const Local := preload("res://client/driving/local_race.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Picker := preload("res://client/ui/rule_picker.gd")
const Tape := preload("res://client/replay/tape.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const DT := 1.0 / 60.0
var _errors := PackedStringArray()


func _initialize() -> void:
	create_timer(20.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
		push_error("No Insurance: " + message)


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.effects = false
	_mask_and_clock()
	_local_contact()
	_hazards()
	_intersections()
	await _picker()
	await _blindfold()
	await _visuals()
	if _errors.is_empty():
		print("No Insurance controls, crew visibility, wave, cable, ring, lap swap and contact stats passed")
	quit(int(not _errors.is_empty()))


func _mask_and_clock() -> void:
	_check(Rules.names(65535).size() == 16 and Rules.names(Rules.MODIFIER_MASK).size() == 40
		and Rules.valid_mods(Rules.MAX_MODS) and not Rules.valid_mods(Rules.DAMAGE_MASK), "modifier mask & damage")
	for bad in [{"dirt": 151}, {"draft": -1}, {"blast_tick": 901}, {"dirt": 1.5}, {"blast_tick": true}]:
		_check(not Rules.valid_state(bad, 900), "reject invalid charge or cooldown")
	var snapshot := {}
	_check(Rules.valid_state(snapshot, 540) and snapshot.dirt == 0 and snapshot.draft == 0
		and snapshot.blast_tick == 0 and snapshot.debris.is_empty() and snapshot.trail.is_empty(), "sparse fields")
	for key in Rules.CAR_LIMITS.keys() + Rules.CAR_FLOATS.keys():
		_check(snapshot[key] == 0, "idle vehicle field " + str(key))
	var first := Rules.steering_clock(0)
	_check(Rules.status({}, 540 + first - 121, Rules.RANDOM_STEERING) == "Steering flips in 3", "early steering warning")
	_check(Rules.inverted(first) and Rules.inverted(first + 179) and not Rules.inverted(first + 180), "inversion window")
	_check(not Rules.inverted(first - 1) and not Rules.inverted(0), "no steering inversion off the clock")
	for count in range(2, 11):
		var attached := {}
		for i in count - 1:
			if Chaos.linked(i, count):
				attached[i] = true
				attached[i + 1] = true
		_check(attached.size() == count, "odd grid still joins every car")
	var state := Drive.spawn(Vector2.ZERO, 0)
	state.vz = -18.0
	var coast := state.duplicate()
	Drive.step(state, Data.cars.grt, -1, 0.7, true, DT, Rules.NO_BRAKES)
	Drive.step(coast, Data.cars.grt, 0, 0.7, false, DT, Rules.NO_BRAKES)
	_check(not state.braking and state.vz == coast.vz, "brake and handbrake disabled")
	state.offroad = true
	Drive.step(state, Data.cars.grt, 1, 0, false, DT)
	_check(state.dirt == Rules.DIRT_TICKS, "dirty tires")
	state.offroad = false
	for i in Rules.DIRT_TICKS:
		Drive.step(state, Data.cars.grt, 1, 0, false, DT)
	_check(state.dirt == 0, "mud wears off")


func _local(mods: int) -> Local:
	var driver := {"id": 1, "name": "Pilot", "car": "grt", "paint": 1, "online": true}
	var partner := {"id": 2, "name": "Pip", "car": "fork", "paint": 2, "online": true}
	var race := Local.new(Data.route("tide"), 3, driver, 0, 1, false, {"mods": mods}, [partner])
	race.frame.tick = Local.COUNTDOWN
	race.frame.phase = "racing"
	race.frame.time_ms = 0
	return race


func _local_contact() -> void:
	var race := _local(Rules.MUSICAL_CARS | Rules.GROWING)
	var first := race.cars[0]
	var other := race.cars[1]
	first._gates = 9
	first.lap = 2
	_check(race._model(0).id == "fork" and race.players[0].car == "grt", "lap model keeps initial choices")
	first.x = 0.0
	first.z = 4.0
	first.vz = -25.0
	other.x = 0.0
	other.z = 0.0
	other.vz = -5.0
	race.step(Vector2.ZERO, false)
	_check(other.air > 0 and other.vy > 4 and first.hits == 1, "forklift scoop")
	_check(first.impacts[2] == 1 and other.impacts[1] == 1, "two-sided contact counts")
	for i in 10:
		race.step(Vector2.ZERO, false)
	_check(other.air_distance > 1 and other.impacts[1] == 1, "airborne distance, no repeat hit")
	other.x = 10.0
	other.z = -10.0
	other.air = 0.0
	other.vy = 0.0
	other.vx = 0.0
	other.vz = 0.0
	for i in 90:
		race.step(Vector2.ZERO, false)
	_check(other.longest_fall >= 14 and other.recoveries == 1 and other.impacts[1] == 1, "persistent fall and impact stats")
	race = _local(Rules.EXPLOSIVE_HORN | Rules.SHARED_FATE)
	race.blast(1)
	_check(race.cars[1].vx > 0.0 and race.cars[0].blast_tick == 540, "local horn pushes a rival")
	race.reset_car()
	race.cars[0].protect = 0
	race.cars[1].protect = 0
	race.frame.tick += 60
	race.blast(1)
	_check(race.cars[0].blast_tick == 540, "recovery did not reset the cooldown")
	race.frame.tick += 240
	race.blast(1)
	_check(race.cars[0].blast_tick == 840, "five seconds to recharge")


func _hazards() -> void:
	var track: Dictionary = Data.tracks.tide.duplicate()
	track.hazards = [{"kind": "bridge", "index": 6, "phase": 300, "period": 600}]
	var deck := Surface.new(track)
	var approach: Vector2 = track.path[5]
	_check(is_zero_approx(deck.sample(approach, 5).height), "fixed trial no moving ramp")
	deck.elapsed = 0
	_check(absf(deck.sample(approach, 5).height - 0.5) < .001, "live kicker rises under the car")
	var stopped := Drive.spawn(track.path[7], 0)
	Drive.step(stopped, Data.cars.grt, 0, 0, false, DT)
	var near := Drive.road_project(stopped, track, 7)
	Drive.surface(stopped, track, near, DT)
	_check(stopped.fall == 0, "time trial retains its full road")
	Drive.surface(stopped, track, near, DT, true)
	_check(stopped.fall > 0, "collapse underneath a stopped car")
	for route in Data.tracks.values() + Data.reversed.values():
		for chord in route.get("shortcuts", []):
			var start := int(chord.from)
			var end := int(chord.to)
			var path: PackedVector2Array = route.path
			var midpoint := path[start].lerp(path[end], .5)
			var state := Drive.spawn(midpoint, 0)
			state.y = route.heights[start]
			var segment := (start + end) / 2
			var projection := Drive.road_project(state, route, segment)
			Drive.surface(state, route, projection, DT, true)
			_check(state.fall == 0.0 and not state.offroad, route.id + " connected shortcut")
			_check(is_equal_approx(state.y, float(route.heights[start])), route.id + " shortcut height")


func _intersections() -> void:
	# Two decks on exactly the same horizontal crossing. A replay seek
	# must not render a car on the ground when its saved height is 24 m.
	var track := {
		"path": PackedVector2Array([Vector2(-30, 0), Vector2(-8, 0), Vector2(8, 0), Vector2(30, 0),
			Vector2(50, 40), Vector2(0, 40), Vector2(0, 8), Vector2(0, -8), Vector2(0, -40), Vector2(-30, -40)]),
		"heights": PackedFloat32Array([0, 0, 0, 0, 12, 24, 24, 24, 24, 12]), "ramps": [], "half_width": 4.0,
	}
	var surface := Surface.new(track)
	_check(surface.sample(Vector2.ZERO, -1, 24.0).height == 24.0, "upper deck on seek")
	_check(surface.sample(Vector2.ZERO, 6, 0.0).height == 0.0, "lower deck on recovery")


func _picker() -> void:
	var picker := Picker.new()
	root.add_child(picker)
	picker.open(Rules.DEFAULT, false)
	picker._show_page(1)
	await process_frame
	_check(picker._cards.size() == 40 and picker._cards[13].disabled, "offline can't blind a shared screen")
	for i in 20:
		picker._shuffle()
		_check((picker._draft.mods & Rules.BLIND_DRIVER) == 0, "offline roll excludes Blind Driver")
	picker.open({"mods": Rules.BLIND_DRIVER}, true, true, true)
	await process_frame
	await process_frame
	_check(picker._page == 1 and not picker._cards[13].disabled, "shared rooms can edit Blind Driver")
	_check(picker.get_child(0).size.y <= 720 and picker.get_child(0).size.x <= 1152, "phone-sized rule editor")
	_check(picker._cards.filter(func(card): return card.visible).size() == 8, "one page at a time")
	picker._show_page(Picker.DAMAGE_PAGE)
	picker._set_damage(2)
	await process_frame
	_check(picker.get_child(0).size.y <= 720 and picker.get_child(0).size.x <= 1152, "phone-sized damage editor")
	_check(picker._draft.mods & Rules.HARDCORE and picker._damage.visible, "damage selectable")
	picker._shuffle()
	_check(Rules.damage_level(picker._draft.mods) == 2 and Rules.valid_mods(picker._draft.mods), "shuffle keeps damage")
	picker._show_page(4)
	picker._cards[39].grab_focus()
	picker.gamepad_cycle(1)
	_check(picker._page == 0 and root.gui_get_focus_owner() == picker._cards[0], "gamepad wraps to first page")
	picker.set_grid(1, 1)
	picker.open({"event": "seek", "mods": Rules.BLIND_DRIVER}, true, true, true)
	_check(not picker._swap.visible and not picker._cards[13].disabled and picker._hint.text.contains("teammate"), "platform Blind Driver without Hot Swap")
	_check(picker._cards[3].disabled and picker._cards[3].get_node("Caption/Status").text == "AUTO", "Hide and Seek forces Tiny Trouble")
	_check(picker._cards[8].disabled and picker._cards[21].disabled, "split brake controls and platform contact")
	_check(picker._pit_note.text.contains("No service"), "no platform pits")
	for i in 20:
		picker._shuffle()
		_check(not (picker._draft.mods & (Rules.RIVAL_MODS | Rules.TINY | Rules.BLIND_DRIVER)), "online shuffle respects actual crew and grid")
	picker.set_grid(1, 2)
	picker.open({"mods": Rules.BLIND_DRIVER | Rules.BUMPER}, true, true, true)
	_check(picker._swap.visible and picker._hint.text.contains("two cars"), "one crew still needs a rival")
	picker._bots(1)
	_check(not picker._hint.text.contains("two cars"), "draft bot releases rival requirement")
	picker.free()


func _blindfold() -> void:
	var hud := load("res://client/ui/race_hud.gd").new() as Control
	root.add_child(hud)
	hud.mods = Rules.BLIND_DRIVER
	hud.shared = true
	hud.online = true
	hud.actions = Crew.LEFT | Crew.RIGHT | Crew.RECOVER
	await process_frame
	_check(hud.blind() and hud._blindfold.visible and not hud._map.visible, "driver cannot use minimap")
	hud.driver = {"fall": 0.3}
	await process_frame
	_check(not hud._blindfold.show_hint, "collision message replaces blindfold hint")
	hud.driver = {}
	await process_frame
	_check(hud._blindfold.show_hint, "guide hint returns on recovery")
	hud.actions = Crew.GAS | Crew.BRAKE | Crew.DRIFT
	_check(not hud.blind(), "passenger can guide")
	hud.actions = Crew.ALL
	_check(not hud.blind(), "crew disconnected")
	hud.actions = Crew.LEFT | Crew.RIGHT | Crew.RECOVER
	hud.spectating = true
	_check(not hud.blind(), "spectator sees the course")
	hud.free()


func _visuals() -> void:
	var mods := Rules.SHARED_FATE | Rules.GROWING | Rules.EXPLOSIVE_HORN | Rules.MISSING_WHEEL | Rules.MUSICAL_CARS
	var race := _local(mods)
	var fleet := load("res://client/driving/fleet.gd").new() as Node3D
	root.add_child(fleet)
	fleet.setup(race.track, race.players, null, mods)
	var roster := {1: race.players[0].duplicate(), 2: race.players[1].duplicate()}
	var tape := Tape.new()
	tape.begin(race.track, race.laps, mods, race.players)
	race.blast(1)
	race.cars[0].hits = 3
	race.cars[0].lap = 2
	race.cars[0]._gates = 9
	tape.capture(race.frame)
	fleet.prepare_frame(race.frame, roster, 1)
	for state in race.cars:
		fleet.move_car(state, DT)
	fleet.draw_links(race.frame)
	await process_frame
	var car = fleet.vehicles[1]
	_check(roster[1].car == "fork" and car._spec.id == "fork" and car._missing_wheel, "model and missing wheel swap")
	_check(car._body.layers == fleet.layers[1], "mirror layers survive a swap")
	_check(is_equal_approx(car.scale.x, 1.3), "visual growth")
	_check(fleet._fx._cables[0].visible and fleet._fx._rings[1].visible, "cable and blast shown")
	race.frame.tick += 36
	race.frame.time_ms = 600
	race.cars[1].protect = 1.0
	fleet.draw_links(race.frame)
	_check(not fleet._fx._cables[0].visible and not fleet._fx._rings[1].visible, "rope release and blast expiry")
	tape.capture(race.frame)
	_check(tape.at(0).cars[0].blast_age == 0, "recorded shockwave")
	fleet.cut()
	_check(fleet._fx._starts.is_empty(), "no stale wave after replay seek")
	fleet.free()
