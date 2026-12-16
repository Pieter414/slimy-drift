extends SceneTree
## Deterministic UI fixtures only. No sockets, account or saved career changes.
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const Claims := preload("res://client/game/claims.gd")
const Board := preload("res://client/ui/finish_board.gd")

var _room: Control
var _session: Node
var _profile: Node
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(valid: bool, reason: String) -> void:
	if not valid:
		_errors += 1
		push_error(reason)


func _settle() -> void:
	for i in 4:
		await process_frame


func _run() -> void:
	create_timer(24.).timeout.connect(func(): quit(1))
	_session = root.get_node("GameSession")
	_session.set_process(false)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.reduced_motion = true
	_profile.handheld = true
	_room = load("res://client/ui/lobby.tscn").instantiate()
	root.add_child(_room)
	await _settle()
	_check(_room._party == null and _room._split == null, "Phone cannot open desktop split screen")
	await _roster()
	await _panels()
	_room.queue_free()
	await _settle()
	await _results()
	print("Room layout, twenty seats, host migration, chat, voting and podium · %d failures." % _errors)
	quit(int(_errors > 0))


func _roster() -> void:
	_session.state = "in_room"
	_session.room_code = "WWWWWW"
	_session.player_id = 19
	_session.host_id = 19
	_session.mode = "pairs"
	_session.capacity = Crew.MAX_PLAYERS
	_session.options.mods = Rules.REVERSE
	var models := Data.cars.keys()
	for i in Crew.MAX_PLAYERS:
		var id := i + 1
		# The higher seat number captains each pair.
		_session.players.append({
			"id": id, "team": id + (id % 2), "controls": 19 if i % 2 else 44,
			"name": "Marshmallow", "online": true, "ready": id <= 10,
			"car": models[i], "paint": i % Data.PAINTS.size(), "style": 0,
		})
		_session.connections[id] = 30 + 12 * i
	_room._refresh()
	await _settle()
	var roster: VBoxContainer = _room.get_node("%Roster")
	var scroll: ScrollContainer = _room.get_node("%RosterScroll")
	_check(roster.get_child_count() == 20 and roster.get_child(0) == _room._rows[2], "Stable captain-first groups")
	_check(scroll.scroll_vertical > 0, "A remote co-driver can see their controls on entry")
	_check(_room._rows[19].get_node("%Detail").text.contains(Crew.label(44)), "Co-driver's controls")
	_check(_room._rows[19].get_node("%PlayerName").text.begins_with("#19"), "Disambiguated driver name")
	_check(_room._ticket._qr.texture != null and _room._ticket._code.text == _session.room_code, "Room ticket")
	var listing: Button = _room._ticket.listing
	_check(listing.is_visible_in_tree() and _room._ticket.get_global_rect().encloses(listing.get_global_rect()),
		"Phone host can find room visibility beside a wide room code")
	_room.preparing(true)
	_check(listing.disabled, "Visibility locks during preparation")
	_room.preparing(false)
	listing.pressed.emit()
	_check(_room._page and _room._page.name == "RoomListing", "Phone opens public listing confirmation")
	_session.host_id = 20
	_room._refresh()
	_check(not _room._page and not listing.visible, "Host migration cancels the former host's listing prompt")
	_room._manage_room()
	_check(_room._page._public.disabled and "host" in _room._page._public.text, "Guest sees why visibility is locked")
	_room.back()
	_session.host_id = 19
	_session.listed = true
	_room._refresh()
	_check("FULL" in _room._ticket._caption.text and not listing.disabled, "Full room can still be made private")
	_session.listed = false
	_room._refresh()
	_check(is_equal_approx(_room._status_strip._progress.value, .5), "Readiness ratio")
	_check(_room._host_controls.visible and _room._start_button.visible, "Host sees setup")
	_check(_room._course._caption.text.contains("Reverse"), "Direction shown on course")
	for item in ["%Card", "%Setup"]:
		_check(_room.get_global_rect().encloses(_room.get_node(item).get_global_rect()), "Fits screen " + item)
	var qr: Texture2D = _room._ticket._qr.texture
	var row: Control = _room._rows[19]
	scroll.scroll_vertical = 0
	_session.connections[19] = 48
	_room._links()
	_session.players[4].ready = false
	_room._refresh()
	await _settle()
	_check(_room._ticket._qr.texture == qr and _room._rows[19] == row, "Refresh reuses row and QR")
	_check(scroll.scroll_vertical == 0, "Updates respect manual scroll")
	_check(row.get_node("%Link").text == "48 ms", "Ping refreshed in place")
	_room._browse_circuit()
	_check(_room._page.editable, "Host can select circuit")
	_session.host_id = 20
	_room._refresh()
	_check(not _room._page and not _room._host_controls.visible and _room._guest_info.visible,
		"Host transfer closes old editor and replaces host controls")
	_check(not _room._start_button.visible and "host" in _room._status_strip._message.text, "Clear host handoff")
	_room._browse_circuit()
	_check(not _room._page.editable, "Guests can preview circuits")
	_room.back()
	_session.laps = 4
	_room._refresh()
	_check("4 laps" in _room._status_strip._message.text, "New race setting announced")
	_room._open_crews()
	_check(not _room.get_node("%CrewEditor").editable, "Guest views without editing")
	_room.back()


