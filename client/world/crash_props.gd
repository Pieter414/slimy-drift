extends RefCounted
## The batch transforms belong to one circuit instance. Move only pieces
## touched by a tumbling car, then put them back for the next lap.

const CELL := 8.0
const DURATION := 1.75

class Prop:
	var batch: MultiMesh
	var index: int
	var rest: Transform3D
	var radius: float
	var height: float
	var age := -1.0
	var direction: Vector3

var _cells := {}
var _moving: Array[Prop] = []
var limit := 32


func _init(batches: Array[MultiMesh]) -> void:
	for batch in batches:
		var bounds := batch.mesh.get_aabb()
		# Use the same packed 3x4 matrices as Scenery.fill_batch. The
		# headless renderer has the buffer but no per-instance readback.
		var data := batch.buffer
		for i in batch.instance_count:
			var k := 12 * i
			var prop := Prop.new()
			prop.batch = batch
			prop.index = i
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


func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))


func knock(point: Vector3, velocity: Vector3) -> void:
	if _moving.size() >= limit:
		return
	var key := _cell(point)
	for x in range(key.x - 1, key.x + 2):
		for z in range(key.y - 1, key.y + 2):
			for prop: Prop in _cells.get(Vector2i(x, z), []):
				if prop.age >= 0:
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
				_moving.append(prop)
				if _moving.size() >= limit:
					return


func step(delta: float) -> void:
	for i in range(_moving.size() - 1, -1, -1):
		var prop := _moving[i]
		prop.age += delta
		if prop.age >= DURATION or i >= limit:
			prop.batch.set_instance_transform(prop.index, prop.rest)
			prop.age = -1.0
			_moving.remove_at(i)
			continue
		var t := prop.age
		var weight := (1.0 - exp(-10.0 * t)) * (1.0 - smoothstep(1.2, DURATION, t))
		var pose := prop.rest
		pose.basis = pose.basis.rotated(Vector3.UP.cross(prop.direction), weight * 1.45)
		pose.origin += prop.direction * (5.5 * weight)
		pose.origin.y += maxf(0.0, (6.8 - 10.0 * t) * t)
		prop.batch.set_instance_transform(prop.index, pose)
