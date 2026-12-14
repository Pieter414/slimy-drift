extends SceneTree
## Run against a local server with at least two seats per room.
## godot --headless --path . --script res://tests/lobby.gd

const Session := preload("res://client/network/game_session.gd")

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

	_guest.join_room("Guest", code.text)
	if not await _until("two visible players", func(): return roster.get_child_count() == 2):
		return
	var visitor := roster.get_child(1)
	if visitor.get_node("PlayerName").text != "Guest" or visitor.get_node("You").visible:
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
	_local.leave_room()
	_guest.leave_room()
	print("Lobby UI smoke test passed")
	quit(0)


func _click(path: NodePath) -> void:
	# Allow container layout changes to settle before hit-testing the real button.
	await process_frame
	var button: Button = _lobby.get_node(path)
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
