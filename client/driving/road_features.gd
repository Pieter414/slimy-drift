extends RefCounted
## Match server/road_features.go. Every moving object uses ticks since the
## green light, including the warning ramp in front of a retractable deck.

const SHORTCUT_WIDTH := 1.8
const GAP_SPAN := 4


static func clock(hazard: Dictionary, elapsed: int) -> float:
	return float((maxi(0, elapsed) + int(hazard.phase)) % int(hazard.period)) / hazard.period


static func shortcut(track: Dictionary, pos: Vector2, hint: int, width := SHORTCUT_WIDTH) -> Dictionary:
	var path: PackedVector2Array = track.path
	for route in track.shortcuts:
		var start := int(route.from)
		var end := int(route.to)
		if hint >= 0 and (hint < start - 4 or hint > end + 4):
			continue
		var line := path[end] - path[start]
		var t := (pos - path[start]).dot(line) / line.length_squared()
		if t <= 0.0 or t >= 1.0:
			continue
		var point := path[start] + line * t
		var delta := pos - point
		if delta.length_squared() > width * width:
			continue
		var tangent := line.normalized()
		var index := lerpf(float(start), float(end), t)
		return {
			"segment": int(index), "t": index - floorf(index), "shortcut": true,
			"point": point, "tangent": tangent, "offset": tangent.cross(delta),
			"height": track.heights[start], "slope": 0.0,
		}
	return {}


static func ramp(track: Dictionary, segment: int, elapsed: int) -> int:
	if elapsed < 0 or not track.has("hazards"):
		return -1
	for hazard in track.hazards:
		var index := int(hazard.index)
		if segment < index - 2 or segment >= index or hazard.kind not in ["bridge", "crumble"]:
			continue
		var phase := clock(hazard, elapsed)
		if phase >= 0.28 and phase < 0.72:
			return index
	return -1


static func lift(path: PackedVector2Array, index: int, point: Vector2) -> float:
	var tangent := (path[index + 1] - path[index]).normalized()
	var after := (point - path[index]).dot(tangent)
	return clampf(1.0 + after / path[index].distance_to(path[index - 2]), 0.0, 1.0)


static func center(kind: String, clock_value: float) -> float:
	if kind == "rotor":
		return 4.5 * cos(clock_value * TAU)
	# The middle carriage crosses at half a period.
	return (clock_value - 0.5) * 40.0 + (6.0 if kind in ["train", "traffic"] else 0.0)


## Return the signed direction of a crossing obstacle, or zero for a miss.
static func obstacle(
	kind: String, clock_value: float, along: float, side: float, scale: float
) -> float:
	if absf(along) > 3.0:
		return 0.0
	var front := center(kind, clock_value)
	var direction := 1.0
	var radius := 2.0
	var count := 1
	if kind in ["train", "traffic"]:
		count = 3
	elif kind == "rotor":
		radius = 1.9
		direction = -1.0 if clock_value < 0.5 else 1.0
	radius += (scale - 1.0) * 0.7
	for i in count:
		var across := side - (front - float(i * 6))
		if along * along + across * across <= radius * radius:
			return direction
	return 0.0
