extends Node
## Music and effects are rendered from tools/compose.py. The mixer owns a
## fixed pool of voices so a pile-up cannot spawn unbounded player nodes.
const Catalog := preload("res://client/game/catalog.gd")
const SpatialVoice := preload("res://client/audio/spatial_voice.gd")
const EFFECTS := {
	"select": preload("res://client/audio/select.wav"),
	"tick": preload("res://client/audio/tick.wav"),
	"go": preload("res://client/audio/go.wav"),
	"spring": preload("res://client/audio/spring.wav"),
	"landing": preload("res://client/audio/landing.wav"),
	"crash": preload("res://client/audio/crash.wav"),
	"splat": preload("res://client/audio/splat.wav"),
	"drop": preload("res://client/audio/drop.wav"),
	"ring": preload("res://client/audio/ring.wav"),
	"lap": preload("res://client/audio/lap.wav"),
	"finish": preload("res://client/audio/finish.wav"),
}
const REDLINES := [.28, .44, .59, .73, .87, 1.0]
const ENGINE_RANGE := 46.0
const HORN_RANGE := 76.0
const HORN_GAIN := .52
const PREVIEW_SECONDS := 1.5

var _music: AudioStreamPlayer
var _motor: AudioStreamPlayer
var _rubber: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _engines: Dictionary[String, AudioStreamWAV] = {}
var _horns: Dictionary[String, AudioStreamWAV] = {}
var _traffic: Array[SpatialVoice] = []
var _honks: Array[SpatialVoice] = []
var _fx: Array[AudioStreamPlayer] = []
var _levels := PackedFloat32Array()
var _next := 0
var _track := ""
var _model := ""
var _racing := false
var _muted := false
var _driving_gain := 1.0
var _engine_gain := 0.0
var _preview_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_muted = DisplayServer.get_name() == "headless"
	_music = _voice()
	_motor = _voice()
	_rubber = _voice()
	_horn = _voice()
	for model: String in Catalog.cars:
		_engines[model] = load("res://client/audio/vehicles/%s_engine.wav" % model)
		_horns[model] = load("res://client/audio/vehicles/%s_horn.wav" % model)
	for i in 2:
		_traffic.append(SpatialVoice.new())
		_honks.append(SpatialVoice.new())
		add_child(_traffic[i])
		add_child(_honks[i])
	for i in 8:
		_fx.append(_voice())
		_levels.append(0)
	Profile.changed.connect(_volume)
	_volume()


func _voice() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


func _db(percent: int, gain: float = 1.0) -> float:
	return linear_to_db(maxf(0.0001, gain * percent * Profile.master * 0.0001))


func _volume() -> void:
	_music.volume_db = _db(Profile.music, 0.72 * _driving_gain)
	_motor.volume_db = _db(Profile.engine, _engine_gain)
	_horn.volume_db = _db(Profile.sfx, HORN_GAIN)
	if Profile.sfx * Profile.master == 0:
		_rubber.volume_db = -80.0
	for voice in _traffic:
		voice.volume_db = _db(Profile.engine, voice.gain)
	for voice in _honks:
		voice.volume_db = _db(Profile.sfx, voice.gain)
	for i in _fx.size():
		_fx[i].volume_db = _db(Profile.sfx, _levels[i])


