extends SceneTree
## godot --headless --path . --script res://tests/audio.gd
const Catalog := preload("res://client/game/catalog.gd")
const STEP := 1.0 / 60.0

var _sound
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(10.).timeout.connect(func(): quit(1))
	_sound = root.get_node("Sound")
	var settings := root.get_node("Profile")
	settings.master = 80
	settings.sfx = 75
	settings.engine = 65
	# Exercise the actual playback paths on the headless Dummy audio driver.
	_sound._muted = false
	var voices: int = _sound.get_child_count()
	_bank()
	_sound.begin_race("tide", "grt")
	_traffic()
	_horns()
	if not _failed:
		# Cross the loop boundary at the lowest idle pitch on the audio thread.
		await create_timer(3.4).timeout
		_check(_sound._motor.playing and _sound._rubber.playing, "Driving loops stopped")
		for voice in _sound._traffic:
			_check(voice.playing, "Rival loop stopped")
	settings.master = 0
	settings.changed.emit()
	_check(_sound._motor.volume_db <= -79 and _sound._horn.volume_db <= -79, "Master mute")
	for voice in _sound._traffic + _sound._honks:
		_check(voice.volume_db <= -79, "Remote mute")
	_sound.pause_mix(true)
	_check(_sound._motor.stream_paused and _sound._traffic[0].stream_paused, "Pause")
	_sound.end_race()
	_check(not _sound._motor.playing and not _sound._horn.playing, "Local cleanup")
	for voice in _sound._traffic + _sound._honks:
		_check(not voice.playing, "Remote cleanup")
	_check(_sound.get_child_count() == voices, "Voice pool grew during playback")
	_sound._music.stop()
	# Let the Dummy driver retire the stream playbacks queued in this frame.
	await create_timer(.6).timeout
	if not _failed:
		print("Audio passed for %d cars, %d fixed voices." % [Catalog.cars.size(), voices])
	quit(1 if _failed else 0)


func _bank() -> void:
	var clips := {}
	for model: String in Catalog.cars:
		var motor: AudioStreamWAV = _sound._engines[model]
		var horn: AudioStreamWAV = _sound._horns[model]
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


func _traffic() -> void:
	var roster := {}
	var cars := []
	for id in range(1, 9):
		roster[id] = {"online": true, "car": "bison" if id == 2 else "sprint"}
		cars.append({
			"id": id, "x": -4 if id == 2 else 4 * id, "y": 0, "z": 0, "finish_ms": 0,
			"vx": 0, "vz": -16,
		})
	for i in 30:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	var left = _sound._traffic[0]
	var right = _sound._traffic[1]
	_check(left.seat == 2 and right.seat == 3, "Nearest two engines")
	_check(left.panner.pan < 0 and right.panner.pan > 0, "Engine stereo position")
	_check(left.stream == _sound._engines.bison, "Opponent model")
	cars[2].x = 5
	_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(left.seat == 2 and right.seat == 3, "Reordering swapped active voices")
	roster[2].online = false
	cars[2].finish_ms = 1000
	for i in 15:
		_sound.rivals(STEP, cars[0], cars, roster, Vector3.RIGHT)
	_check(left.seat == 4 and right.seat == 5, "Finished or disconnected rivals stayed audible")


func _horns() -> void:
	_sound.horn("grt")
	_sound.horn("sprint", Vector3.LEFT * 6.)
	_sound.horn("tofu", Vector3.RIGHT * 25.)
	_sound.horn("rocket", Vector3.RIGHT * 100.)
	var left = _sound._honks[0]
	var right = _sound._honks[1]
	_check(_sound._horn.stream == _sound._horns.grt, "Local horn interrupted")
	_check(left.panner.pan < 0 and right.panner.pan > 0, "Horn stereo position")
	_check(left.volume_db > right.volume_db and right.stream == _sound._horns.tofu, "Horn range")


func _check(ok: bool, why: String) -> void:
	if not ok:
		_failed = true
		push_error(why)
