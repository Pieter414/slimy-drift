extends Node
## One candidate circuit, one background request. Never construct a scene
## tree on the worker. Menu changes can invalidate a request while it runs.
const Circuit := preload("res://client/world/circuit.gd")
const Data := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const SETTLE_SECONDS := .25
const CHECK_SECONDS := .08

var candidate: Callable
var compact := false
var _pressure := false
var _selection := ""
var _stable := 0.
var _next_check := 0.
var _pause_meshes := .35
var _loading := ""
var _completed := ""
var _packed: PackedScene
var _models: Array
var _next_car := 0


static func path_for(id: String, reverse: bool, paired: bool) -> String:
	# Workshop codes and two-way jump profiles have no matching bake.
	if paired or id not in Data.tracks:
		return ""
	return Circuit.baked_path(id, reverse)


func _ready() -> void:
	_models = Data.cars.keys()
	if compact:
		# Solo loads know the roster. Don’t preload a sixty-car collection
		# on a phone or in the single-thread browser build.
		_models.resize(4)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and absf(event.axis_value) < .25:
		return
	_pause_meshes = .35


func _process(delta: float) -> void:
	_drain()
	if _pressure or not candidate.is_valid():
		return
	_next_check -= delta
	_pause_meshes -= delta
	_stable += delta
	if _next_check > 0.:
		return
	_next_check = CHECK_SECONDS
	var path: String = candidate.call()
	if path != _selection:
		_selection = path
		_stable = 0.
	if path.is_empty() or _stable < SETTLE_SECONDS:
		return
	# Loading a baked course also creates renderer meshes. Let that worker
	# finish before the main thread prepares car meshes in the same renderer.
	if pending(path):
		return
	# Limit menu work to one stock mesh per quiet frame. Custom kit and
	# plate combinations are never cached here.
	if delta <= .04 and _pause_meshes <= 0.:
		while _next_car < _models.size():
			var id: String = _models[_next_car]
			_next_car += 1
			if not Vehicle.mesh_ready(id):
				Vehicle.prepare_meshes(id)
				break


## While the previous course is loading we wait for it to finish instead
## of launching another worker. The preparation screen can still cancel.
func pending(path: String) -> bool:
	_drain()
	if not _loading.is_empty():
		return true
	# A procedural course has no bake of its own, but can replace one in flight.
	if path.is_empty() or OS.has_feature("web") or _completed == path:
		return false
	_packed = null
	_completed = ""
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(
			path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) == OK:
		_loading = path
		return true
	_completed = path
	return false


func _drain() -> void:
	if _loading.is_empty():
		return
	var status := ResourceLoader.load_threaded_get_status(_loading)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_completed = _loading
	_loading = ""
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_packed = ResourceLoader.load_threaded_get(_completed) as PackedScene


func take(path: String) -> PackedScene:
	if path.is_empty() or path != _completed:
		return null
	# Transfer ownership once. Mutable scenery, rings and crash props
	# from this round must never leak into the next instance.
	var result := _packed
	_packed = null
	_completed = ""
	return result


func _notification(what: int) -> void:
	if what != NOTIFICATION_OS_MEMORY_WARNING:
		return
	# Stop speculative work for the session. An in-flight worker still
	# drains normally and explicit Ready preparation remains available.
	_pressure = true
	_packed = null
	_completed = ""
	Data.trim_derived()
	Vehicle.release_except([])


func _exit_tree() -> void:
	if not _loading.is_empty():
		ResourceLoader.load_threaded_get(_loading)
		_loading = ""
