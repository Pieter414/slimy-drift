extends SceneTree
## godot --headless --path . --script res://tests/galleries.gd
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
var _profile: Node
var _picked := []
var _failed := false


func _initialize() -> void:
	create_timer(30.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Gallery failed at " + label)
		_failed = true


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.reduced_motion = true
	_profile.model = "grt"
	_profile.favorite_cars.clear()
	_profile.favorite_tracks.clear()
	_profile.circuits.clear()
	await _cars()
	await _circuits()
	await _room()
	await _events()
	await _rules()
	if not _failed:
		print("Showroom, comparisons, circuit gallery, favorites, event previews and draft rules passed")
	quit(1 if _failed else 0)


func _layouts(list: Control) -> void:
	for dimensions in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1600, 720)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var shell: Rect2 = list._shell.get_global_rect()
		_check(root.get_visible_rect().grow(1.).encloses(shell), "safe shell at " + str(dimensions))
		for control: Control in [list._rows, list._search, list._apply, list._detail]:
			_check(shell.grow(1.).encloses(control.get_global_rect()), "fit " + control.name + str(dimensions))
		_check(list._rows.get_child_count() == list.PER_PAGE, "one bounded page")


func _search(list: Control, query: String) -> void:
	list._search.text = query
	list._search.text_changed.emit(query)


func _favorites(list: Control, collection: Array) -> void:
	var first: String = list._shown
	list._favorite.pressed.emit()
	_check(collection == [first], "favorite goes to the right collection")
	list._saved.pressed.emit()
	_check(list._ids == [first] and list._rows.columns == 1, "single favorite")
	list._favorite.pressed.emit()
	_check(not collection and list._empty.visible and list.gamepad_default() == list._reset, "remove last")
	list._reset.pressed.emit()
	_search(list, "zzzzzzzzzzzzz")
	_check(not list._shown and list._apply.disabled and not list._detail.visible, "no matching card")
	list._reset.pressed.emit()


func _cars() -> void:
	var list: Control = load("res://client/ui/garage_browser.gd").new()
	root.add_child(list)
	list.open(_profile.model)
	list.picked.connect(func(id: String): _picked.append(id))
	await _layouts(list)
	var regions := {}
	var atlas := Rect2(Vector2.ZERO, list._atlas.get_size())
	for id: String in Data.cars:
		var card: AtlasTexture = list._thumbnail(id)
		_check(card.atlas == list._atlas and atlas.encloses(card.region), "factory portrait " + id)
		_check(card.region not in regions, "unique portrait " + id)
		regions[card.region] = true
	_favorites(list, _profile.favorite_cars)
	_search(list, "bus")
	_check("bus" in list._ids and "metro" in list._ids and "grt" not in list._ids, "vehicle type search")
	list._clear_filters()
	var page: int = list._page
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.pressed = true
	tap.position = list._rows.get_global_rect().get_center()
	list._input(tap)
	tap.pressed = false
	tap.position.x -= 96
	list._input(tap)
	_check(list._page == page + 1, "a horizontal swipe turns a page")
	for group in 3:
		list._filter(1)
		_check(not list._ids.is_empty(), "drivetrain " + str(group))
		for id: String in list._ids:
			_check(int(Data.cars[id].layout) == group, "correct drivetrain " + id)
	list._clear_filters()
	list._preview("grt")
	list._compare.pressed.emit()
	list._sort(3)
	_check(list._shown == "egg" and list._stats._reference.id == "grt", "comparison survives sorting")
	for i in list._stats.STATS.size():
		var field: String = list._stats.STATS[i]
		var fraction: float = Data.cars.egg[field] / Data.maxima[field]
		_check(is_equal_approx(list._stats._widths[i], fraction), "reduced motion comparison " + field)
	_check(_picked.is_empty() and _profile.model == "grt", "preview leaves car alone")
	var pad: Node = load("res://client/ui/gamepad.gd").new()
	pad.scope = func(): return list
	root.add_child(pad)
	list.gamepad_default().grab_focus()
	pad._press(list, JOY_BUTTON_RIGHT_SHOULDER)
	_check(list._page == 1 and list.gamepad_default().has_focus(), "shoulder paging keeps focus")
	await process_frame
	await process_frame
	var first: String = list._shown
	pad._move(list, SIDE_RIGHT)
	_check(first != list._shown and list._pinned == "grt", "browse with D-pad")
	pad._press(list, JOY_BUTTON_A)
	_check(list._apply.has_focus() and not _picked, "A jumps to confirmation")
	pad._press(list, JOY_BUTTON_A)
	_check(_picked == [list._shown], "A confirms once")
	pad.free()
	list.free()


func _new_gallery() -> Control:
	var gallery: Control = load("res://client/ui/circuit_gallery.gd").new()
	_picked.clear()
	gallery.selected.connect(func(id: String, reverse: bool): _picked.append([id, reverse]))
	gallery.canceled.connect(func(): _picked.append("back"))
	root.add_child(gallery)
	return gallery


