extends "res://client/ui/room_page.gd"
## A visit keeps at most 50 messages and one unsent text draft in memory.
var _log := UI.column(8)
var _roster := UI.column(6)
var _scroll := ScrollContainer.new()
var _draft := LineEdit.new()
var _send_button: Button
var _people := ScrollContainer.new()
var _toggle: Button
var _members := {}
var _rendered: Array[Dictionary] = []
var _mutes := -1


func _build() -> void:
	name = "RoomChat"
	heading.text = "Room chat"
	close_button.text = "Minimize"
	_toggle = UI.symbol(UI.button("Players", _toggle_roster, "Quiet", 51), "friends")
	_toggle.add_theme_font_size_override("font_size", 18)
	_toggle.size_flags_vertical = SIZE_SHRINK_CENTER
	var bar := close_button.get_parent()
	bar.add_child(_toggle)
	bar.move_child(_toggle, close_button.get_index())
	var panels := UI.row(19)
	panels.custom_minimum_size = Vector2(900, 357)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_log))
	panels.add_child(UI.expand(_scroll))
	_people.follow_focus = true
	_people.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_people.custom_minimum_size.x = 347
	_people.add_child(UI.expand(_roster))
	panels.add_child(_people)
	content.add_child(panels)
	var line := UI.row(10)
	_draft.placeholder_text = "Message everyone in this room"
	_draft.max_length = 140
	_draft.accessibility_name = "Room message"
	_draft.add_theme_font_size_override("font_size", 19)
	_draft.text_submitted.connect(func(_text): _submit())
	line.add_child(UI.expand(_draft))
	_send_button = UI.symbol(UI.button("Send", _submit, "Primary"), "arrow")
	_send_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_send_button)
	content.add_child(line)
	var help := UI.label("Mute hides messages, reactions and voice for you. Hosts can pause someone’s chat for the room.", 16, false, UI.SUBTLE)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(help)
	GameSession.chat_received.connect(_messages)
	GameSession.voice_muted.connect(refresh)
	GameSession.error_received.connect(_notice)


func _toggle_roster() -> void:
	_people.visible = not _people.visible
	_update_toggle()


func _update_toggle() -> void:
	_toggle.text = ("Hide players" if _people.visible else "Players") + "  ·  %d" % GameSession.players.size()


func _notice(message: String) -> void:
	detail.text = message


func _submit() -> void:
	if GameSession.chat(_draft.text):
		_draft.clear()
		_draft.grab_focus()
	elif not _draft.text.is_empty():
		detail.text = "Wait a second between messages. Check your chat permissions."


func refresh() -> void:
	var next := {"host": GameSession.host_id, "mutes": GameSession.voice_mutes}
	for seat in GameSession.players:
		next[seat.id] = [GameSession.voice_labels.get(seat.id, seat.name), seat.get("quiet", false)]
	if next == _members:
		return
	_members = next
	_update_toggle()
	detail.text = "Only people here now can read new messages. Keep private codes safe."
	var previous := get_viewport().gui_get_focus_owner()
	var restore := previous.name if previous and _roster.is_ancestor_of(previous) else &""
	UI.clear(_roster)
	for seat in GameSession.players:
		var id := int(seat.id)
		var own := id == GameSession.player_id
		var quiet: bool = seat.get("quiet", false)
		var row := UI.row(4)
		var name_label := UI.label(GameSession.voice_labels.get(id, seat.name), 17, true)
		name_label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.tooltip_text = name_label.text
		name_label.custom_minimum_size.y = 43
		row.add_child(UI.expand(name_label))
		_roster.add_child(row)
		if own:
			_draft.editable = not quiet
			_send_button.disabled = quiet
			if quiet:
				detail.text = "The host paused your chat. You can still read messages."
			row.add_child(UI.label("Chat paused" if quiet else "You", 16, true, UI.PURPLE))
		else:
			var mute := UI.button("Unmute" if GameSession.muted(id) else "Mute",
					GameSession.toggle_mute.bind(id), "Quiet", 45)
			mute.name = "Mute%d" % id
			mute.add_theme_font_size_override("font_size", 16)
			row.add_child(mute)
			if GameSession.is_host() and id != GameSession.host_id:
				var block := UI.button("Allow" if quiet else "Pause",
					GameSession.quiet.bind(id, not quiet), "Quiet", 45)
				block.name = "Pause%d" % id
				block.add_theme_font_size_override("font_size", 16)
				row.add_child(block)
			elif quiet:
				row.add_child(UI.label("Paused", 16))
	if restore != &"":
		var button := _roster.find_child(restore, true, false) as Button
		if is_instance_valid(button):
			button.grab_focus()
		else:
			_toggle.grab_focus()
	_messages()


func _messages() -> void:
	if _mutes == GameSession.voice_mutes and _rendered == GameSession.chat_log:
		return
	var scroll := _scroll.get_v_scroll_bar()
	var at_end := scroll.value + scroll.page + 15 >= scroll.max_value
	_rendered = GameSession.chat_log.duplicate()
	_mutes = GameSession.voice_mutes
	UI.clear(_log)
	for msg in _rendered:
		if GameSession.muted(msg.id):
			continue
		var own: bool = msg.id == GameSession.player_id
		var bubble := PanelContainer.new()
		bubble.add_theme_stylebox_override("panel", UI.shape(Color("cff9e9") if own else UI.SOFT, 14, 0, 10))
		var line := UI.column(0)
		var author := UI.label("You" if own else msg.name, 16, true, Color("16644e") if own else UI.PURPLE)
		author.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		author.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(author)
		var body := UI.label(msg.text, 19)
		body.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(body)
		bubble.add_child(line)
		var row := UI.row(0)
		bubble.size_flags_stretch_ratio = 3.6
		if own:
			row.add_child(UI.expand(Control.new()))
		row.add_child(UI.expand(bubble))
		if not own:
			row.add_child(UI.expand(Control.new()))
		_log.add_child(row)
	if _log.get_child_count() == 0:
		var prompt := UI.centered(UI.label("Say hi to your grid!", 24, true, UI.PURPLE))
		prompt.custom_minimum_size.y = 297
		_log.add_child(prompt)
	if at_end or (not _rendered.is_empty() and _rendered.back().id == GameSession.player_id):
		_scroll.set_deferred("scroll_vertical", 99999)


func gamepad_default() -> Control:
	return close_button if Profile.handheld or not _draft.editable else _draft


func gamepad_cycle(direction: int) -> void:
	_scroll.scroll_vertical += direction * 230