func _loop(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	player.stream = stream
	player.play()


func play_music(song: String) -> void:
	if _muted or _track == song:
		return
	_track = song
	_loop(_music, load("res://client/audio/" + song + ".ogg"))


func effect(sound: String, gain := 0.65, pitch := 1.0) -> void:
	if _muted or Profile.sfx * Profile.master == 0:
		return
	var player := _fx[_next]
	_levels[_next] = gain
	_next = (_next + 1) % _fx.size()
	player.stream = EFFECTS[sound]
	player.pitch_scale = pitch
	player.volume_db = _db(Profile.sfx, gain)
	player.play()


func begin_race(song: String, model: String) -> void:
	if _muted:
		return
	stop_preview()
	_racing = true
	_model = model
	play_music(song)
	_motor.pitch_scale = .48
	_motor.volume_db = -80
	_rubber.volume_db = -80
	_loop(_motor, _engines[model])
	_loop(_rubber, preload("res://client/audio/slide.wav"))


## A shift drops the engine note without restarting the loop. Both the HUD
## and the pitch calculation use a fraction of this car's rated top speed.
func gear_for(speed: float, model: String) -> int:
	var fraction: float = speed / Catalog.cars[model].speed
	for i in REDLINES.size() - 1:
		if fraction < REDLINES[i]:
			return i + 1
	return REDLINES.size()


func _pitch(speed: float, model: String, gear: int, load_amount: float) -> float:
	var redline: float = Catalog.cars[model].speed * REDLINES[clampi(gear, 1, 6) - 1]
	return .48 + 1.28 * clampf(speed / redline, 0, 1.06) + .19 * load_amount


func driving(dt: float, speed: float, gas: float, slip: float, gear: int) -> void:
	if not _racing or _motor.stream_paused:
		return
	var response := 1.0 - exp(-11.0 * dt)
	var pitch := _pitch(speed, _model, gear, absf(gas))
	_motor.pitch_scale = lerpf(_motor.pitch_scale, pitch, response)
	var level := .10 + .15 * absf(gas) + .085 * minf(1.0, speed / 28.0)
	_engine_gain = lerpf(_engine_gain, level, response)
	_motor.volume_db = _db(Profile.engine, _engine_gain)
	_rubber.pitch_scale = 0.90 + minf(speed / 150.0, 0.35)
	_rubber.volume_db = lerpf(_rubber.volume_db, _db(Profile.sfx, 0.5 * slip), response)


## Keep at most the two closest engines. Bias currently audible cars slightly
## so a tightly packed group doesn't constantly swap samples between voices.
func rivals(dt: float, listener: Dictionary, cars: Array, roster: Dictionary, right: Vector3) -> void:
	if not _racing or _motor.stream_paused:
		return
	var nearby := {}
	var origin := Vector3(listener.x, listener.y, listener.z)
	for car: Dictionary in cars:
		if car.id == listener.id or car.finish_ms != 0 or not roster[car.id].online:
			continue
		var offset := Vector3(car.x, car.y, car.z) - origin
		var score := offset.length_squared()
		if score >= ENGINE_RANGE * ENGINE_RANGE:
			continue
		for voice in _traffic:
			if voice.seat == car.id:
				score *= .8
		nearby[car.id] = {"car": car, "offset": offset, "score": score}
		if nearby.size() > _traffic.size():
			var farthest: int = car.id
			for id: int in nearby:
				if nearby[id].score > nearby[farthest].score:
					farthest = id
			nearby.erase(farthest)
	# Preserve voice ownership when two drivers exchange places.
	for voice in _traffic:
		if voice.seat in nearby:
			_mix_rival(voice, nearby[voice.seat], roster[voice.seat].car, listener, right, dt)
			nearby.erase(voice.seat)
		elif voice.seat != 0:
			voice.gain = move_toward(voice.gain, 0, dt * 1.6)
			voice.volume_db = _db(Profile.engine, voice.gain)
			if voice.gain == 0:
				voice.release()
	for voice in _traffic:
		if voice.seat == 0 and not nearby.is_empty():
			var id: int = nearby.keys()[0]
			_mix_rival(voice, nearby[id], roster[id].car, listener, right, dt)
			nearby.erase(id)


func _mix_rival(
	voice: SpatialVoice, source: Dictionary, model: String,
	listener: Dictionary, right: Vector3, dt: float
) -> void:
	var car: Dictionary = source.car
	var offset: Vector3 = source.offset
	var speed := Vector2(car.vx, car.vz).length()
	var motion := Vector3(listener.vx - car.vx, 0, listener.vz - car.vz)
	var doppler := clampf(1. + motion.dot(offset.normalized()) * .002, .89, 1.11)
	var pitch := _pitch(speed, model, gear_for(speed, model), .6) * doppler
	var response := 1.0 - exp(-13.0 * dt)
	var distance := offset.length()
	var level := (.09 + .07 * minf(speed / 28., 1.)) / (1. + distance / 14.)
	level *= 1.0 - smoothstep(26., ENGINE_RANGE, distance)
	if voice.seat == 0:
		voice.seat = car.id
		voice.stream = _engines[model]
		voice.volume_db = -80
		voice.pitch_scale = pitch
		voice.position_sound(offset, right)
		# Desynchronize identical engines on the starting grid.
		voice.play(fmod(.173 * car.id, voice.stream.get_length()))
	voice.pitch_scale = lerpf(voice.pitch_scale, pitch, response)
	voice.position_sound(offset, right, response)
	voice.gain = lerpf(voice.gain, level, response)
	voice.volume_db = _db(Profile.engine, voice.gain)


func horn(model: String, offset := Vector3.ZERO, right := Vector3.RIGHT) -> void:
	if _muted or Profile.sfx * Profile.master == 0 or _motor.stream_paused:
		return
	if offset.is_zero_approx():
		_horn.stream = _horns[model]
		_horn.play()
		return
	var distance := offset.length()
	if distance >= HORN_RANGE:
		return
	# A distant blast cannot steal a local horn or interrupt a closer rival.
	var voice := _honks[0]
	for candidate in _honks:
		if not candidate.playing:
			voice = candidate
			break
		if candidate.gain < voice.gain:
			voice = candidate
	var gain := .4 * (1. - smoothstep(36., HORN_RANGE, distance)) / (1. + distance / 28.)
	if voice.playing and voice.gain > gain:
		return
	voice.stream = _horns[model]
	voice.gain = gain
	voice.position_sound(offset, right)
	voice.volume_db = _db(Profile.sfx, gain)
	voice.play()


func preview_engine(model: String) -> void:
	if _racing or _muted or Profile.engine * Profile.master == 0:
		return
	_preview_time = 0
	_motor.pitch_scale = .48
	_motor.volume_db = -80
	_loop(_motor, _engines[model])
	set_process(true)


func _process(delta: float) -> void:
	_preview_time += delta
	if _preview_time >= PREVIEW_SECONDS:
		set_process(false)
		_motor.stop()
		return
	var rev := smoothstep(.1, .64, _preview_time) * (1. - smoothstep(.68, 1.4, _preview_time))
	_motor.pitch_scale = .48 + 1.42 * rev
	var fade := smoothstep(0., .05, _preview_time) * (1. - smoothstep(1.25, PREVIEW_SECONDS, _preview_time))
	_engine_gain = (.14 + rev * .26) * fade
	_motor.volume_db = _db(Profile.engine, _engine_gain)


func stop_preview() -> void:
	if not _racing:
		set_process(false)
		_motor.stop()
		_engine_gain = 0
		_horn.stop()


func pause_mix(paused: bool) -> void:
	_driving_gain = 0.32 if paused else 1.0
	_motor.stream_paused = paused
	_rubber.stream_paused = paused
	_horn.stream_paused = paused
	for voice in _traffic:
		voice.stream_paused = paused
	for voice in _honks:
		voice.stream_paused = paused
	_volume()


func end_race() -> void:
	_racing = false
	stop_preview()
	_rubber.stop()
	for voice in _traffic:
		voice.release()
	for voice in _honks:
		voice.release()
	pause_mix(false)
	play_music("menu")
