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
const FlightCard := preload("res://client/ui/flight_card.gd")
const WatchBar := preload("res://client/ui/watch_bar.gd")
const STEP := 1.0 / 60.0

var online := false
var circuit: Circuit
var _sim: RefCounted
var _roster := {}
var _id := 1
var _driver: Dictionary
var _view: Dictionary
var _flight := FlightCard.new()
var _watch := WatchBar.new()
var _last_targets: Array[int] = []
var _ghost: Ghost
var _paused := false
var _results := false
var _finished := false
var _record := false
var _lap := 1
var _recoveries := 0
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
	_view = _driver
	$Canvas.add_child(_flight)
	$Canvas.add_child(_watch)
	$Canvas.move_child(%Panel, -1)
	_flight.setup(self, _sim.track, _sim.laps, online)
	_flight.skip_requested.connect(_skip_intro)
	_flight.pause_requested.connect(toggle_pause)
	_watch.cycle_requested.connect(_switch_target)
	_watch.fast_requested.connect(_toggle_fast)
	_watch.get_viewport().size_changed.connect(_refresh_watch)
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
	%HUD.local_id = _id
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
	sync_input()
	_visuals(STEP)
	reset_physics_interpolation()


func sync_input() -> void:
	var on_grid: bool = _sim.frame.phase != "intro" and not _results
	%Controls.enable(on_grid and not _paused and not _finished)
	%Tools.visible = on_grid and not _paused
	%HUD.visible = on_grid
	_watch.visible = on_grid and not _paused and _view.id != _id


func _input(event: InputEvent) -> void:
	if _paused or _results or not is_physics_processing() or not event.is_pressed() or event.is_echo():
		return
	if _sim.frame.phase == "intro":
		var pad_skip: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A
		if not online and (event.is_action_pressed("ui_accept") or pad_skip):
			get_viewport().set_input_as_handled()
			_skip_intro()
		return
	if _view.id == _id:
		return
	var direction := 0
	if event is InputEventKey:
		if event.keycode in [KEY_LEFT, Profile.keys.left]:
			direction = -1
		elif event.keycode in [KEY_RIGHT, Profile.keys.right]:
			direction = 1
		elif event.keycode == Profile.keys.camera:
			_cycle()
		elif event.keycode == KEY_SPACE and not online:
			_toggle_fast()
	if event is InputEventJoypadButton:
		if event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER]:
			direction = -1
		elif event.button_index in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER]:
			direction = 1
		elif event.button_index == JOY_BUTTON_A and not online:
			_toggle_fast()
		elif event.button_index == JOY_BUTTON_X:
			_cycle()
	if direction:
		get_viewport().set_input_as_handled()
		_switch_target(direction)


func _skip_intro() -> void:
	if online or _paused or _sim.frame.phase != "intro":
		return
	_sim.skip_intro()
	_visuals(STEP)


func _toggle_fast() -> void:
	if not online and _finished and not _results:
		_sim.fast_finish = not _sim.fast_finish
		_refresh_watch()


func _refresh_watch() -> void:
	if _results or _view.is_empty() or _view.id == _id:
		return
	_watch.follow(_driver, %HUD.display_name(_view.id), _last_targets.size(), online, not online and _sim.fast_finish)
	_watch.visible = not _paused


func _switch_target(direction := 0) -> void:
	if not _finished or _results or _sim.frame.phase != "racing":
		return
	var targets: Array[int] = []
	var next_car: Dictionary
	for car in _sim.frame.cars:
		if car.finish_ms != 0 or not _roster[car.id].online:
			continue
		targets.append(car.id)
		if next_car.is_empty() or car.place < next_car.place:
			next_car = car
	if targets.is_empty():
		# The room can wait for reconnects. Never leave a disconnected
		# driver's name, engine or camera selected during that interval.
		if _view.id != _id:
			_last_targets.clear()
			_view = _driver
			%HUD.driver = _driver
			%HUD.spectating = false
			_watch.hide()
			circuit.set_next_gate(-1)
			Sound.silence_car()
		return
	var current := targets.find(_view.id)
	if current >= 0:
		if not direction and _last_targets == targets:
			return
		var target := targets[posmod(current + direction, targets.size())]
		for car in _sim.frame.cars:
			if car.id == target:
				next_car = car
				break
	_last_targets = targets
	if _view.id != next_car.id:
		_view = next_car
		%HUD.driver = _view
		%HUD.spectating = true
		%HUD.notify("", 0)
		_wrong_time = 0
		_gate = _view.gate
		circuit.set_next_gate(_gate)
		Sound.follow_car(_roster[_view.id].car)
	_refresh_watch()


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
	if _paused or _finished or _results or _sim.frame.phase == "intro" or now < _next_horn_ms:
		return
	_next_horn_ms = now + 1000
	Sound.horn(_roster[_id].car)
	if online:
		GameSession.honk()


func _rival_horn(seat: int) -> void:
	var id := GameSession.team_id(seat)
	if _paused or _results or id not in _roster:
		return
	if id == _view.id:
		Sound.horn(_roster[id].car)
		return
	var local: Node3D = $Fleet.vehicles[_view.id]
	var rival: Node3D = $Fleet.vehicles[id]
	Sound.horn(_roster[id].car, rival.global_position - local.global_position, $Chase.global_basis.x, id)


func _cycle() -> void:
	Profile.camera = (Profile.camera + 1) % 3
	Profile.update()
	%HUD.notify(["Chase", "Close", "Wide"][Profile.camera], 0.72)


