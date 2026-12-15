extends VBoxContainer
## A club never receives the private version key or a player's archive.
signal preview(bytes: PackedByteArray)
const Cloud := preload("res://client/network/cloud_client.gd")
const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const CONFIRM := {
	"create": "Upload a new profile to the selected server? Write down the private key you get back.",
	"push": "Replace the server copy with this device's settings, career, garage and courses?",
	"delete": "Delete this cloud save, its leaderboard entries and all boards it owns? This cannot be undone.",
	"new_board": "Make an invite-only board and publish your display name and standard solo times (recoveries allowed)?",
	"publish": "Share your name and standard solo times (recoveries allowed) with everyone holding this invite? Faster times already on the board stay.",
	"leave": "Remove your entry and all your posted times from this board?",
}
const MESSAGES := {
	"pull": "Downloaded a copy. Review it before replacing this device's progress.",
	"push": "Cloud save updated.",
	"create": "Cloud save created. Keep your private key somewhere safe.",
	"delete": "Cloud save removed. This device's profile is unchanged.",
	"publish": "Your fastest standard solo times are on the board.",
	"new_board": "Save the B- invite before switching boards or quitting. Share it with friends. Keep your S- key private.",
	"board": "Only times from this course and game version are compared.",
	"leave": "Board disconnected.",
}
var _cloud: Cloud
var _body := UI.column(9)
var _status := UI.label("", 17, true, UI.PURPLE)
var _key_field: LineEdit
var _invite_field: LineEdit
var _tab := "cloud"
var _track := ""
var _laps := 1
var _pending := ""
var _confirm := UI.row()


func _ready() -> void:
	add_theme_constant_override("separation", 9)
	_track = Profile.track if Profile.track in Data.tracks else str(Data.tracks.keys()[0])
	# Settings is disposable. A request returning the only copy of an S-
	# or B- key must survive closing this page or starting a race.
	_cloud = Profile.get_node_or_null("CloudTransfer") as Cloud
	if not _cloud:
		_cloud = Cloud.new()
		_cloud.name = "CloudTransfer"
		Profile.add_child(_cloud)
	_cloud.completed.connect(_done)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_confirm.add_child(UI.expand(UI.button("Cancel", _cancel, "Quiet", 48)))
	_confirm.add_child(UI.expand(UI.button("Confirm", _accept, "Primary", 48)))
	add_child(_confirm)
	_confirm.hide()
	add_child(_body)


func _exit_tree() -> void:
	if is_instance_valid(_cloud) and _cloud.completed.is_connected(_done):
		_cloud.completed.disconnect(_done)


func page(id: String) -> void:
	_tab = id
	_cancel()
	_build()
	_show_progress()


func _show_progress() -> void:
	if _cloud.busy():
		_body.hide()
		_status.text = "Contacting the server… You can leave Settings. Return here before quitting to check the result."
		return
	var tab := _cloud.result_tab()
	if tab.is_empty():
		return
	if tab != _tab:
		_status.text = "Request finished. Open %s to see the result." % tab.capitalize()
		return
	var result := _cloud.take_result()
	_status.text = result.reason if result.reason else MESSAGES.get(result.op, "Done")


func _message(text: String) -> void:
	var note := UI.label(text, 16, false, UI.SUBTLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)


func _button(row: Control, label: String, action: Callable, primary := false) -> Button:
	var button := UI.button(label, action, "Primary" if primary else "Quiet", 48)
	button.add_theme_font_size_override("font_size", 18)
	row.add_child(UI.expand(button))
	return button


func _entry(value: String, private: bool) -> LineEdit:
	var line := UI.row(7)
	_body.add_child(line)
	var field := LineEdit.new()
	field.text = value
	field.secret = private
	field.max_length = 28
	field.placeholder_text = "S- private key" if private else "B- friend invite"
	field.accessibility_name = field.placeholder_text
	field.custom_minimum_size.y = 47
	field.add_theme_font_size_override("font_size", 16)
	line.add_child(UI.expand(field))
	if private:
		var show_key := UI.button("Show", func(): field.secret = not field.secret, "Quiet", 47)
		show_key.add_theme_font_size_override("font_size", 16)
		show_key.pressed.connect(func(): show_key.text = "Show" if field.secret else "Hide")
		line.add_child(show_key)
	if value and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		var copy := UI.button("Copy", _copy.bind(field), "", 47)
		copy.add_theme_font_size_override("font_size", 16)
		line.add_child(copy)
	return field


func _copy(field: LineEdit) -> void:
	DisplayServer.clipboard_set(field.text)
	_status.text = "Private key copied. Don't share it." if field == _key_field else "Board invite copied."


