extends Control

signal back_requested
signal garage_requested
signal prepare_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Course := preload("res://client/ui/course_picker.gd")
const PlayerRow := preload("res://client/ui/player_row.gd")
const ROW_SCENE := preload("res://client/ui/player_row.tscn")
const ERROR_COLOR := Color("#a33351")

var _rows: Dictionary[int, PlayerRow] = {}
var _is_ready := false
var _course := Course.new()
var _car_button: Button
var _start_button: Button
var _preparing := false


func _ready() -> void:
	%Server.visible = not OS.has_feature("web") and Endpoint.launch_url().is_empty()
	if %Server.visible:
		%Server.text = Endpoint.preferred
		var default_url := str(ProjectSettings.get_setting("slimmy/network/server_url", ""))
		if default_url.is_empty() and OS.is_debug_build():
			default_url = Endpoint.LOCAL_URL
		if not default_url.is_empty():
			%Server.placeholder_text = "Server   ·   " + default_url
		%Server.text_changed.connect(func(_value): _notice(""))
		%Server.text_submitted.connect(func(_value): %PlayerName.grab_focus())
	%Back.pressed.connect(back)
	%Options.add_child(_course)
	_course.selected.connect(GameSession.set_circuit)
	_car_button = UI.button("Garage", garage_requested.emit, "Quiet", 49)
	%Options.add_child(_car_button)
	_start_button = UI.button("Start race", GameSession.start_race, "Primary", 59)
	_start_button.name = "StartRace"
	%Options.add_child(_start_button)
	%PlayerName.text_changed.connect(func(_value): _notice(""))
	%PlayerName.text_submitted.connect(_submit_name)
	%InviteCode.text_changed.connect(_format_code)
	%InviteCode.text_submitted.connect(func(_value): _join())
	%Create.pressed.connect(_create)
	%Join.pressed.connect(_join)
	%Cancel.pressed.connect(GameSession.leave_room)
	%Leave.pressed.connect(GameSession.leave_room)
	%Wave.pressed.connect(_send_wave)
	%WaveCooldown.timeout.connect(func(): %Wave.disabled = GameSession.state != "in_room")
	%Ready.pressed.connect(_ready_pressed)
	%Copy.visible = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	%Copy.pressed.connect(_copy_code)
	%CopyTimer.timeout.connect(func(): %Copy.text = "Copy")

	GameSession.state_changed.connect(_refresh)
	GameSession.error_received.connect(func(message): _notice(message, true))
	GameSession.wave_received.connect(_wave_received)
	resized.connect(_layout)
	set_process(DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD))
	_refresh()


func _layout() -> void:
	var portrait := size.x < size.y
	%Layout.vertical = portrait
	%Layout.add_theme_constant_override("separation", 15 if portrait else 52)
	%CourseHeader.visible = not portrait
	_course.compact(portrait)
	%Hero.custom_minimum_size = Vector2(520, 530)
	if portrait:
		%Hero.custom_minimum_size = Vector2(430, 350)


func back() -> void:
	if GameSession.state != "idle":
		GameSession.leave_room()
	else:
		back_requested.emit()


func gamepad_default() -> Control:
	if GameSession.state == "connecting":
		return %Cancel
	if GameSession.state == "reconnecting":
		return %Leave
	if %Room.visible:
		return %Ready if _start_button.disabled else _start_button
	if %PlayerName.text.strip_edges().is_empty():
		return %PlayerName
	return %Create if %InviteCode.text.is_empty() else %Join


func _process(_delta: float) -> void:
	var keyboard := DisplayServer.virtual_keyboard_get_height()
	var focus := get_viewport().gui_get_focus_owner()
	if keyboard <= 0 or focus is not LineEdit:
		%Stage.position.y = 0.0
		return
	var bottom: float = focus.get_global_rect().end.y - %Stage.position.y
	var available := size.y * (1.0 - float(keyboard) / get_window().size.y)
	%Stage.position.y = minf(0, available - bottom - 12)


func _format_code(text: String) -> void:
	_notice("")
	if text == text.to_upper():
		return
	var caret: int = %InviteCode.caret_column
	%InviteCode.text = text.to_upper()
	%InviteCode.caret_column = caret


func _submit_name(_text: String) -> void:
	if %InviteCode.text.is_empty():
		_create()
	else:
		_join()


func _create() -> void:
	if _select_server():
		GameSession.create_room(%PlayerName.text, Profile.model, Profile.paint)


