extends SceneTree
## Two real WebSocket clients against the loopback test server.
const Session := preload("res://client/network/game_session.gd")
const Online := preload("res://client/driving/online_race.gd")
const Events := preload("res://client/driving/events.gd")
const Crew := preload("res://client/game/crew.gd")

var _errors: Array = []
var _label := ""


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _wait(stage: String, predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 14500
	while _errors.is_empty() and not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _errors.is_empty() or not predicate.call():
		push_error("%s / %s %s" % [_label, stage, _errors])
		quit(1)
		return false
	return true


func _run() -> void:
	root.get_node("Profile").persistent = false
	for id in ["kiri", "convoy", "bounty", "sabotage", "double", "journey"]:
		_label = id
		if not await _room(id):
			return
	print("Event rooms, garage overrides, private missions, axle ownership and predictions passed")
	quit()


func _room(id: String) -> bool:
	var host := Session.new()
	var guest := Session.new()
	var seats := [host, guest]
	for client in seats:
		root.add_child(client)
		client.error_received.connect(_errors.append)
	host.create_room("Pandan")
	if not await _wait("create", func(): return host.players.size() == 1):
		return false
	guest.join_room("Kopi", host.room_code)
	if not await _wait("join", func(): return seats.all(func(s): return s.players.size() == 2)):
		return false
	if id == "double":
		host.set_rules("pairs", true)
		if not await _wait("pairs", func(): return seats.all(func(s): return s.mode == "pairs")):
			return false
	var draft := host.options.duplicate(true)
	Events.choose(draft, id, id == "double")
	host.set_options(draft)
	if not await _wait("options", func(): return seats.all(func(s): return s.options.get("event") == id)):
		return false
	for client in seats:
		client.set_ready(true)
	if not await _wait("ready", func(): return host.players.all(func(p): return p.ready)):
		return false
	host.start_race()
	if not await _wait("snapshot", func(): return seats.all(func(s): return not s.snapshot.is_empty())):
		return false
	var a := Online.new(host)
	var b := Online.new(guest)
	match id:
		"kiri":
			if not await _wait("bus", func(): return a.players.all(func(p): return p.car == "angkot")):
				return false
		"convoy":
			if not await _wait("truck", func(): return b.players[0].car == "oleng" and a.frame.cars[0].meter == 100):
				return false
		"journey":
			if not await _wait("stage", func(): return b.frame.cars[0].job == 1 and a.frame.cars[0].meter == 3):
				return false
		"bounty":
			if not await _wait("secret", func(): return host.mission_id == 2 and guest.mission_id == 1):
				return false
			if not await _wait("target", func():
				return a.frame.cars[0].get("_target_name") == "Kopi" and not a.frame.cars[1].has("_mission")
			):
				return false
		"sabotage":
			if not await _wait("green", func(): return host.phase == "racing" and host.laps >= 2):
				return false
			host.honk()
			if not await _wait("horn", func(): return host.mission_id in [1, 2] and guest.mission_id == 0):
				return false
		"double":
			if not await _wait("green", func(): return seats.all(func(s): return s.phase == "racing")):
				return false
			if not await _wait("roles", func():
				return host.control_mask() == Crew.FRONT_AXLE and guest.control_mask() == Crew.REAR_AXLE
			):
				return false
			host.drive(1., .6, true)
			guest.drive(-1., -1., true)
			if not await _wait("pedals", func():
				var car: Dictionary = host.snapshot.cars[0]
				return car.job == 0 and car.meter == 0 and car.until == 200 and car.handbrake and car.throttle == -1.
			):
				return false
			if not await _wait("prediction", func(): return a._partner_axes.x == -1. and is_equal_approx(b._partner_axes.x, .6)):
				return false
			guest.leave_room()
			if not await _wait("solo takeover", func(): return host.control_mask() == Crew.ALL):
				return false
	for client in seats:
		client.leave_room()
	if not await _wait("leave", func(): return seats.all(func(s): return s._socket == null)):
		return false
	for client in seats:
		client.queue_free()
	await process_frame
	return true
