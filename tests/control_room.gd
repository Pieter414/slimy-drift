extends SceneTree
## Five independent local rooms, sharing a green light. Exercise the server
## clock and the same transport, roster validation and controls as a phone.
const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Plan := preload("res://client/game/cup_plan.gd")
const Groups := [
	["guided3", Rules.TELEPHONE, 3], ["pairs", Rules.MECHANIC | Rules.ARCADE, 2],
	["pairs", Rules.BACKSEAT, 2], ["classic", 0, 2], ["trios", Rules.TRUST, 3]
]
var rooms := []
var seats: Array[Session] = []
var errors := []
var notes := [[], [], []]


func _initialize() -> void:
	Engine.max_fps = 75
	_run.call_deferred()


func _until(what: String, f: Callable, seconds := 8) -> bool:
	var stop := Time.get_ticks_msec() + 1000 * seconds
	while errors.is_empty() and not f.call() and Time.get_ticks_msec() < stop:
		await process_frame
	return _test(errors.is_empty() and f.call(), what)


func _test(ok: bool, what: String) -> bool:
	if not ok:
		push_error("Co-op room · " + what + "  " + str(errors))
		quit(1)
	return ok


func _run() -> void:
	if not _test(OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"), "use check --group social"):
		return
	root.get_node("Profile").persistent = false
	for pair in Groups:
		var group: Array[Session] = []
		for i in pair[2]:
			var client := Session.new()
			root.add_child(client)
			client.error_received.connect(errors.append)
			seats.append(client)
			group.append(client)
		rooms.append(group)
		group[0].create_room("Captain")
	if not await _until("create", func(): return rooms.all(func(group): return group[0].is_host())):
		return
	for group in rooms:
		for i in range(1, group.size()):
			group[i].join_room("Driver%d" % i, group[0].room_code)
	if not await _until("join", func(): return rooms.all(func(group): return group.all(func(c): return c.players.size() == group.size()))):
		return
	for j in rooms.size():
		rooms[j][0].set_rules(Groups[j][0], false)
	if not await _until("crews", func(): return rooms.all(func(group): return group.all(func(c): return c.mode == Groups[rooms.find(group)][0] and not c.adaptive))):
		return
	for j in rooms.size():
		var host: Session = rooms[j][0]
		var draft := host.options.duplicate()
		draft.mods = Groups[j][1]
		if j == 3:
			draft.merge({"knockout": true, "playlist": ["", "arena", "crown"], "rounds": 3, "schedule": ["puncak", "tide", "mesa"]}, true)
		host.set_options(draft)
	if not await _until("modifiers", _has_plans):
		return
	var phone: Array = rooms[0].duplicate()
	# Both guests join concurrently. Broken Telephone assigns the messenger
	# to the lower server seat, which may belong to either guest.
	phone.sort_custom(func(a: Session, b: Session): return a.player_id < b.player_id)
	if not _test(phone.map(func(c): return c.player_id) == [1, 2, 3], "telephone seats"):
		return
	var mechanic: Array = rooms[1]
	var camera: Array = rooms[2]
	var cup: Array = rooms[3]
	var trust: Array = rooms[4]
	if not _test(cup[1].track_id == "puncak" and cup[1].cup.bracket == Plan.empty_bracket(), "bracket replication"):
		return
	for i in 3:
		phone[i].callout_received.connect(_record.bind(i))
	if not _test(phone.map(func(c): return c.role()) == ["Blind driver", "Messenger", "Navigator"], "roles"):
		return
	for member in seats:
		member.set_ready(true)
	if not await _until("ready", func(): return rooms.all(func(group): return group[0].players.all(func(p): return p.ready))):
		return
	for group in rooms:
		group[0].start_race()
	if not await _until("green", func(): return seats.all(func(c): return c.snapshot.get("phase") == "racing"), 17):
		return
	var original: Array = trust.map(func(c): return c.control_mask())
	if not _test(mechanic[1].control_mask() == 0 and camera[1].role() == "Camera" and mechanic[1].role() == "Mechanic", "helper has wheel"):
		return
	phone[2].callout("left")
	mechanic[1].callout("right")
	camera[1].callout("brake")
	if not await _until("service gear and rear camera", func(): return not notes[1].is_empty() and int(mechanic[0].snapshot.cars[0].get("tune", 0)) % 6 == 2 and camera[0].snapshot.cars[0].get("view", 0) == 2):
		return
	phone[1].callout("right")
	if not await _until("forwarded cue", func(): return not notes[0].is_empty()):
		return
	if not _test(notes[0] == ["right"] and notes[1][0] == "left", "private cue leaked"):
		return
	await create_timer(.45).timeout
	mechanic[1].callout("brake")
	if not await _until("pit helper", func(): return mechanic[0].snapshot.cars[0].get("service", 0) > 0):
		return
	for group in [mechanic, cup]:
		group[0]._socket.close(-1)
	if not await _until("loss", func(): return mechanic[0].state == "reconnecting" and cup[0].state == "reconnecting"):
		return
	for group in [mechanic, cup]:
		group[0].set_process(false)
	if not await _until("takeover", func(): return mechanic[1].control_mask() == Crew.ALL and cup[1].snapshot.cars[0].get("auto_drive", false)):
		return
	for group in [mechanic, cup]:
		group[0].set_process(true)
	if not await _until("restore", func(): return mechanic[0].control_mask() == Crew.ALL and not mechanic[1].control_mask() and cup[0].phase == "racing" and cup[1].players[0].online and not cup[1].snapshot.cars[0].get("auto_drive", false)):
		return
	if not await _until("rotation countdown", func(): return trust[0].snapshot.cars[0].get("swap_tick", 0) > 0, 14):
		return
	if not await _until("new controls", func(): return trust.all(func(c): return c.control_mask() != original[trust.find(c)])):
		return
	if not _test(Crew.valid("trios", trust[0].players) and camera[0].snapshot.cars[0].get("view", 0) == 0, "split or expiry"):
		return
	for seat in seats:
		seat.leave_room()
	if not await _until("close", func(): return seats.all(func(c): return not c._socket)):
		return
	print("12 seats in five rooms verified private guide cues, helpers, Trust Fall, mixed knockout, temporary AI and reconnect")
	quit()


func _record(_seat: int, cue: String, index: int) -> void:
	notes[index].append(cue)


func _has_plans() -> bool:
	for i in rooms.size():
		for c in rooms[i]:
			if c.options.mods != Groups[i][1]:
				return false
			if c.mode == "classic" and c.cup.get("playlist") != ["", "arena", "crown"]:
				return false
	return true
