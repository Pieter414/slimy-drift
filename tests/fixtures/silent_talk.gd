extends "res://client/audio/proximity.gd"
## Keep the push-to-talk tests independent of hardware and OS permissions.
var starts := 0


func _start_mic() -> void:
	starts += 1