func pause_on_focus_loss() -> void:
	if not _paused and not _results and not online:
		toggle_pause()


func toggle_pause() -> void:
	if _results:
		%Panel.stay()
		return
	_paused = not _paused
	if _paused:
		$Mirror.stop()
		%Panel.pause(online, _sim.track.name)
	else:
		%Panel.hide()
	sync_input()
	Sound.pause_mix(_paused)


func show_notice(message: String) -> void:
	%HUD.notify(message, 2.5)


func _physics_process(dt: float) -> void:
	if _results or (_paused and not online):
		return
	%Controls.poll()
	_sim.step(%Controls.axes, %Controls.drifting)
	if _finished:
		_switch_target()
	_visuals(dt)
	_events()
	if _sim.frame.phase == "results":
		_show_results()


func _visuals(dt: float) -> void:
	for s in _sim.frame.cars:
		$Fleet.move_car(s, dt, s.id == _view.id)
	circuit.props.step(dt)
	if _sim.frame.phase == "intro":
		_flight.travel(_sim.frame.time_ms)
		return
	if _flight.visible:
		_flight.finish($Chase)
		sync_input()
	var local: Node3D = $Fleet.vehicles[_view.id]
	var surface: Dictionary = $Fleet.road[_view.id]
	var velocity := Vector2(_view.vx, _view.vz)
	var speed := velocity.length()
	var forward := Vector2(-sin(_view.yaw), -cos(_view.yaw))
	var gear := Sound.gear_for(speed, _roster[_view.id].car)
	var focus := local.global_position
	if _view.fall > 0:
		focus += local.global_basis.y * $Fleet.CENTER_HEIGHT
	$Chase.follow(_view, focus, surface.grade, dt, %Controls.rear, _sim.frame.cars)
	$Chase.limit_to_road(_sim.track, surface.segment)
	%HUD.show_mirror = Profile.mirror and not %Controls.rear and not _paused and _view.finish_ms == 0
	if %HUD.show_mirror:
		$Mirror.follow(_view, focus, surface.grade, dt, $Fleet.layers[_view.id])
	else:
		$Mirror.stop()
	if _ghost and not _finished:
		var ms: int = _sim.frame.time_ms
		if _driver.finish_ms > 0:
			ms = int(_driver.finish_ms)
		_ghost.record(_driver, ms)
		if _roster.size() == 1:
			$Fleet.move_ghost(_ghost.at(ms), _driver)
	_wrong_time = _wrong_time + dt if velocity.dot(surface.tangent) < -3.0 else 0.0
	%HUD.wrong = _wrong_time > 0.42
	%HUD.reconnecting = online and GameSession.state == "reconnecting"
	%HUD.speed = roundi(speed * 3.6)
	%HUD.approach(surface, velocity)
	var path: PackedVector2Array = _sim.track.path
	var next := path[int(_view.gate) * (path.size() / 8)]
	%HUD.distance = roundi(Vector2(_view.x, _view.z).distance_to(next))
	%HUD.gear = -1 if velocity.dot(forward) < -0.6 else gear
	if not _paused and _view.finish_ms == 0:
		var pedal: float = %Controls.axes.y
		if %HUD.shared or _finished:
			pedal = _view.get("throttle", 0.0)
		Sound.driving(dt, speed, pedal, _view.drifting, gear)
		Sound.rivals(dt, _view, _sim.frame.cars, _roster, $Chase.global_basis.x, -$Chase.global_basis.z)


func _process(_dt: float) -> void:
	# The view continues moving behind online menus.
	if %HUD.visible:
		%HUD.project_tags($Chase, $Fleet.vehicles, _roster)


func _impact(id: int, power: float) -> void:
	if id == _view.id:
		$Chase.hit(power)
		Sound.effect("crash", 0.35 + power * 0.64, 1.2 - power * 0.45)
		if power >= 0.45:
			Sound.effect("splat", 0.78, 1.05 + power * 0.35)
	elif $Fleet.vehicles[_view.id].position.distance_squared_to($Fleet.vehicles[id].position) < 24.0 * 24.0:
		Sound.effect("crash", power * 0.42, 0.93)


func _landed(id: int, power: float) -> void:
	if id == _view.id:
		$Chase.hit(power * 0.48)
		Sound.effect("landing", power * 0.82)


func _events() -> void:
	var frame: Dictionary = _sim.frame
	if frame.phase == "intro":
		return
	if _finished:
		if _view.id != _id and _view.gate != _gate:
			_gate = _view.gate
			circuit.set_next_gate(_gate)
		return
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
	if _driver.recoveries != _recoveries:
		_recoveries = _driver.recoveries
		%HUD.notify("Back to checkpoint", 1.0)
	if _driver.finish_ms != 0 and not _finished:
		_finished = true
		circuit.set_next_gate(-1)
		%Controls.enable(false)
		Sound.silence_car()
		Sound.effect("finish")
		if not online:
			_record = Profile.record_result(_sim.track.id, _sim.laps, _driver.finish_ms, _sim.adaptive)
			if _record and _ghost and Profile.persistent:
				_ghost.write(_roster[_id].car)
		_switch_target()


func _show_results() -> void:
	_results = true
	_watch.hide()
	_flight.finish($Chase)
	Sound.pause_mix(true)
	$Mirror.stop()
	results_started.emit()
	%HUD.hide()
	%Tools.hide()
	%Controls.enable(false)
	%Panel.results(_sim.frame, _driver, _roster, online, _record)
