extends Node3D
## Both game modes expose the same 60 Hz frame. Only the room server can
## resolve hits, advance checkpoints or decide the finish order online.
signal quit_race
signal retry
signal settings_requested
signal results_started

const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const LocalRace := preload("res://client/driving/local_race.gd")
const OnlineRace := preload("res://client/driving/online_race.gd")
const Ghost := preload("res://client/driving/ghost.gd")
const Circuit := preload("res://client/world/circuit.gd")
const UI := preload("res://client/ui/widgets.gd")
const STEP := 1.0 / 60.0

var online := false
var circuit: Circuit
var _sim: RefCounted
var _roster := {}
var _id := 1
var _driver: Dictionary
var _ghost: Ghost
var _paused := false
var _results := false
var _finished := false
var _record := false
var _lap := 1
var _penalty := 0
var _hits := 0
var _gate := 0
var _air := false
var _fall := false
var _count := 4
var _wrong_time := 0.0
var _next_horn_ms := 0


func _ready() -> void:
	if online:
		_id = GameSession.team_id()
		_sim = OnlineRace.new(GameSession)
		GameSession.horn_received.connect(_rival_horn)
		GameSession.state_changed.connect(_sync_crew)
	else:
		var player := {
			"id": _id, "online": true, "car": Profile.model, "paint": Profile.paint,
			"name": Profile.driver_name if not Profile.driver_name.is_empty() else "You",
		}
		_sim = LocalRace.new(Data.tracks[Profile.track], Profile.laps, player,
			Profile.rivals, Profile.difficulty, Profile.adaptive)
	for p in _sim.players:
		_roster[p.id] = p
	for s in _sim.frame.cars:
		if s.id == _id:
			_driver = s
	var cold := circuit == null
	if cold:
		circuit = Circuit.new()
	circuit.name = "Circuit"
	add_child(circuit)
	if cold:
		circuit.build(_sim.track, Profile.quality)
	circuit.set_next_gate(_gate)
	$Fleet.setup(_sim.track, _sim.players, circuit)
	$Fleet.hit.connect(_impact)
	$Fleet.landed.connect(_landed)
	if not online and not _sim.adaptive:
		_ghost = Ghost.new(_sim.track.id, _sim.laps)
		if Profile.persistent and _roster.size() == 1 and _ghost.read():
			$Fleet.add_ghost(_ghost.model)
	%HUD.setup(_sim.track, _sim.laps, _sim.players)
	%HUD.driver = _driver
	%HUD.frame = _sim.frame
	%HUD.mirror = $Mirror.get_texture()
	if online:
		%HUD.online = true
		%HUD.shared = GameSession.mode != "classic"
		%HUD.ping_ms = GameSession.ping_ms
		GameSession.ping_changed.connect(%HUD.set_ping)
		_sync_crew()
	%Controls.recover.connect(_recover)
	%Controls.honk.connect(_honk)
	%Controls.switch_camera.connect(_cycle)
	%View.pressed.connect(_cycle)
	%Pause.pressed.connect(toggle_pause)
	for tool in [%View, %Pause]:
		for state in ["normal", "hover", "pressed"]:
			var color := Color(0.11, 0.075, 0.23, 0.85) if state == "normal" else UI.PURPLE
			tool.add_theme_stylebox_override(state, UI.shape(color, 17))
	%Panel.resume.connect(toggle_pause)
	%Panel.leave.connect(quit_race.emit)
	%Panel.retry.connect(retry.emit)
	%Panel.options.connect(settings_requested.emit)
	Profile.changed.connect(_quality)
	Sound.begin_race(_sim.track.id, _roster[_id].car)
	_visuals(STEP)
	reset_physics_interpolation()


func _quality() -> void:
	circuit.set_quality(Profile.quality)
	$Mirror.configure()


func _sync_crew() -> void:
	if _results or is_queued_for_deletion():
		return
	var mask := GameSession.control_mask()
	if GameSession.state == "in_room" and GameSession.phase != "lobby" and %HUD.shared:
		var previous: int = %Controls.actions
		if previous != mask and previous != 0 and %HUD.actions != 0:
			%HUD.notify("Taking over!" if (mask & ~previous) else "Crew back!", 1.5, UI.MINT)
	%Controls.set_actions(mask)
	%HUD.actions = mask


