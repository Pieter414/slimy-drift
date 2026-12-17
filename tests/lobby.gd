extends SceneTree
## Run against a local server with at least three seats per room.
## godot --headless --path . --script res://tests/lobby.gd

const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")

var _lobby: Control
var _local: Session
var _guest := Session.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func(): _fail("global timeout"))
	_local = root.get_node("GameSession")
	root.add_child(_guest)
	_lobby = load("res://client/ui/lobby.tscn").instantiate()
	root.add_child(_lobby)
	var status: Label = _lobby.get_node("%Status")
	var room: Control = _lobby.get_node("%Room")
	var roster: Control = _lobby.get_node("%Roster")
	var code: Label = _lobby.get_node("%RoomCode")
	var ready: Button = _lobby.get_node("%Ready")

	await _click("%Create")
	if not status.is_visible_in_tree() or status.text.is_empty() or room.visible:
		_fail("empty name should show feedback on the entry screen")
		return
	await _type_text(_lobby.get_node("%PlayerName"), "Host")
	if status.visible:
		_fail("typing should clear the validation message")
		return
	await _click("%Create")
	if not await _until("room appears", func(): return room.is_visible_in_tree()):
		return
	if code.text != _local.room_code or code.text.is_empty() or status.visible:
		_fail("room should display its code and clear old feedback")
		return

	_guest.join_room("Guest", code.text, "bison", 4)
	if not await _until("two visible players", func(): return roster.get_child_count() == 2):
		return
	var visitor := roster.get_child(1)
	if visitor.get_node("%PlayerName").text != "Guest" or visitor.get_node("%You").visible:
		_fail("guest row identity")
		return
	if not await _room_listing():
		return
	if not await _controller_room():
		return
	if not await _room_presets():
		return
	if not await _room_tools():
		return
	await _click("%Ready")
	if not await _until("ready button updates", func(): return ready.text == "Unready"):
		return
	await _click("%Wave")
	var wave: Control = roster.get_child(0).get_node("Wave")
	if not await _until("local wave animates", wave.is_visible_in_tree):
		return
	_guest.wave()
	var reply: Control = visitor.get_node("Wave")
	if not await _until("guest wave animates", reply.is_visible_in_tree):
		return
	if not await _crew_setup(ready):
		return

	await _click("%Leave")
	var back := func(): return not room.visible and _guest.players.size() == 1
	if not await _until("leave returns to entry", back):
		return
	var invite: LineEdit = _lobby.get_node("%InviteCode")
	await _type_text(invite, _guest.room_code.to_lower())
	if invite.text != _guest.room_code:
		_fail("invite code should normalize to uppercase")
		return
	await _click("%Join")
	var rejoined := func(): return room.visible and roster.get_child_count() == 2
	if not await _until("join rebuilds the roster", rejoined):
		return
	if _lobby._ticket.listing.visible:
		_fail("guest must not see the host visibility switch")
		return
	await _press(_lobby._presets)
	if not _lobby._page or not _lobby._page._apply.disabled or _lobby._page._save.disabled:
		_fail("a guest can keep a setup but only the host applies presets")
		return
	_lobby.back()
	await _press(_lobby._crews)
	var editor := _lobby.get_node("%CrewEditor")
	if not editor.visible or editor.editable or not _lobby._adaptive.disabled or editor.get_node("%Save").visible:
		_fail("only the current host can change rules or crews")
		return
	_lobby.back()
	if editor.visible or _local.state != "in_room":
		_fail("back from crew view should return to the lobby")
		return
	_local.leave_room()
	_guest.leave_room()
	print("Lobby UI smoke test passed")
	quit(0)


