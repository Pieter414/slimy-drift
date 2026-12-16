extends "res://client/ui/room_page.gd"
## A client remembers the most recent 50 lines just for this visit.
var _log := UI.column(8)
var _roster := UI.column(6)
var _scroll := ScrollContainer.new()
var _draft := LineEdit.new()
var _send_button: Button


func _build() -> void:
	name = "RoomChat"
	heading.text = "Room chat"
	close_button.text = "Back"
	var panels := UI.row(22)
	panels.custom_minimum_size = Vector2(900, 348)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(UI.expand(_log))
	panels.add_child(UI.expand(_scroll))
	var people := ScrollContainer.new()
	people.follow_focus = true
	people.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	people.custom_minimum_size.x = 342
	people.add_child(UI.expand(_roster))
	panels.add_child(people)
	content.add_child(panels)
	var line := UI.row(10)
	_draft.placeholder_text = "Message everyone in this lobby"
	_draft.max_length = 140
	_draft.accessibility_name = "Room message"
	_draft.add_theme_font_size_override("font_size", 19)
	_draft.text_submitted.connect(func(_text): _submit())
	line.add_child(UI.expand(_draft))
	_send_button = UI.button("Send", _submit, "Primary")
	line.add_child(_send_button)
	content.add_child(line)
	var help := UI.label("Mute hides their messages, reactions and voice for you. Hosts can pause someone’s chat for this room.", 16, false, UI.SUBTLE)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(help)
	GameSession.chat_received.connect(_messages)
	GameSession.voice_muted.connect(refresh)
	GameSession.error_received.connect(_notice)


func _notice(message: String) -> void:
	detail.text = message


func _submit() -> void:
	if GameSession.chat(_draft.text):
		_draft.clear()
		_draft.grab_focus()
	elif not _draft.text.is_empty():
		detail.text = "Wait a second between messages. Check your chat permissions."


func refresh() -> void:
	detail.text = "Only people here now can read new messages. Never share private codes or keys."
	UI.clear(_roster)
	for seat in GameSession.players:
		var id := int(seat.id)
		var own := id == GameSession.player_id
		var quiet: bool = seat.get("quiet", false)
		var row := UI.row(4)
		var name_label := UI.label(GameSession.voice_labels.get(id, seat.name), 17, true)
		name_label.clip_text = true
		name_label.tooltip_text = name_label.text
		row.add_child(UI.expand(name_label))
		if own:
			_draft.editable = not quiet
			_send_button.disabled = quiet
			row.add_child(UI.label("Chat paused" if quiet else "You", 16, false, UI.PURPLE))
		else:
			var mute := UI.button("Unmute" if GameSession.muted(id) else "Mute",
					GameSession.toggle_mute.bind(id), "Quiet", 45)
			mute.add_theme_font_size_override("font_size", 16)
			row.add_child(mute)
			if GameSession.is_host() and id != GameSession.host_id:
				var block := UI.button("Allow" if quiet else "Pause",
					GameSession.quiet.bind(id, not quiet), "Quiet", 45)
				block.add_theme_font_size_override("font_size", 16)
				row.add_child(block)
			elif quiet:
				row.add_child(UI.label("Paused", 16))
		_roster.add_child(row)
	_messages()


func _messages() -> void:
	UI.clear(_log)
	for msg in GameSession.chat_log:
		if GameSession.muted(msg.id):
			continue
		var line := UI.column(0)
		var color := UI.PURPLE if msg.id == GameSession.player_id else UI.INK
		line.add_child(UI.label(msg.name, 17, true, color))
		var body := UI.label(msg.text, 19)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(body)
		_log.add_child(line)
	if _log.get_child_count() == 0:
		_log.add_child(UI.label("Say hi to your grid!", 23, true, UI.PURPLE))
	_scroll.set_deferred("scroll_vertical", 99999)


func gamepad_default() -> Control:
	return close_button if Profile.handheld else _draft
