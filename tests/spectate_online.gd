extends "res://tests/online_race.gd"
## Three real connections, with the host using the actual menu and race scene.
## Reuse the online test driver's steering, but feed the host through Controls.

var _third := Session.new()
var _chaser: OnlineRace
var _trailer: OnlineRace
var _race: Node
var _controls: Control


func _run() -> void:
	create_timer(280.0).timeout.connect(func(): _fail("spectator timeout"))
	_host.free()
	_host = root.get_node("GameSession")
	for session in [_guest, _third]:
		root.add_child(session)
	var sessions := [_host, _guest, _third]
	for session in sessions:
		session.error_received.connect(_errors.append)
	_host.horn_received.connect(_horns.append)
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.touch = 1
	profile.mobile_control = 1
	profile.sensitivity = 100
	profile.model = "grt"
	var sound := root.get_node("Sound")
	sound._muted = false # Exercise the real mixer through Godot's headless audio driver.
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	game._online_menu()
	var lobby: Control = game._lobby
	lobby.get_node("%PlayerName").text = "Host"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("create", func(): return _host.is_host()):
		return
	var code := _host.room_code
	_guest.join_room("Chaser", code, "grt", 1)
	if not await _until("chaser", func(): return _host.players.size() == 2):
		return
	_third.join_room("Pip", code, "pip", 8)
	if not await _until("trailer", func(): return _host.players.size() == 3):
		return
	_host.set_rules("classic", false)
	_host.set_circuit("tide", 1)
	if not await _until("settings", func(): return sessions.all(func(s): return not s.adaptive and s.laps == 1)):
		return
	lobby.get_node("%Ready").pressed.emit()
	_guest.set_ready(true)
	_third.set_ready(true)
	if not await _until("ready", func(): return not lobby._start_button.disabled):
		return
	lobby._start_button.pressed.emit()
	if not await _until("intro", func(): return game._race != null and not game._opening):
		return
	_race = game._race
	_controls = _race.get_node("%Controls")
	_chaser = OnlineRace.new(_guest)
	_trailer = OnlineRace.new(_third)
	_limits = _speed_plan(_chaser.track)
	physics_frame.connect(_steer)
	while not _race._finished and _errors.is_empty():
		await process_frame
	var watch: Control = _race._watch
	var hud := _race.get_node("%HUD")
	var fleet := _race.get_node("Fleet")
	var car: Node3D = fleet.vehicles[_race._id]
	var crossing := car.position
	var time_ms: int = _race._driver.finish_ms
	if not _race._finish.active or _race._view != _race._driver or watch.visible or _controls.visible:
		_fail("hold the winner's camera and stop input at the line")
		return
	if not await _until("roll past the line", func(): return car.visible and car.position.distance_to(crossing) > 2.):
		return
	if not await _until("follow next driver", func(): return watch.visible and _race._view.id == 2):
		return
	if (
		not _host.finished or _race._driver.place != 1 or _race._view.id != 2 or _race._driver.finish_ms != time_ms
		or not watch.is_visible_in_tree() or watch._next.disabled or watch._fast.visible
		or not hud.spectating or hud.driver.id != 2 or _controls.visible or watch._name.text != "Chaser"
	):
		_fail("winner follows the closest unfinished rival")
		return
	_guest.honk()
	if not await _until("chaser horn", func(): return _horns == [2] and sound._horn.playing):
		return
	if sound._horn.stream != sound._horns.grt:
		_fail("chaser horn model")
		return
	watch._next.pressed.emit()
	if _race._view.id != 3 or hud.driver.id != 3 or watch._name.text != "Pip" or sound._model != "pip":
		_fail("switch spectator camera and engine")
		return
	_third.honk()
	if not await _until("third horn", func(): return _horns == [2, 3] and sound._horn.playing):
		return
	if sound._horn.stream != sound._horns.pip:
		_fail("third horn model")
		return
	watch._previous.pressed.emit()
	if _race._view.id != 2 or sound._model != "grt":
		_fail("previous spectator target")
		return
	while not _guest.finished and _errors.is_empty():
		await process_frame
	if not await _until("auto-follow last car", func(): return _race._view.id == 3 and watch._next.disabled):
		return
	var saw_summary := false
	while not _race._results and _errors.is_empty():
		if _race._ending:
			saw_summary = (_race._ending._counts.contains("1 DNF") and _race._ending._personal == "YOU   #1"
				and not _race.watching_replay() and not watch.visible)
		await process_frame
	physics_frame.disconnect(_steer)
	if not saw_summary:
		_fail("timeout must show the winner's result before the reel")
		return
	if not await _until("results", func(): return sessions.all(func(s): return s.phase == "results")):
		return
	var panel := _race.get_node("%Panel")
	var results: Array = _host.snapshot.cars
	if (
		not panel.is_visible_in_tree() or not panel._rematch.is_visible_in_tree() or watch.visible
		or panel._column.get_node("Overview/Standings").get_child_count() != 4
		or _host.snapshot != _guest.snapshot or _host.snapshot != _third.snapshot
		or results[0].finish_ms <= 0 or results[1].finish_ms <= results[0].finish_ms
		or results[2].finish_ms != -1 or results[2].place != 3
	):
		_fail("final standings including DNF")
		return
	if profile.career.totals.races != 1:
		_fail("one result per real player")
		return
	game._on_frame(_host.snapshot)
	if profile.career.totals.races != 1:
		_fail("duplicate final frame granted duplicate career progress")
		return
	panel._rematch.pressed.emit()
	if not await _until("rematch", func(): return sessions.all(func(s): return s.phase == "lobby")):
		return
	if (
		game._race or not lobby.is_visible_in_tree() or not lobby._history.is_visible_in_tree()
		or not sessions.all(func(s): return s.room_code == code and s.players == _host.players and not s.finished)
		or _host.players.size() != 3 or _host.players.any(func(p): return p.ready)
	):
		_fail("same room and roster")
		return
	if (
		sound._track != "menu" or not sound._music.playing or sound._racing
		or sound._motor.playing or sound._rubber.playing or sound._horn.playing or not sound._sources.is_empty()
	):
		_fail("menu music replaces spectator audio")
		return
	lobby.garage_requested.emit()
	var menu := game.get_node("Menu")
	menu._cycle(1)
	menu._choose()
	lobby._course._cycle_track(1)
	var changed := func(s): return s.players[0].car == "sprint" and s.track_id == "mesa"
	if not await _until("next car and circuit", func(): return sessions.all(changed)):
		return
	lobby._history.pressed.emit()
	if (
		not lobby.get_node("%History").is_visible_in_tree() or lobby._last.size() != 3
		or lobby._last[0].model != Data.cars.grt.name or lobby._last_circuit != Data.tracks.tide.name
		or lobby._last[2].time_ms != -1
	):
		_fail("previous race preserved after setup changes")
		return
	for session in sessions:
		session.leave_room()
	if not await _until("leave", func(): return sessions.all(func(s): return not s._socket)):
		return
	# Last race plays a pitch-varied click. The Dummy mixer can still own
	# a playback after its player stops, so wait for the actual release.
	var playbacks: Array[WeakRef] = []
	for voice: AudioStreamPlayer in sound.find_children("*", "AudioStreamPlayer", true, false):
		if voice.has_stream_playback():
			playbacks.append(weakref(voice.get_stream_playback()))
	sound._music.stop()
	if not await _until("mixer release", func(): return playbacks.all(func(p): return p.get_ref() == null)):
		return
	print("Spectator, engine and horns, DNF, final board and same-room rematch passed.")
	quit(0)


func _steer() -> void:
	if _host.phase != "racing":
		return
	if not _host.finished:
		var car: Dictionary = _race._driver
		_controls._thumb = 0
		_controls._analog = _follow_course(car, _chaser.track.path, Vector2(car.vx, car.vz).length())
	# Stagger the first two drivers so there is time to exercise the watch bar.
	var ms: int = _chaser.frame.time_ms
	var rival: Dictionary = _chaser.frame.cars[1]
	var axes := Vector2.ZERO
	if ms >= 12_000 and not _guest.finished:
		axes = _follow_course(rival, _chaser.track.path, Vector2(rival.vx, rival.vz).length())
	_chaser.step(axes, false)
	# Move Pip past the finish gate, then park it for the natural DNF cutoff.
	axes = Vector2.ZERO
	if ms >= 25_000 and ms < 28_000:
		axes.y = 1
	elif ms >= 28_000 and _trailer.frame.cars[2].vz < -0.6:
		axes.y = -1
	_trailer.step(axes, false)
