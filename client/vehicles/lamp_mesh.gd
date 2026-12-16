extends RefCounted
## A grille, a boat bow and a desk have very different lamp anchors. Read
## the labelled bulbs once when warming each model, including stock bakes.

static var _cache: Dictionary[String, ArrayMesh] = {}


static func release(id: String) -> void:
	_cache.erase(id)


static func prepare(id: String, shell: ArrayMesh) -> ArrayMesh:
	if id in _cache:
		return _cache[id]
	var arrays := shell.surface_get_arrays(0)
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var lamps := [[], [], [], []]
	for i in tags.size():
		var part := roundi(tags[i].x)
		if part != 4 and part != 5:
			continue
		var p := points[i]
		if absf(p.x) < .187 or absf(p.z) < .417:
			continue
		if part == 4 and (p.z > 0. or colors[i].b < .77):
			continue
		if part == 5 and p.z < 0.:
			continue
		lamps[int(p.x > 0.) + 2 * int(part == 5)].append(p)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for candidates: Array in lamps:
		if candidates.is_empty():
			continue
		var reach := 0.
		for p: Vector3 in candidates:
			reach = maxf(reach, absf(p.z))
		var center := Vector3.ZERO
		var count := 0
		for p: Vector3 in candidates:
			if absf(p.z) > reach - .055:
				center += p
				count += 1
		center /= float(count)
		center.z = signf(center.z) * (reach + .014)
		var k := vertices.size()
		for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			vertices.append(center)
			uvs.append(v)
		indices.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	_cache[id] = mesh
	return mesh
