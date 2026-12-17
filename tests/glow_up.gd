extends SceneTree
## Exercise the actual menu and a cold start, including imported v0.8 saves.
const Archive := preload("res://client/game/archive.gd")
const Quick := preload("res://client/game/quick_race.gd")
const Rules := preload("res://client/game/rules.gd")
const STYLE := preload("res://client/ui/lobby_theme.tres")
const MASK := Rules.REVERSE | Rules.WIND
var _errors := 0
var _profile: Node
var _game: Node
var _menu: Control


func _initialize() -> void:
	create_timer(85.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_errors += 1
		push_error(detail)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func _run() -> void:
	# A desktop system font can mask missing characters in Web exports.
	for font: Font in [STYLE.default_font, STYLE.get_font("font", "Button")]:
		for glyph in "←↑↓→●":
			_check(font.has_char(glyph.unicode_at(0)), "bundled direction or marker " + glyph)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.check_updates = false
	_profile.tutorial_seen = true
	_profile.model = "grt"
	_profile.track = "tide"
	_profile.rivals = 2
	_profile.laps = 1
	_check(_profile.hud_preset == 1 and not _profile.reduced_motion, "Standard dashboard defaults")
	_profile.reduced_motion = true
	_game = load("res://client/main.tscn").instantiate()
	root.add_child(_game)
	_menu = _game.get_node("Menu")
	for i in 5:
		await process_frame
	await _menus()
	await _race()
	_profiles()
	_game.queue_free()
	for i in 3:
		await process_frame
	print("Home, input prompts, galleries, Quick Race and save migration: %d failures" % _errors)
	quit(int(_errors != 0))


func _menus() -> void:
	var stage := _menu.get_node("%Car")
	_check(_menu._quick.visible and stage._street.visible and not stage._plinth.visible, "home street")
	var yaw: float = stage._pivot.rotation.y
	await process_frame
	_check(is_equal_approx(yaw, stage._pivot.rotation.y), "reduced motion stops auto rotation")
	root.gui_release_focus()
	await _key(KEY_DOWN)
	_check(root.gui_get_focus_owner() == _menu.find_child("Online", true, false), "keyboard without mouse")
	_check(_menu._keys.visible and _menu._input_kind == "keys", "contextual keyboard hints")
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check(_menu._page == "solo" and not stage.visible, "keyboard opens Race")
	_menu._select_driver()
	await process_frame
	_check(_game._controller_screen() == _menu._browser, "solo car picker owns the controller")
	_menu._browser.picked.emit("egg")
	_check(_profile.model == "egg" and _menu._page == "solo" and _menu._driver.has_focus(), "return with car")
	_menu._browse_circuits()
	await process_frame
	_check(_game._controller_screen() == _menu.gallery, "circuit picker owns the controller")
	_menu.gallery.selected.emit("sakura", true)
	_check(_menu.race_config().mods & Rules.REVERSE and _profile.track == "sakura", "apply direction")
	_menu._home()
	_menu.garage()
	_check(stage._plinth.visible and not stage._street.visible, "garage turntable")
	await _key(KEY_PAGEDOWN)
	_check(_profile.model != "egg", "keyboard car cycle")
	_menu._toggle_favorite()
	_check(_profile.model in _profile.favorite_cars, "garage star")
	_menu._toggle_favorite()
	_check(_profile.favorite_cars.is_empty(), "remove star")
	_menu._home()
	_menu._studio()
	# Avoid scanning real recordings while driving the scene.
	var isolate := func(node: Node):
		if node.get_script() == _game.ReplayLibrary:
			node.library = preload("res://client/replay/library.gd").new("empty_glow_%d" % Time.get_ticks_usec())
	node_added.connect(isolate)
	_menu.find_child("Replays", true, false).pressed.emit()
	node_added.disconnect(isolate)
	_check(_game._library != null, "Studio opens replay library")
	_game._back()
	_check(_game._library == null and _menu._page == "studio", "return to Studio")
	_menu._home()
	_menu._guide()
	var book: Control = get_first_node_in_group("field_guide")
	_check(not book._preview.playing, "reduced motion pauses guide")
	book._filter("Quick Race")
	book._show(book._matches[0])
	var key: String = book._entries[book._current].key
	_game._back()
	_menu._guide()
	book = get_first_node_in_group("field_guide")
	_check(book._entries[book._current].key == key, "guide bookmark")
	_game._back()
	await process_frame


func _race() -> void:
	_menu._solo()
	_menu._options = {"rounds": 1, "mods": MASK, "event": "", "swap": false}
	_profile.adaptive = true
	var config: Dictionary = _menu.race_config()
	var settings := Quick.capture(config, [])
	_check(settings and settings.track == "sakura" and settings.mods == MASK, "capture compatible rules")
	_check(not settings.has("drivers") and not settings.has("devices"), "never save the seat or car")
	for replacement: Dictionary in [{"devices": [-1, 0]}, {"shared": true}, {"trial": true}, {"drill": {"ring": 1}}]:
		_check(Quick.capture(config.merged(replacement, true), []).is_empty(), "ignore " + str(replacement))
	for broken: Variant in [null, 1, [], {}, {"event": "test"}, "stale"]:
		_check(Quick.read(broken, []).is_empty(), "empty or wrong type")
	for bad: Dictionary in [
		{"mode": "pairs"}, {"track": "missing"}, {"laps": 0}, {"level": -1}, {"bots": 10},
		{"event": "haunted", "laps": 1}, {"event": "relay"}, {"rounds": 1, "knockout": true},
		{"event": "potato", "bots": 0}, {"playlist": ["kiri", "boss"]}, {"swap": true},
	]:
		_check(Quick.read(settings.merged(bad, true), []).is_empty(), "reject incompatible grid " + str(bad))
	var cup := settings.merged({"rounds": 3, "event": "kiri", "mods": 0,
		"schedule": ["sakura", "grove", "fuji"], "playlist": ["kiri", "boss", ""]}, true)
	var clean := Quick.read(cup, [])
	_check(clean and Quick.options(clean).playlist == cup.playlist and clean.schedule == cup.schedule, "mixed GP")
	var loader: Control = _game.get_node("%Loading")
	_menu.find_child("Start", true, false).pressed.emit()
	_check(loader.visible and _profile.quick_race.is_empty(), "cold launch starts under cover")
	loader.advance("Later stage", .78)
	loader.advance("Slow earlier stage", .51)
	_check(is_equal_approx(loader._progress, .78), "loading bar never reverses")
	loader.cancel_requested.emit()
	_check(not loader.visible and _profile.quick_race.is_empty(), "canceled launch is never recalled")
	_menu.find_child("Start", true, false).pressed.emit()
	while _game._opening:
		await process_frame
	_check(_profile.quick_race == settings, "remember only a successfully opened grid")
	_game._quit_race()
	_profile.model = "grt"
	_profile.track = "fuji"
	_profile.adaptive = false
	_menu._home()
	await process_frame
	_menu._quick.pressed.emit()
	_check(_game._series and _game._series.course().id == "sakura" and _game._series.course().reverse, "quick launch")
	var live: Dictionary = _game._series.config
	_check(live.adaptive and not _profile.adaptive and live.drivers[0].car == "grt", "current car, saved race assist")
	loader.cancel_requested.emit()
	_check(_profile.quick_race == settings, "cancel leaves last race intact")
	_menu._solo()
	_check(_menu.race_config().adaptive and not _profile.adaptive, "return to setup retains Quick Race assist")


func _profiles() -> void:
	_profile.toggle_favorite("egg", true)
	_profile.toggle_favorite("sakura", false)
	_profile.toggle_favorite("not-a-car", true)
	_profile.hud_preset = 2
	var data := Archive.collect(_profile).duplicate(true)
	var read := Archive.read(_profile, Archive.pack(data))
	_check(read and read.favorite_cars == ["egg"] and read.favorite_tracks == ["sakura"], "favorites in exported save")
	_check(read and read.quick == _profile.quick_race and read.settings.hud_preset == 2 and read.settings.reduced_motion,
		"saved race and display preferences")
	for invalid: Dictionary in [{"favorite_cars": ["egg","egg"]}, {"favorite_tracks": [null]}, {"quick": 4}]:
		_check(Archive.read(_profile, Archive.pack(data.merged(invalid, true))).is_empty(), "invalid favorites or race")
	for key in ["quick", "favorite_cars", "favorite_tracks"]:
		data.erase(key)
	data.settings.erase("hud_preset")
	data.settings.erase("reduced_motion")
	var legacy := Archive.read(_profile, Archive.pack(data))
	_check(legacy and legacy.quick.is_empty() and legacy.favorite_tracks.is_empty()
		and legacy.favorite_cars.is_empty() and legacy.car == data.car, "upgrade v0.8 backup")
