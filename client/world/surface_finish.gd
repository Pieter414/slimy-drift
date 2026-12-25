extends RefCounted
## A finish belongs to a rendered instance. A garage preview and a race may
## use the same baked Mesh or MultiMesh with different reflection budgets.
## Keep the original vertex colours and batching, including breakable props.

const KEY := &"_surface_finish"
const ROAD := preload("res://client/world/road.gdshader")
const ROAD_LIT := "res://client/world/road_lit.gdshader"
const LAGOON := preload("res://client/world/lagoon.gdshader")
const SKYLINE := preload("res://client/world/skyline.gdshader")
const FRAGMENTS := preload("res://client/world/fragments.gdshader")
const ASPHALT := "res://client/render/maps/asphalt.png"
const GRAIN := "res://client/render/maps/grain.png"

# Roughness, metallic, normal strength, repeats per metre. All use the
# same linear RGBA texture convention (normal XY, roughness, occlusion).
const FINISHES := {
	"enamel": Vector4(.58, .04, .24, .65),
	"alloy": Vector4(.38, .48, .17, .50),
	"mineral": Vector4(.82, .0, .61, .19),
	"timber": Vector4(.68, .0, .34, .53),
	"leaves": Vector4(.75, .0, .29, .37),
	"ice": Vector4(.31, .0, .27, .21),
	"flood": Vector4(.16, .0, .20, .23),
	"mud": Vector4(.47, .0, .56, .44),
	"lit": Vector4(.42, .0, .12, .56),
	"hot": Vector4(.39, .0, .29, .28),
}

var _original: Dictionary[GeometryInstance3D, Material] = {}
var _palette: Dictionary[StringName, ShaderMaterial] = {}
var _solids: Dictionary[Material, StandardMaterial3D] = {}
var _shards: Array[ShaderMaterial] = []
var _reflections := -1
var _root: Node
var _profile: Node


## Weather, road cuts and Narrow Lanes stack distinct local copies of this
## material. Change only the shader, leaving the uniforms and handles intact.
static func road(material: ShaderMaterial, enabled: bool) -> void:
	if enabled and material.shader == ROAD:
		material.shader = load(ROAD_LIT)
		material.set_shader_parameter("detail_map", load(ASPHALT))
	elif not enabled and material.shader and material.shader.resource_path == ROAD_LIT:
		material.set_shader_parameter("detail_map", null)
		material.shader = ROAD


static func apply(root: Node, enabled: bool, reflections: int) -> void:
	if not enabled and not root.has_meta(KEY):
		return
	var finish := _instance(root)
	finish._configure(enabled, reflections)


## Dynamic props are built after set_quality, sometimes outside the
## circuit's subtree. Listen once per group, never once per prop or frame.
static func watch(root: Node) -> void:
	var profile := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Profile")
	if not profile:
		return
	var finish := _instance(root)
	finish._profile = profile
	if not profile.changed.is_connected(finish._settings):
		profile.changed.connect(finish._settings)
	finish._settings()


static func added(root: Node, part: GeometryInstance3D) -> void:
	if root.has_meta(KEY):
		var finish := _instance(root)
		if finish._reflections >= 0:
			finish._coat(part)


static func _instance(root: Node) -> RefCounted:
	if not root.has_meta(KEY):
		var finish: RefCounted = new()
		finish._root = root
		root.set_meta(KEY, finish)
	return root.get_meta(KEY)


func _settings() -> void:
	_configure(_profile.realistic(), _profile.reflection_level())


func _configure(enabled: bool, reflections: int) -> void:
	if not enabled:
		if _reflections < 0:
			return
		for item in _original:
			if is_instance_valid(item):
				item.material_override = _original[item]
		for shard in _shards:
			shard.set_shader_parameter("detail_map", null)
			shard.shader = FRAGMENTS
		_shards.clear()
		_original.clear()
		_palette.clear()
		_solids.clear()
		_reflections = -1
	elif _reflections < 0:
		_reflections = reflections
		_dress(_root)
	elif reflections != _reflections:
		_reflections = reflections
		for coating in _palette.values():
			coating.set_shader_parameter("reflection_quality", reflections)
		for solid in _solids.values():
			solid.specular_mode = _specular()
		for shard in _shards:
			shard.set_shader_parameter("reflection_quality", reflections)


