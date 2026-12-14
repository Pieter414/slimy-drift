extends Node
## Music and effects are rendered from tools/compose.py. The mixer owns a
## fixed pool of voices so a pile-up cannot spawn unbounded player nodes.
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
var _music: AudioStreamPlayer
var _motor: AudioStreamPlayer
var _rubber: AudioStreamPlayer
var _fx: Array[AudioStreamPlayer] = []
var _levels := PackedFloat32Array()
var _next := 0
var _track := ""
var _racing := false
var _muted := false
var _driving_gain := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_muted = DisplayServer.get_name() == "headless"
	_music = _voice()
	_motor = _voice()
	_rubber = _voice()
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
	if Profile.engine * Profile.master == 0:
		_motor.volume_db = -80.0
	if Profile.sfx * Profile.master == 0:
		_rubber.volume_db = -80.0
	for i in _fx.size():
		_fx[i].volume_db = _db(Profile.sfx, _levels[i])


func _loop(player: AudioStreamPlayer, filename: String) -> void:
	var stream := load("res://client/audio/" + filename) as AudioStream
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
	_loop(_music, song + ".ogg")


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


func begin_race(song: String) -> void:
	if _muted:
		return
	_racing = true
	play_music(song)
	_motor.volume_db = -80
	_rubber.volume_db = -80
	_loop(_motor, "motor.wav")
	_loop(_rubber, "slide.wav")


func driving(dt: float, speed: float, gas: float, slip: float, gear: int, weight: float) -> void:
	if not _racing:
		return
	var ratio := maxf(0, speed - float(gear - 1) * 5.7) / 10.0
	var pitch := (0.62 + ratio * 0.73 + absf(gas) * 0.26) * pow(weight, -0.35)
	var response := 1.0 - exp(-11.0 * dt)
	_motor.pitch_scale = lerpf(_motor.pitch_scale, clampf(pitch, 0.52, 2.35), response)
	var level := 0.085 + 0.16 * absf(gas) + 0.09 * minf(1.0, speed / 32.0)
	_motor.volume_db = _db(Profile.engine, level * _driving_gain)
	_rubber.pitch_scale = 0.90 + minf(speed / 150.0, 0.35)
	_rubber.volume_db = lerpf(_rubber.volume_db, _db(Profile.sfx, 0.5 * slip * _driving_gain), response)


func pause_mix(paused: bool) -> void:
	_driving_gain = 0.32 if paused else 1.0
	_motor.stream_paused = paused
	_rubber.stream_paused = paused
	_volume()


func end_race() -> void:
	_racing = false
	_motor.stop()
	_rubber.stop()
	pause_mix(false)
	play_music("menu")
