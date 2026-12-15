extends ColorRect
## Owns the modal controls, never the life cycle of a room or a race.
signal resume
signal retry
signal leave
signal options

const UI := preload("res://client/ui/widgets.gd")
const Board := preload("res://client/ui/finish_board.gd")
const Crew := preload("res://client/game/crew.gd")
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


func _ready() -> void:
	theme = UI.STYLE
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	center.add_child(_card)
	_column = UI.column(10)
	_card.add_child(_column)
	resized.connect(_layout)
	GameSession.state_changed.connect(_room_changed)
	hide()


func _layout() -> void:
	var width := 912 if _results else 435
	_card.custom_minimum_size.x = minf(size.x - 40, width)


func _heading(title: String, subtitle: String) -> void:
	_crew = null
	UI.clear(_column)
	_layout()
	_column.add_child(UI.centered(UI.label(title, 36, true)))
	_column.add_child(UI.centered(UI.label(subtitle, 19, false, UI.SUBTLE)))
	show()


func pause(online: bool, circuit: String) -> void:
	_results = false
	_heading("Race menu" if online else "Paused", "The race is still running" if online else circuit)
	if online and GameSession.mode != "classic":
		_crew = UI.column(4)
		_column.add_child(_crew)
		_room_changed()
	var go := UI.button("Resume", resume.emit, "Primary")
	go.name = "Resume"
	_column.add_child(go)
	if not online:
		_column.add_child(UI.button("Restart race", retry.emit))
	_column.add_child(UI.button("Settings", options.emit, "Quiet"))
	_column.add_child(UI.button("Leave room" if online else "Quit race", leave.emit, "Quiet"))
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
			var mask := Crew.effective(GameSession.players, p.id)
			var text := Crew.label(mask) if mask else "Offline"
			line.add_child(UI.label("All controls" if mask == Crew.ALL else text, 16))


func results(frame: Dictionary, me: Dictionary, roster: Dictionary, online: bool, record: bool) -> void:
	_results = true
	var count: int = frame.cars.size()
	var title := "Final standings"
	if me.finish_ms < 0:
		title = "Time’s up!"
	elif record:
		title = "Personal best!"
	elif count > 1 and me.place == 1:
		title = "You won!"
	elif online and count == 1:
		title = "Crew finished!"
	var bumps := "1 bump" if me.hits == 1 else "%d bumps" % me.hits
	var points := "1 drift point" if me.drift == 1 else "%d drift points" % me.drift
	var summary := bumps + "   ·   " + points
	if me.recoveries:
		summary += "   ·   %d %s" % [me.recoveries, "recovery" if me.recoveries == 1 else "recoveries"]
	_heading(title, summary)
	var board := Board.new()
	_column.add_child(board)
	board.display(Board.capture(frame, roster, me.id))
	_actions = UI.row()
	_column.add_child(_actions)
	_exit = UI.button("Leave room" if online else "Race setup", _ask_leave if online else leave.emit, "Quiet")
	_actions.add_child(UI.expand(_exit))
	_rematch = UI.button("Back to room" if online else "Race again", retry.emit, "Primary")
	_rematch.name = "Retry"
	_actions.add_child(UI.expand(_rematch))
	_confirm = UI.row()
	_confirm.hide()
	_column.add_child(_confirm)
	_confirm.add_child(UI.label("Leave this room?", 20, true))
	_stay = UI.button("Stay", stay, "Primary")
	_confirm.add_child(UI.expand(_stay))
	_confirm.add_child(UI.expand(UI.button("Leave", leave.emit, "Quiet")))
	_waiting = UI.centered(UI.label("You’re still in the room. The host can set up the next race.", 17, false, UI.SUBTLE))
	_column.add_child(_waiting)
	_waiting.hide()
	if online:
		_update_host()
	UI.focus(_rematch if _rematch.visible else _exit)


func _ask_leave() -> void:
	# A guest waiting for the host has only one focused action. A held
	# controller button on the finish line must not disconnect their seat.
	_actions.hide()
	_confirm.show()
	_stay.grab_focus()


func stay() -> void:
	if _results and _confirm.visible:
		_confirm.hide()
		_actions.show()
		(_rematch if _rematch.visible else _exit).grab_focus()


func _update_host() -> void:
	if not _results or not visible or not is_instance_valid(_rematch):
		return
	var was_host := _rematch.visible
	_rematch.visible = GameSession.state == "in_room" and GameSession.is_host()
	_waiting.visible = not _rematch.visible
	if not was_host and _rematch.is_visible_in_tree():
		_rematch.grab_focus()
