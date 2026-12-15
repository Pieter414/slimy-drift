extends SceneTree
## Exercise preparation, navigation and rejoining with the actual online scenes.
const Session := preload("res://client/network/game_session.gd")
var _host: Session
var _friend := Session.new()
var _game: Node
var _errors: Array[String] = []


func _initialize() -> void:
	create_timer(35).timeout.connect(func(): _fail("global timeout"))
	_run.call_deferred()


func _run() -> void:
	root.get_node("Profile").tutorial_seen = true
	_host = root.get_node("GameSession")
	root.add_child(_friend)
	_host.error_received.connect(_errors.append)
	_friend.error_received.connect(_errors.append)
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	_game._online_menu()
	var lobby: Control = _game._lobby
	var loading: Control = _game.get_node("%Loading")
	var ready: Button = lobby.get_node("%Ready")
	lobby.get_node("%PlayerName").text = "Host"
	lobby.get_node("%Create").pressed.emit()
	if not await _until("create", func(): return _host.is_host()):
		return
	_friend.join_room("Guest", _host.room_code, "bison", 3)
	if not await _until("join", func(): return _friend.players.size() == 2 and _host.players.size() == 2):
		return
	ready.pressed.emit()
	if not loading.get_node("Cancel").is_visible_in_tree() or not ready.disabled or _host.players[0].ready:
		_fail("load before signalling ready")
		return
	_game._back()
	if loading.visible or _game._stage or ready.disabled:
		_fail("cancel preparation")
		return
	ready.pressed.emit()
	if not await _until("ready", func(): return _host.players[0].ready):
		return
	if not _game._stage.complete or loading.visible:
		_fail("ready without warm circuit")
		return
	_host.set_circuit("mesa", 2)
	if not await _until("settings", func(): return _host.track_id == "mesa" and _friend.track_id == "mesa"):
		return
	if _game._stage or _host.players[0].ready:
		_fail("discard stale circuit")
		return
	lobby.garage_requested.emit()
	var menu: Control = _game.get_node("Menu")
	menu._cycle(1)
	menu._choose()
	if not await _until("garage", func(): return _friend.players[0].car == "sprint"):
		return
	ready.pressed.emit()
	_friend.set_ready(true)
	if not await _until("both ready", func(): return not lobby._start_button.disabled):
		return
	var prepared: Node = _game._stage._circuit
	lobby._start_button.pressed.emit()
	if not await _until("race", func(): return _game._race != null and not _game._opening):
		return
	var race: Node = _game._race
	if loading.visible or lobby.visible or race.circuit != prepared or race._roster.size() != 2:
		_fail("reuse prepared circuit")
		return
	race._skip_intro()
	if race._sim.frame.phase != "intro" or not race._flight.visible or race._flight._skip.visible or race.get_node("%Controls").visible:
		_fail("shared tour is unskippable")
		return
	if not await _until("green light", func(): return race._sim.frame.phase == "racing"):
		return
	_game._back()
	_game._settings()
	var tick: int = race._sim.frame.tick
	if not await _until("menu keeps clock running", func(): return race._sim.frame.tick > tick + 3):
		return
	_game._back()
	_game._back()
	_host._socket.close(-1)
	if not await _until("reconnecting", func(): return _host.state == "reconnecting"):
		return
	if not await _until("resume same race", func(): return _host.state == "in_room" and race._sim.frame.tick > tick + 15):
		return
	if _game._race != race or _host.player_id != 1 or _game._options or race._paused:
		_fail("resumed the wrong screen")
		return
	race.quit_race.emit()
	if _game._race or not lobby.visible or not lobby.get_node("%Entry").visible:
		_fail("return to entry")
		return
	_friend.leave_room()
	if not await _until("clean disconnect", func(): return not _host._socket and not _friend._socket):
		return
	_game._back()
	await process_frame
	print("Online scene, loading, cancellation and reconnect checks passed")
	quit(0)


func _until(step: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while _errors.is_empty() and not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not condition.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	push_error("Online scene failed at %s. Errors %s" % [step, _errors])
	quit(1)
