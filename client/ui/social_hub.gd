extends "res://client/ui/room_page.gd"
## A private identity works across rooms on one server. Room codes are only
## sent to accepted friends, on an explicit Invite or Gather action.
signal join_requested(code: String)
const Social := preload("res://client/network/club_client.gd")
const SECTIONS := ["Friends", "Party", "Club", "Account"]
const EMBLEMS := ["Star", "Bolt", "Heart", "Moon", "Sun", "Diamond"]
const GUIDE := preload("res://client/ui/field_guide.gd")
var suggested_name := ""
var _client := Social.new()
var _tabs := UI.row(10)
var _scroll := ScrollContainer.new()
var _list := UI.column(10)
var _status := UI.label("", 18, false, UI.PURPLE)
var _page := 0
var _pending := ""
var _badge := 0
var _paint := 0
var _title: LineEdit
var _symbol: Button
var _color: Button
var _guide_button: Button
var _refresh_button: Button
var _revealed := false
var _delete_id := ""
var _delete_input: LineEdit
var _delete_now: Button
var _deleting := false


func _build() -> void:
	name = "Friends"
	add_child(_client)
	_client.completed.connect(_reply)
	for i in SECTIONS.size():
		_tabs.add_child(UI.expand(UI.button(SECTIONS[i], _select.bind(i), "Quiet", 45)))
	content.add_child(_tabs)
	_scroll.follow_focus = true
	_scroll.custom_minimum_size = Vector2(884, 348)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_list))
	content.add_child(_scroll)
	var footer := UI.row()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(UI.expand(_status))
	_guide_button = UI.button("Guide", func(): GUIDE.open(self, ["friends", "party", "clubs", "identity"][_page] if Social.signed_in() else "identity"), "Quiet", 49)
	footer.add_child(_guide_button)
	_refresh_button = UI.button("Refresh", _send.bind("status"), "", 49)
	footer.add_child(_refresh_button)
	content.add_child(footer)
	_select(0)
	if Social.signed_in():
		_send("status")


func _select(index: int) -> void:
	_page = index
	_revealed = false
	_pending = ""
	_status.text = ""
	_rebuild()


func _rebuild() -> void:
	UI.clear(_list)
	_scroll.scroll_vertical = 0
	heading.text = "Friends & clubs"
	close_button.text = "Back"
	close_button.focus_neighbor_bottom = NodePath()
	_guide_button.show()
	_tabs.visible = Social.signed_in()
	_refresh_button.visible = _tabs.visible
	_refresh_button.disabled = _client.busy()
	if not _tabs.visible:
		detail.text = "Use an optional server identity to meet up again after a race."
		_sign_in()
		return
	for i in SECTIONS.size():
		_tabs.get_child(i).theme_type_variation = &"Primary" if i == _page else &"Quiet"
	var data := Social.profile
	detail.text = "%s    /    %s" % [data.name, "Temporary server" if data.temporary else "Saved on this server"]
	match _page:
		0: _friends(data)
		1: _party(data)
		2: _club(data)
		3: _account(data)


