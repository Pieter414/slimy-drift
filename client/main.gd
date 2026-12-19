extends Node
## Owns navigation. A dropped socket can move a driver back to the invite
## form without a race having to own or recreate that connection.
const Data := preload("res://client/game/catalog.gd")
const Social := preload("res://client/network/social.gd")
const Lobby := preload("res://client/ui/lobby.tscn")
const Options := preload("res://client/ui/settings.tscn")
const Workshop := preload("res://client/ui/workshop.gd")
const Tutorial := preload("res://client/ui/tutorial.gd")
const Race := preload("res://client/driving/race.tscn")
const LocalRace := preload("res://client/driving/local_race.gd")
const Preparation := preload("res://client/driving/preparation.gd")
const GridCache := preload("res://client/driving/grid_cache.gd")
const Gamepad := preload("res://client/ui/gamepad.gd")
const Series := preload("res://client/game/series.gd")
const Exhibition := preload("res://client/lab/exhibition.gd")
const BotLab := preload("res://client/ui/bot_lab.gd")
const RoadTrip := preload("res://client/story/road_trip.gd")
const TravelBoard := preload("res://client/ui/trip/travel_board.gd")
const DrillSetup := preload("res://client/ui/drill_setup.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const ReplayLibrary := preload("res://client/ui/replay_library.gd")
const Tape := preload("res://client/replay/tape.gd")
const UpdateNotice := preload("res://client/ui/update_notice.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const UI := preload("res://client/ui/widgets.gd")
const ClubClient := preload("res://client/network/club_client.gd")
var _presence := ClubClient.new()
var _gamepad := Gamepad.new()
var _stage: Preparation
var _grid_cache := GridCache.new()
var _update := UpdateNotice.new()
var _series: Series
var _lab: BotLab
var _trip: TravelBoard
var _trip_drill: DrillSetup
var _trip_return := ""
var _library: ReplayLibrary
var _library_selection := ""
var _replay: Tape
var _challenge := 0
var _recorded_online := false
var _online_rewards := PackedStringArray()
var _online_xp := {}
var _lobby: Control
var _race: Node
var _options: Control
var _tutorial: Tutorial
var _workshop: Workshop
var _online := false
var _opening := false
var _launch_id := 0
var _rivalries := {}
var _recap := preload("res://client/game/friendship.gd").new()
var _reported := false
var _loading_laps := 0
var _loading_revision := 0
var _fps_home := Vector2.ZERO
var _last_hover := 0


func _ready() -> void:
	get_window().title = "Slimmy Drift Bot Lab"
	get_tree().quit_on_go_back = false
	add_child(_presence)
	_presence.completed.connect(func(_op: String, _data: Dictionary):
		if is_instance_valid(_lobby):
			_lobby.social_notice()
	)
	var pulse := Timer.new()
	pulse.wait_time = 4.0
	pulse.timeout.connect(_keep_presence)
	pulse.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pulse)
	pulse.start()
	_gamepad.scope = _controller_screen
	_gamepad.navigation_changed.connect($Menu.navigation)
	_gamepad.back_requested.connect(_back)
	_gamepad.device_changed.connect(_device_changed)
	add_child(_gamepad)
	_grid_cache.candidate = _preview_grid
	_grid_cache.compact = Profile.handheld or OS.has_feature("web")
	add_child(_grid_cache)
	get_window().size_changed.connect(_layout)
	_layout()
	%Loading.cancel_requested.connect(_cancel_preparation)
	%Loading.warm_menu()
	$Menu.play_solo.connect(_begin.bind(false))
	$Menu.play_online.connect(_online_menu)
	$Menu.open_friends.connect(func():
		_online_menu()
		_lobby.open_friends()
	)
	$Menu.open_replays.connect(_replays)
	$Menu.open_story.connect(_open_trip)
	$Menu.open_lab.connect(_open_lab)
	$Menu.open_settings.connect(_settings)
	$Menu.open_guide.connect(_guide)
	$Menu.open_workshop.connect(_edit_track)
	$Menu.garage_closed.connect(_finish_garage)
	GameSession.state_changed.connect(_connection)
	GameSession.snapshot_received.connect(_on_frame)
	GameSession.error_received.connect(_error)
	Profile.changed.connect(_show_fps)
	$Overlay/FPS.add_theme_stylebox_override("normal", UI.shape(Color(0.11, 0.075, 0.23, 0.88), 13, 0, 6))
	$Overlay/FPS.add_theme_font_override("font", UI.STYLE.get_font("font", "Heading"))
	_show_fps()
	Sound.play_music("menu")
	get_tree().node_added.connect(_wire_click)
	for button in $Menu.find_children("*", "Button", true, false):
		_wire_click(button)
	if not Profile.tutorial_seen:
		_guide()
	else:
		_open_invite()
	$Overlay.add_child(_update)
	_update.start(_can_prompt)


func _keep_presence() -> void:
	var now := Time.get_ticks_msec()
	if not _presence.busy() and now >= ClubClient.refresh_at and ClubClient.signed_in():
		ClubClient.refresh_at = now + 24_000
		_presence.send("status")


func _can_prompt() -> bool:
	return (
		not _tutorial and not _race and not _opening and not _options and not get_tree().has_group(Guide.GROUP)
		and not _library and not _lobby and not %Loading.visible
		and $Menu/Stage.is_visible_in_tree() and $Menu._page == "home"
	)


func _open_lab() -> void:
	if _lab or _race or _opening or _lobby:
		return
	$Menu/Stage.hide()
	_lab = BotLab.new()
	_lab.canceled.connect(func():
		_lab.queue_free()
		_lab = null
		$Menu/Stage.show()
		$Menu.find_child("BotLab", true, false).grab_focus()
	)
	_lab.launch.connect(func(heat: Exhibition):
		_lab.hide()
		_series = heat
		_begin(false)
	)
	$Overlay.add_child(_lab)


func _open_trip(id := "", after_win := false) -> void:
	if _trip or _race or _opening or _lobby:
		return
	$Menu/Stage.hide()
	_trip = TravelBoard.new()
	_trip.initial_id = id
	_trip.after_win = after_win
	_trip.closed.connect(_close_trip)
	_trip.depart.connect(_depart)
	_trip.practice.connect(_practice_trip)
	_trip.play_with_friends.connect(_host_trip)
	_trip.chapter_changed.connect(func(chapter: int): Sound.play_music("trip%d" % (chapter + 1)))
	$Overlay.add_child(_trip)


func _close_trip() -> void:
	_trip.queue_free()
	_trip = null
	$Menu/Stage.show()
	$Menu._home(true)
	Sound.play_music("menu")


func _depart(id: String, car: String, assist: bool, practice := {}) -> void:
	var rules := RoadTrip.config(Profile.story, id, car, Profile.driver_name, Profile.style_for(car), assist)
	if rules.is_empty() or not _trip:
		return
	if practice:
		# A drill keeps only the selected driver and course. It cannot earn
		# story stars, inherit modifiers or replace Quick Race.
		rules = {
			"track": rules.track, "drivers": rules.drivers, "drill": practice, "story_return": id,
			"laps": 2, "rounds": 1, "schedule": [], "event": "", "mods": 0,
			"level": 0, "bots": 0, "swap": false, "devices": [], "adaptive": false, "shared": false,
		}
	else:
		Profile.story.resume = id
		if not RoadTrip.mission(id).car:
			Profile.story.car = rules.drivers[0].car
		Profile.update()
	_trip.queue_free()
	_trip = null
	_series = Series.new(rules)
	_begin(false)


func _practice_trip(id: String, car: String) -> void:
	if _trip_drill or car not in RoadTrip.cars(Profile.story, id):
		return
	_trip_drill = DrillSetup.new()
	_trip_drill.course = RoadTrip.mission(id).track
	_trip_drill.canceled.connect(func():
		_trip_drill.queue_free()
		_trip_drill = null
		_trip.show()
		UI.focus(_trip.gamepad_default())
	)
	_trip_drill.launch.connect(func(settings: Dictionary):
		_trip_drill.queue_free()
		_trip_drill = null
		_depart(id, car, false, settings)
	)
	_trip.hide()
	$Overlay.add_child(_trip_drill)
	_trip_drill.close_button.text = "Trip map"


func _host_trip(id: String) -> void:
	# Only room rules travel. A host and one friend must fit on the grid.
	var rules := Social.sanitize(RoadTrip.config(Profile.story, id))
	if rules.is_empty() or not _trip:
		return
	rules.bots = mini(rules.bots, 8)
	_trip_return = id
	_close_trip()
	_online_menu()
	_lobby.offer_challenge(RoadTrip.mission(id).title, rules)


func _replays() -> void:
	$Menu/Stage.hide()
	_library = ReplayLibrary.new()
	_library.reopen = _library_selection
	_library_selection = ""
	$Overlay.add_child(_library)
	_library.closed.connect(_close_library)
	_library.play.connect(_load_replay)
	_library.challenge.connect(_load_replay)


func _close_library() -> void:
	_library.queue_free()
	_library = null
	$Menu/Stage.show()
	UI.focus($Menu.find_child("Replays", true, false) if $Menu._page == "studio" else $Menu.find_child("Solo", true, false))


func _load_replay(tape: Tape, driver_id := 0) -> void:
	_library_selection = _library.reopen
	_close_library()
	_replay = tape
	_challenge = driver_id
	if driver_id:
		_series = Series.new($Menu.single_car_config(tape.track.id, tape.laps, tape.mods))
	_begin(false)


func _edit_track() -> void:
	$Menu/Stage.hide()
	_workshop = Workshop.new()
	$Overlay.add_child(_workshop)
	_workshop.closed.connect(func():
		_workshop.queue_free()
		_workshop = null
		$Menu/Stage.show()
		UI.focus($Menu.find_child("Workshop", true, false) if $Menu._page == "studio" else $Menu.find_child("Solo", true, false))
	)
	_workshop.trial.connect(func(id: String):
		var config: Dictionary = $Menu.single_car_config(id, 1)
		config.trial = true
		_series = Series.new(config)
		_workshop.hide()
		_begin(false)
	)


func _guide() -> void:
	if _tutorial:
		return
	var cold_garage := OS.has_feature("web") and not Profile.tutorial_seen
	$Menu/Stage.hide()
	_tutorial = Tutorial.new()
	$Overlay.add_child(_tutorial)
	$Overlay.move_child(_tutorial, 0)
	_tutorial.closed.connect(func():
		_tutorial = null
		# First launch hid the showroom before its viewport drew a frame.
		# Present the cover before WebGL links the car-paint shaders.
		if cold_garage:
			%Loading.warm_menu("Preparing the garage...")
			await get_tree().process_frame
			await get_tree().process_frame
		$Menu/Stage.show()
		if _open_invite():
			return
		UI.focus($Menu.find_child("Solo", true, false))
	)


func _wire_click(child: Node) -> void:
	if child is not Button or child.pressed.is_connected(_click):
		return
	child.pressed.connect(_click.bind(child))
	if child.focus_mode == Control.FOCUS_ALL:
		child.mouse_entered.connect(_hover.bind(child))
		child.button_down.connect(_press.bind(child))


func _hover(button: Button) -> void:
	# A modal can slide under a stationary pointer. It should stay quiet.
	if button.disabled or Profile.handheld or Input.get_last_mouse_velocity().length_squared() < 81.:
		return
	var now := Time.get_ticks_msec()
	if now - _last_hover > 100:
		Sound.effect("select", .085, 1.28)
		_last_hover = now


func _press(button: Button) -> void:
	if Profile.reduced_motion or button.disabled or not button.is_visible_in_tree():
		return
	# Animate only the ink. Transforming a live button changes the nearest
	# focus neighbour, which can send a quick D-pad press to the wrong row.
	var halo := Panel.new()
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stroke := UI.shape(Color.TRANSPARENT, 13, 3)
	stroke.border_color = UI.MINT if button.theme_type_variation != &"Quiet" else UI.PURPLE
	halo.add_theme_stylebox_override("panel", stroke)
	button.add_child(halo, false, Node.INTERNAL_MODE_BACK)
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	halo.pivot_offset = button.size * .5
	var pop := halo.create_tween()
	pop.set_parallel()
	pop.tween_property(halo, "scale", Vector2(1. + 12. / maxf(1., button.size.x), 1.14), .23).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(halo, "modulate:a", 0., .23)
	pop.chain().tween_callback(halo.queue_free)


func _click(button: Button) -> void:
	var tone := 1.
	if is_instance_valid(button):
		if button.text in ["Back", "Close", "Cancel"]:
			tone = .83
		# Gamepad clicks emit pressed directly without a pointer-down event.
		if _gamepad.navigating and button.focus_mode == Control.FOCUS_ALL:
			_press(button)
	_last_hover = Time.get_ticks_msec()
	Sound.effect("select", .33, tone * randf_range(.96, 1.06))


func _layout() -> void:
	var screen := get_window()
	# Native sensors rotate between the two landscape orientations. Keep
	# a landscape canvas even in narrow desktop windows and split screen.
	var aspect := Window.CONTENT_SCALE_ASPECT_KEEP if screen.size.x <= screen.size.y else Window.CONTENT_SCALE_ASPECT_EXPAND
	if screen.content_scale_aspect != aspect:
		screen.content_scale_aspect = aspect
	_place_fps()


func _place_fps() -> void:
	var safe := Profile.safe_insets($Overlay/FPS)
	_fps_home = Vector2(safe.x + 16, safe.y + 12)
	$Overlay/FPS.position = _fps_home


func _show_fps() -> void:
	var enabled := Profile.show_fps and not _race
	$Overlay/FPS.visible = enabled
	set_process(enabled)
	if enabled:
		_place_fps()


func _process(_delta: float) -> void:
	var fps: Label = $Overlay/FPS
	var in_lobby: bool = is_instance_valid(_lobby) and _lobby.visible and not %Loading.visible
	var modal: bool = is_instance_valid(_options) or _update.visible or get_tree().has_group(Guide.GROUP)
	if in_lobby:
		modal = modal or _lobby.get_node("%CrewEditor").visible or is_instance_valid(_lobby._page)
	elif not %Loading.visible:
		modal = modal or not $Menu/Stage.is_visible_in_tree()
	fps.visible = not modal
	if not fps.visible:
		return
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	if in_lobby and _lobby.get_node("%CourseHeader").is_visible_in_tree():
		var header: Rect2 = _lobby.get_node("%CourseHeader").get_global_rect()
		fps.position = Vector2(header.end.x - fps.size.x, header.get_center().y - fps.size.y * 0.5)
	elif not %Loading.visible and $Menu.is_visible_in_tree() and $Menu._page == "solo" and is_instance_valid($Menu._course):
		# The setup card fills the top-left inset on a short landscape display.
		fps.position = $Menu._course.browse.get_global_rect().position + Vector2(12, 12)
	else:
		fps.position = _fps_home


func _open_invite() -> bool:
	var code := Social.read_invitation()
	if code.is_empty():
		return false
	_online_menu()
	_lobby.receive_invite(code)
	return true


func _online_menu() -> void:
	_rivalries.clear()
	_recap.clear()
	$Menu.hide()
	_lobby = Lobby.instantiate()
	add_child(_lobby)
	_lobby.get_node("%PlayerName").text = Profile.driver_name
	_lobby.back_requested.connect(_home)
	_lobby.garage_requested.connect(_garage)
	_lobby.prepare_requested.connect(_prepare)


func _prepare() -> void:
	if not _stage:
		GameSession.begin_loading()
		_build_stage(GameSession.track_id, GameSession.laps)
	elif _stage.complete:
		_loaded()


func _selected_car() -> Dictionary:
	if _lobby and GameSession.state == "in_room":
		var captain := GameSession.team_id()
		for player in GameSession.players:
			if player.id == captain:
				if GameSession.phase != "lobby":
					return player
				# Before start, the lobby still advertises each captain's garage choice.
				var first := not GameSession.players.any(func(p): return p.id == p.team and p.id < captain)
				var model := Events.grid_model(GameSession.options.get("event", ""), player.car, first)
				return player.merged({"car": model}, true)
	if _replay and not _challenge:
		return _replay.players[0]
	if _series:
		var player: Dictionary = _series.config.drivers[0]
		var model := Events.grid_model(_series.config.get("event", ""), player.car, true)
		return player.merged({"car": model}, true)
	return {"car": Profile.model, "paint": Profile.paint, "style": Profile.style}


func _two_way() -> bool:
	if _replay:
		return _replay.track.get("two_way", false)
	if GameSession.phase == "practice" and not _series:
		return false
	var options: Dictionary = _series.config if _series else GameSession.options
	return Events.two_way(options.get("event", ""), options.mods)


func _event_id() -> String:
	if _replay:
		return _replay.event
	if GameSession.phase == "practice" and not _series:
		return ""
	var options: Dictionary = _series.config if _series else GameSession.options
	return options.get("event", "")


func _modifiers() -> int:
	if _replay:
		return _replay.mods
	var options: Dictionary = _series.config if _series else GameSession.options
	return options.mods


func _backwards() -> bool:
	return bool(_modifiers() & Rules.REVERSE)


func _preview_grid() -> String:
	if _race or _stage or _opening or _workshop or _library or _trip:
		return ""
	if _lab:
		return GridCache.path_for(_lab.draft.track, _lab.draft.reverse, false)
	if _lobby:
		if GameSession.state == "in_room" and GameSession.phase == "lobby":
			return GridCache.path_for(GameSession.track_id, _backwards(), _two_way())
		return ""
	var options: Dictionary = $Menu._local_options if $Menu._local else $Menu._options
	return GridCache.path_for($Menu.selected_track(), bool(options.mods & Rules.REVERSE),
		Events.two_way(options.get("event", ""), options.mods))


## An empty list asks the loader to cover a last-minute online join or
## the random garage draw. A challenge also needs the guest ghost.
func _stage_models(track_id: String) -> Array:
	if _series is Exhibition:
		return _series.config.drivers.map(func(p): return p.car)
	if _online or _lobby or not _grid_cache.compact or (_series and _series.config.mods & Rules.GARAGE):
		return []
	var models := []
	if _series:
		var config := _series.config
		for player in config.drivers:
			models.append(player.car)
		models.append_array(LocalRace.rival_models(track_id, config.drivers[0].car, config.bots,
			config.get("story_models", [])))
		if config.get("event") == "kiri":
			models = ["angkot"]
		elif config.get("event") == "convoy":
			models.append("oleng")
	if _replay:
		for player in _replay.players:
			if player.car not in models:
				models.append(player.car)
	return models


func _build_stage(track_id: String, laps: int) -> void:
	_loading_laps = laps
	_loading_revision = GameSession.revision
	var selection := _selected_car()
	%Loading.begin(track_id, laps, selection.car, not (_online and _opening), _event_id(), _modifiers())
	_stage = Preparation.new()
	_stage.cache = _grid_cache
	_stage.warm_models = _stage_models(track_id)
	_stage.mods = _modifiers()
	add_child(_stage)
	_stage.progress.connect(%Loading.advance)
	_stage.loaded.connect(_loaded, CONNECT_ONE_SHOT)
	_stage.prepare(track_id, selection.car, selection.paint, _backwards(), selection.get("style", 0), _two_way())


func _loaded() -> void:
	if _opening:
		_enter_race()
	elif _lobby and GameSession.state == "reconnecting":
		%Loading.advance("Rejoining the room", 0.95)
	elif _lobby and GameSession.state == "in_room" and GameSession.phase == "lobby":
		%Loading.hide()
		_lobby.preparing(false)
		if _loading_revision == GameSession.revision:
			GameSession.set_ready(true)
		else:
			_clear_stage()


func _clear_stage() -> void:
	if _stage:
		if _stage.loaded.is_connected(_loaded):
			_stage.loaded.disconnect(_loaded)
		_stage.progress.disconnect(%Loading.advance)
		_stage.queue_free()
		_stage = null
		if _lobby:
			_lobby.preparing(false)


func _garage() -> void:
	_clear_stage()
	if GameSession.state == "in_room":
		GameSession.set_ready(false)
	_lobby.hide()
	$Menu.show()
	$Menu.garage(true)


func _finish_garage() -> void:
	$Menu.hide()
	$Menu._home()
	_lobby.show()
	GameSession.choose_car(Profile.model, Profile.paint, Profile.style)


func _settings() -> void:
	if is_instance_valid(_options):
		return
	var previous := get_viewport().gui_get_focus_owner()
	_options = Options.instantiate()
	_options.allow_restore = not _race and not _opening
	_options.restored.connect(func(): $Menu._home())
	$Overlay.add_child(_options)
	_options.closed.connect(func():
		_options = null
		if is_instance_valid(previous) and previous.is_visible_in_tree():
			previous.grab_focus()
	)


func _close_settings() -> void:
	if is_instance_valid(_options):
		_options.close()


func _connection() -> void:
	if GameSession.state == "idle":
		_rivalries.clear()
		_recap.clear()
	elif _recorded_online and GameSession.state == "in_room" and GameSession.phase == "lobby" and Profile.share_license:
		# Publish the credited result once. The seat may be using a different
		# car from the one assigned by Random Garage or a shared crew.
		for seat in GameSession.players:
			if seat.id == GameSession.player_id and seat.get("card", {}) != Profile.license_card():
				GameSession.choose_car(seat.car, seat.paint, seat.style)
				break
	if GameSession.state == "idle" or (GameSession.phase == "lobby" and GameSession.state == "in_room"):
		_recorded_online = false
		_reported = false
		_online_rewards = PackedStringArray()
		_online_xp = {}
	if _stage and _lobby and not _opening:
		# A cold renderer can block polling long enough to miss a heartbeat.
		# Keep an unfinished Ready request until we can validate the new roster.
		if GameSession.state == "reconnecting" and _lobby.is_preparing():
			return
		# A different crew can repaint its car without invalidating our
		# completed preparation. The server decides whose Ready still holds.
		var still_ready: bool = _stage.complete and GameSession.players.any(
			func(p): return p.id == GameSession.player_id and p.ready
		)
		if (
			GameSession.state != "in_room" or _stage.track_id != GameSession.track_id
			or _loading_laps != GameSession.laps or _stage.reverse != _backwards() or _stage.two_way != _two_way()
			or (_loading_revision != GameSession.revision and not still_ready)
		):
			_clear_stage()
			%Loading.hide()
		elif still_ready:
			_loading_revision = GameSession.revision
		elif _stage.complete and _lobby.is_preparing() and GameSession.phase == "lobby":
			_loaded()
	if GameSession.state == "in_room":
		if is_instance_valid(_lobby) and _lobby.visible:
			var display_name: String = _lobby.get_node("%PlayerName").text.strip_edges()
			if display_name != Profile.driver_name:
				Profile.driver_name = display_name
				Profile.update()
		if GameSession.phase in ["intro", "countdown", "racing", "results"] and not _race:
			_begin(true)
		elif GameSession.phase == "lobby" and (_race or _opening) and _online:
			_back_to_room()
	elif GameSession.state == "idle" and (_race or _opening) and _online:
		_back_to_room()


func _on_frame(_snapshot: Dictionary) -> void:
	if _lobby and _snapshot.phase == "results":
		if not _reported:
			_reported = true
			var fleet := {}
			for car in GameSession.cars():
				fleet[car.id] = car
			_recap.add(_snapshot.cars, fleet, Data.route(GameSession.track_id).name)
			_lobby.report = _recap.current
			if _race and _online:
				_race.online_report = _recap.current
		_lobby.remember_results(_snapshot)
		if not _recorded_online and not GameSession.spectating:
			_credit_online(_snapshot)
	if GameSession.phase == "practice" and _race and _race.practice:
		_race.update_practice(_snapshot)
	if not _race and not _opening and _lobby:
		_begin(true)


func _credit_online(snapshot: Dictionary) -> void:
	# A final frame and a host rematch can arrive in the same socket poll,
	# before the next race tick. Score the authoritative snapshot once.
	var id := GameSession.team_id()
	var cars := GameSession.cars()
	var slot := cars.find_custom(func(car): return car.id == id)
	var index: int = snapshot.cars.find_custom(func(car): return car.id == id)
	if slot < 0 or index < 0:
		return
	_recorded_online = true
	var cup := GameSession.cup
	var label := "Online"
	if cup.rounds > 1:
		label = "Grand Prix %d/%d" % [cup.round, cup.rounds]
	elif GameSession.options.get("event", ""):
		label = Events.title(GameSession.options.event)
	elif GameSession.mode != "classic":
		label = "Shared car"
	elif GameSession.options.mods:
		label = "Custom race"
	var xp_before := Profile.career.xp()
	_online_rewards = Profile.log_race(GameSession.track_id, GameSession.laps, snapshot.cars[index],
		cars[slot], cars.size(), true, label)
	_online_xp = {"before": xp_before, "after": Profile.career.xp()}
	if _online and _race:
		_race.online_rewards = _online_rewards
		_race.online_xp = _online_xp


func _error(message: String) -> void:
	if _race and _online:
		_race.show_notice(message)
	elif _lobby and not _lobby.visible and GameSession.state == "idle":
		$Menu.hide()
		$Menu._home()
		_lobby.show()


func _begin(is_online: bool) -> void:
	if _opening or _race:
		return
	if Profile.handheld and not is_online and not _replay and ($Menu._local or (_series and not _series.config.get("devices", []).is_empty())):
		_series = null
		$Menu._home()
		return
	_launch_id += 1
	_opening = true
	_online = is_online
	$Menu.hide()
	if _lobby:
		_lobby.hide()
	if is_online:
		if _stage and (_stage.track_id != GameSession.track_id or _stage.reverse != _backwards() or _stage.two_way != _two_way()):
			_clear_stage()
		if not _stage:
			# Late spectators and reconnects can arrive after everyone else
			# has loaded. Give them the same staged warmup as a starting seat.
			_build_stage(GameSession.track_id, GameSession.laps)
		elif _stage.complete:
			%Loading.begin(GameSession.track_id, GameSession.laps, _selected_car().car, false, _event_id(), _modifiers())
			_enter_race()
		else:
			%Loading.lock_in(false)
	elif _replay and not _challenge:
		_build_stage(_replay.track.id, _replay.laps)
	else:
		if not _series:
			_series = Series.new($Menu.race_config())
		_build_stage(_series.course().id, _series.config.laps)


func _enter_race() -> void:
	var launch := _launch_id
	%Loading.lock_in()
	await get_tree().process_frame
	await get_tree().process_frame
	# A reconnect can deliver the finish and the next lobby in one poll.
	if not _opening or launch != _launch_id:
		return
	if _online and (GameSession.state != "in_room" or GameSession.phase == "lobby"):
		_back_to_room()
		return
	_race = Race.instantiate()
	_race.online = _online
	_race.rivalries = _rivalries
	_race.online_report = _recap.current if _online and _reported else {}
	_race.online_rewards = _online_rewards
	_race.online_xp = _online_xp
	_race.series = _series
	_race.replay = _replay
	_race.challenge = _challenge
	if _stage:
		if not _online or _stage.track_id == GameSession.track_id:
			_race.circuit = _stage.take_track()
		_clear_stage()
	_race.quit_race.connect(_quit_race)
	_race.retry.connect(_restart)
	if _series is Exhibition:
		_race.swap_lanes.connect(_swap_lanes)
	_race.settings_requested.connect(_settings)
	_race.results_started.connect(_close_settings)
	if _workshop and _series and _series.config.get("trial", false):
		_race.results_started.connect(func():
			_workshop.finish(_series.course().id, _race._driver.finish_ms)
		, CONNECT_ONE_SHOT)
	add_child(_race)
	_show_fps()
	_race.get_node("%Controls").use_gamepad(_gamepad.device)
	if not _online and not _replay and _series and not _series is Exhibition and _series.current == 0:
		var remembered := preload("res://client/game/quick_race.gd").capture(_series.config, Profile.circuits)
		if remembered and remembered != Profile.quick_race:
			Profile.quick_race = remembered
			Profile.update()
	var starting := _race
	_race.set_physics_process(false)
	_race.get_node("%Controls").enable(false)
	%Loading.advance("On the grid", 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	if _race != starting or not is_instance_valid(starting):
		return
	_race.set_physics_process(true)
	_race.sync_input()
	if _race.couch and _race.couch.reconnect():
		_race.pause_on_focus_loss()
	%Loading.hide()
	_opening = false


func _discard_race() -> void:
	_opening = false
	_clear_stage()
	%Loading.hide()
	_close_settings()
	if _race:
		var old := _race
		_race = null
		remove_child(old)
		old.queue_free()
	_online = false
	_show_fps()
	Sound.end_race()


func _swap_lanes(times: Dictionary[int, int]) -> void:
	_lab.draft.swapped = not _lab.draft.swapped
	_series = Exhibition.new(_lab.draft, times)
	_discard_race()
	_begin(false)


func _restart() -> void:
	if _online:
		GameSession.rematch()
	else:
		if _race._results and _series:
			if _series is Exhibition:
				_series = Exhibition.new(_lab.draft)
			elif not _series.advance():
				_series = Series.new(_series.config)
		_discard_race()
		_begin(false)


func _back_to_room() -> void:
	_discard_race()
	_lobby.show()
	_lobby._refresh()


func _quit_race() -> void:
	if _online and GameSession.phase == "practice":
		GameSession.practice(false)
		return
	var was_online := _online
	var stop: String = _series.config.get("story_id", _series.config.get("story_return", "")) if _series else ""
	var first_clear: bool = not stop.is_empty() and _race != null and _race.story_result.get("first", false)
	_discard_race()
	if was_online:
		_lobby.show()
		GameSession.leave_room()
	else:
		$Menu.show()
		var local: bool = _series != null and not _series.config.devices.is_empty()
		_series = null
		if _lab:
			_lab.resume()
		elif _workshop:
			_workshop.show()
		elif stop:
			_open_trip(stop, first_clear)
		elif _replay:
			_replay = null
			_challenge = 0
			_replays()
		else:
			$Menu._solo(local)


func _home() -> void:
	_clear_stage()
	if _lobby:
		_lobby.queue_free()
		_lobby = null
	$Menu.show()
	$Menu._home()
	if _trip_return:
		var id := _trip_return
		_trip_return = ""
		_open_trip(id)


func _controller_screen() -> Control:
	var guide := get_tree().get_first_node_in_group(Guide.GROUP) as Control
	if guide:
		return guide
	if _update.visible:
		return _update
	if _lab and _lab.visible:
		return _lab.picker if _lab.picker else _lab
	if _library:
		return _library
	if _trip_drill:
		return _trip_drill
	if _trip:
		return _trip
	if $Menu.visible and $Menu.presets:
		return $Menu.presets
	if $Menu.visible and $Menu.gallery:
		return $Menu.gallery
	if $Menu.visible and $Menu._browser:
		return $Menu._browser
	if $Menu.visible and $Menu.drill_page:
		return $Menu.drill_page
	if $Menu.visible and $Menu.event_picker:
		return $Menu.event_picker
	if $Menu.visible and $Menu.planner:
		return $Menu.planner
	if $Menu.visible and $Menu.picker.visible:
		return $Menu.picker
	if %Loading.visible:
		return %Loading
	if is_instance_valid(_options):
		return _options
	if _workshop and _workshop.visible:
		return _workshop
	if _tutorial:
		return _tutorial
	if _race:
		return _race.controller_screen()
	return $Menu if $Menu.visible else _lobby


func _device_changed(device: int) -> void:
	if not _race or _race.couch or _race.watching_replay():
		return
	_race.get_node("%Controls").use_gamepad(device)
	if device < 0 and _gamepad.navigating and not _opening:
		_race.pause_on_focus_loss()
		_race.show_notice("Controller disconnected")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1 and not _race and not _opening:
		var page := _controller_screen()
		if page and page != %Loading:
			get_viewport().set_input_as_handled()
			if page is Guide:
				page.back()
			else:
				Guide.open(page, "bot_lab" if page is BotLab else "first", true)
		return
	if event.is_action_pressed("ui_cancel") or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed
	):
		get_viewport().set_input_as_handled()
		_back()


func _cancel_preparation() -> void:
	if not _stage or (_stage.complete and not (_lobby and _lobby.is_preparing())):
		return
	if _opening and not _online:
		_quit_race()
	elif not _opening:
		if _lobby and _lobby.is_preparing():
			GameSession.set_ready(false)
		_clear_stage()
		%Loading.hide()


func _back() -> void:
	if _gamepad.dismiss_keyboard():
		return
	var guide := get_tree().get_first_node_in_group(Guide.GROUP) as Guide
	if guide:
		guide.back()
		return
	if %Loading.visible:
		_cancel_preparation()
		return
	if _update.visible:
		_update.back()
	elif _lab and _lab.visible:
		_lab.back()
	elif _library:
		_library.back()
	elif _trip_drill:
		_trip_drill.back()
	elif _trip:
		_trip.back()
	elif is_instance_valid(_options):
		_options.back()
	elif _workshop and _workshop.visible:
		_workshop.back()
	elif _tutorial:
		_tutorial.back()
	elif _race:
		_race.toggle_pause()
	elif $Menu.visible:
		$Menu.back()
	elif _lobby:
		_lobby.back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		_back()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _race and not _online and not _opening:
		_race.pause_on_focus_loss()
