extends SceneTree
## Exercise a disposable loopback service and the real backup envelope. No
## secret values or user profile data appear in test output.
const Cloud := preload("res://client/network/cloud_client.gd")
const Archive := preload("res://client/game/archive.gd")
var _profile: Node
var _client: Cloud
var _failures := 0


func _initialize() -> void:
	create_timer(55.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_failures += 1
		push_error("Cloud test failed at " + why)


func _send(op: String, secret := "", code := "", expected := "") -> void:
	_client.run.call_deferred(op, _profile, secret, code)
	var result: Array = await _client.completed
	_check(result[0] == op and result[1] == expected, op + " " + str(result[1]))


func _reopen(tab: String) -> Control:
	var panel: Control = load("res://client/ui/save_panel.gd").new()
	root.add_child(panel)
	panel._select(tab)
	return panel


func _leave_during(panel: Control, op: String, expected := "") -> void:
	panel._cloud._run(op)
	_check(_client.busy() and not panel._cloud._body.visible, "show in-flight state")
	# A different category or a race discards the controls immediately.
	panel.free()
	if not _client.busy():
		return
	var reopened := _reopen("cloud")
	_check(reopened._cloud._cloud == _client and not reopened._cloud._body.visible,
		"one active transfer after changing tabs")
	reopened.free()
	paused = true
	var result: Array = await _client.completed
	paused = false
	_check(result[0] == op and result[1] == expected and not _client.busy(), "finish after closing " + op)


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		push_error("Run with tools/project.py check --group paddock")
		quit(1)
		return
	Engine.max_fps = 60
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.driver_name = "Rubi"
	_profile._saved = ConfigFile.new()
	var lap: String = Cloud.Data.tracks.tide.record_id + "_1"
	var longer: String = Cloud.Data.tracks.tide.record_id + "_2"
	_profile._saved.set_value("records", lap, 90111)
	_profile._saved.set_value("adaptive_records", lap, 82000)
	_profile._saved.set_value("rivals_records", lap, 80123)
	_profile._saved.set_value("records", "tide_ice6_4b9daebf_1", 79000)
	_profile._saved.set_value("records", Cloud.Data.tracks.tide.layout_id + "_1", 80122)
	_check(Cloud.times(_profile).size() == 1, "exclude old layouts and other race categories")
	_check(Cloud.endpoint("ws://remote.invalid/ws").is_empty(), "no plain remote URL")
	_check(Cloud.endpoint("wss://host.invalid/ws") == "https://host.invalid/api/sync", "same server")
	var panel := _reopen("cloud")
	_client = panel._cloud._cloud
	_check(panel._cloud.visible and not panel._folder.visible, "tabs")
	await _leave_during(panel, "create")
	if _failures:
		quit(1)
		return
	var original := Cloud.key
	_check(Cloud.revision == 1 and Cloud.valid_secret(original, "S-"), "new key")
	panel = _reopen("cloud")
	_check(panel._cloud._key_field.text == original and panel._cloud._key_field.secret,
		"new private key survives a closed panel and remains masked")
	panel._select("friends")
	await _leave_during(panel, "new_board")
	var invite := Cloud.invite
	_check(Cloud.owns_board and Cloud.valid_secret(invite, "B-"), "new club")
	_check(Cloud.rankings("tide", 1)[0].ms == 90111, "fixed time trial only")
	panel = _reopen("friends")
	_check(panel._cloud._invite_field.text == invite, "new board invite survives a closed panel")
	panel._cloud._invite_field.text = "B-" + "A".repeat(26)
	await _leave_during(panel, "board", Cloud.ERRORS.bad_invite)
	panel = _reopen("friends")
	_check(panel._cloud._status.text == Cloud.ERRORS.bad_invite and panel._cloud._body.visible
		and panel._cloud._invite_field.text == invite, "failed request restores the active board and permits retry")
	# Drive the HTTP timeout signal directly rather than relying on a slow network.
	_client._operation = "board"
	_client._auth = original
	_client._board = invite
	panel._cloud._show_progress()
	_client._request.request_completed.emit(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
	_check(not _client.busy() and _client._auth.is_empty() and _client._board.is_empty()
		and panel._cloud._body.visible and panel._cloud._status.text.contains("timed out")
		and Cloud.invite == invite and Cloud.key == original, "timeout releases the controls and keeps known keys")
	panel._cloud._invite_field.text = ""
	panel._cloud._ask("leave")
	_check(not panel._cloud._confirm.visible, "editing an invite cannot disband the previous board")
	panel._cloud._browse(1, 0)
	panel._cloud._browse(0, 1)
	var bytes := Archive.pack(Archive.collect(_profile))
	_check(not bytes.get_string_from_utf8().contains(original) and not bytes.get_string_from_utf8().contains(invite), "archive privacy")
	Cloud.reset()
	_profile.driver_name = "Orchid"
	_profile._saved.set_value("records", lap, 89123)
	await _send("create")
	var other := Cloud.key
	await _send("board", "", invite)
	_check(not Cloud.owns_board and Cloud.members.size() == 1, "read only club")
	await _send("publish")
	var rows := Cloud.rankings("tide", 1)
	_check(rows.size() == 2 and rows[0].mine and rows[0].ms == 89123, "times sorted")
	# A blank second device can publish without clearing the previous best.
	_profile._saved.erase_section("records")
	await _send("publish")
	_check(Cloud.rankings("tide", 1)[0].ms == 89123, "empty post keeps the best")
	_profile._saved.set_value("records", lap, 97543)
	_profile._saved.set_value("records", longer, 165140)
	await _send("publish")
	_check(Cloud.rankings("tide", 1)[0].ms == 89123 and Cloud.rankings("tide", 2)[0].ms == 165140,
		"one best per lap count")
	_profile._saved.set_value("records", lap, 88000)
	await _send("publish")
	_check(Cloud.rankings("tide", 1)[0].ms == 88000, "faster time replaces the old best")
	await _send("leave")
	await _send("board", "", invite)
	_check(Cloud.members.size() == 1 and Cloud.rankings("tide", 1)[0].ms == 90111,
		"explicit removal clears the entire entry")
	await _send("publish")
	await _send("pull", original)
	_check(Archive.read(_profile, Cloud.available).get("name") == "Rubi" and _profile.driver_name == "Orchid", "pull cannot overwrite")
	await _send("push")
	_check(Cloud.revision == 2, "pushed")
	Cloud.revision = 1
	await _send("board", "", invite)
	_check(Cloud.revision == 1, "board cannot ack revisions")
	await _send("push", "", "", Cloud.ERRORS.conflict)
	await _send("pull", other)
	await _send("delete")
	_check(Cloud.key.is_empty(), "account removed")
	await _send("pull", original)
	await _send("board", "", invite)
	_check(Cloud.members.size() == 1, "removed member")
	await _send("leave")
	await _send("delete")
	panel.free()
	if not _failures:
		print("Private cloud saves and friend-only time trials passed against an isolated local service")
	quit(int(_failures > 0))