func _note(text: String, strong := false) -> void:
	var label := UI.label(text, 20 if strong else 18, strong, UI.INK if strong else UI.SUBTLE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(label)


func _row() -> HBoxContainer:
	var row := UI.row(10)
	_list.add_child(row)
	return row


func _field(row: HBoxContainer, placeholder: String, length: int) -> LineEdit:
	var field := LineEdit.new()
	field.max_length = length
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = 49
	field.add_theme_font_size_override("font_size", 19)
	row.add_child(UI.expand(field))
	return field


func _action(row: HBoxContainer, label: String, task: Callable, primary := false) -> Button:
	var button := UI.button(label, task, "Primary" if primary else "Quiet", 47)
	button.add_theme_font_size_override("font_size", 18)
	row.add_child(button)
	return button


func _sign_in() -> void:
	_note("First visit?", true)
	_note("Choose a name to get a public friend code and a private sign-in key. Other players can see your name. Save the key before you close the game.")
	var setup := _row()
	var who := _field(setup, "Driver name", 16)
	who.text = suggested_name.left(16)
	_action(setup, "Create profile", func(): _send("register", {"name": who.text.strip_edges()}), true)
	_note("Already have an F- key?", true)
	_note("Sign in on the server where you registered. Save backups and room invites use different codes.")
	var auth := _row()
	var secret := _field(auth, "Private F- key", 28)
	secret.secret = true
	_action(auth, "Sign in", func(): _send("login", {"key": secret.text.strip_edges()}))
	if not Social.profile.is_empty():
		_note("Your previous profile belongs to another server. Signing in here replaces the active session.")


func _share(title: String, value: String) -> void:
	var row := _row()
	row.add_child(UI.label(title, 17, true))
	var line := _field(row, "", value.length())
	line.text = value
	line.editable = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		_action(row, "Copy", func():
			DisplayServer.clipboard_set(value)
			_status.text = "Copied. Share only with the intended person."
		)


func _person(friend: Dictionary) -> HBoxContainer:
	var line := _row()
	var text := str(friend.name)
	if friend.has("online"):
		text += "   ·   " + ("Online" if friend.online else "Offline")
	# Friend names are changeable and may repeat. Show the suffix on touch too.
	var nick := UI.label(text, 18, true)
	nick.clip_text = true
	nick.tooltip_text = friend.name + "   " + friend.id
	line.add_child(UI.expand(nick))
	line.add_child(UI.label("· " + str(friend.id).right(5), 16, false, UI.SUBTLE))
	return line


func _friends(data: Dictionary) -> void:
	_share("Your public friend code", data.id)
	var add := _row()
	var code := _field(add, "Enter a friend’s D code", 15)
	_action(add, "Send request", func(): _send("request", {"id": code.text.strip_edges().to_upper()}), true)
	for f in data.requests:
		var actions := _person(f)
		_action(actions, "Accept", _send.bind("accept", {"id": f.id}), true)
		_action(actions, "Decline", _send.bind("reject", {"id": f.id}))
		_action(actions, "Block", _send.bind("block", {"id": f.id}))
	if data.friends.is_empty():
		_note("Have your friend open Friends on the same server and enter your D code. Refresh to see their request.")
	for f in data.friends:
		var actions := _person(f)
		_invite(actions, f)
		_action(actions, "Remove", _confirm.bind("remove", f.id))
		_action(actions, "Block", _confirm.bind("block", f.id))
	for f in data.blocked:
		_action(_person(f), "Unblock", _send.bind("unblock", {"id": f.id}))


func _invite(row: HBoxContainer, friend: Dictionary) -> void:
	var in_room := GameSession.state == "in_room"
	if friend.has("code") and friend.code != GameSession.room_code:
		_action(row, "Switch rooms" if in_room else "Join " + friend.code,
			_accept_room.bind(friend.code), true)
		_action(row, "Dismiss", _send.bind("dismiss", {"id": friend.id}))
	elif in_room:
		_action(row, "Invite", _send.bind("invite", {"id": friend.id, "code": GameSession.room_code}))


func _accept_room(code: String) -> void:
	if GameSession.state == "in_room" and _pending != "join" + code:
		_pending = "join" + code
		_status.text = "Switch rooms again to leave this grid and join " + code + "."
		return
	join_requested.emit(code)


func _party(data: Dictionary) -> void:
	_note("Follow a friend for this session. In each new room, the leader can send one invite to all followers. Nobody gets moved during a race.")
	var followers: Array = data.friends.filter(func(f): return f.get("following", false))
	if GameSession.state == "in_room":
		_action(_row(), "Invite my party  ·  %d" % followers.size(),
			_send.bind("gather", {"code": GameSession.room_code}), true).disabled = followers.is_empty()
	else:
		_note("Join a room to invite your party. Invitations last five minutes.")
	for f in data.friends:
		var actions := _person(f)
		_invite(actions, f)
		if f.get("following", false):
			_action(actions, "Remove follower", _send.bind("exclude", {"id": f.id}))
		if data.leader == f.id:
			_action(actions, "Unfollow", _send.bind("unfollow"))
		else:
			_action(actions, "Follow", _send.bind("follow", {"id": f.id}))
	if data.friends.is_empty():
		_note("Add a friend first. Only accepted friends can invite you.")


func _club(data: Dictionary) -> void:
	var group: Dictionary = data.get("club", {})
	var owner: bool = not group.is_empty() and group.owner == data.id
	if group.is_empty():
		_note("Start a private racing club", true)
	else:
		var header := _row()
		var crest := PanelContainer.new()
		var tint: Color = Data.PAINTS[group.color]
		crest.add_theme_stylebox_override("panel", UI.shape(tint.lightened(.24), 16, 2, 12))
		var icon := TextureRect.new()
		icon.texture = load("res://client/ui/art/badge_%d.svg" % group.emblem)
		icon.custom_minimum_size = Vector2(36, 36)
		crest.add_child(icon)
		header.add_child(crest)
		var description := UI.column(0)
		description.add_child(UI.label(group.name, 22, true))
		description.add_child(UI.label("%s   ·   %s" % [EMBLEMS[group.emblem], Data.PAINT_NAMES[group.color]], 17, false, UI.SUBTLE))
		header.add_child(UI.expand(description))
		header.add_child(UI.label("%d / 20 members" % group.members.size(), 18, true, UI.PURPLE))
	if owner or group.is_empty():
		_paint = int(group.get("color", 0))
		_badge = int(group.get("emblem", 0))
		var edit := _row()
		_title = _field(edit, "Club name", 22)
		_title.text = group.get("name", "")
		_symbol = _action(edit, "", _badge_step.bind(true))
		_color = _action(edit, "", _badge_step.bind(false))
		_set_badge()
		var action := "club_create" if group.is_empty() else "club_style"
		_action(edit, "Start club" if group.is_empty() else "Save", func():
			_send(action, {"name": _title.text.strip_edges(), "color": _paint, "emblem": _badge})
		, true)
	if group.is_empty():
		_note("Have a private invite? Join one club at a time, with up to 20 members.", true)
		var join := _row()
		var token := _field(join, "C- invite from a club owner", 28)
		_action(join, "Join club", func(): _send("club_join", {"invite": token.text.strip_edges().to_upper()}))
		return
	if owner:
		_share("Private club invite", group.invite)
	for item in group.members:
		var line := _person(item)
		if item.id == group.owner:
			line.add_child(UI.label("Owner", 18, true, UI.PURPLE))
		elif owner:
			_action(line, "Remove", _confirm.bind("club_remove", item.id))
	_action(_row(), "Close club for everyone" if owner else "Leave club", _confirm.bind("club_leave", ""))


func _set_badge() -> void:
	_symbol.text = EMBLEMS[_badge] + "  ›"
	_color.text = Data.PAINT_NAMES[_paint] + "  ›"
	_color.add_theme_stylebox_override("normal", UI.shape(Data.PAINTS[_paint].lightened(.46), 12, 0, 12))
	_symbol.icon = load("res://client/ui/art/badge_%d.svg" % _badge)


func _badge_step(emblem: bool) -> void:
	if emblem:
		_badge = (_badge + 1) % EMBLEMS.size()
	else:
		_paint = (_paint + 1) % Data.PAINTS.size()
	_set_badge()


func _account(data: Dictionary) -> void:
	_share("Public friend code", data.id)
	_note("Save your private sign-in key", true)
	_note("Anyone with this key can act as you. Keep it in a password manager. It is held in memory only and stays out of profile backups.")
	if data.temporary:
		_note("This server has no storage. Profiles disappear when it restarts.", true)
	if _revealed:
		_share("Private key", Social.private_key())
	else:
		_action(_row(), "Reveal my private key", func():
			_revealed = true
			_rebuild()
		)
	var actions := _row()
	_action(actions, "Sign out", _confirm.bind("logout", ""))
	var remove := _action(actions, "Delete Friends profile", _ask_delete)
	remove.name = "DeleteProfile"
	remove.add_theme_color_override("font_color", Color("#a33351"))


func _ask_delete() -> void:
	if _client.busy():
		_status.text = "Wait for your profile to refresh, then try again."
		return
	if not Social.signed_in() or not _delete_id.is_empty():
		return
	_delete_id = Social.profile.id
	_pending = ""
	_revealed = false
	_tabs.hide()
	_guide_button.hide()
	_refresh_button.hide()
	UI.clear(_list)
	_scroll.scroll_vertical = 0
	heading.text = "Delete Friends profile?"
	detail.text = "%s   ·   %s" % [Social.profile.name, Social.endpoint().get_slice("/", 2)]
	close_button.text = "Cancel"
	_note("This permanently deletes your Friends profile on this server.", true)
	_note("You lose your friend list, requests, blocks, party invites, published courses, ratings and favorites. You leave your club. If you own it, it closes for everyone.")
	_note("Your local progress, saved copies of courses, cloud saves and time boards stay intact.")
	_share("Your public D code", _delete_id)
	var actions := _row()
	_delete_input = _field(actions, "Enter the public D code above to confirm", 28)
	_delete_input.accessibility_name = _delete_input.placeholder_text
	close_button.focus_neighbor_bottom = close_button.get_path_to(_delete_input)
	_delete_now = _action(actions, "Delete permanently", _delete_profile)
	_delete_now.name = "DeletePermanently"
	_delete_now.add_theme_color_override("font_color", Color("#a33351"))
	_delete_now.disabled = true
	_delete_input.text_changed.connect(func(_value): _delete_now.disabled = not _confirmed())
	_status.text = "This cannot be undone."
	close_button.grab_focus()


func _confirmed() -> bool:
	return (not _deleting and not _delete_id.is_empty() and Social.signed_in()
		and Social.profile.id == _delete_id and _delete_input.text.strip_edges().to_upper() == _delete_id)


func _delete_profile() -> void:
	if not _confirmed():
		return
	_deleting = true
	close_button.disabled = true
	_delete_now.disabled = true
	_delete_input.editable = false
	_status.text = "Deleting your Friends profile…"
	# Starting a race or losing a room can close this page. Keep the request
	# alive so that a successful deletion still clears the in-memory session.
	var removal := Social.new()
	get_tree().root.add_child(removal)
	removal.completed.connect(_deleted, CONNECT_ONE_SHOT)
	removal.completed.connect(removal.queue_free.unbind(2), CONNECT_ONE_SHOT)
	removal.send("delete_profile", {"id": _delete_id})


func _deleted(_op: String, result: Dictionary) -> void:
	if is_queued_for_deletion():
		return
	_deleting = false
	close_button.disabled = false
	_delete_id = ""
	_select(3 if Social.signed_in() else 0)
	_status.text = result.get("error", "Friends profile deleted on this server.")
	if is_visible_in_tree():
		gamepad_default().grab_focus()


func _confirm(op: String, id: String) -> void:
	if _pending == op + id:
		_send(op, {"id": id})
		return
	_pending = op + id
	_status.text = "Press the same button to confirm."
	if op == "logout":
		_status.text = "Save your private F- key first. Press Sign out again to confirm."
	elif op == "club_leave" and Social.profile.club.owner == Social.profile.id:
		_status.text = "This ends the club for all members. Press again to confirm."


func _send(op: String, fields := {}) -> void:
	if not _client.busy():
		_refresh_button.disabled = true
		_status.text = "Connecting…"
		_client.send(op, fields)


func _reply(op: String, result: Dictionary) -> void:
	_refresh_button.disabled = false
	_pending = ""
	if result.has("error"):
		_status.text = result.error
		if op == "logout":
			Social.forget()
			_rebuild()
		return
	if op == "register":
		_page = 3
		_revealed = false
	elif op in ["login", "logout"]:
		_page = 0
	_rebuild()
	_status.text = {"register": "Created. Reveal your private key and keep it safe.", "request": "Request sent.",
		"invite": "Invitation sent.", "gather": "Party invited.", "status": "Up to date."}.get(op, "Done.")


func back() -> void:
	if _deleting:
		return
	if not _delete_id.is_empty():
		_delete_id = ""
		_select(3)
		gamepad_default().grab_focus()
		return
	if _client.busy() and _client._op == "register":
		_status.text = "Finishing your profile…"
		return
	super.back()


func gamepad_default() -> Control:
	return _tabs.get_child(_page) if _tabs.visible else close_button


func gamepad_cycle(direction: int) -> void:
	if Social.signed_in() and _delete_id.is_empty():
		_select(posmod(_page + direction, SECTIONS.size()))
		gamepad_default().grab_focus()