func _panels() -> void:
	_room._show_vote()
	var vote: Control = _room._page
	vote._open_gallery()
	_check(vote._gallery and vote._gallery._vote and vote._gallery._direction.disabled, "Ballot preview locks reverse")
	_room.back()
	_check(_room._page == vote and not vote._gallery, "Back from a ballot preview preserves voter")
	_room.back()
	_room._show_chat()
	_room._page._draft.text = "See you at the finish"
	_room._page._toggle_roster()
	_check(not _room._page._people.visible, "Chat can hide player controls")
	_room.back()
	_room._incoming_chat()
	_check(_room._unread == 1, "Minimized chat shows unread count")
	_room._show_chat()
	_check(_room._unread == 0 and _room._page._draft.text == "See you at the finish", "Draft restored on re-open")
	_session.state = "reconnecting"
	_room._refresh()
	_check(not _room._page and _room._ticket._enlarge.disabled and _room._course.browse.disabled,
		"Disconnect closes open panels and locks actions")
	_session.state = "idle"
	_session.players.clear()
	_session.room_code = ""
	_room._refresh()
	_check(_room._chat_draft.is_empty() and _room._status_strip._last.is_empty(), "No draft or status in next room")
	_check(not _room._ticket._qr.texture and _room._ticket._code.text.is_empty(), "Clear previous invitation")


func _results() -> void:
	var panel: Control = load("res://client/ui/race_panel.gd").new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := {"event":"", "cars":[]}
	var roster := {}
	for i in 4:
		roster[i+1] = {"id":i+1, "name":"Driver %d" % (i+1), "car":Data.cars.keys()[i], "paint":i+1, "style":0}
		frame.cars.append({"id":i+1, "place":i+1, "finish_ms":-1 if i == 3 else 50000 + i*1325,
			"drift":3456, "hits":3, "recoveries":1})
	var rows := Board.capture(frame, roster, 1)
	_check(rows[1].gap_ms == 1325 and not rows[3].has("gap_ms"), "Elapsed gap excludes DNF")
	_check(not Board.capture(frame.merged({"event":"arena"}, true), roster, 1)[1].has("gap_ms"),
		"Survival results do not invent race gaps")
	var extras := {"claims": Claims.compile(frame.cars, roster, {}), "xp":{"before":450, "after":650}}
	panel.results(frame, frame.cars[0], roster, false, true, extras)
	await _settle()
	var winner: Control = panel.find_child("Winner", true, false)
	var xp: Control = panel.find_child("Experience", true, false)
	_check(winner._cars.size() == 1 and not winner.is_processing(), "Reduced motion freezes the winner")
	_check(xp._total.text == "+200 XP" and xp._level.text == "Lv 2" and xp._bar.value == 150.,
		"Reduced motion shows earned XP immediately")
	panel.gamepad_cycle(1)
	await _settle()
	var stage: Control = panel._pages[1]._scene
	_check(stage._cars.size() == 3 and stage.rows[2].car == roster[3].car, "Podium shows the three real finishers")
	_check(not stage.is_processing(), "Reduced motion freezes podium")
	panel.gamepad_cycle(-1)
	await _settle()
	_check(not stage.is_visible_in_tree() and not stage.is_processing(), "Hidden podium does not animate")
	panel.queue_free()
	await _settle()
