extends SceneTree
## Exercise preparation, navigation and rejoining with the actual online scenes.
const Session := preload("res://client/network/game_session.gd")
var _host: Session
var _friend := Session.new()
var _game: Node
var _errors: Array[String] = []


func _initialize() -> void:
	create_timer(55).timeout.connect(func(): _fail("global timeout"))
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
	var name_field: LineEdit = lobby.get_node("%PlayerName")
	name_field.text = "Host"
	var profile := root.get_node("Profile")
	profile.handheld = true
	name_field.grab_focus()
	name_field.text_submitted.emit(name_field.text)
	if name_field.has_focus() or _host.state != "idle":
		_fail("finishing a mobile name created an unwanted room")
		return
	lobby.get_node("%Create").pressed.emit()
	profile.handheld = false
	if not await _until("create", func(): return _host.is_host()):
		return
	_friend.join_room("Guest", _host.room_code, "bison", 3)
	if not await _until("join", func(): return _friend.players.size() == 2 and _host.players.size() == 2):
		return
	_friend.begin_loading()
	if not await _until("loading on peer's row", func(): return lobby._rows[2].get_node("%Presence").text == "Loading"):
		return
	_friend._disconnected()
	if not await _until("loading seat disconnected", func(): return not _host.players[1].online):
		return
	if not await _until("loading continues after resume", func(): return _host.players[1].get("loading", false)):
		return
	_friend.set_ready(false)
	if not await _until("cancel on peer's row", func(): return lobby._rows[2].get_node("%Presence").text == "Waiting"):
		return
	ready.pressed.emit()
	if not loading.get_node("Cancel").is_visible_in_tree() or not ready.disabled or _host.players[0].ready:
		_fail("load before signalling ready")
		return
	_game._back()
	if loading.visible or _game._stage or ready.disabled or not _host._loading_grid.is_empty():
		_fail("cancel preparation")
		return
	ready.pressed.emit()
	if not await _until("ready", func(): return _host.players[0].ready):
		return
	if not _game._stage.complete or loading.visible or _host.players[0].get("loading", false):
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
	if not await _loading_reconnect(lobby, loading, ready):
		return
	_game._back()
	await process_frame
	print("Online scene, loading, cancellation and reconnect checks passed")
	quit(0)


# Delay the resume handshake until the grid has finished loading. A slow
# first draw can outlast the server heartbeat, even on a local connection.
func _loading_reconnect(lobby: Control, loading: Control, ready: Button) -> bool:
	_friend.create_room("Guide")
	if not await _until("second lobby", func(): return _friend.is_host()):
		return false
	_host.join_room("Pilot", _friend.room_code)
	if not await _until("return as guest", func(): return _host.players.size() == 2 and _friend.players.size() == 2):
		return false
	for scenario in ["cancel", "laps", "rules", "continue"]:
		ready.pressed.emit()
		var stage: Node = _game._stage
		_host._disconnected()
		_host._retry_at = Time.get_ticks_msec() + 20000
		if not await _until("finish loading offline", func(): return is_instance_valid(stage) and stage.complete):
			return false
		if not loading.visible or not lobby.is_preparing() or not ready.disabled:
			_fail("lost pending Ready")
			return false
		if scenario == "cancel":
			_game._back()
		elif scenario == "laps":
			var laps := _friend.laps
			_friend.set_circuit(_friend.track_id, laps + 1 if laps < 5 else 1)
			if not await _until("host edits laps", func(): return _friend.laps != laps):
				return false
		elif scenario == "rules":
			var revision := _friend.revision
			_friend.set_rules("classic", not _friend.adaptive)
			if not await _until("host edits rules", func(): return _friend.revision != revision):
				return false
		_host._retry_at = 0
		if not await _until("rejoin lobby", func(): return _host.state == "in_room" and _friend.players[1].online):
			return false
		if loading.visible or lobby.is_preparing() or ready.disabled:
			_fail("loader did not close after rejoining")
			return false
		if scenario == "continue":
			if not await _until("confirm unchanged grid", func(): return _friend.players[1].ready and _host.players[1].ready):
				return false
			if _game._stage != stage:
				_fail("rebuilt the same circuit")
				return false
		elif _game._stage or _friend.players[1].ready or _host.players[1].ready:
			_fail("accepted cancelled or stale grid")
			return false
	_host.leave_room()
	_friend.leave_room()
	return await _until("second disconnect", func(): return not _host._socket and not _friend._socket)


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