func _ready_pressed() -> void:
	if _is_ready or prepare_requested.get_connections().is_empty():
		GameSession.set_ready(not _is_ready)
	elif not _preparing:
		preparing(true)
		prepare_requested.emit()


func preparing(active: bool) -> void:
	_preparing = active
	_refresh()


func _join() -> void:
	if _select_server():
		GameSession.join_room(%PlayerName.text, %InviteCode.text, Profile.model, Profile.paint)


func _select_server() -> bool:
	if not %Server.visible:
		return true
	var server := Endpoint.from_field(%Server.text, OS.is_debug_build())
	if server.is_empty() and not %Server.text.strip_edges().is_empty():
		_notice("Enter a host such as play.example.com or localhost.", true)
		return false
	if server != Endpoint.preferred:
		Endpoint.preferred = server
		Profile.update()
	if Endpoint.resolve().is_empty():
		_notice("Enter the host your friends use, or localhost for a local server.", true)
		return false
	return true


func _copy_code() -> void:
	DisplayServer.clipboard_set(GameSession.room_code)
	%Copy.text = "Copied"
	%CopyTimer.start()


func _notice(message: String, is_error := false) -> void:
	%Status.text = message
	%Status.visible = not message.is_empty()
	if is_error:
		%Status.add_theme_color_override("font_color", ERROR_COLOR)
	else:
		%Status.remove_theme_color_override("font_color")


func _refresh() -> void:
	var connecting := GameSession.state == "connecting"
	var reconnecting := GameSession.state == "reconnecting"
	%Room.visible = GameSession.state == "in_room" or reconnecting
	%Setup.visible = %Room.visible
	%Hero.visible = not %Room.visible
	%Back.visible = not %Room.visible and not connecting
	%Entry.visible = not %Room.visible
	%PlayerName.editable = not connecting
	%Server.editable = not connecting
	%InviteCode.editable = not connecting
	%Create.disabled = connecting
	%Join.disabled = connecting
	%Cancel.visible = connecting
	%Leave.text = "Cancel" if reconnecting else "Leave"
	%Wave.disabled = reconnecting or not %WaveCooldown.is_stopped()
	%Ready.disabled = reconnecting or _preparing
	_notice("")
	if connecting:
		_notice("Connecting…")
	elif reconnecting:
		_notice("Connection lost. Reconnecting…")
	if not %Room.visible:
		%Copy.text = "Copy"
	%RoomCode.text = GameSession.room_code
	%Count.text = "Players   %d / %d" % [GameSession.players.size(), GameSession.capacity]
	if %Room.visible:
		_refresh_setup(reconnecting)
	_refresh_players()
	if _preparing:
		%Ready.text = "Loading…"
	_layout()


func _refresh_setup(reconnecting: bool) -> void:
	var host := GameSession.is_host()
	var players := GameSession.players
	_course.display(GameSession.track_id, GameSession.laps, host and not reconnecting)
	%CourseHeader.text = "Race setup" if host else "Circuit"
	_car_button.text = "Garage   ·   " + Data.cars[Profile.model].name
	_car_button.disabled = reconnecting or _preparing or GameSession.phase != "lobby"
	var ready := players.all(func(p): return p.ready and p.online)
	_start_button.disabled = reconnecting or not host or players.size() < 2 or not ready
	if not host:
		_start_button.text = "Waiting for host"
	elif players.size() < 2:
		_start_button.text = "Invite a friend"
	elif not ready:
		_start_button.text = "Waiting for drivers"
	else:
		_start_button.text = "Start race"


func _refresh_players() -> void:
	# Keep live rows across updates so other players can wave while someone readies up.
	var members: Array[int] = []
	for player in GameSession.players:
		var id := int(player.id)
		members.append(id)
		if not _rows.has(id):
			_rows[id] = ROW_SCENE.instantiate()
			%Roster.add_child(_rows[id])
		_rows[id].display(player, id == GameSession.player_id)
		if id == GameSession.player_id:
			_is_ready = player.ready
			%Ready.text = "Unready" if _is_ready else "Ready"
	for id in _rows.keys():
		if id not in members:
			_rows[id].queue_free()
			_rows.erase(id)


func _send_wave() -> void:
	%Wave.disabled = true
	%WaveCooldown.start()
	GameSession.wave()


func _wave_received(id: int) -> void:
	if _rows.has(id):
		_rows[id].wave()
