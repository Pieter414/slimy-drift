extends SceneTree
## Catch scenery introduced across a switchback, a landing or a camera flight.
## Run against generated geometry so stale baked scenes cannot hide a regression.
const Circuit := preload("res://client/world/circuit.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Catalog := preload("res://client/game/catalog.gd")
const CAMERA_SAMPLES := 31
const CLEARANCE := 6.5
var _failed := false
var _path: Path
var _cameras := PackedVector3Array()
var _cuts := PackedVector3Array()
var _offsets := PackedFloat32Array()


func _initialize() -> void:
	for track: Dictionary in Catalog.tracks.values() + Catalog.reversed.values():
		_check_course(track)
	if not _failed:
		print("All %d circuits have clear drive lanes and drone flights in both directions" % Catalog.tracks.size())
	quit(1 if _failed else 0)


func _check_course(track: Dictionary) -> void:
	_path = Path.new(track)
	var edge := _path.half_width
	var shoulder := edge + Path.SHOULDER - .32
	_offsets = PackedFloat32Array([0., -2., 2., -edge, edge, -shoulder, shoulder])
	_cameras.clear()
	_cuts.clear()
	for cut: Dictionary in _path.shortcuts:
		var a := _path.at(int(cut.from))
		var b := _path.at(int(cut.to))
		var width := a.direction_to(b).cross(Vector3.UP) * 1.8
		var samples := ceili(a.distance_to(b) / 2.)
		for k in samples:
			var center := a.lerp(b, (k + .5) / samples)
			_cuts.append(center)
			_cuts.append(center - width)
			_cuts.append(center + width)
	var flights := Vistas.shots(track.id, track.reverse)
	if not Vistas.FLIGHTS.has(track.id) or flights.size() != 3:
		_fail("missing camera flight")
	for shot: Array in flights:
		for i in CAMERA_SAMPLES:
			_cameras.append(shot[0].lerp(shot[1], i / float(CAMERA_SAMPLES - 1)))
	var world := Circuit.generate(track)
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if node.name in ["Surface", "Road", "Paint", "CheckpointRings", "Lagoon", "Skyline"]:
			continue
		var mesh := node.mesh
		_probe(mesh.generate_triangle_mesh(), mesh.get_aabb(), _transform(node), node.name)
	for node: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D", true, false):
		_check_instances(node)
	world.free()


func _transform(node: Node3D) -> Transform3D:
	var pose := node.transform
	var parent := node.get_parent_node_3d()
	while parent:
		pose = parent.transform * pose
		parent = parent.get_parent_node_3d()
	return pose


func _check_instances(node: MultiMeshInstance3D) -> void:
	var batch := node.multimesh
	if batch.mesh is QuadMesh:
		return # Windblown particles are positioned in a vertex shader.
	var shape := batch.mesh.generate_triangle_mesh()
	var box := batch.mesh.get_aabb()
	var base := _transform(node)
	# The headless renderer persists only the bulk transform buffer.
	var data := batch.buffer
	var stride := 16 if batch.use_custom_data else 12
	if batch.instance_count == 0 or data.size() != batch.instance_count * stride:
		_fail("invalid instance data for %s" % node.name)
		return
	for i in batch.instance_count:
		var k := stride * i
		var x := Vector3(data[k], data[k + 4], data[k + 8])
		var y := Vector3(data[k + 1], data[k + 5], data[k + 9])
		var z := Vector3(data[k + 2], data[k + 6], data[k + 10])
		var p := Vector3(data[k + 3], data[k + 7], data[k + 11])
		var pose := base * Transform3D(Basis(x, y, z), p)
		_probe(shape, box, pose, "%s[%d]" % [node.name, i])


func _probe(mesh: TriangleMesh, bounds: AABB, pose: Transform3D, label: String) -> void:
	var region := pose * bounds
	var inverse := pose.affine_inverse()
	var camera_box := region.grow(1.2)
	for i in _cameras.size():
		var p := _cameras[i]
		if camera_box.has_point(p) and _hit(mesh, inverse, p, -1.2, 1.2):
			_fail("%s clips drone sample %d" % [label, i])
			return
	var road_box := region.grow(maxf(CLEARANCE, _path.half_width + Path.SHOULDER))
	for point in _cuts:
		if road_box.has_point(point) and _hit(mesh, inverse, point, .32, CLEARANCE):
			_fail("%s obstructs shortcut at %s" % [label, point])
			return
	for i in _path.count:
		if not road_box.has_point(_path.points[i]):
			continue
		for offset in _offsets:
			var p := _path.at(i, offset)
			if _hit(mesh, inverse, p, .32, CLEARANCE):
				_fail("%s crosses road point %d at lateral %.2f m" % [label, i, offset])
				return


func _hit(mesh: TriangleMesh, inverse: Transform3D, p: Vector3, low: float, high: float) -> bool:
	var a := inverse * (p + Vector3.UP * low)
	var b := inverse * (p + Vector3.UP * high)
	return not mesh.intersect_segment(b, a).is_empty()


func _fail(reason: String) -> void:
	push_error("%s%s: %s" % [_path.id, " reverse" if _path.reverse else "", reason])
	_failed = true
