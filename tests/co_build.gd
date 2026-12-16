extends SceneTree
## A host and another editor share a real local room, then publish to
## temporary storage using the same controls as a signed-in driver.
const Club := preload("res://client/network/club_client.gd")
const Session := preload("res://client/network/game_session.gd")
const Sync := preload("res://client/network/workshop_sync.gd")
const Plan := preload("res://client/game/blueprint.gd")

var host: Session
var guest := Session.new()
var edits := Sync.new()
var lobby: Control
var client := Club.new()
var profile: Node
var errors: Array[String] = []
var failures := 0


func _initialize() -> void:
	create_timer(65.).timeout.connect(func():
		push_error("Workshop loopback timed out")
		quit(1))
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("Live workshop: " + detail)


func _until(test: Callable, detail: String) -> bool:
	var deadline := Time.get_ticks_msec() + 7000
	while not test.call() and Time.get_ticks_msec() < deadline and errors.is_empty():
		edits.poll()
		await process_frame
	if not errors.is_empty() or not test.call():
		_check(false, detail + " " + str(errors))
		quit(1)
		return false
	return true


func _send(action: String, fields := {}) -> Dictionary:
	client.send.call_deferred(action, fields)
	var response: Array = await client.completed
	_check(response[0] == action and not response[1].has("error"), "Community " + action)
	return response[1]


