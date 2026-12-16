extends Control

signal back_requested
signal garage_requested
signal prepare_requested

const Workshop := preload("res://client/ui/workshop.gd")
const CupPlan := preload("res://client/game/cup_plan.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Board := preload("res://client/ui/finish_board.gd")
const Crew := preload("res://client/game/crew.gd")
const ConnectionMeter := preload("res://client/ui/connection.gd")
const SocialHub := preload("res://client/ui/social_hub.gd")
const SocialClient := preload("res://client/network/club_client.gd")
const Chat := preload("res://client/ui/room_chat.gd")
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
var report := {}
var _history: Button
var _done: Button
var _report_button: Button
var _page: Control
var _page_source: Button
var _page_revision := -1
var _rules: Button
var _event: Button
var _vote: Button
var _cup: Button
var _garage: Button
var _practice: Button
var _edit_track: Button
var _opening_sheet := false
var _split: Button
var _party: LocalParty
var _browse: Button
var _invite: Button
var _friends: Button
var _room_friends: Button
var _chat: Button
var _unread := 0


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
		_party.notice.connect(_local_notice)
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
	actions.add_child(UI.button("Guide", func(): Guide.open(self, "join"), "Quiet", 48))
	%Options.add_child(actions)
	_connect_actions(actions)
	_hint = UI.centered(UI.label("", 16, false, UI.SUBTLE))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Options.add_child(_hint)
	%CrewEditor.canceled.connect(_close_crews)
	%CrewEditor.saved.connect(_save_crews)
	_car_button = UI.button("Garage", garage_requested.emit, "Quiet", 49)
	var commons := UI.row(8)
	_room_friends = UI.button("Friends", _show_friends, "Quiet", 49)
	_chat = UI.button("Chat", _show_chat, "Quiet", 49)
	for button in [_car_button, _room_friends, _chat]:
		button.add_theme_font_size_override("font_size", 18)
		commons.add_child(UI.expand(button))
	%Options.add_child(commons)
	_connect_actions(commons)
	_start_button = UI.button("Start race", GameSession.start_race, "Primary", 59)
	_start_button.name = "StartRace"
	%Options.add_child(_start_button)
	%PlayerName.text_changed.connect(func(_value): _notice(""))
	%PlayerName.text_submitted.connect(_submit_name)
	%InviteCode.text_changed.connect(_format_code)
	%InviteCode.text_submitted.connect(func(_value): _join())
	var banner := UI.row()
	var heading: Label = %Entry.get_node("Heading")
	%Entry.add_child(banner)
	%Entry.move_child(banner, 0)
	heading.reparent(banner, false)
	heading.add_theme_font_size_override("font_size", 28)
	UI.expand(heading)
	_friends = UI.button("Friends & clubs", _show_friends, "Quiet", 46)
	_friends.add_theme_font_size_override("font_size", 18)
	banner.add_child(_friends)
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
	_edit_track = UI.button("Workshop", _build_together, "Quiet", 48)
	_edit_track.name = "BuildTogether"
	for button in [_garage, _practice, _cup, _edit_track]:
		button.add_theme_font_size_override("font_size", 16)
	views.add_child(UI.expand(_practice))
	views.add_child(UI.expand(_garage))
	views.add_child(UI.expand(_edit_track))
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
	var history_actions := UI.row(10)
	%HistoryRows.get_parent().add_child(history_actions)
	_report_button = UI.button("Friendship report", _toggle_report, "Quiet")
	history_actions.add_child(UI.expand(_report_button))
	history_actions.add_child(UI.expand(_done))
	%Copy.visible = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	%Copy.pressed.connect(_copy_code)
	%CopyTimer.timeout.connect(func(): %Copy.text = "Copy")

	GameSession.chat_received.connect(_incoming_chat)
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


# When Adaptive fills the whole row on phones, automatic left/right traversal
# can jump back to it from Vote and leave Race rules and Garage out of reach.
func _connect_actions(row: HBoxContainer) -> void:
	for i in range(1, row.get_child_count()):
		var previous := row.get_child(i - 1) as Button
		var next := row.get_child(i) as Button
		previous.focus_neighbor_right = previous.get_path_to(next)
		next.focus_neighbor_left = next.get_path_to(previous)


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
	elif %Room.visible:
		# Inspect driver pings without changing the crew or resetting a cup.
		var focus := get_viewport().gui_get_focus_owner()
		if focus and focus.get_parent() == _mode and not _mode.get_node("Next").disabled:
			_cycle_mode(direction)
		else:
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
	_report_button.visible = not report.is_empty()
	_report_button.text = "Friendship report"
	%LastCircuit.text = "Final standings   ·   " + _last_circuit
	var board := Board.new()
	%HistoryRows.add_child(board)
	board.display(_last)
	%Stage.hide()
	%History.show()
	_done.grab_focus()


func _toggle_report() -> void:
	if %HistoryRows.get_node_or_null("Friendship"):
		_show_history()
		_report_button.grab_focus()
		return
	UI.clear(%HistoryRows)
	%LastCircuit.text = "Friendship report"
	var sheet := preload("res://client/ui/friendship_report.gd").new()
	sheet.populate(report)
	%HistoryRows.add_child(sheet)
	_report_button.text = "Final standings"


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
	editor.pairs = GameSession.mode == "pairs"
	editor.couch = _party != null and not _party.guests.is_empty()
	editor.editable = GameSession.is_host()
	editor.selected.connect(func(id: String):
		var options := GameSession.options.duplicate()
		if options.get("event", "") != id:
			options.erase("playlist")
		Events.choose(options, id, GameSession.mode in ["pairs", "trios"])
		_save_rules(options)
	)
	_open_page(editor, _event)


func _edit_rules() -> void:
	var editor := Picker.new()
	editor.guided = Crew.guided(GameSession.mode)
	editor.mode = GameSession.mode
	editor.set_grid(Crew.cars(GameSession.players).size(), GameSession.players.size())
	_open_page(editor, _rules)
	editor.saved.connect(_save_rules)
	editor.open(GameSession.options, GameSession.mode in ["pairs", "trios"], GameSession.is_host(), true)


func _save_rules(options: Dictionary) -> void:
	CupPlan.normalize(options)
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
	planner.open(GameSession.track_id, GameSession.cup.rounds, GameSession.cup.get("schedule", []), true, GameSession.options, GameSession.mode, _party != null and not _party.guests.is_empty())
	planner.applied.connect(func(order: Array):
		var next := GameSession.options.duplicate()
		planner.apply_to(next, order)
		_save_rules(next)
	)


func _build_together() -> void:
	if GameSession.sheet.is_empty():
		if not GameSession.is_host() or _opening_sheet:
			return
		# Never send a private draft when opening a room. Start from the
		# already shared track or a built-in loop until the host chooses.
		_opening_sheet = true
		_edit_track.disabled = true
		var starter := GameSession.track_id if Data.Blueprint.custom(GameSession.track_id) else Data.Blueprint.new().code()
		GameSession.edit_sheet("open", starter, 0)
		return
	var page := Workshop.new()
	page.live = true
	_open_page(page, _edit_track)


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
	if _page is SocialHub:
		social_notice()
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
		GameSession.options.get("event", "") == "relay", GameSession.options.get("event", "") == "double", GameSession.options.mods)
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
	var stage: Control = _page if _page else %Stage
	if keyboard <= 0 or focus is not LineEdit:
		stage.position.y = 0.0
		return
	var bottom: float = focus.get_global_rect().end.y - stage.position.y
	var available := size.y * (1.0 - float(keyboard) / get_window().size.y)
	stage.position.y = minf(0, available - bottom - 12)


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


