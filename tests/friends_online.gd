extends SceneTree
## Two optional identities on a temporary server, separate room peers.
## Never log credentials or retain any private data after this process.
const Club := preload("res://client/network/club_client.gd")
var _client := Club.new()
var _bad := 0
var _session: Node
var _peer: Node
var _lobby: Control


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		push_error("Social loopback timed out")
		quit(1))
	_run.call_deferred()


func _expect(ok: bool, why: String) -> void:
	if not ok:
		_bad += 1
		push_error(why)


func _send(action: String, options := {}) -> Dictionary:
	_client.send.call_deferred(action, options)
	var msg: Array = await _client.completed
	_expect(msg[0] == action and not msg[1].has("error"), "Social " + action)
	return msg[1]


func _until(test: Callable, message: String) -> void:
	var until := Time.get_ticks_msec() + 4000
	while not test.call() and Time.get_ticks_msec() < until:
		await process_frame
	_expect(test.call(), message)


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		push_error("Use tools/project.py check --group social")
		quit(1)
		return
	Engine.max_fps = 60
	root.get_node("Profile").persistent = false
	root.add_child(_client)
	_session = root.get_node("GameSession")
	_peer = load("res://client/network/game_session.gd").new()
	root.add_child(_peer)
	_lobby = load("res://client/ui/lobby.tscn").instantiate()
	root.add_child(_lobby)
	_lobby._show_friends()
	_expect(not _lobby._page._tabs.visible, "Guest view")
	_lobby.back()
	var a := await _send("register", {"name": "Mina"})
	var key_a := Club.private_key()
	_expect(Club.signed_in() and not a.has("key"), "Do not leak the private key")
	await _send("club_create", {"name": "Pistachio", "color": 3, "emblem": 4})
	var invite: String = Club.profile.club.invite
	var b := await _send("register", {"name": "Bob"})
	var key_b := Club.private_key()
	await _send("request", {"id": a.id})
	await _send("club_join", {"invite": invite})
	_expect(not Club.profile.club.has("invite"), "Private owner key")
	await _send("login", {"key": key_a})
	_expect(Club.profile.requests.size() == 1, "Mutual consent")
	await _send("accept", {"id": b.id})
	_expect(Club.profile.friends[0].online, "Online status")
	await _send("login", {"key": key_b})
	await _send("follow", {"id": a.id})
	_peer.create_room("Mina")
	await _until(func(): return _peer.state == "in_room", "First room")
	_peer.set_listing(true)
	await _send("login", {"key": key_a})
	await _send("gather", {"code": _peer.room_code})
	await _send("login", {"key": key_b})
	_expect(Club.profile.friends[0].code == _peer.room_code, "Party gather")
	_lobby._directory()
	var browser: Control = _lobby._page
	await _until(func(): return not browser._packet.is_empty(), "Directory")
	_expect(browser._rows.get_child(0) is HBoxContainer, "Unfiltered")
	browser._query.text = "unavailable"
	browser._filter()
	_expect(browser._rows.get_child(0) is Label, "Region or circuit search")
	browser._query.text = "local test"
	browser._filter()
	_expect(browser._rows.get_child(0) is HBoxContainer, "Region match")
	_lobby.back()
	_session.create_room("Bob")
	await _until(func(): return _session.state == "in_room", "Second room")
	_lobby._show_friends()
	var page: Control = _lobby._page
	await _until(func(): return not page._client.busy(), "Profile refresh")
	for section in 4:
		page._select(section)
		await process_frame
		_expect(page._list.get_child_count() > 0, "Accessible friends section")
	page._select(1)
	page._accept_room(_peer.room_code)
	_expect(_session.room_code != _peer.room_code, "Ask before leaving")
	page._accept_room(_peer.room_code)
	await _until(func(): return _session.room_code == _peer.room_code and _peer.players.size() == 2, "Join friend's room")
	_lobby._show_chat()
	var chat: Control = _lobby._page
	chat._draft.text = "Hello from the other car"
	chat._submit()
	await _until(func(): return _peer.chat_log.size() == 1 and _session.chat_log.size() == 1, "Chat loopback")
	_expect(_peer.chat_log[0].name == "Bob", "Server attributed sender")
	_peer.quiet(_session.player_id, true)
	await _until(func(): return not chat._draft.editable, "Host moderation")
	_session.toggle_mute(_peer.player_id)
	_peer.chat("Test the mute button")
	await _until(func(): return _peer.chat_log.size() == 2, "Personal mute")
	_expect(_session.chat_log.size() == 1, "No muted text")
	_peer.leave_room()
	await _until(func(): return _session.is_host(), "Host migration")
	await _send("logout")
	_expect(not Club.signed_in() and Club.profile.is_empty(), "Sign out")
	await _deletion(key_a, key_b, b.id)
	_session.leave_room()
	_expect(_session.chat_log.is_empty(), "No cross-room chat")
	_lobby.free()
	_peer.free()
	_client.queue_free()
	await process_frame
	print("Friends, parties, club privacy, profile deletion, browser, chat and room transfer · ", _bad, " failures.")
	quit(1 if _bad else 0)


