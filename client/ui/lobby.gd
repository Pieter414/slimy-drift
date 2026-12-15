extends Control

signal back_requested
signal garage_requested
signal prepare_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Board := preload("res://client/ui/finish_board.gd")
const Crew := preload("res://client/game/crew.gd")
const ConnectionMeter := preload("res://client/ui/connection.gd")
const Browser := preload("res://client/ui/room_browser.gd")
const Invites := preload("res://client/ui/room_invites.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Course := preload("res://client/ui/course_picker.gd")
const Picker := preload("res://client/ui/rule_picker.gd")
const Ballot := preload("res://client/ui/room_vote.gd")
const Planner := preload("res://client/ui/championship.gd")
const Cup := preload("res://client/ui/room_cup.gd")
const Garage := preload("res://client/ui/room_garage.gd")
const Events := preload("res://client/driving/events.gd")
const EventPicker := preload("res://client/ui/event_picker.gd")
const Rules := preload("res://client/game/rules.gd")
const LocalParty := preload("res://client/network/local_party.gd")
const PartyPage := preload("res://client/ui/room_party.gd")
const PlayerRow := preload("res://client/ui/player_row.gd")
const ROW_SCENE := preload("res://client/ui/player_row.tscn")
const ERROR_COLOR := Color("#a33351")

var _rows: Dictionary[int, PlayerRow] = {}
var _seats: Array[Dictionary] = []
var _is_ready := false
var _course := Course.new()
var _mode: HBoxContainer
var _adaptive: Button
var _hint: Label
var _crews: Button
var _car_button: Button
var _start_button: Button
var _preparing := false
var _last: Array[Dictionary] = []
var _last_circuit := ""
var _history: Button
var _done: Button
var _page: Control
var _page_source: Button
var _page_revision := -1
var _rules: Button
var _event: Button
var _vote: Button
var _cup: Button
var _garage: Button
var _practice: Button
var _split: Button
var _party: LocalParty
var _browse: Button
var _invite: Button


func _ready() -> void:
	%Server.visible = not OS.has_feature("web") and Endpoint.launch_url().is_empty()
	if %Server.visible:
		%Server.text = Endpoint.preferred
		var default_url := str(ProjectSettings.get_setting("slimmy/network/server_url", ""))
		if default_url.is_empty() and OS.is_debug_build():
			default_url = Endpoint.LOCAL_URL
		if not default_url.is_empty():
			%Server.placeholder_text = "Server   ·   " + default_url
		%Server.text_changed.connect(func(_value): _notice(""))
		%Server.text_submitted.connect(func(_value): %PlayerName.grab_focus())
	%Back.pressed.connect(back)
	var title := UI.row(8)
	%Options.add_child(title)
	%CourseHeader.reparent(title, false)
	%CourseHeader.add_theme_font_size_override("font_size", 20)
	%CourseHeader.custom_minimum_size.x = 210
	_event = UI.button("", _pick_event, "", 45)
	_event.add_theme_font_size_override("font_size", 17)
	_event.name = "Event"
	title.add_child(UI.expand(_event))
	%Options.add_child(_course)
	_course._preview.custom_minimum_size.y = 82
	_course.selected.connect(GameSession.set_circuit)
	_mode = UI.arrows("", _cycle_mode.bind(-1), _cycle_mode.bind(1))
	_mode.name = "Mode"
	%Options.add_child(UI.labeled("Mode", _mode))
	var rules := UI.row()
	_adaptive = UI.button("", _toggle_adaptive, "Quiet", 48)
	_adaptive.name = "Adaptive"
	_crews = UI.button("", _open_crews, "Quiet", 48)
	_crews.name = "Crews"
	rules.add_child(UI.expand(_adaptive))
	rules.add_child(UI.expand(_crews))
	if not Profile.handheld:
		_party = LocalParty.new()
		add_child(_party)
		_party.attach(GameSession)
		_party.changed.connect(_refresh)
		_party.notice.connect(_notice.bind(true))
		_split = UI.button("Split screen", _show_party, "Quiet", 48)
		_split.name = "LocalParty"
		_split.tooltip_text = "Race online with up to four local drivers on this desktop."
		rules.add_child(UI.expand(_split))
	%Options.add_child(rules)
	var actions := UI.row()
	_rules = UI.button("Race rules", _edit_rules, "Quiet", 48)
	_rules.name = "RaceRules"
	_vote = UI.button("Vote", _show_vote, "Quiet", 48)
	_vote.name = "Vote"
	actions.add_child(UI.expand(_rules))
	actions.add_child(UI.expand(_vote))
	%Options.add_child(actions)
	_hint = UI.centered(UI.label("", 16, false, UI.SUBTLE))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Options.add_child(_hint)
	%CrewEditor.canceled.connect(_close_crews)
	%CrewEditor.saved.connect(_save_crews)
	_car_button = UI.button("Garage", garage_requested.emit, "Quiet", 49)
	%Options.add_child(_car_button)
	_start_button = UI.button("Start race", GameSession.start_race, "Primary", 59)
	_start_button.name = "StartRace"
	%Options.add_child(_start_button)
	%PlayerName.text_changed.connect(func(_value): _notice(""))
	%PlayerName.text_submitted.connect(_submit_name)
	%InviteCode.text_changed.connect(_format_code)
	%InviteCode.text_submitted.connect(func(_value): _join())
	var entry := UI.row()
	%Entry.add_child(entry)
	%Entry.move_child(entry, %Create.get_index())
	%Create.reparent(entry, false)
	%Create.add_theme_font_size_override("font_size", 20)
	UI.expand(%Create)
	_browse = UI.button("Find a room", _directory, "Quiet", 65)
	_browse.name = "Browse"
	_browse.add_theme_font_size_override("font_size", 20)
	entry.add_child(UI.expand(_browse))
	_invite = UI.button("Invite", _manage_room, "Quiet", 46)
	_invite.name = "Manage"
	_invite.add_theme_font_size_override("font_size", 18)
	%Copy.get_parent().add_child(_invite)
	%Copy.get_parent().move_child(_invite, %Copy.get_index())
	%Create.pressed.connect(_create)
	%Join.pressed.connect(_join)
	%Cancel.pressed.connect(GameSession.leave_room)
	%Leave.pressed.connect(GameSession.leave_room)
	%Wave.pressed.connect(_send_wave)
	%WaveCooldown.timeout.connect(func(): %Wave.disabled = GameSession.state != "in_room")
	%Ready.pressed.connect(_ready_pressed)
	var views := UI.row()
	_garage = UI.button("Live garage", _show_garage, "Quiet", 48)
	_garage.name = "LiveGarage"
	_cup = UI.button("Grand Prix", _show_cup, "Quiet", 48)
	_cup.name = "GrandPrix"
	_practice = UI.button("Practice", GameSession.practice.bind(true), "Quiet", 48)
	_practice.name = "Practice"
	_practice.tooltip_text = "Take your own car for a spin with other waiting drivers."
	for button in [_garage, _practice, _cup]:
		button.add_theme_font_size_override("font_size", 18)
	views.add_child(UI.expand(_practice))
	views.add_child(UI.expand(_garage))
	views.add_child(UI.expand(_cup))
	%Room.add_child(views)
	%Room.move_child(views, %RosterScroll.get_index() + 1)
	_history = UI.button("Last race", _show_history, "Quiet", 54)
	_history.name = "LastRace"
	_history.add_theme_font_size_override("font_size", 18)
	%Ready.get_parent().add_child(_history)
	%Ready.get_parent().move_child(_history, %Ready.get_index())
	_history.hide()
	_done = UI.button("Back to room", _hide_history, "Primary")
	%HistoryRows.get_parent().add_child(_done)
	%Copy.visible = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	%Copy.pressed.connect(_copy_code)
	%CopyTimer.timeout.connect(func(): %Copy.text = "Copy")

	GameSession.state_changed.connect(_refresh)
	GameSession.error_received.connect(_error)
	GameSession.wave_received.connect(_wave_received)
	GameSession.ping_changed.connect(_ping)
	GameSession.connections_changed.connect(_links)
	set_process(DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD))
	_refresh()


