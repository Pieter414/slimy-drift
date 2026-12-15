extends SceneTree
## No synthetic room frames. A cold main scene opens a real running race via
## an invite code, reconnects mid-race, watches its tape and takes a seat.
const Session := preload("res://client/network/game_session.gd")
const Rules := preload("res://client/game/rules.gd")
const MODS := Rules.REVERSE | Rules.WEATHER | Rules.DEATH | Rules.TINY
var _host := Session.new()
var _mate := Session.new()
var _viewer: Session
var _errors: Array[String] = []
var _team_calls := []
var _leaked_calls := []
var _horns: Array[int] = []


func _initialize() -> void:
	Engine.max_fps = 95
	create_timer(90).timeout.connect(func(): _fail("global timeout"))
	_run.call_deferred()


func _run() -> void:
	_viewer = root.get_node("GameSession")
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.check_updates = false
	profile.tutorial_seen = true
	profile.touch = 1
	profile.model = "zed"
	var before: Dictionary = profile.career.totals.duplicate()
	root.add_child(_host)
	root.add_child(_mate)
	for session in [_host, _mate, _viewer]:
		session.error_received.connect(_errors.append)
	_host.callout_received.connect(func(id, cue): _team_calls.append([id, cue]))
	_viewer.callout_received.connect(func(id, cue): _leaked_calls.append([id, cue]))
	_viewer.horn_received.connect(_horns.append)
	_host.create_room("Lotus", "grt", 4, 22)
	if not await _until("create", _host.is_host):
		return
	var code := _host.room_code
	_host.set_rules("pairs", true)
	if not await _until("pairs", func(): return _host.mode == "pairs"):
		return
	_host.set_circuit("aurora", 2)
	if not await _until("course", func(): return _host.track_id == "aurora"):
		return
	_host.set_options({"mods": MODS, "rounds": 3, "bots": 1, "swap": true, "level": 2})
	if not await _until("rules", func(): return _host.options.mods == MODS):
		return
	_mate.join_room("Sprout", code, "pip", 8, 49)
	if not await _until("pair", func(): return _mate.players.size() == 2 and _host.players.size() == 2):
		return
	_host.set_ready(true)
	_mate.set_ready(true)
	if not await _until("ready", func(): return _host.players.all(func(p): return p.ready)):
		return
	_host.start_race()
	if not await _until("underway", func(): return _host.snapshot.get("time_ms", 0) > 750, 18):
		return
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	game._online_menu()
	var lobby: Control = game._lobby
	lobby.get_node("%PlayerName").text = "Maki"
	lobby.get_node("%InviteCode").text = code
	lobby.get_node("%Join").pressed.emit()
	if not await _until("late load", func(): return game._race != null and not game._opening):
		return
	var race: Node = game._race
	var hud := race.get_node("%HUD")
	var tools := race.get_node("%Controls")
	var watch: Control = race._watch
	if not await _until("watch controls", func(): return watch.is_visible_in_tree() and not watch._next.disabled):
		return
	if (
		not _viewer.spectating or race._id != 0 or race._driver.id != 0 or _viewer.control_mask()
		or not hud.spectating or tools.visible or not race._sim.track.reverse or race._sim.track.id != "aurora"
		or race._sim.mods != MODS or race._sim.players.size() != 2 or not race._sim.players[1].bot
		or game.get_node("%Loading").visible or watch._fast.visible
	):
		_fail("wrong seat, layout or warmup")
		return
	var first: int = race._view.id
	watch._next.pressed.emit()
	if first == race._view.id or hud.driver.id != race._view.id or race._driver.id != 0:
		_fail("switch camera only")
		return
	watch._previous.pressed.emit()
	if first != race._view.id:
		_fail("previous target")
		return
	# Check both the UI and the session guard. A spectator has no steering,
	# no crew channel and no horn, but can still hear opponents.
	for key in [KEY_W, KEY_H, KEY_R]:
		var press := InputEventKey.new()
		press.keycode = key
		press.pressed = true
		root.push_input(press, true)
	_viewer.drive(1, 1, true)
	_viewer.callout("go")
	_viewer.honk()
	_mate.callout("brake")
	_host.honk()
	if not await _until("private radio and public horn", func(): return not _team_calls.is_empty() and _horns):
		return
	if _team_calls != [[2, "brake"]] or _horns != [1] or not _leaked_calls.is_empty() or _viewer.sequence != 0:
		_fail("spectator input or cross-team cue")
		return
	_viewer._socket.close(-1)
	if not await _until("disconnected", func(): return _viewer.state == "reconnecting"):
		return
	if not await _until("rejoin", func(): return _viewer.state == "in_room" and _viewer.spectating):
		return
	if game._race != race or _viewer.team_id() != 0 or not watch.visible:
		_fail("reconnect replaced camera or seat")
		return
	if not await _until("sudden death", func(): return race._results and _viewer.phase == "results", 45):
		return
	if not await _until("results panel", func(): return race.get_node("%Panel").is_visible_in_tree()):
		return
	var panel := race.get_node("%Panel")
	if (
		not panel._waiting.visible or panel._rematch.visible or not panel._replay.visible
		or not panel._hint.text.contains("mid-race") or not panel._column.has_node("CupTable")
		or _viewer.cup.standings.size() != 3 or _viewer.sequence or _viewer.snapshot != _host.snapshot
		or before != profile.career.totals
	):
		_fail("spectator results, points, tape or career")
		return
	var tape: RefCounted = race._tape
	if (
		not tape or tape.frames < 20 or tape.start_ms < 500 or tape.end_ms != 30000
		or tape.players.size() != 2 or not tape.track.reverse or tape.mods != MODS
	):
		_fail("partial replay bounds or roster")
		return
	panel._replay.pressed.emit()
	if not await _until("replay", race.watching_replay):
		return
	var replay: Control = race._director
	replay.pause_requested.emit()
	replay.seek_requested.emit(18000)
	replay.camera_requested.emit()
	replay.driver_requested.emit(1)
	await process_frame
	if not replay.paused or replay.time_ms != 18000 or panel.visible or _viewer.sequence:
		_fail("spectator replay controls")
		return
	replay.close_requested.emit()
	if not await _until("restore", func(): return panel.visible and not race.watching_replay()):
		return
	if not panel._waiting.visible or panel._rematch.visible:
		_fail("replay return granted host privileges")
		return
	# A host can return everyone to setup even while somebody is watching
	# a private replay. It must release the camera and retain the last race.
	panel._replay.pressed.emit()
	if not await _until("second replay", race.watching_replay):
		return
	_host.rematch()
	if not await _until("return to lobby", func(): return not game._race and _viewer.phase == "lobby"):
		return
	if (
		_viewer.room_code != code or _viewer.spectating or _viewer.control_mask() == 0
		or _viewer.players.size() != 3 or _viewer.cup.round != 2 or _viewer.track_id == "aurora"
		or not lobby._history.is_visible_in_tree() or lobby._last.size() != 2
		or not lobby.is_visible_in_tree() or root.disable_3d or profile.career.totals != before
	):
		_fail("promotion, career or last standings")
		return
	lobby.get_node("%Ready").pressed.emit()
	if not await _until("promoted spectator ready", func(): return _host.players[2].ready):
		return
	for session in [_viewer, _host, _mate]:
		session.leave_room()
	await process_frame
	print("Cold late join, spectating, camera, crew privacy, reconnect, partial replay and rematch passed")
	quit()


func _until(stage: String, ready: Callable, timeout := 12) -> bool:
	var limit := Time.get_ticks_msec() + timeout * 1000
	while not ready.call() and _errors.is_empty() and Time.get_ticks_msec() < limit:
		await process_frame
	if not ready.call() or not _errors.is_empty():
		_fail(stage)
		return false
	return true


func _fail(stage: String) -> void:
	push_error("Watch party at %s, state %s, phase %s, errors %s" % [
		stage, _viewer.state, _viewer.phase, _errors,
	])
	quit(1)