func _room_listing() -> bool:
	var action: Button = _lobby._ticket.listing
	var code := _local.room_code
	if _local.listed or not action.is_visible_in_tree() or action.disabled or action.text != "Make public":
		_fail("private by default with an obvious host control")
		return false
	await _press(action)
	if not _lobby._page or _lobby._page.name != "RoomListing" or _local.listed:
		_fail("sharing the code requires confirmation")
		return false
	await _press(_lobby._page.close_button)
	if _lobby._page or _local.listed or not action.has_focus():
		_fail("keep private restores the host control")
		return false
	await _press(_lobby._invite)
	await _press(_lobby._page._public)
	if not _lobby._page or _lobby._page.name != "RoomListing":
		_fail("Invite requires the same consent")
		return false
	await _press(_lobby._page._confirm)
	if not await _until("public visibility", func(): return _local.listed and _guest.listed):
		return false
	if _lobby._page or action.text != "Make private" or _lobby._ticket._caption.text != "PUBLIC ROOM":
		_fail("public state reported in the lobby")
		return false
	await _press(action)
	if not await _until("private visibility", func(): return not _local.listed and not _guest.listed):
		return false
	if _local.room_code != code or _guest.room_code != code or _lobby._ticket._caption.text != "PRIVATE ROOM":
		_fail("hiding a room keeps the invite and drivers")
		return false
	return true


func _controller_room() -> bool:
	var profile := root.get_node("Profile")
	var handheld: bool = profile.handheld
	profile.handheld = true
	_lobby._refresh()
	var roster: Control = _lobby.get_node("%Roster")
	var scroll: ScrollContainer = _lobby.get_node("%RosterScroll")
	# Exercise a long roster without opening a socket for every row.
	var original := roster.custom_minimum_size
	roster.custom_minimum_size.y = 730
	await process_frame
	await process_frame
	for row: Control in [_lobby._vote.get_parent(), _lobby._room_friends.get_parent()]:
		var middle := row.get_child(1) as Button
		if middle.find_valid_focus_neighbor(SIDE_LEFT) != row.get_child(0) or middle.find_valid_focus_neighbor(SIDE_RIGHT) != row.get_child(2):
			_fail("controller reaches all actions without the split-screen button")
			return false
	_lobby.get_node("%Ready").grab_focus()
	_lobby.gamepad_cycle(1)
	if scroll.scroll_vertical <= 0:
		_fail("host can scroll through ping rows without switching mode")
		return false
	_lobby.gamepad_cycle(-1)
	roster.custom_minimum_size = original
	profile.handheld = handheld
	_lobby._refresh()
	return true


func _room_presets() -> bool:
	var code := _local.room_code
	var revision := _local.revision
	var initial := _local.Social.preset(_local)
	_guest.set_ready(true)
	if not await _until("guest ready before preset", func(): return _local.players[1].ready):
		return false
	await _press(_lobby._presets)
	var library: Control = _lobby._page
	library.select("survival")
	await _press(library._apply)
	if not library._dialog.visible or _local.revision != revision:
		_fail("the host must confirm a room preset before returning to setup")
		return false
	await _press(library._dialog._submit)
	if not await _until("GP preset reaches both drivers", func():
		return _guest.options.event == "journey" and _guest.cup.get("schedule") == ["kelok", "dragon", "volcano"] \
			and not _guest.players[1].ready and _local.room_code == code and _guest.room_code == code
	):
		return false
	await _press(_lobby._presets)
	library = _lobby._page
	library.select("couples")
	await _press(library._apply)
	await _press(library._dialog._submit)
	if not await _until("pair preset regroups existing drivers", func():
		return _guest.mode == "pairs" and _local.mode == "pairs" and _guest.cup.rounds == 1 \
			and _guest.options.mods == (Rules.TRUST | Rules.WEATHER) and _guest.team_id() == _local.team_id()
	):
		return false
	_local.use_preset(initial)
	return await _until("original settings restored", func():
		return _guest.mode == "classic" and _local.Social.preset(_local) == initial
	)


