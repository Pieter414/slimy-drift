extends SceneTree
## Cover both the portable recipe and its actual Solo and Local play callers.
const Presets := preload("res://client/game/race_presets.gd")
const Preview := preload("res://client/ui/presets/preset_preview.gd")
const Archive := preload("res://client/game/archive.gd")
const Race := preload("res://client/driving/local_race.gd")
const Quick := preload("res://client/game/quick_race.gd")
const Rules := Presets.Rules
const SOLO := {"scope": "solo", "mode": "classic", "seats": 1, "circuits": []}
const LOCAL := {"scope": "local", "mode": "classic", "seats": 4, "circuits": [], "handheld": false}
const ROOM := {"scope": "room", "mode": "classic", "seats": 2, "host": true, "split": false}
var _errors := 0
var _profile: Node
var _menu: Control
var _starters := {}
var _custom := Presets.Data.Blueprint.new().code()


func _initialize() -> void:
	create_timer(40.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_errors += 1
		push_error(detail)


func _run() -> void:
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.check_updates = false
	_profile.tutorial_seen = true
	_profile.reduced_motion = true
	_profile.handheld = false
	_profile.race_presets = {}
	_profile.quick_race = {}
	_profile.adaptive = true
	_profile.track = "tide"
	_starter_roundtrips()
	_bad_data()
	_grid()
	_start_rules()
	_storage()
	root.size = Vector2i(1152, 720)
	_menu = load("res://client/ui/menu.tscn").instantiate()
	root.add_child(_menu)
	await process_frame
	await _controller()
	await _library()
	await _couch()
	await _room_course()
	await _edit_start()
	_menu.queue_free()
	await process_frame
	print("Race presets, share codes, backups, Solo and Local play: %d failures" % _errors)
	quit(int(_errors != 0))


func _starter_roundtrips() -> void:
	for item in Presets.starters():
		var code := Presets.export_code(item.name, item.options)
		_check(code.begins_with("SR1.") and code.length() <= Presets.CODE_LIMIT, "bounded " + item.name)
		var decoded := Presets.import_code(code)
		_check(decoded == {"name": item.name, "options": item.options}, "round trip " + item.name)
		_check(Preview.resolve(item.options, ROOM).block == "", "room supports " + item.name)
		var ready: bool = Preview.resolve(item.options, SOLO).block == ""
		_check(ready == (item.id != "couples"), "solo eligibility for " + item.name)
		if ready:
			var driver := {"id": 1, "name": "Pip", "car": "grt", "paint": 1, "online": true}
			var opts: Dictionary = item.options
			var race := Race.new(Presets.Data.route(opts.track), opts.laps, driver, opts.bots,
				opts.level, opts.adaptive, opts)
			race.skip_intro()
			for i in Race.COUNTDOWN - Race.INTRO + 3:
				race.step(Vector2(1., 0.), false)
			_check(race.frame.phase == "racing" and race.cars.size() == opts.bots + 1, "start " + item.name)
		_starters[item.id] = item.options
	_check(_starters.size() == 10, "ten distinct starters")
	# The public example doubles as a compatibility fixture for SR1.
	var sample := {}
	for line in FileAccess.get_file_as_string("res://docs/presets.md").split("\n"):
		if line.begins_with("SR1."):
			sample = Presets.import_code(line.strip_edges())
	_check(sample == {"name": "Weekend orbit", "options": _starters.gravity.merged({"bots": 5}, true)},
		"the code in the guide imports the race from the trailer")
	var code := Presets.export_code("Workshop", _starters.sunday.merged({"track": _custom}, true))
	_check(Presets.import_code(code).options.track == _custom, "preserve custom track")
	var draft: Dictionary = _starters.sunday.merged({"drivers": [{"name": "Guest"}], "devices": [1],
		"code": "ABCDEF", "token": "private", "host": 4, "endpoint": "private", "story_id": "private"})
	_check(Preview.snapshot(draft, "classic") == _starters.sunday, "discard identities, input devices and room data")
	_check(Presets.export_code("Oops", draft).is_empty(), "reject an unsanitized export")


func _bad_data() -> void:
	var original := Presets.export_code("Ice", _starters.tokyo)
	for code in ["", "ABCDEF", "SR1.aaa.bbb", original.left(-1), original + "0",
			original.replace("SR1.", "SR2."), "a".repeat(Presets.CODE_LIMIT + 1)]:
		_check(Presets.import_code(code).is_empty(), "bad share code")
	for bad in ["", " ", "dupe ", "x".repeat(Presets.NAME_LIMIT + 1), "a\nb", "a\u202eb"]:
		_check(not Presets.valid_name(bad), "bad name")
	for change in [{"track": "missing"}, {"track": _custom + "!"}, {"laps": 6}, {"level": 1.5},
			{"rounds": 4}, {"bots": 10}, {"event": "haunted"}, {"event": "relay"}, {"event": "journey"},
			{"mods": Rules.TRUST}, {"mods": Rules.STORM_FORCE}, {"mods": Rules.SHRINKING},
			{"event": "seek", "mods": Rules.BOUNCY}, {"mode": "pairs", "mods": Rules.NO_BRAKES},
			{"mode": "trios", "event": "double"}, {"swap": true}, {"adaptive": 1},
			{"playlist": ["", "arena", "teams"], "rounds": 3, "knockout": true},
			{"rounds": 3, "schedule": ["bali", "sakura", "jakarta"]}, {"resume": "secret"}]:
		var item := {"name": "Invalid", "options": _starters.sunday.merged(change, true)}
		var body := Marshalls.utf8_to_base64(JSON.stringify(item)).replace("+", "-").replace("/", "_").rstrip("=")
		var forged := Presets.PREFIX + body + "." + body.sha256_text().left(8)
		_check(Presets.import_code(forged).is_empty(), "valid checksum cannot bypass option checks " + str(change.keys()))


func _grid() -> void:
	var shared := LOCAL.merged({"mode": "pairs", "seats": 2}, true)
	_check(Preview.resolve(_starters.sunday, shared).options.mode == "pairs", "compatible shared race")
	_check(Preview.resolve(_starters.cinema, LOCAL).options.bots == 6 and _starters.cinema.bots == 9, "cap couch grid per preview")
	_check(Preview.resolve(_starters.couples, shared).block != "", "online roles need separate screens")
	_check(Preview.resolve(_starters.sunday, LOCAL.merged({"handheld": true}, true)).block != "", "no handheld local play")
	_check(Preview.resolve(_starters.sunday, ROOM.merged({"host": false}, true)).block != "", "room guest")
	_check(Preview.resolve(_starters.sunday, ROOM.merged({"seats": 11}, true)).block != "", "classic capacity")
	_check(Preview.resolve(_starters.couples, ROOM.merged({"seats": 1}, true)).block != "", "no bot crew")
	_check(Preview.resolve(_starters.couples, ROOM.merged({"split": true}, true)).block != "", "local online seats")
	var trio: Dictionary = _starters.couples.merged({"mode": "guided3", "mods": Rules.TELEPHONE}, true)
	_check(Preview.resolve(trio, ROOM).block != "" and Preview.resolve(trio, ROOM.merged({"seats": 3}, true)).block == "", "full trios")
	var order := ["sakura", "shibuya", "fuji"]
	var mixed := Preview.from_plan(order, {"playlist": ["", "seek", "arena"], "knockout": true})
	_check(mixed.knockout and Preview.resolve(mixed, LOCAL).block != "", "split screens check every planned round")
	_check(Presets.Events.tip("seek") in Preview.details(mixed, true), "explain later objectives")
	_check(Preview.Notes.MODIFIER[0] in Preview.details(_starters.tokyo, true), "explain individual modifiers")
	mixed.bots = 0
	_check(Preview.resolve(mixed, SOLO).options.bots == 1, "supply required opponent in a later round")
	var pairs := Preview.from_plan(order, {"playlist": ["", "double", "relay"], "knockout": false})
	_check(Preview.resolve(pairs, ROOM.merged({"seats": 3}, true)).block != "", "future double trouble")
	var kept := Preview.with_track(mixed, "tide")
	_check(kept.schedule == ["tide", "shibuya", "fuji"] and mixed.schedule == order, "keep current course without changing the saved plan")
	_check(Preview.with_track(mixed, _custom).is_empty(), "GP route requires catalog courses")
	var shuffled := Preview.shuffle(mixed, "sakura")
	_check(shuffled.track != "sakura" and shuffled.schedule[0] == shuffled.track and shuffled.playlist == mixed.playlist, "shuffle the route only")
	var custom := Preview.with_track(_starters.sunday, _custom)
	var full := []
	full.resize(12)
	_check(Preview.resolve(custom, SOLO.merged({"circuits": full}, true)).block != "", "Workshop capacity")


func _storage() -> void:
	var library := {}
	for i in Presets.LIMIT:
		_check(Presets.put(library, "Race %d" % i, _starters.cinema), "bounded race slot")
	_check(not Presets.put(library, "More", _starters.final), "library full")
	_check(not Presets.put(library, "RACE 0", _starters.final), "case-insensitive collision")
	_check(Presets.put(library, "RACE 0", _starters.final, true), "explicit replacement")
	Presets.toggle_star(library, "sunday")
	Presets.toggle_star(library, Presets.key("Race 0"))
	_check(Presets.rename(library, "Race 0", "My favorite") and Presets.key("My favorite") in library.stars, "rename keeps star")
	_check(not Presets.rename(library, "My favorite", "Race 1"), "protect existing name")
	_profile.race_presets = library
	var data := Archive.collect(_profile)
	var read := Archive.read(_profile, Archive.pack(data))
	_check(read.get("race_presets") == library, "profile archive keeps named races and stars")
	data.race_presets.items[0].options.token = "forbidden"
	_check(Archive.read(_profile, Archive.pack(data)).is_empty(), "reject unexpected backup fields")
	Presets.remove(library, "My favorite")
	_check(library.stars == ["sunday"], "deleting removes stale references")
	library.stars.append("missing")
	_check(Presets.sanitize(library).is_empty(), "invalid stars")
	_profile.race_presets = {}


func _start_rules() -> void:
	var settings := {"order": "custom", "slots": "9876543210", "limit": 1800, "duration": 30,
		"grace": -1, "countdown": 5}
	var options: Dictionary = _starters.sunday.merged({"start_rules": settings, "rounds": 3, "playlist": ["", "seek", "crown"]}, true)
	var decoded := Presets.import_code(Presets.export_code("Grid", options))
	_check(decoded.get("options") == options, "custom race through share code")
	_check(Preview.details(options).contains("30 sec") and Preview.details(options).contains("30:00"), "per-leg timers")
	_check(Preview.resolve(options, ROOM.merged({"supports_start_rules": false})).block != "", "older room blocked")
	_check(Preview.shuffle(options, "tide").start_rules == settings, "route shuffle preserves the grid")
	_check(Quick.options(Quick.capture(options, [])).get("start_rules") == settings, "Quick Race keeps timers")
	var library := {}
	_check(Presets.put(library, "Grid", options), "save grid")
	_profile.race_presets = library
	var backup := Archive.read(_profile, Archive.pack(Archive.collect(_profile)))
	_check(backup.get("race_presets") == library, "custom rules in backup")
	_profile.race_presets = {}
	for bad in [null, [], true, {"order": "unknown"}, {"order": "custom"}, {"order": "custom", "slots": "0"},
			{"order": "custom", "slots": "121"}, {"order": "custom", "slots": "02"}, {"order": "custom", "slots": "01234567890"},
			{"order": "random", "slots": "01"}, {"slots": [0, 1]}, {"driver": "secret"}, {"limit": 1801}, {"limit": "30"},
			{"duration": 29}, {"grace": -2}, {"grace": 121}, {"interval": 4}, {"interval": 120.1}, {"countdown": 2},
			{"countdown": true}, {"countdown": null}]:
		_check(Presets.checked(_starters.sunday.merged({"start_rules": bad})).is_empty(), "invalid grid: " + str(bad))
	var defaults := {"limit": 0, "duration": 0, "interval": 0, "countdown": 0, "grace": 0, "order": "", "slots": ""}
	_check(Presets.checked(_starters.sunday.merged({"start_rules": defaults})) == _starters.sunday, "legacy defaults")
	_check(Presets.checked(_starters.sunday.merged({"start_rules": {"countdown": 3}})) == _starters.sunday,
		"default lights still allow records")
	var stale := {"order": "reverse", "duration": 40, "interval": 11}
	_check(Presets.checked(_starters.sunday.merged({"start_rules": stale})) == _starters.sunday,
		"single circuit drops hidden GP, timed event and elimination rules")
	var knockout: Dictionary = _starters.sunday.merged({"mods": Rules.DEATH, "start_rules": {"interval": 11}}, true)
	_check(Presets.import_code(Presets.export_code("Knockout", knockout)).options == knockout, "keep effective interval")


func _edit_start() -> void:
	_menu._solo()
	_menu._show_presets()
	_menu.presets.select("sunday")
	_menu.presets._use()
	var before: Dictionary = _menu.race_config().duplicate(true)
	_menu._edit_rules()
	var picker: Control = _menu.picker
	picker._tabs[picker.GRID_PAGE].pressed.emit()
	var grid: Control = picker._grid
	_check(grid._fields.limit.visible and not grid._fields.duration.visible and not grid._fields.interval.visible,
		"show relevant clocks only")
	grid._positions[0].pressed.emit()
	grid._positions[3].pressed.emit()
	grid._fields.limit.get_node("Value").pressed.emit()
	grid._enter("2")
	grid._enter("9")
	_check(grid._use.disabled and picker._apply.disabled, "incomplete time cannot be applied")
	grid._enter("Del")
	for digit in "34":
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = digit.unicode_at(0)
		key.keycode = key.unicode
		root.push_input(key, true)
	_check(root.gui_get_focus_owner() == grid._use, "keyboard entry focuses Set time")
	grid._use.pressed.emit()
	grid._fields.grace.get_node("Previous").pressed.emit()
	grid._fields.countdown.get_node("Next").pressed.emit()
	var settings := {"order": "custom", "slots": "3120", "limit": 234, "grace": -1, "countdown": 5}
	_check(grid.settings == settings and _menu.race_config() == before, "grid editor isolates draft")
	_check(picker._summary.text.begins_with("4 active"), "count grid, limit, grace and lights once each")
	picker._apply.pressed.emit()
	_check(_menu.race_config().get("start_rules") == settings, "apply exact seconds and swap")
	_menu._edit_rules()
	picker._random.pressed.emit()
	_check(grid.settings.slots != settings.slots and grid.settings.limit == 234, "shuffle once leaves timers")
	picker.back()
	_check(_menu.race_config().start_rules == settings, "cancel preserves prior grid")
	_menu._drill_request = {"from": 2, "to": 3}
	_check(not _menu.race_config().has("start_rules"), "practice ignores custom start")
	_menu._drill_request = {}
	_menu._show_presets()
	var ui: Control = _menu.presets
	ui._save_current()
	ui._dialog._entry.text = "Grid test"
	ui._dialog.submit()
	_check(_profile.race_presets.items[0].options.start_rules == settings, "save current setup")
	ui.back()
	_menu._edit_rules()
	picker._clear.pressed.emit()
	picker._apply.pressed.emit()
	_check(Preview.snapshot(_menu.race_config(), "classic") == Preview.snapshot(before, "classic"), "reset grid and timers")
	_menu._save_rules({"rounds": 3, "bots": 3, "mods": 0, "swap": false, "start_rules": {"limit": 60}})
	for event in ["arena", ""]:
		_menu._plan_cup()
		_menu.planner.playlist.fill(event)
		_menu.planner.applied.emit([])
		_check(not _menu.race_config().has("start_rules"), "replanning never revives a discarded race limit")
	_menu._solo(true)
	_menu._show_presets()
	_menu.presets._switch(1, Presets.key("Grid test"))
	_menu.presets._use()
	_check(_menu.race_config().get("start_rules") == settings, "use solo grid in local play")
	_menu._edit_rules()
	picker._show_page(picker.GRID_PAGE)
	_check(grid._positions[3].text.begins_with("#4") and grid._positions[3].text.contains("P1 + P2"),
		"shared car has one starting position distinct from player numbers")
	picker.back()
	picker.set_grid(1, 1)
	var mixed := {"event": "", "bots": 9, "rounds": 3, "playlist": ["", "tandem", ""],
		"mods": 0, "swap": false, "start_rules": settings}
	picker.open(mixed, false, false, true)
	_check(grid._fields.duration.visible and grid._fields.limit.visible and grid._positions[0].disabled
		and grid._fields.duration.get_node("Next").disabled and not picker._apply.visible, "read-only mixed GP")
	picker.back()
	picker.open(mixed, false, true, true)
	for window in [Vector2i(844, 390), Vector2i(1440, 900)]:
		root.size = window
		for i in 4:
			await process_frame
		_check(picker.get_global_rect().encloses(grid.get_global_rect())
			and picker.get_global_rect().encloses(picker._apply.get_global_rect()), "fit all ten cars and apply")
	grid._fields.duration.get_node("Value").pressed.emit()
	_check(picker._mode.get_node("Previous").disabled, "cannot hide timer during entry")
	picker.back()
	_check(picker.visible and grid.editing == "" and grid.settings == settings, "back discards keypad only")
	grid._fields.grace.get_node("Value").pressed.emit()
	grid._enter("3")
	grid._enter("4")
	grid._use.pressed.emit()
	grid._fields.grace.get_node("Previous").pressed.emit()
	_check(grid.settings.grace == 30, "previous common time from exact seconds")
	grid._mode.get_node("Previous").pressed.emit()
	_check(grid.settings.order == "reverse" and not grid.settings.has("slots"), "GP reverse replaces custom order")
	picker._mode.get_node("Previous").pressed.emit()
	_check(not grid.settings.has("order") and not grid._fields.duration.visible, "single race clears GP reversal")
	picker.back()


func _controller() -> void:
	_menu._solo()
	var pad: Node = load("res://client/ui/gamepad.gd").new()
	pad.scope = func(): return _menu.presets if _menu.presets else _menu
	pad.back_requested.connect(_menu.back)
	root.add_child(pad)
	pad._connected(8, true)
	_menu._preset_button.grab_focus()
	pad._press(_menu, JOY_BUTTON_A)
	await process_frame
	await process_frame
	var ui: Control = _menu.presets
	pad._move(ui, SIDE_BOTTOM)
	pad._press(ui, JOY_BUTTON_A)
	_check(ui._shown.id == "midnight" and ui._apply.has_focus(), "preview by controller without launching")
	pad._move(ui, SIDE_TOP)
	pad._move(ui, SIDE_LEFT)
	pad._press(ui, JOY_BUTTON_A)
	_check(ui._dialog.visible and ui._dialog._action == "details", "horizontal navigation reaches Details")
	pad._press(ui, JOY_BUTTON_B)
	_check(not ui._dialog.visible and ui.find_child("Details", true, false).has_focus(), "return to details button")
	pad._press(ui, JOY_BUTTON_RIGHT_SHOULDER)
	_check(ui._tab == 1 and ui._empty.visible, "shoulder switches tabs")
	pad._press(ui, JOY_BUTTON_B)
	await process_frame
	await process_frame
	_check(_menu._preset_button.has_focus(), "return to caller by controller")
	pad.queue_free()
	await process_frame


func _library() -> void:
	_menu._solo()
	var previous: Dictionary = _menu.race_config()
	_menu.find_child("Presets", true, false).pressed.emit()
	var ui: Control = _menu.presets
	ui.select("couples")
	_check(ui._apply.disabled and ui._status.visible, "blocked preset explains why")
	ui.select("survival")
	ui._route(1)
	_check(ui._draft.schedule[0] == "tide" and _menu.race_config() == previous, "preview is private")
	ui._edit("duplicate")
	ui._dialog._entry.text = "Weekend"
	ui._dialog.submit()
	_check(ui._tab == 1 and ui._shown.options.schedule[0] == "tide", "duplicate saves selected route")
	ui._star()
	ui._switch(2)
	_check(ui._shown.name == "Weekend", "starred list")
	ui._edit("rename")
	ui._dialog._entry.text = "Saturday"
	ui._dialog.submit()
	ui._use()
	var after: Dictionary = _menu.race_config()
	_check(after.schedule[0] == "tide" and after.event == "journey" and after.rounds == 3, "apply mixed settings")
	_check(not after.adaptive and _profile.adaptive and _profile.quick_race.is_empty(), "leave driving preferences and Quick Race untouched")
	_check(after.drivers == previous.drivers and not _menu.presets, "keep current driver, return to setup")
	await process_frame
	_menu._show_presets()
	ui = _menu.presets
	ui._save_current()
	ui._dialog._entry.text = "saturday"
	ui._dialog.submit()
	_check(ui._dialog._action == "replace", "ask before overwriting")
	ui.back()
	ui.back()
	_check(ui._shell.visible and _profile.race_presets.items[0].name == "Saturday", "cancel replace")
	ui._switch(1)
	ui._edit("delete")
	ui._dialog.submit()
	_check(_profile.race_presets.is_empty(), "delete confirmed")
	ui.find_child("Import", true, false).pressed.emit()
	ui._dialog._entry.text = Presets.export_code("Ice", _starters.tokyo)
	ui._dialog.submit()
	_check(ui._dialog._action == "preview" and _profile.race_presets.is_empty(), "preview before import")
	ui._dialog.submit()
	ui._edit("share")
	_check(Presets.import_code(ui._dialog._entry.text).options == _starters.tokyo, "share screen round trip")
	_menu.back()
	_menu.back()
	_check(_menu.race_config() == after and not _menu.presets, "save and share never apply")
	await process_frame


func _couch() -> void:
	_menu._show_presets()
	_menu.presets.select("survival")
	_menu.presets._use()
	var solo: Dictionary = _menu.race_config().duplicate(true)
	var first: Dictionary = _menu.race_config().drivers[0]
	var second := first.merged({"id": 2, "name": "Friend", "car": "bison"}, true)
	_menu._seats = {"devices": [-1, 0], "drivers": [first, second], "shared": false}
	_menu._solo(true)
	_menu._show_presets()
	var ui: Control = _menu.presets
	ui.select("cinema")
	var before: Array = _menu.race_config().devices
	for window in [Vector2i(844, 390), Vector2i(1440, 900)]:
		root.size = window
		for i in 4:
			await process_frame
		var bounds: Rect2 = ui._shell.get_global_rect()
		_check(ui.get_global_rect().encloses(bounds) and bounds.encloses(ui._apply.get_global_rect()), "fit preset controls")
	ui._use()
	var config: Dictionary = _menu.race_config()
	_check(config.bots == 8 and config.devices == before and config.drivers[1].name == "Friend", "couch controls and grid")
	_menu._seats.shared = true
	_menu._solo(true)
	_menu._show_presets()
	_menu.presets.select("sunday")
	_menu.presets._use()
	_check(_menu.race_config().shared and _menu.race_config().drivers.size() == 1, "keep shared seat")
	_menu._change_level(1)
	_menu._toggle_assist()
	_menu._choose_course("grove", 3)
	var local: Dictionary = _menu.race_config().duplicate(true)
	_check(local.track == "grove" and local.laps == 3 and _profile.adaptive, "local draft and preference isolation")
	_menu.back()
	_menu.back()
	_check(_menu.race_config() == solo, "local presets leave Solo GP opener, difficulty and laps intact")
	_menu._solo(true)
	_check(_menu.race_config() == local, "local draft survives the trip to Solo")
	_menu._choose_course(_custom, 1)
	_menu._solo()
	_check(_menu.race_config() == solo, "a local Workshop course cannot remove the Solo schedule")


func _room_course() -> void:
	var ui: Control = load("res://client/ui/presets/preset_library.gd").new()
	root.add_child(ui)
	ui.open(_starters.survival, ROOM.merged({"current_track": "dragon"}))
	ui.select("sunday")
	ui._route(1)
	_check(ui._draft.track == "dragon" and ui._current.track == "kelok"
		and ui._current.schedule == ["kelok", "dragon", "volcano"], "Keep mine uses the current GP round without rewriting the cup")
	ui.queue_free()
	await process_frame
