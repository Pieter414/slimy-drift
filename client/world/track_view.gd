extends Node3D
## Serialized handles keep quality changes and cloud motion identical for
## prebuilt scenes and circuits made locally from source.

signal lighting_changed
const Lighting := preload("res://client/render/lighting.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
var environment_id := ""
var _lighting: Lighting
@export var layout_hash: int
@export var light: DirectionalLight3D
@export var clouds: Node3D
@export var detail: Node3D
@export var rings: ShaderMaterial
@export var sparse: Array[MultiMesh] = []
var _road: ShaderMaterial
var _surface: MeshInstance3D
var _ambient: MultiMeshInstance3D
var _reflections := 1
var _sky: ShaderMaterial


func has_runtime_handles() -> bool:
	var gates := get_node_or_null("CheckpointRings") as MeshInstance3D
	return (
		light != null and clouds != null and detail != null and not sparse.is_empty()
		and gates != null and rings != null and rings.shader != null
		and gates.material_override == rings
	)


func set_quality(level: int, shadows := -1, reflections := -1, particles := -1) -> void:
	# Circuit is preloaded by SceneTree tools before autoload names exist.
	var profile := (Engine.get_main_loop() as SceneTree).root.get_node("Profile")
	var realistic: bool = profile.realistic()
	var lighting := level if shadows < 0 else shadows
	_reflections = reflections if reflections >= 0 else (profile.reflection_level(level) if realistic else level)
	light.shadow_enabled = lighting >= 1
	# Give nearby wheels and spoilers their own high-density shadow cascade.
	# The other splits cover the road ahead, blending as the camera moves.
	if lighting == 2:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		light.directional_shadow_max_distance = 96.0
		light.directional_shadow_split_1 = 0.125
		light.directional_shadow_split_2 = 0.27
		light.directional_shadow_split_3 = 0.54
	else:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_max_distance = 64.0
		light.directional_shadow_split_1 = 0.21
	light.directional_shadow_blend_splits = true
	detail.visible = level >= 1
	for batch in sparse:
		batch.visible_instance_count = -1 if level >= 1 else ceili(batch.instance_count * .5)
	if not _road:
		# Mesh materials can be shared by every instance of a baked circuit.
		# Avoid changing the resource in another viewport or the next rematch.
		_surface = get_node("Surface")
		_road = _surface.get_active_material(0).duplicate()
		_surface.material_override = _road
		var environment: WorldEnvironment = get_node("Sky")
		_sky = environment.environment.sky.sky_material
		_lighting = Lighting.new(environment.environment, light)
		for key in ["SnowFlurries", "SakuraPetals", "Eruption"]:
			_ambient = get_node_or_null(key)
			if _ambient:
				_ambient.multimesh = _ambient.multimesh.duplicate()
				break
	var density := level + 1 if particles < 0 else particles
	if _ambient:
		_ambient.visible = density > 0
		var batch := _ambient.multimesh
		batch.visible_instance_count = ceili(batch.instance_count * [0., .4, .72, 1.][density])
	if _lighting.apply($Sky, light, environment_id, profile, level, lighting, _reflections):
		lighting_changed.emit()
	SurfaceFinish.apply(self, realistic, _reflections)
	_road_settings(_road, density, realistic)
	if _surface.material_override != _road:
		# The optional weather layer owns another local copy during a race.
		_road_settings(_surface.material_override, density, realistic)


func _road_settings(material: ShaderMaterial, particles: int, realistic: bool) -> void:
	SurfaceFinish.road(material, realistic)
	apply_reflections(material)
	material.set_shader_parameter("particle_level", particles)


func apply_reflections(material: ShaderMaterial) -> void:
	material.set_shader_parameter("reflection_quality", _reflections)
	if not _sky or _reflections == 0:
		return
	material.set_shader_parameter("reflected_zenith", _sky.get_shader_parameter("zenith"))
	material.set_shader_parameter("reflected_horizon", _sky.get_shader_parameter("horizon"))
	material.set_shader_parameter("reflected_disc", _sky.get_shader_parameter("disc"))
	material.set_shader_parameter("reflected_sun", _sky.get_shader_parameter("direction"))


func _process(delta: float) -> void:
	clouds.rotate_y(delta * .003)