func _room_tools() -> bool:
	await _press(_lobby._rules)
	var picker: Control = _lobby._page
	if not picker or not picker.editable or picker._swap.visible:
		_fail("host opens a private Classic rule draft")
		return false
	await _press(picker._random)
	if picker._draft.mods == 0 or _local.options.mods != 0:
		_fail("preview random modifiers before applying")
		return false
	await _press(picker._clear)
	await _press(picker._cards[0])
	await _press(picker._mode.get_node("Next"))
	await _press(picker._counts.get_node("Previous"))
	await _press(picker._level.get_node("Next"))
	await _press(picker._apply)
	var changed := func():
		return _guest.options.mods == 1 and _guest.options.level == 2 and _guest.cup.rounds == 3 \
			and _local.cars().size() == 10 and _guest.bots.size() == 8
	if not await _until("server clamps nine bots to eight and publishes rules", changed):
		return false
	await _press(_lobby._cup)
	var gp: Control = _lobby._page
	if not gp or gp._schedule.get_child_count() != 3 or gp._restart.visible:
		_fail("GP preview before round one")
		return false
	_lobby.back()
	await _press(_lobby._garage)
	var garage: Control = _lobby._page
	if not garage or garage._buttons.size() != 10:
		_fail("preview all room cars")
		return false
	_lobby.gamepad_cycle(1)
	if garage._current != _guest.player_id or not garage._title.text.contains("Bison"):
		_fail("inspect guest car by controller")
		return false
	_guest.choose_car("pip", 8, 256)
	if not await _until("live loadout", func(): return garage._shown == ["pip", 8, 256]):
		return false
	_guest.choose_car("bison", 4)
	if not await _until("restore guest car", func(): return garage._shown == ["bison", 4, 0]):
		return false
	_lobby.back()
	await _press(_lobby._vote)
	var ballot: Control = _lobby._page
	await _press(ballot._random)
	if not await _until("random ballot", func(): return ballot._your_vote == "random"):
		return false
	await _press(ballot._withdraw)
	if not await _until("withdraw vote", func(): return ballot._your_vote == ""):
		return false
	_guest.vote("bali")
	await _press(ballot._cards.bali)
	if not await _until("two voters", func(): return ballot._cards.bali.get_node("Count").text == "2"):
		return false
	await _press(ballot._tally)
	if not await _until("use winning circuit", func(): return _local.track_id == "bali" and _guest.track_id == "bali"):
		return false
	await _press(_lobby._rules)
	picker = _lobby._page
	await _press(picker._mode.get_node("Previous"))
	await _press(picker._counts.get_node("Next"))
	await _press(picker._clear)
	await _press(picker._apply)
	return await _until("return to single race", func(): return _guest.cup.rounds == 1 and _local.bots.is_empty())