func back() -> void:
	if _page:
		_page.back()
	elif %History.visible:
		_hide_history()
	elif %CrewEditor.visible:
		%CrewEditor.back()
	elif GameSession.state != "idle":
		GameSession.leave_room()
	else:
		back_requested.emit()


func gamepad_default() -> Control:
	if _page:
		return _page.gamepad_default()
	if %History.visible:
		return _done
	if %CrewEditor.visible:
		return %CrewEditor.gamepad_default()
	if GameSession.state == "connecting":
		return %Cancel
	if GameSession.state == "reconnecting":
		return %Leave
	if %Room.visible:
		return %Ready if _start_button.disabled else _start_button
	if %PlayerName.text.strip_edges().is_empty():
		return %PlayerName
	return %Create if %InviteCode.text.is_empty() else %Join


func gamepad_cycle(direction: int) -> void:
	if _page:
		_page.gamepad_cycle(direction)
	elif %History.visible:
		return
	elif %CrewEditor.visible:
		%CrewEditor.gamepad_cycle(direction)
	elif %Room.visible and not _mode.get_node("Next").disabled:
		_cycle_mode(direction)
	elif %Room.visible:
		%RosterScroll.scroll_vertical += direction * 230


func _cycle_mode(direction: int) -> void:
	var index := posmod(Crew.MODES.find(GameSession.mode) + direction, Crew.MODES.size())
	if GameSession.players.size() > Crew.capacity(Crew.MODES[index]):
		index = posmod(index + direction, Crew.MODES.size())
	GameSession.set_rules(Crew.MODES[index], GameSession.adaptive)