func _recover() -> void:
	if not _paused and not _finished and _sim.frame.phase == "racing" and %Controls.actions & Crew.RECOVER:
		_sim.reset_car()


func _honk() -> void:
	var now := Time.get_ticks_msec()
	if _paused or _finished or _results or now < _next_horn_ms:
		return
	_next_horn_ms = now + 1000
	Sound.horn(_roster[_id].car)
	if online:
		GameSession.honk()


func _rival_horn(seat: int) -> void:
	var id := GameSession.team_id(seat)
	if _paused or _finished or _results or id not in _roster:
		return
	if id == _id:
		Sound.horn(_roster[id].car)
		return
	var local: Node3D = $Fleet.vehicles[_id]
	var rival: Node3D = $Fleet.vehicles[id]
	Sound.horn(_roster[id].car, rival.global_position - local.global_position, $Chase.global_basis.x)


func _cycle() -> void:
	Profile.camera = (Profile.camera + 1) % 3
	Profile.update()
	%HUD.notify(["Chase", "Close", "Wide"][Profile.camera], 0.72)


func pause_on_focus_loss() -> void:
	if not _paused and not _results and not online:
		toggle_pause()


func toggle_pause() -> void:
	if _results:
		return
	_paused = not _paused
	if _paused:
		$Mirror.stop()
		%Panel.pause(online, _sim.track.name)
	else:
		%Panel.hide()
	%Tools.visible = not _paused
	%Controls.enable(not _paused and not _finished)
	Sound.pause_mix(_paused)


func show_notice(message: String) -> void:
	%HUD.notify(message, 2.5)


func _physics_process(dt: float) -> void:
	if _results or (_paused and not online):
		return
	%Controls.poll()
	_sim.step(%Controls.axes, %Controls.drifting)
	_visuals(dt)
	_events()
	if _sim.frame.phase == "results":
		_show_results()


func _visuals(dt: float) -> void:
	for s in _sim.frame.cars:
		$Fleet.move_car(s, dt, s.id == _id)
	circuit.props.step(dt)
	var local: Node3D = $Fleet.vehicles[_id]
	var surface: Dictionary = $Fleet.road[_id]
	var velocity := Vector2(_driver.vx, _driver.vz)
	var speed := velocity.length()
	var forward := Vector2(-sin(_driver.yaw), -cos(_driver.yaw))
	var gear := Sound.gear_for(speed, _roster[_id].car)
	var focus := local.global_position
	if _driver.fall > 0:
		focus += local.global_basis.y * $Fleet.CENTER_HEIGHT
	$Chase.follow(_driver, focus, surface.grade, dt, %Controls.rear, _sim.frame.cars)
	$Chase.limit_to_road(_sim.track, surface.segment)
	%HUD.show_mirror = Profile.mirror and not %Controls.rear and not _paused and not _finished
	if %HUD.show_mirror:
		$Mirror.follow(_driver, focus, surface.grade, dt)
	else:
		$Mirror.stop()
	if _driver.penalty_ms != _penalty:
		$Chase.reset_physics_interpolation()
	if _ghost and not _finished:
		var ms: int = _sim.frame.time_ms
		if _driver.finish_ms > 0:
			ms = int(_driver.finish_ms - _driver.penalty_ms)
		_ghost.record(_driver, ms)
		if _roster.size() == 1:
			$Fleet.move_ghost(_ghost.at(ms + int(_driver.penalty_ms)), _driver)
	_wrong_time = _wrong_time + dt if velocity.dot(surface.tangent) < -3.0 else 0.0
	%HUD.wrong = _wrong_time > 0.42
	%HUD.reconnecting = online and GameSession.state == "reconnecting"
	%HUD.speed = roundi(speed * 3.6)
	%HUD.approach(surface, velocity)
	var path: PackedVector2Array = _sim.track.path
	var next := path[int(_driver.gate) * (path.size() / 8)]
	%HUD.distance = roundi(Vector2(_driver.x, _driver.z).distance_to(next))
	%HUD.gear = -1 if velocity.dot(forward) < -0.6 else gear
	_tags(local)
	if not _paused and not _finished:
		var pedal: float = %Controls.axes.y
		if %HUD.shared:
			pedal = _driver.get("throttle", 0.0)
		Sound.driving(dt, speed, pedal, _driver.drifting, gear)
		Sound.rivals(dt, _driver, _sim.frame.cars, _roster, $Chase.global_basis.x)


