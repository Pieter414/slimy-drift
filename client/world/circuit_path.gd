extends RefCounted
## Read-only road frame derived from the same centerline used by both simulations.

const SHOULDER := 2.6
const GATES := 8
const RAMP_SEGMENTS := 6

var id: String
var half_width: float
var count: int
var ramps := PackedInt32Array()
var points := PackedVector3Array()
var right := PackedVector3Array()
var center := Vector3.ZERO
var _flat := PackedVector2Array()


func _init(track: Dictionary) -> void:
	id = track.id
	half_width = track.half_width
	ramps = PackedInt32Array(track.ramps)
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
	for lip in ramps:
		if index >= lip - RAMP_SEGMENTS and index < lip:
			return index - lip + RAMP_SEGMENTS
	return -1


func is_pier(index: int) -> bool:
	var t := float(posmod(index, count)) / count
	return id == "tide" and ((t > .32 and t < .452) or (t > .556 and t < .711))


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
