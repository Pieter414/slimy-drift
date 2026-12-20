extends SceneTree
## Every event, modifier and settings widget gets a readable preview. Opening
## help is safe in a read-only room and cannot hand focus to the setup below.
const Guide := preload("res://client/ui/field_guide.gd")
const Book := preload("res://client/help/handbook.gd")
const Rules := preload("res://client/game/rules.gd")
const Events := preload("res://client/driving/events.gd")
const Picker := preload("res://client/ui/event_picker.gd")
const Options := preload("res://client/ui/rule_picker.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.tutorial_seen = true
	root.size = Vector2i(1152, 720)
	root.content_scale_size = Vector2i(1152, 720)
	var items := Book.all()
	var seen := {}
	for e in items:
		check(not seen.has(e.key) and not e.tip.is_empty() and not e.brief.is_empty(), e.key)
		seen[e.key] = true
	for event in Events.IDS:
		check(seen.has("event/" + event), "missing event " + event)
	for topic in ["road_trip", "story_stars", "race_presets", "preset_codes", "bot_lab", "lab_watch", "lab_inputs", "lab_lanes"]:
		check(seen.has(topic), "missing feature " + topic)
	for id in Book.Data.cars:
		check(seen.has("car/" + id), "missing vehicle " + id)
	for id in Book.Data.tracks:
		check(seen.has("track/" + id), "missing circuit " + id)
	var flags := 0
	for i in Rules.TITLES.size():
		check(seen.has("rule/%d" % i), "missing rule")
		flags |= Rules.flag(i)
	check(flags == Rules.MODIFIER_MASK and not (flags & Rules.DAMAGE_MASK), "preserve legacy damage flags")
	var source := Control.new()
	root.add_child(source)
	Guide.open(source, "event/chained")
	var guide: Guide = get_first_node_in_group(Guide.GROUP)
	check(guide._heading.text == "Chained Together", "guide opens on the current rule")
	guide._filter("mud")
	check(not guide._matches.is_empty(), "search all sections by effects")
	guide._filter("mechanic gear")
	check(not guide._matches.is_empty() and guide._entries[guide._current].tip.to_lower().contains("gear"), "search across title and text")
	guide._filter("xyzzy456")
	check(guide.gamepad_default() == guide._search, "empty result")
	guide._filter("")
	for section in guide._sections:
		guide._section = section
		guide._filter("")
		for i in guide._matches:
			guide._show(i)
			await process_frame
			await process_frame
			var card := guide.get_child(0).get_child(0)
			check(card.size.x <= 1152 and card.size.y <= 720, "field guide %s overflow" % items[i].key)
			check(guide._advice.get_line_count() <= 6, "long entry " + items[i].key)
			guide._preview._process(0.4)
	guide._filter("angkot")
	check(not guide._matches.is_empty(), "find cars by type")
	guide._section = "Cars"
	guide._filter("")
	guide._show(items.find_custom(func(e): return e.key == "car/oleng"))
	guide._toggle_preview()
	check(not guide._preview._collection._turntable.is_processing(), "pause turntable")
	guide._section = "Circuits"
	guide._filter("")
	guide._show(items.find_custom(func(e): return e.key == "track/bolivia"))
	check(not guide._preview._collection.is_processing(), "keep pause while changing topics")
	guide._toggle_preview()
	check(guide._preview._collection._ramps.size() == 7, "accurate jump locations on guide map")
	source.hide()
	check(not has_group(Guide.GROUP), "dismiss when underlying page hides")
	source.queue_free()
	var chooser := Picker.new()
	chooser.editable = false
	root.add_child(chooser)
	for i in Events.IDS.size():
		chooser._select(i)
		await process_frame
		await process_frame
		check(chooser._cards[i].visible and chooser._apply.disabled and not chooser._apply.visible, "read-only guest preview")
		check(chooser.get_child(0).size.x <= 1152 and chooser.get_child(0).size.y <= 720, "event chooser overflow " + chooser.current)
	chooser.queue_free()
	var picker := Options.new()
	root.add_child(picker)
	picker.open(Rules.DEFAULT, false)
	for i in Rules.TITLES.size():
		picker._show_page(i / 8)
		var button := picker.find_child("Explain%d" % i, true, false) as Button
		check(button != null and button.is_visible_in_tree() and not button.disabled, "explain locked modifiers")
		button.pressed.emit()
		guide = get_first_node_in_group(Guide.GROUP)
		check(guide._heading.text == Rules.TITLES[i], "correct help linked")
		guide.back()
		check(picker._draft.mods == 0, "preview must not select")
		await process_frame
	picker.queue_free()
	var settings: Control = load("res://client/ui/settings.tscn").instantiate()
	root.add_child(settings)
	var count := 0
	for i in settings.TABS.size():
		settings._select(i)
		for b in settings.find_children("Info_*", "Button", true, false):
			var key := str(b.name).trim_prefix("Info_")
			check(seen.has("setting/" + key), "setting lacks guidance " + key)
			count += 1
	check(count >= 30, "explain every setting")
	profile.mobile_control = settings.TouchLayout.Mode.GYRO
	settings._select(3)
	await process_frame
	await process_frame
	var positions := settings.find_child("Info_positions", true, false) as Button
	var tilt := settings.find_child("Info_gyro_lock", true, false) as Button
	check(positions.find_valid_focus_neighbor(SIDE_BOTTOM) == tilt, "D-pad reaches full turn help")
	tilt.pressed.emit()
	guide = get_first_node_in_group(Guide.GROUP)
	check(guide._heading.text == "Full turn", "tilt sensitivity guide")
	guide.back()
	settings.queue_free()
	await process_frame
	print("Field guide: %d topics, %d controls, %d failures" % [items.size(), count, failures])
	quit(1 if failures else 0)
