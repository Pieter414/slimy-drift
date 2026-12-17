extends SceneTree
## Drive the actual travel board, including gamepad handoff between the map,
## a locked ticket and the garage. The progression tests live in road_trip.
const Trip := preload("res://client/story/road_trip.gd")
const Events := preload("res://client/driving/events.gd")
var _profile: Node
var _pad: Node
var _board: Control
var _launches := []
var _music := []
var _errors := 0


func _initialize() -> void:
	create_timer(80.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_errors += 1
		push_error(reason)


func _present(state: Dictionary, stop := "", first_win := false) -> void:
	if is_instance_valid(_board):
		_board.free()
	_profile.story = state.duplicate(true)
	_board = load("res://client/ui/trip/travel_board.gd").new()
	_board.initial_id = stop
	_board.after_win = first_win
	_board.chapter_changed.connect(func(number: int): _music.append(number))
	_board.depart.connect(func(id: String, car: String, assist: bool): _launches.append([id, car, assist]))
	_board.practice.connect(func(id: String, car: String): _launches.append(["practice", id, car]))
	_board.play_with_friends.connect(func(id: String): _launches.append(["host", id]))
	_board.closed.connect(func(): _launches.append(["close"]))
	root.add_child(_board)


func _button(key: String) -> Button:
	var item := _board.find_child(key, true, false) as Button
	_check(item != null, "Missing button " + key)
	return item


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _press(id: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = id
		event.device = 61
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _inside_canvas() -> void:
	var safe := Rect2(Vector2(27, 21), _board.size - Vector2(54, 42))
	for b: Button in _board.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			_check(safe.encloses(b.get_global_rect()), "Outside safe area on %s, %s" % [_board.selected_id, b.name])


func _first_visit() -> void:
	_present({})
	_check(_music == [0], "Chapter one music on arrival")
	_check(_board.gamepad_default().name == "Continue", "The first visit opens on the GPS conversation")
	_inside_canvas()
	await _press(JOY_BUTTON_A)
	_check(_board.gamepad_default().name == "Drive", "Continue returns to the first ticket")
	_board.gamepad_default().grab_focus()
	await _press(JOY_BUTTON_DPAD_LEFT)
	_check(root.gui_get_focus_owner() == _button("Options"), "Pad can open the objective and extra actions")
	await _press(JOY_BUTTON_A)
	_check(_board.gamepad_default().name == "Back", "Options have an accessible exit")
	await _press(JOY_BUTTON_B)
	_check(root.gui_get_focus_owner() == _button("Options"), "Back restores the old action")
	await _press(JOY_BUTTON_DPAD_LEFT)
	await _press(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == _button(Trip.FIRST), "Pad can return to the selected pin")
	await _key(KEY_RIGHT)
	await _key(KEY_DOWN)
	_check(_board.selected_id == "wrong_lane", "Keyboard can choose the lower branch")
	_check(not _button("Drive").is_visible_in_tree(), "Locked trips cannot start")
	_button("Drive").pressed.emit()
	_check(_launches.is_empty(), "A hidden drive action cannot launch a locked trip")
	await _press(JOY_BUTTON_A)
	_check(root.gui_get_focus_owner() == _button("Resume"), "Confirming a locked preview offers Resume")
	await _press(JOY_BUTTON_A)
	_check(_board.selected_id == Trip.FIRST, "Resume returns to a playable stop")
	await _key(KEY_PAGEDOWN)
	_check(_music.back() == 1 and _board.selected_id == "wrong_exit", "Next chapter and music")
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	_check(_music.back() == 0 and _board.selected_id == Trip.FIRST, "Shoulder returns to chapter one")
	_button("ReadChat").pressed.emit()
	_check(_board._popup._chat == Trip.mission(Trip.FIRST).phone, "Fresh chat contains no win spoiler")
	_board.back()
	_button("Garage").pressed.emit()
	await process_frame
	var garage: Control = _board._popup
	_check(garage._ids[0] == Trip.STARTER, "Required car appears first")
	garage._preview("comet")
	_check(garage._apply.disabled and "Beach or bust" in garage._advice.text, "Unlock advice for a locked car")
	garage._pick()
	_check(garage == _board._popup, "A locked preview stays a preview")
	_board.back()
	_button("Drive").pressed.emit()
	_check(_launches.pop_back() == [Trip.FIRST, Trip.STARTER, false], "The first ticket has a fixed car")
	_check(_profile.story == {}, "The board leaves progression untouched until the caller accepts a race")


func _unlocks() -> void:
	var state := {"medals": {"first_day": 5}}
	_present(state, Trip.FIRST, true)
	_check(_board.selected_id == "ice_order", "First clear opens the two-job fork")
	_button("Garage").pressed.emit()
	var garage: Control = _board._popup
	garage._preview("comet")
	garage._pick()
	_button("Options").pressed.emit()
	_button("Practice").pressed.emit()
	_check(_launches.pop_back() == ["practice", "ice_order", "comet"], "Drill uses the chosen story car")
	_button("Options").pressed.emit()
	_button("PlayWithFriends").pressed.emit()
	_check(_launches.pop_back() == ["host", "ice_order"], "Playing with friends emits only a setup request")
	_board.back()
	_board.show_stop(Trip.FIRST)
	_button("ReadChat").pressed.emit()
	_check(_board._popup._chat[-1] == Trip.mission(Trip.FIRST).after, "Won stops include the reply")
	_board.back()
	_board.show_stop("wrong_lane")
	_button("Drive").pressed.emit()
	_check(_launches.pop_back() == ["wrong_lane", "comet", false], "Fixed-car previews keep the preferred car")
	_check(_profile.story == state and _profile.model == "grt", "Story previews never replace the normal car or save")
	for id in ["ice_order", "wrong_lane", "port_authority"]:
		state.medals[id] = 1
	state.fails = {"last_boarding": Trip.ASSIST_AFTER}
	_present(state, "last_boarding")
	_button("Options").pressed.emit()
	_button("Assisted").pressed.emit()
	_check(_launches.pop_back() == ["last_boarding", Trip.STARTER, true], "Assisted launch requires an explicit choice")
	state.medals.last_boarding = 1
	state.assisted = {"last_boarding": true}
	_present(state, "last_boarding", true)
	_check(_board.selected_id == "wrong_exit" and _board._popup._kind == "intro", "Clearing a chapter opens the next card")
	_board.back()
	_board.show_stop("last_boarding")
	_button("Drive").pressed.emit()
	_check(_launches.pop_back() == ["last_boarding", Trip.STARTER, false], "An assisted clear can be replayed normally")


func _album() -> void:
	var all := {"medals": {}}
	for stop: Dictionary in Trip.missions():
		all.medals[stop.id] = 7
	_present(all, Trip.LAST, true)
	_check(_board._popup._kind == "finale", "The first Grand Prix clear brings everyone together")
	await _press(JOY_BUTTON_A)
	_check(_board._popup._page == 1, "The reunion has an ending")
	await _press(JOY_BUTTON_A)
	_button("Passport").pressed.emit()
	var book: Control = _board._popup
	_check(book._memories.size() == 8 and book._ending.visible, "Photos and ending are replayable")
	_board.gamepad_cycle(1)
	_check(book._memories[book._index].id != Trip.LAST, "Shoulders browse the photos")
	book.gamepad_default().grab_focus()
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_DPAD_UP)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == _button("Finale"), "The final photo is accessible by controller")
	await _press(JOY_BUTTON_A)
	_check(_board._popup._kind == "finale", "Rewatch the reunion")
	_board.back()
	for stop: Dictionary in Trip.missions():
		_board.show_stop(stop.id)
		_check(_board._ticket._mission.text == stop.title, "Ticket for " + stop.id)
		_check(_board._ticket._scene.texture != null, "Preview for " + stop.id)
		_check(_board._car in Trip.cars(all, stop.id), "Allowed car for " + stop.id)
		if Events.platform(stop.event):
			_button("Options").pressed.emit()
			_check(_board._popup.find_child("Practice", true, false) == null, "No ring drills in " + stop.id)
			_board.back()
		for text: Label in _board.find_children("*", "Label", true, false):
			if not text.is_visible_in_tree() or not text.clip_text:
				continue
			var font := text.get_theme_font("font")
			var width := font.get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text.get_theme_font_size("font_size")).x
			_check(width <= text.size.x + 1., "Clipped ticket on %s, %s" % [stop.id, text.text])
	for viewport in [Vector2(860, 390), Vector2(1152, 720), Vector2(1792, 760)]:
		_board.size = viewport
		_inside_canvas()
		_button("Options").pressed.emit()
		_inside_canvas()
		_board.back()
		_button("Passport").pressed.emit()
		_inside_canvas()
		_board.back()
	_board.back()
	_check(_launches == [["close"]], "Only the requested actions fired")


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.check_updates = false
	_profile.reduced_motion = true
	_profile.model = "grt"
	_pad = load("res://client/ui/gamepad.gd").new()
	_pad.scope = func(): return _board
	_pad.back_requested.connect(func(): _board.back())
	root.add_child(_pad)
	await _first_visit()
	_unlocks()
	await _album()
	_board.queue_free()
	_pad.queue_free()
	for i in 3:
		await process_frame
	print("Story map, tickets, garage, controls and passport — %d failures" % _errors)
	quit(int(_errors != 0))
