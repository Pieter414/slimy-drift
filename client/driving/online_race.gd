extends RefCounted
## Predict the local seat at 60 Hz. Every server frame replaces the predicted
## state, then only unacknowledged inputs are replayed. Contacts and race
## results always come from the server. Visual correction is kept separate.
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Session := preload("res://client/network/game_session.gd")
const STEP := 1.0 / 60.0
const SEND_TICKS := 3
const MAX_PENDING := 24

var players: Array[Dictionary] = []
var track: Dictionary
var laps: int
var frame := {"phase": "countdown", "time_ms": -3000, "tick": 0, "cars": [], "remaining_ms": 3000}
var _session: Session
var _path: PackedVector2Array
var _local_model: Dictionary
var _local_id: int
var _pending: Array[Dictionary] = []
var _predicted := {}
var _visible := {}
var _server_cars := {}
var _age := 0.0
var _send_in := 0
var _last_frame := {}
var _near_index := -1


func _init(session: Session) -> void:
	_session = session
	_local_id = session.player_id
	players = session.players.duplicate(true)
	track = Data.tracks[session.track_id]
	_path = track.path
	laps = session.laps
	for i in players.size():
		var p := players[i]
		if p.id == _local_id:
			_local_model = Data.cars[p.car]
		var car := Drive.grid(_path, i + 1, track)
		car.id = p.id
		_visible[p.id] = car
		frame.cars.append(car)
	session.snapshot_received.connect(_receive)
	session.state_changed.connect(_connection_changed)
	if not session.snapshot.is_empty():
		_receive(session.snapshot)


func reset_car() -> void:
	_session.reset_car()


func _connection_changed() -> void:
	if _session.state != "in_room":
		_pending.clear()
		_send_in = 0
	for p in players:
		p.online = false
		for peer in _session.players:
			if p.id == peer.id:
				p.online = peer.online
				break


func _receive(message: Dictionary) -> void:
	_last_frame = message
	_age = 0.0
	for key in ["phase", "tick", "remaining_ms", "time_ms"]:
		frame[key] = message[key]
	for server in message.cars:
		var id := int(server.id)
		if not _visible.has(id):
			continue
		_server_cars[id] = server
		var current: Dictionary = _visible[id]
		var snap: bool = server.penalty_ms != current.penalty_ms or frame.phase != "racing"
		for key in server:
			if key not in ["x", "y", "z", "yaw", "pitch"] or snap:
				current[key] = server[key]
		if id != _local_id:
			continue
		_predicted = server.duplicate()
		if snap or server.finish_ms != 0:
			_pending.clear()
		while not _pending.is_empty() and _pending.front().seq <= server.seq:
			_pending.pop_front()
		for action in _pending:
			_predict(action)


func _predict(action: Dictionary) -> void:
	Drive.step(_predicted, _local_model, action.axes.y, action.axes.x, action.drift, STEP)
	var near := Drive.nearest(_predicted, _path, _near_index)
	_near_index = near.segment
	Drive.surface(_predicted, track, near, STEP)


func step(axes: Vector2, drift: bool) -> void:
	if _last_frame.is_empty() or frame.phase == "results" or _session.state != "in_room":
		return
	_age = minf(0.15, _age + STEP)
	frame.time_ms = int(_last_frame.time_ms + _age * 1000.0)
	frame.remaining_ms = maxi(0, int(_last_frame.remaining_ms - _age * 1000.0))
	if frame.phase != "racing":
		frame.time_ms = mini(-1, frame.time_ms)
		return
	if not _predicted.is_empty() and _predicted.finish_ms == 0:
		if _send_in <= 0:
			_session.drive(axes.y, axes.x, drift)
			_send_in = SEND_TICKS
		_send_in -= 1
		var action := {"seq": _session.sequence, "axes": axes, "drift": drift}
		_pending.append(action)
		if _pending.size() > MAX_PENDING:
			_pending.pop_front()
		if _age < 0.15:
			_predict(action)
	for id in _server_cars:
		var shown: Dictionary = _visible[id]
		var authoritative: Dictionary = _server_cars[id]
		var local: bool = id == _local_id and shown.finish_ms == 0
		var target := _predicted if local else authoritative
		# Cap dead reckoning on network stalls so remote cars cannot run away.
		var extra := 0.0 if local else minf(0.10, _age)
		var x: float = target.x + target.vx * extra
		var y: float = target.y + target.vy * extra
		var z: float = target.z + target.vz * extra
		var yaw: float = target.yaw + (target.yaw_rate + target.spin) * extra
		var blend := 0.54 if local else 0.38
		if Vector2(x - shown.x, z - shown.z).length_squared() > 36.0:
			blend = 1.0
		shown.x = lerpf(shown.x, x, blend)
		shown.y = lerpf(shown.y, y, blend)
		shown.z = lerpf(shown.z, z, blend)
		shown.yaw = lerp_angle(shown.yaw, yaw, blend)
		shown.pitch = lerp_angle(shown.pitch, target.pitch, blend)
		if local:
			for key in ["vx", "vy", "vz", "steer", "drifting", "braking", "air", "fall", "offroad"]:
				shown[key] = target[key]
