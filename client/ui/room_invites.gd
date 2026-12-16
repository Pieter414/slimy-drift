extends "res://client/ui/room_page.gd"
signal change_listing

const Endpoint := preload("res://client/network/server_endpoint.gd")
const Social := preload("res://client/network/social.gd")
const QR := preload("res://client/ui/invite_qr.gd")
const Events := preload("res://client/driving/events.gd")

var _public: Button
var _summary: Array[Label] = []
var _save: Array[Button] = []
var _load: Array[Button] = []
var _slots := Social.load_slots()
var _pending := -1
var _apply := false
var _status := UI.label("", 17, false, UI.SUBTLE)


func _build() -> void:
	name = "Invites"
	heading.text = "Invite & presets"
	var body := UI.row(28)
	content.add_child(body)
	var qr_box := UI.column(7)
	body.add_child(qr_box)
	var invite := Social.invite(Endpoint.resolve(), GameSession.room_code)
	var image := TextureRect.new()
	image.texture = ImageTexture.create_from_image(QR.new().image(invite))
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.custom_minimum_size = Vector2(270, 270)
	qr_box.add_child(image)
	qr_box.add_child(UI.centered(UI.label(GameSession.room_code, 34, true, UI.PURPLE)))
	var hint := "Scan for the room code" if invite == GameSession.room_code else "Scan to join on the web"
	qr_box.add_child(UI.centered(UI.label(hint, 18)))
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		var copy := UI.symbol(UI.button("Copy invite", _copy.bind(invite), "Quiet", 48), "copy")
		qr_box.add_child(copy)
	var side := UI.column(11)
	body.add_child(UI.expand(side))
	_public = UI.button("", change_listing.emit, "", 52)
	_public.name = "Visibility"
	side.add_child(_public)
	side.add_child(UI.label("Saved setups on this device", 23, true))
	for i in Social.SLOTS:
		var line := UI.row(9)
		var summary := UI.label("", 16, true)
		summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		summary.add_theme_stylebox_override("normal", UI.shape(UI.SOFT, 12, 0, 8))
		line.add_child(UI.expand(summary))
		_summary.append(summary)
		_save.append(UI.button("Save", _request.bind(i, false), "Quiet", 61))
		_load.append(UI.button("Load", _request.bind(i, true), "", 61))
		for item in [_save[i], _load[i]]:
			item.custom_minimum_size.x = 103
			item.add_theme_font_size_override("font_size", 18)
			line.add_child(item)
		side.add_child(line)
	_status.clip_text = true
	content.add_child(_status)


func _copy(invite: String) -> void:
	DisplayServer.clipboard_set(invite)
	_status.text = "Invite copied."


func refresh() -> void:
	var host := GameSession.is_host()
	detail.text = "Public room. Anyone on this server can find the code." if GameSession.listed else "Private room. Share this invite with friends."
	if GameSession.listed and GameSession.players.size() >= GameSession.capacity:
		detail.text = "Public room. Hidden from Find a room while full."
	_public.disabled = not host
	UI.symbol(_public, "lock" if GameSession.listed else "online", UI.PAPER)
	if host:
		_public.text = "Make private" if GameSession.listed else "Make public"
	else:
		_public.text = "Only the host can change visibility"
		_public.icon = null
	for i in Social.SLOTS:
		var slot: Dictionary = _slots[i]
		var label := "Empty"
		if slot:
			var track := str(Data.tracks[slot.track].name) if slot.track in Data.tracks else "Workshop"
			var laps := "%d %s" % [slot.laps, "lap" if slot.laps == 1 else "laps"]
			if Events.platform(slot.event):
				laps = "Timed"
			label = "%s   ·   %s\n%s   ·   %s   ·   %d CPU" % [
				track, Events.title(slot.event), Crew.mode_name(slot.mode), laps, slot.bots]
		_summary[i].text = "%d.    %s" % [i + 1, label]
		_summary[i].tooltip_text = label
		_summary[i].add_theme_color_override("font_color", UI.SUBTLE if slot.is_empty() else UI.INK)
		_save[i].text = "Confirm" if i == _pending and not _apply else "Save"
		_load[i].text = "Confirm" if i == _pending and _apply else "Load"
		_load[i].disabled = not host or slot.is_empty()
	if _status.text.is_empty():
		_status.text = "Load restores rules and course, starts a fresh cup and clears ready checks. Only the host can apply."


func _request(slot: int, apply: bool) -> void:
	if (_pending != slot or _apply != apply) and not _slots[slot].is_empty():
		_pending = slot
		_apply = apply
		_status.text = "Confirm to restart the cup with this setup." if apply else "Confirm to replace the saved setup."
	elif apply:
		GameSession.use_preset(_slots[slot])
		_pending = -1
		back()
		return
	else:
		var saved := Social.save_slot(slot, Social.preset(GameSession))
		_status.text = "Room setup saved." if saved else "Could not save this setup."
		_pending = -1
		_slots = Social.load_slots()
	refresh()
