extends RefCounted
## Keep stick and trigger calibration identical for solo and each couch seat.
const Crew := preload("res://client/game/crew.gd")


static func trigger(device: int, axis: JoyAxis) -> float:
	# Filter the small nonzero values reported by some resting triggers.
	return clampf(inverse_lerp(0.035, 1.0, Input.get_joy_axis(device, axis)), 0.0, 1.0)


static func steering(device: int, zone: float, mask: int, fallback := 0.0) -> float:
	if mask & Crew.LEFT and Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
		return -1.0
	if mask & Crew.RIGHT and Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
		return 1.0
	var stick := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	if absf(stick) > zone and mask & (Crew.LEFT if stick < 0 else Crew.RIGHT):
		return signf(stick) * inverse_lerp(zone, 1.0, absf(stick))
	return fallback
