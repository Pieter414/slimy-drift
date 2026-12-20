extends ColorRect
## Owns the modal controls, never the life cycle of a room or a race.
signal resume
signal retry
signal leave
signal options
signal play_replay(highlight: bool)
signal save_replay
signal replay_case(at_ms: int, subject: int)

const CupPlan := preload("res://client/game/cup_plan.gd")
const UI := preload("res://client/ui/widgets.gd")
const Ceremony := preload("res://client/ui/ceremony.gd")
const VictoryStage := preload("res://client/ui/victory_stage.gd")
const Preview := preload("res://client/ui/highlight_preview.gd")
const Court := preload("res://client/ui/crash_court.gd")
const Board := preload("res://client/ui/finish_board.gd")
const LabSectors := preload("res://client/ui/lab_sectors.gd")
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")
const Pages := preload("res://client/ui/podium_pages.gd")
var _center := CenterContainer.new()
var _card: PanelContainer
var _column: VBoxContainer
var _rematch: Button
var _waiting: Label
var _results := false
var _crew: VBoxContainer
var _actions: HBoxContainer
var _confirm: HBoxContainer
var _exit: Button
var _stay: Button
var _online := false
var _pages: Array[Control] = []
var _tabs: Array[Button] = []
var _selected := 0
var _tabs_row: HBoxContainer
var _replay: Button
var _highlight: Button
var _save: Button
var _hint: Label
var _status: Label
var _last_focus: Control


func _ready() -> void:
	theme = UI.STYLE
	add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_center.add_child(_card)
	_card.minimum_size_changed.connect(_fit)
	_column = UI.column(10)
	_card.add_child(_column)
	resized.connect(_layout)
	GameSession.state_changed.connect(_room_changed)
	hide()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var available := size.x - safe.x - safe.z
	_card.custom_minimum_size.x = clampf(available, 1060., 1210.) if _results else 435.
	var panel := UI.STYLE.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	if _results:
		panel.set_content_margin_all(18)
	_card.add_theme_stylebox_override("panel", panel)
	_fit()


func _fit() -> void:
	if not is_inside_tree():
		return
	var safe := Profile.safe_insets(self)
	var room := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var required := _card.get_combined_minimum_size()
	if minf(room.x, room.y) <= 0. or minf(required.x, required.y) <= 0.:
		return
	_center.pivot_offset = size * .5
	_center.scale = Vector2.ONE * minf(1., minf(room.x / required.x, room.y / required.y))


func _heading(title: String, subtitle: String) -> void:
	_crew = null
	UI.clear(_column)
	_layout()
	_column.add_child(UI.centered(UI.label(title, 36, true)))
	_column.add_child(UI.centered(UI.label(subtitle, 19, false, UI.SUBTLE)))
	show()


func pause(online: bool, circuit: String, goal := "", trip := false, lab := false) -> void:
	_results = false
	_column.add_theme_constant_override("separation", 10)
	var practice := online and GameSession.phase == "practice"
	if practice:
		_heading("Free drive", "Return to the room to ready up.")
	else:
		_heading("Race menu" if online else "Paused", "The race is still running" if online else circuit)
	if goal:
		_column.add_child(UI.centered(UI.label(goal, 20, true, UI.PURPLE)))
	if online and GameSession.mode != "classic" and GameSession.phase != "practice":
		_crew = UI.column(4)
		_column.add_child(_crew)
		_room_changed()
	var go := UI.symbol(UI.button("Resume", resume.emit, "Primary"), "play")
	go.name = "Resume"
	_column.add_child(go)
	if not online:
		_column.add_child(UI.symbol(UI.button("Restart race", retry.emit), "replay", UI.PAPER))
	_column.add_child(UI.symbol(UI.button("Settings", options.emit, "Quiet"), "settings"))
	var destination := "Back to room" if practice else ("Leave room" if online else "Quit race")
	if lab:
		destination = "Back to Bot Lab"
	_column.add_child(UI.symbol(UI.button("Trip map" if trip else destination, leave.emit, "Quiet"), "map" if trip else "exit"))
	UI.focus(go)