func remember_results(snapshot: Dictionary) -> void:
	var cars := {}
	for car in GameSession.cars():
		cars[car.id] = car
	_last = Board.capture(snapshot, cars, GameSession.team_id())
	_last_circuit = Data.route(GameSession.track_id).name


func _show_history() -> void:
	if _last.is_empty() or not _history.visible:
		return
	UI.clear(%HistoryRows)
	%LastCircuit.text = "Final standings   ·   " + _last_circuit
	var board := Board.new()
	%HistoryRows.add_child(board)
	board.display(_last)
	%Stage.hide()
	%History.show()
	_done.grab_focus()


func _hide_history() -> void:
	%History.hide()
	%Stage.show()
	if _history.is_visible_in_tree():
		_history.grab_focus()


func _toggle_adaptive() -> void:
	GameSession.set_rules(GameSession.mode, not GameSession.adaptive)


func _pick_event() -> void:
	var editor := EventPicker.new()
	editor.current = GameSession.options.get("event", "")
	editor.shared = GameSession.mode in ["pairs", "trios"]
	editor.couch = _party != null and not _party.guests.is_empty()
	editor.editable = GameSession.is_host()
	editor.selected.connect(func(id: String):
		var options := GameSession.options.duplicate()
		Events.choose(options, id, GameSession.mode in ["pairs", "trios"])
		_save_rules(options)
	)
	_open_page(editor, _event)


func _edit_rules() -> void:
	var editor := Picker.new()
	editor.guided = Crew.guided(GameSession.mode)
	editor.set_grid(Crew.cars(GameSession.players).size(), GameSession.players.size())
	_open_page(editor, _rules)
	editor.saved.connect(_save_rules)
	editor.open(GameSession.options, GameSession.mode in ["pairs", "trios"], GameSession.is_host(), true)


func _save_rules(options: Dictionary) -> void:
	_dismiss_page()
	if options != GameSession.options:
		GameSession.set_options(options)


func _show_cup() -> void:
	if GameSession.cup.rounds == 1 and GameSession.is_host():
		_plan_cup()
		return
	var cup := Cup.new()
	_open_page(cup, _cup)
	cup.plan.connect(func():
		_dismiss_page()
		_plan_cup()
	)


func _plan_cup() -> void:
	var planner := Planner.new()
	_open_page(planner, _cup)
	planner.open(GameSession.track_id, GameSession.cup.rounds, GameSession.cup.get("schedule", []), true)
	planner.applied.connect(func(order: Array):
		var next := GameSession.options.duplicate()
		next.schedule = order
		next.rounds = planner.order.size()
		_save_rules(next)
	)


