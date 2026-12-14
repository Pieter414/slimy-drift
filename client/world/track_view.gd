extends Node3D
## Serialized handles keep quality changes and cloud motion identical for
## prebuilt scenes and circuits made locally from source.

@export var layout_hash: int
@export var light: DirectionalLight3D
@export var clouds: Node3D
@export var detail: Node3D
@export var rings: ShaderMaterial
@export var sparse: Array[MultiMesh] = []


func has_runtime_handles() -> bool:
	var gates := get_node_or_null("CheckpointRings") as MeshInstance3D
	return (
		light != null and clouds != null and detail != null and not sparse.is_empty()
		and gates != null and rings != null and rings.shader != null
		and gates.material_override == rings
	)


func set_quality(level: int) -> void:
	light.shadow_enabled = level >= 1
	light.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level == 2
		else DirectionalLight3D.SHADOW_ORTHOGONAL
	)
	light.directional_shadow_max_distance = 125 if level == 2 else 64
	detail.visible = level >= 1
	for batch in sparse:
		batch.visible_instance_count = -1 if level >= 1 else ceili(batch.instance_count * .5)


func _process(delta: float) -> void:
	clouds.rotate_y(delta * .003)
