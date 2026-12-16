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
const LEFT_HUD := 280.0 # 84 px minimap below the FPS and conditions rows.
const RIGHT_HUD := 323.0
const MIN_SIZE := 70
const MAX_SIZE := 140
const GAP := 10.0
const CENTER := 378.0 # Crew buttons, role labels and push to talk.
const EXTRA := [["left", "right"], ["stick"], ["wheel"], ["slide"], ["slide", "gyro"]]
const COMMON := ["reset", "horn", "drift", "gas", "brake"]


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


## Persist just the edits, per input mode. Each entry stores its side,
## two offsets in unscaled logical pixels from the stock (or mirrored)
## button, and size in percent. No screen coordinates in a driver save.
static func clean_layouts(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() > Mode.size():
		return {}
	var output := {}
	for mode in raw:
		if not mode is String or mode not in ["0", "1", "2", "3", "4"]:
			return {}
		var edits: Variant = raw[mode]
		if not edits is Dictionary or edits.size() > COMMON.size() + EXTRA[int(mode)].size():
			return {}
		var clean := {}
		for key in edits:
			if not key is String or (key not in COMMON and key not in EXTRA[int(mode)]):
				return {}
			var change: Variant = edits[key]
			if not change is Array or change.size() != 4:
				return {}
			for value in change:
				if not (value is int or value is float) or not is_finite(value):
					return {}
			if ((change[0] != 0 and change[0] != 1) or absf(change[1]) > 4096 or absf(change[2]) > 4096
				or change[3] < MIN_SIZE or change[3] > MAX_SIZE or change[3] != roundf(change[3])):
				return {}
			clean[key] = [int(change[0]), float(change[1]), float(change[2]), int(change[3])]
		if not clean.is_empty():
			output[mode] = clean
	return output


static func zones(view: Vector2, safe: Vector4, bounds: Array[Rect2]) -> Array[Rect2]:
	var gap := minf(CENTER, bounds[1].position.x - bounds[0].end.x)
	var width := (view.x - safe.x - safe.z - gap) * 0.5
	var available := view.y - safe.y - safe.w
	return [
		Rect2(safe.x, safe.y + LEFT_HUD, width, maxf(0.0, available - LEFT_HUD)),
		Rect2(view.x - safe.z - width, safe.y + RIGHT_HUD, width, maxf(0.0, available - RIGHT_HUD)),
	]


static func _anchor(stock: Rect2, bounds: Array[Rect2], side: int) -> Vector2:
	var center := stock.get_center()
	if not bounds[side].has_point(center):
		center.x = bounds[0].position.x + bounds[1].end.x - center.x
	return center


static func pack(bounds: Array[Rect2], mode: int, buttons: Dictionary) -> Dictionary:
	var original := areas(bounds, mode)
	var factor := bounds[0].size.x / WIDTH
	var changes := {}
	if factor <= 0:
		return changes
	var mid := (bounds[0].end.x + bounds[1].position.x) * 0.5
	for key in original:
		var placed: Rect2 = buttons[key]
		var stock: Rect2 = original[key]
		if placed.is_equal_approx(stock):
			continue
		var side := int(placed.get_center().x > mid)
		var delta := (placed.get_center() - _anchor(stock, bounds, side)) / factor
		changes[key] = [side, delta.x, delta.y, roundi(100 * placed.size.x / stock.size.x)]
	return changes


## Find the closest usable position. For a rectangular pad that's either
## the desired point or the edge of a neighbor, independently on each axis.
## The gutter accommodates the extra five-pixel hit zone on both sides.
static func place(
	buttons: Dictionary, key: String, wanted: Rect2, zone: Rect2, factor: float
) -> Rect2:
	var low := zone.position
	var high := zone.end - wanted.size
	if low.x > high.x or low.y > high.y:
		return Rect2()
	var target := wanted.position.clamp(low, high)
	var xs := [target.x]
	var ys := [target.y]
	var occupied: Array[Rect2] = []
	for other in buttons:
		if other == key or not zone.intersects(buttons[other]):
			continue
		var area: Rect2 = buttons[other].grow(GAP * factor)
		occupied.append(area.grow(-0.01))
		for x in [area.position.x - wanted.size.x, area.end.x]:
			if x >= low.x and x <= high.x:
				xs.append(x)
		for y in [area.position.y - wanted.size.y, area.end.y]:
			if y >= low.y and y <= high.y:
				ys.append(y)
	var best := INF
	var result := Rect2()
	for x in xs:
		for y in ys:
			var candidate := Rect2(Vector2(x, y), wanted.size)
			var distance := candidate.position.distance_squared_to(target)
			if distance >= best:
				continue
			var valid := true
			for block in occupied:
				if candidate.intersects(block):
					valid = false
					break
			if valid:
				if distance == 0.0:
					return candidate
				best = distance
				result = candidate
	return result


## Swap both thumbs' controls as a group. The right dashboard can leave
## less room than the left for a steering wheel. Move the group first and
## reduce it only if all the targets cannot fit at their original size.
static func swap_sides(
	bounds: Array[Rect2], regions: Array[Rect2], mode: int, buttons: Dictionary
) -> Dictionary:
	var factor := bounds[0].size.x / WIDTH
	if factor <= 0:
		return {}
	var stock := areas(bounds, mode)
	var axis := (regions[0].end.x + regions[1].position.x) * .5
	var swapped := {}
	for side in 2:
		var wanted := {}
		var group := Rect2()
		for key in buttons:
			var area: Rect2 = buttons[key]
			if int(area.get_center().x < axis) != side:
				continue
			area.position.x = 2 * axis - area.end.x
			group = area if wanted.is_empty() else group.merge(area)
			wanted[key] = area
		if wanted.is_empty():
			continue
		# The two arrows still read left to right on the other side.
		if wanted.has("left") and wanted.has("right") and wanted.left.get_center().x > wanted.right.get_center().x:
			var delta: Vector2 = wanted.right.get_center() - wanted.left.get_center()
			wanted.left.position += delta
			wanted.right.position -= delta
		var keys := wanted.keys()
		keys.sort_custom(func(a: String, b: String): return wanted[a].size.y > wanted[b].size.y)
		var result := {}
		var zone := regions[side]
		for percent in range(100, MIN_SIZE - 1, -5):
			result.clear()
			var ratio := percent * .01
			var extent := group.size * ratio
			var corner := group.get_center() - extent * .5
			corner = corner.clamp(zone.position, zone.position.max(zone.end - extent))
			for key in keys:
				var original: Rect2 = stock[key]
				var rect: Rect2 = wanted[key]
				var scale := maxi(MIN_SIZE, roundi(percent * rect.size.x / original.size.x))
				var center := corner + (rect.get_center() - group.position) * ratio
				var dims := original.size * (scale * .01)
				var placed := place(result, key, Rect2(center - dims * .5, dims), zone, factor)
				if not placed.has_area():
					break
				result[key] = placed
			if result.size() == keys.size():
				break
		if result.size() != keys.size():
			return {}
		swapped.merge(result)
	return swapped


static func customized(
	bounds: Array[Rect2], regions: Array[Rect2], mode: int, layouts: Dictionary
) -> Dictionary:
	var stock := areas(bounds, mode)
	var edits: Dictionary = layouts.get(str(mode), {})
	var factor := bounds[0].size.x / WIDTH
	if edits.is_empty() or factor <= 0:
		return stock
	# Remove edited buttons before placing any of them, so swapping two
	# buttons works. Changed safe insets can still require a nearby free slot.
	var result := stock.duplicate()
	for key in edits:
		result.erase(key)
	for key in edits:
		var change: Array = edits[key]
		var side := int(change[0])
		var point := _anchor(stock[key], bounds, side) + Vector2(change[1], change[2]) * factor
		var extent: Vector2 = stock[key].size * (change[3] * .01)
		var desired := Rect2(point - extent * .5, extent)
		var rect := place(result, key, desired, regions[side], factor)
		if not rect.has_area():
			# Never lose a driving control on a more compact device.
			return stock
		result[key] = rect
	return result


## Reserve space above and between the pads for the instruments and the
## road gesture. The voice and crew bars keep their original center slot.
static func occupied(bounds: Array[Rect2], buttons: Dictionary) -> Array[Rect2]:
	var out := bounds.duplicate()
	var mid := (bounds[0].end.x + bounds[1].position.x) * 0.5
	for rect: Rect2 in buttons.values():
		var side := int(rect.get_center().x > mid)
		out[side] = out[side].merge(rect)
	return out