func _deletion(owner_key: String, member_key: String, member_id: String) -> void:
	var driver: String = root.get_node("Profile").driver_name
	var code: String = _session.room_code
	var owner := await _send("login", {"key": owner_key})
	_lobby._show_friends()
	var account: Control = _lobby._page
	await _until(func(): return not account._client.busy(), "Owner refresh")
	account._select(3)
	account.find_child("DeleteProfile", true, false).pressed.emit()
	_expect(account.close_button.text == "Cancel" and account.close_button.has_focus(), "Cancel by default")
	_expect(account.close_button.find_valid_focus_neighbor(SIDE_BOTTOM) == account._delete_input,
		"Controller reaches confirmation input from Cancel")
	account._delete_input.text = member_id
	account._delete_input.text_changed.emit(member_id)
	_expect(account._delete_now.disabled, "Another public ID cannot confirm deletion")
	account._delete_now.pressed.emit()
	account.gamepad_cycle(1)
	_expect(not account._deleting and not account._tabs.visible, "No deletion from a stale input or tab switch")
	_lobby.back()
	_expect(account._tabs.visible and account._page == 3 and Club.signed_in(), "Back cancels profile deletion")
	account.find_child("DeleteProfile", true, false).pressed.emit()
	account._delete_input.text = owner.id.to_lower()
	account._delete_input.text_changed.emit(account._delete_input.text)
	_expect(not account._delete_now.disabled, "Matching public code enables confirmation")
	account._delete_now.pressed.emit()
	_lobby.back()
	_expect(account._deleting and _lobby._page == account, "Keep deletion in progress")
	await _until(func(): return not account._deleting, "Delete owner")
	_expect(not Club.signed_in() and Club.private_key().is_empty() and Club.profile.is_empty()
		and "deleted" in account._status.text, "Only a confirmed deletion clears the session")
	_lobby.back()
	_client.send.call_deferred("login", {"key": owner_key})
	var rejected: Array = await _client.completed
	_expect(rejected[1].has("error") and not Club.signed_in(), "Deleted profile cannot sign in")
	var member := await _send("login", {"key": member_key})
	_expect(not member.has("club") and member.friends.is_empty() and member.leader == "", "Club and party cleanup")
	_lobby._show_friends()
	account = _lobby._page
	await _until(func(): return not account._client.busy(), "Member refresh")
	account._select(3)
	account._ask_delete()
	account._delete_input.text = member_id
	account._delete_input.text_changed.emit(member_id)
	account._delete_now.pressed.emit()
	_lobby._dismiss_page()
	await _until(func(): return not Club.signed_in(), "Deletion survives a room closing the panel")
	_expect(_session.room_code == code and _session.is_host() and root.get_node("Profile").driver_name == driver,
		"Deleting a social profile leaves the seat and local player intact")