func _crew_setup(ready: Button) -> bool:
	var ping: Label = _lobby.get_node("%Ping")
	if not await _until("room ping", func(): return _local.ping_ms >= 0 and ping.text.ends_with(" ms")):
		return false
	if not await _until("both players' ping", func():
		return _local.connections.size() == 2 and _guest.connections.size() == 2
	):
		return false
	for member in [_local, _guest]:
		var signal_bar: Label = _lobby._rows[member.player_id].get_node("%Link")
		var latency: int = _local.connections[member.player_id]
		if signal_bar.text != ("<1 ms" if latency == 0 else "%d ms" % latency) or signal_bar._bars == 0:
			_fail("connection status for each driver")
			return false
	if _local.mode != "classic" or not _local.adaptive or _lobby._crews.visible:
		_fail("new rooms default to classic with adaptive racing")
		return false
	await _press(_lobby._adaptive)
	if not await _until("adaptive toggled", func(): return not _guest.adaptive and ready.text == "Ready"):
		return false
	var next: Button = _lobby._mode.get_node("Next")
	next.grab_focus()
	_lobby.gamepad_cycle(1)
	if not await _until("pair mode", func(): return _local.mode == "pairs" and _guest.mode == "pairs"):
		return false
	var previous := _local.options.duplicate()
	_local.set_options(previous.merged({"rounds": 3, "playlist": ["", "double", ""]}, true))
	if not await _until("future Double Trouble", func(): return _local.cup.rounds == 3):
		return false
	var extra := Session.new()
	root.add_child(extra)
	extra.join_room("Third", _local.room_code, "pip", 1)
	if not await _until("odd crew", func(): return _local.players.size() == 3 and extra.state == "in_room"):
		return false
	if not _lobby._start_button.disabled or "Double Trouble" not in _lobby._hint.text or _lobby._cup.disabled:
		_fail("later crew restriction needs a visible reason and an editable GP")
		return false
	extra.leave_room()
	if not await _until("restored pair", func(): return _local.players.size() == 2 and "Double Trouble" not in _lobby._hint.text):
		return false
	extra.queue_free()
	_local.set_options(previous.merged({"event": "arena", "mods": Rules.BLIND_DRIVER}, true))
	if not await _until("two seats on a single platform car", func(): return _local.options.event == "arena"):
		return false
	if not _lobby._adaptive.disabled or not _lobby._start_button.disabled or not _lobby._hint.text.contains("Add a bot"):
		_fail("shared grid needs another car and cannot use circuit catch-up")
		return false
	await _press(_lobby._rules)
	var platform: Control = _lobby._page
	if platform._swap.visible or platform._cards[13].disabled:
		_fail("blind steering is separate from lap handoffs")
		return false
	await _press(platform._cancel)
	_local.set_options(previous)
	if not await _until("circuit returns", func(): return _local.options.event == "" and not _lobby._adaptive.disabled):
		return false
	await _press(_lobby._rules)
	var rules: Control = _lobby._page
	await _press(rules._swap)
	await _press(rules._apply)
	if not await _until("hot swap", func(): return _guest.options.swap and _local.options.swap):
		return false
	var editor := _lobby.get_node("%CrewEditor")
	await _press(_lobby._crews)
	if not editor.visible or not editor.editable:
		_fail("host can manage a shared car")
		return false
	var seats: Array = editor._teams[0].seats
	# Trade Gas for Left, then switch the captain and co-driver.
	await _press(seats[0].buttons[1])
	if not seats[0].buttons[2].disabled or not editor.get_node("%Save").disabled:
		_fail("cannot save a half-swap or move controls within one seat")
		return false
	for button in [seats[1].buttons[1], seats[0].buttons[0], seats[1].buttons[0], editor.get_node("%Save")]:
		await _press(button)
	var swapped := func():
		return _local.team_id() == _guest.player_id and _guest.control_mask() == (Crew.LEFT | Crew.BRAKE | Crew.DRIFT)
	if not await _until("host's crew changes replicated", swapped):
		return false
	var row: Control = _lobby._rows[_local.player_id]
	if _local.control_mask() != (Crew.GAS | Crew.RIGHT | Crew.RECOVER) or (
		row.get_node("%Model").text != "Frod Bison" or not row.get_node("Avatar").tooltip_text.ends_with("Mango")
		or not row.get_node("%Detail").text.contains(Crew.label(_local.control_mask()))
	):
		_fail("co-driver sees the captain's vehicle and their own controls")
		return false
	await _press(next)
	if not await _until("trio mode", func(): return _local.mode == "trios"):
		return false
	await _press(_lobby._crews)
	var third := Session.new()
	root.add_child(third)
	third.join_room("Guest", _local.room_code)
	var joined := func(): return _local.players.size() == 3 and not editor.visible
	if not await _until("new seat dismisses stale draft", joined):
		return false
	await _press(_lobby._crews)
	var trio: Array = editor._teams[0].seats
	if trio.size() != 3 or not trio.all(func(seat): return seat.actions.size() == 2):
		_fail("each person in a trio has two controls")
		return false
	if trio[1].buttons[0].text == trio[2].buttons[0].text:
		_fail("two co-drivers with the same name can be told apart")
		return false
	_lobby.back()
	third.leave_room()
	return await _until("trio becomes pair", func(): return _local.players.size() == 2)


func _click(path: NodePath) -> void:
	await _press(_lobby.get_node(path))


func _press(button: Button) -> void:
	# Allow container layout changes to settle before hit-testing the real button.
	await process_frame
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = button.get_global_rect().get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
		await process_frame


func _type_text(field: LineEdit, value: String) -> void:
	field.grab_focus()
	field.edit()
	for character in value:
		var key := InputEventKey.new()
		key.keycode = character.to_upper().unicode_at(0)
		key.unicode = character.unicode_at(0)
		key.pressed = true
		root.push_input(key, true)
		key.pressed = false
		root.push_input(key, true)
		await process_frame


func _until(step: String, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5_000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not condition.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	push_error("Lobby UI test failed at %s (%s, %s)" % [step, _local.state, _guest.state])
	quit(1)
