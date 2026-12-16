extends RefCounted
## Read-only road frame derived from the same centerline used by both simulations.

const SHOULDER := 2.6
const GATES := 8
const LANDING_MARKS := 6

var id: String
var custom: bool
var reverse: bool
var two_way: bool
var half_width: float
var count: int
var ramp_starts := PackedInt32Array()
var ramps := PackedInt32Array()
var landings := PackedInt32Array()
var points := PackedVector3Array()
var right := PackedVector3Array()
var center := Vector3.ZERO
var _flat := PackedVector2Array()
var hazards: Array
var shortcuts: Array
var crossings: Array
var bridges: Array
var landmarks: Array
var terrain := 0
var tunnels := PackedByteArray()


func _init(track: Dictionary) -> void:
	id = track.get("theme", track.id)
	custom = id != track.id
	hazards = track.get("hazards", [])
	shortcuts = track.get("shortcuts", [])
	crossings = track.get("crossings", [])
	bridges = track.get("bridge_spans", [])
	landmarks = track.get("landmarks", [])
	terrain = int(track.get("terrain", 0))
	tunnels = track.get("tunnels", PackedByteArray())
	reverse = track.get("reverse", false)
	two_way = track.get("two_way", false)
	half_width = track.half_width
	ramp_starts = PackedInt32Array(track.ramp_starts)
	ramps = PackedInt32Array(track.ramps)
	landings = PackedInt32Array(track.get("landings", []))
	for raw: Variant in track.points:
		var point := Vector3(raw[0], raw[1], raw[2])
		points.append(point)
		_flat.append(Vector2(point.x, point.z))
		center += point
	count = points.size()
	center /= count
	center.y = 0
	for i in count:
		var tangent := points[(i + 1) % count] - points[i - 1]
		right.append(tangent.cross(Vector3.UP).normalized())


func at(index: int, lateral := 0.0, height := 0.0) -> Vector3:
	var i := posmod(index, count)
	return points[i] + right[i] * lateral + Vector3.UP * height


func forward(index: int) -> Vector3:
	return Vector3.UP.cross(right[posmod(index, count)])


## Positive for a right bend. Smooth over ~16 m to keep chevrons stable.
func bend(index: int) -> float:
	return forward(index + 3).dot(right[posmod(index - 3, count)])


func gate(index: int) -> int:
	return floori(float(index * count) / GATES)


func ramp_step(index: int) -> int:
	for i in ramps.size():
		if index >= ramp_starts[i] and index < ramps[i]:
			return index - ramp_starts[i]
	return -1


## The simulation keeps a guide path through the air. Never lay road,
## shoulders, bridge timbers or signs across these missing segments.
func is_gap(index: int, margin := 0) -> bool:
	for i in landings.size():
		if index >= ramps[i] - margin and index < landings[i] + margin:
			return true
	# Leave space for the separate moving deck and its approach kicker.
	for hazard: Dictionary in hazards:
		if hazard.kind in ["bridge", "crumble"]:
			var step := index - int(hazard.index)
			if step >= -2 - margin and step < 4 + margin:
				return true
	return false


func landing_step(index: int) -> int:
	for bank in landings:
		if index >= bank and index < bank + LANDING_MARKS:
			return index - bank
	return -1


func is_pier(index: int) -> bool:
	var t := float(posmod(index, count)) / count
	if reverse:
		t = 1.0 - t
	return id == "tide" and not custom and not is_gap(index, 9) and (
		(t > .245 and t < .34) or (t > .59 and t < .705) or (t > .84 and t < .91)
	)


func viaduct(index: int) -> bool:
	var i := posmod(index, count)
	if custom:
		for span: Array in bridges:
			if i >= span[0] and i < span[1]:
				return true
		return false
	if id == "amalfi":
		var k := 1 if reverse else 2
		return i >= ramps[k] - 15 and i < landings[k] + (11 if reverse else 17)
	var p := points[i]
	return id in ["neon", "port", "junction", "jakarta", "kitchen", "dragon",
		"shibuya", "bath", "airport", "build", "bedroom", "orbit", "banjir", "kelok",
		"pasar", "mudik", "venice", "antarctic", "volcano", "grocery", "stomach"] or (
		id == "paris" and p.x > 16. and p.x < 108.
	)


func near_crossing(i: int, margin: int) -> bool:
	for pair: Array in crossings:
		if absi(int(pair[0]) - i) <= margin or absi(int(pair[1]) - i) <= margin:
			return true
	return false


func near_cut(point: Vector3, margin: float) -> bool:
	var flat := Vector2(point.x, point.z)
	for cut: Dictionary in shortcuts:
		var foot := Geometry2D.get_closest_point_to_segment(flat, _flat[int(cut.from)], _flat[int(cut.to)])
		if foot.distance_squared_to(flat) < margin * margin:
			return true
	return false


## Check the whole footprint against nearby switchbacks, even when
## a landmark is anchored relative to a different part of the same road.
func fits(point: Vector3, radius: float) -> bool:
	return clearance(point, nearest(point)) >= SHOULDER + radius + .5 and not near_cut(point, radius + 2.5)


func nearest(point: Vector3) -> int:
	var xz := Vector2(point.x, point.z)
	var nearest_index := 0
	var best := INF
	for i in range(0, count, 4):
		var distance := _flat[i].distance_squared_to(xz)
		if distance < best:
			best = distance
			nearest_index = i
	for candidate in range(nearest_index - 3, nearest_index + 4):
		var i := posmod(candidate, count)
		var distance := _flat[i].distance_squared_to(xz)
		if distance < best:
			best = distance
			nearest_index = i
	return nearest_index


func clearance(point: Vector3, index: int) -> float:
	return _flat[index].distance_to(Vector2(point.x, point.z)) - half_width