func _show_garage() -> void:
	_open_page(Garage.new(), _garage)


func _show_party() -> void:
	if Profile.handheld or not _party or not _party.supported():
		return
	var editor := PartyPage.new()
	editor.party = _party
	_open_page(editor, _split)


func _show_vote() -> void:
	_open_page(Ballot.new(), _vote)


func _open_page(page: Control, source: Button) -> void:
	%Stage.hide()
	_page = page
	_page_source = source
	_page_revision = GameSession.revision
	add_child(page)
	page.canceled.connect(_dismiss_page)


func _dismiss_page() -> void:
	if not _page:
		return
	_page.hide()
	_page.queue_free()
	_page = null
	%Stage.show()
	if _page_source.is_visible_in_tree() and not _page_source.disabled:
		_page_source.grab_focus()


func _refresh_page() -> void:
	if not _page:
		return
	if GameSession.state != "in_room" or GameSession.phase != "lobby":
		_dismiss_page()
	elif _page is PartyPage and (not _party or not _party.supported()):
		_dismiss_page()
	elif _page is Planner:
		if _page_revision != GameSession.revision or not GameSession.is_host():
			_dismiss_page()
			_notice("Room updated. Review the running order.")
	elif _page is Picker or _page is EventPicker:
		if _page_revision != GameSession.revision or _page.editable != GameSession.is_host():
			_dismiss_page()
			_notice("Room updated. Check the new rules.")
		elif _page is Picker:
			_page.set_grid(Crew.cars(GameSession.players).size(), GameSession.players.size())
	elif _page is Cup and GameSession.cup.rounds == 1:
		_dismiss_page()
	else:
		_page.refresh()


func _open_crews() -> void:
	if _crews.disabled:
		return
	%Stage.hide()
	%CrewEditor.open(_seats, GameSession.mode, GameSession.revision, GameSession.is_host(),
		GameSession.options.get("event", "") == "relay")
	%CrewEditor.gamepad_default().grab_focus()


func _close_crews() -> void:
	%CrewEditor.hide()
	%Stage.show()
	if _crews.is_visible_in_tree() and not _crews.disabled:
		_crews.grab_focus()


func _save_crews(assignments: Array) -> void:
	_close_crews()
	GameSession.set_crew(assignments)


func _links() -> void:
	for id in _rows:
		_rows[id].connection(GameSession.connections.get(id, -1), GameSession.state == "in_room")


func _ping(ms: int) -> void:
	%Ping.text = "Ping  —" if ms < 0 else "Ping  " + ConnectionMeter.latency(ms)
	%Ping.add_theme_color_override("font_color", ERROR_COLOR if ConnectionMeter.level(ms) == 1 else UI.SUBTLE)
	%Ping.tooltip_text = "Your game’s round trip to the server. Driver rows show the server’s own measurements."


func _process(_delta: float) -> void:
	var keyboard := DisplayServer.virtual_keyboard_get_height()
	var focus := get_viewport().gui_get_focus_owner()
	if keyboard <= 0 or focus is not LineEdit:
		%Stage.position.y = 0.0
		return
	var bottom: float = focus.get_global_rect().end.y - %Stage.position.y
	var available := size.y * (1.0 - float(keyboard) / get_window().size.y)
	%Stage.position.y = minf(0, available - bottom - 12)


func _format_code(text: String) -> void:
	_notice("")
	if text == text.to_upper():
		return
	var caret: int = %InviteCode.caret_column
	%InviteCode.text = text.to_upper()
	%InviteCode.caret_column = caret


func _submit_name(_text: String) -> void:
	if not %InviteCode.text.strip_edges().is_empty():
		_join()
	elif Profile.handheld:
		# Done closes the mobile keyboard. Leave room creation to the button.
		%PlayerName.release_focus()
	else:
		_create()


func _create() -> void:
	if _select_server():
		GameSession.create_room(%PlayerName.text, Profile.model, Profile.paint, Profile.style)


