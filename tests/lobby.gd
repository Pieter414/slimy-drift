extends SceneTree
## Run against a local server with at least three seats per room.
## godot --headless --path . --script res://tests/lobby.gd

const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")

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


func _crew_setup(ready: Button) -> bool:
	var ping: Label = _lobby.get_node("%Ping")
	if not await _until("room ping", func(): return _local.ping_ms >= 0 and ping.text.ends_with(" ms")):
		return false
	if _local.mode != "classic" or not _local.adaptive or _lobby._crews.visible:
		_fail("new rooms default to classic with adaptive racing")
		return false
	await _press(_lobby._adaptive)
	if not await _until("adaptive toggled", func(): return not _guest.adaptive and ready.text == "Ready"):
		return false
	var next: Button = _lobby._mode.get_node("Next")
	await _press(next)
	if not await _until("pair mode", func(): return _local.mode == "pairs" and _guest.mode == "pairs"):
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
