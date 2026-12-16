extends "res://client/ui/room_page.gd"
## A point belongs to a seat, so switching captain does not erase results.
signal plan
const CupPlan := preload("res://client/game/cup_plan.gd")
const EventNames := preload("res://client/driving/events.gd")
var _note: Label
var _edit: Button
var _table := UI.column(5)
var _schedule := UI.column(6)
var _scroll := ScrollContainer.new()
var _restart: Button
var _confirm := false


func _build() -> void:
	name = "GrandPrix"
	heading.text = "Grand Prix"
	var layout := UI.row(22)
	content.add_child(layout)
	var left := UI.column(6)
	left.size_flags_stretch_ratio = 1.25
	layout.add_child(UI.expand(left))
	left.add_child(_line("#", "Driver", "Wins", "Points", Color.TRANSPARENT))
	_scroll.custom_minimum_size.y = 365
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_table))
	left.add_child(_scroll)
	var right := UI.column(10)
	layout.add_child(UI.expand(right))
	right.add_child(UI.label("Circuit order", 21, true))
	right.add_child(_schedule)
	_note = UI.label(
		"Choose or vote for a course between rounds. Crew members score the same points.",
		16, false, UI.SUBTLE
	)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_note)
	var footer := UI.row(15)
	var scores := PackedStringArray()
	for n in Rules.POINTS:
		scores.append(str(n))
	var scoring := UI.label("Points by finish  ·  %s    DNF  0" % "   ".join(scores), 17, true, UI.PURPLE)
	footer.add_child(UI.expand(scoring))
	_edit = UI.button("Plan GP", plan.emit, "Quiet", 50)
	footer.add_child(_edit)
	_restart = UI.button("Restart series", _reset, "Quiet", 50)
	_restart.name = "RestartSeries"
	footer.add_child(_restart)
	content.add_child(footer)


func refresh() -> void:
	var cup := GameSession.cup
	var table: Array = cup.standings
	var rounds: int = cup.rounds
	detail.text = "Round %d of %d   ·   Most points wins. Race wins break ties." % [cup.round, rounds]
	if cup.get("team_scores", []).size() == 2:
		detail.text = "Round %d of %d    ·    Mint  %d     Cherry  %d" % [cup.round, rounds, cup.team_scores[0], cup.team_scores[1]]
	if cup.get("bracket", {}):
		heading.text = "Knockout  ·  %d / %d" % [cup.round, rounds]
		detail.text = CupPlan.status(cup)
		_note.text = "Winning your duel advances you. Everyone else stays on the grid as a wildcard."
	else:
		heading.text = "Grand Prix"
		_note.text = "Vote for a circuit between rounds. Crew members score together."
	_edit.visible = GameSession.is_host()
	_restart.visible = GameSession.is_host() and cup.round > 1
	if not _restart.visible:
		_confirm = false
		_restart.text = "Restart series"
	UI.clear(_schedule)
	for i in rounds:
		var current: bool = i == cup.round - 1
		var label := "To be drawn"
		if i < cup.get("schedule", []).size():
			label = Data.route(cup.schedule[i]).name
		if current:
			label = Data.route(GameSession.track_id).name + "   ·   Up next"
		elif i < cup.played.size():
			label = Data.route(cup.played[i]).name
		if cup.get("playlist", []):
			label = label.replace("   ·   Up next", "") + "  /  " + EventNames.title(cup.playlist[i])
		var line := UI.label("%02d     %s" % [i + 1, label], 16 if cup.get("playlist", []) else 18, current, UI.PURPLE if current else UI.INK)
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.tooltip_text = label
		if i >= cup.round:
			line.modulate.a = 0.65
		_schedule.add_child(line)
	UI.clear(_table)
	if table.is_empty():
		_table.add_child(UI.centered(UI.label("The first race sets the standings.", 19, false, UI.SUBTLE)))
		return
	var names := {}
	for score in table:
		names[score.id] = score.name
	names = Crew.distinct_names(names)
	for i in table.size():
		var score: Dictionary = table[i]
		var fill := UI.HONEY if score.id == GameSession.player_id else UI.SOFT
		var label: String = names[score.id]
		if score.id > Crew.MAX_PLAYERS:
			label += "   ·   Bot"
		_table.add_child(_line(str(i + 1), label, str(score.wins), str(score.points), fill))


func _line(rank: String, who: String, wins: String, points: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.shape(color, 11, 0, 7))
	var line := UI.row(8)
	panel.add_child(line)
	for value in [[rank, 34], [who, 0], [wins, 59], [points, 70]]:
		var label := UI.label(value[0], 18, true)
		if value[1] == 0:
			label.clip_text = true
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			label.tooltip_text = label.text
			UI.expand(label)
		else:
			label.custom_minimum_size.x = value[1]
			UI.centered(label)
		line.add_child(label)
	return panel


func _reset() -> void:
	if not _confirm:
		_restart.text = "Confirm reset"
		_restart.theme_type_variation = &"Primary"
		_confirm = true
		return
	GameSession.restart_cup()
	back()


func gamepad_cycle(direction: int) -> void:
	_scroll.scroll_vertical += direction * 245
