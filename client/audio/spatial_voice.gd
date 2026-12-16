extends AudioStreamPlayer
## One car, one bus. Even a sustained horn moves with the engine. The listener
## sits at the driven car with the main camera's orientation, independent of
## chase distance, camera shake translation and the rear-view subviewport.

var seat := 0
var gain := 0.0
var horn_gain := 0.0
var horn := AudioStreamPlayer.new()
var panner := AudioEffectPanner.new()
var shelf := AudioEffectHighShelfFilter.new()
var active := false
var doppler := 1.0
var _output := &"Master"


func _ready() -> void:
	playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, "Vehicle %d" % get_instance_id())
	AudioServer.set_bus_send(index, _output)
	shelf.cutoff_hz = 1100
	AudioServer.add_bus_effect(index, shelf)
	AudioServer.add_bus_effect(index, panner)
	bus = AudioServer.get_bus_name(index)
	horn.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	horn.bus = bus
	add_child(horn)


func _exit_tree() -> void:
	var index := AudioServer.get_bus_index(bus)
	if index > 0:
		AudioServer.remove_bus(index)


func position_sound(
	offset: Vector3, right: Vector3, forward: Vector3, closing: Vector3, response: float
) -> void:
	var distance := offset.length()
	var direction := offset / maxf(2.5, distance)
	# Avoid snapping across the stereo image at point-blank range. A rear
	# engine is duller than a front one even when both are dead center.
	var pan := clampf(direction.dot(right) * 1.12, -.85, .85)
	var behind := maxf(0.0, -direction.dot(forward))
	var clarity := 1.0 - .46 * behind - .29 * smoothstep(8., 72., distance)
	panner.pan = lerpf(panner.pan, pan, response)
	shelf.gain = lerpf(shelf.gain, clarity, response)
	# Only relative motion along the 3D line of sight changes the pitch.
	var speed := clampf(closing.dot(direction), -56., 56.)
	doppler = lerpf(doppler, 343. / (343. - speed), response)
	horn.pitch_scale = doppler


func route(output: StringName) -> void:
	if _output != output:
		AudioServer.set_bus_send(AudioServer.get_bus_index(bus), output)
		_output = output


func release() -> void:
	stop()
	horn.stop()
	route(&"Master")
	seat = 0
	gain = 0.0
	horn_gain = 0.0
	active = false
	volume_db = -80