func _room_changed() -> void:
	if _results:
		_update_host()
	elif _crew and visible:
		UI.clear(_crew)
		for p in GameSession.players:
			if p.team != GameSession.team_id():
				continue
			var line := UI.row(8)
			_crew.add_child(line)
			var me: bool = p.id == GameSession.player_id
			var name_tag := UI.label("You" if me else p.name, 16, true, UI.PURPLE)
			name_tag.clip_text = true
			name_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			line.add_child(UI.expand(name_tag))
			line.add_child(UI.label(_seat_role(p), 16))


func _seat_role(seat: Dictionary) -> String:
	if not seat.online:
		return "Offline"
	if Crew.guided(GameSession.mode):
		if GameSession.role(seat.id) == "Messenger":
			return "Messenger · relay calls"
		return "Blind driver · all controls" if seat.id == GameSession.blind_driver() else "Navigator · call turns"
	if GameSession.options.get("event") == "relay":
		return "Driving now" if seat.id == GameSession.relay_driver() else "Waiting for baton"
	if GameSession.options.get("event") == "double":
		return Crew.axle_label(Crew.axle_mask(GameSession.players, seat.id))
	var mask := Crew.effective(GameSession.players, seat.id)
	return "All controls" if mask == Crew.ALL else Crew.label(mask)