func _show_friends() -> void:
	var entry := GameSession.state == "idle"
	if entry and not _select_server():
		return
	var page := SocialHub.new()
	page.suggested_name = %PlayerName.text
	page.join_requested.connect(_join_friend)
	_open_page(page, _friends if entry else _room_friends)


func _join_friend(code: String) -> void:
	if GameSession.state == "in_room":
		if _party and not _party.guests.is_empty():
			_page._status.text = "Remove local guests under Split screen before switching rooms."
			return
		_dismiss_page()
		GameSession.leave_room()
	if GameSession.state == "idle":
		if %PlayerName.text.strip_edges().is_empty() and SocialClient.signed_in():
			%PlayerName.text = SocialClient.profile.name
		receive_invite(code, true)


func _show_chat() -> void:
	_unread = 0
	_chat.text = "Chat"
	_open_page(Chat.new(), _chat)


func _incoming_chat() -> void:
	if _page is not Chat:
		_unread = mini(50, _unread + 1)
		_chat.text = "Chat · %d" % _unread


func social_notice() -> void:
	var waiting := false
	if SocialClient.signed_in():
		var data := SocialClient.profile
		waiting = not data.requests.is_empty() or data.friends.any(func(f):
			return f.has("code") and f.code != GameSession.room_code)
	_friends.text = "Friends  •" if waiting else "Friends & clubs"
	_room_friends.text = "Friends  •" if waiting else "Friends"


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


