extends RefCounted
## The batch transforms belong to one circuit instance. Only a struck
## instance leaves its batch. Its pieces never affect racing or the server.

const Fragments := preload("res://client/world/fragments.gd")
const Pattern := preload("res://client/world/fracture_mesh.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const CELL := 8.0
const DURATION := 1.75
const POOL_SIZE := 8

class Prop:
	var batch: MultiMesh
	var index: int
	var rest: Transform3D
	var radius: float
	var height: float
	var age := -1.0
	var direction: Vector3
	var node: MultiMeshInstance3D
	var pieces: Fragments
	var bright := false
	var shattered := false

var _cells := {}
var _moving: Array[Prop] = []
var _pool: Array[Fragments] = []
var _patterns: Dictionary[Mesh, Pattern] = {}
var limit := 32
var low_gravity := false


func _init(batches: Array[MultiMesh], world: Node3D = null) -> void:
	# Low-detail visibility and breakability are independent. Keep the
	# original sparse handles, including the old tumbling-only scenery.
	var sources: Dictionary[MultiMesh, MultiMeshInstance3D] = {}
	for batch in batches:
		sources[batch] = null
	if world:
		for child in world.find_children("*", "MultiMeshInstance3D", true, false):
			if child.has_meta("fracture"):
				sources[child.multimesh] = child
		for i in POOL_SIZE:
			var emitter := Fragments.new()
			# Baked geometry and runtime debris share a parent. A generated
			# @MeshInstance3D name can already belong to a baked decoration.
			emitter.name = "CrashFragments%d" % i
			world.add_child(emitter)
			SurfaceFinish.added(world, emitter)
			_pool.append(emitter)
	for batch: MultiMesh in sources:
		var bounds := batch.mesh.get_aabb()
		var node := sources[batch]
		var paint := batch.mesh.surface_get_material(0) as StandardMaterial3D
		var bright: bool = paint != null and paint.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		if node:
			_patterns[batch.mesh] = Pattern.new(batch.mesh, node.get_meta("fracture"))
		# Use the same packed 3x4 matrices as Scenery.fill_batch. The
		# headless renderer has the buffer but no per-instance readback.
		var data := batch.buffer
		for i in batch.instance_count:
			var k := (12 + 4 * int(batch.use_colors) + 4 * int(batch.use_custom_data)) * i
			var prop := Prop.new()
			prop.batch = batch
			prop.index = i
			prop.node = node
			prop.bright = bright
			var x := Vector3(data[k], data[k + 4], data[k + 8])
			var y := Vector3(data[k + 1], data[k + 5], data[k + 9])
			var z := Vector3(data[k + 2], data[k + 6], data[k + 10])
			var origin := Vector3(data[k + 3], data[k + 7], data[k + 11])
			prop.rest = Transform3D(Basis(x, y, z), origin)
			prop.height = bounds.end.y * y.length()
			# Boulders have a wider base than tree trunks.
			var base := 0.85 if bounds.end.y > 3.0 else bounds.size.x * 0.33
			prop.radius = minf(CELL, 2.0 + base * x.length())
			var key := _cell(origin)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(prop)


## Reuse a burst behind the loading screen to prepare the renderer.
## No batch transform, hit timer or collision cell changes.
func preview_fragments(point: Vector3) -> Node3D:
	if limit == 0 or _patterns.is_empty() or _pool.is_empty() or not _moving.is_empty():
		return null
	var burst := _pool[0]
	burst.launch(_patterns.values()[0], Transform3D(Basis.IDENTITY, point),
		Vector3.RIGHT, Vector3.ZERO, false, false)
	return burst


func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))


func knock(point: Vector3, velocity: Vector3, falling := true) -> void:
	if _moving.size() >= limit:
		return
	var key := _cell(point)
	for x in range(key.x - 1, key.x + 2):
		for z in range(key.y - 1, key.y + 2):
			for prop: Prop in _cells.get(Vector2i(x, z), []):
				if prop.age >= 0 or (not falling and not prop.node):
					continue
				if prop.node and prop.node.is_inside_tree() and not prop.node.is_visible_in_tree():
					continue
				if prop.batch.visible_instance_count >= 0 and prop.index >= prop.batch.visible_instance_count:
					continue
				var away := prop.rest.origin - point
				if away.y > 1.6 or away.y < -prop.height - 1.6:
					continue
				away.y = 0
				if away.length_squared() > prop.radius * prop.radius:
					continue
				var impulse := away + Vector3(velocity.x, 0, velocity.z) * 0.13
				prop.direction = impulse.normalized() if impulse.length_squared() > 0.01 else Vector3.RIGHT
				prop.age = 0.0
				if prop.node:
					_break(prop, velocity)
				_moving.append(prop)
				if _moving.size() >= limit:
					return


func _break(prop: Prop, velocity: Vector3) -> void:
	var cap := 2 if limit <= 5 else 4 if limit <= 15 else POOL_SIZE
	for i in mini(cap, _pool.size()):
		if _pool[i].visible:
			continue
		prop.pieces = _pool[i]
		prop.shattered = true
		prop.pieces.launch(_patterns[prop.batch.mesh], prop.rest, prop.direction, velocity, low_gravity, prop.bright)
		var hidden := prop.rest
		hidden.basis = hidden.basis.scaled(Vector3.ONE * .0001)
		prop.batch.set_instance_transform(prop.index, hidden)
		return


func reset() -> void:
	step(DURATION)


func step(delta: float) -> void:
	for i in range(_moving.size() - 1, -1, -1):
		var prop := _moving[i]
		prop.age += delta
		if prop.age >= DURATION or i >= limit:
			prop.batch.set_instance_transform(prop.index, prop.rest)
			if prop.pieces:
				prop.pieces.hide()
				prop.pieces = null
			prop.age = -1.0
			prop.shattered = false
			_moving.remove_at(i)
			continue
		var t := prop.age
		if prop.pieces:
			prop.pieces.advance(delta, t)
			if t >= Fragments.LIFETIME:
				# Return its slot before re-growing the original scenery.
				prop.pieces = null
			continue
		if prop.shattered:
			var restored := prop.rest
			var scale_by := maxf(.001, smoothstep(Fragments.LIFETIME, DURATION, t))
			restored.basis = restored.basis.scaled(Vector3.ONE * scale_by)
			prop.batch.set_instance_transform(prop.index, restored)
			continue
		var weight := (1.0 - exp(-10.0 * t)) * (1.0 - smoothstep(1.2, DURATION, t))
		var pose := prop.rest
		pose.basis = pose.basis.rotated(Vector3.UP.cross(prop.direction), weight * 1.45)
		pose.origin += prop.direction * (5.5 * weight)
		pose.origin.y += maxf(0.0, (6.8 - 10.0 * t) * t)
		prop.batch.set_instance_transform(prop.index, pose)
