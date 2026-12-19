extends "res://client/ui/room_page.gd"
## A short-lived query to the selected server, without allocating a seat.
signal chosen(code: String)
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Social := preload("res://client/network/social.gd")
const Events := preload("res://client/driving/events.gd")

var _socket: WebSocketPeer
var _deadline := 0
var _sent := -1
var _rows := UI.column(11)
var _retry: Button
var _query := LineEdit.new()
var _seats := OptionButton.new()
var _mode := OptionButton.new()
var _event := OptionButton.new()
var _latency := OptionButton.new()
var _packet := {}
var _ping := 0
const MODES := Crew.MODES
const MIN_SEATS := [1, 2, 3, 4, 6, 8, 10, 12, 16, 20]
const LATENCIES := [0, 50, 100, 150, 250]


func _build() -> void:
	name = "PublicRooms"
	heading.text = "Public rooms"
	close_button.text = "Back"
	var filters := UI.row(6)
	_query.placeholder_text = "Region, route or room code"
	_query.accessibility_name = "Filter by region, track or room code"
	_query.clear_button_enabled = true
	_query.max_length = 32
	_query.add_theme_font_size_override("font_size", 17)
	_query.text_changed.connect(func(_term): _filter())
	filters.add_child(UI.expand(_query))
	_mode.add_item("All crews")
	for key in MODES:
		_mode.add_item(Crew.mode_name(key))
	_event.add_item("All events")
	for key in Events.IDS:
		_event.add_item(Events.title(key))
	for size in MIN_SEATS:
		_seats.add_item("%d+ free" % size)
	for ms in LATENCIES:
		_latency.add_item("Any ping" if not ms else "≤ %d ms" % ms)
	for control: OptionButton in [_mode, _event, _seats, _latency]:
		control.custom_minimum_size = Vector2(145, 51)
		control.fit_to_longest_item = false
		control.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		control.clip_text = true
		control.add_theme_font_size_override("font_size", 17)
		control.get_popup().add_theme_font_size_override("font_size", 18)
		control.item_selected.connect(func(_i): _filter())
		filters.add_child(control)
	_event.custom_minimum_size.x = 215
	content.add_child(filters)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(916, 345)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(UI.expand(_rows))
	content.add_child(scroll)
	var bar := UI.row()
	var note := UI.label("Ping and region are shared by all rooms on this server.", 18, false, UI.SUBTLE)
	bar.add_child(UI.expand(note))
	_retry = UI.symbol(UI.button("Refresh", _scan, "Primary", 53), "replay")
	bar.add_child(_retry)
	content.add_child(bar)
	_scan()


func _scan() -> void:
	_disconnect()
	UI.clear(_rows)
	_packet = {}
	detail.text = "Finding open seats…"
	var url := Endpoint.resolve()
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 32 * 1024
	_socket.max_queued_packets = 4
	if url.is_empty() or _socket.connect_to_url(url) != OK:
		_error()
		return
	_sent = -1
	_deadline = Time.get_ticks_msec() + 8000
	_retry.disabled = true
	set_process(true)


func _process(_delta: float) -> void:
	if not _socket:
		return
	_socket.poll()
	if Time.get_ticks_msec() >= _deadline or _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_error()
		return
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if _sent < 0:
		_sent = Time.get_ticks_msec()
		if _socket.send_text(JSON.stringify({"type": "rooms", "v": Protocol.VERSION})) != OK:
			_error()
			return
	if _socket.get_available_packet_count():
		var packet = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if not Social.valid_directory(packet):
			_error()
			return
		_render(packet, maxi(0, Time.get_ticks_msec() - _sent))
		_disconnect()


func _error() -> void:
	detail.text = "Couldn't reach the directory. Check your server or try again."
	_disconnect()


func _disconnect() -> void:
	if _socket:
		_socket.close()
		_socket = null
	if _retry:
		_retry.disabled = false
	set_process(false)


func _exit_tree() -> void:
	_disconnect()