func _circuits() -> void:
	var plan := Data.Blueprint.new()
	plan.terrain = 1
	var workshop := plan.code()
	_profile.add_circuit(workshop)
	_profile.record_result("sakura", 3, 45123)
	var gallery := _new_gallery()
	gallery.open("sakura", 3, {})
	await _layouts(gallery)
	_check(gallery._record.text.contains(Data.format_time(45123)), "matching time trial only")
	_check(gallery._art._flight == null and not gallery._art._trace.is_processing(), "still preview")
	_favorites(gallery, _profile.favorite_tracks)
	_search(gallery, "temple beaches")
	_check("bali" in gallery._ids and "tide" not in gallery._ids, "scenery search")
	gallery._clear_filters()
	gallery._filter(6)
	_check(not gallery._ids.is_empty(), "hazard routes")
	for id: String in gallery._ids:
		_check(not Data.tracks[id].hazards.is_empty(), "hazard filter " + id)
	var route: Dictionary = Data.tracks[gallery._shown]
	_check(gallery._art._trace._hazards.size() == route.hazards.size(), "route marks all hazards")
	gallery._filter(1)
	_check(gallery._ids == [workshop], "saved Workshop")
	gallery._favorite.pressed.emit()
	_check(workshop in _profile.favorite_tracks, "favorite Workshop")
	gallery._direction.pressed.emit()
	_check(gallery._art._track.reverse and not _picked, "draft reverse course")
	gallery._listen.pressed.emit()
	_check(gallery._song == Data.route(workshop).theme, "Workshop score")
	gallery._play.pressed.emit()
	_check(gallery._art._flight != null, "flyover on demand")
	gallery._clear_filters()
	gallery._preview("sakura")
	await process_frame
	await process_frame
	_check(not gallery._song and not gallery._art._flight and gallery._art._trace.visible, "cancel previews")
	gallery._apply.pressed.emit()
	_check(_picked == [["sakura", true]], "circuit and direction confirmed together")
	gallery.free()


func _room() -> void:
	var options := {"mods": Rules.REVERSE}
	var blueprint := Data.Blueprint.new().code()
	var guest := _new_gallery()
	guest.open(blueprint, 1, options, false)
	_check(guest._shown == blueprint and guest._favorite.disabled, "unsaved guest track")
	guest._flip()
	guest._apply.pressed.emit()
	_check(guest._reverse and _picked == ["back"], "guest returns without choosing")
	guest.free()
	for vote in [false, true]:
		var gallery := _new_gallery()
		gallery.open("mesa", 1, options, true, vote, not vote)
		_check(gallery._ids == Data.tracks.keys() and gallery._direction.disabled, "built-in routes only")
		gallery._flip()
		gallery._apply.pressed.emit()
		_check(_picked == [["mesa", true]], "votes and rounds preserve race rules")
		gallery.free()
	var host := _new_gallery()
	host.open("grove", 2, {"playlist": ["", "arena"]})
	_check(host._direction.disabled and not host._reverse, "a later platform round blocks reverse")
	host.free()
	await process_frame


func _events() -> void:
	root.size = Vector2i(1152, 720)
	var chooser: Control = load("res://client/ui/event_picker.gd").new()
	_picked.clear()
	chooser.selected.connect(func(id: String): _picked.append(id))
	root.add_child(chooser)
	await process_frame
	await process_frame
	_check(not chooser._preview.playing and chooser._pause.text == "Play", "reduced motion event preview")
	chooser._pause.pressed.emit()
	chooser._select(Events.IDS.find("relay"))
	chooser._choose()
	_check(chooser._preview.playing and not _picked, "unavailable event remains previewable")
	chooser.gamepad_cycle(1)
	_check(chooser.current == "lava" and chooser.gamepad_default().has_focus(), "browse another event")
	chooser.gamepad_default().pressed.emit()
	_check(chooser._apply.has_focus() and not _picked, "direct event confirmation focus")
	chooser._apply.pressed.emit()
	_check(_picked == ["lava"], "explicitly select a previewed event")
	chooser.free()


func _rules() -> void:
	var editor: Control = load("res://client/ui/rule_picker.gd").new()
	root.add_child(editor)
	var initial := {"rounds": 3, "bots": 1, "swap": true, "mods": 0}
	editor.mode = "pairs"
	editor.open(initial, true, true, true)
	editor._show_page(4)
	editor._cards[37].pressed.emit()
	await process_frame
	await process_frame
	_check(not editor._draft.swap and editor._draft.mods == (Rules.MECHANIC | Rules.ARCADE),
		"Remote Mechanic supplies damage and replaces Hot Swap")
	_check(initial.mods == 0 and initial.swap, "draft rules stay local")
	editor._tabs[editor.DAMAGE_PAGE].pressed.emit()
	await process_frame
	await process_frame
	_check(editor.gamepad_default() == editor._presets[1] and editor._presets[0].disabled,
		"damage tab focuses the active legal choice")
	_check(root.get_visible_rect().encloses(editor._panel.get_global_rect()), "damage controls fit")
	editor.gamepad_cycle(1)
	_check(editor._page == 0 and editor._tabs[0].has_focus(), "shoulders leave damage via tabs")
	editor.free()
