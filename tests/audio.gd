extends SceneTree
## godot --headless --path . --script res://tests/audio.gd
const Catalog := preload("res://client/game/catalog.gd")
const STEP := 1.0 / 60.0

var _sound
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.).timeout.connect(func(): quit(1))
	_sound = root.get_node("Sound")
	var settings := root.get_node("Profile")
	settings.master = 80
	settings.sfx = 75
	settings.engine = 65
	# Exercise the actual playback paths on the headless Dummy audio driver.
	_sound._muted = false
	var voices: int = _sound.get_child_count()
	_bank()
	var chapter_titles := {}
	for chapter in range(1, 9):
		_sound.play_music("trip%d" % chapter)
		var song: AudioStreamOggVorbis = _sound._music.stream
		var title: String = song.tags.get("title", "")
		_check(song.loop and song.get_length() >= 27 and title != "" and title not in chapter_titles, "Chapter %d music" % chapter)
		chapter_titles[title] = true
	_sound.begin_race("tide", "grt")
	await _stereo()
	_cabin()
	_traffic()
	_spectator()
	_traffic()
	if not _failed:
		# Cross the loop boundary at the lowest idle pitch on the audio thread.
		await create_timer(3.4).timeout
		_check(_sound._motor.playing and _sound._rubber.playing, "Driving loops stopped")
		for voice in _sound._traffic:
			_check(voice.playing, "Rival loop stopped")
	settings.master = 0
	settings.changed.emit()
	_check(_sound._motor.volume_db <= -79 and _sound._horn.volume_db <= -79, "Master mute")
	for voice in _sound._traffic:
		_check(voice.volume_db <= -79 and voice.horn.volume_db <= -79, "Remote mute")
	_sound.pause_mix(true)
	_check(_sound._motor.stream_paused and _sound._traffic[0].stream_paused, "Pause")
	_sound.end_race()
	_check(not _sound._motor.playing and not _sound._horn.playing, "Local cleanup")
	for voice in _sound._traffic:
		_check(not voice.playing and not voice.horn.playing, "Remote cleanup")
	_check(_sound.get_child_count() == voices, "Voice pool grew during playback")
	_sound._music.stop()
	# Let the Dummy driver retire the stream playbacks queued in this frame.
	await create_timer(.6).timeout
	if not _failed:
		print("Audio passed for %d cars, %d fixed voices." % [Catalog.cars.size(), voices + _sound._traffic.size()])
	quit(1 if _failed else 0)


func _bank() -> void:
	_check(_sound._engines.size() <= 1 and _sound._horns.size() <= 1, "Loaded the whole garage at boot")
	_sound.warm_vehicle("grt")
	_check(_sound._engines.has("grt") and _sound._horns.has("grt"), "Roster warmup")
	var themes := {}
	for track: String in Catalog.tracks:
		_sound.play_music(track)
		var theme: AudioStreamOggVorbis = _sound._music.stream
		_check(theme and theme.loop and theme.get_length() > 40., track + " missing music loop")
		var title: String = _sound.track_title(track)
		_check(not title.is_empty(), track + " missing music title")
		themes[title] = true
	_check(themes.size() == Catalog.tracks.size(), "Each track needs its own theme")
	var clips := {}
	for model: String in Catalog.cars:
		var motor: AudioStreamWAV = _sound.engine_clip(model)
		var horn: AudioStreamWAV = _sound.horn_clip(model)
		_check(motor == _sound.engine_clip(model) and horn == _sound.horn_clip(model), model + " cache")
		_check(motor.loop_mode == AudioStreamWAV.LOOP_FORWARD, model + " loop")
		_check(horn.loop_mode == AudioStreamWAV.LOOP_DISABLED and horn.get_length() <= .8, model + " horn")
		var wave := motor.data
		_check(abs(wave.decode_s16(0) - wave.decode_s16(wave.size() - 2)) < 128, model + " seam")
		clips[hash(wave)] = true
		clips[hash(horn.data)] = true
		_sound.preview_engine(model)
		_check_loop(motor, model + " preview")
		_sound._process(.6)
		_check(_sound._motor.stream == motor and _sound._motor.pitch_scale > 1.5, model + " rev")
		_sound._process(1.)
		_check(not _sound._motor.playing, model + " preview timeout")
		var top: float = Catalog.cars[model].speed
		_check(_sound.gear_for(0., model) == 1 and _sound.gear_for(top, model) == 6, model + " gears")
		_sound.begin_race("mesa", model)
		_check_loop(_sound._motor.stream, model + " race")
		_check_loop(_sound._rubber.stream, "tires")
		for frame in 30:
			_sound.driving(STEP, top * .27, 1., 0., 1)
		var peak: float = _sound._motor.pitch_scale
		_sound.driving(STEP, top * .29, 1., 0., 2)
		_check(_sound._motor.stream == motor and _sound._motor.pitch_scale < peak, model + " shift")
		_sound.horn(model)
		_check(_sound._horn.stream == horn and _sound._horn.playing, model + " horn playback")
		_sound.end_race()
	_check(clips.size() == Catalog.cars.size() * 2, "Vehicle sounds must all be distinct")


