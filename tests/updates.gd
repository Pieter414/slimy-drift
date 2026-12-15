extends SceneTree
## Exercise the actual popup and Settings without network access or a browser.
var _failed := false
var _profile: Node
var _safe := false
var _requests := 0
var _opened := ""
var _tag := "v0.10.1"
var _feed_script: Script


func _initialize() -> void:
	create_timer(15.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error("Update check failed at " + reason)


func _fixture(tag: String) -> PackedByteArray:
	return JSON.stringify({
		"tag_name": tag, "draft": false, "prerelease": false,
		"html_url": "https://example.invalid/untrusted",
	}).to_utf8_buffer()


func _fake(url: String, complete: Callable) -> void:
	_check(url == "https://api.github.com/repos/slimmy-drift/slimy-drift/releases/latest", "fixed endpoint")
	_requests += 1
	complete.call(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _fixture(_tag))


func _open(url: String) -> Error:
	_opened = url
	return OK


func _notice() -> Control:
	var panel: Control = load("res://client/ui/update_notice.gd").new()
	root.add_child(panel)
	_check(not panel.feed.available(), "test build must not issue HTTP requests")
	panel.feed.current = "0.9.9"
	panel.feed.transport = _fake
	panel.feed.opener = _open
	panel.start(func(): return _safe)
	return panel


func _comparison() -> void:
	for pair in [["v0.10.0", "0.9.9"], ["v2.0.0", "v1.99.99"], ["v1.0.0", "1.0.0-rc.3"],
			["v0.5.11", "0.5.10+test"]]:
		_check(_feed_script.newer(pair[0], pair[1]), "new stable " + pair[0])
	for pair in [["v1.0.0", "1.0.0"], ["v0.10.1", "0.10.1+build"], ["v0.9.8", "0.10.2"],
			["v1.0.1-rc1", "1.0.0"], ["v2.0.0", "not a version"], ["v01.2.3", "0.1.0"],
			["v2.0.1/abc", "0.1.0"], ["v2.1", "0.1.2"], ["v1.1.1.1", "0.0.0"]]:
		_check(not _feed_script.newer(pair[0], pair[1]), "ignored version " + pair[0])


func _errors() -> void:
	var feed: Node = _feed_script.new()
	root.add_child(feed)
	feed.current = "0.9.9"
	feed.opener = _open
	var oversized := PackedByteArray()
	oversized.resize(feed.BODY_LIMIT + 1)
	for invalid: PackedByteArray in [
		oversized, "{".to_utf8_buffer(), "[]".to_utf8_buffer(), '{"tag_name":"v9.0.0"}'.to_utf8_buffer(),
		'{"tag_name":"v9.0.0","draft":true,"prerelease":false}'.to_utf8_buffer(),
		'{"tag_name":"v9.0.0","draft":false,"prerelease":true}'.to_utf8_buffer(),
		'{"tag_name":"v9.0.0","draft":"false","prerelease":false}'.to_utf8_buffer(),
		'{"tag_name":"v9.0.0","draft":false,"prerelease":0}'.to_utf8_buffer(),
		_fixture("v9.0.0?bad"), _fixture("v9.0.0-beta"),
	]:
		feed._busy = true
		feed._receive(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), invalid)
		_check(not feed._busy and feed._last_tag.is_empty() and feed._last_status == feed.UNAVAILABLE, "bad response")
	for code in [403, 429, 500, 302]:
		feed._receive(HTTPRequest.RESULT_SUCCESS, code, PackedStringArray(), _fixture(_tag))
		_check(feed._last_tag.is_empty(), "HTTP %d" % code)
	feed._receive(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
	_check(feed._last_status == feed.UNAVAILABLE, "timeout")
	feed._receive(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _fixture("v0.9.9"))
	_check(feed._last_tag.is_empty() and feed._last_status == feed.CURRENT, "already current")
	_check(not feed.open_release("v0.9.9") and _opened.is_empty(), "block arbitrary links")
	feed.free()


func _first_launch() -> void:
	_profile.check_updates = true
	_profile.tutorial_seen = false
	var main: Node = load("res://client/main.tscn").instantiate()
	var notice: Control = main._update
	notice.feed.current = "0.9.9"
	notice.feed.transport = _fake
	notice.feed.opener = _open
	var previous := _requests
	root.add_child(main)
	await process_frame
	_check(_requests == previous, "cold launch cannot consume the HTTP timeout")
	for i in 2:
		await process_frame
	_check(_requests == previous + 1, "one request after the first frame")
	_check(main._tutorial != null and not notice.visible, "tutorial takes priority at startup")
	main._tutorial.close()
	for i in 2:
		await process_frame
	_check(notice.visible and main._controller_screen() == notice, "pending update on return home")
	main._back()
	_check(not notice.visible and main._controller_screen() == main.get_node("Menu"), "return to home")
	main.free()


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_feed_script = load("res://client/game/release_check.gd")
	_comparison()
	_errors()
	root.size = Vector2i(1152, 720)
	var home := Button.new()
	root.add_child(home)
	home.grab_focus()
	var panel := _notice()
	_profile.check_updates = false
	for i in 3:
		await process_frame
	_check(not panel.visible and _requests == 0, "opt out during warmup cancels the check")
	panel.free()
	_profile.check_updates = true
	panel = _notice()
	for i in 3:
		await process_frame
	_check(not panel.visible and _requests == 1, "defer while busy")
	_safe = true
	for i in 3:
		await process_frame
	_check(panel.visible and root.gui_get_focus_owner().name == "Later", "safe home prompt")
	for button: Button in panel.find_children("*", "Button", true, false):
		_check(panel.get_global_rect().encloses(button.get_global_rect()), "button bounds")
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			_check(panel.is_ancestor_of(button.find_valid_focus_neighbor(side)), "modal focus")
	panel.back()
	_check(root.gui_get_focus_owner() == home and _profile.skipped_release == "", "remind next launch")
	panel.free()
	panel = _notice()
	for i in 4:
		await process_frame
	panel.find_child("Skip", true, false).pressed.emit()
	_check(_profile.skipped_release == _tag and not panel.visible, "skip exact tag")
	panel.free()
	panel = _notice()
	for i in 4:
		await process_frame
	_check(not panel.visible, "skip survives relaunch")
	panel.free()
	_tag = "v1.2.3"
	panel = _notice()
	for i in 4:
		await process_frame
	_check(panel.visible, "next release overrides skip")
	panel.find_child("OpenRelease", true, false).pressed.emit()
	_check(_opened == "https://github.com/slimmy-drift/slimy-drift/releases/tag/" + _tag, "safe browser link")
	_check(not panel.visible, "dismiss after opening")
	panel.free()
	_opened = ""
	_profile.check_updates = false
	var previous := _requests
	panel = _notice()
	_check(not panel.visible and previous == _requests, "opt out at launch")
	var settings: Control = load("res://client/ui/settings.tscn").instantiate()
	root.add_child(settings)
	settings._manual_check()
	_check(_requests == previous + 1 and _opened.is_empty() and settings._latest == _tag, "manual check")
	settings._manual_check()
	_check(_opened.ends_with(_tag) and _requests == previous + 1, "manual link")
	panel.feed.check(true)
	_check(_requests == previous + 1, "coalesce requests")
	settings.close()
	panel.free()
	home.free()
	await process_frame
	await _first_launch()
	if not _failed:
		print("Stable update checks, offline errors, home prompt, skip, focus and Settings passed")
	quit(1 if _failed else 0)
