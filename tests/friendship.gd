extends SceneTree
const Journal := preload("res://client/game/crew_book.gd")
const Archive := preload("res://client/game/archive.gd")
const Claims := preload("res://client/game/claims.gd")
const Recap := preload("res://client/game/friendship.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, note: String) -> void:
	if not ok:
		push_error(note)
		failures += 1


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.crews = Journal.new()
	var book: Journal = profile.crews
	var recap := Recap.new()
	var player := {"name": "A + B", "id": 1, "car": "grt", "paint": 2, "member_names": PackedStringArray(["B", "A"])}
	var other := {"name": "Rival", "id": 2, "car": "oleng", "paint": 1}
	var roster := {1: player, 2: other}
	var a := {"id": 1, "finish_ms": 60000, "place": 1, "distance_m": 1000, "race_ms": 60000, "drift": 157, "hits": 0, "airtime_ms": 6000, "contacts": 0, "recoveries": 0}
	var b := {"id": 2, "finish_ms": -1, "place": 2, "distance_m": 860, "race_ms": 120000, "drift": 20, "hits": 1, "airtime_ms": 350, "contacts": 0, "recoveries": 1, "honks": 33}
	var awards := PackedStringArray()
	for i in 5:
		player.member_names.reverse()
		awards.append_array(profile.log_race("tide", 1, a, player, 2, true, "Shared car"))
		recap.add([a, b], roster, "Tidepool Bay")
	check(book.rows.size() == 1 and book.rows[0].races == 5 and Journal.rating(book.rows[0]) == 100, "stable sorted crew")
	for badge in Journal.AWARDS:
		check(awards.count("Crew  ·  " + badge[0]) == 1, "one-time award")
	var info := recap.current
	check(info.rating == 100 and info.races == 5 and info.damage == 5 * Claims.bill(b), "session totals")
	check(info.awards[2][2] == "60.0 km/h" and info.awards[4][1] == "Rival", "time-weighted average and honks")
	check(Recap.money(21324500) == "Rp 21.324.500", "local currency")
	var panel: Control = load("res://client/ui/friendship_report.gd").new()
	root.add_child(panel)
	panel.populate(info)
	panel.theme = preload("res://client/ui/widgets.gd").STYLE
	await process_frame
	await process_frame
	var minimum := panel.get_combined_minimum_size()
	check(minimum.x <= 870 and minimum.y <= 300, "fits room and podium")
	recap.clear()
	check(recap.current.is_empty(), "no room data retained")
	var recorded := a.duplicate()
	recorded.erase("race_ms")
	var incomplete := b.duplicate()
	incomplete.race_ms = 0
	recap.add([recorded, incomplete], roster, "Tidepool Bay")
	check(recap.current.awards[2][2] == "60.0 km/h", "use recorded finish and ignore untimed distance")
	recap.clear()
	var save := Archive.collect(profile).duplicate(true)
	var data := Archive.read(profile, Archive.pack(save))
	check(not data.is_empty() and data.get("crews", []) == book.rows, "stats archive")
	save.crews[0].wins = 6
	check(Archive.read(profile, Archive.pack(save)).is_empty(), "impossible win count")
	save.erase("crews")
	check(not Archive.read(profile, Archive.pack(save)).is_empty(), "legacy profile")
	for i in 64:
		book.record(["Me", "Seat %d" % i], a, 2)
	check(book.rows.size() == Journal.LIMIT and Journal.valid(book.rows), "bounded journal")
	panel.queue_free()
	await process_frame
	print("Room recap, crew goals, award persistence, export size and profile compatibility · %d failures" % failures)
	quit(int(failures != 0))
