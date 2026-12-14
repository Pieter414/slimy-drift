extends ColorRect
## Owns the modal controls, never the life cycle of a room or a race.
signal resume
signal retry
signal leave
signal options

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
var _card: PanelContainer
var _column: VBoxContainer
var _rematch: Button
var _waiting: Label
var _results := false
var _crew: VBoxContainer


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
	var width := 616 if _results else 435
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
	var title := "Finish line!"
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
	if me.penalty_ms:
		summary += "   ·   +%ds penalty" % roundi(me.penalty_ms / 1000.0)
	_heading(title, summary)
	var ranked: Array = frame.cars.duplicate()
	ranked.sort_custom(func(a, b): return a.place < b.place)
	for s in ranked:
		var player: Dictionary = roster[s.id]
		_standing(player, s, s.id == me.id)
	var actions := UI.row()
	_column.add_child(actions)
	var exit_button := UI.button("Leave room" if online else "Race setup", leave.emit, "Quiet")
	actions.add_child(UI.expand(exit_button))
	_rematch = UI.button("To lobby" if online else "Race again", retry.emit, "Primary")
	_rematch.name = "Retry"
	actions.add_child(UI.expand(_rematch))
	_waiting = UI.centered(UI.label("Waiting for the host to return to the lobby", 17, false, UI.SUBTLE))
	_column.add_child(_waiting)
	_waiting.hide()
	if online:
		_update_host()
	UI.focus(_rematch if _rematch.visible else exit_button)


func _standing(player: Dictionary, s: Dictionary, mine: bool) -> void:
	var bar := PanelContainer.new()
	var fill := UI.HONEY if mine else UI.SOFT
	bar.add_theme_stylebox_override("panel", UI.shape(fill, 12, 0, 7))
	_column.add_child(bar)
	var line := UI.row()
	bar.add_child(line)
	var rank := UI.centered(UI.label(str(int(s.place)), 20, true))
	rank.custom_minimum_size.x = 32
	line.add_child(rank)
	var paint := Panel.new()
	paint.custom_minimum_size = Vector2(21, 21)
	paint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	paint.add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[player.paint], 11, 2))
	line.add_child(paint)
	var driver := UI.label(player.name + ("  ·  You" if mine and player.name != "You" else ""), 19, mine)
	driver.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	driver.clip_text = true
	line.add_child(UI.expand(driver))
	line.add_child(UI.label(Data.format_time(int(s.finish_ms)) + "  ", 19, true))


func _update_host() -> void:
	if not _results or not visible or not is_instance_valid(_rematch):
		return
	_rematch.visible = GameSession.state == "in_room" and GameSession.is_host()
	_waiting.visible = not _rematch.visible