func results(
	frame: Dictionary, me: Dictionary, roster: Dictionary, online: bool, record: bool,
	extras: Dictionary = {}
) -> void:
	_results = true
	_online = online
	_crew = null
	_last_focus = null
	_selected = 0
	_pages.clear()
	_tabs.clear()
	UI.clear(_column)
	_column.add_theme_constant_override("separation", 8)
	_layout()
	show()
	var cup: Dictionary = extras.get("cup", {})
	var gp := int(cup.get("rounds", 1)) > 1
	var final: bool = gp and cup.round >= cup.rounds
	var observer: bool = me.id == 0
	var count: int = frame.cars.size()
	var title := "Final standings"
	if observer or extras.get("split", false):
		title = "Race complete!"
	elif me.finish_ms < 0:
		title = "Eliminated!" if extras.get("sudden_death", false) else "Time’s up!"
	elif record:
		title = "Personal best!"
	elif count > 1 and me.place == 1:
		title = "You won!"
	elif online and count == 1:
		title = "Crew finished!"
	var rows := Board.capture(frame, roster, 0 if extras.get("split", false) else me.id)
	if extras.has("lab"):
		if extras.has("previous_ms"):
			title = "Second race complete!"
		for car in frame.cars:
			var row: Dictionary = rows[car.place - 1]
			row.stat_name = "Resets"
			row.stat = str(car.recoveries)
			row.start_place = car._start_place
			row.crossings = extras.crossings[car.id]
			if extras.has("previous_ms"):
				row.previous_ms = extras.previous_ms[car.id]
	if extras.get("outcome", ""):
		title = extras.outcome
	elif extras.get("event", "") in ["arena", "potato", "lava"] and me.finish_ms < 0 and not observer:
		title = "Eliminated!"
	var story: Dictionary = extras.get("story", {})
	var passed: bool = story.get("passed", false)
	if story:
		title = "Stop complete!" if passed else "Goal missed"
	elif extras.has("story") and (not gp or final):
		title = "Couldn’t verify trip result"
	_results_header(title, me, rows, observer or extras.get("split", false))
	_tabs_row = UI.row(10)
	_column.add_child(_tabs_row)
	if story:
		_add_page("Road Trip", preload("res://client/ui/trip_report.gd").new(story))
	var finishers := rows.filter(func(row): return row.time_ms > 0)
	var overview := UI.row(16)
	overview.name = "Overview"
	var board := Board.new()
	board.display(rows)
	if extras.has("lab"):
		board.add_child(LabSectors.new(rows))
	overview.add_child(UI.expand(board))
	_show_winner(overview, finishers, extras, record)
	_add_page("Standings", overview)
	var awards: Array = extras.get("awards", [])
	if not awards.is_empty():
		_add_page("Awards   %d" % awards.size(), Pages.awards(awards))
	if gp:
		var seat: int = GameSession.player_id if online else me.id
		_add_page("Grand Prix   %d/%d" % [cup.round, cup.rounds], Pages.cup(cup, seat))
	var unlocked: PackedStringArray = extras.get("unlocked", PackedStringArray())
	if not unlocked.is_empty():
		_add_page("Unlocked   %d" % unlocked.size(), Pages.unlocks(unlocked))
	if extras.has("claims"):
		var podium := Ceremony.new()
		podium.populate(extras.claims, me.id, finishers)
		_add_page("Podium & bill", podium)
	if extras.get("report", {}):
		var report := preload("res://client/ui/friendship_report.gd").new()
		report.populate(extras.report)
		_add_page("Friendship", report)
	if online and not GameSession.court.is_empty() and extras.has("case_available"):
		var court := Court.new()
		court.setup(roster, extras.case_available)
		court.replay_case.connect(func(at_ms: int, subject: int):
			_last_focus = court._watch
			replay_case.emit(at_ms, subject)
		)
		_add_page("Crash Court", court)
	_tabs_row.visible = _pages.size() > 1
	if _tabs_row.get_child_count() >= 6:
		_tabs_row.add_theme_constant_override("separation", 6)
		for tab in _tabs_row.get_children():
			tab.add_theme_font_size_override("font_size", 16)
			if _tabs_row.get_child_count() >= 7:
				tab.text = tab.text.replace("Grand Prix", "GP").replace("Podium & bill", "Podium").replace("Crash Court", "Court")
				tab.add_theme_font_size_override("font_size", 15)
	# A stable footer keeps replay and rematch exactly under the same fingers.
	var height := 340.
	for page in _pages:
		height = maxf(height, page.get_combined_minimum_size().y)
	for page in _pages:
		page.custom_minimum_size.y = height
	_select(0)
	_footer(extras, gp, final, int(me.finish_ms))
	_actions = UI.row()
	_column.add_child(_actions)
	var exit_title := "Leave room" if online else "Race setup"
	if extras.has("story"):
		exit_title = "Race again" if passed else "Trip map"
	var exit_action := _ask_leave if online else (retry.emit if passed else leave.emit)
	_exit = UI.button(exit_title, exit_action, "Quiet")
	_actions.add_child(UI.expand(_exit))
	_replay = UI.button("Watch partial" if extras.get("partial", false) else "Watch replay", _watch.bind(false), "Quiet")
	_replay.name = "PlayReplay"
	_replay.visible = extras.get("replay", false)
	_actions.add_child(UI.expand(_replay))
	_save = UI.button("Save replay", save_replay.emit, "Quiet")
	_save.name = "SaveReplay"
	_save.visible = _replay.visible
	_actions.add_child(UI.expand(_save))
	if extras.get("trial", false):
		_exit.text = "Workshop"
	elif extras.has("lab"):
		_exit.text = "Bot Lab"
		if extras.has("swap_lanes"):
			var swap := UI.button("Swap & race", extras.swap_lanes)
			swap.name = "SwapLanes"
			swap.tooltip_text = "Swap starting lanes and compare both runs."
			_actions.add_child(UI.expand(UI.symbol(swap, "replay", UI.PAPER)))
	var again := "Race again"
	if gp:
		again = "New series" if final else "Next race"
	if story:
		again = "Continue" if passed else "Retry"
	_rematch = UI.button("Back to room" if online else again, leave.emit if passed else retry.emit, "Primary")
	_rematch.name = "Continue" if passed else "Retry"
	_rematch.size_flags_stretch_ratio = 1.3
	UI.symbol(_rematch, "arrow" if passed else "flag")
	_actions.add_child(UI.expand(_rematch))
	UI.symbol(_replay, "replay")
	UI.symbol(_save, "save")
	UI.symbol(_exit, "exit" if online else ("replay" if passed else "back"))
	_confirm = UI.row()
	_confirm.hide()
	_column.add_child(_confirm)
	_confirm.add_child(UI.label("Leave this room?", 20, true))
	_stay = UI.button("Stay", stay, "Primary")
	_confirm.add_child(UI.expand(_stay))
	_confirm.add_child(UI.expand(UI.button("Leave", leave.emit, "Quiet")))
	restore()


