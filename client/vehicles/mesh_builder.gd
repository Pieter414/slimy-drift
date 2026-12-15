extends RefCounted
## Tiny flat-shaded mesh builder for the toy cars. Faces use an outward hint
## so mirrored parts can share a profile and still be back-face culled.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()
# UV.y is the rigid part index. Keep the whole chassis in one draw call.
var joint := 0


func build() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add(point: Vector3, normal: Vector3, color: Color) -> void:
	_vertices.append(point)
	_normals.append(normal)
	# Opaque meshes use the alpha channel as a part ID while modelling.
	# Store it in UV.x so the GPU receives a full precision material tag.
	_uv.append(Vector2(color.a, joint))
	_colors.append(Color(color, 1.0))


func face(points: PackedVector3Array, outside: Vector3, color: Color) -> void:
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	if normal.is_zero_approx():
		return
	# Godot front faces are clockwise.
	var flip := normal.dot(outside) > 0
	if not flip:
		normal = -normal
	var first := _vertices.size()
	for point in points:
		_add(point, normal, color)
	for i in range(1, points.size() - 1):
		_indices.append(first)
		_indices.append(first + i + int(flip))
		_indices.append(first + i + int(not flip))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
	face(PackedVector3Array([a, b, c, d]), out, color)


func box(center: Vector3, size: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var x := rotation.x * size.x * 0.5
	var y := rotation.y * size.y * 0.5
	var z := rotation.z * size.z * 0.5
	for sign_x: int in [-1, 1]:
		var p := center + x * sign_x
		quad(p - y - z, p + y - z, p + y + z, p - y + z, p - center, color)
		p = center + y * sign_x
		quad(p - x - z, p + x - z, p + x + z, p - x + z, p - center, color)
		p = center + z * sign_x
		quad(p - x - y, p + x - y, p + x + y, p - x + y, p - center, color)


func beam(a: Vector3, b: Vector3, width: float, depth: float, color: Color) -> void:
	var along := b - a
	var up := Vector3.BACK if absf(along.normalized().y) > 0.95 else Vector3.UP
	box((a + b) * 0.5, Vector3(width, depth, along.length()), color, Basis.looking_at(along, up))


## Closed extrusion perpendicular to the Z axis. The profile must be convex.
func prism(profile: PackedVector2Array, z: float, depth: float, color: Color) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var center := Vector3.ZERO
	for point in profile:
		var pos := Vector3(point.x, point.y, z)
		a.append(pos)
		b.append(pos + Vector3.BACK * depth)
		center += pos
	center /= profile.size()
	for i in profile.size():
		var j := (i + 1) % profile.size()
		quad(a[i], a[j], b[j], b[i], (a[i] + a[j]) * 0.5 - center, color)
	face(a, Vector3.FORWARD * signf(depth), color)
	face(b, Vector3.BACK * signf(depth), color)


## Rim or badge in the plane spanned by x and y. The cross product points out.
func ring(center: Vector3, x: Vector3, y: Vector3, inner: float, color: Color, sides := 12) -> void:
	var outside := x.cross(y)
	var a := x
	for i in sides:
		var phi := TAU * (i + 1) / sides
		var b := x * cos(phi) + y * sin(phi)
		if inner == 0.0:
			face(PackedVector3Array([center, center + a, center + b]), outside, color)
		else:
			quad(center + a, center + b, center + b * inner, center + a * inner, outside, color)
		a = b


## Faceted ellipsoid with poles along local Y.
func oval(
	pos: Vector3, radii: Vector3, color: Color, sides := 10, layers := 6, rot := Basis.IDENTITY
) -> void:
	var last := PackedVector3Array()
	for k in range(layers + 1):
		var phi := PI * (float(k) / layers - 0.5)
		var row := PackedVector3Array()
		for i in sides:
			var azimuth := TAU * i / sides
			var unit := Vector3(cos(azimuth) * cos(phi), sin(phi), sin(azimuth) * cos(phi))
			row.append(pos + rot * (unit * radii))
		if k > 0:
			for i in sides:
				var j := (i + 1) % sides
				var out := (last[i] + row[j]) * 0.5 - pos
				if k == 1:
					face(PackedVector3Array([last[i], row[i], row[j]]), out, color)
				elif k == layers:
					face(PackedVector3Array([last[i], row[i], last[j]]), out, color)
				else:
					quad(last[i], row[i], row[j], last[j], out, color)
		last = row
