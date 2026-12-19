extends RefCounted
## The server owns contacts, scoring and results. The driver predicts at 60 Hz.
## Opponents play back a short history of server ticks, independent of arrival time.
const Events := preload("res://client/driving/events.gd")
const Chain := preload("res://client/driving/chain.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Balance := preload("res://client/driving/balance.gd")
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")
const Session := preload("res://client/network/game_session.gd")
const SnapshotWindow := preload("res://client/network/snapshot_window.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const StartRules := preload("res://client/game/start_rules.gd")
const STEP := 1.0 / 60.0
const GREEN := 540
const SEND_TICKS := 3
const MAX_PENDING := 24
const PREDICT_TICKS := 15 # Stop short of the server's 18-tick input expiry.
const INTERPOLATE_TICKS := 3
const MAX_DELAY_TICKS := 8
const COAST_TICKS := 6
const ALIGN_TICKS := 20
const HISTORY_SIZE := 8
const MOTION := ["vx", "vy", "vz", "steer", "drifting", "air", "fall", "yaw_rate", "spin"]
const AUTHORITY := [
	"seq", "hits", "drift", "lap", "gate", "checkpoint", "progress", "place", "recoveries", "finish_ms",
	"throttle", "steering", "handbrake", "held", "assist", "crash", "stun", "protect",
	"mass", "dirt", "draft", "blast_tick",
]

var players: Array[Dictionary] = []
var track: Dictionary
var event := ""
var tune := 0
var _other: Dictionary
var laps: int
var mods: int
var frame := {"phase": "intro", "time_ms": -9000, "tick": 0, "cars": [], "remaining_ms": 9000}
var _session: Session
var _path: PackedVector2Array
var _base_model: Dictionary
var _local_model: Dictionary
var _starting_models: Array[Dictionary] = []
var _local_slot := -1
var _local_id: int
var _mask: int
var _partner_axes := Vector2.ZERO
var _partner_drift := false
var _visible := {}
var _last_frame := {}
var _traffic: Array[Dictionary] = []
var _age := 0
var _arrival_us := -1
var _jitter_ms := -1.0
var _delivery := SnapshotWindow.new()
var _strip := PackedByteArray()

var _pending: Array[Dictionary] = []
var _held := {}
var _sent := {}
var _send_in := 0
var _predicted := {}
var _near_index := -1
var _prediction_tick := 0
var _clock_error := 0.0
var _position_error := Vector3.ZERO
var _angle_error := Vector2.ZERO

var _history: Array[Dictionary] = []
var _visual_offsets := {}
var _coasted := {}
var _coast_errors := {}
var _server_local := Vector2.ZERO
var _playhead := 0.0
var _delay := float(INTERPOLATE_TICKS)
var _lateness := 0.0
var _rate := 1.0


func _init(session: Session) -> void:
	_session = session
	_local_id = session.team_id()
	_mask = session.control_mask()
	players = session.cars()
	event = session.options.get("event", "")
	mods = Events.race_mods(event, session.options.mods)
	if session.phase == "practice":
		mods &= Rules.REVERSE
		event = ""
	StartRules.setup_clock(frame, {} if session.phase == "practice" else session.options.get("start_rules", {}), event)
	track = Events.route(session.track_id, event, mods)
	if Events.two_way(event, mods):
		_other = Events.route(session.track_id, event, mods, true)
	_path = track.path
	laps = 5 if session.phase == "practice" else session.laps
	for i in players.size():
		var p := players[i]
		_starting_models.append(Data.cars[p.car])
		if p.id == _local_id:
			_local_slot = i
			_base_model = Data.cars[p.car]
			_local_model = _base_model
		var car := Events.spawn(track, event, i + 1, players.size())
		car.id = p.id
		car.swap_tick = 0
		_visible[p.id] = car
		frame.cars.append(car)
	session.snapshot_received.connect(_receive)
	session.state_changed.connect(_connection_changed)
	if not session.snapshot.is_empty():
		_receive(session.snapshot)


## Patch buffered samples as well as the current grid. Keep the local
## steering history, prediction and camera intact while friends come and go.
func practice_grid(snapshot: Dictionary) -> void:
	players = _session.cars()
	_local_slot = snapshot.cars.find_custom(func(s): return s.id == _local_id)
	var visible := {}
	frame.cars.clear()
	for car: Dictionary in snapshot.cars:
		var id := int(car.id)
		if not _visible.has(id):
			_visible[id] = car.duplicate()
			for sample in _history:
				sample.cars[id] = car
		visible[id] = _visible[id]
		frame.cars.append(visible[id])
	for id in _visible:
		if not visible.has(id):
			for sample in _history:
				sample.cars.erase(id)
			_visual_offsets.erase(id)
			_coasted.erase(id)
			_coast_errors.erase(id)
	_visible = visible


func course_for(s: Dictionary) -> Dictionary:
	return _other if s.get("opposite", false) and not _other.is_empty() else track


func reset_car() -> void:
	if not Events.platform(event):
		_session.reset_car()


func _connection_changed() -> void:
	var mask := _session.control_mask()
	if mask != _mask or _session.state != "in_room":
		# Handoffs take effect immediately. Neither replay nor repeat a button
		# that has just moved to a teammate.
		_mask = mask
		_partner_axes = Vector2.ZERO
		_partner_drift = false
		_clear_prediction()
		_prediction_tick = frame.tick
	if _session.state != "in_room":
		# A resumed seat receives a fresh server input sequence. Keep the
		# displayed cars parked until the first post-resume snapshot arrives.
		_last_frame = {}
		_traffic.clear()
		_history.clear()
		_arrival_us = -1
		_jitter_ms = -1.0
		_delivery.clear()
		_strip = PackedByteArray()
		_update_diagnostics()
	for p in players:
		if p.get("bot", false):
			continue
		p.online = false
		for peer in _session.players:
			if peer.id in p.members and peer.online:
				p.online = true
				break


func _clear_prediction() -> void:
	_pending.clear()
	_held = {}
	_sent = {}
	_send_in = 0
	_near_index = -1
	_clock_error = 0.0
	_position_error = Vector3.ZERO
	_angle_error = Vector2.ZERO


func _clock_us() -> int:
	return Time.get_ticks_usec()


func _sample_arrival(tick: int, phase: String) -> void:
	# Measure delivery against the server ticks actually delivered. Coalesced
	# snapshots can legitimately span more than one 50 ms broadcast period.
	# A same-tick roster edit must not hide a stalled stream.
	if tick == frame.tick and phase == frame.phase and _arrival_us >= 0:
		return
	var now := _clock_us()
	if _arrival_us < 0 or phase != frame.phase:
		_jitter_ms = -1.0
		_delivery.clear()
		_strip = PackedByteArray()
	else:
		var expected := (tick - int(frame.tick)) * STEP * 1000.0
		var deviation := absf((now - _arrival_us) * 0.001 - expected)
		_delivery.record(frame.tick, tick, deviation)
		_strip = _delivery.strip()
		_jitter_ms = deviation if _jitter_ms < 0 else lerpf(_jitter_ms, deviation, 0.15)
	_arrival_us = now


func _update_diagnostics() -> void:
	var age := (_clock_us() - _arrival_us) / 1000 if _arrival_us >= 0 else -1
	# Keep these local measurements out of the wire snapshot and replay.
	# Pending is measured in 60 Hz simulation ticks, not packets.
	if not frame.has("net"):
		frame.net = {}
	frame.net.strip = _strip
	frame.net.age_ms = age
	frame.net.jitter_ms = roundi(_jitter_ms)
	frame.net.gap_percent = _delivery.gap_percent()
	frame.net.buffer_ms = roundi(_delay * STEP * 1000)
	frame.net.pending = _pending.size()
	frame.net.correction_m = _position_error.length()
	frame.net.stalled = age >= roundi(PREDICT_TICKS * STEP * 1000.0)


func _sample_traffic(states: Array) -> void:
	_traffic.clear()
	if players.size() < 2:
		return
	# Slots belong to the starting grid, even if a packet has sparse
	# captain IDs or arrives with its rows in a different order. Preserve
	# a disconnected driver's slot without pulling a rope against it.
	var by_id := {}
	for state in states:
		by_id[int(state.id)] = state
	for player in players:
		player.auto_drive = by_id.get(player.id, {}).get("auto_drive", false)
		if player.id in by_id and (player.online or by_id[player.id].get("auto_drive", false)):
			_traffic.append(by_id[player.id])
		else:
			_traffic.append({"id": player.id, "finish_ms": -1})


func _sync_render_tick() -> void:
	# Move obstacles on the same clock as the car the camera follows.
	# Keep the authoritative frame counter for input, scoring and replays.
	frame.render_tick = int(frame.tick)
	if frame.phase == "racing":
		if _local_id != 0 and _visible[_local_id].finish_ms == 0:
			frame.render_tick = _prediction_tick
		else:
			frame.render_tick = maxi(GREEN, floori(_playhead))


func _receive(message: Dictionary) -> void:
	var tick := int(message.tick)
	if not _last_frame.is_empty() and tick < frame.tick:
		return
	var overrun: bool = tick > frame.tick and _playhead > frame.tick
	# Protocol 8 keeps the same nine-second start sequence. Divide it
	# between the flyover and lights locally without changing the green tick.
	var phase: String = message.phase
	if phase in ["intro", "countdown"]:
		phase = "intro" if message.time_ms < -frame.countdown * 1000 else "countdown"
	_sample_arrival(tick, phase)
	var restart: bool = (
		_last_frame.is_empty() or phase != frame.phase
		or tick - frame.tick > MAX_PENDING
	)
	if restart:
		_history.clear()
		_delay = INTERPOLATE_TICKS
		_lateness = 0.0
		_playhead = tick - _delay
		_rate = 1.0
	elif tick == frame.tick:
		# A roster change can send a replacement snapshot on the same tick.
		_history.pop_back()
	else:
		# Reserve a little more history for repeated short gaps even when
		# no single delay exceeds the coasting budget. Ignore one tick of
		# frame scheduling noise. Adapt the play rate without jumping time.
		var late := clampf(_age - SnapshotWindow.TICKS - 1, 0.0, MAX_DELAY_TICKS)
		_lateness = lerpf(_lateness, late, .18)
		var reserve := maxf(_age - COAST_TICKS, INTERPOLATE_TICKS + _lateness)
		_delay = minf(MAX_DELAY_TICKS, maxf(reserve, _delay - _age * 0.014))
		var error := tick - _delay - _playhead
		_rate = lerpf(_rate, clampf(1.0 + error * 0.018, 0.94, 1.06), 0.25)
	if restart or frame.tick != tick:
		_age = 0
	frame.director = message.get("director", {})
	frame.phase = phase
	frame.tick = tick
	frame.acks = message.acks
	# Free drive wraps its clock without ending the session or rewinding ticks.
	var practice_wrap: bool = (_session.phase == "practice" and not _last_frame.is_empty()
		and message.time_ms < _last_frame.time_ms)
	if restart or practice_wrap:
		frame.time_ms = int(message.time_ms)
		frame.remaining_ms = int(message.remaining_ms)
	_last_frame = message
	_sample_traffic(message.cars)
	_update_timer()
	var samples := {}
	for car in message.cars:
		var id := int(car.id)
		if not _visible.has(id):
			continue
		var shown: Dictionary = _visible[id]
		shown.auto_drive = car.get("auto_drive", false)
		shown.swap_tick = int(car.get("swap_tick", 0))
		var snap: bool = (
			restart or frame.phase != "racing" or shown.get("opposite", false) != car.get("opposite", false) or shown.recoveries != car.recoveries or car.finish_ms != 0
		)
		if snap:
			shown.merge(car, true)
			_visual_offsets.erase(id)
			_coasted.erase(id)
			_coast_errors.erase(id)
		else:
			for key in AUTHORITY:
				shown[key] = car[key]
		Rules.sync_vehicle(shown, car)
		for key in ["job", "until", "meter"]:
			shown[key] = car.get(key, 0)
		if event == "haunted":
			shown.echoes = car.get("echoes", [])
		if id == _local_id:
			if event == "bounty":
				RoadEvents.mission(shown, _session.mission_id, players)
			elif event == "sabotage":
				shown._mission = _session.mission_id
				shown._laps = laps
			_reconcile(car, shown, snap, message.acks[_session.player_id - 1])
		else:
			if overrun and not snap:
				# The next interpolation segment replaces extrapolated motion.
				# Retain the last *un-aligned* pose until we can compare them.
				var offset: Vector2 = _visual_offsets.get(id, Vector2.ZERO)
				_coasted[id] = Vector4(shown.x - offset.x, shown.y, shown.z - offset.y, shown.yaw)
			samples[id] = car
	_history.append({"tick": tick, "cars": samples})
	if _history.size() > HISTORY_SIZE:
		_history.pop_front()
	_sync_render_tick()
	_update_diagnostics()


func _update_timer() -> void:
	var elapsed := mini(_age, PREDICT_TICKS) * STEP * 1000.0
	var time := int(_last_frame.time_ms + elapsed)
	if frame.phase == "intro":
		time = mini(-frame.countdown * 1000 - 1, time)
	elif frame.phase == "countdown":
		time = mini(-1, time)
	frame.time_ms = maxi(frame.time_ms, time)
	frame.remaining_ms = mini(frame.remaining_ms, maxi(0, int(_last_frame.remaining_ms - elapsed)))


func _reconcile(server: Dictionary, shown: Dictionary, snap: bool, ack: int) -> void:
	# A car is simulated once. Only this seat's inputs are predicted and
	# acknowledged. Hold the teammates' latest authoritative controls.
	if mods & Rules.MUSICAL_CARS:
		_base_model = _starting_models[Rules.model_index(_local_slot, players.size(), server.lap, mods)]
	_local_model = Balance.tuned(_base_model, server.assist if _session.adaptive else 0.0)
	_server_local = Vector2(server.x, server.z)
	_partner_axes = Crew.partner_axes(
		_mask, server.held, Vector2(server.steering, server.throttle), _partner_axes
	)
	_partner_drift = server.handbrake and not (_mask & Crew.DRIFT)
	if event == "double" and _mask in [Crew.FRONT_AXLE, Crew.REAR_AXLE]:
		_partner_axes = (Vector2((server.job - 10) * .1, (server.meter - 100) * .01)
			if _mask == Crew.FRONT_AXLE else Vector2(server.steering, (server.until - 100) * .01))
	_predicted = server.duplicate()
	if snap:
		_clear_prediction()
		# Contact alignment belongs to the predicting driver. In spectator
		# mode every visible car is already on the same delayed timeline.
		_visual_offsets.clear()
		_prediction_tick = frame.tick
		return
	var previous_seq := int(_held.get("seq", 0))
	while not _pending.is_empty() and _pending.front().seq <= ack:
		_held = _pending.pop_front()

	# A sequence acknowledges a *change of controls*, not all three physics
	# ticks it may be held for. Keep advancing a continuous prediction clock.
	# Use new acknowledgements to track its offset without chasing each packet.
	if _held.is_empty():
		_prediction_tick = frame.tick + _pending.size()
	elif ack > previous_seq:
		var error := float(frame.tick + _pending.size() - _prediction_tick)
		_clock_error += clampf(error * 0.08, -0.45, 0.45)
		if absf(_clock_error) >= 1.0:
			var adjust := roundi(_clock_error)
			_prediction_tick += adjust
			_clock_error -= adjust
	_prediction_tick = clampi(_prediction_tick, frame.tick, frame.tick + MAX_PENDING)
	var start := _pending.size() - (_prediction_tick - int(frame.tick))
	for i in range(start, _pending.size()):
		var input := _held if i < 0 else _pending[i]
		_predict(input.axes, input.drift, frame.tick + i - start + 1, input.get("tune", 0))

	# Carry only the reconciliation error into rendering. New steering and
	# acceleration are visible on the next step, without filtering the car.
	_position_error = Vector3(shown.x - _predicted.x, shown.y - _predicted.y, shown.z - _predicted.z)
	_angle_error = Vector2(
		angle_difference(_predicted.yaw, shown.yaw), angle_difference(_predicted.pitch, shown.pitch)
	)


func _predict(axes: Vector2, drift: bool, tick: int, setting := 0) -> void:
	if _mask & Crew.GAS and not (mods & Rules.MECHANIC) and (event != "double" or _mask != Crew.REAR_AXLE):
		_predicted.tune = setting
	var merged := Crew.merge(axes, _partner_axes)
	if event == "double":
		var back := axes.x if _mask == Crew.REAR_AXLE else _partner_axes.x
		_predicted._rear_turn = snappedf(back, .1)
		merged.x = _partner_axes.x if _mask == Crew.REAR_AXLE else axes.x
	if not _traffic.is_empty():
		if event == "chained":
			Chain.predict(_predicted, _traffic, _local_slot)
		Chaos.predict(_predicted, _traffic, _local_slot, mods)
	var freeze := Events.frozen(event, tick, _predicted)
	Drive.step(_predicted, _local_model, 0. if freeze else merged.y, 0. if freeze else merged.x, not freeze and (drift or _partner_drift), STEP, Disasters.physics(frame, mods, tick), tick - GREEN, int(track.get("timeline", 0)))
	if Events.platform(event):
		Events.platform_surface(event, tick, _predicted, track)
		return
	var course := course_for(_predicted)
	var near := Drive.road_project(_predicted, course, _near_index)
	_near_index = near.segment
	Drive.surface(_predicted, course, near, STEP, players.size() > 1)


func step(axes: Vector2, drift: bool, render_rivals := true) -> void:
	if _last_frame.is_empty() or frame.phase == "results" or _session.state != "in_room":
		return
	_age += 1
	_update_timer()
	if frame.phase != "racing":
		_update_diagnostics()
		return
	if _local_id != 0 and _predicted.finish_ms == 0:
		_drive(axes, drift)
	if render_rivals and not _history.is_empty():
		_render_rivals()
	_sync_render_tick()
	_update_diagnostics()


func _drive(axes: Vector2, drift: bool) -> void:
	axes = Crew.masked(axes, _mask)
	drift = drift and bool(_mask & Crew.DRIFT)
	if _send_in <= 0:
		var seq := _session.drive(axes.y, axes.x, drift, tune)
		if seq == 0 or _session.state != "in_room":
			return
		_sent = {"seq": seq, "tune": tune, "axes": axes.snappedf(0.001), "drift": drift}
		_send_in = SEND_TICKS
	_send_in -= 1
	_pending.append(_sent)
	if _pending.size() > MAX_PENDING:
		_pending.pop_front()
	if _age > PREDICT_TICKS:
		return
	_predict(axes, drift, _prediction_tick + 1, tune)
	_prediction_tick += 1
	# A boosted hit or a shockwave can invalidate several metres of the
	# predicted trajectory at once. Bound the visual correction per frame,
	# preserving the actual new velocity, steering and authoritative pose.
	# A head-on rebound with Bumper Cars on a 400 ms link can displace the
	# prediction by more than 30 m. If the error exceeds a car length,
	# recover a little faster so the camera does not trail the next corner.
	var limit := .26 + clampf((_position_error.length() - 4.0) * .025, 0, .28)
	_position_error -= (_position_error * 0.15).limit_length(limit)
	_angle_error -= (_angle_error * 0.20).limit_length(0.14)
	var shown: Dictionary = _visible[_local_id]
	shown.x = _predicted.x + _position_error.x
	shown.y = _predicted.y + _position_error.y
	shown.z = _predicted.z + _position_error.z
	shown.yaw = wrapf(_predicted.yaw + _angle_error.x, -PI, PI)
	shown.pitch = wrapf(_predicted.pitch + _angle_error.y, -PI, PI)
	for key in MOTION:
		shown[key] = _predicted[key]
	shown.braking = _predicted.braking
	shown.offroad = _predicted.offroad


## Velocity-constrained cubic Hermite interpolation follows acceleration and
## changes in direction. Clamp both slopes to keep each component between
## the two measured positions, even when a hit reverses the velocity.
static func _smooth_axis(a: float, b: float, va: float, vb: float, seconds: float, t: float) -> float:
	var distance := b - a
	var lo := minf(0.0, 2.0 * distance)
	var hi := maxf(0.0, 2.0 * distance)
	var from_slope := clampf(va * seconds, lo, hi) - distance
	var to_slope := distance - clampf(vb * seconds, lo, hi)
	return lerpf(a, b, t) + t * (1.0 - t) * lerpf(from_slope, to_slope, t)


func _render_rivals() -> void:
	_playhead = minf(_playhead + _rate, frame.tick + COAST_TICKS)
	while _history.size() > 1 and _history[1].tick <= _playhead:
		_history.pop_front()
	var before := _history[0]
	var after := _history[1] if _history.size() > 1 else before
	var blend := clampf((_playhead - before.tick) / maxi(1, after.tick - before.tick), 0.0, 1.0)
	var seconds := (int(after.tick) - int(before.tick)) * STEP
	var coast := maxf(0.0, _playhead - after.tick) * STEP
	for id in before.cars:
		var shown: Dictionary = _visible[id]
		var a: Dictionary = before.cars[id]
		if shown.finish_ms != 0 or a.recoveries != shown.recoveries or a.get("opposite", false) != shown.get("opposite", false):
			continue # Never interpolate across a checkpoint respawn or lap reversal.
		var b: Dictionary = after.cars[id]
		shown.y = lerpf(a.y, b.y, blend)
		if seconds > 0.0 and a.hits == b.hits:
			shown.x = _smooth_axis(a.x, b.x, a.vx, b.vx, seconds, blend)
			shown.z = _smooth_axis(a.z, b.z, a.vz, b.vz, seconds, blend)
			if a.air > 0.0 and b.air > 0.0:
				shown.y = _smooth_axis(a.y, b.y, a.vy, b.vy, seconds, blend)
		else:
			shown.x = lerpf(a.x, b.x, blend)
			shown.z = lerpf(a.z, b.z, blend)
		for key in MOTION:
			shown[key] = lerpf(a[key], b[key], blend)
		shown.yaw = lerp_angle(a.yaw, b.yaw, blend)
		shown.pitch = lerp_angle(a.pitch, b.pitch, blend)
		for key in ["braking", "offroad"]:
			shown[key] = a[key]
		if coast > 0.0:
			shown.x += a.vx * coast
			shown.z += a.vz * coast
			shown.y += a.vy * coast
			shown.yaw += (a.yaw_rate + a.spin) * coast
			if a.air > 0.0:
				var active := Disasters.physics(frame, mods, floori(_playhead))
				var gravity := Drive.LOW_GRAVITY if active & Rules.GRAVITY else Drive.GRAVITY
				if players.size() > 1 and track.get("id") == "orbit" and (int(_playhead) - GREEN) % 720 >= 360:
					gravity = minf(gravity, 15.0)
				shown.y -= 0.5 * gravity * coast * coast
				shown.vy -= gravity * coast
				shown.air += coast
			if a.fall > 0.0:
				shown.fall += coast
				shown.pitch -= 5.5 * coast
		if id in _coasted or id in _coast_errors:
			_settle_coast(shown)
		if _local_id != 0 and _visible[_local_id].finish_ms == 0:
			_align_nearby(shown)


## A late hit or sharp turn can invalidate all six extrapolated ticks. Fold
## only the discontinuity into a short decay. Keep normal travel, velocities,
## authority, buffered poses and checkpoint teleports completely unfiltered.
func _settle_coast(car: Dictionary) -> void:
	var offset: Vector3
	var angle: float
	if car.id in _coasted:
		var old: Vector4 = _coasted[car.id]
		_coasted.erase(car.id)
		offset = Vector3(old.x - car.x, old.y - car.y, old.z - car.z)
		var speed := Vector3(car.vx, car.vy, car.vz).length()
		offset = offset.move_toward(Vector3.ZERO, speed * STEP * _rate + .12)
		angle = move_toward(angle_difference(car.yaw, old.w), 0., .14)
	else:
		var error: Vector4 = _coast_errors[car.id]
		offset = Vector3(error.x, error.y, error.z)
		offset -= (offset * .2).limit_length(.34)
		angle = error.w - clampf(error.w * .22, -.16, .16)
	if offset.length_squared() < .000001 and absf(angle) < .001:
		_coast_errors.erase(car.id)
		return
	_coast_errors[car.id] = Vector4(offset.x, offset.y, offset.z, angle)
	car.x += offset.x
	car.y += offset.y
	car.z += offset.z
	car.yaw = wrapf(car.yaw + angle, -PI, PI)


func _align_nearby(rival: Dictionary) -> void:
	# The predicted driver and the interpolation buffer run on different
	# ticks. A fast car at the rear bumper can otherwise appear several
	# metres behind when the server reports a hit. Ease the nearby visual
	# forward along its velocity, leaving the server and history untouched.
	var local: Dictionary = _visible[_local_id]
	var gap := Vector2(rival.x - local.x, rival.z - local.z)
	var previous: Vector2 = _visual_offsets.get(rival.id, Vector2.ZERO)
	var velocity := Vector2(rival.vx, rival.vz)
	var relative := velocity - Vector2(local.vx, local.vz)
	var closing := smoothstep(12.0, 48.0, relative.length())
	var radius := lerpf(48.0, 78.0, closing)
	var weight := 1.0 - smoothstep(16.0, radius, gap.length())
	var lead := clampf(_prediction_tick - _playhead, 0.0, ALIGN_TICKS)
	var goal := velocity * (lead * STEP * weight)
	var scale := Drive.TINY_SCALE if mods & Rules.TINY else 1.0
	scale *= maxf(Rules.scale_for(mods, int(local.hits)), Rules.scale_for(mods, int(rival.hits)))
	# Cars sharing the same map coordinates can be on different levels.
	# Do not pull a rival on an overpass toward the driver's bumper.
	var vertical := absf(rival.y - local.y)
	if rival.fall > 0 or local.fall > 0 or vertical > 3.0 * scale:
		goal = Vector2.ZERO
	elif weight > 0 and vertical < 1.55 * scale:
		# A 250 ms link can place an oncoming car beyond our front bumper
		# before the server reports contact. Near a possible impact, preserve
		# the latest server-relative spacing instead of extrapolating through
		# the driver. Do not apply impulses or edit either simulation state.
		var advances := clampf(frame.tick - _playhead, -COAST_TICKS, MAX_DELAY_TICKS)
		var aligned := Vector2(local.x, local.z) - _server_local + velocity * (advances * STEP)
		# At a closing speed of 50 m/s a sudden correction at bumper
		# distance is too late. Ease it in on a collision course, with both
		# poses referenced to the same server tick for the approach test.
		var separation := gap + aligned
		var until := -separation.dot(relative) / maxf(0.01, relative.length_squared())
		var closest := separation + relative * clampf(until, 0.0, 1.65)
		var proximity := 1.0 - smoothstep(4.5 * scale, 12.0, closest.length())
		goal = goal.lerp(aligned * weight, proximity)
		# A collision reverses velocity in a single server tick. During the
		# impact, extrapolating the old velocity drives the rival through us.
		# Project the actual pair spacing until the buffer catches up.
		if (local.crash > 0.08 or rival.crash > 0.08) and gap.length_squared() < 144.0:
			var latest: Dictionary = _history.back().cars[rival.id]
			if latest.recoveries == rival.recoveries:
				var authoritative := Vector2(latest.x, latest.z) - _server_local
				var blend := 1.0 - smoothstep(6.0, 12.0, gap.length())
				goal = goal.lerp(authoritative - gap, blend)
	# Only align after a control acknowledgement has established our clock.
	# During a stall, freeze the existing offset along with the playhead.
	var offset := previous
	if not _held.is_empty() and _age <= COAST_TICKS:
		offset = previous.move_toward(previous.lerp(goal, 0.18), lerpf(0.12, 0.21, closing))
	_visual_offsets[rival.id] = offset
	rival.x += offset.x
	rival.z += offset.y