func _show_winner(overview: HBoxContainer, finishers: Array, extras: Dictionary, record: bool) -> void:
	var podium := UI.column(8)
	podium.custom_minimum_size.x = 268
	overview.add_child(podium)
	var winner := VictoryStage.new()
	winner.name = "Winner"
	winner.compact = true
	winner.celebrating = not finishers.is_empty() and finishers.front().mine
	winner.title = "PERSONAL BEST" if record and winner.celebrating else "FIRST PLACE"
	if extras.has("previous_ms"):
		winner.title = "RACE 2 WINNER"
	winner.rows = finishers.slice(0, 1)
	winner.custom_minimum_size.y = 242
	winner.size_flags_vertical = SIZE_EXPAND_FILL
	podium.add_child(winner)
	_highlight = UI.button("Highlights", _watch.bind(true), "", 78)
	_highlight.name = "PlayHighlight"
	_highlight.accessibility_name = "Watch race highlights"
	_highlight.visible = extras.get("highlight", false)
	podium.add_child(_highlight)
	if _highlight.visible and extras.get("tape") and extras.get("highlights"):
		_highlight.text = ""
		var preview := Preview.new()
		_highlight.add_child(preview)
		preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		preview.offset_left = 3.
		preview.offset_right = -3.
		preview.offset_top = 3.
		preview.offset_bottom = -3.
		preview.populate(extras.tape, extras.highlights)


func _results_header(title: String, me: Dictionary, rows: Array[Dictionary], neutral: bool) -> void:
	var summary := ""
	if neutral:
		summary = "No finishers"
		if not rows.is_empty() and rows.front().has("previous_ms"):
			summary = LabSectors.combined_result(rows)
		elif not rows.is_empty() and rows.front().time_ms > 0:
			summary = "Winner   ·   " + rows.front().name
	else:
		var bumps := "1 bump" if me.hits == 1 else "%d bumps" % me.hits
		var points := "1 drift point" if me.drift == 1 else "%d drift points" % me.drift
		summary = bumps + "   ·   " + points
		if me.recoveries:
			summary += "   ·   %d %s" % [me.recoveries, "recovery" if me.recoveries == 1 else "recoveries"]
	if neutral and _online and GameSession.prediction.get("settled", false):
		summary += "   ·   Prediction  %d pts" % GameSession.prediction.points
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 15, 0, 12))
	_column.add_child(bar)
	var heading := UI.row(13)
	bar.add_child(heading)
	var badge := TextureRect.new()
	badge.texture = UI.icon("trophy" if me.finish_ms > 0 and me.place == 1 else "flag")
	badge.custom_minimum_size.x = 35
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.modulate = UI.HONEY
	heading.add_child(badge)
	var headline := UI.label(title, 29, true, UI.PAPER)
	headline.name = "Headline"
	heading.add_child(headline)
	var details := UI.label(summary, 17, true, UI.MINT)
	details.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	details.tooltip_text = summary
	heading.add_child(UI.expand(details))


func _add_page(title: String, page: Control) -> void:
	var tab := UI.button(title, _select.bind(_pages.size()), "Quiet", 46)
	tab.name = page.name + "Tab"
	tab.add_theme_font_size_override("font_size", 18)
	_tabs_row.add_child(UI.expand(tab))
	_tabs.append(tab)
	_column.add_child(page)
	_pages.append(page)


func _select(index: int) -> void:
	_selected = index
	for i in _pages.size():
		_pages[i].visible = i == index
		_tabs[i].theme_type_variation = &"" if i == index else &"Quiet"