func _render(packet: Dictionary, ping: int) -> void:
	_packet = packet
	_ping = ping
	_filter()
	if _rows.get_child_count() and _rows.get_child(0) is HBoxContainer:
		UI.focus(_rows.get_child(0).get_child(-1))


func _filter() -> void:
	if _packet.is_empty():
		return
	UI.clear(_rows)
	var all_rooms: Array = _packet.get("rooms", [])
	var region: String = _packet.get("region", "Selected server")
	var limit: int = LATENCIES[_latency.selected]
	var entries: Array = []
	for entry in all_rooms:
		if limit and _ping > limit or entry.capacity - entry.occupied < MIN_SEATS[_seats.selected]:
			continue
		if _mode.selected and entry.mode != MODES[_mode.selected - 1]:
			continue
		if _event.selected and entry.get("event", "") != Events.IDS[_event.selected - 1]:
			continue
		var route := "Workshop circuit" if entry.track == "workshop" else str(Data.tracks[entry.track].name)
		if _query.text.strip_edges().is_empty() or (region + " " + route + " " + entry.code).findn(_query.text.strip_edges()) >= 0:
			entries.append(entry)
	detail.text = "%s   ·   %d ms   ·   %d of %d open" % [region, _ping, entries.size(), all_rooms.size()]
	if entries.is_empty():
		var message := "No open rooms yet. Create a room, then choose Make public under its code." if all_rooms.is_empty() else "No matches. Widen your filters or change server."
		var tip := UI.centered(UI.label(message, 21, true))
		tip.custom_minimum_size.y = 288
		_rows.add_child(tip)
	for entry in entries:
		var line := UI.row(16)
		if entry.track != "workshop":
			var thumbnail := TextureRect.new()
			thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			thumbnail.texture = Data.preview(entry.track)
			thumbnail.custom_minimum_size = Vector2(121, 72)
			line.add_child(thumbnail)
		else:
			var custom := UI.centered(UI.label("Workshop", 17, true, UI.MINT))
			custom.add_theme_stylebox_override("normal", UI.shape(UI.NIGHT, 12))
			custom.custom_minimum_size = Vector2(121, 72)
			line.add_child(custom)
		var name_text := "Workshop circuit" if entry.track == "workshop" else str(Data.tracks[entry.track].name)
		var info := UI.column(1)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := UI.label("%s   ·   %s" % [Events.title(entry.get("event", "")), name_text], 21, true)
		title.clip_text = true
		info.add_child(title)
		var laps := "%d %s" % [entry.laps, "lap" if entry.laps == 1 else "laps"]
		if Events.platform(entry.get("event", "")):
			laps = "Timed"
		var tags := "%s   ·   %s   ·   %d CPU" % [Crew.mode_name(entry.mode), laps, entry.bots]
		var settings := Protocol.StartRules.for_setup(entry, entry.get("start_rules", {}))
		if settings:
			tags += "   ·   " + "   ·   ".join(Protocol.StartRules.summary(settings))
		tags += "   ·   " + Rules.DAMAGE_LEVELS[Rules.damage_level(int(entry.mods))]
		if entry.adaptive:
			tags += "   ·   Adaptive"
		var summary := UI.label(tags, 16, false, UI.SUBTLE)
		summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		summary.tooltip_text = tags
		info.add_child(summary)
		line.add_child(UI.expand(info))
		var occupancy := UI.centered(UI.label("%d / %d" % [entry.occupied, entry.capacity], 20, true, UI.PURPLE))
		occupancy.custom_minimum_size.x = 94
		occupancy.add_theme_stylebox_override("normal", UI.shape(UI.SOFT, 12, 0, 9))
		occupancy.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(occupancy)
		var pick := UI.symbol(UI.button("Join " + entry.code, chosen.emit.bind(entry.code), "", 56), "arrow", UI.PAPER)
		pick.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pick.size_flags_vertical = SIZE_SHRINK_CENTER
		pick.name = "Room_" + entry.code
		pick.add_theme_font_size_override("font_size", 18)
		line.add_child(pick)
		_rows.add_child(line)
