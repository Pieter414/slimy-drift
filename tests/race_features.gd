extends SceneTree
## Exercise large grids and changing camera targets without a server clock.
## The online spectator test separately drives the live server through a lap.
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Local := preload("res://client/driving/local_race.gd")
const Board := preload("res://client/ui/finish_board.gd")
const Vistas := preload("res://client/world/vistas.gd")

var _failed := false
var _app: Node
var _profile: Node
var _session: Node


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.tutorial_seen = true
	_profile.touch = 1
	_profile.rivals = Crew.MAX_CARS - 1
	_profile.track = "neon"
	_profile.laps = 1
	_profile.driver_name = "Mochi" # Deliberately repeat a rival's name.
	_session = root.get_node("GameSession")
	_session.set_process(false)
	root.size = Vector2i(1152, 720)
	_app = load("res://client/main.tscn").instantiate()
	root.add_child(_app)
	_catalog()
	var menu := _app.get_node("Menu")
	menu._solo()
	menu._change_rivals(1)
	_check(_profile.rivals == 0, "time trial after ninth rival")
	menu._change_rivals(-1)
	_check(_profile.rivals == 9, "select full starting grid")
	_app._begin(false)
	while _app._opening:
		await process_frame
	var race: Node = _app._race
	race.set_physics_process(false)
	_check(race._sim.cars.size() == Crew.MAX_CARS, "full solo grid")
	await _crowd(race)
	await _watch(race)
	await _standings(race)
	_app._quit_race()
	await process_frame
	await _crew_layout()
	if not _failed:
		print("Ten-car tags and ranking, spectator handoffs, standings and twenty-seat crew editing passed")
	quit(1 if _failed else 0)


func _catalog() -> void:
	_check(Data.tracks.size() == 40 and Data.cars.size() == 60, "all circuits and garage models")
	var titles: Array[String] = []
	for id in Data.tracks:
		var song: String = root.get_node("Sound").track_title(id)
		_check(not song.is_empty() and song not in titles, "unique song title on " + id)
		titles.append(song)
		var shots: Array = Vistas.shots(id)
		_check(shots.size() == 3 and id in Data.ROUTES, "three camera moves on " + id)
		for shot in shots:
			_check(shot.size() == 4 and shot[0].distance_to(shot[1]) > 1.0, "drone travels on " + id)
		var preview: Texture2D = load("res://client/world/previews/" + id + ".png")
		_check(preview != null and preview.get_size() == Vector2(720, 360), "track preview on " + id)


func _crowd(race: Node) -> void:
	var hud := race.get_node("%HUD")
	var sim: Local = race._sim
	for i in Local.INTRO:
		sim.step(Vector2.DOWN, false)
	_check(sim.frame.phase == "countdown" and sim.frame.time_ms == -3000, "six-second introduction")
	for i in 180:
		sim.step(Vector2.ZERO, false)
	race._visuals(Local.STEP)
	_check(sim.frame.phase == "racing" and sim.frame.time_ms == 0, "green at nine seconds")
	_check(hud._labels[1].title != hud._labels[2].title, "duplicate names have stable seat IDs")
	var camera: Camera3D = race.get_node("Chase")
	var vehicles: Dictionary = race.get_node("Fleet").vehicles
	await physics_frame
	for id in vehicles:
		if id == 1:
			continue
		var car: Node3D = vehicles[id]
		var target := camera.global_transform * Vector3((id - 6) * .4, 0, -16)
		car.global_transform = Transform3D(Basis.IDENTITY, target - Vector3.UP * (car.tag_height() + .12))
		car.reset_physics_interpolation()
	await process_frame
	race._process(0)
	var pins := {}
	for id in range(2, 11):
		var label: Node2D = hud._labels[id]
		_check(label.visible, "crowded car retains label " + str(id))
		pins[id] = label.position
	for i in sim.cars.size():
		sim.cars[i].place = 10 - i
	hud.notify("Back to checkpoint", 1.0)
	hud._process(0)
	race._process(0)
	for id in pins:
		_check(hud._labels[id].position == pins[id], "no reshuffle when overtaken")
	_check(hud._order._order[0] == 10 and hud._order._order[9] == 1, "position list changes")
	var map: Node2D = hud._map
	_check(map._dots.size() == Crew.MAX_CARS - 1 and not map._dots.has(1), "one marker per rival")
	_check(not map._mark.visible, "no private bounty hint in a circuit race")
	for item in map.get_children():
		_check(item in [map._target, map._arrow, map._mark] or item in map._dots.values(), "no minimap name chips")
	for s in sim.cars:
		s.place = s.id