func _dress(parent: Node) -> void:
	for item in parent.get_children():
		# An independently spawned group (e.g. moving hazards) restores its
		# own materials. Never capture its overrides as the circuit's originals.
		if item.has_meta(KEY) or item.is_queued_for_deletion():
			continue
		if item is GeometryInstance3D:
			_coat(item)
		if item.get_child_count():
			_dress(item)


func _coat(part: GeometryInstance3D) -> void:
	if _original.has(part):
		return
	var source: Material = part.material_override
	if not source:
		var mesh: Mesh
		if part is MeshInstance3D:
			mesh = part.mesh
		elif part is MultiMeshInstance3D and part.multimesh:
			mesh = part.multimesh.mesh
		if not mesh or mesh.get_surface_count() != 1:
			return
		source = mesh.surface_get_material(0)
	var coat: Material
	if source is ShaderMaterial:
		if source.shader == LAGOON:
			coat = source.duplicate()
			coat.shader = load("res://client/world/lagoon_lit.gdshader")
			coat.set_shader_parameter("detail_map", load(GRAIN))
			_palette[&"lagoon"] = coat
		elif source.shader == SKYLINE:
			coat = ShaderMaterial.new()
			coat.shader = load("res://client/world/skyline_lit.gdshader")
			coat.set_shader_parameter("detail_map", load(GRAIN))
			_palette[&"skyline"] = coat
		elif source.shader == FRAGMENTS:
			# The pool owns one local material per set of moving transforms.
			source.shader = load("res://client/world/fragments_lit.gdshader")
			source.set_shader_parameter("detail_map", load(GRAIN))
			source.set_shader_parameter("reflection_quality", _reflections)
			_shards.append(source)
			return
		else:
			return # Preserve checkpoints, road, weather and other special effects.
		coat.set_shader_parameter("reflection_quality", _reflections)
	elif source is StandardMaterial3D:
		if source.disable_fog or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return # Clouds fade with weather. Ghosts have their own opacity.
		if not source.vertex_color_use_as_albedo or source.distance_fade_mode:
			# Keep the dither on pursuers, and reuse each tint across the
			# hundreds of drums, lids and stripes in Hide and Seek.
			if not _solids.has(source):
				_solids[source] = _solid(source)
			coat = _solids[source]
		else:
			var kind := _kind(part, source)
			if not _palette.has(kind):
				_palette[kind] = _paint(kind)
			coat = _palette[kind]
	else:
		return
	_original[part] = part.material_override
	part.material_override = coat


func _specular() -> BaseMaterial3D.SpecularMode:
	return BaseMaterial3D.SPECULAR_SCHLICK_GGX if _reflections else BaseMaterial3D.SPECULAR_DISABLED


func _solid(source: StandardMaterial3D) -> StandardMaterial3D:
	var coat := source.duplicate() as StandardMaterial3D
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	coat.specular_mode = _specular()
	coat.roughness = .86
	coat.uv1_triplanar = true
	coat.normal_enabled = true
	coat.normal_texture = load(GRAIN)
	coat.normal_scale = .2
	coat.roughness_texture = coat.normal_texture
	coat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return coat


func _paint(kind: StringName) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/world/finish.gdshader")
	paint.set_shader_parameter("finish", FINISHES[kind])
	paint.set_shader_parameter("reflection_quality", _reflections)
	paint.set_shader_parameter("glow", 2.4 if kind == &"hot" else 1.32 if kind == &"lit" else .0)
	paint.set_shader_parameter("detail_map", load(ASPHALT if kind in [&"mineral", &"mud"] else GRAIN))
	return paint


static func _kind(part: GeometryInstance3D, source: StandardMaterial3D) -> StringName:
	if source.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		if part.name in [&"HotSeams", &"Magma", &"MagmaFalls", &"HotLava", &"FireEyes", &"Fire"]:
			return &"hot"
		return &"lit"
	match part.name:
		&"Terrain", &"Cliffs", &"DistantRidges", &"Road", &"Vault", &"Sand": return &"mineral"
		&"StartGantry", &"Supports", &"Cranes", &"Skeleton", &"Crown", &"Spinner": return &"alloy"
		&"Flood": return &"flood"
		&"Mud": return &"mud"
		&"Berg", &"Shelf", &"IceFloes": return &"ice"
	match part.get_meta(&"fracture", ""):
		"stone": return &"mineral"
		"tree": return &"leaves"
		"wood": return &"timber"
	return &"enamel"
