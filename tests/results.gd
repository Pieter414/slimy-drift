extends SceneTree
## Guest, spectator and host results use a single snapshot, including after
## a replay. Exercise every optional page and the largest possible tables.
const Data := preload("res://client/game/catalog.gd")
const Claims := preload("res://client/game/claims.gd")
const Career := preload("res://client/game/career.gd")
var _fail := false
var _panel
var _session
var _plays := []
var _saves := 0
var _leaves := 0


func _initialize() -> void:
	create_timer(10).timeout.connect(func(): quit(1))
	_go.call_deferred()


func _go() -> void:
	_session = root.get_node("GameSession")
	_session.set_process(false)
	_session.state = "in_room"
	_session.player_id = 2
	_session.host_id = 1
	_panel = load("res://client/ui/race_panel.gd").new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_panel)
	_panel.play_replay.connect(_plays.append)
	_panel.save_replay.connect(func(): _saves += 1)
	_panel.leave.connect(func(): _leaves += 1)
	var race := _fixture()
	var frame: Dictionary = race.frame
	var roster: Dictionary = race.roster
	var extras: Dictionary = race.extras
	var observer := {"id": 0, "finish_ms": -1, "place": 0}
	_panel.results(frame, observer, roster, true, false, extras)
	await _fits("spectator partial")
	_check(_panel._column.get_node("Overview/Standings").get_child_count() == 11, "Full standings")
	_check(_panel._waiting.visible and not _panel._rematch.visible and _panel._replay.visible, "Guest actions")
	_check(_panel._pages.size() == 4 and _panel._replay.text.contains("partial"), "All tabs and partial warning")
	_check(_panel.gamepad_default() == _panel._replay, "Guest controller selects replay before exit")
	_panel._replay.pressed.emit()
	_panel.hide()
	_session.host_id = 2
	_session.state_changed.emit()
	_panel.restore()
	await process_frame
	_check(_panel._rematch.visible and not _panel._waiting.visible and _panel._replay.has_focus(),
		"Restore replay focus and recognize new host")
	_panel._highlight.pressed.emit()
	_check(_plays == [false, true], "Full replay and highlight are different actions")
	_panel.hide()
	_panel.restore()
	_panel._save.pressed.emit()
	_check(_saves == 1, "Save command")
	_panel.set_save_status("Storage unavailable. Try again.", false)
	_check(not _panel._save.disabled and _panel._status.visible, "Failed save can retry")
	_panel._save.pressed.emit()
	_panel.set_save_status("Replay saved", true)
	_check(_saves == 2 and _panel._save.disabled, "Successful save feedback")
	for i in range(1, _panel._pages.size()):
		_panel.gamepad_cycle(1)
		_check(_panel._selected == i and _panel._pages[i].visible, "Next page")
		await _fits(_panel._pages[i].name)
	_panel._exit.pressed.emit()
	_panel.gamepad_cycle(1)
	_check(_panel._confirm.visible and _panel._selected == 3 and _panel.gamepad_default() == _panel._stay,
		"Confirm leave guards shoulder buttons and focus")
	_panel.stay()
	_panel.stay()
	_check(_leaves == 0 and _panel._actions.visible and _panel._selected == 0, "Cancel leave and back to board")
	_session.state = "reconnecting"
	_session.state_changed.emit()
	_check(not _panel._rematch.visible and _panel._waiting.visible, "Hide rematch while reconnecting")
	var mine: Dictionary = frame.cars.back()
	extras.partial = false
	extras.next_course = "Sakura Ridge"
	_panel.results(frame, mine, roster, false, false, extras)
	await _fits("offline Grand Prix")
	_check(_panel.find_child("Headline", true, false).text == "Eliminated!" and _panel._rematch.text == "Next race",
		"Sudden Death and next round")
	_check(_panel._hint.text.contains("Sakura Ridge"), "Show next circuit")
	extras.cup.round = extras.cup.rounds
	extras.split = true
	var history := {}
	frame.cars[0].impacts = [0, 0, 4]
	Claims.compile(frame.cars, roster, history)
	extras.claims = Claims.compile(frame.cars, roster, history)
	_check(extras.claims[0].most == 8 and extras.claims[0].contacts == 4, "Rematch rivalry")
	var duplicate_names := roster.duplicate(true)
	duplicate_names[3].name = roster[2].name
	duplicate_names[4].name = roster[1].name
	var next := Claims.compile(frame.cars, duplicate_names, history)
	_check(next[0].most == 12 and next[0].rival != roster[2].name and next[0].rival == next[1].name,
		"New duplicate names change the labels without clearing contacts")
	_panel.results(frame, mine, roster, false, false, extras)
	await _fits("split final")
	_panel._select(4)
	await _fits("podium and receipt")
	_panel._select(0)
	_check(_panel._rematch.text == "New series" and _panel.find_child("Headline", true, false).text == "Race complete!",
		"End of local series")
	var challenge := {"ghost": {"name": "Jelly", "time": 132990}}
	_panel.results(frame, frame.cars[0], roster, false, false, challenge)
	_check(_panel._hint.text.contains("Jelly") and _panel._hint.text.contains("2:12.990")
		and _panel._hint.text.contains("You won by 0.901 s"), "Ghost race winning margin")
	_panel.results(frame, frame.cars[1], roster, false, false, challenge)
	_check(_panel._hint.text.contains("Ghost won by 1.641 s"), "Ghost race losing margin")
	_check(_panel._comparison(challenge.ghost, 132990).contains("Dead heat")
		and _panel._comparison(challenge.ghost, -1).contains("did not finish"), "Ghost draw and DNF")
	_panel.results(frame, frame.cars[0], roster, false, true)
	await _fits("classic")
	_check(_panel._pages.size() == 1 and not _panel._replay.visible and _panel.gamepad_default().name == "Retry",
		"Classic result needs no extras")
	_panel.pause(false, "Test")
	_check(_panel.gamepad_default().name == "Resume", "Pause focus")
	_panel.queue_free()
	await process_frame
	if not _fail:
		print("Race results, spectator replay, awards, series, unlocks, gamepad and host migration passed")
	quit(1 if _fail else 0)


func _fixture() -> Dictionary:
	var players := {}
	var frame := {"phase": "results", "cars": []}
	var table := []
	for i in 29:
		var who := "Driver %d" % (i + 1)
		table.append({"id": i+1, "name": who, "points": maxi(0, 83 - i*4), "wins": maxi(0, 2-i)})
		if i < 10:
			players[i + 1] = {"id": i+1, "name": who, "car": Data.cars.keys()[i], "paint": i%9}
			frame.cars.append({"id": i+1, "place": i+1, "hits": 15-i, "drift": 3180-i*219,
				"recoveries": i, "finish_ms": (132089+i*2542) if i < 9 else -1})
	var awards := []
	for i in 7:
		awards.append({"name": players[i+1].name, "title":"Top drifter", "detail":"1,200 drift points"})
	var titles := PackedStringArray()
	for reward in Career.REWARDS:
		titles.append(reward.title)
	var extras := {
		"awards": awards, "cup": {"round": 4, "rounds": 5, "standings": table},
		"unlocked": titles, "sudden_death": true, "partial": true, "replay": true, "highlight": true,
	}
	return {"frame": frame, "roster": players, "extras": extras}


func _fits(title: String) -> void:
	await process_frame
	await process_frame
	_check(_panel.get_global_rect().encloses(_panel._card.get_global_rect()),
		"%s card %s exceeds %s" % [title, _panel._card.size, _panel.size])


func _check(condition: bool, issue: String) -> void:
	if not condition:
		push_error(issue)
		_fail = true