func _local_notice(message: String) -> void:
	# A local guest can own host actions after P1 reconnects.
	if _page is Workshop:
		_page._notice(message)
	elif _opening_sheet:
		_error(message)
	else:
		_notice(message, true)


func _error(message: String) -> void:
	if _opening_sheet:
		_opening_sheet = false
		_refresh()
	if _page is Workshop and GameSession.state == "in_room":
		return # Live editor displays the rejection without losing the draft.
	_dismiss_page()
	_notice(message, true)


func _refresh() -> void:
	var connecting := GameSession.state == "connecting"
	var reconnecting := GameSession.state == "reconnecting"
	if GameSession.state == "idle":
		_opening_sheet = false
		_last.clear()
		_last_circuit = ""
		report = {}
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
	_friends.disabled = connecting
	_room_friends.disabled = reconnecting or _preparing
	_chat.disabled = reconnecting or _preparing
	if GameSession.state == "idle":
		_unread = 0
		_chat.text = "Chat"
	social_notice()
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
	if _opening_sheet and not GameSession.is_host():
		_opening_sheet = false
	if _opening_sheet and GameSession.sheet:
		_opening_sheet = false
		if not _page and GameSession.phase == "lobby" and not _preparing:
			_build_together()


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
	_edit_track.disabled = _practice.disabled or GameSession.spectating or (GameSession.sheet.is_empty() and (not host or _opening_sheet))
	_edit_track.text = "Edit map" if GameSession.sheet else "Workshop"
	_edit_track.theme_type_variation = "Primary" if GameSession.sheet else "Quiet"
	_edit_track.tooltip_text = "Edit a shared circuit, then test it in Practice. The host opens the editor first."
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
	elif GameSession.options.mods & Rules.SUPPORT:
		_hint.text = "Captain drives. Teammates control the camera." if GameSession.options.mods & Rules.BACKSEAT else "Captain drives. Teammates shift, cool and repair."
	elif event_id == "relay":
		_hint.text = "Pass the wheel every two rings."
	elif event_id == "double":
		_hint.text = "Captain steers the front. Partner steers the rear."
	elif event_id == "journey":
		_hint.text = "Vehicle damage carries through the series."
	elif event_id == "kiri":
		_hint.text = "The grid will switch to angkots for this race."
	elif event_id == "convoy":
		_hint.text = "Car 1 takes the truck. Even cars attack."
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
	var leg := int(GameSession.cup.round)
	var needs_pairs := CupPlan.includes_event(GameSession.options, "double", leg)
	var needs_relay := CupPlan.includes_event(GameSession.options, "relay", leg)
	var rival_rule := CupPlan.needs_rival(GameSession.options, leg)
	var missing_action := "Invite or add bots"
	if GameSession.options.mods & Rules.TELEPHONE and (players.size() < 3 or players.size() % 3 != 0):
		enough = false
		missing_action = "Complete the trios"
		_hint.text = "Broken Telephone needs three human players per car."
	elif Crew.guided(GameSession.mode) and players.size() < 2:
		missing_action = "Invite a navigator"
	elif needs_pairs and (players.size() < 2 or players.size() % 2 != 0):
		enough = false
		missing_action = "Invite a teammate"
		_hint.text = "Double Trouble needs two drivers per car. Invite one more."
	elif players.size() < 2 and (needs_relay or Rules.needs_crew(GameSession.options)):
		enough = false
		missing_action = "Invite a teammate"
		_hint.text = "Relay Race needs a teammate. Invite one more driver." if needs_relay else "Invite a teammate to share the car. Bots drive their own cars."
	elif rival_rule != "" and entries < 2:
		enough = false
		missing_action = "Add a rival"
		_hint.text = "%s needs two cars. Add a bot in Race rules." % rival_rule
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
