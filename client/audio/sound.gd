extends Node
## Music and effects are rendered from tools/compose.py. The mixer owns a
## fixed pool of voices so a pile-up cannot spawn unbounded player nodes.
const Catalog := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const SpatialVoice := preload("res://client/audio/spatial_voice.gd")
const RaceMix := preload("res://client/audio/race_mix.gd")
const EFFECTS := {
	"select": preload("res://client/audio/select.wav"),
	"tick": preload("res://client/audio/tick.wav"),
	"go": preload("res://client/audio/go.wav"),
	"spring": preload("res://client/audio/spring.wav"),
	"landing": preload("res://client/audio/landing.wav"),
	"crash": preload("res://client/audio/crash.wav"),
	"scream": preload("res://client/audio/scream.wav"),
	"scrape": preload("res://client/audio/scrape.wav"),
	"splat": preload("res://client/audio/splat.wav"),
	"drop": preload("res://client/audio/drop.wav"),
	"ring": preload("res://client/audio/ring.wav"),
	"lap": preload("res://client/audio/lap.wav"),
	"finish": preload("res://client/audio/finish.wav"),
}
const REDLINES := [.28, .44, .59, .73, .87, 1.0]
const RIVALS := 9 # Up to ten cars, including twenty seats in Pairs.
const ENGINE_RANGE := 76.0
const HORN_RANGE := 120.0
const HORN_GAIN := .52
const PREVIEW_SECONDS := 1.5

var _music: AudioStreamPlayer
var _motor: AudioStreamPlayer
var _rubber: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _engines: Dictionary[String, AudioStreamWAV] = {}
var _horns: Dictionary[String, AudioStreamWAV] = {}
var _traffic: Array[SpatialVoice] = []
var _sources: Dictionary[int, SpatialVoice] = {}
var _titles: Dictionary[String, String] = {}
var _pack_gain := 1.0
var _fx: Array[AudioStreamPlayer] = []
var _levels := PackedFloat32Array()
var _next := 0
var _track := ""
var _model := ""
var _racing := false
var _paused := false
var _muted := false
var _driving_gain := 1.0
var _engine_gain := 0.0
var _preview_time := 0.0
var _mix := RaceMix.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_muted = DisplayServer.get_name() == "headless"
	_music = _voice()
	_motor = _voice()
	_rubber = _voice()
	_horn = _voice()
	_mix.setup(_motor, _horn, _music)
	warm_vehicle(Profile.model, Profile.style_for(Profile.model))
	for i in RIVALS:
		_traffic.append(SpatialVoice.new())
		add_child(_traffic[i])
	for i in 8:
		_fx.append(_voice())
		_levels.append(0)
	Profile.changed.connect(_volume)
	_volume()


func _exit_tree() -> void:
	_mix.dispose()


## Warm only the garage selection and race roster. The full library is
## 120 imports. Keep the same synchronous path for a late join or a
## replay export, including on single-threaded Web.
func warm_vehicle(model: String, style := 0) -> void:
	if not _muted:
		engine_clip(model)
		horn_clip(Style.horn(model, style))


func engine_clip(model: String) -> AudioStreamWAV:
	if not _engines.has(model):
		_engines[model] = load("res://client/audio/vehicles/%s_engine.wav" % model)
	return _engines[model]


func horn_clip(model: String) -> AudioStreamWAV:
	if not _horns.has(model):
		_horns[model] = load("res://client/audio/vehicles/%s_horn.wav" % model)
	return _horns[model]


func _voice() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


func _db(percent: int, gain: float = 1.0) -> float:
	return linear_to_db(maxf(0.0001, gain * percent * Profile.master * 0.0001))


func _volume() -> void:
	_mix.quiet(_paused or Profile.master * Profile.sfx * Profile.engine == 0)
	_music.volume_db = _db(Profile.music, 0.72 * _driving_gain)
	_motor.volume_db = _db(Profile.engine, _engine_gain)
	_horn.volume_db = _db(Profile.sfx, HORN_GAIN)
	if Profile.sfx * Profile.master == 0:
		_rubber.volume_db = -80.0
	for voice in _traffic:
		voice.volume_db = _db(Profile.engine, voice.gain * _pack_gain)
		voice.horn.volume_db = _db(Profile.sfx, voice.horn_gain)
	for i in _fx.size():
		_fx[i].volume_db = _db(Profile.sfx, _levels[i])


func _loop(player: AudioStreamPlayer, stream: AudioStream) -> void:
	# WAV imports already end at the last sample index. The frame count is one past it.
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	player.stream = stream
	player.play()


func play_music(song: String) -> void:
	if _muted or _track == song:
		return
	_track = song
	_loop(_music, load("res://client/audio/" + song + ".ogg"))


func end_music_preview(id: String) -> void:
	# A host can start a race while a guest is listening to the same song.
	# Never replace the race score when the old gallery leaves the tree.
	if not _racing and _track == id:
		play_music("menu")