func _watch(race: Node) -> void:
	var sim: Local = race._sim
	var hud := race.get_node("%HUD")
	var watch: Control = race._watch
	sim.frame.time_ms = 152000
	sim.cars[0].assist = 0.8
	sim.cars[0].throttle = 1.0
	Local._finish(sim.cars[0], 152000)
	race._events()
	race._visuals(Local.STEP)
	await process_frame
	await process_frame
	_check(not sim.cars[0].assist and not sim.cars[0].throttle, "no engine input or assist after finish")
	_check(race._view.id == 2 and watch.visible and hud.spectating, "watch first active rival")
	_check(not race.get_node("%Controls").visible and watch._fast.visible, "only spectator inputs")
	var bounds := watch.get_global_rect()
	_check(bounds.position.y > hud.size.y * 0.65 and bounds.end.y < hud.size.y, "watch bar below view")
	_check(not bounds.intersects(hud._speed) and not bounds.intersects(hud._mirror_bounds), "clear mirror and dash")
	watch._previous.pressed.emit()
	await process_frame
	_check(not watch.get_global_rect().intersects(hud._speed), "manual spectator mode clears dash")
	_check(race._view.id == 10, "wrap backwards")
	watch._fast.pressed.emit()
	_check(sim.fast_finish, "fast finish is opt-in")
	for id in range(2, 11):
		race._roster[id].online = false
	race._switch_target()
	_check(race._view.id == 1 and not watch.visible and not hud.spectating, "all rivals disconnected")
	race._roster[10].online = true
	race._switch_target()
	_check(race._view.id == 10 and watch._next.disabled and watch.visible, "resume last camera after reconnect")
	race._roster[6].online = true
	sim.cars[5].gate = 4
	Local._finish(sim.cars[9], 153000)
	race._switch_target()
	_check(race._view.id == 6 and race._gate == 4, "follow next active car and checkpoint")


func _standings(race: Node) -> void:
	var frame: Dictionary = race._sim.frame
	for car in frame.cars:
		Local._finish(car, -1 if car.id == 9 else 152000 + car.id * 1500)
		car.place = 19 - car.id if car.id >= 9 else car.id
	var rows := Board.capture(frame, race._roster, 1)
	_check(rows[0].mine and rows[9].time_ms == -1 and rows[8].model == Data.cars[race._roster[10].car].name,
		"standings use server places, including DNF")
	var panel := race.get_node("%Panel")
	_session.state = "in_room"
	_session.player_id = 1
	_session.host_id = 2
	panel.results(frame, race._driver, race._roster, true, false)
	await process_frame
	await process_frame
	_check(panel._waiting.visible and not panel._rematch.visible, "guest stays in room")
	_check(panel._card.size.y <= panel.size.y, "full results fit the phone")
	panel._exit.pressed.emit()
	_check(panel._confirm.visible, "single button press cannot leave results")
	panel.stay()
	_session.host_id = 1
	panel._room_changed()
	_check(panel._rematch.visible and not panel._waiting.visible, "host migration at results")
	_session.state = "idle"


func _crew_layout() -> void:
	_app._online_menu()
	var lobby: Control = _app._lobby
	_session.state = "in_room"
	_session.host_id = 20
	_session.player_id = 20
	_session.room_code = "DRFT24"
	_session.mode = "pairs"
	_session.track_id = "tide"
	_session.capacity = 20
	for i in 20:
		_session.players.append({"id": i + 1, "name": "Driver %d" % (i + 1), "team": i - i % 2 + 1,
			"car": "grt", "paint": i % 9, "controls": 19 if i % 2 == 0 else 44,
			"online": true, "ready": true})
	lobby._refresh()
	await process_frame
	var editor: Control = lobby.get_node("%CrewEditor")
	lobby._open_crews()
	await process_frame
	await process_frame
	_check(lobby._rows.size() == 20 and editor._teams.size() == 10, "complete crew list")
	_check(editor.get_node("%Panel").size.y <= editor.size.y, "editor fits short display")
	var seat = editor._teams[0].seats[0]
	var last = editor._teams[9].seats[1]
	seat.buttons[0].pressed.emit()
	last.buttons[0].pressed.emit()
	_check(seat.id == 20 and Crew.valid("pairs", editor._assignments()), "swap across pages with high captain ID")
	seat.buttons[0].grab_focus()
	editor.gamepad_cycle(-1)
	await process_frame
	await process_frame
	_check(root.gui_get_focus_owner() == editor._teams[9].seats[0].buttons[0], "gamepad wrap to last car")
	_check(editor.get_node("%CrewScroll").scroll_vertical > 0, "last crew scrolled into view")
	lobby._close_crews()
	_session.state = "idle"
	_session.players.clear()
	lobby._refresh()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("Race feature failed at " + message)
		_failed = true
