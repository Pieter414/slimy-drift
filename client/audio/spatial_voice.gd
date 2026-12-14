extends AudioStreamPlayer
## A single stereo source for the listener's local mix. A fixed bus keeps
## left/right placement independent of 2D menus, camera zoom and aspect ratio.

var seat := 0
var gain := 0.0
var panner := AudioEffectPanner.new()


func _ready() -> void:
	playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, "Vehicle %d" % get_instance_id())
	AudioServer.add_bus_effect(index, panner)
	bus = AudioServer.get_bus_name(index)


func _exit_tree() -> void:
	var index := AudioServer.get_bus_index(bus)
	if index > 0:
		AudioServer.remove_bus(index)


func position_sound(offset: Vector3, right: Vector3, response := 1.0) -> void:
	# Soften the transition as two cars pass directly through the center.
	var pan := offset.dot(right) / maxf(6.0, offset.length())
	panner.pan = lerpf(panner.pan, clampf(pan, -.8, .8), response)


func release() -> void:
	stop()
	seat = 0
	gain = 0.0
	volume_db = -80