func track_title(id: String) -> String:
	if id not in Catalog.tracks:
		return ""
	if id not in _titles:
		# ResourceLoader reuses the stream playing during the flyover. Cache
		# just the title, so looking it up never retains a previous song.
		var stream: AudioStreamOggVorbis = load("res://client/audio/%s.ogg" % id)
		_titles[id] = stream.tags.get("title", "")
	return _titles[id]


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
	play_music(song)
	follow_car(model)


## Spectating changes both the centered engine and the origin of all rivals.
func follow_car(model: String) -> void:
	if not _racing:
		return
	_clear_traffic()
	_mix.clear()
	_horn.stop()
	_start_engine(model)
	_rubber.volume_db = -80
	if not _rubber.playing:
		_loop(_rubber, preload("res://client/audio/slide.wav"))
	# The server can finish a watched car while the menu is open.
	if _paused:
		_rubber.stream_paused = true


## Musical Cars changes the model under the same seat. Leave every horn,
## spatial voice, tyre sound and the circuit score exactly where they are.
func update_model(model: String) -> void:
	if _racing and not _model.is_empty() and _model != model:
		_start_engine(model)


func _start_engine(model: String) -> void:
	_model = model
	_engine_gain = 0.0
	_motor.pitch_scale = .48
	_motor.volume_db = -80
	_loop(_motor, engine_clip(model))
	if _paused:
		_motor.stream_paused = true


## There may be no one to watch while the last driver reconnects.
## Keep the circuit music and finish cues running during that interval.
func silence_car() -> void:
	if not _racing or _model.is_empty():
		return
	_clear_traffic()
	_mix.clear()
	_model = ""
	_engine_gain = 0.
	_motor.stop()
	_rubber.stop()
	_horn.stop()


## A shift drops the engine note without restarting the loop. Both the HUD
## and the pitch calculation use a fraction of this car's rated top speed.
func gear_for(speed: float, model: String) -> int:
	var fraction: float = speed / Catalog.cars[model].speed
	for i in REDLINES.size() - 1:
		if fraction < REDLINES[i]:
			return i + 1
	return REDLINES.size()


func rev_fraction(speed: float, model: String, gear: int) -> float:
	var redline: float = Catalog.cars[model].speed * REDLINES[clampi(gear, 1, 6) - 1]
	return clampf(speed / redline, 0, 1.06)


func _pitch(speed: float, model: String, gear: int, load_amount: float) -> float:
	return .48 + 1.28 * rev_fraction(speed, model, gear) + .19 * load_amount


func cabin(dt: float, inside: bool, tunnel: bool, final_lap: bool, scraping: float) -> void:
	if not _racing or _model.is_empty() or _paused:
		return
	if _mix.step(dt, inside, tunnel, final_lap, scraping):
		effect("scrape", .34 * scraping, .86 + .35 * scraping)


func scream(power: float) -> void:
	# A pile-up gets one passenger reaction, even across repeated contacts.
	if not _racing or _paused or _mix.yelp_delay:
		return
	_mix.yelp_delay = 2.35
	effect("scream", .3 + .22 * power, 1.24 - .31 * power)


func driving(dt: float, speed: float, gas: float, slip: float, gear: int) -> void:
	if not _racing or _model.is_empty() or _paused:
		return
	var response := 1.0 - exp(-11.0 * dt)
	var pitch := _pitch(speed, _model, gear, absf(gas))
	_motor.pitch_scale = lerpf(_motor.pitch_scale, pitch, response)
	var level := .10 + .15 * absf(gas) + .085 * minf(1.0, speed / 28.0)
	_engine_gain = lerpf(_engine_gain, level, response)
	_motor.volume_db = _db(Profile.engine, _engine_gain)
	_rubber.pitch_scale = 0.90 + minf(speed / 150.0, 0.35)
	_rubber.volume_db = lerpf(_rubber.volume_db, _db(Profile.sfx, 0.5 * slip), response)


func _source(id: int) -> SpatialVoice:
	if id in _sources:
		return _sources[id]
	for voice in _traffic:
		if voice.seat == 0:
			voice.seat = id
			_sources[id] = voice
			return voice
	return null