func _ready_pressed() -> void:
	if _is_ready or prepare_requested.get_connections().is_empty():
		GameSession.set_ready(not _is_ready)
	elif not _preparing:
		preparing(true)
		prepare_requested.emit()


func preparing(active: bool) -> void:
	_preparing = active
	_refresh()


func is_preparing() -> bool:
	return _preparing


func _directory() -> void:
	if not _select_server():
		return
	var browser := Browser.new()
	browser.chosen.connect(receive_invite.bind(true))
	_open_page(browser, _browse)


func receive_invite(code: String, join := false) -> void:
	_dismiss_page()
	%InviteCode.text = code
	if %PlayerName.text.strip_edges().is_empty():
		%PlayerName.grab_focus()
	elif join:
		_join()
	else:
		UI.focus(%Join)


func _manage_room() -> void:
	_open_page(Invites.new(), _invite)


func _join() -> void:
	if _select_server():
		GameSession.join_room(%PlayerName.text, %InviteCode.text, Profile.model, Profile.paint, Profile.style, true)


func _select_server() -> bool:
	if not %Server.visible:
		return true
	var server := Endpoint.from_field(%Server.text, OS.is_debug_build())
	if server.is_empty() and not %Server.text.strip_edges().is_empty():
		_notice("Enter a host such as play.example.com or localhost.", true)
		return false
	if server != Endpoint.preferred:
		Endpoint.preferred = server
		Profile.update()
	if Endpoint.resolve().is_empty():
		_notice("Enter the host your friends use, or localhost for a local server.", true)
		return false
	return true


func _copy_code() -> void:
	DisplayServer.clipboard_set(GameSession.room_code)
	%Copy.text = "Copied"
	%CopyTimer.start()


func _notice(message: String, is_error := false) -> void:
	%Status.text = message
	%Status.visible = not message.is_empty()
	if is_error:
		%Status.add_theme_color_override("font_color", ERROR_COLOR)
	else:
		%Status.remove_theme_color_override("font_color")


func _error(message: String) -> void:
	_dismiss_page()
	_notice(message, true)


func _refresh() -> void:
	var connecting := GameSession.state == "connecting"
	var reconnecting := GameSession.state == "reconnecting"
	if GameSession.state == "idle":
		_last.clear()
		_last_circuit = ""
	_history.visible = not _last.is_empty() and GameSession.phase == "lobby"
	if %History.visible and not _history.visible:
		_hide_history()
	%Room.visible = GameSession.state == "in_room" or reconnecting
	%Card.custom_minimum_size.x = 550 if %Room.visible else 456
	%Setup.visible = %Room.visible
	%Hero.visible = not %Room.visible
	%Back.visible = not %Room.visible and not connecting
	%Entry.visible = not %Room.visible
	%PlayerName.editable = not connecting
	%Server.editable = not connecting
	%InviteCode.editable = not connecting
	%Create.disabled = connecting
	%Join.disabled = connecting
	_browse.disabled = connecting
	_invite.disabled = reconnecting or _preparing
	_invite.text = "Public" if GameSession.listed else "Invite"
	_invite.tooltip_text = "Share a QR code, list this room or save your rules."
	%Cancel.visible = connecting
	%Leave.text = "Cancel" if reconnecting else "Leave"
	%Wave.disabled = reconnecting or not %WaveCooldown.is_stopped()
	%Ready.disabled = reconnecting or _preparing
	_notice("")
	if connecting:
		_notice("Connecting…")
	elif reconnecting:
		_notice("Connection lost. Reconnecting…")
	# Duplicate names are legal. Distinguish them in both views without
	# rewriting the authoritative player names or a saved driver profile.
	_seats = GameSession.players.duplicate(true)
	for seat in _seats:
		seat.local = seat.id == GameSession.player_id
		if GameSession.players.any(func(p): return p.id != seat.id and p.name == seat.name):
			seat.name = "#%d  %s" % [seat.id, seat.name]
	if %CrewEditor.visible:
		if GameSession.state != "in_room" or GameSession.phase != "lobby":
			_close_crews()
		elif %CrewEditor.revision != GameSession.revision or %CrewEditor.editable != GameSession.is_host():
			_close_crews()
			_notice("Room updated. Check the new seats.")
		else:
			%CrewEditor.update_people(_seats)
	if not %Room.visible:
		%Copy.text = "Copy"
	%RoomCode.text = GameSession.room_code
	_ping(GameSession.ping_ms)
	var cars := Crew.cars(_seats)
	if %Room.visible:
		_refresh_setup(reconnecting, cars.size())
	_refresh_players(cars)
	if _party and not _party.guests.is_empty() and GameSession.phase == "lobby":
		_is_ready = _party.all_ready()
		%Ready.text = "Unready all" if _is_ready else "Ready all"
		var waiting := _party.pending()
		if not waiting.is_empty():
			%Ready.disabled = true
			_start_button.disabled = true
			_notice(waiting)
	if _preparing:
		%Ready.text = "Loading…"
	_refresh_page()