func _check_loop(stream: AudioStreamWAV, label: String) -> void:
	var frames := roundi(stream.get_length() * stream.mix_rate)
	_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0 and
		stream.loop_end == frames - 1, label + " loop must end at the last valid frame")


func _state(id: int, x: float) -> Dictionary:
	return {"id": id, "x": x, "y": 0, "z": 0, "finish_ms": 0, "vx": 0, "vy": 0, "vz": -16}


## Sample real stereo output, including bus routing and panner. The dummy
## driver used in CI also mixes stereo and runs the master limiter.
func _stereo() -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	var index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	_sound._music.stop()
	var cars := [_state(1, 0), _state(20, -4)]
	var roster := {20: {"online": true, "car": "bison"}}
	for sign_x in [-1., 1.]:
		cars[1].x = 4. * sign_x
		for i in 45:
			_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
		await _check_channel(capture, sign_x, "engine")
		_sound._sources[20].volume_db = -80.
		_sound.horn("bison", Vector3.RIGHT * cars[1].x, Vector3.RIGHT, 20)
		await _check_channel(capture, sign_x, "horn")
		_sound._sources[20].horn.stop()
	AudioServer.remove_bus_effect(0, index)
	_sound.follow_car("pip")
	_check(_sound._sources.is_empty() and _sound._motor.stream == _sound._engines.pip, "Spectator audio")


func _check_channel(capture: AudioEffectCapture, sign_x: float, label: String) -> void:
	# Use mixed frames rather than game time. On a loaded CI runner a new
	# song can leave the audio thread a few frames behind the SceneTree.
	var required := int(AudioServer.get_mix_rate() * .10)
	for i in 2:
		capture.clear_buffer()
		var deadline := Time.get_ticks_msec() + 2500
		while capture.get_frames_available() < required and Time.get_ticks_msec() < deadline:
			await process_frame
	var frames := capture.get_frames_available()
	_check(frames > 0, "No samples from audio driver")
	var rms := Vector2.ZERO
	for sample in capture.get_buffer(frames):
		rms += sample * sample
	rms /= maxf(1., frames)
	rms = Vector2(sqrt(rms.x), sqrt(rms.y))
	var dominant := rms.x if sign_x < 0. else rms.y
	var quiet := rms.y if sign_x < 0. else rms.x
	_check(dominant > .005 and dominant > quiet * 2., "%s on side %d: %s" % [label, sign_x, rms])


func _cabin() -> void:
	var buses := AudioServer.bus_count
	var stream: AudioStream = _sound._motor.stream
	_sound.play_music("mesa")
	var song: AudioStream = _sound._music.stream
	var index: int = _sound._next
	_sound.cabin(STEP, true, true, true, .84)
	_check(_sound._fx[index].stream == _sound.EFFECTS.scrape, "Rim scrape")
	_check(_sound._motor.bus == _sound._mix.cabin and _sound._horn.bus == _sound._mix.tunnel,
		"Cabin and tunnel effect sends")
	_check(AudioServer.get_bus_effect(AudioServer.get_bus_index(_sound._motor.bus), 0)
		is AudioEffectLowPassFilter, "Interior engine filter")
	_check(AudioServer.get_bus_effect(AudioServer.get_bus_index(_sound._horn.bus), 0)
		is AudioEffectDelay, "Tunnel reflections")
	_check(_sound._music.pitch_scale < 1.01, "Final lap transition jumped")
	index = _sound._next
	_sound.scream(.83)
	_sound.scream(.82)
	_sound.cabin(STEP, true, true, true, .84)
	_check(_sound._fx[index].stream == _sound.EFFECTS.scream and
		_sound._next == (index + 1) % _sound._fx.size(), "Repeat sound cooldowns")
	for i in 140:
		_sound.cabin(STEP, false, false, true, 0.)
	_check(_sound._motor.stream == stream and _sound._motor.bus == &"Master" and
		_sound._horn.bus == &"Master", "Cabin exit cut playback")
	_check(_sound._music.stream == song and _sound._music.pitch_scale > 1.05, "Final lap score")
	_sound.follow_car("grt")
	_check(is_equal_approx(_sound._music.pitch_scale, 1.) and buses == AudioServer.bus_count,
		"Spectator cut retained score intensity or allocated buses")


