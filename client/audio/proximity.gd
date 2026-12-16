extends Control
## Room-only speech. The microphone is started on a fresh press, stopped on
## release or lost focus, and never passed to the replay or persistence layers.
const UI := preload("res://client/ui/widgets.gd")
const Speech := preload("res://client/audio/speech.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const BUS := &"Talk input"
const MAX_SOURCES := 4
var _race: Node
var _status := Label.new()
var _mic: AudioStreamPlayer
var _capture: AudioEffectCapture
var _frames := 0
var _sequence := 0
var _sources := {}
var _held := ""
var _notice := ""
var _until := 0
var _silent := 0
var _active := false
var _focused := true


func setup(race: Node) -> void:
	_race = race
	name = "Proximity"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status.theme = UI.STYLE
	_status.theme_type_variation = "Heading"
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_stylebox_override("normal", UI.shape(Color(0.075, 0.05, 0.18, 0.90), 16))
	_status.clip_text = true
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_status)
	Input.joy_connection_changed.connect(_pad_changed)
	GameSession.voice_received.connect(_hear)
	GameSession.voice_muted.connect(_clean)
	Profile.changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	hide()


func _layout() -> void:
	if not _race:
		return
	var safe := Profile.safe_insets(self)
	var touch := Profile.has_touch_controls()
	var bounds := Layout.touch_bounds(size, safe, Profile.mobile_control, Profile.touch_inset)
	var bottom := bounds[0].end.y if touch else size.y - safe.w - 8
	# Classic races use the same bottom row for reactions as crews use
	# for directions. Free drive has neither.
	if not _race.get_node("%HUD").practice:
		bottom -= 64 if touch else 54
	_status.size = Vector2(minf(272, bounds[1].position.x - bounds[0].end.x - 20) if touch else 236, 58 if touch else 34)
	_status.position = Vector2((size.x - _status.size.x) * 0.5, bottom - _status.size.y).round()


func _allowed() -> bool:
	return _focused and _race and not _race._paused and not _race._results and not _race.watching_replay() \
		and not GameSession.finished and GameSession.state == "in_room" \
		and GameSession.phase in ["practice", "racing", "countdown"] and _race.is_physics_processing()


func _input(event: InputEvent) -> void:
	if not _active or Profile.voice_mode != 2 or not _allowed():
		return
	var control := ""
	var pressed := false
	if event is InputEventKey and not event.echo and event.keycode == Profile.keys.talk:
		# Pasting or using an OS shortcut must not start a transmission.
		if event.pressed and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			return
		control = "key"
		pressed = event.pressed
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_DPAD_UP:
		control = "pad%d" % event.device
		pressed = event.pressed
	elif event is InputEventScreenTouch and Profile.has_touch_controls():
		control = "touch%d" % event.index
		pressed = event.pressed and not event.canceled
		if pressed and not _status.get_rect().has_point(make_canvas_position_local(event.position)):
			return
		if pressed or control == _held:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT and Profile.has_touch_controls():
		control = "mouse"
		pressed = event.pressed and not event.canceled
		if pressed and not _status.get_rect().has_point(make_canvas_position_local(event.position)):
			return
		if pressed or control == _held:
			get_viewport().set_input_as_handled()
	else:
		return
	if pressed and GameSession.local_party and not GameSession.local_party.mic_allowed(event):
		return
	if pressed and _held.is_empty():
		_held = control
		_start_mic()
	elif not pressed and control == _held:
		_stop_mic()


func _pad_changed(device: int, connected: bool) -> void:
	# An unplugged controller never sends its final button-up event.
	if not connected and _held == "pad%d" % device:
		_stop_mic()


func _still_pressed() -> bool:
	# A modal can intercept a release. Do not resume speech on a stale hold.
	if _held == "key":
		return Input.is_key_pressed(Profile.keys.talk)
	if _held == "mouse":
		return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _held.begins_with("pad"):
		var device := _held.trim_prefix("pad").to_int()
		return device in Input.get_connected_joypads() and Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP)
	# Touch release/cancel events identify the owning finger in _input.
	return _held.begins_with("touch")


func _start_mic() -> void:
	if OS.get_name() == "Android" and not OS.request_permission("RECORD_AUDIO"):
		_held = ""
		_notice = "Allow mic access, then hold again"
		_until = Time.get_ticks_msec() + 3200
		return
	if not _capture:
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, BUS)
		AudioServer.set_bus_mute(bus, true)
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 0.25
		AudioServer.add_bus_effect(bus, _capture)
		_mic = AudioStreamPlayer.new()
		_mic.stream = AudioStreamMicrophone.new()
		_mic.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		_mic.bus = BUS
		add_child(_mic)
		_frames = roundi(AudioServer.get_mix_rate() * 0.04)
	_silent = Time.get_ticks_msec()
	_until = 0
	_capture.clear_buffer()
	_mic.play()


