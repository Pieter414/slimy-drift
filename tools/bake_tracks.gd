extends SceneTree
## After importing assets and before export:
## godot --headless --path . --script tools/bake_tracks.gd

const Circuit := preload("res://client/world/circuit.gd")
const View := preload("res://client/world/track_view.gd")
const Data := preload("res://client/game/catalog.gd")


func _initialize() -> void:
	var tracks := Data.tracks.values() + Data.reversed.values()
	if tracks.is_empty() or Data.tracks.keys() != Data.reversed.keys():
		push_error("Missing circuit definitions or mismatched reverse catalog")
		quit(1)
		return
	var error := DirAccess.make_dir_recursive_absolute(Circuit.BAKED_DIR)
	if error != OK:
		push_error("Cannot create %s (%s)" % [Circuit.BAKED_DIR, error_string(error)])
		quit(1)
		return
	for track: Dictionary in tracks:
		if not _bake(track):
			push_error("Failed to bake or verify circuit " + track.id)
			quit(1)
			return
	quit()


func _bake(track: Dictionary) -> bool:
	var path := Circuit.baked_path(track.id, track.reverse)
	var started := Time.get_ticks_usec()
	var world := Circuit.generate(track)
	var build_time := Time.get_ticks_usec() - started
	for child in world.find_children("*", "Node", true, false):
		# Runtime nodes can reuse the engine's automatic @Class@N names
		# after a cold load, dropping a baked sibling from the scene tree.
		if str(child.name).begins_with("@"):
			child.name = "Baked%s_%d" % [child.get_class(), child.get_index()]
		child.owner = world
	var packed := PackedScene.new()
	var error := packed.pack(world)
	world.free()
	if error == OK:
		error = ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("Cannot save %s (%s)" % [path, error_string(error)])
		return false
	packed = null
	started = Time.get_ticks_usec()
	var loaded := Circuit.load_baked(track)
	var load_time := Time.get_ticks_usec() - started
	if not loaded:
		return false
	var valid := _verify(loaded, track.half_width)
	loaded.free()
	if valid:
		var size := FileAccess.open(path, FileAccess.READ).get_length()
		print("%s   %d KiB   generate %.1f ms   load %.1f ms" % [
			path, ceili(size / 1024.0), build_time / 1000.0, load_time / 1000.0,
		])
	return valid


func _verify(world: View, width: float) -> bool:
	for child in world.find_children("*", "Node", true, false):
		if str(child.name).begins_with("@"):
			push_error("Auto-generated name in reloaded circuit: " + str(child.name))
			return false
	var label := world.get_node_or_null("Finish") as Label3D
	if not label or not label.font is FontVariation or not label.font.base_font:
		return false
	var sky := world.get_node_or_null("Sky") as WorldEnvironment
	if not sky or not sky.environment or not sky.environment.sky:
		return false
	var horizon := sky.environment.sky.sky_material as ShaderMaterial
	if not horizon or not horizon.shader:
		return false
	var surface := world.get_node_or_null("Surface") as MeshInstance3D
	if not surface or not surface.mesh:
		return false
	var road := surface.mesh.surface_get_material(0) as ShaderMaterial
	if not road or not road.shader or road.get_shader_parameter("half_width") != width:
		return false
	# A dummy headless renderer can omit instance data without a save error.
	for node: MultiMeshInstance3D in world.find_children("*", "MultiMeshInstance3D"):
		var batch := node.multimesh
		if not batch or not batch.mesh or batch.instance_count == 0:
			return false
		var stride := 16 if batch.use_custom_data else 12
		if batch.buffer.size() != stride * batch.instance_count:
			return false
	return true
