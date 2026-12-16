extends Node
## One Classic seat per desktop driver. Tokens, votes, ping and reconnect
## attempts belong to the individual GameSession. Nothing survives a leave.
signal changed
signal notice(text: String)

const Session := preload("res://client/network/game_session.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Data := preload("res://client/game/catalog.gd")
const CupPlan := preload("res://client/game/cup_plan.gd")
const Couch := preload("res://client/driving/couch.gd")
const MAX_LOCAL := 4

var primary: Session
var guests: Array[Session] = []
var devices: Array[int] = []
var available: Callable = Couch.available
var _busy := false


func attach(session: Session) -> void:
	assert(not primary and not session.local_party and not session.local_guest)
	primary = session
	primary.local_party = self
	primary.state_changed.connect(_room)
	Input.joy_connection_changed.connect(_hotplug)


func _exit_tree() -> void:
	if is_instance_valid(primary) and primary.local_party == self:
		primary.local_party = null
		primary.state_changed.disconnect(_room)
		_clear()


func _room() -> void:
	if guests.is_empty():
		return
	if primary.state == "idle":
		_clear()
	elif primary.state == "in_room":
		if not supported():
			_clear()
			notice.emit.call_deferred("Local drivers left. Hide and Seek needs private screens." if _private_screens() else "Local drivers left. Split screen needs a Classic room on desktop.")
		elif primary.phase == "lobby":
			_prune()


func supported() -> bool:
	return not _mobile() and primary.mode == "classic" and not primary.spectating and not _private_screens()


func _private_screens() -> bool:
	return CupPlan.includes_event(primary.options, "seek", primary.cup.round)


func _mobile() -> bool:
	return get_node("/root/Profile").handheld


func _clear() -> void:
	_busy = true
	while not guests.is_empty():
		_remove(guests.size() - 1)
	devices.clear()
	_busy = false


func _remove(index: int) -> void:
	var session := guests[index]
	guests.remove_at(index)
	devices.remove_at(index + 1)
	session.state_changed.disconnect(_guest_changed)
	session.leave_room()
	# The socket needs to be polled through its short close handshake.
	if session._socket and primary.is_inside_tree():
		primary.get_tree().create_timer(1.1).timeout.connect(session.queue_free)
	else:
		session.queue_free()


func _prune() -> void:
	# Keep seat order stable throughout a race even if a reservation expires.
	# The server retains the starting grid until the host returns to the room.
	if _busy or primary.phase != "lobby":
		return
	for i in range(guests.size() - 1, -1, -1):
		if guests[i].state == "idle":
			_remove(i)
	if guests.is_empty():
		devices.clear()


func _guest_changed() -> void:
	if not _busy:
		_prune()
		changed.emit()


func _hotplug(_id: int, _connected: bool) -> void:
	if not guests.is_empty() and primary.phase == "lobby":
		_devices_changed.call_deferred()


func _devices_changed() -> void:
	if primary.phase != "lobby" or guests.is_empty():
		return
	var layout := Couch.new(devices, false)
	if layout.reconnect():
		primary.set_ready(false)
	devices.assign(layout.devices)
	changed.emit()


func _sheet_reply(cue: String, guest: Session) -> void:
	# Accepted drawings and tests already reach every peer. A rejected
	# host-only request is addressed only to the elected socket.
	if cue == "stale" and guest in guests and guest.player_id == primary.host_id:
		primary.sheet_updated.emit(cue)


func host_session(id: int) -> Session:
	# During P1's reconnect the normal election can promote P2. Keep the
	# desktop's room-management controls attached to the elected socket.
	for guest in guests:
		if guest.player_id == id and guest.state == "in_room" and guest.room_code == primary.room_code:
			return guest
	return null


func seat_index(id: int) -> int:
	if primary.player_id == id:
		return 0
	for i in guests.size():
		if guests[i].player_id == id:
			return i + 1
	return -1


func active() -> bool:
	return (not guests.is_empty() and primary.state == "in_room" and supported()
		and primary.phase != "practice")


func can_drive() -> bool:
	# An expired guest reservation between Loading and the first frame
	# must never bind a camera or controls to a replacement driver.
	return active() and guests.all(func(s):
		return s.player_id > 0 and s.room_code == primary.room_code and not seat(s.player_id).is_empty())


func primary_pad(device: int) -> bool:
	return not active() or (not devices.is_empty() and device == devices[0])


func mic_allowed(event: InputEvent) -> bool:
	if not active():
		return true
	if event is InputEventJoypadButton:
		return primary_pad(event.device)
	if event is InputEventKey:
		# A custom talk binding can overlap either local keyboard layout.
		for device in devices:
			if device < 0 and event.physical_keycode in Couch.KEYS.get(device, []):
				return false
	return true


func max_seats() -> int:
	return mini(MAX_LOCAL, primary.capacity - primary.players.size() + 1 + guests.size())


func pending() -> String:
	if guests.is_empty():
		return ""
	if not active():
		return "Waiting for Classic room…"
	var pads: Array = available.call()
	for i in devices.size():
		if devices[i] not in pads:
			return "Reconnect P%d’s controller or change controls." % (i + 1)
	for i in guests.size():
		var guest := guests[i]
		if guest.state != "in_room":
			return ("Reconnecting P%d…" if guest.state == "reconnecting" else "Joining P%d…") % (i + 2)
		if (guest.phase != "lobby" or guest.revision != primary.revision or guest.mode != primary.mode
			or guest.track_id != primary.track_id or guest.laps != primary.laps
			or guest.room_code != primary.room_code or not guest._pending_car.is_empty()
			or not primary.players.any(func(p): return p.id == guest.player_id and p.online)):
			return "Syncing P%d…" % (i + 2)
	return ""


func all_ready() -> bool:
	var count := 0
	for player in primary.players:
		if player.ready and player.online and seat_index(player.id) >= 0:
			count += 1
	return count == guests.size() + 1


func ready_guests(enabled: bool) -> bool:
	if guests.is_empty():
		return true
	if enabled and not pending().is_empty():
		notice.emit(pending())
		return false
	# Called from P1's ready path, after the shared stage finishes warming.
	for guest in guests:
		guest.set_ready(enabled)
	return true


func configure(assignments: Array, drivers: Array) -> bool:
	# Validate the entire draft before touching any existing reservation.
	# Entry-point checks matter even when the button itself is hidden.
	if (not supported() or _busy or primary.state != "in_room" or primary.phase != "lobby"
		or primary._url != Endpoint.resolve() or drivers.size() != assignments.size()
		or drivers.size() < 1 or drivers.size() > max_seats()):
		return false
	var pads: Array = available.call()
	for i in assignments.size():
		var device: Variant = assignments[i]
		if device is not int or device not in pads or assignments.find(device) != i:
			return false
		if not i:
			continue
		var driver: Variant = drivers[i]
		if (driver is not Dictionary or driver.get("name") is not String
			or driver.name.strip_edges().is_empty() or driver.name.length() > 16
			or not Data.cars.has(driver.get("car")) or driver.get("paint") is not int
			or driver.paint < 0 or driver.paint >= Data.PAINTS.size()):
			return false
		if i <= guests.size() and guests[i-1].state != "in_room":
			return false
	primary.set_ready(false)
	_busy = true
	while guests.size() + 1 > drivers.size():
		_remove(guests.size() - 1)
	devices.assign(assignments if drivers.size() > 1 else [])
	for i in range(1, drivers.size()):
		var driver: Dictionary = drivers[i]
		if i <= guests.size():
			var guest := guests[i - 1]
			var before := seat(guest.player_id)
			if before.get("car") != driver.car or before.get("paint") != driver.paint:
				guest.choose_car(driver.car, driver.paint)
			continue
		var guest := Session.new()
		guest.local_guest = true
		guests.append(guest)
		primary.add_child(guest)
		guest.state_changed.connect(_guest_changed)
		guest.sheet_updated.connect(_sheet_reply.bind(guest))
		guest.error_received.connect(func(text): notice.emit.call_deferred("P%d  ·  %s" % [i + 1, text]))
		guest.join_room(driver.name, primary.room_code, driver.car, driver.paint)
	_busy = false
	_guest_changed()
	return true


func seat(id: int) -> Dictionary:
	for player in primary.players:
		if player.id == id:
			return player
	return {}
