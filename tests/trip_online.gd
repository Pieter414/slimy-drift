extends SceneTree
## A story race can seed a private Classic room. The shortcut is consumed
## once and only by Create. Joining a friend must never replace their rules.
const Trip := preload("res://client/story/road_trip.gd")
const Session := preload("res://client/network/game_session.gd")
const Social := preload("res://client/network/social.gd")
var _local: Session
var _friend := Session.new()
var _game: Node
var _errors := PackedStringArray()


func _initialize() -> void:
	create_timer(60).timeout.connect(func(): _fail("timeout"))
	_run.call_deferred()


func _run() -> void:
	if not OS.get_environment("SLIMMY_SERVER_URL").begins_with("ws://127.0.0.1:"):
		_fail("requires the local test server")
		return
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	profile.driver_name = "Traveler"
	profile.model = "bajaj"
	profile.story = Trip.sanitize({"medals": {"first_day": 1}})
	var original: Dictionary = profile.story.duplicate(true)
	_local = root.get_node("GameSession")
	root.add_child(_friend)
	_local.error_received.connect(_errors.append)
	_friend.error_received.connect(_errors.append)
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	_game._open_trip("wrong_lane")
	_game._trip.play_with_friends.emit("wrong_lane")
	var lobby: Control = _game._lobby
	var expected := Social.sanitize(Trip.config(original, "wrong_lane"))
	if lobby.get_node("%Create").text != "Host challenge" or lobby._challenge_rules != expected:
		_fail("preview")
		return
	lobby.get_node("%Create").pressed.emit()
	if not await _until("private setup", func():
		return _local.is_host() and _local.phase == "lobby" and Social.preset(_local) == expected
	):
		return
	if _local.listed or _local.players[0].car != "bajaj" or lobby._challenge_rules:
		_fail("unrelated garage, privacy and cleanup")
		return
	_friend.join_room("Friend", _local.room_code)
	if not await _until("both people see the race", func():
		return _friend.players.size() == 2 and Social.preset(_friend) == expected
	):
		return
	_local.leave_room()
	_friend.leave_room()
	_game._back()
	if not _game._trip or _game._trip.initial_id != "wrong_lane":
		_fail("return to the same stop")
		return
	await process_frame
	_friend.create_room("Friend")
	if not await _until("another host", _friend.is_host):
		return
	var other := Social.preset(_friend)
	_game._trip.play_with_friends.emit("wrong_lane")
	lobby = _game._lobby
	lobby.get_node("%InviteCode").text = _friend.room_code
	lobby.get_node("%Join").pressed.emit()
	if not await _until("join friend's room", func(): return _local.players.size() == 2):
		return
	if lobby._challenge_rules or Social.preset(_local) != other or other == expected:
		_fail("honor existing lobby")
		return
	_friend.leave_room()
	if not await _until("host migration", _local.is_host):
		return
	await create_timer(.2).timeout
	if Social.preset(_local) != other or profile.story != original or _errors:
		_fail("migration must not reapply challenge or advance story")
		return
	_local.leave_room()
	_game.queue_free()
	_friend.queue_free()
	await process_frame
	print("Private road trip preset, invitations, host changes and story isolation passed")
	quit()


func _until(step: String, condition: Callable) -> bool:
	var limit := Time.get_ticks_msec() + 12000
	while not _errors and not condition.call() and Time.get_ticks_msec() < limit:
		await process_frame
	if _errors or not condition.call():
		_fail(step)
		return false
	return true


func _fail(step: String) -> void:
	push_error("Trip room test failed at %s. %s" % [step, _errors])
	quit(1)
