extends Node3D
## Rendering only. The game and server own collision, checkpoints and race state.

const Path := preload("res://client/world/circuit_path.gd")
const Catalog := preload("res://client/game/catalog.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Atmosphere := preload("res://client/world/atmosphere.gd")
const Raceway := preload("res://client/world/raceway.gd")
const Terrain := preload("res://client/world/terrain.gd")
const Tunnels := preload("res://client/world/tunnels.gd")
const CourseMotion := preload("res://client/world/course_motion.gd")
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
const Peaks := preload("res://client/world/peaks.gd")
const Stone := preload("res://client/world/stone.gd")
const Dino := preload("res://client/world/dino.gd")
const Playroom := preload("res://client/world/playroom.gd")
const Skyline := preload("res://client/world/skyline.gd")
const Airport := preload("res://client/world/airport.gd")
const Orbit := preload("res://client/world/orbit.gd")
const Eruption := preload("res://client/world/eruption.gd")
const JavaCity := preload("res://client/world/java_city.gd")
const Waterways := preload("res://client/world/waterways.gd")
const Inside := preload("res://client/world/inside.gd")
const Highland := preload("res://client/world/highland_roads.gd")
const View := preload("res://client/world/track_view.gd")
const CrashProps := preload("res://client/world/crash_props.gd")
const WorkshopScenery := preload("res://client/world/workshop_scenery.gd")
const Hazards := preload("res://client/world/hazards.gd")
const BAKED_DIR := "res://client/world/baked"
const BAKE_VERSION := 9  # Bump when changing meshes without changing the route.

var props: CrashProps
var low_gravity := false
var _view: View
var _draft: View
var _ground: TriangleMesh
var _water: MeshInstance3D
var _hazards: Hazards
var _test_hazards := false
var _motion: CourseMotion
var _reversed_view := false


func build(track: Dictionary, quality: int, prepared: PackedScene = null) -> void:
	track = _start(track, prepared)
	if not _view:
		_view = generate(track)
	_finish(track, quality)


## Keep workshop courses and bidirectional ramps cancellable when they
## need fresh geometry. Bake tools run the same steps without yielding.
func build_loading(track: Dictionary, quality: int, prepared: PackedScene, progress: Callable) -> void:
	track = _start(track, prepared)
	if not _view:
		_draft = View.new()
		var steps := _generation_steps(track, _draft)
		for i in steps.size():
			var label: String = ["Painting the skyline", "Raising the hills", "Laying the ice", "Placing landmarks"][i]
			progress.call(label, .09 + i * .025)
			await get_tree().process_frame
			if not _draft:
				return
			steps[i].call()
		_view = _draft
		_draft = null
	_finish(track, quality)


func _exit_tree() -> void:
	# A cancelled preparation owns a partially constructed, off-tree view.
	if _draft:
		_draft.free()
		_draft = null


func _start(track: Dictionary, prepared: PackedScene) -> Dictionary:
	if _view:
		_view.free()
	_hazards = null
	# Use the same skyline, road markings and hazards from either grid.
	_reversed_view = track.get("two_way", false) and track.get("reverse", false)
	if _reversed_view:
		track = Catalog.two_way(track.id)
	_view = load_baked(track, prepared)
	return track


func _finish(track: Dictionary, quality: int) -> void:
	_test_hazards = track.has("theme")
	set_meta(&"timeline", int(track.get("timeline", 0)))
	_view.environment_id = track.get("theme", track.id)
	_view.set_quality(quality)
	_motion = CourseMotion.new(_view)
	add_child(_view)
	if not track.get("hazards", []).is_empty():
		_hazards = Hazards.new()
		_hazards.build(track)
		_view.add_child(_hazards)
	_ground = _view.get_node("Terrain").mesh.generate_triangle_mesh()
	_water = _view.get_node_or_null("Lagoon")
	props = CrashProps.new(_view.sparse, _view)
	props.limit = [5, 15, 32][quality]


func tick(elapsed: int, hazards_enabled: bool) -> void:
	if props:
		props.low_gravity = low_gravity
	if _motion:
		_motion.tick(elapsed)
	if _hazards:
		_hazards.tick(elapsed, hazards_enabled or _test_hazards, low_gravity)


## The valley is a visual landing surface after a missed corner. It has
## no effect on track limits, checkpoints or authoritative car collisions.
func valley_surface(point: Vector3) -> Dictionary:
	var hit := _ground.intersect_ray(Vector3(point.x, 256.0, point.z), Vector3.DOWN)
	if _water and (hit.is_empty() or hit.position.y < _water.position.y):
		return {"position": Vector3(point.x, _water.position.y, point.z), "normal": Vector3.UP}
	return hit


func set_quality(quality: int, shadows := -1, reflections := -1, particles := -1) -> void:
	if _view:
		_view.set_quality(quality, shadows, reflections, particles)
	if props:
		props.limit = [0, 5, 15, 32][quality + 1 if particles < 0 else particles]


func apply_reflections(material: ShaderMaterial) -> void:
	if _view:
		_view.apply_reflections(material)


func set_next_gate(index: int, opposite := false) -> void:
	if _view:
		var gate := posmod(-index, Path.GATES) if opposite != _reversed_view and index >= 0 else index
		_view.rings.set_shader_parameter("next_gate", gate)


static func baked_path(id: String, reverse := false) -> String:
	return BAKED_DIR.path_join(id + ("_reverse" if reverse else "") + ".scn")


static func load_baked(track: Dictionary, prepared: PackedScene = null) -> View:
	if track.id != track.get("theme", track.id) or track.get("two_way", false):
		return null
	var path := baked_path(track.id, track.get("reverse", false))
	var packed := prepared
	if not packed:
		if not ResourceLoader.exists(path):
			return null
		packed = ResourceLoader.load(path, "PackedScene") as PackedScene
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
	for step in _generation_steps(track, view):
		step.call()
	return view


static func _generation_steps(track: Dictionary, view: View) -> Array[Callable]:
	view.name = "Scenery"
	view.layout_hash = _layout_hash(track)
	var scene := Scenery.new(view, Path.new(track))
	view.environment_id = scene.path.id
	var atmosphere := Atmosphere.new()
	var terrain := Terrain.new()
	return [
		atmosphere.build.bind(scene),
		terrain.build.bind(scene),
		func(): view.rings = Raceway.new().build(scene),
		_decorate.bind(view, scene, terrain, atmosphere),
	]


static func _decorate(view: View, scene: Scenery, terrain: Terrain, atmosphere: Atmosphere) -> void:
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
		"himalaya", "wall": Peaks.new().build(scene, terrain)
		"stone": Stone.new().build(scene, terrain)
		"dino": Dino.new().build(scene, terrain)
		"bath", "bedroom": Playroom.new().build(scene)
		"shibuya", "build": Skyline.new().build(scene)
		"airport": Airport.new().build(scene)
		"orbit": Orbit.new().build(scene)
		"puncak", "kelok", "bolivia": Highland.new(scene).build(terrain)
		"volcano", "bromo": Eruption.new(scene).build(terrain)
		"banjir", "pasar", "mudik": JavaCity.new(scene).build()
		"venice", "antarctic": Waterways.new(scene).build()
		"grocery", "stomach": Inside.new(scene).build()
	Tunnels.build(scene)
	if scene.path.custom:
		WorkshopScenery.build(scene)
	scene.finish()
	view.light = atmosphere.light
	view.clouds = atmosphere.clouds
	view.detail = scene.detail
	view.sparse = scene.sparse