func _traffic() -> void:
	var roster := {}
	var cars := [_state(1, 0)]
	for id in range(3, 21, 2):
		roster[id] = {"online": true, "car": "bison" if id == 3 else "sprint"}
		cars.append(_state(id, -4 if id == 3 else 2 * id))
	for i in 30:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(_sound._sources.size() == 9, "Missing engine on full Pairs grid")
	var left = _sound._sources[3]
	var right = _sound._sources[5]
	_check(left.panner.pan < 0 and right.panner.pan > 0, "Engine stereo position")
	_check(left.stream == _sound._engines.bison and right.stream == _sound._engines.sprint, "Opponent model")
	_check(left.volume_db > _sound._sources[19].volume_db, "Engine distance attenuation")
	_sound.horn("grt")
	for id: int in roster:
		_sound.horn(roster[id].car, Vector3.RIGHT * (-4 if id == 3 else 2 * id), Vector3.RIGHT, id)
		_check(_sound._sources[id].horn.playing, "Dropped horn %d" % id)
	_check(_sound._horn.stream == _sound._horns.grt, "Local horn interrupted")
	_check(left.horn.bus == left.bus and right.horn.bus == right.bus, "Horns not attached to cars")
	_check(left.horn.volume_db > right.horn.volume_db, "Horn distance attenuation")
	cars[1]._tunnel = true
	roster[3].car = "chair"
	_sound.update_model("sundae")
	_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(_sound._motor.stream == _sound._engines.sundae, "Swap local engine at lap boundary")
	_check(left == _sound._sources[3] and left.stream == _sound._engines.chair, "Swap rival engine in place")
	_check(left.horn.playing and _sound._horn.playing, "Lap swap cut off horns")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(left.bus)) == _sound._mix.tunnel and
		AudioServer.get_bus_send(AudioServer.get_bus_index(right.bus)) == &"Master",
		"Only traffic in a tunnel should echo")
	cars[1]._tunnel = false
	cars[1].x = 4
	cars[1].vx = -22
	cars[2].x = -5
	cars[2].vx = -22
	for i in 18:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(left.seat == 3 and right.seat == 5, "Overtake swapped voices")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index(left.bus)) == &"Master", "Tunnel exit")
	_check(left.panner.pan > .7 and right.panner.pan < -.7, "Horn did not follow its car")
	_check(left.horn.pitch_scale > 1. and right.horn.pitch_scale < 1., "Doppler sign")
	cars[1].z = 20
	cars[2].z = -20
	for i in 18:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(left.shelf.gain < right.shelf.gain, "Front/rear filtering")
	roster[3].online = false
	cars[2].finish_ms = 1000
	cars[3].x = 150
	for i in 15:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(_sound._sources.size() == 6, "Finished, distant or disconnected rivals stayed audible")
	_sound.horn("sprint", Vector3.RIGHT * 150., Vector3.RIGHT, 7)
	_check(not _sound._sources.has(7), "Out-of-range horn")
	roster[3].online = true
	cars[2].finish_ms = 0
	cars[3].x = 4
	_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(_sound._sources.size() == 9, "Rival engines not restored")


func _spectator() -> void:
	_sound.play_music("sakura")
	var theme = _sound._music.stream
	_sound.silence_car()
	_sound.silence_car()
	_sound.update_model("cart")
	_sound.horn("bison")
	_sound.driving(STEP, 20., 1., .35, 3)
	_check(_sound._sources.is_empty() and not _sound._motor.playing, "No remaining targets")
	_check(not _sound._rubber.playing and not _sound._horn.playing, "Stray audio while waiting")
	_check(_sound._music.playing and _sound._music.stream == theme, "Lost circuit music")
	_sound.pause_mix(true)
	_sound.follow_car("skiff")
	_check(_sound._motor.stream_paused and _sound._rubber.stream_paused, "Spectate on pause")
	_sound.pause_mix(false)
	_sound.driving(STEP, 10., 1., .15, 2)
	_check(_sound._motor.playing and _sound._rubber.playing and
		_sound._motor.stream == _sound._engines.skiff, "Spectate after reconnect")


func _check(ok: bool, why: String) -> void:
	if not ok:
		_failed = true
		push_error(why)
