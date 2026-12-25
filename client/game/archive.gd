extends RefCounted
## Account-free transfer. Only the fields named below ever reach a .sdsave.
## Neither ConfigFile text nor object/Variant deserialization crosses this boundary.
const Data := preload("res://client/game/catalog.gd")
const Legacy := preload("res://client/game/legacy_courses.gd")
const CrewBook := preload("res://client/game/crew_book.gd")
const Book := preload("res://client/game/career.gd")
const Style := preload("res://client/game/driver_style.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const Pad := preload("res://client/driving/pad_input.gd")
const RoadTrip := preload("res://client/story/road_trip.gd")
const Presets := preload("res://client/game/race_presets.gd")
const MAX_BYTES := 128 * 1024
const PREVIOUS := "user://before-restore.sdsave"
const SECTIONS := ["records", "adaptive_records", "rivals_records"]
const LOCAL_ONLY := [
	"check_updates", "share_license", "voice_mode", "voice_level", "fullscreen",
	"graphics_style", "advanced_renderer", "bloom", "temporal_aa", "motion_blur",
]
const HISTORY_VALUES := ["laps", "grid", "place", "time_ms", "drift", "hits", "recoveries"]


static func _courses(circuits: Array) -> Dictionary:
	var keys := {}
	for id in Data.tracks.keys() + Array(circuits):
		var route := Data.route(id)
		if not route.is_empty():
			for key: String in [route.record_id, route.layout_id, Legacy.record_id_7(route), Legacy.record_id(route)]:
				if key.is_empty():
					continue
				for laps in range(1, 6):
					keys["%s_%d" % [key, laps]] = true
	return keys


static func collect(p: Node) -> Dictionary:
	var settings := {}
	for key in p.LIMITS.keys() + p.TOGGLES:
		if key not in LOCAL_ONLY:
			settings[key] = p.get(key)
	var times := {}
	var allowed := _courses(p.circuits)
	for section in SECTIONS:
		times[section] = {}
		for key in allowed:
			var ms: Variant = p._saved.get_value(section, key, 0)
			if ms is int and ms > 0:
				times[section][key] = ms
	var plans := {}
	var cups := {}
	for slot in p.championships:
		cups[str(slot)] = p.championships[slot]
		if slot in p.cup_events:
			plans[str(slot)] = p.cup_events[slot]
	return {
		"name": p.driver_name, "car": p.model, "track": p.track,
		"favorite_cars": p.favorite_cars, "favorite_tracks": p.favorite_tracks, "quick": p.quick_race,
		"story": RoadTrip.sanitize(p.story), "race_presets": Presets.sanitize(p.race_presets),
		"settings": settings, "keys": p.keys, "touch": p.touch_layouts, "styles": p._styles,
		"pad": p.pad.buttons, "trigger_zone": p.pad.trigger_zone,
		"crews": p.crews.rows, "history": p.career.history, "totals": p.career.totals, "times": times,
		"progress": p.career.progress.snapshot(),
		"cars": p.career._models.keys(), "tracks": p.career._tracks.keys(),
		"cup_events": plans, "cups": cups, "circuits": p.circuits, "draft": p.draft, "certified": p.certified,
	}


static func pack(data: Dictionary) -> PackedByteArray:
	var payload := JSON.stringify(data)
	return ("SDP1\n" + payload.sha256_text() + "\n" + payload).to_utf8_buffer()


static func _int_between(v: Variant, lo: int, hi: int) -> bool:
	return (v is int or v is float) and v >= lo and v <= hi and v == floorf(v)


static func _label(v: Variant, limit: int) -> bool:
	if v is not String or v.length() > limit:
		return false
	for i in v.length():
		var n: int = v.unicode_at(i)
		if n < 32 or n in range(127, 160) or n in range(8232, 8239) or n in range(8294, 8298):
			return false
	return true


static func _settings(p: Node, value: Dictionary) -> bool:
	var settings: Dictionary = value.settings
	for key in settings:
		if key in LOCAL_ONLY:
			return false
		if key in p.LIMITS:
			if not _int_between(settings[key], p.LIMITS[key][0], p.LIMITS[key][1]):
				return false
			settings[key] = int(settings[key])
		elif key not in p.TOGGLES or settings[key] is not bool:
			return false
	# Import pre-gearshift profiles without replacing a driver's own
	# remappings or moving their push-to-talk key.
	if value.keys.size() == p.DEFAULT_KEYS.size() - 2 and not value.keys.has("shift_up") and not value.keys.has("shift_down"):
		for action in ["shift_up", "shift_down"]:
			for candidate in [p.DEFAULT_KEYS[action], KEY_E, KEY_Z, KEY_T, KEY_B, KEY_J, KEY_K, KEY_Y, KEY_G, KEY_F, KEY_X, KEY_I, KEY_O]:
				if not value.keys.values().any(func(key): return key == candidate):
					value.keys[action] = candidate
					break
	if value.keys.size() != p.DEFAULT_KEYS.size():
		return false
	for key in p.DEFAULT_KEYS:
		if not _int_between(value.keys.get(key), 1, KEY_UNKNOWN) or not p.can_bind(int(value.keys[key])):
			return false
		value.keys[key] = int(value.keys[key])
		if value.keys.values().count(value.keys[key]) != 1:
			return false
	var touch: Dictionary = Layout.clean_layouts(value.touch)
	if not value.touch.is_empty() and touch.is_empty():
		return false
	value.touch = touch
	# Older profiles contain no pad layout. Keep the receiving driver's
	# bindings and never transfer controller identities or calibration.
	var mapping := Pad.clean_buttons(value.get("pad", p.pad.buttons))
	var trigger: Variant = value.get("trigger_zone", p.pad.trigger_zone)
	if mapping.is_empty() or not _int_between(trigger, 0, 35):
		return false
	value.pad = mapping
	value.trigger_zone = int(trigger)
	return true


static func _workshop(value: Dictionary) -> bool:
	if value.circuits.size() > 12 or value.cups.size() > 3:
		return false
	var unique := {}
	for id in value.circuits:
		if id is not String or not Data.Blueprint.custom(id) or id in unique or not Data.valid_route(id):
			return false
		unique[id] = true
	if value.get("track") not in Data.tracks and value.get("track") not in unique:
		return false
	for field in ["draft", "certified"]:
		var id: Variant = value.get(field)
		if id is not String or (id != "" and not Data.Blueprint.new().read(id)):
			return false
	if value.get("cup_events", {}) is not Dictionary:
		return false
	for slot in value.get("cup_events", {}):
		if slot not in value.cups:
			return false
	for slot in value.cups:
		var order: Variant = value.cups[slot]
		if slot not in ["0", "1", "2"] or order is not Array or order.size() not in [3, 5, 10]:
			return false
		if slot in value.get("cup_events", {}) and not preload("res://client/game/cup_plan.gd").valid_saved(value.cup_events[slot], order.size()):
			return false
		for id in order:
			if id not in Data.tracks:
				return false
	return true


static func _career(value: Dictionary) -> bool:
	var progress := Book.Progression.new()
	if value.has("progress") and not progress.read(value.progress):
		return false
	value.progress = progress.snapshot()
	if value.history.size() > Book.HISTORY_LIMIT or value.cars.size() > Data.cars.size() or value.tracks.size() > Data.tracks.size():
		return false
	for field in ["cars", "tracks"]:
		var known := Data.cars if field == "cars" else Data.tracks
		for id in value[field]:
			if id not in known:
				return false
	for id in value.styles:
		if id not in Data.cars or not _int_between(value.styles[id], 0, Style.MAX_STYLE):
			return false
		value.styles[id] = int(value.styles[id])
	for field in Book.COUNTERS:
		if not _int_between(value.totals.get(field), 0, 9999999999999):
			return false
		value.totals[field] = int(value.totals[field])
	if value.totals.size() != Book.COUNTERS.size() or value.totals.wins > value.totals.races:
		return false
	var career := Book.new()
	for entry in value.history:
		if entry is not Dictionary or entry.size() != 12 or not _label(entry.get("mode"), 30) or not _label(entry.get("date"), 12):
			return false
		for field in HISTORY_VALUES:
			if not _int_between(entry.get(field), -1 if field == "time_ms" else 0, 2147483647):
				return false
			entry[field] = int(entry[field])
		if not career._entry_valid(entry):
			return false
	var allowed := _courses(value.circuits)
	for section in SECTIONS:
		if value.times.get(section) is not Dictionary:
			return false
		for key in value.times[section]:
			if key not in allowed or not _int_between(value.times[section][key], 1, 2147483647):
				return false
			value.times[section][key] = int(value.times[section][key])
	return true


static func read(p: Node, bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 72 or bytes.size() > MAX_BYTES:
		return {}
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes or not text.begins_with("SDP1\n") or text.substr(69, 1) != "\n":
		return {}
	var payload := text.substr(70)
	if payload.sha256_text() != text.substr(5, 64):
		return {}
	var json := JSON.new()
	if json.parse(payload) != OK or json.data is not Dictionary:
		return {}
	var value: Dictionary = json.data
	if not _label(value.get("name"), 16) or value.get("car") not in Data.cars:
		return {}
	for key in ["settings", "keys", "touch", "times", "styles", "totals", "cups"]:
		if value.get(key) is not Dictionary:
			return {}
	for key in ["cars", "tracks", "history", "circuits"]:
		if value.get(key) is not Array:
			return {}
	if not CrewBook.valid(value.get("crews", [])):
		return {}
	for group in value.get("crews", []):
		for counter in CrewBook.COUNTERS:
			group[counter] = int(group[counter])
	if not _settings(p, value) or not _workshop(value) or not _career(value):
		return {}
	for key in ["favorite_cars", "favorite_tracks"]:
		var list: Variant = value.get(key, [])
		var clean: Array = p.clean_favorites(list, key == "favorite_cars", value.circuits)
		if list is not Array or list.size() != clean.size():
			return {}
		value[key] = clean
	var quick: Variant = value.get("quick", {})
	value.quick = preload("res://client/game/quick_race.gd").read(quick, value.circuits)
	if quick is not Dictionary or (not quick.is_empty() and value.quick.is_empty()):
		return {}
	# Older files have neither section. A present section must be canonical,
	# so a damaged import cannot quietly reset a trip or drop a saved setup.
	var story := RoadTrip.sanitize(value.get("story"))
	var presets := Presets.sanitize(value.get("race_presets"))
	# JSON numbers decode as floats. Compare the small, bounded sanitized
	# sections in that same representation before restoring typed integers.
	var expected: Array = JSON.parse_string(JSON.stringify([story, presets]))
	if value.get("story", expected[0]) != expected[0] or value.get("race_presets", expected[1]) != expected[1]:
		return {}
	value.story = story
	value.race_presets = presets
	return value


static func _replace(p: Node, data: Dictionary, rollback := false) -> bool:
	for key in data.settings:
		p.set(key, data.settings[key])
	p.set_bindings(data.keys, rollback)
	p.touch_layouts = data.touch
	p.pad.buttons = data.pad.duplicate()
	p.pad.trigger_zone = data.trigger_zone
	p.driver_name = data.name
	p.model = data.car
	p.track = data.track
	p.circuits.assign(data.circuits)
	p.favorite_cars.assign(data.favorite_cars)
	p.favorite_tracks.assign(data.favorite_tracks)
	p.quick_race = data.quick
	p.story = data.story
	p.race_presets = data.race_presets
	p.draft = data.draft
	p.certified = data.certified
	p.cup_events.clear()
	for key in data.get("cup_events", {}):
		p.cup_events[int(key)] = data.cup_events[key]
	p.championships.clear()
	for key in data.cups:
		p.championships[int(key)] = data.cups[key]
	var config := ConfigFile.new()
	for field in ["totals", "history", "tracks", "cars", "progress"]:
		config.set_value("career", "models" if field == "cars" else field, data[field])
	p.career.load_from(config)
	p.crews.read(data.get("crews", []))
	p._styles.clear()
	if p._saved.has_section("styles"):
		p._saved.erase_section("styles")
	for id in data.styles:
		p._styles[id] = p.career.wearable(data.styles[id], id)
	# The incoming course list cannot identify a removed Workshop circuit.
	# Replacing a profile must also remove its records if the circuit returns later.
	for section in SECTIONS:
		if p._saved.has_section(section):
			p._saved.erase_section(section)
		for key in data.times[section]:
			p._saved.set_value(section, key, data.times[section][key])
	p.apply_graphics()
	p.changed.emit()
	return p.save()


static func restore(p: Node, bytes: PackedByteArray, backup := PREVIOUS) -> Error:
	var data := read(p, bytes)
	if data.is_empty():
		return ERR_INVALID_DATA
	var old := pack(collect(p))
	var undo := read(p, old)
	if undo.is_empty():
		return ERR_INVALID_DATA
	# Always verify a recoverable copy on disk before replacing live data.
	var temp := backup + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file or not file.store_buffer(old):
		return ERR_FILE_CANT_WRITE
	file.close()
	if FileAccess.get_file_as_bytes(temp) != old or DirAccess.rename_absolute(temp, backup) != OK:
		return ERR_FILE_CANT_WRITE
	var previous_voice: int = p.voice_mode
	if not _replace(p, data):
		p.voice_mode = previous_voice
		_replace(p, undo, true)
		return ERR_FILE_CANT_WRITE
	return OK
