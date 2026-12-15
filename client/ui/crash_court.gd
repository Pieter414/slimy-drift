extends VBoxContainer
## One ballot per racing seat. Watching or voting cannot change race results.
signal replay_case(at_ms: int, subject: int)
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const OPTIONS := ["left", "right", "neither"]
var _choices: Array[Button] = []
var _names := ["", "", "Racing incident"]
var _counts: Array[Label] = []
var _status := UI.centered(UI.label("", 17, false, UI.SUBTLE))
var _watch: Button
var _seat: Button
var _index := 0
var _voters: Array[Node]


func setup(roster: Dictionary, replayable: bool) -> void:
	name = "CrashCourt"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 10)
	var incident: Dictionary = GameSession.court
	var names := Crew.display_names(roster.values())
	_names[0] = names[incident.left]
	_names[1] = names[incident.right]
	var row := UI.row(15)
	row.add_child(UI.expand(UI.label("Who caused the crash?", 25, true)))
	_voters = GameSession.local_voters()
	if _voters.size() > 1:
		_seat = UI.button("P1  ›", _cycle, "Quiet", 49)
		_seat.tooltip_text = "Switch local voter"
		_seat.add_theme_font_size_override("font_size", 18)
		row.add_child(_seat)
	_watch = UI.button("Replay    " + Data.format_time(incident.at_ms), _replay, "Primary", 49)
	_watch.disabled = not replayable
	_watch.add_theme_font_size_override("font_size", 18)
	row.add_child(_watch)
	add_child(row)
	var suspects := UI.row(12)
	for i in OPTIONS.size():
		var stack := UI.column(2)
		var button := UI.button(_names[i], _vote.bind(i), "Quiet", 58)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = _names[i]
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.add_theme_font_size_override("font_size", 20)
		stack.add_child(button)
		_choices.append(button)
		_counts.append(UI.centered(UI.label("", 18, true, UI.PURPLE)))
		stack.add_child(_counts[i])
		suspects.add_child(UI.expand(stack))
	add_child(suspects)
	add_child(_status)
	for peer in _voters:
		peer.verdict_changed.connect(_refresh)
		peer.state_changed.connect(_refresh)
	_refresh()


func _replay() -> void:
	if GameSession.court:
		replay_case.emit(GameSession.court.at_ms, GameSession.court.left)


func _cycle() -> void:
	_index = (_index + 1) % _voters.size()
	_seat.text = "P%d  ›" % (_index + 1)
	_refresh()


func _voter() -> Node:
	var peer := _voters[_index]
	if (is_instance_valid(peer) and peer.player_id > 0 and peer.state == "in_room"
		and peer.phase == "results" and peer.room_code == GameSession.room_code
		and not peer.court.is_empty() and peer.court.at_ms == GameSession.court.get("at_ms")):
		return peer
	return null


func _vote(index: int) -> void:
	var peer := _voter()
	if peer:
		peer.judge(OPTIONS[index])


func _refresh() -> void:
	var incident: Dictionary = GameSession.court
	if incident.is_empty() or GameSession.player_id < 1:
		return
	var peer := _voter()
	var cast: bool = peer != null and bool(int(incident.voted) & (1 << (peer.player_id - 1)))
	var total := 0
	for i in _choices.size():
		var n := int(incident.votes[i])
		var focused := _choices[i].has_focus()
		_choices[i].disabled = cast or not peer or peer.spectating
		if focused and _choices[i].disabled:
			if _seat:
				_seat.grab_focus()
			elif not _watch.disabled:
				_watch.grab_focus()
		_counts[i].text = "%d vote%s" % [n, "" if n == 1 else "s"]
		total += n
	var status := "Vote once. No penalties."
	if not peer:
		status = "Waiting for this driver to reconnect."
	elif peer.spectating:
		status = "Spectators can watch."
	elif cast:
		status = "Vote counted."
	if _seat:
		status = "P%d   ·   %s" % [_index + 1, status]
	_status.text = status + ("   ·   %d vote%s so far" % [total, "" if total == 1 else "s"] if total else "   ·   Just for fun")
