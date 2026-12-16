extends RefCounted
## Break one model into rigid clusters. Connected solids (a kiosk awning,
## the arrows on a sign, a tree trunk) stay together. Every copy on the
## circuit shares one fracture mesh, regardless of the number of impacts.
const COUNT := 6
var mesh := ArrayMesh.new()
var pivots := PackedVector3Array()
var radii := PackedFloat32Array()
var used := PackedInt32Array()


func _init(source: Mesh, kind: String) -> void:
	var data := source.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(points.size())
		for i in points.size():
			indices[i] = i
	var bounds := source.get_aabb()
	var extent := bounds.size.max(Vector3.ONE * .001)
	var islands := _components(points, indices)
	var solids := {}
	for i in points.size():
		var k := islands[i]
		var box: AABB = solids.get(k, AABB(points[i], Vector3.ZERO))
		solids[k] = box.expand(points[i])
	var buckets := {}
	var total := 0
	for k: int in solids:
		var center: Vector3 = solids[k].get_center()
		var group := _group((center - bounds.position) / extent, kind)
		buckets[k] = group
		total |= 1 << group
	var uv := PackedVector2Array()
	if total & (total - 1):
		uv.resize(points.size())
		for i in points.size():
			uv[i] = Vector2(buckets[islands[i]], 0.)
	else:
		# A single rock or prop made from one box needs fracture lines.
		# Duplicate just these faces so two sides can part at a common edge.
		uv.resize(indices.size())
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var split := PackedVector3Array()
		var dirs := PackedVector3Array()
		var paint := PackedColorArray()
		for i in range(0, indices.size(), 3):
			var tri := (points[indices[i]] + points[indices[i+1]] + points[indices[i+2]]) / 3.
			var group := _group((tri - bounds.position) / extent, "stone")
			for j in range(i, i + 3):
				split.append(points[indices[j]])
				dirs.append(normals[indices[j]])
				paint.append(colors[indices[j]])
				uv[j] = Vector2(group, 0.)
		points = split
		data[Mesh.ARRAY_VERTEX] = split
		data[Mesh.ARRAY_NORMAL] = dirs
		data[Mesh.ARRAY_COLOR] = paint
		data[Mesh.ARRAY_INDEX] = null
	# The renderer may synthesize tangents alongside the original normals.
	# This plain-color shader needs none, and a split changes vertex count.
	data[Mesh.ARRAY_TANGENT] = null
	data[Mesh.ARRAY_TEX_UV] = uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var chunks := {}
	for i in points.size():
		var part := int(uv[i].x)
		var box: AABB = chunks.get(part, AABB(points[i], Vector3.ZERO))
		chunks[part] = box.expand(points[i])
	pivots.resize(COUNT)
	radii.resize(COUNT)
	for part: int in chunks:
		var box: AABB = chunks[part]
		used.append(part)
		pivots[part] = box.get_center()
		radii[part] = clampf(box.size.length() * .145, .055, 1.1)


## Flat normals duplicate each corner in the source. Weld by position
## for connectivity only, leaving the original colors and normals intact.
static func _components(points: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var links := PackedInt32Array()
	var corners := {}
	links.resize(points.size())
	for i in points.size():
		var key := Vector3i((points[i] * 1000.).round())
		links[i] = corners.get(key, i)
		corners[key] = links[i]
	for i in range(0, indices.size(), 3):
		var a := _root(links, indices[i])
		links[_root(links, indices[i+1])] = a
		links[_root(links, indices[i+2])] = a
	for i in links.size():
		links[i] = _root(links, i)
	return links


static func _root(links: PackedInt32Array, i: int) -> int:
	while links[i] != i:
		links[i] = links[links[i]]
		i = links[i]
	return i


static func _group(p: Vector3, kind: String) -> int:
	match kind:
		"sign":
			# Pole, board and its two raised arrowheads.
			if p.y < .51:
				return 0
			return 1 if p.z < .9 else 2 + int(p.x >= .5)
		"tree":
			if p.y < .46:
				return 0
			if p.y > .8:
				return 1
			return 2 + int(p.x >= .5) + 2 * int(p.z >= .5)
		"stall":
			if p.y > .71:
				return 4 + int(p.x >= .5)
			return 0 if p.y < .37 else 1 + clampi(int(p.x * 3.), 0, 2)
		"stone":
			var delta := p - Vector3.ONE * .5
			var axis := delta.abs().max_axis_index()
			return 2 * axis + int(delta[axis] > 0.)
		_:
			return clampi(int(p.x * 3.), 0, 2) + 3 * int(p.y > .56)