func _footer(extras: Dictionary, gp: bool, final: bool, finish_ms: int) -> void:
	var foot := UI.row()
	_column.add_child(foot)
	var xp: Dictionary = extras.get("xp", {})
	if xp.get("after", 0) > xp.get("before", 0):
		foot.add_child(Pages.Experience.new(xp))
	_hint = UI.label("", 16, true, UI.PURPLE)
	_hint.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	if extras.has("lab"):
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var hints := PackedStringArray()
	if extras.has("lab"):
		hints.append(extras.lab)
	elif not extras.get("story", {}).get("saved", true):
		hints.append("Couldn’t save progress to this device. Check free space before quitting.")
	elif extras.get("trial", false):
		hints.append("Lap verified! Return to Workshop to share." if finish_ms > 0 else "Finish one lap to share this layout.")
	elif extras.has("ghost"):
		hints.append(_comparison(extras.ghost, finish_ms))
	elif gp and extras.cup.get("bracket", {}):
		hints.append(CupPlan.status(extras.cup))
	elif gp and extras.cup.get("team_scores", []).size() == 2:
		var scores: Array = extras.cup.team_scores
		var top := "Tie" if scores[0] == scores[1] else ("Mint" if scores[0] > scores[1] else "Cherry")
		hints.append(("GP winner  " if final else "GP leader  ") + top + "   ·   Mint %d   Cherry %d" % [scores[0], scores[1]])
	elif gp and final:
		var table: Array = extras.cup.standings
		if not table.is_empty() and table[0].points > 0:
			var winners := PackedStringArray()
			for score in table:
				if score.points == table[0].points and score.wins == table[0].wins:
					winners.append(score.name)
			hints.append("Grand Prix won by   " + " + ".join(winners))
		else:
			hints.append("Grand Prix complete")
	elif gp and not extras.get("next_course", "").is_empty():
		hints.append("Up next   ·   " + extras.next_course)
	elif extras.get("sudden_death", false):
		hints.append("Sudden Death   ·   DNF includes eliminations")
	if extras.get("partial", false):
		hints.append("Replay starts mid-race")
	_hint.text = "    ·    ".join(hints)
	_hint.tooltip_text = _hint.text
	_hint.visible = not _hint.text.is_empty()
	foot.add_child(UI.expand(_hint))
	_status = UI.label("", 16, true, UI.PURPLE)
	_status.accessibility_live = AccessibilityServer.LIVE_POLITE
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.hide()
	foot.add_child(UI.expand(_status))
	_waiting = UI.label("The host can start the next race.", 16, false, UI.SUBTLE)
	_waiting.hide()
	foot.add_child(_waiting)


func _comparison(ghost: Dictionary, finish_ms: int) -> String:
	var target := int(ghost.time)
	var outcome := "You did not finish"
	if finish_ms > 0:
		var difference := absf(finish_ms - target) / 1000.0
		if finish_ms == target:
			outcome = "Dead heat!"
		elif finish_ms < target:
			outcome = "You won by %.3f s" % difference
		else:
			outcome = "Ghost won by %.3f s" % difference
	return "Ghost   ·   %s    %s    ·    %s" % [ghost.name, Data.format_time(target), outcome]


func set_save_status(message: String, success: bool) -> void:
	if not _results:
		return
	_save.text = "Saved" if success else "Save replay"
	_save.disabled = success
	_status.text = message
	_status.tooltip_text = message
	_status.add_theme_color_override("font_color", UI.PURPLE if success else Color("ae2747"))
	_status.visible = not message.is_empty()
	if success and _save.has_focus():
		_replay.grab_focus()


func _watch(highlight: bool) -> void:
	_last_focus = _highlight if highlight else _replay
	play_replay.emit(highlight)


func restore() -> void:
	show()
	_update_host()
	if is_instance_valid(_last_focus) and _last_focus.is_visible_in_tree():
		_last_focus.grab_focus()
	else:
		UI.focus(gamepad_default())


func gamepad_cycle(direction: int) -> void:
	if _results and not _confirm.visible and _pages.size() > 1:
		_select(posmod(_selected + direction, _pages.size()))
		_tabs[_selected].grab_focus()


func gamepad_default() -> Control:
	if not _results:
		return _column.get_node_or_null("Resume")
	if _confirm.visible:
		return _stay
	if _rematch.visible:
		return _rematch
	return _replay if _replay.visible else _exit


func _ask_leave() -> void:
	# A guest waiting for the host has only one focused action. A held
	# controller button on the finish line must not disconnect their seat.
	_actions.hide()
	_tabs_row.hide()
	_confirm.show()
	_highlight.disabled = true
	_stay.grab_focus()


func stay() -> void:
	if _results and _confirm.visible:
		_confirm.hide()
		_highlight.disabled = false
		_actions.show()
		_tabs_row.visible = _pages.size() > 1
		gamepad_default().grab_focus()
	elif _results and _selected != 0:
		_select(0)
		_tabs[0].grab_focus()


func _update_host() -> void:
	if not _results or not _online or not visible or not is_instance_valid(_rematch):
		return
	var was_host := _rematch.visible
	_rematch.visible = GameSession.state == "in_room" and GameSession.is_host()
	_waiting.visible = not _rematch.visible
	_waiting.text = "Reconnecting to your room…" if GameSession.state == "reconnecting" else "In room   ·   Waiting for the host"
	if was_host != _rematch.visible and not _confirm.visible:
		gamepad_default().grab_focus()
