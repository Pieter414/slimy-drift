extends SceneTree
## godot --headless --path . --script res://tests/crash_props.gd
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Geometry := preload("res://client/world/geometry.gd")
const Scene := preload("res://client/world/scenery.gd")
const Props := preload("res://client/world/crash_props.gd")
const STEP := 1. / 60.
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Circuit.new()
	root.add_child(world)
	var expected := {"tide": "RightTurn", "grove": "Spruces", "sakura": "PinkBlossoms", "pasar": "Kiosk0"}
	for id: String in expected:
		var track := Data.route(id)
		world.build(track, 2)
		var props := world.props
		var prop := _find(props, expected[id])
		_check(prop != null, "Missing breakable on " + id)
		if prop:
			_hit(props, prop)
		if id == "tide":
			_swipe(world, track)
	world.free()
	_custom()
	if not _failed:
		print("Breakable signs, trees, stalls, shoulder contacts and bounded fragment pools passed")
	quit(1 if _failed else 0)


func _find(props: Props, key: String) -> Props.Prop:
	for cell: Array in props._cells.values():
		for prop: Props.Prop in cell:
			if prop.node and prop.node.name == key:
				return prop
	return null


func _hit(props: Props, prop: Props.Prop) -> void:
	_check(prop.batch.resource_local_to_scene, "A hit could damage a different race")
	var preview := props.preview_fragments(Vector3.ZERO)
	_check(preview and preview.visible and props._moving.is_empty() and prop.age < 0.,
		"Loading preview registered a collision")
	if preview:
		preview.hide()
	var cap := props.limit
	props.limit = 0
	_check(props.preview_fragments(Vector3.ZERO) == null, "Disabled particles still drew a preview")
	props.limit = cap
	props.knock(prop.rest.origin, Vector3.RIGHT * 17.)
	_check(prop.shattered and prop.pieces and prop.pieces.visible, "No burst at contact")
	_check(prop.pieces == preview, "Preview did not release the pooled burst")
	if not prop.pieces:
		return
	var burst := prop.pieces
	var used := burst._pattern.used
	_check(used.size() >= 2 and used.size() <= 6, "Fracture piece count")
	var shard := burst._bodies[used[0]]
	var start := shard.center
	var velocity := shard.linear
	var pose := shard.basis
	props.step(.1)
	var predicted := start + velocity * .1 + Vector3.DOWN * .098
	_check(predicted.distance_to(shard.center) < .001 and pose != shard.basis, "Ballistic translation and spin")
	var previous := burst._rows.duplicate()
	props.knock(prop.rest.origin, Vector3.RIGHT * 13.)
	_check(prop.pieces == burst and burst._rows == previous, "Duplicate contact relaunched a prop")
	for i in 100:
		props.step(STEP)
	_check(not burst.visible and not prop.shattered and prop.age < 0., "Failed to restore scenery")
	props.low_gravity = true
	props.knock(prop.rest.origin, Vector3.RIGHT * 17.)
	props.step(.1)
	_check(prop.pieces == burst and shard.center.y > predicted.y + .035, "Low gravity or emitter reuse")
	props.reset()
	_check(not burst.visible and props._moving.is_empty(), "Fragments survived a cut")


func _swipe(world: Circuit, track: Dictionary) -> void:
	var props := world.props
	var mark := _find(props, "VergeMarkers")
	_check(mark != null, "No verge markers")
	if not mark:
		return
	var fleet := load("res://client/driving/fleet.gd").new() as Node3D
	root.add_child(fleet)
	var players: Array[Dictionary] = [{"id": 1, "car": "brio", "paint": 1}]
	fleet.setup(track, players, world)
	var driver := Drive.grid(track.path, 1, track)
	var shoulder := mark.rest.origin - mark.rest.basis.z * .63
	driver.x = shoulder.x
	driver.y = shoulder.y
	driver.z = shoulder.z
	driver.vx = 3.
	fleet.move_car(driver, STEP)
	_check(not mark.shattered, "A crawl broke a marker")
	driver.vx = 21.
	fleet.move_car(driver, STEP)
	_check(mark.shattered and driver.vx == 21. and driver.fall == 0., "Hard swipe blocked or missed")
	fleet.cut()
	_check(not mark.shattered and props._moving.is_empty(), "Scenery damage survived replay seek")
	fleet.free()


func _custom() -> void:
	var view := Node3D.new()
	root.add_child(view)
	var scene := Scene.new(view, Path.new(Data.route("tide")))
	var crate := Geometry.new()
	crate.box(Vector3.UP, Vector3(2., 2., 2.), Color.GOLD)
	var node := scene.model(&"WorkshopCrates", crate, true)
	scene.breakable(&"WorkshopCrates")
	for i in 12:
		scene.place(&"WorkshopCrates", Vector3.ZERO)
	scene.thin_on_low([&"WorkshopCrates"])
	scene.finish()
	var props := Props.new(scene.sparse, view)
	_check(props._cells[Vector2i.ZERO].size() == 12, "Sparse custom prop registered twice")
	_check(props._patterns[node.multimesh.mesh].mesh.get_surface_count() == 1, "Invalid single-solid split mesh")
	view.get_node("SmallDetails").hide()
	props.knock(Vector3.ZERO, Vector3.RIGHT)
	_check(props._moving.is_empty(), "Hidden details spawned debris")
	view.get_node("SmallDetails").show()
	var count := view.get_child_count()
	for tier in [[32, 8], [15, 4], [5, 2], [0, 0]]:
		props.limit = tier[0]
		props.knock(Vector3.ZERO, Vector3.LEFT * 17.)
		var active := 0
		for item in props._pool:
			active += int(item.visible)
		_check(active == tier[1] and props._moving.size() <= tier[0], "Quality budget")
		_check(view.get_child_count() == count and props._patterns.size() == 1, "Unbounded debris allocations")
		props.reset()
	node.multimesh.visible_instance_count = 1
	props.limit = 32
	props.knock(Vector3.ZERO, Vector3.BACK * 12.)
	_check(props._moving.size() == 1, "Knocked hidden instances")
	props.limit = 0
	props.step(STEP)
	_check(props._moving.is_empty(), "Quality change retained debris")
	view.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
