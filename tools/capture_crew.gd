extends "res://tools/capture_events.gd"
## python tools/capture_crew.py
## godot --path . --resolution 1280x720 --fixed-fps 30 --audio-driver Dummy --script tools/capture_crew.gd
## Add "-- --preview" for the contact sheet. Encode 540 frames from build/crew8.
const Protocol := preload("res://client/network/lobby_protocol.gd")
const Session := preload("res://client/network/game_session.gd")
const Crew := preload("res://client/game/crew.gd")
const UI := preload("res://client/ui/widgets.gd")
var _seats: Session
var _radio
var _samples: Array
var _shot_name := ""
var _chase


func _folder() -> String:
	return "crew8"


func _shots() -> Array:
	var path := "res://build/crew8/takes.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is not Array or data.size() != 6:
		push_error("Generate offline server takes with python tools/capture_crew.py first.")
		quit(1)
		return []
	return data


func _title() -> String:
	return _shot_name


func _setup(shot: Array) -> void:
	_shot_name = shot[0]
	_track = Data.route(shot[1])
	_samples = shot[5]
	_event = ""
	_action = -1
	_speed = 2
	# This private session is detached from the scene tree. It never opens
	# a socket. Decode only the synthetic server roster and sent cues.
	_seats = Session.new()
	_seats.state = "in_room"
	_seats.phase = "racing"
	_seats.mode = shot[2]
	_seats.options.mods = int(shot[3])
	_seats.player_id = int(shot[4])
	_roster_frame(0)
	var members := _seats.cars()
	var driver: Dictionary = members.pop_front()
	_sim = Local.new(_track, 2, driver, 0, 1, false, _seats.options, members)
	_sim.players.assign(_seats.cars())
	_roster.clear()
	for i in _sim.players.size():
		var player: Dictionary = _sim.players[i]
		_sim.cars[i].id = player.id
		_roster[player.id] = player
	_setup_scene()
	_lens.free()
	_chase = load("res://client/driving/chase_camera.gd").new()
	_chase.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_chase.remote_enabled = bool(_sim.mods & Rules.BACKSEAT)
	_chase.mode_override = 0
	_chase.current = true
	_chase.far = 1500.
	root.add_child(_chase)
	_lens = _chase
	_hud.online = true
	_hud.ping_ms = 0
	_hud.shared = true
	_hud.guided = Crew.guided(_seats.mode)
	_hud.is_pilot = _seats.player_id == _seats.team_id()
	_hud.actions = _seats.control_mask()
	_hud.special_role = _seats.role()
	_hud._layout()
	_radio = load("res://client/ui/crew_radio.gd").new()
	root.add_child(_radio)
	_radio.setup(_seats)


func _roster_frame(index: int) -> void:
	_seats.players.assign(_samples[index].roster)
	for player in _seats.players:
		for key in ["id", "team", "controls", "paint", "style"]:
			player[key] = int(player[key])


func _drive(index: int) -> void:
	var sample: Dictionary = _samples[index]
	var message: Dictionary = sample.frame
	if not Protocol.valid_snapshot(message):
		push_error("Invalid server snapshot in " + _shot_name)
		quit(1)
		return
	_roster_frame(index)
	if _seats.control_mask() != _hud.actions:
		_seats.state_changed.emit()
		_hud.actions = _seats.control_mask()
		_hud.notify("Trust Fall!", 1.5, UI.MINT)
		_action = index
	_sim.frame.merge(message, true)
	_sim.frame.cars = _sim.cars
	for i in _sim.cars.size():
		var shown: Dictionary = _sim.cars[i]
		var car: Dictionary = message.cars[i]
		shown.merge(car, true)
		Rules.sync_vehicle(shown, car)
		shown.swap_tick = int(car.get("swap_tick", 0))
	_radio.update_driver(_sim.cars[0], _sim.frame, true)
	if sample.calls:
		for cue in sample.calls:
			_seats.callout_received.emit(int(cue.id), cue.cue)
			if _action < 0:
				_action = index
	_present(float(index) / (STEPS - 1))


func _camera(_t: float) -> void:
	var s: Dictionary = _sim.cars[0]
	var surface: Dictionary = _fleet.road[s.id]
	_chase.remote_angle = 0.66 * s.view if s.view != 2 else 0.
	_chase.follow(s, _fleet.vehicles[s.id].global_position, surface.grade, 1. / 30., s.view == 2, _sim.cars, _fleet)
	_chase.limit_to_road(_track, surface.segment)


func _teardown() -> void:
	_radio.free()
	_seats.free()
	super._teardown()
