extends SceneTree
## Real spectator controls, private predictions and a transfer during a
## warning. No direct calls to the room simulation and no private server.
const Session := preload("res://client/network/game_session.gd")
const Rules := preload("res://client/game/rules.gd")
const D := preload("res://client/game/disasters.gd")
var _host := Session.new()
var _spectator := Session.new()
var _viewer: Session
var _errors: Array[String] = []


func _initialize() -> void:
	Engine.max_fps = 65
	create_timer(43).timeout.connect(func(): _fail("deadline"))
	_run.call_deferred()


func _fail(why: String) -> void:
	push_error("Spectator controls · " + why + "  " + str(_errors))
	quit(1)


func _until(predicate: Callable) -> void:
	while not predicate.call():
		if not _errors.is_empty():
			_fail("session error")
			return
		await process_frame


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		_fail("Use tools/project.py check --group social")
		return
	var p := root.get_node("Profile")
	p.persistent = false
	p.check_updates = false
	p.tutorial_seen = true
	_viewer = root.get_node("GameSession")
	root.add_child(_host)
	root.add_child(_spectator)
	for member: Session in [_host, _viewer, _spectator]:
		member.error_received.connect(func(msg): _errors.append(member.name + " " + msg))
	_host.create_room("Host")
	await _until(_host.is_host)
	var mods := Rules.DIRECTOR | Rules.TOW | Rules.WIND | Rules.FUEL | Rules.BLOWOUT | Rules.BREAKAWAY
	_host.set_options({"mods": mods, "rounds": 1, "bots": 2, "swap": false, "level": 1})
	await _until(func(): return _host.options.mods == mods)
	_host.set_ready(true)
	await _until(func(): return _host.players[0].ready)
	_host.start_race()
	await _until(func(): return _host.phase == "intro")
	var app: Node = load("res://client/main.tscn").instantiate()
	root.add_child(app)
	app._online_menu()
	_viewer.join_room("Showrunner", _host.room_code, "grt", 0, 0, true)
	await _until(func(): return _viewer.spectating and _viewer.snapshot.has("director"))
	_spectator.join_room("Fan", _host.room_code, "grt", 0, 0, true)
	await _until(func(): return _host.snapshot.get("time_ms", -1) > 5100 and app._race != null and not app._opening)
	var race: Node = app._race
	await _until(func(): return race._actions.visible and not race._actions._action.disabled)
	if _viewer.control_mask() != 0 or not race._actions._director or _viewer.snapshot.director.id != _viewer.player_id:
		_fail("authority")
		return
	_spectator.predict(_host.player_id, 25)
	await _until(func(): return not _spectator.prediction.is_empty())
	if _spectator.prediction.points != 75 or not _viewer.prediction.is_empty() or not _host.prediction.is_empty():
		_fail("prediction privacy or confidence points")
		return
	race._actions._cycle(1)
	race._actions._choose()
	await _until(func(): return _host.snapshot.director.hazard == "herd")
	var start := int(_host.snapshot.director.start)
	if D.warning(_host.snapshot).is_empty() or not D.active(_host.snapshot).is_empty():
		_fail("missing warning")
		return
	_host.direct("bridge")
	_spectator.direct("traffic")
	_viewer.direct("fridge")
	await _until(func(): return _viewer.snapshot.tick > start + 10)
	if D.active(_viewer.snapshot) != "herd" or _host.snapshot.director.start != start or D.active(_spectator.snapshot) != "herd":
		_fail("shared hazard and spam guard")
		return
	_viewer.leave_room()
	await _until(func(): return _host.snapshot.director.id == 0)
	if _host.snapshot.director.start != start or _host.snapshot.director.points >= 50:
		_fail("predictions cannot take over or reset budget")
		return
	_spectator.leave_room()
	_host.leave_room()
	app.queue_free()
	_spectator.queue_free()
	_host.queue_free()
	for i in 4:
		await process_frame
	print("Live three-client director, warning, transfer, predictions and role restrictions passed")
	quit()
