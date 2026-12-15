extends Node3D
## Rendering only. The game and server own collision, checkpoints and race state.

const Path := preload("res://client/world/circuit_path.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Atmosphere := preload("res://client/world/atmosphere.gd")
const Raceway := preload("res://client/world/raceway.gd")
const Terrain := preload("res://client/world/terrain.gd")
const Tidepool := preload("res://client/world/tidepool.gd")
const Mesa := preload("res://client/world/soda_mesa.gd")
const Pines := preload("res://client/world/moonlight_pines.gd")
const Bayshore := preload("res://client/world/bayshore.gd")
const Mountain := preload("res://client/world/mountain.gd")
const Seine := preload("res://client/world/seine.gd")
const Bali := preload("res://client/world/bali.gd")
const Monaco := preload("res://client/world/monaco.gd")
const Amalfi := preload("res://client/world/amalfi.gd")
const Aurora := preload("res://client/world/aurora.gd")
const Caldera := preload("res://client/world/caldera.gd")
const Swiss := preload("res://client/world/swiss.gd")
const Jakarta := preload("res://client/world/jakarta.gd")
const Dragon := preload("res://client/world/dragon.gd")
const Kitchen := preload("res://client/world/kitchen.gd")
const Port := preload("res://client/world/port.gd")
const Junction := preload("res://client/world/junction.gd")
const View := preload("res://client/world/track_view.gd")
const CrashProps := preload("res://client/world/crash_props.gd")
const Hazards := preload("res://client/world/hazards.gd")
const BAKED_DIR := "res://client/world/baked"
const BAKE_VERSION := 6  # Bump when changing meshes without changing the route.

var props: CrashProps
var _view: View
var _ground: TriangleMesh
var _has_water := false
var _hazards: Hazards


func build(track: Dictionary, quality: int) -> void:
	if _view:
		_view.free()
	_hazards = null
	_view = load_baked(track)
	if not _view:
		_view = generate(track)
	_view.set_quality(quality)
	add_child(_view)
	if not track.get("hazards", []).is_empty():
		_hazards = Hazards.new()
		_hazards.build(track)
		_view.add_child(_hazards)
	_ground = _view.get_node("Terrain").mesh.generate_triangle_mesh()
	_has_water = Terrain.has_water(track.get("theme", track.id))
	props = CrashProps.new(_view.sparse)


func tick(elapsed: int, hazards_enabled: bool) -> void:
	if _hazards:
		_hazards.tick(elapsed, hazards_enabled)


## The valley is a visual landing surface after a missed corner. It has
## no effect on track limits, checkpoints or authoritative car collisions.
func valley_surface(point: Vector3) -> Dictionary:
	var hit := _ground.intersect_ray(Vector3(point.x, 256.0, point.z), Vector3.DOWN)
	if _has_water and (hit.is_empty() or hit.position.y < Terrain.WATER_Y):
		return {"position": Vector3(point.x, Terrain.WATER_Y, point.z), "normal": Vector3.UP}
	return hit


func set_quality(quality: int, shadows := -1, reflections := -1, particles := -1) -> void:
	if _view:
		_view.set_quality(quality, shadows, reflections, particles)
	if props:
		props.limit = [0, 5, 15, 32][quality + 1 if particles < 0 else particles]


func apply_reflections(material: ShaderMaterial) -> void:
	if _view:
		_view.apply_reflections(material)


func set_next_gate(index: int) -> void:
	if _view:
		_view.rings.set_shader_parameter("next_gate", index)


static func baked_path(id: String, reverse := false) -> String:
	return BAKED_DIR.path_join(id + ("_reverse" if reverse else "") + ".scn")


static func load_baked(track: Dictionary) -> View:
	if track.id != track.get("theme", track.id):
		return null
	var path := baked_path(track.id, track.get("reverse", false))
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	if packed:
		var instance := packed.instantiate()
		if instance is View and instance.layout_hash == _layout_hash(track) and instance.has_runtime_handles():
			return instance
		if instance:
			instance.free()
	push_warning("Unusable circuit bake %s. Regenerate it with tools/bake_tracks.gd." % path)
	return null


static func _layout_hash(track: Dictionary) -> int:
	# Keep the graphics aligned with the simulation after editing tracks.json.
	return hash([BAKE_VERSION, track.id, track.half_width, track.points,
		track.ramp_starts, track.ramps, track.landings,
		track.get("shortcuts", []), track.get("hazards", []), track.get("crossings", [])])


## Always regenerate from source when baking, even if a prior export exists.
static func generate(track: Dictionary) -> View:
	var view := View.new()
	view.name = "Scenery"
	view.layout_hash = _layout_hash(track)
	var scene := Scenery.new(view, Path.new(track))
	var atmosphere := Atmosphere.new()
	atmosphere.build(scene)
	var terrain := Terrain.new()
	terrain.build(scene)
	view.rings = Raceway.new().build(scene)
	match scene.path.id:
		"tide": Tidepool.new().build(scene, terrain)
		"mesa": Mesa.new().build(scene, terrain)
		"grove": Pines.new().build(scene, terrain)
		"neon": Bayshore.new().build(scene)
		"sakura", "fuji": Mountain.new().build(scene, terrain)
		"paris": Seine.new().build(scene, terrain)
		"bali": Bali.new().build(scene, terrain)
		"monaco": Monaco.new().build(scene, terrain)
		"amalfi": Amalfi.new().build(scene, terrain)
		"aurora": Aurora.new().build(scene, terrain)
		"caldera": Caldera.new().build(scene, terrain)
		"swiss": Swiss.new().build(scene, terrain)
		"jakarta": Jakarta.new().build(scene)
		"dragon": Dragon.new().build(scene, terrain)
		"kitchen": Kitchen.new().build(scene)
		"port": Port.new().build(scene)
		"junction": Junction.new().build(scene)
	scene.finish()
	view.light = atmosphere.light
	view.clouds = atmosphere.clouds
	view.detail = scene.detail
	view.sparse = scene.sparse
	return view
