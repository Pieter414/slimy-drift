extends SceneTree
## Build and reopen each model independently. The source geometry remains
## the fallback for a source checkout without bakes or with pending edits.
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const Stock := preload("res://client/vehicles/stock_mesh.gd")
const Data := preload("res://client/game/catalog.gd")
var _bytes := 0
var _generation_us := 0
var _loading_us := 0
var _originals := {}


func _initialize() -> void:
	if Data.cars.is_empty() or Stock.source_key().is_empty():
		push_error("Missing car catalog or stock geometry sources")
		quit(1)
		return
	var result := DirAccess.make_dir_recursive_absolute(Stock.DIR)
	if result != OK:
		push_error("Cannot create %s (%s)" % [Stock.DIR, error_string(result)])
		quit(1)
		return
	for id: String in Data.cars:
		if not _bake(id):
			push_error("Failed to bake stock car " + id)
			quit(1)
			return
	# Read the finished library in a separate pass. A filesystem scanning
	# newly written assets can stall an immediate read after each write.
	for id: String in Data.cars:
		if not _verify(id, _originals[id]):
			push_error("Failed to verify stock car " + id)
			quit(1)
			return
	print("%d vehicle bakes   %d KiB   generate %.1f ms   load %.1f ms" % [
		Data.cars.size(), ceili(_bytes / 1024.), _generation_us / 1000., _loading_us / 1000.,
	])
	quit()


func _bake(id: String) -> bool:
	if not id.is_valid_identifier():
		return false
	var path := Stock.path_for(id)
	var start := Time.get_ticks_usec()
	var original := Vehicle.generate_stock(id)
	_generation_us += Time.get_ticks_usec() - start
	var result := ResourceSaver.save(original, path, ResourceSaver.FLAG_COMPRESS)
	if result != OK:
		push_error("Cannot save %s (%s)" % [path, error_string(result)])
		return false
	_originals[id] = original
	return true


func _verify(id: String, original: Stock) -> bool:
	var path := Stock.path_for(id)
	var start := Time.get_ticks_usec()
	var copy := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Stock
	_loading_us += Time.get_ticks_usec() - start
	if not copy or not copy.matches(id, Stock.source_key()) or copy.matches(id, "stale"):
		return false
	if not original.plate.is_equal_approx(copy.plate) or original.plate_joint != copy.plate_joint:
		return false
	# Verify joint/paint UVs and the headless renderer's vertex buffers too.
	for field in ["shell", "rim", "passenger"]:
		var before: ArrayMesh = original.get(field)
		var after: ArrayMesh = copy.get(field)
		if hash(before.surface_get_arrays(0)) != hash(after.surface_get_arrays(0)):
			push_error("Changed " + field + " data for " + id)
			return false
	_bytes += FileAccess.open(path, FileAccess.READ).get_length()
	return true