func _refresh_setup(reconnecting: bool, car_count: int) -> void:
	var host := GameSession.is_host()
	var players := GameSession.players
	var shared := GameSession.mode != "classic"
	var editable := not reconnecting and not _preparing and GameSession.phase == "lobby"
	%RosterScroll.custom_minimum_size.y = clampi(players.size() * (66 if shared else 49), 100, 294)
	%Count.text = "Players  %d / %d" % [players.size(), GameSession.capacity]
	var rivals := GameSession.bots.size()
	var entries := car_count + rivals
	if rivals:
		%Count.text += "   ·   %d cars, %d %s" % [entries, rivals, "bot" if rivals == 1 else "bots"]
	elif shared and players.size() > 1:
		%Count.text += "   ·   " + ("Co-op" if car_count == 1 else "%d cars" % car_count)
	_course.display(GameSession.track_id, GameSession.laps, host and editable,
		Rules.minimum_laps(GameSession.options), GameSession.options.get("event", ""))
	%CourseHeader.text = "Setup" if host else "Details"
	var event_id: String = GameSession.options.get("event", "")
	_event.text = Events.title(event_id) + "  ›"
	_event.tooltip_text = Events.tip(event_id)
	_event.disabled = not editable
	var modifiers := Rules.names(GameSession.options.mods)
	if shared and GameSession.options.swap:
		modifiers.append("Hot Swap")
	_rules.text = "Race rules" if modifiers.is_empty() else "Race rules  ·  %d" % modifiers.size()
	_rules.disabled = not editable
	_rules.tooltip_text = ", ".join(modifiers) if modifiers else "Grand Prix, bots and chaos modifiers"
	var votes := players.filter(func(p): return p.online and p.get("vote", "") != "").size()
	_vote.text = "Vote for map" if votes == 0 else "Map votes  ·  %d" % votes
	_vote.disabled = not editable
	_garage.disabled = not editable
	_practice.disabled = not editable or players.any(func(p): return p.id == GameSession.player_id and p.ready)
	_cup.visible = GameSession.cup.rounds > 1 or host
	_cup.disabled = not editable
	_cup.text = "Plan GP" if GameSession.cup.rounds == 1 else "GP   %d / %d" % [GameSession.cup.round, GameSession.cup.rounds]
	_mode.get_node("Value").text = Crew.mode_name(GameSession.mode)
	for key in ["Next", "Previous"]:
		_mode.get_node(key).disabled = not (host and editable)
	_adaptive.text = "Adaptive  ·  " + ("On" if GameSession.adaptive else "Off")
	_adaptive.disabled = not (host and editable) or Events.platform(event_id)
	_adaptive.tooltip_text = "Trailing cars gain grip, steering and speed. Leaders lose a little of each."
	if Events.platform(event_id):
		_adaptive.text = "Adaptive  ·  N/A"
		_adaptive.tooltip_text = "Platform events have no course progress. Your setting returns on circuits."
	_crews.text = "Edit crews" if host else "View crews"
	_crews.visible = shared
	if _split:
		_split.visible = _party.supported()
		_split.disabled = not editable or _party.max_seats() < 2
		_split.text = "Split screen" if _party.guests.is_empty() else "Local  ·  %d" % (_party.guests.size() + 1)
		_practice.text = "Practice" if _party.guests.is_empty() else "P1 practice"
	_crews.disabled = not editable or not shared or players.size() < 2
	_hint.text = "Trailing cars gain grip, steering and speed."
	if not GameSession.adaptive:
		_hint.text = "Race without catch-up assists."
	if Crew.guided(GameSession.mode):
		_hint.text = "Driver sees a sliver. Guides call turns." if players.size() > 1 else "Invite a navigator to start."
	elif event_id == "relay":
		_hint.text = "Pass the wheel every two rings."
	elif event_id == "seek":
		_hint.text = "Tiny cars. Hide on separate screens."
	elif event_id == "arena":
		_hint.text = "Stay on the disc. No catch-up assists or pit stops."
	elif not modifiers.is_empty():
		var list := ", ".join(modifiers.slice(0, 2))
		_hint.text = list + (" and %d more" % (modifiers.size() - 2) if modifiers.size() > 2 else "")
	elif entries == 1 and players.size() > 1:
		_hint.text = "Co-op time trial. Adaptive needs a second car."
	elif entries == 1:
		_hint.text = "Invite a friend or add bots in Race rules."
	elif players.size() > Crew.MAX_CARS:
		_hint.text = "Classic fits 10 drivers. Use Pairs or Trios for this group."
	_car_button.disabled = not editable
	var ready := players.all(func(p): return p.ready and p.online)
	var enough := players.size() >= 2 or (rivals > 0 and not Crew.guided(GameSession.mode))
	var missing_action := "Invite or add bots"
	if Crew.guided(GameSession.mode) and players.size() < 2:
		missing_action = "Invite a navigator"
	elif players.size() < 2 and (event_id == "relay" or Rules.needs_crew(GameSession.options)):
		enough = false
		missing_action = "Invite a teammate"
		_hint.text = "Invite a teammate to share the car. Bots drive their own cars."
	elif Events.needs_rivals(event_id, GameSession.options.mods) and entries < 2:
		enough = false
		missing_action = "Add a rival"
		_hint.text = "%s needs two cars. Add a bot in Race rules." % Events.rival_requirement(event_id, GameSession.options.mods)
	_start_button.disabled = not editable or not host or not enough or not ready
	if not host:
		_start_button.text = "Waiting for host"
	elif not enough:
		_start_button.text = missing_action
	elif not ready:
		_start_button.text = "Waiting for drivers"
	elif GameSession.cup.rounds > 1:
		_start_button.text = "Start round %d" % GameSession.cup.round
	else:
		_start_button.text = "Start co-op" if entries == 1 else "Start race"