func _build() -> void:
	UI.clear(_body)
	_key_field = null
	_invite_field = null
	var server := Cloud.endpoint(Endpoint.resolve()).trim_suffix("/api/sync")
	if Cloud.origin and server != Cloud.origin.trim_suffix("/api/sync"):
		_message("Server changed. Save your previous keys for %s before locking. They stay in memory until you lock or quit." % Cloud.origin.trim_suffix("/api/sync"))
		_key_field = _entry(Cloud.key, true)
		_key_field.editable = false
		if Cloud.invite:
			_invite_field = _entry(Cloud.invite, false)
			_invite_field.editable = false
		_button(_body, "Lock cloud save", _lock)
		return
	if server.is_empty():
		_message("Set a secure game server in Online first. Cloud saves use the same server as your races.")
		return
	var title := UI.label(server, 18, true)
	title.clip_text = true
	title.tooltip_text = server
	_body.add_child(title)
	if _tab == "friends":
		_friends()
		return
	if Cloud.key.is_empty():
		_message("Optional. Upload a profile backup to this game server. Use a server you trust. Its operator can read the backup. You can fetch it on another device with your private key.")
		_button(_body, "Create cloud save", _ask.bind("create"), true)
		_message("Already have a save? Enter the private key from your other device.")
		_key_field = _entry("", true)
		_button(_body, "Fetch cloud save", _run.bind("pull"))
	else:
		_message("Version %d. Save your S- key privately. It stays in memory until you lock or quit." % Cloud.revision)
		_key_field = _entry(Cloud.key, true)
		_key_field.editable = false
		var row := UI.row()
		_body.add_child(row)
		_button(row, "Upload changes", _ask.bind("push"), true)
		_button(row, "Fetch latest", _run.bind("pull"))
		if not Cloud.available.is_empty():
			_button(_body, "Review download", _preview, true)
		var account := UI.row()
		_body.add_child(account)
		_button(account, "Lock", _lock)
		_button(account, "Delete cloud save", _ask.bind("delete"))


func _friends() -> void:
	if Cloud.key.is_empty():
		_message("Unlock or create a cloud save first, then share a B- invite. Friends only see the display names and solo records posted to that board.")
		return
	_message("Keep each B- invite. You need it to reopen a board or remove your entry. Post standard solo times (recoveries allowed). Each course and lap count keeps your best. Adaptive and rival races stay separate.")
	_invite_field = _entry(Cloud.invite, false)
	var row := UI.row(5)
	_body.add_child(row)
	_button(row, "New board", _ask.bind("new_board"))
	_button(row, "Open", _run.bind("board"))
	_button(row, "Post times", _ask.bind("publish"), true)
	if not Cloud.members.is_empty():
		var course := UI.arrows(Data.tracks[_track].name, _browse.bind(-1, 0), _browse.bind(1, 0), 18)
		_body.add_child(course)
		var laps := UI.arrows("%d lap%s" % [_laps, "" if _laps == 1 else "s"], _browse.bind(0, -1), _browse.bind(0, 1), 17)
		_body.add_child(laps)
		var order := 0
		var playing := false
		for driver in Cloud.rankings(_track, _laps):
			order += 1
			var line := UI.row()
			var rank := str(order) if driver.ms else "–"
			var nickname := UI.label("%s     %s%s" % [rank, driver.name, "   (you)" if driver.mine else ""], 18,
				driver.mine, UI.PURPLE if driver.mine else UI.INK)
			nickname.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			nickname.clip_text = true
			line.add_child(UI.expand(nickname))
			line.add_child(UI.label(Data.format_time(driver.ms) if driver.ms else "No time yet", 18, true))
			_body.add_child(line)
			playing = playing or driver.mine
		if playing:
			_button(_body, "Disband board" if Cloud.owns_board else "Remove my entry", _ask.bind("leave"))


func _browse(step: int, delta: int) -> void:
	var keys := Data.tracks.keys()
	_track = keys[posmod(keys.find(_track) + step, keys.size())]
	_laps = posmod(_laps - 1 + delta, Cloud.MAX_LAPS) + 1
	_build()
	var arrows := _body.get_child(4 if step else 5)
	UI.focus(arrows.get_child(0 if step + delta < 0 else -1))


func _preview() -> void:
	preview.emit(Cloud.available.duplicate())


func _ask(op: String) -> void:
	if _cloud.busy():
		return
	if op == "leave" and _invite_field and _invite_field.text.strip_edges().to_upper() != Cloud.invite:
		_status.text = "Open the edited invite before managing that board."
		return
	_pending = op
	_status.text = CONFIRM[op]
	if op == "leave" and Cloud.owns_board:
		_status.text = "Disband this board? Everyone will lose access."
	_body.hide()
	_confirm.show()
	UI.focus(_confirm.get_child(0))


func _accept() -> void:
	var action := _pending
	_cancel()
	_run(action)


func _cancel() -> void:
	_pending = ""
	_status.text = ""
	_confirm.hide()
	_body.show()


func _lock() -> void:
	if _cloud.busy():
		return
	_cloud.take_result()
	Cloud.reset()
	page("cloud")


func _run(op: String) -> void:
	if _cloud.busy():
		return
	_status.text = "Contacting the game server…"
	var secret := _key_field.text if _key_field else ""
	var code := _invite_field.text if _invite_field and op != "leave" else Cloud.invite
	if op in ["publish", "board"] and code.is_empty():
		_status.text = "Enter the B- board invite first."
		return
	_cloud.run(op, Profile, secret, code)
	if _cloud.busy():
		_show_progress()


func _done(_op: String, reason: String) -> void:
	if not is_visible_in_tree():
		return
	_body.show()
	if not reason:
		_build()
	_show_progress()