## Follow every audible car by ID, including sparse captain IDs in shared
## races. The local client already receives positions, velocities and horns.
## No extra audio packets, camera data or player microphone are needed.
func rivals(
	dt: float, listener: Dictionary, cars: Array, roster: Dictionary,
	right: Vector3, forward := Vector3.FORWARD
) -> void:
	if not _racing or _model.is_empty() or _paused:
		return
	var origin := Vector3(listener.x, listener.y, listener.z)
	var velocity := Vector3(listener.vx, listener.get("vy", 0.), listener.vz)
	var response := 1.0 - exp(-16.0 * dt)
	var power := 0.0
	for voice in _traffic:
		voice.active = false
	for car: Dictionary in cars:
		var id: int = car.id
		if id == listener.id or car.finish_ms != 0 or not roster[id].online:
			continue
		var offset := Vector3(car.x, car.y, car.z) - origin
		var distance := offset.length()
		var voice: SpatialVoice = _sources.get(id)
		if distance >= ENGINE_RANGE and (not voice or not voice.horn.playing or distance >= HORN_RANGE):
			continue
		if not voice:
			voice = _source(id)
			if not voice:
				continue
		voice.route(_mix.tunnel if car.get("_tunnel", false) else &"Master")
		var closing := velocity - Vector3(car.vx, car.get("vy", 0.), car.vz)
		voice.position_sound(offset, right, forward, closing, response if voice.playing else 1.)
		voice.active = true
		if voice.horn.playing:
			voice.horn_gain = _horn_level(distance)
			voice.horn.volume_db = _db(Profile.sfx, voice.horn_gain)
		if distance < ENGINE_RANGE:
			_mix_rival(voice, car, roster[id].car, distance, response)
			power += voice.gain * voice.gain
		else:
			voice.gain = lerpf(voice.gain, 0., response)
	# Keep a single passing engine loud enough to locate on headphones.
	# Reduce the combined level on a crowded grid, preserving relative levels.
	_pack_gain = lerpf(_pack_gain, .36 / maxf(.36, sqrt(power)), response)
	for voice in _traffic:
		if not voice.seat:
			continue
		if not voice.active:
			voice.gain = move_toward(voice.gain, 0, dt * 2.6)
			voice.horn.stop()
			if voice.gain == 0:
				_sources.erase(voice.seat)
				voice.release()
				continue
		voice.volume_db = _db(Profile.engine, voice.gain * _pack_gain)


func _mix_rival(
	voice: SpatialVoice, car: Dictionary, model: String, distance: float, response: float
) -> void:
	var speed := Vector2(car.vx, car.vz).length()
	var pace := minf(speed / 28., 1.)
	var pedal := absf(car.get("throttle", pace))
	var gear := int(car.get("tune", 0)) % 6
	var pitch := _pitch(speed, model, gear if gear else gear_for(speed, model), pedal) * voice.doppler
	var level := (.14 + .115 * pace + .065 * pedal) / sqrt(1. + distance * distance / 144.)
	level *= 1.0 - smoothstep(36., ENGINE_RANGE, distance)
	var clip := engine_clip(model)
	if not voice.playing or voice.stream != clip:
		voice.stream = clip
		voice.volume_db = -80
		voice.pitch_scale = pitch
		# Desynchronize identical engines on the starting grid.
		voice.play(fmod(.173 * car.id, voice.stream.get_length()))
	voice.pitch_scale = lerpf(voice.pitch_scale, pitch, response)
	voice.gain = lerpf(voice.gain, level, response)


func _horn_level(distance: float) -> float:
	return .58 * (1. - smoothstep(62., HORN_RANGE, distance)) / sqrt(1. + distance * distance / 576.)


func driver_horn(player: Dictionary, offset := Vector3.ZERO, right := Vector3.RIGHT, id := 0) -> void:
	horn(Style.horn(player.car, player.get("style", 0)), offset, right, id)


func horn(model: String, offset := Vector3.ZERO, right := Vector3.RIGHT, id := 0) -> void:
	if _muted or Profile.sfx * Profile.master == 0 or _paused or (_racing and _model.is_empty()):
		return
	if id == 0:
		_horn.stream = horn_clip(model)
		_horn.play()
		return
	var distance := offset.length()
	if distance >= HORN_RANGE or not _racing:
		return
	var voice := _source(id)
	if not voice:
		return
	if not voice.playing:
		voice.position_sound(offset, right, Vector3.UP.cross(right), Vector3.ZERO, 1.)
	voice.horn_gain = _horn_level(distance)
	voice.horn.stream = horn_clip(model)
	voice.horn.volume_db = _db(Profile.sfx, voice.horn_gain)
	voice.horn.play()


func preview_engine(model: String) -> void:
	if _racing or _muted or Profile.engine * Profile.master == 0:
		return
	_preview_time = 0
	_motor.pitch_scale = .48
	_motor.volume_db = -80
	_loop(_motor, engine_clip(model))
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
	_paused = paused
	_driving_gain = 0.32 if paused else 1.0
	_motor.stream_paused = paused
	_rubber.stream_paused = paused
	_horn.stream_paused = paused
	for voice in _traffic:
		voice.stream_paused = paused
		voice.horn.stream_paused = paused
	_volume()


func end_race() -> void:
	silence_car()
	_racing = false
	stop_preview()
	pause_mix(false)
	play_music("menu")


func _clear_traffic() -> void:
	_sources.clear()
	_pack_gain = 1.0
	for voice in _traffic:
		voice.release()
	for effect_voice in _fx:
		if effect_voice.stream == EFFECTS.scream or effect_voice.stream == EFFECTS.scrape:
			effect_voice.stop()