func _refresh_players(cars: Array[Dictionary]) -> void:
	# Keep live rows across updates so other players can wave while someone readies up.
	var members: Array[int] = []
	var people := {}
	for player in _seats:
		people[player.id] = player
	for i in cars.size():
		var car := cars[i]
		var number := i + 1 if GameSession.mode != "classic" else 0
		for id: int in car.members:
			var player: Dictionary = people[id]
			if not _rows.has(id):
				_rows[id] = ROW_SCENE.instantiate()
				%Roster.add_child(_rows[id])
			%Roster.move_child(_rows[id], members.size())
			members.append(id)
			_rows[id].display(player, car, number, id == GameSession.host_id)
			if _party and not _party.guests.is_empty():
				var slot := _party.seat_index(id)
				if slot >= 0:
					_rows[id].mark_local(slot + 1)
			if player.local:
				_is_ready = player.ready
				%Ready.text = "Unready" if _is_ready else "Ready"
				var model: String = Data.cars[player.car].name
				_car_button.text = ("Garage" if id == car.id else "My garage") + "   ·   " + model
	for id in _rows.keys():
		if id not in members:
			_rows[id].queue_free()
			_rows.erase(id)
	_links()


func _send_wave() -> void:
	%Wave.disabled = true
	%WaveCooldown.start()
	GameSession.wave()


func _wave_received(id: int) -> void:
	if _rows.has(id):
		_rows[id].wave()
