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
const Rules := preload("res://client/game/rules.gd")
const Series := preload("res://client/game/series.gd")
const Awards := preload("res://client/game/awards.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Couch := preload("res://client/driving/couch.gd")
const PadRumble := preload("res://client/driving/pad_rumble.gd")
const Proximity := preload("res://client/audio/proximity.gd")
const CrewRadio := preload("res://client/ui/crew_radio.gd")
const SplitScreen := preload("res://client/ui/split_screen.gd")
const Weather := preload("res://client/world/weather.gd")
const Claims := preload("res://client/game/claims.gd")
const Reel := preload("res://client/replay/reel.gd")
const Director := preload("res://client/replay/director.gd")
const Tape := preload("res://client/replay/tape.gd")
const Library := preload("res://client/replay/library.gd")
const STEP := 1.0 / 60.0

var online := false
var online_rewards := PackedStringArray()
var series: Series
var couch: Couch
var replay: Tape
var challenge := 0
var _radio: CrewRadio
var _split: SplitScreen
var _weather: Weather
var rivalries := {}
var practice := false
var _director: Director
var _tape: Tape
var _guest_ghost := {}
var _seat_horns := {}
var _pending_handoff := false
var _saving := false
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
var _rumble := PadRumble.new()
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


func watching_replay() -> bool:
	return is_instance_valid(_director)


func controller_screen() -> Control:
	if watching_replay():
		return _director
	return %Panel if %Panel.visible else null


func _ready() -> void:
	$Canvas.add_child(_flight)
	$Canvas.add_child(_watch)
	$Canvas.move_child(%Panel, -1)
	Profile.changed.connect(_quality)
	if replay and not challenge:
		_open_library_replay()
		return
	if online:
		practice = GameSession.phase == "practice"
		_id = GameSession.team_id()
		_sim = OnlineRace.new(GameSession)
		GameSession.horn_received.connect(_rival_horn)
		GameSession.state_changed.connect(_sync_crew)
	else:
		_setup_local()
	for p in _sim.players:
		_roster[p.id] = p
	for s in _sim.frame.cars:
		if s.id == _id:
			_driver = s
	if _id == 0:
		# A spectator owns no grid position. Keep a distinct sentinel for
		# results and always follow a real car for audio and presentation.
		_driver = {"id": 0, "finish_ms": -1, "place": 0}
		_finished = true
		_view = _sim.frame.cars[0]
	else:
		_view = _driver
	_flight.setup(self, _sim.track, _sim.laps, online)
	_flight.skip_requested.connect(_skip_intro)
	_flight.pause_requested.connect(toggle_pause)
	_watch.cycle_requested.connect(_switch_target)
	_watch.fast_requested.connect(_toggle_fast)
	_watch.get_viewport().size_changed.connect(_refresh_watch)
	_world(_sim.track, _sim.players, _sim.mods)
	if not practice:
		_record_race()
	if _eligible() and _roster.size() == 1:
		_ghost = Ghost.new(_sim.track.id, _sim.laps)
		if Profile.persistent and _ghost.read():
			$Fleet.add_ghost(_ghost.model)
	%HUD.setup(_sim.track, _sim.laps, _sim.players)
	%HUD.local_id = _id
	%HUD.driver = _view
	%HUD.spectating = _id == 0
	%HUD.frame = _sim.frame
	%HUD.mods = _sim.mods
	%HUD.mirror = $Mirror.get_texture()
	if challenge:
		_setup_challenge()
	if online:
		%HUD.online = true
		%HUD.shared = GameSession.mode != "classic" and _id != 0 and not practice
		%HUD.practice = practice
		%HUD.ping_ms = GameSession.ping_ms
		GameSession.ping_changed.connect(%HUD.set_ping)
		_sync_crew()
	if %HUD.shared or (couch and couch.shared):
		_radio = CrewRadio.new()
		$Canvas.add_child(_radio)
		$Canvas.move_child(_radio, %Panel.get_index())
		if online:
			_radio.setup()
		else:
			%HUD.local_roles = couch.labels()
	if online and _id != 0:
		var chat := Proximity.new()
		$Canvas.add_child(chat)
		chat.setup(self)
		$Canvas.move_child(chat, %Panel.get_index())
	_rumble.connect_devices(Input.get_connected_joypads())
	Input.joy_connection_changed.connect(_pad_changed)
	if couch:
		if not couch.shared:
			_split = SplitScreen.new()
			_split.hide()
			$Canvas.add_child(_split)
			$Canvas.move_child(_split, 0)
			_split.setup(circuit, $Fleet, _sim.track, _sim.players, couch.devices.size(), _sim.laps, _sim.mods)
	%HUD._layout()
	%Controls.recover.connect(_recover)
	%Controls.honk.connect(_honk)
	%Controls.switch_camera.connect(_cycle)
	%View.pressed.connect(_cycle)
	%Pause.pressed.connect(toggle_pause)
	for tool in [%View, %Pause]:
		for state in ["normal", "hover", "pressed"]:
			var color := Color(0.11, 0.075, 0.23, 0.85) if state == "normal" else UI.PURPLE
			tool.add_theme_stylebox_override(state, UI.shape(color, 17))
	if practice:
		%HUD.notify("Pause to return to the room", 4.0, UI.MINT)
	%Panel.resume.connect(toggle_pause)
	%Panel.leave.connect(quit_race.emit)
	%Panel.retry.connect(retry.emit)
	%Panel.options.connect(settings_requested.emit)
	%Panel.play_replay.connect(_play_replay)
	%Panel.save_replay.connect(_save_replay)
	Sound.begin_race(_sim.track.get("theme", _sim.track.id), _roster[_view.id].car)
	sync_input()
	_visuals(STEP)
	reset_physics_interpolation()


func update_practice(snapshot: Dictionary) -> void:
	var cars: Array = snapshot.cars
	if cars.size() == _roster.size() and cars.all(func(s): return s.id in _roster):
		return
	_sim.practice_grid(snapshot)
	_roster.clear()
	for p in _sim.players:
		_roster[p.id] = p
	$Fleet.practice_grid(_sim.players)
	%HUD.set_players(_sim.players)


func _setup_local() -> void:
	var config := series.config
	if not config.devices.is_empty():
		couch = Couch.new(config.devices, config.shared)
	var other: Array[Dictionary] = []
	other.assign(config.drivers.slice(1))
	_sim = LocalRace.new(series.course(), config.laps, config.drivers[0],
		config.bots, config.level, config.adaptive, config, other)


func _world(track: Dictionary, players: Array[Dictionary], mods: int) -> void:
	var cold := circuit == null
	if cold:
		circuit = Circuit.new()
	circuit.name = "Circuit"
	add_child(circuit)
	if cold:
		circuit.build(track, Profile.quality)
	_quality()
	circuit.set_next_gate(_gate)
	$Fleet.size_factor = Drive.TINY_SCALE if mods & Rules.TINY else 1.0
	$Fleet.setup(track, players, circuit, mods)
	$Fleet.hit.connect(_impact)
	$Fleet.landed.connect(_landed)
	if mods & Rules.WEATHER:
		_weather = Weather.new()
		$Canvas.add_child(_weather)
		_weather.setup(circuit)
		$Canvas.move_child(_weather, 0)


func _eligible() -> bool:
	return not online and not couch and not challenge and _sim.mods == 0


func _record_race() -> void:
	_tape = Tape.new()
	_tape.begin(_sim.track, _sim.laps, _sim.mods, _sim.players)
	if online:
		# Server snapshots are common to all viewers. Predicted positions
		# and interpolated visual corrections never enter a shared replay.
		GameSession.snapshot_received.connect(_tape.capture)
		if not GameSession.snapshot.is_empty():
			_tape.capture(GameSession.snapshot)
	else:
		_sim.sample.connect(_tape.capture)


func _setup_challenge() -> void:
	for player in replay.players:
		if player.id != challenge:
			continue
		var ending: Dictionary = replay.at(replay.end_ms)
		for state in ending.cars:
			if state.id == challenge:
				_guest_ghost = {"name": player.name, "time": int(state.finish_ms)}
				%HUD.set_ghost_target(player.name, state.finish_ms)
				$Fleet.add_ghost(player.car)
				return


func _open_library_replay() -> void:
	_tape = replay
	_results = true
	%HUD.hide()
	%Tools.hide()
	%Controls.enable(false)
	_flight.hide()
	_watch.hide()
	_world(replay.track, replay.players, replay.mods)
	_view = {"id": replay.players[0].id}
	Sound.begin_race(replay.track.get("theme", replay.track.id), replay.players[0].car)
	_play_replay(false)


func _play_replay(highlight: bool) -> void:
	if watching_replay() or _tape.frames < 2:
		return
	_rumble.stop()
	%Panel.hide()
	if _split:
		_split.hide()
	circuit.set_next_gate(-1)
	_director = Director.new()
	$Canvas.add_child(_director)
	_director.close_requested.connect(_close_replay)
	_director.start(_tape, highlight, _id, $Fleet, $Chase, circuit, _weather)


func _close_replay() -> void:
	if not watching_replay():
		return
	_director.hide()
	_director.queue_free()
	_director = null
	Sound.pause_mix(true)
	if replay and not challenge:
		quit_race.emit()
		return
	%Panel.restore()


func _save_replay() -> void:
	if _saving:
		return
	_saving = true
	%Panel.set_save_status("Saving…", false)
	await get_tree().process_frame
	await get_tree().process_frame
	var status: Error = Library.save(_tape)
	_saving = false
	%Panel.set_save_status(Library.message(status), status == OK)


func sync_input() -> void:
	if watching_replay() or _results:
		return
	var on_grid: bool = _sim.frame.phase != "intro"
	%Controls.enable(on_grid and not _paused and not _finished and not couch)
	%Tools.visible = on_grid and not _paused and not _split
	%HUD.visible = on_grid and not _split
	if _split:
		_split.visible = on_grid
	_watch.visible = on_grid and not _paused and not _split and _view.id != _id
	if _watch.visible:
		_refresh_watch()
	_sync_radio()


func _sync_radio() -> void:
	if not _radio:
		return
	var live := not _paused and not _finished and not _results
	if online:
		_radio.update_driver(_driver, _sim.frame, live)
	else:
		var pending := couch.labels(true) if _driver.swap_tick > 0 else []
		_radio.update_local(_driver, _sim.frame, live, pending)


func _input(event: InputEvent) -> void:
	if _paused or _results or not is_physics_processing() or not event.is_pressed() or event.is_echo():
		return
	if _sim.frame.phase == "intro":
		var pad_skip: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A
		if not online and (event.is_action_pressed("ui_accept") or pad_skip):
			get_viewport().set_input_as_handled()
			_skip_intro()
		return
	if _view.id == _id or _split:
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
	if _split or _results or _view.is_empty() or _view.id == _id:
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
		if _id == 0:
			_last_targets.clear()
			_watch.hide()
			Sound.silence_car()
			return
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
	if _view.id != next_car.id or _id == 0 and not _watch.visible:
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
	if Profile.rumble == 0:
		_rumble.stop()
	circuit.set_quality(Profile.quality, Profile.render_level(Profile.shadows),
		Profile.render_level(Profile.reflections), Profile.particle_level())
	$Mirror.configure()


func _sync_crew() -> void:
	if _results or is_queued_for_deletion():
		return
	var mask := GameSession.control_mask()
	if GameSession.state == "in_room" and GameSession.phase != "lobby" and %HUD.shared and _id != 0:
		var previous: int = %Controls.actions
		if previous != mask and previous != 0 and %HUD.actions != 0:
			var message := "Taking over!" if (mask & ~previous) else "Crew back!"
			if _pending_handoff or (mask & ~previous and previous & ~mask):
				message = "Hot Swap!"
			%HUD.notify(message, 1.5, UI.MINT)
			_pending_handoff = false
	%Controls.set_actions(mask)
	%HUD.actions = mask


func _recover() -> void:
	if not _paused and not _finished and _sim.frame.phase == "racing" and %Controls.actions & Crew.RECOVER:
		_sim.reset_car()


func _honk() -> void:
	if _paused or _finished or _results or _sim.frame.phase == "intro":
		return
	var now := Time.get_ticks_msec()
	if now < _next_horn_ms:
		return
	_next_horn_ms = now + 1000
	_sound_horn(_id)
	if online:
		GameSession.honk()
	else:
		_driver.honks += 1


func _rival_horn(seat: int) -> void:
	if not _results:
		_sound_horn(GameSession.team_id(seat))


func _sound_horn(id: int) -> void:
	if id not in _roster:
		return
	if not online:
		_sim.blast(id)
	if _tape:
		_tape.horn(id)
	if _paused:
		return
	if id == _view.id:
		Sound.driver_horn(_roster[id])
		return
	var local: Node3D = $Fleet.vehicles[_view.id]
	var rival: Node3D = $Fleet.vehicles[id]
	Sound.driver_horn(_roster[id], rival.global_position - local.global_position, $Chase.global_basis.x, id)


func _cycle() -> void:
	Profile.camera = (Profile.camera + 1) % 3
	Profile.update()
	%HUD.notify(["Chase", "Close", "Wide"][Profile.camera], 0.72)


func pause_on_focus_loss() -> void:
	if watching_replay():
		if not _director.paused and not _director._highlight:
			_director.toggle()
	elif not _paused and not _results and not online:
		toggle_pause()


func toggle_pause() -> void:
	if watching_replay():
		_close_replay()
		return
	if _results:
		%Panel.stay()
		return
	if _paused and couch and couch.reconnect():
		%Panel.pause(false, "Reconnect P%d’s pad to resume" % couch.reconnect())
		return
	_paused = not _paused
	if _paused:
		_rumble.stop()
		$Mirror.stop()
		var missing := couch.reconnect() if couch else 0
		var message := "Reconnect P%d’s pad to resume" % missing if missing else str(_sim.track.name)
		%Panel.pause(online, message)
	else:
		%Panel.hide()
	sync_input()
	Sound.pause_mix(_paused)


func show_notice(message: String) -> void:
	%HUD.notify(message, 2.5)


func _pad_changed(id: int, connected: bool) -> void:
	_rumble.connect_devices(Input.get_connected_joypads())
	if not couch:
		return
	if not connected and id in couch.devices and not _results:
		pause_on_focus_loss()
	elif connected and _paused and not couch.reconnect():
		%Panel.pause(false, _sim.track.name)


func _local_inputs() -> void:
	if couch.shared and _driver.swap_tick and _sim.frame.tick + 1 >= _driver.swap_tick:
		couch.rotate()
		_driver.swap_tick = 0
		%HUD.local_roles = couch.labels()
		%HUD.notify("Hot Swap!", 1.5, UI.MINT)
	couch.poll(Profile.deadzone * 0.01, Profile.sensitivity * 0.01)
	for i in couch.samples.size():
		var car: Dictionary = _sim.cars[i]
		var sample := couch.samples[i]
		if sample.camera:
			if _split:
				_split.cycle_camera(i)
			else:
				_cycle()
		if car.finish_ms == 0:
			if sample.recover:
				_sim.reset_car(i)
			if sample.horn and _sim.frame.phase != "intro" and _sim.frame.tick >= _seat_horns.get(i, 0):
				_seat_horns[i] = _sim.frame.tick + 60
				car.honks += 1
				_sound_horn(car.id)
			_sim.set_local(i, sample.axes, sample.drift)
	_sim.step(couch.samples[0].axes, couch.samples[0].drift)
	# Once all split-screen seats finish, there is no single spectator
	# toolbar. Resolve bots on the fast clock without skipping any ticks.
	if _split and _sim.frame.resolving:
		_sim.fast_finish = true


func _physics_process(dt: float) -> void:
	if watching_replay():
		_director.tick(dt)
		return
	if _results or (_paused and not online):
		return
	if couch:
		_local_inputs()
	else:
		%Controls.poll()
		_sim.step(%Controls.axes, %Controls.drifting)
	if _driver.get("swap_tick", 0):
		_pending_handoff = true
	_sync_radio()
	if _finished:
		_switch_target()
	_visuals(dt)
	_events()
	if _sim.frame.phase == "results":
		_show_results()


func _visuals(dt: float) -> void:
	var visual_tick := int(_sim.frame.get("render_tick", _sim.frame.tick))
	circuit.tick(maxi(0, visual_tick - LocalRace.COUNTDOWN), _sim.frame.cars.size() > 1)
	if _weather:
		_weather.tick(visual_tick - LocalRace.COUNTDOWN, dt)
	$Fleet.prepare_frame(_sim.frame, _roster, _view.id)
	for s in _sim.frame.cars:
		$Fleet.move_car(s, dt, s.id == _view.id or (_split != null and _sim.frame.phase == "results"))
	_feedback(dt)
	$Fleet.draw_links(_sim.frame)
	circuit.props.step(dt)
	if _sim.frame.phase == "intro":
		_flight.travel(_sim.frame.time_ms)
		return
	if _flight.visible:
		_flight.finish($Chase)
		sync_input()
	if _split:
		_split.tick(_sim.frame, dt, couch.rear)
	var local: Node3D = $Fleet.vehicles[_view.id]
	var surface: Dictionary = $Fleet.road[_view.id]
	var velocity := Vector2(_view.vx, _view.vz)
	var speed := velocity.length()
	var forward := Vector2(-sin(_view.yaw), -cos(_view.yaw))
	var gear := Sound.gear_for(speed, _roster[_view.id].car)
	var focus := local.global_position
	if _view.fall > 0:
		focus += local.global_basis.y * $Fleet.CENTER_HEIGHT
	var rear: bool = couch.rear[0] if couch else %Controls.rear
	$Chase.follow(_view, focus, surface.grade, dt, rear, _sim.frame.cars)
	$Chase.limit_to_road(_sim.track, surface.segment)
	%HUD.show_mirror = Profile.mirror and not rear and not _split and not _paused and _view.finish_ms == 0 and not %HUD.blind()
	if %HUD.show_mirror:
		$Mirror.follow(_view, focus, surface.grade, dt, $Fleet.layers[_view.id])
	else:
		$Mirror.stop()
	if challenge and not _finished:
		_move_challenger(_sim.frame.time_ms)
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
		if %HUD.shared or _finished or couch:
			pedal = _view.get("throttle", 0.0)
		Sound.driving(dt, speed, pedal, _view.drifting, gear)
		Sound.rivals(dt, _view, _sim.frame.cars, _roster, $Chase.global_basis.x, -$Chase.global_basis.z)


func _feedback(dt: float) -> void:
	if (
		_results or _paused or watching_replay() or not %Controls._focused
		or _sim.frame.phase != "racing" or (online and GameSession.state != "in_room")
		or (_finished and not _split)
	):
		_rumble.stop()
		return
	_rumble.tick(dt, Profile.rumble, %Controls._pad, _driver, couch, _sim.frame.cars)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_rumble.stop()


func _exit_tree() -> void:
	_rumble.stop()


func _move_challenger(ms: int) -> void:
	var pose := {}
	if not _guest_ghost.is_empty() and ms >= replay.start_ms and ms < _guest_ghost.time:
		for state in replay.at(ms).cars:
			if state.id == challenge:
				pose = state
				break
	$Fleet.move_ghost(pose, _driver, true)


func _process(_dt: float) -> void:
	# The view continues moving behind online menus.
	if %HUD.visible:
		%HUD.project_tags($Chase, $Fleet.vehicles, _roster)


func _impact(id: int, power: float) -> void:
	if watching_replay():
		if not _director.paused:
			Sound.effect("crash", power * 0.65, 0.84)
		return
	_rumble.impact(id, power)
	if id == _view.id:
		$Chase.hit(power)
		Sound.effect("crash", 0.35 + power * 0.64, 1.2 - power * 0.45)
		if power >= 0.45:
			Sound.effect("splat", 0.78, 1.05 + power * 0.35)
	elif $Fleet.vehicles[_view.id].position.distance_squared_to($Fleet.vehicles[id].position) < 24.0 * 24.0:
		Sound.effect("crash", power * 0.42, 0.93)


func _landed(id: int, power: float) -> void:
	if not watching_replay():
		_rumble.impact(id, power, true)
	var focus_id: int = _director.focus_id() if watching_replay() else _view.id
	if id == focus_id and (not watching_replay() or not _director.paused):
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
	if practice:
		_lap = _driver.lap # Free drive wraps, there is no final lap.
	elif _driver.lap > _lap:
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
		if _eligible() and _driver.finish_ms > 0:
			_record = Profile.record_result(_sim.track.id, _sim.laps, _driver.finish_ms, _sim.adaptive, _roster.size() > 1)
			if _record and _ghost and Profile.persistent:
				_ghost.write(_roster[_id].car)
		_switch_target()


func _show_results() -> void:
	_results = true
	_rumble.stop()
	_watch.hide()
	_flight.finish($Chase)
	Sound.pause_mix(true)
	$Mirror.stop()
	results_started.emit()
	%HUD.hide()
	%Tools.hide()
	%Controls.enable(false)
	if _split:
		_split.hide()
	if _radio:
		_radio.hide()
	# No grid place, records or unlocks are granted to late spectators.
	var cup: Dictionary = GameSession.cup if online else series.score(_sim.frame.cars, _roster)
	var next_course := ""
	if not online and series.has_next():
		next_course = Data.tracks[series.course_ids[series.current + 1]].name
	var unlocked := online_rewards
	if not online:
		unlocked = Profile.log_race(_sim.track.id, _sim.laps, _driver, _roster[_id],
			_roster.size(), false, _mode_label(cup))
	var reel := Reel.select(_tape)
	var highlight := not reel.is_empty()
	var extras := {
		"awards": Awards.tally(_sim.frame.cars, _roster), "cup": cup,
		"claims": Claims.compile(_sim.frame.cars, _roster, rivalries),
		"trial": not online and series.config.get("trial", false),
		"unlocked": unlocked, "next_course": next_course, "split": _split != null,
		"replay": _tape.frames >= 2, "highlight": highlight, "partial": _tape.start_ms > 200,
		"sudden_death": bool(_sim.mods & Rules.DEATH),
	}
	if challenge and not _guest_ghost.is_empty():
		extras.ghost = _guest_ghost
	%Panel.results(_sim.frame, _driver, _roster, online, _record, extras)
	if highlight and (reel.any(func(shot): return shot.has("gap")) or _tape.highlight_ms >= 0):
		_play_replay(true)


func _mode_label(cup: Dictionary) -> String:
	if challenge:
		return "Ghost challenge"
	if cup.get("rounds", 1) > 1:
		return "Grand Prix %d/%d" % [cup.round, cup.rounds]
	if _split:
		return "Split screen"
	if couch:
		return "Shared car"
	if _sim.mods:
		return "Custom race"
	return "Time trial" if _roster.size() == 1 else "Solo"
