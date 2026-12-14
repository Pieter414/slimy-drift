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
const View := preload("res://client/world/track_view.gd")
const BAKED_DIR := "res://client/world/baked"

var _view: View


func build(track: Dictionary, quality: int) -> void:
	if _view:
		_view.free()
	_view = load_baked(track)
	if not _view:
		_view = generate(track)
	_view.set_quality(quality)
	add_child(_view)


func set_quality(quality: int) -> void:
	if _view:
		_view.set_quality(quality)


func set_next_gate(index: int) -> void:
	if _view:
		_view.rings.set_shader_parameter("next_gate", index)


static func baked_path(id: String) -> String:
	return BAKED_DIR.path_join(id + ".scn")


static func load_baked(track: Dictionary) -> View:
	var path := baked_path(track.id)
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
	return hash([track.id, track.half_width, track.points, track.ramps])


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
	scene.finish()
	view.light = atmosphere.light
	view.clouds = atmosphere.clouds
	view.detail = scene.detail
	view.sparse = scene.sparse
	return view
