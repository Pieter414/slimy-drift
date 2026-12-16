extends RefCounted
## Two persistent, stereo effect buses. Only the centered motor goes through
## the cabin. Tunnel reflections come after each moving rival's stereo pan.
var cabin: StringName
var tunnel: StringName
var pace := 0.
var yelp_delay := 0.
var _scrape_delay := 0.
var _motor: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _music: AudioStreamPlayer
var _echo := AudioEffectDelay.new()
var _quiet := false


func setup(motor: AudioStreamPlayer, horn: AudioStreamPlayer, music: AudioStreamPlayer) -> void:
	_motor = motor
	_horn = horn
	_music = music
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, "Cabin %d" % get_instance_id())
	cabin = AudioServer.get_bus_name(index)
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 1970.
	low.resonance = .43
	AudioServer.add_bus_effect(index, low)
	var body := AudioEffectLowShelfFilter.new()
	body.cutoff_hz = 201.
	body.gain = 1.13
	AudioServer.add_bus_effect(index, body)
	index = AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, "Tunnel %d" % get_instance_id())
	tunnel = AudioServer.get_bus_name(index)
	_echo.dry = 1.
	_echo.tap1_active = true
	_echo.tap1_delay_ms = 129.
	_echo.tap1_level_db = -8.
	_echo.tap1_pan = -.19
	_echo.tap2_active = true
	_echo.tap2_delay_ms = 261.
	_echo.tap2_level_db = -13.
	_echo.tap2_pan = .17
	_echo.feedback_active = true
	_echo.feedback_delay_ms = 187.
	_echo.feedback_level_db = -16.
	_echo.feedback_lowpass = 2310.
	AudioServer.add_bus_effect(index, _echo)


func step(dt: float, inside: bool, echo: bool, last_lap: bool, scraping: float) -> bool:
	var motor_bus := cabin if inside else &"Master"
	var horn_bus := tunnel if echo else &"Master"
	if _motor.bus != motor_bus:
		_motor.bus = motor_bus
	if _horn.bus != horn_bus:
		_horn.bus = horn_bus
	# Rise a semitone over the line without a song restart or another decoder.
	var previous := pace
	pace = move_toward(pace, float(last_lap), dt * .52)
	if previous != pace:
		_music.pitch_scale = lerpf(1., 1.059463, smoothstep(0., 1., pace))
	yelp_delay = maxf(0., yelp_delay - dt)
	_scrape_delay = maxf(0., _scrape_delay - dt)
	if scraping <= .09 or _scrape_delay > 0.:
		return false
	_scrape_delay = lerpf(.41, .226, scraping)
	return true


func quiet(value: bool) -> void:
	if _quiet == value:
		return
	_quiet = value
	if value:
		_flush()


func _flush() -> void:
	# Clear the echo tail immediately on a cut or mute. Reusing the same
	# resource gives a fresh audio instance without allocating another bus.
	var index := AudioServer.get_bus_index(tunnel)
	AudioServer.remove_bus_effect(index, 0)
	AudioServer.add_bus_effect(index, _echo)


func clear() -> void:
	_motor.bus = &"Master"
	_horn.bus = &"Master"
	_music.pitch_scale = 1.
	pace = 0.
	yelp_delay = 0.
	_scrape_delay = 0.
	_flush()


func dispose() -> void:
	for output: StringName in [tunnel, cabin]:
		var index := AudioServer.get_bus_index(output)
		if index > 0:
			AudioServer.remove_bus(index)