func _stop_mic() -> void:
	_held = ""
	if _mic:
		_mic.stop()
		_capture.clear_buffer()


func _talk() -> void:
	if not _mic or _held.is_empty() or not _mic.playing:
		return
	if _capture.get_frames_available() > 3 * _frames:
		_capture.clear_buffer()
	while _capture.can_get_buffer(_frames):
		var pcm := _capture.get_buffer(_frames)
		var peak := 0.0
		for sample in pcm:
			peak = maxf(peak, absf(sample.x + sample.y))
		if peak > 0.003:
			_silent = Time.get_ticks_msec()
		if Time.get_ticks_msec() - _silent < 500:
			GameSession.send_voice(Speech.encode(pcm, _sequence))
			_sequence = (_sequence + 1) & 255


func _hear(id: int, packet: PackedByteArray) -> void:
	if not _active or not _allowed() or not Profile.voice_mode or GameSession.muted(id):
		return
	if id == GameSession.player_id or (not _sources.has(id) and _sources.size() >= MAX_SOURCES):
		return
	var team := GameSession.team_id(id)
	var fleet: Node = _race.get_node("Fleet")
	if not fleet.vehicles.has(team) or not fleet.vehicles.has(_race._id):
		return
	var offset: Vector3 = fleet.vehicles[team].global_position - fleet.vehicles[_race._id].global_position
	var pan := Speech.stereo(offset, _race.get_node("Chase").global_basis.x)
	if pan.is_zero_approx():
		return
	if id not in _sources:
		if not GameSession.voice_labels.has(id):
			return
		var player := AudioStreamPlayer.new()
		var stream := AudioStreamGenerator.new()
		stream.mix_rate = Speech.RATE
		stream.buffer_length = 0.16
		player.stream = stream
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(player)
		player.play()
		_sources[id] = {"player": player, "id": id, "last": 0, "seq": -1}
	var voice: Dictionary = _sources[id]
	if packet[1] == voice.seq:
		return
	voice.seq = packet[1]
	voice.last = Time.get_ticks_msec()
	var playback: AudioStreamGeneratorPlayback = voice.player.get_stream_playback()
	if playback and playback.can_push_buffer(Speech.FRAMES):
		var volume: float = Profile.voice_level * Profile.master * 0.0001
		playback.push_buffer(Speech.decode(packet, pan * volume))


func _clean() -> void:
	for id in _sources.keys():
		if not _active or GameSession.muted(id) or not GameSession.voice_labels.has(id) \
				or Time.get_ticks_msec() - _sources[id].last > 420:
			_sources[id].player.stop()
			_sources[id].player.queue_free()
			_sources.erase(id)


func _process(_delta: float) -> void:
	_active = Profile.voice_mode != 0 and _allowed()
	GameSession.set_voice(Profile.voice_mode if _active else 0)
	_clean()
	if not _held.is_empty() and (not _active or Profile.voice_mode != 2 or not _still_pressed()):
		_stop_mic()
	visible = _active and (Profile.voice_mode == 2 or not _sources.is_empty())
	if not visible:
		return
	_talk()
	var now := Time.get_ticks_msec()
	var color := UI.MINT
	var caption := "Hold to talk" if Profile.has_touch_controls() else "Talk   ·   %s  /  D-pad up" % OS.get_keycode_string(Profile.keys.talk)
	if _until > now:
		caption = _notice
	elif not _held.is_empty():
		color = UI.HONEY
		caption = "MIC ON   ·   Nearby" if now - _silent < 1500 else "No sound   ·   Check mic"
	elif not _sources.is_empty():
		var source: Dictionary = _sources.values()[0]
		caption = "Voice   ·   " + str(GameSession.voice_labels[source.id])
		if _sources.size() > 1:
			caption += "  +%d" % (_sources.size() - 1)
	_status.text = caption
	_status.add_theme_color_override("font_color", color)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_focused = false
		_stop_mic()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_focused = true


func _exit_tree() -> void:
	_stop_mic()
	if _capture:
		var bus := AudioServer.get_bus_index(BUS)
		if bus > 0:
			AudioServer.remove_bus(bus)
	GameSession.set_voice(0)
