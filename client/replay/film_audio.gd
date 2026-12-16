extends RefCounted
## Offline mixer. Each sound comes from an immutable game sample and
## approved replay fields. No live bus, input device or voice stream is read.
const Writer := preload("res://client/replay/movie_writer.gd")
const Style := preload("res://client/game/driver_style.gd")
const RUBBER := preload("res://client/audio/slide.wav")
const CRASH := preload("res://client/audio/crash.wav")
const MAX_CLIPS := 8
var _sound: Node
var _motors := {}
var _clips: Array[Dictionary] = []
var _hits := {}
var _mix := PackedVector2Array()
var _last := -1.
var _rubber := {}


func _init(bank: Node) -> void:
	_sound = bank
	_mix.resize(Writer.SAMPLES)


func _new_clip(clip: AudioStream, offset := 0.) -> Dictionary:
	var sample := clip.instantiate_playback()
	sample.start(offset)
	return {"sample": sample, "source": clip, "gain": Vector2.ZERO, "pitch": 0.}


func _play(clip: AudioStream, level: float, pan: float) -> void:
	if _clips.size() >= MAX_CLIPS:
		_clips.pop_front()
	var voice := _new_clip(clip)
	voice.level = level
	voice.pan = pan
	_clips.append(voice)


func _add(voice: Dictionary, pitch: float, level: float, pan := 0.) -> void:
	var player: AudioStreamPlayback = voice.sample
	var gain := Vector2(sqrt(1. - pan), sqrt(1. + pan)) * level
	var before: Vector2 = voice.gain
	var diff := (gain - before) / Writer.SAMPLES
	pitch = lerpf(voice.pitch, pitch, .52) if voice.pitch > 0. else pitch
	var factor := pitch * AudioServer.get_mix_rate() / Writer.AUDIO_RATE
	var data := player.mix_audio(factor, Writer.SAMPLES)
	for i in mini(Writer.SAMPLES, data.size()):
		_mix[i] += data[i] * (before + diff * i)
	voice.gain = gain
	voice.pitch = pitch


func _engine(s: Dictionary, key: String, level: float, pan: float, rate: float) -> void:
	var sound: AudioStream = _sound.engine_clip(key)
	var voice: Dictionary = _motors.get(s.id, {})
	if voice.is_empty() or voice.source != sound:
		voice = _new_clip(sound, fmod(.173 * s.id, sound.get_length()))
		_motors[s.id] = voice
	var speed := Vector2(s.vx, s.vz).length()
	var gas := absf(s.throttle)
	var gear := int(s.get("tune", 0)) % 6
	if not gear:
		gear = _sound.gear_for(speed, key)
	var pitch: float = _sound._pitch(speed, key, gear, gas)
	var power := .176 + .146 * gas + .093 * minf(1., speed / 28.)
	_add(voice, pitch * rate, power * level, pan)


func block(tape: RefCounted, frame: Dictionary, roster: Dictionary, focus_id: int, right: Vector3, ms: float) -> PackedByteArray:
	var cut := _last < 0. or ms < _last or ms - _last > 350.
	if cut:
		_hits.clear()
		_clips.clear()
		_motors.clear()
		_rubber = _new_clip(RUBBER)
	var before := ms - 1. if cut else _last
	var rate := 1. if cut else clampf((ms - before) * Writer.FPS * .001, .15, 1.64)
	var pitch := .617 + .383 * rate
	_last = ms
	_mix.fill(Vector2.ZERO)
	var index: int = frame.cars.find_custom(func(s): return s.id == focus_id)
	var lead: Dictionary = frame.cars[maxi(0, index)]
	var horns: Array = tape.horns_between(before, ms)
	var traffic: Array[Dictionary] = []
	for s in frame.cars:
		var driver: Dictionary = roster[s.id]
		var offset := Vector3(s.x - lead.x, s.y - lead.y, s.z - lead.z)
		var distance := offset.length()
		var pan := clampf(right.dot(offset) / maxf(4., distance), -.87, .87)
		var gain := 1. / sqrt(1. + distance * distance / 132.)
		if s.id == lead.id:
			_engine(s, driver.car, 1., 0., pitch)
		elif s.finish_ms == 0 and distance < 46.:
			traffic.append({"s": s, "model": driver.car, "pan": pan, "gain": gain})
		if distance < 70. and s.id in horns:
			var key := Style.horn(driver.car, int(driver.get("style", 0)))
			_play(_sound.horn_clip(key), .545 * gain, pan)
		if distance < 46. and s.crash > .18 and s.crash > float(_hits.get(s.id, 0.)) + .09:
			_play(CRASH, (.18 + .491 * s.crash) * gain, pan)
		_hits[s.id] = s.crash
	traffic.sort_custom(func(a, b): return a.gain > b.gain)
	for i in mini(3, traffic.size()):
		var v := traffic[i]
		_engine(v.s, v.model, v.gain * .414, v.pan, pitch)
	_add(_rubber, pitch, clampf(lead.drifting, 0., 1.) * .397)
	for voice in _clips:
		_add(voice, pitch, voice.level, voice.pan)
	_clips = _clips.filter(func(voice): return voice.sample.is_playing())
	var pcm := PackedByteArray()
	pcm.resize(Writer.AUDIO_BYTES)
	for i in Writer.SAMPLES:
		var v := _mix[i]
		pcm.encode_s16(i * Writer.ALIGN, roundi(32767. * tanh(v.x)))
		pcm.encode_s16(i * Writer.ALIGN + 2, roundi(32767. * tanh(v.y)))
	return pcm
