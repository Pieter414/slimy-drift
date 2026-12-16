extends RefCounted
## Each repeated prop is built once, then instanced in a single draw call.

const Geometry := preload("res://client/world/geometry.gd")
const Path := preload("res://client/world/circuit_path.gd")
const BREAKABLES := {
	"tree": ["Acacia", "Broadleaf", "Cedar", "CoconutTrees", "Crown", "Cypresses", "Fir",
		"Fronds", "Frosted", "GardenTrees", "Grove", "LemonTrees", "Palms", "Pines",
		"PinkBlossoms", "PlaneTrees", "Plum", "Saguaro", "SilverFirs", "SnowCedar", "Spruce",
		"Spruces", "Trees", "WhiteBlossoms", "WinterPine"],
	"sign": ["LeftTurn", "RightTurn", "RacePennants", "Windsocks", "MarinaFlags",
		"LampPosts", "StreetLamp", "EastLamps", "WestLamps"],
	"stall": ["Kiosk0", "Kiosk1", "Kiosk2", "Kiosk3", "Cabanas", "Parasol", "Sunshade"],
	"stone": ["Boulders", "ShoreRocks", "Flint", "Cinders", "Basalt"],
	"wood": ["Supplies", "Cargo", "Stock", "Mooring", "Moorings"],
}

var path: Path
var root: Node3D
var detail: Node3D
var sparse: Array[MultiMesh] = []
var random := RandomNumberGenerator.new()
var _models: Dictionary[StringName, MultiMeshInstance3D] = {}
var _instances: Dictionary[StringName, Array] = {}


func _init(target: Node3D, course: Path) -> void:
	path = course
	root = target
	detail = Node3D.new()
	detail.name = "SmallDetails"
	root.add_child(detail)
	random.seed = course.id.hash()


func model(key: StringName, shape: Geometry, small := false, unlit := false) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = key
	if small or unlit:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = shape.mesh(unlit, true)
	node.multimesh = instances
	_models[key] = node
	_instances[key] = []
	var parent := detail if small else root
	parent.add_child(node)
	for material: String in BREAKABLES:
		if key in BREAKABLES[material]:
			breakable(key, material)
			break
	return node


## Mark a repeated model before finish(). The mesh stays shared, but each
## loaded circuit needs its own instance transforms for impacts and repairs.
func breakable(key: StringName, material := "wood") -> void:
	var model_node := _models[key]
	model_node.set_meta("fracture", material)
	model_node.multimesh.resource_local_to_scene = true


func place(key: StringName, position: Vector3, size := 1.0, yaw := 0.0) -> void:
	place_scaled(key, position, Vector3.ONE * size, yaw)


func place_scaled(key: StringName, position: Vector3, size: Vector3, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw).scaled_local(size)
	_instances[key].append(Transform3D(basis, position))


## Keep vegetation from growing through larger scenery after scattering.
func clear_around(keys: Array[StringName], landmark: StringName, radius: float) -> void:
	for key in keys:
		var kept: Array[Transform3D] = []
		for prop: Transform3D in _instances[key]:
			var clear := true
			for obstacle: Transform3D in _instances[landmark]:
				var delta := prop.origin - obstacle.origin
				var extent := radius * obstacle.basis.x.length()
				if delta.x * delta.x + delta.z * delta.z < extent * extent:
					clear = false
					break
			if clear:
				kept.append(prop)
		_instances[key] = kept


## Apply after placement. Interleave the two halves across the entire lap so
## Low can draw the first half of a batch without emptying a whole sector.
func thin_on_low(keys: Array[StringName]) -> void:
	for key in keys:
		var poses: Array = _instances[key]
		# Preserve the pair framing the start when two props were hand placed.
		var first := poses.slice(0, 2) + poses.slice(2, poses.size(), 2)
		_instances[key] = first + poses.slice(3, poses.size(), 2)
		_models[key].multimesh.resource_local_to_scene = true
		sparse.append(_models[key].multimesh)


func finish() -> void:
	for key: StringName in _models:
		if _instances[key].is_empty():
			# Custom and reverse layouts may leave no safe placement.
			sparse.erase(_models[key].multimesh)
			_models[key].free()
			continue
		fill_batch(_models[key].multimesh, _instances[key])


## The headless renderer only persists the bulk MultiMesh buffer. Each entry
## is a row-major 3x4 transform, optionally followed by four shader parameters.
static func fill_batch(mesh: MultiMesh, poses: Array, custom := PackedColorArray()) -> void:
	var buffer := PackedFloat32Array()
	mesh.use_custom_data = not custom.is_empty()
	mesh.instance_count = poses.size()
	for i in poses.size():
		var pose: Transform3D = poses[i]
		var basis := pose.basis
		buffer.append_array(PackedFloat32Array([
			basis.x.x, basis.y.x, basis.z.x, pose.origin.x,
			basis.x.y, basis.y.y, basis.z.y, pose.origin.y,
			basis.x.z, basis.y.z, basis.z.z, pose.origin.z,
		]))
		if mesh.use_custom_data:
			var c := custom[i]
			buffer.append_array(PackedFloat32Array([c.r, c.g, c.b, c.a]))
	mesh.buffer = buffer
