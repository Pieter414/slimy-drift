extends RefCounted
## No host, credentials, room codes or player IDs go in the preset file.
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const SLOTS := 4
const FILE := "user://room_presets.json"
const FIELDS := ["track", "laps", "mode", "adaptive", "mods", "level", "rounds", "bots", "event", "swap", "schedule"]
static var invitation_seen := false


static func invite(url: String, code: String) -> String:
	if not Protocol.valid_code(code):
		return ""
	if not url.begins_with("wss://") or Endpoint.native_url(url, false) == "" or not url.ends_with("/ws"):
		return code
	# The Web client always connects to /ws at the page origin. A native
	# endpoint under a path prefix must use a code-only invitation.
	var host := url.trim_prefix("wss://").trim_suffix("/ws")
	if "/" in host:
		return code
	var link := "https://" + host + "/#join=" + code
	return link if link.to_utf8_buffer().size() <= 106 else code


static func read_invitation() -> String:
	if invitation_seen or not OS.has_feature("web"):
		return ""
	var location := JavaScriptBridge.get_interface("location")
	if not location:
		return ""
	var hash_text := str(location.hash)
	if not hash_text.begins_with("#join="):
		return ""
	invitation_seen = true
	var code := hash_text.trim_prefix("#join=").to_upper()
	return code if Protocol.valid_code(code) else ""


static func valid_rules(item: Dictionary) -> bool:
	return (
		Protocol.valid_options(item) and item.get("mode") in Crew.MODES
		and item.get("adaptive") is bool and Protocol._whole(item.get("laps"), 1, 5)
	)


static func valid_directory(packet: Variant) -> bool:
	if packet is not Dictionary or packet.get("v") != Protocol.VERSION or packet.get("type") != "rooms":
		return false
	var rows = packet.get("rooms", [])
	if rows is not Array or rows.size() > 32 or packet.get("region", "") is not String or packet.get("region", "").length() > 24:
		return false
	var seen := {}
	for item in rows:
		if (item is not Dictionary or item.get("code") is not String or not Protocol.valid_code(item.code)
			or seen.has(item.code) or not valid_rules(item)
			or (item.get("track") != "workshop" and (item.get("track") is not String or not Data.tracks.has(item.track)))
			or not Protocol._whole(item.get("capacity"), 2, Crew.capacity(item.mode))
			or not Protocol._whole(item.get("occupied"), 1, int(item.capacity) - 1)):
			return false
		seen[item.code] = true
	return true


static func preset(session: Node) -> Dictionary:
	var values: Dictionary = session.options.duplicate()
	var plan: Array = session.cup.get("schedule", []).duplicate()
	values.merge({"track": plan[0] if plan.size() else session.track_id, "laps": session.laps,
		"mode": session.mode, "adaptive": session.adaptive, "schedule": plan}, true)
	if values.get("playlist", []):
		values.event = values.playlist[0]
	return sanitize(values)


static func sanitize(values: Variant) -> Dictionary:
	if values is not Dictionary or not valid_rules(values) or not Data.valid_route(values.get("track")):
		return {}
	var result := {}
	for field in FIELDS:
		if not values.has(field):
			return {}
		result[field] = values[field]
	if values.get("knockout", false):
		result.knockout = true
	if values.get("playlist", []):
		result.playlist = values.playlist.duplicate()
		if result.event != result.playlist[0]:
			return {}
	for attr in ["laps", "mods", "level", "rounds", "bots"]:
		result[attr] = int(result[attr])
	Protocol.StartRules.copy_into(result, values.get("start_rules", {}))
	if result.schedule is not Array or (result.schedule.size() and result.schedule[0] != result.track):
		return {}
	return result


static func load_slots(path := FILE) -> Array:
	var rows := []
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file and file.get_length() <= 32768:
			var saved = JSON.parse_string(file.get_as_text())
			if saved is Array and saved.size() == SLOTS:
				for value in saved:
					rows.append(sanitize(value))
	while rows.size() < SLOTS:
		rows.append({})
	return rows


static func save_slot(index: int, source: Dictionary, path := FILE) -> bool:
	var clean := sanitize(source)
	if index < 0 or index >= SLOTS or clean.is_empty():
		return false
	var rows := load_slots(path)
	rows[index] = clean
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(rows))
	file.flush()
	return file.get_error() == OK