func _tags(local: Node3D) -> void:
	%HUD.tags.clear()
	for id in _roster:
		if id == _id:
			continue
		var rival: Node3D = $Fleet.vehicles[id]
		var above := rival.global_position + Vector3.UP * 2.95
		# Only hide the name tag. A car closing from behind must stay
		# visible to both cameras throughout the entire contact.
		var away := rival.global_position - local.global_position
		if not rival.visible or away.dot($Chase.global_basis.z) > 1.7:
			continue
		if away.length_squared() > 56.0 * 56.0 or not $Chase.is_position_in_frustum(above):
			continue
		var screen: Vector2 = $Chase.unproject_position(above)
		if screen.y < 98 or screen.y > %HUD.size.y - 90 or absf(screen.x - %HUD.size.x * 0.5) > %HUD.size.x * 0.5 - 45:
			continue
		var text: String = _roster[id].name if _roster[id].online else "Offline"
		if text.length() > 24:
			text = text.left(23) + "…"
		%HUD.tags.append({"id": id, "text": text, "pos": screen})


func _impact(id: int, power: float) -> void:
	if id == _id:
		$Chase.hit(power)
		Sound.effect("crash", 0.35 + power * 0.64, 1.2 - power * 0.45)
		if power >= 0.45:
			Sound.effect("splat", 0.78, 1.05 + power * 0.35)
	elif $Fleet.vehicles[_id].position.distance_squared_to($Fleet.vehicles[id].position) < 24.0 * 24.0:
		Sound.effect("crash", power * 0.42, 0.93)


func _landed(id: int, power: float) -> void:
	if id == _id:
		$Chase.hit(power * 0.48)
		Sound.effect("landing", power * 0.82)


func _events() -> void:
	var frame: Dictionary = _sim.frame
	var number := maxi(1, ceili(-frame.time_ms / 1000.0)) if frame.phase == "countdown" else 0
	if number != _count:
		if number > 0 or frame.time_ms < 850:
			Sound.effect("tick" if number > 0 else "go")
		_count = number
	if _driver.gate != _gate:
		_gate = _driver.gate
		circuit.set_next_gate(_gate)
		if _driver.lap == _lap and frame.time_ms > 850:
			Sound.effect("ring", 0.55, 1.0 + _gate * 0.052)
	if _driver.fall > 0 and not _fall:
		Sound.effect("drop", 0.73)
	elif _driver.air > 0 and not _air:
		Sound.effect("spring", 0.59)
	_fall = _driver.fall > 0
	_air = _driver.air > 0
	if _driver.lap > _lap:
		_lap = _driver.lap
		%HUD.notify("Final lap!" if _lap == _sim.laps else "Lap %d" % _lap, 1.45, UI.MINT)
		Sound.effect("lap")
	if _driver.hits > _hits:
		_hits = _driver.hits
		%HUD.notify("SPLAT!", 0.82)
	if _driver.penalty_ms != _penalty:
		_penalty = _driver.penalty_ms
		%HUD.notify("Back to checkpoint   +2s", 1.35)
	if _driver.finish_ms != 0 and not _finished:
		_finished = true
		circuit.set_next_gate(-1)
		%Controls.enable(false)
		Sound.pause_mix(true)
		Sound.effect("finish")
		if not online:
			_record = Profile.record_result(_sim.track.id, _sim.laps, _driver.finish_ms, _sim.adaptive)
			if _record and _ghost and Profile.persistent:
				_ghost.write(_roster[_id].car)


func _show_results() -> void:
	_results = true
	$Mirror.stop()
	results_started.emit()
	%HUD.hide()
	%Tools.hide()
	%Controls.enable(false)
	%Panel.results(_sim.frame, _driver, _roster, online, _record)
