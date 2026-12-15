extends SceneTree
## Exercise a real collision, both ballots, the focused replay and a host rematch.
const Session := preload("res://client/network/game_session.gd")
const Rules := preload("res://client/game/rules.gd")

var host: Session
var guest := Session.new()
var errors: Array[String] = []
var running := false
var last_guest_tick := -1


func _initialize() -> void:
	Engine.max_fps = 90
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if running and guest.phase == "racing":
		var tick := int(guest.snapshot.get("tick", 0))
		if tick > last_guest_tick:
			last_guest_tick = tick
			guest.drive(1., 0., false)
	return false


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.check_updates = false
	profile.touch = 1
	profile.mobile_control = 0
	profile.model = "grt"
	profile.driver_name = "Poppy"
	host = root.get_node("GameSession")
	root.add_child(guest)
	for player in [host, guest]:
		player.error_received.connect(errors.append)
	var game: Node = load("res://client/main.tscn").instantiate()
	root.add_child(game)
	game._online_menu()
	var lobby: Control = game._lobby
	lobby.get_node("%Create").pressed.emit()
	if not await _until("host", host.is_host):
		return
	var code := host.room_code
	var rules := {"event": "arena", "mods": Rules.BUMPER, "bots": 0, "level": 1, "rounds": 3, "swap": false}
	host.set_options(rules)
	if not await _until("arena", func(): return host.options.get("event") == "arena"):
		return
	guest.join_room("Jun", code, "grt", 6)
	if not await _until("opponents", func(): return host.players.size() == 2 and guest.players.size() == 2):
		return
	guest.set_ready(true)
	lobby.get_node("%Ready").pressed.emit()
	if not await _until("warmup", func(): return not lobby._start_button.disabled, 30):
		return
	host.start_race()
	if not await _until("countdown", func(): return host.phase == "countdown" and game._race != null, 15):
		return
	var race: Node = game._race
	var controls: Control = race.get_node("%Controls")
	if not await _until("touch throttle", func(): return controls.visible and controls._areas.has("gas")):
		return
	# Same model, equal throttle, adjacent positions facing the disc centre.
	# Their trajectories intersect before either can reach the edge.
	controls._pointer(0, controls._areas.gas.get_center(), true)
	running = true
	if not await _until("finish", func(): return host.phase == "results" and race._results, 40):
		return
	running = false
	controls._pointer(0, Vector2.ZERO, false)
	var panel: Control = race.get_node("%Panel")
	var court: Control = panel._column.get_node_or_null("CrashCourt")
	if host.court.is_empty() or not court or court._watch.disabled or host.court.at_ms < 500:
		_fail("replayable impact")
		return
	var stored := preload("res://client/replay/tape.gd").new()
	if not stored.decode(race._tape.encode()):
		_fail("archive replay")
		return
	var standings := host.snapshot.duplicate(true)
	var cup := host.cup.duplicate(true)
	panel._tabs[panel._pages.find(court)].pressed.emit()
	court._watch.pressed.emit()
	if not await _until("replay", race.watching_replay):
		return
	if race._director.focus_id() != host.court.left or race._director.time_ms > host.court.at_ms:
		_fail("wrong replay focus or timestamp")
		return
	race._director.close_requested.emit()
	if not await _until("return to case", func(): return court.is_visible_in_tree()):
		return
	# Share the second live connection with a desktop ballot. No pad
	# is needed to verify that P2 and P1 use distinct seat credentials.
	var party: Node = lobby._party
	party.guests.append(guest)
	var shared: Control = load("res://client/ui/crash_court.gd").new()
	shared.setup(race._roster, true)
	root.add_child(shared)
	shared._seat.pressed.emit()
	if shared._voter() != guest or not court._watch.has_focus():
		_fail("second voter and replay focus")
		return
	shared._choices[1].pressed.emit()
	if not await _until("second seat vote", func(): return host.court.voted == 2 and guest.court == host.court):
		return
	if not shared._choices[0].disabled:
		_fail("second vote from the same seat")
		return
	shared._seat.pressed.emit()
	if shared._choices[2].disabled or shared._voter() != host:
		_fail("first voter")
		return
	shared._choices[2].pressed.emit()
	party.guests.clear()
	shared.queue_free()
	if not await _until("votes", func(): return host.court.voted == 3 and guest.court == host.court):
		return
	host.judge("left")
	if (host.court.votes != [0., 1., 1.] or not court._choices.all(func(b): return b.disabled)
		or host.snapshot != standings or host.cup != cup):
		_fail("vote changed results")
		return
	panel._ask_leave()
	panel.stay()
	if not court.is_visible_in_tree() or panel._confirm.visible:
		_fail("cancel leave")
		return
	panel.stay()
	if panel._selected != 0:
		_fail("back to standings")
		return
	host.rematch()
	if not await _until("next round", func(): return host.phase == "lobby" and guest.phase == "lobby" and not game._race):
		return
	if host.court or guest.court or host.room_code != code or host.cup.round != 2:
		_fail("stale ballot after rematch")
		return
	guest.leave_room()
	host.leave_room()
	await process_frame
	print("Crash Court impact, synchronized ballots, replay, leave confirmation and cup rematch passed")
	quit()


func _until(label: String, ready: Callable, seconds := 10) -> bool:
	var end := Time.get_ticks_msec() + 1000 * seconds
	while not ready.call() and not errors and Time.get_ticks_msec() < end:
		await process_frame
	if not ready.call() or errors:
		_fail(label)
		return false
	return true


func _fail(label: String) -> void:
	push_error("Crash Court at %s, phase %s, tick %s, errors %s" % [label, host.phase, host.snapshot.get("tick"), errors])
	quit(1)