func _check_index(row: Dictionary) -> void:
	var broken := "SD8" + "00".repeat(42)
	for mutation in [
		{"track": broken, "id": broken.sha256_text().left(16)},
		{"id": "bad"}, {"votes": 0, "stars": 1}, {"votes": 0, "rating": 2.5},
		{"votes": 1, "rating": .6}, {"featured": false}, {"favorite": 1},
	]:
		_check(not Club._valid_courses([row.merged(mutation, true)]), "Reject malformed catalog entry")
	_check(not Club._valid_courses([row, row.merged({"featured": false}, true)]), "Reject duplicate track IDs")


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		push_error("Use tools/project.py check --group social")
		quit(1)
		return
	Engine.max_fps = 80
	profile = root.get_node("Profile")
	profile.persistent = false
	host = root.get_node("GameSession")
	root.add_child(client)
	root.add_child(guest)
	lobby = load("res://client/ui/lobby.tscn").instantiate()
	root.add_child(lobby)
	host.error_received.connect(errors.append)
	guest.error_received.connect(errors.append)
	host.create_room("Mochi")
	if not await _until(host.is_host, "Room creation"):
		return
	guest.join_room("Nori", host.room_code)
	if not await _until(func(): return guest.players.size() == 2 and host.players.size() == 2, "Second editor"):
		return
	var workshop := load("res://client/ui/workshop.gd")
	var demo: String = workshop.DEMOS[2][2]
	profile.draft = demo
	lobby._edit_track.pressed.emit()
	if not await _until(func(): return lobby._page != null and guest.sheet.has("track"), "Room editor opens"):
		return
	var page: Control = lobby._page
	_check(page.live and guest.sheet.track == Plan.new().code(), "Opening the editor never exposes a private draft")
	edits.start(guest)
	edits.test.connect(func(): guest.practice(true))
	page._show_tab(page.SHARE)
	page._use_draft()
	if not await _until(func(): return edits.value == demo and not page._sync.dirty(), "Host shares a draft"):
		return

	var shared_revision: int = page._sync.revision
	# Simultaneous edits at the same base revision. One operation will need
	# a merge and retry. Neither driver's change should disappear.
	var other := Plan.new()
	other.read(demo)
	other.theme = 1
	edits.value = other.code()
	page._show_tab(page.WORLD)
	page._step("terrain", 1)
	page._sync.poll()
	edits.poll()
	other.terrain = 3
	var combined := other.code()
	if not await _until(func(): return edits.base == combined and page.plan.code() == combined and not page._sync.dirty(), "Concurrent changes"):
		return
	_check(host.track_id != combined and profile.draft == demo, "Temporary work leaves race and private draft untouched")
	# Simulate an earlier click arriving after the last edit. A stale test
	# is recoverable and must not leave the host stuck at Starting.
	page._waiting = true
	page._shared_controls()
	host.edit_sheet("test", demo, shared_revision)
	if not await _until(func(): return not page._waiting, "Retry an outdated test"):
		return
	_check(not page._drive.disabled and host.phase == "lobby" and host.track_id != combined, "Stale test stays in the editor")
	page._drive.pressed.emit()
	if not await _until(func(): return host.phase == "practice" and guest.phase == "practice" and host.snapshot.get("cars", []).size() == 2, "Shared practice"):
		return
	_check(host.track_id == combined and lobby._page == null, "Host test stages the exact edited course")
	guest.practice(false)
	host.practice(false)
	if not await _until(func(): return host.phase == "lobby" and guest.phase == "lobby", "Exit test"):
		return
	lobby._edit_track.pressed.emit()
	if not await _until(func(): return lobby._page != null, "Resume editing"):
		return
	_check(lobby._page.plan.code() == combined, "Staged work survives a practice run")
	# Lose the socket between a local change and its first send. Never push
	# the copy over the new host's drawing or silently replace a private draft.
	page = lobby._page
	page._show_tab(page.WORLD)
	page._step("terrain", -1)
	var unsent: String = page.plan.code()
	host._disconnected()
	if not await _until(func(): return host.state == "in_room" and guest.is_host() and host.sheet.get("track") == combined, "Resume after interrupted edit"):
		return
	_check(host.sheet_backup == unsent and profile.draft == demo, "Recover unsent work separately")
	lobby._edit_track.pressed.emit()
	if not await _until(func(): return lobby._page != null, "Reopen after migration"):
		return
	_check(lobby._page.plan.code() == combined and lobby._page._sync.backup == unsent, "Keep the room drawing after reconnect")
	page = lobby._page
	page._show_tab(page.SHARE)
	await process_frame
	await process_frame
	var share := page.find_child("ShareTrack", true, false) as Button
	_check(share.find_valid_focus_neighbor(SIDE_BOTTOM) == page._preview, "Guest can navigate from Room to the 3D preview")
	guest.edit_sheet("close", "", edits.revision)
	if not await _until(func(): return host.sheet.is_empty() and guest.sheet.is_empty() and not lobby._page, "Close shared drawing"):
		return
	guest.leave_room()
	host.leave_room()
	_check(host.sheet_backup.is_empty(), "Temporary drawing cleared when leaving")
	lobby.free()
	await process_frame

	# Access to online publishing, favorites and ratings is optional. Ratings
	# are personal, downloaded codes survive withdrawal by an author.
	await _send("register", {"name": "Mochi"})
	var private_login := Club.private_key()
	profile.certified = demo
	var editor: Control = workshop.new()
	root.add_child(editor)
	editor._show_tab(editor.SHARE)
	editor._community()
	var browser: Control = editor._page
	if not await _until(func(): return not browser._api.busy(), "Load community list"):
		return
	browser._name.text = "Storm train"
	browser._publish.pressed.emit()
	if not await _until(func(): return not browser._api.busy() and browser._row.get("mine", false), "Publish verified course"):
		return
	var reference: String = browser._row.id
	_check(not browser._rating.visible and browser._row.track == demo, "Owner cannot rate own circuit")
	editor.back()
	await _send("logout")
	var public_list := await _send("courses")
	_check(public_list.courses.any(func(row): return row.featured), "Anonymous weekly spotlight")
	_check_index(public_list.courses[0])
	await _send("register", {"name": "Nori"})
	editor._community()
	browser = editor._page
	if not await _until(func(): return not browser._api.busy(), "Browse as a second player"):
		return
	browser._search.text = "unlisted draft"
	browser._show(0)
	_check(browser._matches.is_empty() and browser._import.disabled and not browser._preview.disabled
		and browser._map.route.id == demo, "No matches shows a private preview with no publishing side effects")
	browser._search.text = "Storm train"
	browser._show(0)
	_check(browser._row.get("id") == reference and browser._rating.visible, "Find another driver's circuit")
	browser._stars[4].pressed.emit()
	if not await _until(func(): return not browser._api.busy() and browser._row.get("stars") == 5, "Rate course"):
		return
	browser._favorite.pressed.emit()
	if not await _until(func(): return not browser._api.busy() and browser._row.get("favorite", false), "Favorite course"):
		return
	browser._show(2)
	_check(browser._matches.size() == 1 and browser._row.votes == 1, "Favorite and personal vote")
	browser._import.pressed.emit()
	_check(editor._page == null and demo in profile.circuits, "Add a public course to the local library")
	await _send("login", {"key": private_login})
	var result := await _send("withdraw", {"id": reference})
	_check(not result.courses.any(func(row): return row.id == reference) and demo in profile.circuits, "Withdrawal keeps local copies")
	await _send("logout")
	editor.queue_free()
	client.queue_free()
	guest.queue_free()
	await process_frame
	print("Workshop multiplayer test, concurrent drafting, publishing, rating and withdrawal · ", failures, " failures.")
	quit(1 if failures else 0)
