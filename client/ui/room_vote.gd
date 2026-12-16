extends "res://client/ui/room_page.gd"
## Votes are advisory until the host closes the ballot. A vote alone never
## cancels another player's preparation, or switches an active circuit.
const Gallery := preload("res://client/ui/circuit_gallery.gd")
var _gallery: Gallery
var _preview: Button
var _preview_session: Node
var _cards: Dictionary[String, Button] = {}
var _tally: Button
var _random: Button
var _withdraw: Button
var _your_vote := ""
var _has_selection := false
var _voter_slot := 0
var _voter: Button


func _build() -> void:
	name = "Ballot"
	heading.text = "Vote for a circuit"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 417
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	var margin := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 6)
	scroll.add_child(UI.expand(margin))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 11)
	grid.add_theme_constant_override("v_separation", 12)
	margin.add_child(grid)
	for id in Data.tracks:
		var button := UI.button("", _vote.bind(id), "Quiet", 126)
		button.name = id.capitalize()
		grid.add_child(UI.expand(button))
		var image := TextureRect.new()
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.texture = Data.preview(id)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		image.offset_left = 10
		image.offset_right = -10
		image.offset_top = 8
		image.offset_bottom = -36
		button.add_child(image)
		var badge := UI.centered(UI.label("", 17, true, Color.WHITE))
		badge.name = "Count"
		badge.add_theme_stylebox_override("normal", UI.shape(UI.INK, 11))
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -57
		badge.offset_right = -14
		badge.offset_top = 12
		badge.offset_bottom = 40
		button.add_child(badge)
		var label := UI.centered(UI.label(Data.tracks[id].name, 18, true))
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -36
		label.offset_bottom = -6
		button.add_child(label)
		_cards[id] = button
	var actions := UI.row(9)
	_voter = UI.button("P1  ›", _next_voter, "Quiet", 55)
	_voter.name = "Voter"
	actions.add_child(_voter)
	_random = UI.button("Random", _vote.bind("random"), "Quiet", 55)
	_random.name = "Random"
	_withdraw = UI.button("Withdraw vote", _vote.bind(""), "Quiet", 55)
	_preview = UI.symbol(UI.button("Preview circuits", _open_gallery, "Quiet", 55), "map")
	_preview.name = "PreviewCircuits"
	_tally = UI.button("Use winning circuit", _use_votes, "Primary", 55)
	_tally.name = "Tally"
	for button in [_preview, _random, _withdraw, _tally]:
		button.add_theme_font_size_override("font_size", 18)
		actions.add_child(UI.expand(button))
	content.add_child(actions)


func _open_gallery() -> void:
	var sessions := GameSession.local_voters()
	if _gallery or _voter_slot >= sessions.size() or not _can_vote(sessions[_voter_slot]):
		return
	_preview_session = sessions[_voter_slot]
	var start := _your_vote if _your_vote in _cards else GameSession.track_id
	_page_frame.hide()
	_gallery = Gallery.new()
	add_child(_gallery)
	_gallery.canceled.connect(_close_gallery)
	_gallery.selected.connect(func(id: String, _reverse: bool):
		var current := GameSession.local_voters()
		# Never transfer a local player's unconfirmed vote to a replacement seat.
		if _voter_slot < current.size() and current[_voter_slot] == _preview_session:
			_vote(id)
		_close_gallery()
	)
	_gallery.open(start, GameSession.laps, GameSession.options, true, true)


func _close_gallery() -> void:
	if _gallery:
		_gallery.hide()
		_gallery.queue_free()
		_gallery = null
		_preview_session = null
		_page_frame.show()
		gamepad_default().grab_focus()


func back() -> void:
	if _gallery:
		_gallery.back()
	else:
		super()


func _next_voter() -> void:
	_voter_slot = (_voter_slot + 1) % GameSession.local_voters().size()
	refresh()


func _can_vote(session: Node) -> bool:
	return (session.state == "in_room" and session.phase == "lobby"
		and session.room_code == GameSession.room_code and not session.spectating
		and GameSession.players.any(func(p): return p.online and p.id == session.player_id))


func refresh() -> void:
	var sessions := GameSession.local_voters()
	_voter_slot = mini(_voter_slot, sessions.size() - 1)
	var voter := sessions[_voter_slot]
	var enabled := _can_vote(voter)
	_preview.disabled = not enabled
	_voter.visible = sessions.size() > 1
	_voter.text = "P%d  ›" % (_voter_slot + 1)
	_voter.tooltip_text = "Switch local voter"
	_voter.accessibility_name = "Voting as player %d. Switch local voter." % (_voter_slot + 1)
	var counts := {}
	var total := 0
	var voting := 0
	_your_vote = ""
	for player in GameSession.players:
		if not player.online:
			continue
		voting += 1
		var id: String = player.get("vote", "")
		if id.is_empty():
			continue
		counts[id] = counts.get(id, 0) + 1
		total += 1
		if player.id == voter.player_id:
			_your_vote = id
	for id in _cards:
		var button := _cards[id]
		button.disabled = not enabled
		var badge: Label = button.get_node("Count")
		var selected := _your_vote == id
		badge.text = str(counts.get(id, 0))
		badge.visible = id in counts
		button.theme_type_variation = &"Primary" if selected else &"Quiet"
		button.accessibility_name = "%s, %s votes%s" % [
			Data.tracks[id].name, badge.text, ", your choice" if selected else "",
		]
	_random.text = "Random  ·  %d" % counts.get("random", 0)
	_random.theme_type_variation = &"Primary" if _your_vote == "random" else &"Quiet"
	_random.disabled = not enabled
	_withdraw.disabled = not enabled or _your_vote.is_empty()
	_tally.visible = GameSession.is_host()
	_tally.disabled = total == 0
	var choice := "Tap a course to vote"
	if not _your_vote.is_empty():
		choice = "Your pick  ·  " + ("Random" if _your_vote == "random" else Data.tracks[_your_vote].name)
	if not enabled:
		choice = "Waiting for this driver to reconnect"
	if _voter.visible:
		choice = "P%d   ·   %s" % [_voter_slot + 1, choice]
	detail.text = "%s     %d/%d voted   ·   Host closes voting" % [choice, total, voting]
	# A host tally clears all votes on every screen, as does changing the
	# course. Keep guests in the loop even when a tie picks the same circuit.
	if _has_selection and total == 0:
		detail.text = "Ballot cleared   ·   Selected course   " + Data.route(GameSession.track_id).name
	_has_selection = total > 0
	if _gallery and (not enabled or voter != _preview_session):
		_close_gallery()


func _vote(id: String) -> void:
	var sessions := GameSession.local_voters()
	if _voter_slot < sessions.size() and id != _your_vote and _can_vote(sessions[_voter_slot]):
		sessions[_voter_slot].vote(id)


func _use_votes() -> void:
	GameSession.tally()
	back()


func gamepad_default() -> Control:
	if _gallery:
		return _gallery.gamepad_default()
	if _random.disabled:
		return _voter if _voter.visible else close_button
	if _your_vote == "random":
		return _random
	return _cards.get(_your_vote, _cards.get(GameSession.track_id, _random))


func gamepad_cycle(direction: int) -> void:
	if _gallery:
		_gallery.gamepad_cycle(direction)
		return
	var choices := []
	if _voter.visible:
		choices.append(_voter)
	if not _random.disabled:
		choices.append_array(_cards.values())
		choices.append(_preview)
		choices.append(_random)
	if choices.is_empty():
		close_button.grab_focus()
		return
	var cursor := choices.find(get_viewport().gui_get_focus_owner())
	choices[posmod(cursor + direction, choices.size())].grab_focus()
