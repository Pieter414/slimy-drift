extends SceneTree
## Deterministic 60 Hz client, 20 Hz server and delayed, ordered socket delivery.
## Run with --headless --path . --script res://tests/net_motion.gd.
const Race := preload("res://client/driving/online_race.gd")
const Local := preload("res://client/driving/local_race.gd")
const Crew := preload("res://client/game/crew.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const DELAY := [3, 2, 5, 1, 3, 5, 4, 2, 4, 3, 6, 2, 3, 7, 1, 3]
const BURSTS := [3, 2, 5, 1, 3, 5, 4, 2, 4, 3, 6, 2, 3, 14, 1, 3]
var _errors: Array[String] = []


class TimedRace extends "res://client/driving/online_race.gd":
	var now_ms := 0

	func _clock_us() -> int:
		return now_ms * 1000


class Link extends "res://client/network/game_session.gd":
	var now := 0
	var delays: Array
	var sent: Array[Dictionary] = []

	func _init(pattern := DELAY) -> void:
		delays = pattern
		state = "in_room"
		phase = "racing"
		track_id = "straight"
		player_id = 3
		players.assign([{"id": 3, "car": "grt", "online": true}, {"id": 6, "car": "grt", "online": true}])

	func drive(throttle: float, steer: float, handbrake: bool, _tune: int = 0) -> int:
		sequence += 1
		sent.append({"tick": now + delays[(sequence + 3) % delays.size()], "seq": sequence,
			"throttle": throttle, "steer": steer, "drift": handbrake})
		return sequence

	func deliver(packet: Dictionary) -> void:
		snapshot = packet
		snapshot_received.emit(packet)


func _initialize() -> void:
	# Isolate packet jitter from changes in speed, surface height or track design.
	Data.tracks.straight = {
		"path": PackedVector2Array([Vector2(0, 10), Vector2(0, -1500), Vector2(500, -1500), Vector2(500, 10)]),
		"heights": PackedFloat32Array([0, 0, 0, 0]), "half_width": 100.0,
		"road_accel": PackedFloat32Array([0, 0, 0, 0]),
	}
	_traffic("Jitter", DELAY, 8)
	_traffic("233 ms bursts", BURSTS, 12)
	for latency in [4, 8, 12]:
		_approaching_rival(latency)
		_crossing_rival(latency, false)
		_crossing_rival(latency, true)
		_impact_reversal(latency, Rules.GROWING)
		_impact_reversal(latency, Rules.GROWING | Rules.TINY | Rules.BUMPER)
	_bridge_recovery()
	_crew_order()
	_countdown()
	_practice_wrap()
	_rotation()
	_recovery()
	_diagnostics()
	_delivery_window()
	_curves()
	_late_reversal()
	Data.tracks.erase("straight")
	for error in _errors:
		push_error(error)
	quit(0 if _errors.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok and message not in _errors:
		_errors.append(message)


func _practice_wrap() -> void:
	var link := Link.new()
	link.phase = "practice"
	for seat in link.players:
		seat.practice = true
	var before := _packet(0, _car(3), _car(6))
	before.time_ms = 5 * Local.LAP_SECONDS * 1000 - 50
	before.remaining_ms = 5 * Local.LAP_SECONDS * 1000
	link.snapshot = before
	var race := Race.new(link)
	var after := before.duplicate(true)
	after.tick += 3
	after.time_ms = 0
	link.deliver(after)
	_check(race.frame.time_ms == 0 and race.frame.tick == after.tick, "Free drive clock stuck at wrap")
	race.step(Vector2.ZERO, false)
	_check(race.frame.time_ms > 0, "Free drive clock did not resume")
	link.free()


func _diagnostics() -> void:
	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	link.snapshot = _packet(0, local, remote)
	var race := TimedRace.new(link)
	var net: Dictionary = race.frame.net
	_check(net.age_ms == 0 and net.jitter_ms == -1 and net.gap_percent == -1 and not net.stalled, "Initial delivery metrics")
	race.now_ms = 100
	link.deliver(_packet(6, local, remote))
	_check(net.jitter_ms == 0 and net.gap_percent == 50, "Coalesced snapshots handled as jitter")
	race.now_ms = 170
	local.x += 1.0
	link.deliver(_packet(9, local, remote))
	_check(net.jitter_ms == 3 and is_equal_approx(net.correction_m, 1.0), "Delivery jitter and correction")
	race.now_ms = 420
	link.deliver(_packet(9, local, remote))
	link.deliver(_packet(8, local, remote))
	race.step(Vector2.ZERO, false)
	_check(net.age_ms == 250 and net.pending == 1 and net.stalled, "Stale or duplicate snapshot hid stall")
	_check(net.gap_percent == 33, "Stale or duplicate snapshot changed gap ratio")
	_check(net.correction_m < 1.0 and not link.snapshot.has("net"), "Metrics contaminated authority")
	race.now_ms = 440
	local.seq = link.sequence
	link.deliver(_packet(12, local, remote))
	_check(not net.stalled and net.age_ms == 0 and net.pending == 0, "Stall did not recover on acknowledgement")
	link.state = "reconnecting"
	link.state_changed.emit()
	_check(net.age_ms == -1 and net.jitter_ms == -1 and net.gap_percent == -1 and net.correction_m == 0, "Stale reconnect metrics")
	link.free()


func _delivery_window() -> void:
	var window := Race.SnapshotWindow.new()
	window.record(0, 1)
	window.record(1, 2)
	_check(window.gap_percent() == -1, "Unscheduled updates filled a broadcast slot")
	window.record(2, 4)
	window.record(4, 6)
	_check(window.gap_percent() == 50, "An off-cadence join hid a gap")
	window.record(6, 300000)
	_check(window.gap_percent() == 99, "Long suspension was not bounded")
	for i in 100:
		window.record(300000 + 3 * i, 300003 + 3 * i)
	_check(window.gap_percent() == 0, "Old diagnostics remained in the five-second window")
	_check(window.strip().size() == 25 and not window.strip().has(2), "Late samples remained on the chart")
	window.record(300300, 300303, 65.)
	_check(window.strip()[-1] == 1, "Uneven delivery stayed green")
	window.record(300303, 300309, 0.)
	_check(window.strip()[-1] == 2, "Coalescing not shown as a gap")
	window.clear()
	_check(window.strip().is_empty(), "Old network chart leaked across reconnect")

	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var tick := 0
	for period in [6, 6, 6, 6]:
		for _j in period:
			race.step(Vector2.ZERO, false)
		tick += period
		link.deliver(_packet(tick, local, remote))
	_check(race.frame.net.buffer_ms > 60 and race.frame.net.buffer_ms < 134, "Steady small gaps did not adapt the buffer")
	for i in 90:
		for _j in 3:
			race.step(Vector2.ZERO, false)
		tick += 3
		link.deliver(_packet(tick, local, remote))
	_check(race.frame.net.buffer_ms == 50, "Buffer did not recover on a steady link")
	link.free()


func _curves() -> void:
	# A car accelerates from rest for 100 ms at 10 m/s². The midpoint
	# follows the parabola rather than travelling half the final distance.
	_check(is_equal_approx(Race._smooth_axis(0, .05, 0, 1, .1, .5), .0125), "Curved velocity playback")
	for i in 101:
		var value := Race._smooth_axis(3, -2, -80, 60, .3, i * .01)
		_check(value >= -2.0 and value <= 3.0, "Rebound overshot its snapshots")
	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	remote.opposite = true
	remote.z = -8
	remote.yaw = PI
	link.deliver(_packet(3, local, remote))
	race.step(Vector2.ZERO, false)
	_check(race.frame.cars[1].z == -8 and race.frame.cars[1].yaw == PI, "Playback crossed a lap reversal")
	link.free()


func _car(id: int) -> Dictionary:
	var car := Drive.spawn(Vector2(-2 if id == 3 else 2, 0), 0)
	car.id = id
	car.seq = 0
	car.merge({"throttle": 1, "steering": 0, "handbrake": false, "held": 1, "assist": 0})
	car.vz = -Data.cars.grt.speed
	return car


func _packet(tick: int, local: Dictionary, remote: Dictionary) -> Dictionary:
	var acks: Array[int] = []
	acks.resize(Crew.MAX_PLAYERS)
	acks[local.id - 1] = local.seq
	acks[remote.id - 1] = remote.seq
	var elapsed := tick * 1000 / 60
	return {"tick": tick + Local.COUNTDOWN, "time_ms": elapsed,
		"remaining_ms": Local.LAP_SECONDS * 1000 - elapsed if elapsed >= 0 else -elapsed, "acks": acks,
		"phase": "racing", "cars": [local.duplicate(), remote.duplicate()]}


func _traffic(label: String, delays: Array, max_lag: int) -> void:
	var link := Link.new(delays)
	var local := _car(3)
	var remote := _car(6)
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var packets: Array[Dictionary] = []
	var travel: float = Data.cars.grt.speed * Race.STEP
	var errors := Vector2.ZERO
	var peaks := Vector2.ZERO
	var previous := Vector2.ZERO
	var lead := Vector2.ZERO
	var previous_time := 0
	for tick in range(1, 661):
		link.now = tick
		while not link.sent.is_empty() and link.sent.front().tick <= tick:
			local.seq = link.sent.pop_front().seq
		local.z = -tick * travel
		remote.z = local.z
		if tick % 3 == 0:
			var delay: int = delays[(tick / 3) % delays.size()]
			packets.append({"due": tick + delay, "data": _packet(tick, local, remote)})
		# Multiple snapshots can arrive together after a blocked WebSocket read.
		var latest := {}
		while not packets.is_empty() and packets.front().due <= tick:
			latest = packets.pop_front().data
		if not latest.is_empty():
			link.deliver(latest)
		race.step(Vector2.DOWN, false)
		var pos := Vector2(race.frame.cars[0].z, race.frame.cars[1].z)
		if tick > 60:
			var error := (previous - pos - Vector2.ONE * travel).abs()
			errors += error
			peaks = peaks.max(error)
			lead += (Vector2.ONE * local.z - pos) / travel
			_check(race.frame.time_ms >= previous_time, "Clock moved backward on a delayed snapshot")
		previous_time = race.frame.time_ms
		previous = pos
	print(label, " local / remote per-step error in meters, mean ", errors / 600.0,
		", peak ", peaks, ", mean lead in ticks ", lead / 600.0)
	_check(link.sequence == 220, "Expected one input every third tick")
	_check(errors.x / 600.0 < 0.025 and errors.y / 600.0 < 0.025, "Unsteady motion under jitter")
	_check(peaks.x < travel * 0.30 and peaks.y < travel * 0.30, "Visible speed spike")
	_check(absf(lead.x / 600.0) < 6 and absf(lead.y / 600.0) < max_lag, "Cars drifted off the server timeline")
	link.free()


## A blocked socket hid a bumper hit for 200 ms. When the read resumes,
## coast and the new authoritative trajectory can be several metres apart.
func _late_reversal() -> void:
	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	remote.x = 96.
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var peak := 0.
	var previous := Vector2(remote.x, remote.z)
	for tick in range(1, 80):
		remote.vz = Data.cars.grt.speed
		remote.z = tick * remote.vz / 60.
		remote.hits = 1
		remote.yaw = PI * .52
		local.z = -remote.z
		if tick >= 12 and tick % 3 == 0:
			local.seq = link.sequence
			link.deliver(_packet(tick, local, remote))
		race.step(Vector2.DOWN, false)
		var current: Dictionary = race.frame.cars[1]
		var pos := Vector2(current.x, current.z)
		peak = maxf(peak, previous.distance_to(pos))
		previous = pos
	var residual: float = absf(previous.y - (race._playhead - Race.GREEN) * remote.vz / 60.)
	print("200 ms blocked impact, peak rival step %.3f m, residual %.3f m" % [peak, residual])
	_check(peak < 1.05 and residual < .01, "Rival teleported after late impact or stayed behind")
	remote.recoveries += 1
	remote.x = -60.
	link.deliver(_packet(81, local, remote))
	race.step(Vector2.DOWN, false)
	_check(race.frame.cars[1].x == -60., "Smoothed through a respawn")
	link.free()


func _approaching_rival(latency: int) -> void:
	# At high speed, showing an opponent several frames behind the predicted
	# car can put a bumper hit outside the camera, even on a stable connection.
	var link := Link.new([latency])
	var local := _car(3)
	var remote := _car(6)
	const CONTACT := 120
	remote.x = local.x
	remote.z = 20.6
	local.vz = -18.0
	remote.vz = -26.0
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var queued := {}
	var gap := 0.0
	for tick in range(1, CONTACT + latency + 1):
		link.now = tick
		while not link.sent.is_empty() and link.sent.front().tick <= tick:
			local.seq = link.sent.pop_front().seq
		local.z = local.vz * tick * Race.STEP
		remote.z = 20.6 + remote.vz * tick * Race.STEP
		if tick == CONTACT:
			local.crash = 0.9
			remote.crash = 0.9
		if tick % 3 == 0:
			queued[tick + latency] = _packet(tick, local, remote)
		if queued.has(tick):
			link.deliver(queued[tick])
		race.step(Vector2.ZERO, false)
		if tick == CONTACT + latency - 1:
			gap = race.frame.cars[1].z - race.frame.cars[0].z
	print("Fast chaser before impact at %.0f ms RTT: %.2f m" % [latency * Race.STEP * 2000, gap])
	_check(gap > 3.0 and gap < 5.8, "A fast chaser was hidden or passed through the car before impact")
	_check(race.frame.cars[0].crash > 0 and race.frame.cars[1].crash > 0, "Split impact feedback")
	_check(is_equal_approx(link.snapshot.cars[1].z, remote.z - remote.vz * Race.STEP * latency),
		"Rendering changed a server location")
	# Freeze the accumulated correction with the opponent if packets stop
	# immediately after impact. A fading offset would look like a second hit.
	for i in 18:
		race.step(Vector2.ZERO, false)
	var parked := Vector2(race.frame.cars[1].x, race.frame.cars[1].z)
	for i in 24:
		race.step(Vector2.ZERO, false)
	_check(parked == Vector2(race.frame.cars[1].x, race.frame.cars[1].z), "Chaser moved during a stall")
	link.free()


func _crossing_rival(latency: int, sideways: bool) -> void:
	# The approach to a head-on or side impact must not carry the other
	# driver through the predicted car before the authoritative crash.
	var link := Link.new([latency])
	var local := _car(3)
	var remote := _car(6)
	local.vz = -26.0
	remote.vx = 26.0 if sideways else 0.0
	remote.vz = 0.0 if sideways else 26.0
	remote.yaw = -PI * 0.5 if sideways else PI
	const CONTACT := 120
	var axis := Vector2.LEFT if sideways else Vector2.UP
	var origin := Vector2(local.x, local.vz * CONTACT * Race.STEP)
	origin += axis * (3.0 if sideways else 4.0)
	origin -= Vector2(remote.vx, remote.vz) * (CONTACT * Race.STEP)
	remote.x = origin.x
	remote.z = origin.y
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var queued := {}
	var before := 0.0
	var closest := INF
	var previous := Vector2.ZERO
	var speed := 0.0
	for tick in range(1, CONTACT + latency + 1):
		link.now = tick
		while not link.sent.is_empty() and link.sent.front().tick <= tick:
			local.seq = link.sent.pop_front().seq
		local.z = local.vz * tick * Race.STEP
		remote.z = origin.y + remote.vz * tick * Race.STEP
		remote.x = origin.x + remote.vx * tick * Race.STEP
		if tick == CONTACT:
			local.crash = 0.9
			remote.crash = 0.9
		if tick % 3 == 0:
			queued[tick + latency] = _packet(tick, local, remote)
		if queued.has(tick):
			link.deliver(queued[tick])
		race.step(Vector2.ZERO, false)
		var mine: Dictionary = race.frame.cars[0]
		var other: Dictionary = race.frame.cars[1]
		var pos := Vector2(other.x, other.z)
		if tick > 60:
			speed = maxf(speed, pos.distance_to(previous))
		previous = pos
		var gap := axis.dot(pos - Vector2(mine.x, mine.z))
		closest = minf(gap, closest)
		if tick == CONTACT + latency - 1:
			before = gap
	var label := "Side" if sideways else "Oncoming"
	print("%s %.0f ms RTT, before impact %.2f m, minimum gap %.2f m, peak step %.2f m" % [
		label, latency * Race.STEP * 2000, before, closest, speed,
	])
	_check(closest >= (1.8 if sideways else 2.8) and before < 8.0, label + " collision out of sync")
	_check(speed < 0.69, label + " alignment introduced a speed spike")
	link.free()


func _countdown() -> void:
	var local := _car(3)
	var remote := _car(6)
	for seconds in [1, 3, 5]:
		var link := Link.new()
		link.options.start_rules = {"countdown": seconds}
		var first: int = -seconds * 60
		link.snapshot = _packet(first - 3, local, remote)
		link.snapshot.phase = "intro" if first <= -180 else "countdown"
		var race := Race.new(link)
		_check(race.frame.phase == "intro", "flyover until custom countdown")
		var start := _packet(first, local, remote)
		start.phase = "intro" if first < -180 else "countdown"
		link.deliver(start)
		_check(race.frame.phase == "countdown" and race.frame.time_ms == -seconds * 1000, "first visible beat")
		for i in 7:
			race.step(Vector2.DOWN, false)
		var before := int(race.frame.time_ms)
		var late := _packet(first + 3, local, remote)
		late.phase = start.phase
		link.deliver(late)
		_check(race.frame.time_ms >= before and link.sequence == 0, "Repeated a countdown beat")
		link.deliver(_packet(0, local, remote))
		_check(race.frame.phase == "racing" and race.frame.time_ms == 0, "same authoritative start")
		link.free()


func _impact_reversal(latency: int, flags: int) -> void:
	# The server applies a real collision to a large bus and a light chair.
	# Its outgoing velocities can reverse direction between two snapshots.
	var link := Link.new([latency])
	link.options = Rules.DEFAULT.duplicate()
	link.options.mods = flags
	link.players[0].car = "chair"
	link.players[1].car = "bus"
	var local := _car(3)
	var other := _car(6)
	local.z = -120
	other.x = local.x
	other.z = -215
	other.yaw = PI
	local.vz = -24.0
	other.vz = 24.0
	local.hits = 2
	other.hits = 5
	link.snapshot = _packet(0, local, other)
	var race := Race.new(link)
	var queued := {}
	var contact := 0
	var minimum := INF
	var peak_adjustment := 0.0
	var previous := Vector2(local.x, local.z)
	for tick in range(1, 235):
		link.now = tick
		while not link.sent.is_empty() and link.sent.front().tick <= tick:
			local.seq = link.sent.pop_front().seq
		Drive.step(local, Data.cars.chair, 0, 0, false, Race.STEP, flags, tick)
		Drive.step(other, Data.cars.bus, 0, 0, false, Race.STEP, flags, tick)
		if Drive.collide(local, other) > 0:
			contact = tick
		if tick % 3 == 0:
			queued[tick + latency] = _packet(tick, local, other)
		if queued.has(tick):
			link.deliver(queued[tick])
		race.step(Vector2.ZERO, false)
		var me: Dictionary = race.frame.cars[0]
		var them: Dictionary = race.frame.cars[1]
		var position := Vector2(me.x, me.z)
		var delta := Vector2(them.x, them.z) - position
		var adjustment := (position - previous - Vector2(me.vx, me.vz) * Race.STEP).length()
		peak_adjustment = maxf(peak_adjustment, adjustment)
		previous = position
		minimum = minf(minimum, delta.length())
	var scale := Drive.TINY_SCALE if flags & Rules.TINY else 1.0
	print("Post-hit reversal at %d ticks, mask %d: contact %d, gap %.2fm, adjustment %.2fm, residual %.2fm" % [
		latency, flags, contact, minimum, peak_adjustment, race._position_error.length()])
	_check(contact > 0 and minimum > 3.0 * scale, "Rebound drove the bus through the chair")
	_check(peak_adjustment <= .55 and race._position_error.length() < 0.2, "Post-impact correction failed to settle")
	link.free()


func _crew_order() -> void:
	var link := Link.new()
	link.options = Rules.DEFAULT.duplicate()
	link.options.mods = Rules.SHARED_FATE | Rules.MUSICAL_CARS
	link.players[1].car = "bus"
	var me := _car(3)
	var rival := _car(6)
	me.lap = 2
	me.vz = 0.0
	rival.x = me.x + 14.0
	rival.vz = 0.0
	link.snapshot = _packet(120, me, rival)
	link.snapshot.cars.reverse()
	var race := Race.new(link)
	race.step(Vector2.ZERO, false)
	_check(race._predicted.mass == Data.cars.bus.mass and race._predicted.vx > 0,
		"Reordered sparse IDs changed the rope or lap model")
	link.players[1].online = false
	link.state_changed.emit()
	link.deliver(_packet(123, me, rival))
	race.step(Vector2.ZERO, false)
	_check(race._predicted.vx == 0, "Disconnected car still pulled the predicted driver")
	link.free()


func _bridge_recovery() -> void:
	var link := Link.new()
	link.track_id = "port"
	var track: Dictionary = Data.tracks.port
	var h: Dictionary = track.hazards.filter(func(item): return item.kind == "bridge")[0]
	var elapsed := int(h.period * 1.5 - h.phase)
	var local := _car(3)
	var rival := _car(6)
	var index := int(h.index) + 1
	local.x = track.path[index].x
	local.z = track.path[index].y
	local.y = track.heights[index]
	local.vz = 0.0
	local._gates = 2
	local.gate = 2
	rival.vz = 0.0
	link.snapshot = _packet(elapsed, local, rival)
	var race := Race.new(link)
	for tick in range(1, 103):
		Drive.step(local, Data.cars.grt, 0, 0, false, Race.STEP, 0, elapsed + tick)
		var road := Drive.road_project(local, track)
		Drive.surface(local, track, road, Race.STEP, true)
		if local.fall >= Drive.FALL_TIME:
			Drive.reset_car(local, track, true)
		if tick % 3 == 0:
			local.seq = link.sequence
			link.deliver(_packet(elapsed + tick, local, rival))
		race.step(Vector2.ZERO, false)
		if tick == 1:
			_check(race.frame.cars[0].fall > 0, "Predicted driver floated above an open bridge")
		_check(race.frame.render_tick == race._prediction_tick, "Hazard clock diverged from the predicted driver")
	var shown: Dictionary = race.frame.cars[0]
	_check(shown.recoveries == 1 and shown.fall == 0 and shown.protect > 0, "Bridge recovery not synchronized")
	_check(Vector2(shown.x, shown.z).distance_to(Vector2(local.x, local.z)) < .05 and absf(shown.y - local.y) < .05,
		"Prediction visually eased across a checkpoint reset")
	link.free()


func _rotation() -> void:
	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	for s in [local, remote]:
		s.air = 0.2
		s.fall = 0.2
		s.y = 8.0
		s.yaw = PI - 0.4
		s.pitch = -PI + 0.4
		s.spin = 7.5
	link.snapshot = _packet(0, local, remote)
	var race := Race.new(link)
	var hits := [0, 0]
	for tick in range(1, 37):
		var prev: Array = race.frame.cars.duplicate(true)
		for s in [local, remote]:
			Drive.step(s, Data.cars.grt, 0, 0, false, Race.STEP)
			Drive.surface(s, race.track, Drive.nearest(s, race.track.path), Race.STEP)
			if tick == 3:
				s.crash = 0.85
				s.protect = 0.5
				s.stun = 0.25
				s.hits = 1
		if tick == 12:
			# Correct an unpredicted displacement without teleporting on receipt.
			local.x += 2.0
			local.y += 0.65
			local.yaw += 0.28
			local.pitch += 0.24
		if tick % 3 == 0:
			local.seq = link.sequence
			var packet := _packet(tick, local, remote)
			link.deliver(packet)
			link.deliver(packet) # Same-tick roster notification.
		race.step(Vector2.ZERO, false)
		for i in 2:
			var s: Dictionary = race.frame.cars[i]
			_check(absf(prev[i].x - s.x) < 0.35, "Correction teleported the driver")
			_check(absf(angle_difference(prev[i].yaw, s.yaw)) < 0.20, "Yaw jumped at wrap")
			_check(absf(angle_difference(prev[i].pitch, s.pitch)) < 0.20, "Pitch jumped at wrap")
			_check(absf(prev[i].y - s.y) < 0.3 and s.fall >= prev[i].fall, "Airborne motion jumped")
			_check(s.stun <= prev[i].stun or prev[i].hits == 0 or prev[i].crash == 0, "Stun restarted")
			if s.crash > prev[i].crash + 0.08:
				hits[i] += 1
	_check(hits == [1, 1], "Duplicate or lost collision event")
	_check(absf(race.frame.cars[0].x - local.x) < 0.05, "Reconciliation failed to converge")
	_check(link.snapshot.cars[0].z == local.z, "Prediction modified a server snapshot")
	link.free()


func _recovery() -> void:
	var link := Link.new()
	var local := _car(3)
	var remote := _car(6)
	var original := _packet(0, local, remote)
	link.snapshot = original
	var race := Race.new(link)
	var driver: Dictionary = race.frame.cars[0]
	var rival: Dictionary = race.frame.cars[1]
	race.step(Vector2(1, 1), true)
	_check(driver.steer > 0 and driver.yaw < 0 and driver.braking, "Steering waited for a round trip")
	for i in 45:
		race.step(Vector2.DOWN, false)
	_check(race._pending.size() <= 24, "Unbounded input history during stall")
	var parked := Vector2(driver.z, rival.z)
	race.step(Vector2.DOWN, false)
	_check(parked == Vector2(driver.z, rival.z), "Cars coasted indefinitely on a stalled connection")
	var speed: float = Data.cars.grt.speed
	_check(absf(driver.z) <= speed * 0.25 + 0.1, "Predicted beyond 250 ms")
	_check(absf(rival.z) <= speed * 0.1 + 0.1, "Extrapolated beyond 100 ms")
	for s in [local, remote]:
		s.z = -90.0
		s.vz = 0.0
		s.recoveries = 1
	link.deliver(_packet(48, local, remote))
	link.deliver(original)
	race.step(Vector2.ZERO, false)
	_check(driver.z == -90 and rival.z == -90 and driver.recoveries == 1, "Stale packet undid reset")
	for s in [local, remote]:
		s.z = -120.0
		s.recoveries += 1
	link.deliver(_packet(51, local, remote))
	race.step(Vector2.ZERO, false)
	_check(driver.z == -120 and rival.z == -120, "Interpolated through a checkpoint recovery")
	link.state = "reconnecting"
	link.state_changed.emit()
	link.state = "in_room"
	link.state_changed.emit()
	var sequence := link.sequence
	race.step(Vector2.DOWN, false)
	_check(sequence == link.sequence, "Input sent before resumed snapshot")
	local.z = -140.0
	link.deliver(_packet(100, local, remote))
	_check(driver.z == local.z and driver.steer == 0, "Resume carried stale prediction")
	local.finish_ms = 5050
	local.place = 2
	race._visual_offsets[remote.id] = Vector2(0, -1.4)
	link.deliver(_packet(103, local, remote))
	race.step(Vector2.DOWN, false)
	_check(race._visual_offsets.is_empty() and rival.z == remote.z, "Spectator inherited a bumper offset")
	var results := _packet(106, local, remote)
	results.phase = "results"
	results.remaining_ms = 0
	link.deliver(results)
	race.step(Vector2.DOWN, false)
	_check(driver.place == 2 and driver.finish_ms == 5050 and driver.z == local.z, "Results diverged")
	_check(link.sequence == sequence, "Sent input after finish")
	link.free()
