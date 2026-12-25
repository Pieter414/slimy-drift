extends Node3D
## Both game modes expose the same 60 Hz frame. Only the room server can
## resolve hits, advance checkpoints or decide the finish order online.
signal quit_race
signal retry
signal swap_lanes(times: Dictionary[int, int])
signal settings_requested
signal results_started

const Data := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Crew := preload("res://client/game/crew.gd")
const LocalRace := preload("res://client/driving/local_race.gd")
const Exhibition := preload("res://client/lab/exhibition.gd")
const ExhibitionRace := preload("res://client/lab/exhibition_race.gd")
const OnlineRace := preload("res://client/driving/online_race.gd")
const Ghost := preload("res://client/driving/ghost.gd")
const Circuit := preload("res://client/world/circuit.gd")
const UI := preload("res://client/ui/widgets.gd")
const FlightCard := preload("res://client/ui/flight_card.gd")
const FinishCard := preload("res://client/ui/finish_card.gd")
const RaceEnd := preload("res://client/ui/race_end.gd")
const WatchActions := preload("res://client/ui/watch_actions.gd")
var _actions: WatchActions
const WatchBar := preload("res://client/ui/watch_bar.gd")
const Events := preload("res://client/driving/events.gd")
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const Series := preload("res://client/game/series.gd")
const RoadTrip := preload("res://client/story/road_trip.gd")
const Awards := preload("res://client/game/awards.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Couch := preload("res://client/driving/couch.gd")
const Hybrid := preload("res://client/driving/hybrid_race.gd")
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
var online_xp := {}
var series: Series
var story_result := {}
var _story := {}
var _last_quip_ms := -15000
var couch: Couch
var _hybrid: Hybrid
var replay: Tape
var challenge := 0
var _radio: CrewRadio
var _split: SplitScreen
var _weather: Weather
var rivalries := {}
var online_report := {}
var practice := false
var _director: Director
var _drill_count := 0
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
var _finish := FinishCard.new()
var _ending: RaceEnd
var _board := {}
var _watch := WatchBar.new()
var _broadcast := preload("res://client/driving/broadcast.gd").new()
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
var _count := -1
var _wrong_time := 0.0
var _next_horn_ms := 0
var _objective := {}


func watching_replay() -> bool:
	return is_instance_valid(_director)


func controller_screen() -> Control:
	if watching_replay():
		return null if _director.driving() else _director
	return %Panel if %Panel.visible else null


func _ready() -> void:
	$Canvas.add_child(_flight)
	$Canvas.add_child(_watch)
	$Canvas.add_child(_finish)
	$Canvas.move_child(%Panel, -1)
	Profile.changed.connect(_quality)
	if replay and not challenge:
		_open_library_replay()
		return
	if online:
		practice = GameSession.phase == "practice"
		_id = GameSession.team_id()
		_sim = OnlineRace.new(GameSession)
		if GameSession.local_party and GameSession.local_party.can_drive() and not Profile.handheld:
			_hybrid = Hybrid.new(GameSession.local_party, _sim)
			couch = _hybrid.controls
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
		if online:
			_actions = WatchActions.new()
			$Canvas.add_child(_actions)
			$Canvas.move_child(_actions, %Panel.get_index())
		else:
			for car in _sim.frame.cars:
				_last_targets.append(car.id)
		_driver = {"id": 0, "finish_ms": -1, "place": 0}
		_finished = true
		_view = _sim.frame.cars[0]
	else:
		_view = _driver
	_sim.frame.event = _sim.event
	_flight.setup(self, _sim.track, _sim.laps, online, _sim.event)
	if _story:
		_flight.set_mission(_story, RoadTrip.objective(series.config))
		%HUD.set_mission(series.config)
	_flight.skip_requested.connect(_skip_intro)
	_flight.pause_requested.connect(toggle_pause)
	_watch.cycle_requested.connect(_switch_target)
	_watch.direction_toggled.connect(_toggle_direction)
	_watch.fast_requested.connect(_toggle_fast)
	_watch.get_viewport().size_changed.connect(_refresh_watch)
	_world(_sim.track, _sim.players, _sim.mods)
	if not practice and not series is Exhibition:
		_record_race()
	if _eligible() and _roster.size() == 1:
		_ghost = Ghost.new(_sim.track.id, _sim.laps)
		if Profile.persistent and _ghost.read():
			$Fleet.add_ghost(_ghost.model)
	%HUD.event_id = _sim.event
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
		%HUD.guided = %HUD.shared and Crew.guided(GameSession.mode)
		%HUD.practice = practice
		%HUD.ping_ms = GameSession.ping_ms
		GameSession.ping_changed.connect(%HUD.set_ping)
		_sync_crew()
	elif Events.platform(_sim.event):
		%Controls.set_actions(Crew.ALL & ~Crew.RECOVER)
	if (online and _id != 0 and not practice) or (couch and couch.shared):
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
			var grid: Array[Dictionary] = _hybrid.players if _hybrid else _sim.players
			_split.setup(circuit, $Fleet, _sim.track, grid, couch.devices.size(), _sim.laps, _sim.mods)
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
	if _tape:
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
	if series is Exhibition:
		_id = series.local_id
		_sim = ExhibitionRace.new(series)
		_sim.policy_failed.connect(_policy_failed)
		return
	var config := series.config
	if not replay and not challenge and config.has("story_id"):
		_story = RoadTrip.mission(config.story_id)
	if not config.devices.is_empty():
		couch = Couch.new(config.devices, config.shared)
		if config.get("event") == "double":
			couch.twin = true
			couch.masks.assign([Crew.FRONT_AXLE, Crew.REAR_AXLE])
	var other: Array[Dictionary] = []
	other.assign(config.drivers.slice(1))
	_sim = LocalRace.new(series.course(), config.laps, config.drivers[0],
		config.bots, config.level, config.adaptive, config, other)


func _policy_failed() -> void:
	%HUD.set_players(_sim.players)
	_refresh_watch()
	%HUD.notify("Invalid action. Switched to stock pilot.", 4.0, UI.HONEY)


func _world(track: Dictionary, players: Array[Dictionary], mods: int) -> void:
	var cold := circuit == null
	if cold:
		circuit = Circuit.new()
	circuit.name = "Circuit"
	add_child(circuit)
	if cold:
		circuit.build(track, Profile.quality)
	circuit.low_gravity = bool(mods & Rules.GRAVITY)
	_quality()
	_mark_gate()
	$Fleet.size_factor = Drive.TINY_SCALE if mods & Rules.TINY else 1.0
	if _story or (series and series.config.has("story_return")):
		$Fleet.story_driver = _id
	$Fleet.setup(track, players, circuit, mods)
	$Fleet.set_event(_sim.event if _sim else replay.event, track)
	$Fleet.hit.connect(_impact)
	$Fleet.landed.connect(_landed)
	if track.get("timeline", 0) or mods & (Rules.WEATHER | Rules.FOG | Rules.NIGHT | Rules.DIRECTOR):
		_weather = Weather.new()
		$Canvas.add_child(_weather)
		_weather.setup(circuit, mods)
		$Canvas.move_child(_weather, 0)


func _mark_gate() -> void:
	var event_id: String = _sim.event if _sim else replay.event
	circuit.set_next_gate(-1 if Events.platform(event_id) else _gate, _view.get("opposite", false) if _view else false)


func _eligible() -> bool:
	return (
		not online and not series is Exhibition and not couch and not challenge and _story.is_empty() and _sim.mods == 0
		and _sim.event == "" and not series.config.get("drill", false) and not series.config.get("start_rules", {})
	)


func _record_race() -> void:
	if _sim.frame.has("drill"):
		return
	_tape = Tape.new()
	_tape.begin(_sim.track, _sim.laps, _sim.mods, _sim.players, _sim.event)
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


func _play_case(at_ms: int, subject: int) -> void:
	_play_replay(false)
	if _director:
		_director.start_case(at_ms, subject)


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
	$Chase.reset_follow()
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


## Protocol 8 opens the radio three seconds before green. With custom lights
## either the room or the local flyover can still be in the intro.
func grid_controls_ready() -> bool:
	return _sim.frame.phase != "intro" and (not online or GameSession.phase in ["countdown", "racing", "practice"])


func sync_input() -> void:
	if watching_replay() or _results or _ending:
		return
	var on_grid: bool = _sim.frame.phase != "intro"
	%Controls.enable(grid_controls_ready() and not _paused and not _finished and not couch)
	%Tools.visible = on_grid and not _paused and not _split
	%HUD.visible = on_grid and not _split and not _finish.active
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
		_radio.update_driver(_driver, _sim.frame, live and grid_controls_ready())
	else:
		var pending := couch.labels(true) if _driver.swap_tick > 0 else []
		_radio.update_local(_driver, _sim.frame, live, pending)


func _input(event: InputEvent) -> void:
	if _paused or _results or _ending or not is_physics_processing() or not event.is_pressed() or event.is_echo():
		return
	if _sim.frame.phase == "intro":
		var pad_skip: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A
		if not online and (event.is_action_pressed("ui_accept") or pad_skip):
			get_viewport().set_input_as_handled()
			_skip_intro()
		return
	if _view.id == _id or _split:
		return
	if _actions and _actions.shortcut(event):
		get_viewport().set_input_as_handled()
		return
	var direction := 0
	if event is InputEventKey:
		if event.keycode in [KEY_LEFT, Profile.keys.left]:
			direction = -1
		elif event.keycode in [KEY_RIGHT, Profile.keys.right]:
			direction = 1
		elif event.keycode == KEY_TAB:
			_toggle_direction()
			get_viewport().set_input_as_handled()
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
		elif event.button_index == JOY_BUTTON_Y:
			_toggle_direction()
			get_viewport().set_input_as_handled()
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


func _toggle_direction() -> void:
	_broadcast.enabled = not _broadcast.enabled
	_refresh_watch()


func _refresh_watch() -> void:
	if _split or _results or _ending or _view.is_empty() or _view.id == _id or _sim.frame.phase == "intro":
		return
	_watch.directing = _broadcast.enabled
	_watch.follow(_driver, %HUD.display_name(_view.id), _last_targets.size(), online, not online and _sim.fast_finish)
	_watch.visible = not _paused


func _switch_target(direction := 0) -> void:
	if not _finished or _results:
		return
	if _sim.frame.phase != "racing" and not (direction and not online and _sim.frame.phase == "countdown"):
		return
	if not direction and $Fleet.finish_shot(_view.id):
		return
	var targets: Array[int] = []
	var next_car: Dictionary
	for car in _sim.frame.cars:
		if car.finish_ms != 0 or (not _roster[car.id].online and not car.get("auto_drive", false)):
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
	if direction:
		_broadcast.enabled = false
	if current >= 0:
		var target := targets[posmod(current + direction, targets.size())]
		if not direction and _last_targets == targets:
			target = _broadcast.choose(_sim.frame, targets, _view.id)
			if target == _view.id:
				return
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
		_mark_gate()
		Sound.follow_car(_roster[_view.id].car)
	_refresh_watch()


func _quality() -> void:
	Profile.Pipeline.camera($Chase, Profile)
	if _flight._lens:
		# Both lenses draw into the same viewport, never simultaneously.
		_flight._lens.compositor = $Chase.compositor
	if Profile.rumble == 0:
		_rumble.stop()
	circuit.set_quality(Profile.quality, Profile.render_level(Profile.shadows),
		Profile.reflection_level(), Profile.particle_level())
	$Mirror.configure()


func _sync_crew() -> void:
	if _results or _ending or is_queued_for_deletion():
		return
	# Disable input immediately, but keep the last authoritative role. A
	# temporary zero mask must never lift the blindfold or reveal the map.
	if GameSession.state == "reconnecting":
		%Controls.set_actions(0)
		return
	var mask := GameSession.control_mask()
	var old_role: String = %HUD.special_role
	%HUD.special_role = GameSession.role()
	if GameSession.state == "in_room" and GameSession.phase != "lobby" and %HUD.shared and _id != 0:
		var previous: int = %HUD.actions
		if %HUD.guided:
			%HUD.is_pilot = mask == Crew.ALL
			if %HUD.blind():
				%HUD.show_mirror = false
				$Mirror.stop()
			if _sim.frame.phase == "racing" and (previous != mask or old_role != %HUD.special_role):
				var cue := "Drive blind!" if mask else "Navigate!"
				if %HUD.special_role == "Messenger":
					cue = "Relay the calls!"
				%HUD.notify(cue, 1.6, UI.MINT, true)
		elif _sim.event == "relay" and previous != mask and _sim.frame.phase == "racing":
			%HUD.notify("Your turn!" if mask else "Baton passed", 1.6, UI.MINT)
		elif _sim.event != "relay" and previous != mask and previous != 0:
			var message := "Taking over!" if (mask & ~previous) else "Crew back!"
			if _pending_handoff or (mask & ~previous and previous & ~mask):
				message = "Trust Fall!" if _sim.mods & Rules.TRUST else "Hot Swap!"
			%HUD.notify(message, 1.5, UI.MINT)
			_pending_handoff = false
	%Controls.set_actions(mask & ~Crew.RECOVER if Events.platform(_sim.event) else mask)
	%HUD.actions = mask
	# With five lights the camera is already on the grid when the room opens.
	if _sim.frame.phase == "countdown" and is_node_ready() and is_physics_processing():
		sync_input()


func _recover() -> void:
	if not _paused and not _finished and _sim.frame.phase == "racing" and %Controls.actions & Crew.RECOVER:
		_sim.reset_car()


func _honk() -> void:
	if _paused or _finished or _results or not grid_controls_ready():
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
	if $Chase.remote_enabled:
		%HUD.notify("Your crew aims the camera", 1.1)
		return
	var camera: int = Profile.camera
	if series is Exhibition:
		if $Chase.mode_override >= 0:
			camera = $Chase.mode_override
		camera = (camera + 1) % 4
		$Chase.mode_override = camera
	else:
		camera = (camera + 1) % 4
		Profile.camera = camera
		Profile.update()
	%HUD.notify(["Chase", "Close", "Wide", "Cockpit"][camera], 0.72)


func pause_on_focus_loss() -> void:
	if watching_replay():
		if _director.driving():
			_director.end_drive()
		elif not _director.paused and not _director._highlight:
			_director.toggle()
	elif not _paused and not _results and not online:
		toggle_pause()


func toggle_pause() -> void:
	if watching_replay():
		if _director.driving():
			_director.end_drive()
			return
		_close_replay()
		return
	if _results:
		%Panel.stay()
		return
	if _sim.frame.phase == "results":
		# The last car has crossed. Do not reopen Retry or Leave between
		# the clock stopping and the board awarding this round.
		return
	if _paused and couch and not online and couch.reconnect():
		%Panel.pause(false, "Reconnect P%d’s pad to resume" % couch.reconnect())
		return
	_paused = not _paused
	if _paused:
		_rumble.stop()
		$Mirror.stop()
		var missing := couch.reconnect() if couch and not online else 0
		var message := "Reconnect P%d’s pad to resume" % missing if missing else str(_sim.track.name)
		var goal := ""
		var trip := false
		if _story:
			goal = RoadTrip.objective(series.config, _driver)
			trip = true
		elif not online and series.config.has("story_return"):
			trip = true
		elif series is Exhibition:
			goal = "Bot Lab   ·   " + ("Solo pace" if series.pace else "Contact")
		%Panel.pause(online, message, goal, trip, series is Exhibition)
	else:
		%Panel.hide()
	sync_input()
	Sound.pause_mix(_paused)


func show_notice(message: String) -> void:
	%HUD.notify(message, 2.5)


func _pad_changed(id: int, connected: bool) -> void:
	_rumble.connect_devices(Input.get_connected_joypads())
	if _hybrid:
		_hybrid.reconnect.call_deferred()
		return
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
	if couch.shared and _sim.event == "relay":
		var leg: int = (maxi(0, _driver._gates - 1) / 2) % couch.devices.size()
		if _driver.job != leg + 1:
			_driver.job = leg + 1
			for j in couch.masks.size():
				couch.masks[j] = Crew.ALL if j == leg else 0
			%HUD.local_roles = ["P%d drives  ·  P%d next" % [leg + 1, (leg + 1) % couch.masks.size() + 1]]
			%HUD.notify("P%d takes the wheel" % (leg + 1), 1.2, UI.MINT)
	var live: bool = not _paused and %Controls._focused and grid_controls_ready()
	var disabled := 0 if live else (1 << couch.devices.size()) - 1
	if _hybrid:
		disabled = _hybrid.blocked_seats(live)
	couch.poll(Profile.deadzone * 0.01, Profile.sensitivity * 0.01, Profile.transmission,
		Profile.countersteer, Profile.suspension, disabled, Profile.pad)
	if _hybrid:
		_hybrid.step(_split, live, _honk)
		return
	for i in couch.samples.size():
		var car: Dictionary = _sim.cars[i]
		var sample := couch.samples[i]
		if sample.camera:
			if _split:
				_split.cycle_camera(i)
			else:
				_cycle()
		if car.finish_ms == 0:
			if couch.twin:
				car.job = 10 + roundi(10. * float(sample.get("back", 0.0)))
				car._rear_turn = (car.job - 10) * .1
			if sample.recover:
				_sim.reset_car(i)
			if sample.horn and _sim.frame.phase != "intro" and _sim.frame.tick >= _seat_horns.get(i, 0):
				_seat_horns[i] = _sim.frame.tick + 60
				car.honks += 1
				_sound_horn(car.id)
			car.tune = sample.tune
			if i == 0:
				_sim.tune = sample.tune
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
	if _ending:
		if _ending.advance(dt):
			_present_board()
		return
	if _results or (_paused and not online):
		return
	if couch:
		_local_inputs()
	elif _id == 0 and not online:
		_sim.step(Vector2.ZERO, false)
	else:
		%Controls.poll()
		_sim.tune = %Controls.tune()
		_sim.step(%Controls.axes, %Controls.drifting)
	if _driver.get("swap_tick", 0):
		_pending_handoff = true
	_sync_radio()
	_visuals(dt)
	_events()
	if _sim.frame.phase == "results":
		%Tools.hide()
		if not (_split.finishing() if _split else _finish.active):
			_show_results()


func _visuals(dt: float) -> void:
	$Fleet.advance_finish(_sim.frame, _sim.laps, dt)
	if _finished:
		_switch_target()
	if _id == 0 and _sim is ExhibitionRace and _watch.visible and _sim.frame.phase == "racing":
		_watch.lab_driver(_sim.challenger if _view.id == series.bot_id else null)
	if _actions:
		_actions.sync(_sim.frame, _watch, _view.id, %HUD.display_name(_view.id))
	var visual_tick := int(_sim.frame.get("render_tick", _sim.frame.tick))
	circuit.low_gravity = bool(Disasters.effects(_sim.frame, _sim.mods) & Rules.GRAVITY)
	var hazards: bool = _sim.frame.cars.size() > 1 and not (series is Exhibition and series.pace)
	circuit.tick(maxi(0, visual_tick - LocalRace.COUNTDOWN), hazards)
	if _weather:
		_weather.tick(int(_sim.frame.tick) - LocalRace.COUNTDOWN, dt, Disasters.active(_sim.frame))
	$Fleet.prepare_frame(_sim.frame, _roster, _view.id)
	for s in _sim.frame.cars:
		$Fleet.move_car(s, dt, s.id == _view.id or (_split != null and _split.following(s.id)))
	_feedback(dt)
	$Fleet.draw_links(_sim.frame)
	circuit.props.step(dt)
	if _sim.frame.phase == "intro":
		_flight.travel(_sim.frame.time_ms, _sim.frame.get("countdown", 3))
		return
	if _flight.visible:
		_flight.finish($Chase)
		sync_input()
	if _split:
		_split.tick(_sim.frame, dt, couch.rear)
	elif _view.finish_ms > 0 or _finish.active:
		var title := "PERSONAL BEST" if _record and _roster.size() == 1 else "FINISH"
		if _view.id != _id:
			title = %HUD.display_name(_view.id)
		_finish.follow($Fleet.finish_shot(_view.id), _view, title, _roster.size() == 1)
		%HUD.visible = not _finish.active
	var shown: Dictionary = $Fleet.presented(_view)
	var local: Vehicle = $Fleet.vehicles[_view.id]
	var surface: Dictionary = $Fleet.road[_view.id]
	var velocity := Vector2(shown.vx, shown.vz)
	var speed := velocity.length()
	var forward := Drive.forward(shown.yaw)
	var gear := Sound.gear_for(speed, _roster[_view.id].car)
	if int(_view.get("tune", 0)) % 6:
		gear = int(_view.tune) % 6
	var focus := local.global_position
	if _view.fall > 0:
		focus += local.global_basis.y * $Fleet.CENTER_HEIGHT
	var rear: bool = couch.rear[0] if couch else %Controls.rear
	$Chase.remote_enabled = online and not practice and not _finished and _id == _view.id and bool(_sim.mods & Rules.BACKSEAT)
	if $Chase.remote_enabled:
		var view := int(_view.get("view", 0))
		$Chase.remote_angle = 0.66 * view if view != 2 else 0.0
		rear = view == 2
	$Chase.follow(shown, focus, surface.grade, dt, rear and not %HUD.blind(), _sim.frame.cars, $Fleet)
	if not Events.platform(_sim.event):
		$Chase.limit_to_road(_sim.track, surface.segment)
	%HUD.show_mirror = Profile.mirror and not rear and not _split and not _paused and _view.finish_ms == 0 and not %HUD.blind()
	if %HUD.show_mirror:
		$Mirror.follow(_view, focus, surface.grade, dt, $Fleet.layers[_view.id], $Fleet.invisible)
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
	var sign_x := -1.0 if _view.get("opposite", false) else 1.0
	_wrong_time = _wrong_time + dt if not Events.platform(_sim.event) and velocity.dot(surface.tangent) * sign_x < -3.0 else 0.0
	%HUD.wrong = _wrong_time > 0.42
	%HUD.reconnecting = online and GameSession.state == "reconnecting"
	%HUD.speed = roundi(speed * 3.6)
	%HUD.approach(surface, velocity)
	var path: PackedVector2Array = _sim.course_for(_view).path
	var next := path[int(_view.gate) * (path.size() / 8)]
	%HUD.distance = roundi(Vector2(_view.x, _view.z).distance_to(next))
	%HUD.gear = -1 if velocity.dot(forward) < -0.6 else gear
	if not _paused and (_view.finish_ms == 0 or $Fleet.finish_shot(_view.id)):
		var pedal: float = %Controls.axes.y
		if %HUD.shared or _finished or couch:
			pedal = _view.get("throttle", 0.0)
		var last: bool = (
			_sim.frame.phase == "racing" and _sim.laps > 1 and _view.lap == _sim.laps
			and not practice and not _sim.frame.has("drill") and _sim.event not in Events.DURATIONS
		)
		Sound.cabin(dt, $Chase._inside, local.driver_view.tunnel, last, local.driver_view.scraping)
		Sound.driving(dt, speed, pedal, shown.drifting, gear)
		Sound.rivals(dt, shown, _sim.frame.cars, _roster, $Chase.global_basis.x, -$Chase.global_basis.z)


func _feedback(dt: float) -> void:
	if (
		_results or _paused or watching_replay() or not %Controls._focused
		or _sim.frame.phase != "racing" or (online and GameSession.state != "in_room")
		or (_finished and not _split)
	):
		_rumble.stop()
		return
	var local_cars: Array = _hybrid.local_states if _hybrid else _sim.frame.cars
	_rumble.tick(dt, Profile.rumble, %Controls._pad, _driver, couch, local_cars,
		Profile.handheld_rumble if Profile.handheld else 0)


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
		$Chase.hit(power, $Fleet.vehicles[id].impact_direction)
		Sound.effect("crash", 0.35 + power * 0.64, 1.2 - power * 0.45)
		if power >= 0.45:
			Sound.effect("splat", 0.78, 1.05 + power * 0.35)
		if power >= .61:
			Sound.scream(power)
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
			_mark_gate()
		return
	var number := maxi(1, ceili(-frame.time_ms / 1000.0)) if frame.phase == "countdown" else 0
	if number != _count:
		if number > 0 or frame.time_ms < 850:
			Sound.effect("tick" if number > 0 else "go")
		_count = number
	if _driver.gate != _gate:
		_gate = _driver.gate
		_mark_gate()
		if _driver.lap == _lap and frame.time_ms > 850:
			Sound.effect("ring", 0.55, 1.0 + _gate * 0.052)
	if _driver.fall > 0 and not _fall:
		Sound.effect("drop", 0.73)
		Sound.scream(.78)
	elif _driver.air > 0 and not _air:
		Sound.effect("spring", 0.59)
	_fall = _driver.fall > 0
	_air = _driver.air > 0
	if frame.has("drill"):
		_lap = _driver.lap
		if _drill_count < frame.drill.completed:
			_drill_count = frame.drill.completed
			%HUD.notify("Run  %s" % Data.format_time(frame.drill.last_ms), 1.5, UI.MINT)
			Sound.effect("lap")
	elif practice:
		_lap = _driver.lap # Free drive wraps, there is no final lap.
	elif _driver.lap > _lap:
		_lap = _driver.lap
		%HUD.notify("Final lap!" if _lap == _sim.laps else "Lap %d" % _lap, 1.45, UI.MINT)
		Sound.effect("lap")
	if _driver.hits > _hits:
		_hits = _driver.hits
		if _story and frame.time_ms - _last_quip_ms > 22000 and _hits % 3 == 1:
			_last_quip_ms = frame.time_ms
			%HUD.notify("Bloop  ·  That was our good door!", 1.7)
		else:
			%HUD.notify("SPLAT!", 0.82)
	if _driver.recoveries != _recoveries:
		_recoveries = _driver.recoveries
		var note := "Back inside!" if _sim.event == "seek" else "Back to checkpoint"
		if _story and frame.time_ms - _last_quip_ms > 22000:
			_last_quip_ms = frame.time_ms
			%HUD.notify("GPS  ·  Scenic route selected", 1.75, UI.MINT)
		else:
			%HUD.notify("Try again!" if frame.has("drill") else note, 1.0)
	if _sim.event != "" and not _split and _driver.finish_ms == 0:
		_objective_cues()
	if _driver.finish_ms != 0 and not _finished:
		_finished = true
		circuit.set_next_gate(-1)
		%Controls.enable(false)
		$Fleet.move_ghost({}, _driver)
		if not $Fleet.finish_shot(_id):
			Sound.silence_car()
		Sound.effect("finish")
		if _eligible() and _driver.finish_ms > 0:
			_record = Profile.record_result(_sim.track.id, _sim.laps, _driver.finish_ms, _sim.adaptive, _roster.size() > 1)
			if _record and _ghost and Profile.persistent:
				_ghost.write(_roster[_id].car)
		_switch_target()


func _objective_cues() -> void:
	# Compare against the last public state. An unchanged snapshot, replay,
	# or a reconnected car must not fire the same effect every frame.
	var job := int(_driver.get("job", 0))
	var meter := int(_driver.get("meter", 0))
	var until := int(_driver.get("until", 0))
	var lap := int(_driver.lap)
	if not _objective.is_empty():
		var cue := ""
		var alert := false
		match _sim.event:
			"kiri":
				if until > _objective.until:
					if job == 1:
						cue = "Passenger aboard!"
					elif job == 3:
						cue = "Fare paid!"
					elif job == 2:
						cue = "Missed stop!"
						alert = true
						Sound.effect("scream", .73)
			"chained":
				if until > _objective.until:
					cue = "Chain pulled you back!"
					alert = true
			"haunted":
				if lap > _objective.lap:
					cue = "Ghosts on the road!"
			"crown":
				if job != _objective.job:
					cue = "Crown stolen!" if not job else "Crown captured!"
					alert = not job
			"sabotage":
				if lap > _objective.lap:
					cue = "Trap armed at %d!" % job
				elif until > _objective.until:
					cue = "Trap sprung!"
			"bounty":
				if meter > _objective.meter:
					cue = "Bounty claimed!"
			"convoy":
				if meter < _objective.meter:
					cue = "Cargo hit!  -%d%%" % (_objective.meter - meter)
					alert = job != 2
			"boss":
				if job < _objective.job:
					cue = "Boss caught a driver!"
					alert = true
		if cue:
			%HUD.notify(cue, 1.24, UI.HONEY if alert else UI.MINT)
			if not alert:
				Sound.effect("ring", .64, 1.663)
	_objective = {"job": job, "meter": meter, "until": until, "lap": lap}


func _show_results() -> void:
	if _results or _ending:
		return
	if _actions:
		_actions.hide()
	_rumble.stop()
	_watch.hide()
	_flight.finish($Chase)
	Sound.pause_mix(true)
	$Mirror.stop()
	results_started.emit()
	%Panel.hide()
	%HUD.hide()
	%Tools.hide()
	%Controls.enable(false)
	if _split:
		_split.hide()
	if _radio:
		_radio.hide()
	if _sim is ExhibitionRace:
		_board = {"lab": _sim.summary(), "crossings": _sim.crossings, "event": "", "outcome": "", "split": false,
			"auto_highlight": false, "sudden_death": false}
		var times: Dictionary[int, int] = _sim.pace_times()
		if times and series.previous_ms:
			_board.previous_ms = series.previous_ms
		elif times:
			_board.swap_lanes = swap_lanes.emit.bind(times)
		elif _sim.matched() and not _sim.challenger.degraded:
			_board.lab += "   ·   No comparison. Both bots must finish all jumps without a reset."
	else:
		_board = _race_results()
	_ending = RaceEnd.new()
	$Canvas.add_child(_ending)
	_ending.present(_sim.frame, _roster, _driver, _sim.track.name, _board)


func _race_results() -> Dictionary:
	# No grid place, records or unlocks are granted to late spectators.
	var cup: Dictionary = GameSession.cup if online else series.score(_sim.frame.cars, _roster)
	var next_course := ""
	if not online and series.has_next():
		next_course = Data.tracks[series.course_ids[series.current + 1]].name
	var unlocked := online_rewards
	var xp := online_xp
	if _story and not series.has_next():
		story_result = RoadTrip.result(Profile.story, series.config, _sim.frame, cup)
		if story_result:
			Profile.story = story_result.state
			story_result.aid = series.config.story_assist
	if not online and not challenge and not series.config.get("trial", false) and not series.config.get("drill"):
		var xp_before := Profile.career.xp()
		unlocked = Profile.log_race(_sim.track.id, _sim.laps, _driver, _roster[_id],
			_roster.size(), false, _mode_label(cup))
		xp = {"before": xp_before, "after": Profile.career.xp()}
		if story_result:
			story_result.saved = Profile.last_save_ok
	var report := online_report
	if not online and not challenge and not series.config.get("trial", false) and (_roster.size() > 1 or couch):
		series.recap.add(_sim.frame.cars, _roster, _sim.track.name)
		report = series.recap.current
	var reel := Reel.select(_tape)
	var highlight := not reel.is_empty()
	var extras := {
		"event": _sim.event, "outcome": Events.outcome(_sim.event, _sim.frame.cars),
		"awards": Awards.tally(_sim.frame.cars, _roster), "cup": cup,
		"claims": Claims.compile(_sim.frame.cars, _roster, rivalries), "report": report,
		"trial": not online and series.config.get("trial", false),
		"unlocked": unlocked, "xp": xp, "next_course": next_course, "split": _split != null,
		"replay": _tape.frames >= 2, "highlight": highlight, "partial": _tape.start_ms > 200,
		"highlights": reel, "tape": _tape,
		"sudden_death": bool(_sim.mods & Rules.DEATH),
	}
	if _story:
		extras.story = story_result
	if online and not GameSession.court.is_empty():
		var moment := int(GameSession.court.at_ms)
		extras.case_available = _tape.frames >= 2 and _tape.start_ms <= moment and _tape.end_ms + 60 >= moment
		%Panel.replay_case.connect(_play_case)
	if challenge and not _guest_ghost.is_empty():
		extras.ghost = _guest_ghost
	# A timeout, elimination or team victory can end the race without a
	# finish-line shot. Give every ending its own beat before the reel.
	extras.auto_highlight = _story.is_empty() and highlight and (
		reel.any(func(shot): return shot.has("gap")) or _tape.highlight_ms >= 0)
	return extras


func _present_board() -> void:
	_ending.hide()
	_ending.queue_free()
	_ending = null
	_results = true
	%Panel.results(_sim.frame, _driver, _roster, online, _record, _board)
	if _board.auto_highlight:
		_play_replay(true)
	_board = {}


func _mode_label(cup: Dictionary) -> String:
	if _story:
		return "Story  ·  " + _story.title
	if _sim.event:
		return Events.title(_sim.event)
	if challenge:
		return "Ghost challenge"
	if cup.get("rounds", 1) > 1:
		return "Grand Prix %d/%d" % [cup.round, cup.rounds]
	if _split:
		return "Split screen"
	if couch:
		return "Shared car"
	if _sim.mods or series.config.get("start_rules", {}):
		return "Custom race"
	return "Time trial" if _roster.size() == 1 else "Solo"
