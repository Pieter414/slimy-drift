extends RefCounted
## One displayed, scored and recorded race. Each local socket keeps its
## own short input history and predicted vehicle, even across a reconnect.
const Session := preload("res://client/network/game_session.gd")
const Party := preload("res://client/network/local_party.gd")
const Couch := preload("res://client/driving/couch.gd")
const Race := preload("res://client/driving/online_race.gd")
const Events := preload("res://client/driving/events.gd")
const Split := preload("res://client/ui/split_screen.gd")

var controls: Couch
var players: Array[Dictionary] = []
var local_states: Array[Dictionary] = []
var _sessions: Array[Session] = []
var _simulations: Array[Race] = []
var _horn_at: Array[int] = []
var _links: Array[String] = []
var _party: Party
var _missing := {}


func _init(group: Party, race: Race) -> void:
	_party = group
	controls = Couch.new(group.devices, false)
	_sessions.append(group.primary)
	_sessions.append_array(group.guests)
	_simulations.resize(_sessions.size())
	_simulations[0] = race
	_horn_at.resize(_sessions.size())
	_links.resize(_sessions.size())
	for session in _sessions:
		var id := session.player_id
		local_states.append(race._visible[id])
		players.append(group.seat(id))
	for player in race.players:
		if group.seat_index(player.id) < 0:
			players.append(player)
	reconnect()


func reconnect() -> void:
	controls.reconnect()
	_party.devices.assign(controls.devices)
	var connected := Input.get_connected_joypads()
	_missing.clear()
	for i in controls.devices.size():
		var device := controls.devices[i]
		if device >= 0 and device not in connected:
			_missing[i] = true


func blocked_seats(enabled: bool) -> int:
	if not enabled or _sessions[0].state != "in_room":
		return (1 << _sessions.size()) - 1
	var disabled := 0
	for i in _sessions.size():
		var session := _sessions[i]
		if session.state != "in_room" or session.phase != _simulations[0].frame.phase or _missing.has(i):
			disabled |= 1 << i
	return disabled


func step(split: Split, enabled: bool, primary_horn: Callable) -> void:
	var main := _simulations[0]
	var connected := _sessions[0].state == "in_room"
	for i in _sessions.size():
		var session := _sessions[i]
		var driving: bool = connected and session.state == "in_room" and session.phase == main.frame.phase
		if not connected or session.state == "reconnecting":
			_links[i] = "Reconnecting…"
		elif session.state == "idle":
			_links[i] = "Disconnected"
		elif _missing.has(i):
			_links[i] = "Reconnect pad"
		else:
			_links[i] = "%d ms" % session.ping_ms if session.ping_ms >= 0 else "Online"
		var race := _simulations[i]
		# Each guest's first snapshot can arrive one poll later than P1's.
		# Wait for the authoritative roster, including Random Garage.
		if not race:
			if not driving or session.snapshot.is_empty() or session.phase == "lobby":
				continue
			race = Race.new(session)
			_simulations[i] = race
		var sample := controls.samples[i]
		var active: bool = enabled and driving and not _missing.has(i)
		if not active:
			controls.rear[i] = false
		elif sample.camera and main.frame.phase != "intro":
			split.cycle_camera(i)
		if active and not session.finished:
			if sample.recover and main.frame.phase == "racing":
				race.reset_car()
			if sample.horn and main.frame.phase in ["countdown", "racing"] and main.frame.tick >= _horn_at[i]:
				_horn_at[i] = main.frame.tick + 60
				# Other local horns arrive on P1's connection like any rival.
				if i == 0:
					primary_horn.call()
				else:
					session.honk()
		if active:
			race.tune = sample.tune
		race.step(sample.axes if active else Vector2.ZERO, active and sample.drift, i == 0)
		if main.event in ["bounty", "sabotage"]:
			# Only the owning socket knows this target. Keep its private cue
			# on that tile and out of the shared simulation and recording.
			var id := int(local_states[i].id)
			var cue := Events.status(main.event, race._visible[id], race.frame.tick) if driving else ""
			var target := session.mission_id if main.event == "bounty" and driving else 0
			split.set_objective(i, id, cue, target)
		if i > 0 and driving:
			_present_motion(i, race)
	split.connection_labels(_links)


func _present_motion(index: int, client: Race) -> void:
	# Keep laps, order, collisions, recovery, race events and timing on the
	# same P1 frame for everyone. Only overlay a synchronized predicted pose.
	var frame := _simulations[0].frame
	if frame.phase != "racing" or client.frame.phase != "racing" or absi(frame.tick - client.frame.tick) > Race.COAST_TICKS:
		return
	var driver := local_states[index]
	var view: Dictionary = client._visible[driver.id]
	if driver.finish_ms or view.finish_ms or driver.recoveries != view.recoveries or (
		driver.get("opposite", false) != view.get("opposite", false)
	):
		return
	for key in Race.MOTION:
		driver[key] = view[key]
	for key in ["x", "y", "z", "yaw", "pitch", "braking", "offroad"]:
		driver[key] = view[key]
