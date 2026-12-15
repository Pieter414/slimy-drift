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


func _build() -> void:
	name = "PublicRooms"
	heading.text = "Public rooms"
	close_button.text = "Back"
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(916, 361)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(UI.expand(_rows))
	content.add_child(scroll)
	var bar := UI.row()
	var note := UI.label("Only open lobbies on your selected server appear here.", 18, false, UI.SUBTLE)
	bar.add_child(UI.expand(note))
	_retry = UI.button("Refresh", _scan, "Primary", 53)
	bar.add_child(_retry)
	content.add_child(bar)
	_scan()


func _scan() -> void:
	_disconnect()
	UI.clear(_rows)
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
	var entries: Array = packet.get("rooms", [])
	var region: String = packet.get("region", "Selected server")
	detail.text = "%s   ·   %d ms   ·   %d open" % [region, ping, entries.size()]
	if entries.is_empty():
		var tip := UI.centered(UI.label("No open rooms yet. Create one and list it under Invite.", 21, true))
		tip.custom_minimum_size.y = 288
		_rows.add_child(tip)
	for entry in entries:
		var line := UI.row(12)
		var name_text := "Workshop circuit" if entry.track == "workshop" else str(Data.tracks[entry.track].name)
		var info := UI.column(0)
		var title := UI.label("%s   ·   %s" % [Events.title(entry.get("event", "")), name_text], 21, true)
		title.clip_text = true
		info.add_child(title)
		var tags := "%s   ·   %d laps   ·   %d CPU   ·   %s" % [
			Crew.mode_name(entry.mode), entry.laps, entry.bots, Rules.DAMAGE_LEVELS[int(entry.mods) >> 26]]
		if entry.adaptive:
			tags += "   ·   Adaptive"
		info.add_child(UI.label(tags, 16, false, UI.SUBTLE))
		line.add_child(UI.expand(info))
		line.add_child(UI.label("%d / %d" % [entry.occupied, entry.capacity], 21, true, UI.PURPLE))
		var pick := UI.button("Join " + entry.code, chosen.emit.bind(entry.code), "Quiet", 69)
		pick.name = "Room_" + entry.code
		pick.add_theme_font_size_override("font_size", 18)
		line.add_child(pick)
		_rows.add_child(line)
	if entries.size():
		UI.focus(_rows.get_child(0).get_child(-1))
