extends RefCounted
## Sample the cross sections that actually form the road ribbon. Nearest
## centerline distance can skip a section on the inside of a hairpin and
## freeze on its outside, moving the wheels vertically in a series of steps.
const Drive := preload("res://client/driving/drive_model.gd")

var _path: PackedVector2Array
var _heights: PackedFloat32Array
var _directions := PackedVector2Array()
var _lengths := PackedFloat32Array()
var _gaps := PackedByteArray()
var _count: int


func _init(track: Dictionary) -> void:
	_path = track.path
	_heights = track.heights
	_count = _path.size()
	for i in _count:
		var end := _path[(i + 1) % _count]
		_directions.append((end - _path[i - 1]).normalized())
		_lengths.append(_path[i].distance_to(end))
	_gaps.resize(_count)
	for k in track.ramps.size():
		for i in range(int(track.ramps[k]), int(track.landings[k])):
			_gaps[i] = 1


func _segment(p: Vector2, hint: int) -> int:
	# Wheel and camera samples start at the body. A respawn, an airborne
	# car or a camera switch may need the global search instead.
	if hint >= 0 and hint < _count and _path[hint].distance_squared_to(p) < 225.0:
		var i := hint
		for step in 7:
			var j := (i + 1) % _count
			if (p - _path[i]).dot(_directions[i]) < 0.0:
				i = posmod(i - 1, _count)
			elif (p - _path[j]).dot(_directions[j]) > 0.0:
				i = j
			else:
				return i
	var near := Drive.nearest({"x": p.x, "z": p.y}, _path)
	var index: int = near.segment
	if (p - _path[index]).dot(_directions[index]) < 0:
		return posmod(index - 1, _count)
	var next := (index + 1) % _count
	return next if (p - _path[next]).dot(_directions[next]) > 0 else index


func _fraction(p: Vector2, i: int, j: int) -> float:
	# Invert the bilinear strip between consecutive road normals. A second
	# projection accounts for the changing bend radius at the ends of arcs.
	var a := (p - _path[i]).dot(_directions[i])
	var b := (p - _path[j]).dot(_directions[j])
	var t := clampf(a / maxf(.001, a - b), 0., 1.)
	var twist := (_path[j] - _path[i]).dot(_directions[j] - _directions[i])
	return clampf((a + t * (1. - t) * twist) / maxf(.001, a - b), 0., 1.)


func height_at(p: Vector2, hint: int) -> float:
	var i := _segment(p, hint)
	var j := (i + 1) % _count
	# A front wheel hanging over a jump follows the lip until takeoff.
	if _gaps[i]:
		return _heights[i] if _gaps[i - 1] == 0 else _heights[j]
	return lerpf(_heights[i], _heights[j], _fraction(p, i, j))


func _grade(i: int, offset: float) -> float:
	var j := (i + 1) % _count
	# The inside lane climbs the same height over a shorter arc.
	var turn := _directions[i].cross(_directions[j])
	return (_heights[j] - _heights[i]) / maxf(1., _lengths[i] - turn * offset)


func sample(p: Vector2, hint := -1) -> Dictionary:
	var i := _segment(p, hint)
	var j := (i + 1) % _count
	var t := _fraction(p, i, j)
	var forward := _directions[i].lerp(_directions[j], t).normalized()
	var point := _path[i].lerp(_path[j], t)
	var offset := forward.cross(p - point)
	var slope := _grade(i, offset)
	var before := posmod(i - 1, _count)
	var left := _grade(before, offset) if not _gaps[before] else slope
	var right := _grade(j, offset) if not _gaps[j] else slope
	if _gaps[i]:
		slope = 0.
		left = 0.
		right = 0.
	return {
		"segment": i, "t": t, "point": point, "tangent": forward, "offset": offset,
		"height": lerpf(_heights[i], _heights[j], t),
		"slope": .5 * (slope + lerpf(left, right, t)),
	}
