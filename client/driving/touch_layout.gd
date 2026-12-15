extends RefCounted
## The HUD reserves these same bounds above each thumb. All units are
## logical canvas pixels, including the display's precomputed safe margins.
enum Mode { BUTTONS, JOYSTICK, WHEEL, SLIDE, GYRO }
const WIDTH := 264.0
const STICK_TRAVEL := 0.67
const SLIDE_TRAVEL := 0.71
const WHEEL_LOCK := PI * 0.5
# Leave the top instruments, five rows of standings and the minimap
# above the thumb zones even with a tall landscape home indicator.
const LEFT_HUD := 254.0
const RIGHT_HUD := 323.0


static func touch_bounds(view_size: Vector2, safe: Vector4, mode: int, inset: int) -> Array[Rect2]:
	var width := maxf(0, view_size.x - safe.x - safe.z)
	var height := maxf(0, view_size.y - safe.y - safe.w)
	var gap := clampf(view_size.x - 760, 24, 360)
	var amount := clampi(inset, 0, 100)
	var side := minf(1.04 * amount, maxf(0, (width - gap - 420) * 0.5))
	var lift := clampf(height - LEFT_HUD - 306, 0, 84) * amount / 100.0
	var vertical := minf((height - lift - LEFT_HUD) / 306, (height - lift - RIGHT_HUD) / 224)
	var scale := clampf(minf((width - gap - 2 * side) / (WIDTH * 2), vertical), 0, 1)
	var bottom := view_size.y - safe.w - lift
	var large := mode in [Mode.JOYSTICK, Mode.WHEEL, Mode.GYRO]
	var left := Vector2(WIDTH, 306 if large else 212) * scale
	var right := Vector2(WIDTH, 224) * scale
	return [
		Rect2(Vector2(safe.x + side, bottom - left.y), left),
		Rect2(Vector2(view_size.x - safe.z - side, bottom) - right, right),
	]


static func areas(bounds: Array[Rect2], mode: int) -> Dictionary:
	var left := bounds[0].position
	var right := bounds[1].position
	var scale := bounds[0].size.x / WIDTH
	var buttons := {
		"reset": Rect2(left, Vector2(136, 72) * scale),
		"horn": Rect2(left + Vector2(152, 0) * scale, Vector2(112, 72) * scale),
		"drift": Rect2(right, Vector2(124, 78) * scale),
		"gas": Rect2(right + Vector2(140, 58) * scale, Vector2(124, 166) * scale),
		"brake": Rect2(right + Vector2(0, 92) * scale, Vector2(124, 132) * scale),
	}
	match mode:
		Mode.JOYSTICK, Mode.WHEEL:
			var key := "stick" if mode == Mode.JOYSTICK else "wheel"
			buttons[key] = Rect2(left + Vector2(22, 86) * scale, Vector2(220, 220) * scale)
		Mode.SLIDE, Mode.GYRO:
			if mode == Mode.GYRO:
				buttons.gyro = Rect2(left + Vector2(0, 86) * scale, Vector2(WIDTH, 80) * scale)
			buttons.slide = Rect2(left + Vector2(0, 182 if mode == Mode.GYRO else 88) * scale, Vector2(WIDTH, 124) * scale)
		_:
			buttons.left = Rect2(left + Vector2(0, 88) * scale, Vector2(124, 124) * scale)
			buttons.right = Rect2(left + Vector2(140, 88) * scale, Vector2(124, 124) * scale)
	return buttons
