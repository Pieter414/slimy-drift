extends SceneTree
## Moving art follows the same collision positions in either direction, on
## cold launch and after rewinding. Time trials always see a solid bridge.

const Circuit := preload("res://client/world/circuit.gd")
const Hazards := preload("res://client/world/hazards.gd")
const Orbit := preload("res://client/world/orbit.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Surface := preload("res://client/driving/surface.gd")
const Patches := preload("res://client/world/surface_effects.gd")
const Rules := preload("res://client/game/rules.gd")
const Road := preload("res://client/driving/road_features.gd")
const Data := preload("res://client/game/catalog.gd")
const Plan := preload("res://client/game/blueprint.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Map := preload("res://client/ui/minimap.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(test: bool, note: String) -> void:
	if not test:
		push_error("Circuit rendering: " + note)
		_failed = true


func _run() -> void:
	var map := Map.new()
	root.add_child(map)
	_materials()
	var total := 0
	for track: Dictionary in Data.tracks.values() + Data.reversed.values():
		if not track.has("hazards"):
			continue
		var hazards := Hazards.new()
		hazards.build(track)
		root.add_child(hazards)
		_check(hazards.get_child_count() == track.hazards.size(), track.id)
		for n in track.hazards.size():
			_exercise(hazards, track.hazards[n], n)
		if track.id == "orbit":
			for tick in [0, 360, 720, 500, 100]:
				hazards.tick(tick, true)
				_check(hazards._light.visible == (tick % 720 >= 360), "station pulse at %d" % tick)
				_check(hazards._normal.visible != hazards._light.visible, "one gravity indicator")
			for tick in [0, 318, 360, 686, 720]:
				hazards.tick(tick, true, true)
				_check(hazards._light.visible and not hazards._normal.visible, "permanent low gravity")
			hazards.tick(360, false, true)
			_check(not hazards._light.visible and not hazards._normal.visible, "no pulse in time trial")
		elif track.id == "airport":
			hazards.tick(500, true)
			var overflight := hazards._jet.global_position
			hazards.tick(820, true)
			_check(hazards._jet.global_position != overflight, "aircraft moving")
			hazards.tick(500, true)
			_check(hazards._jet.global_position.is_equal_approx(overflight), "aircraft replay seek")
		var no_jumps: Array[Dictionary] = []
		map.layout(Rect2(0, 0, 192, 192), track.path, no_jumps, track.shortcuts)
		await process_frame
		hazards.free()
		total += 1
	_check(total >= 32, "exercise both directions of all sixteen moving courses")
	var plan := Plan.new()
	plan.pins[2][3] = 0 # The editor need not include a jump.
	var circuit := Circuit.new()
	root.add_child(circuit)
	for id: String in Data.tracks.keys() + [Plan.new().code(), plan.code()]:
		_check_pair(id)
	# One room may contain drivers heading in opposite directions. The
	# camera should light the correct gate even after a spectator switch.
	circuit.build(Data.two_way("port", true), 2)
	circuit.set_next_gate(2)
	_check(circuit._view.rings.get_shader_parameter("next_gate") == 6, "reverse gate")
	circuit.set_next_gate(2, true)
	_check(circuit._view.rings.get_shader_parameter("next_gate") == 2, "opposing gate")
	circuit.set_next_gate(-1, true)
	_check(circuit._view.rings.get_shader_parameter("next_gate") == -1, "hidden gate")
	for theme_index in Plan.THEMES.size():
		plan.theme = theme_index
		var track := Data.route(plan.code(), theme_index == 1)
		if track.is_empty():
			_check(false, "unusable editor sample")
			continue
		circuit.build(track, 2)
		circuit.tick(760, true)
		_check(circuit.get_node("Scenery").has_runtime_handles(), "custom handles")
		_check(circuit.get_node("Scenery/StartGantry").position.y == track.heights[0], "custom start height")
		_check(Vistas.shots(track.id, track.reverse, track).size() == 3, "custom flights")
		var card := load("res://client/ui/flight_card.gd").new() as Control
		root.add_child(card)
		card.setup(circuit, track, 2, false)
		card.travel(-6800)
		await process_frame
		card.free()
		circuit.get_node("Drone").free()
	map.free()
	circuit.free()
	if not _failed:
		print("Moving decks, crossing positions, replays, shortcuts and editor flights passed")
	quit(1 if _failed else 0)


func _materials() -> void:
	var track: Dictionary = Data.tracks.banjir
	var patches := Patches.new()
	root.add_child(patches)
	patches.build(track, 0)
	var i: int = track.patches.find(1) + 2
	var near := {"segment": i, "offset": 0., "t": .3}
	_check(patches.sample(near) == Surface.DRY, "archived time trial stays dry")
	patches.tick(600, true)
	_check(patches.sample(near) == Surface.WATER, "rival activates water")
	_check(patches.displace(near, Surface.WATER, .71, 20.) >
		patches.displace(near, Surface.WATER, 1.31, 20.), "lighter car floats higher")
	near.offset = track.half_width + .5
	_check(patches.sample(near) == Surface.DRY, "shoulder stays dry")
	near.offset = 0.
	near.shortcut = true
	_check(patches.sample(near) == Surface.DRY, "shortcut stays dry")
	patches.free()
	patches = Patches.new()
	root.add_child(patches)
	patches.build(track, Rules.SURFACES)
	for kind in [Surface.WATER, Surface.MUD, Surface.SAND]:
		_check(patches._pools.has(kind), "cycle all selected surfaces")
		for step in 128:
			var pose := Transform3D(Basis.IDENTITY, Vector3.LEFT * step)
			patches.trail(1, 1, kind, pose, 18., .016)
		var field: MultiMesh = patches._marks[kind].mesh
		_check(field.visible_instance_count == Patches.CAPACITY, "bounded patch tracks")
		patches.tick(620, false)
		patches.tick(300, false)
		_check(field.visible_instance_count == 0, "replay seek cleared tracks")
	patches.free()
	var scene := Circuit.new()
	root.add_child(scene)
	scene.build(Data.tracks.stomach, 1)
	_check(Data.tracks.stomach.tunnels.has(1), "organic tunnels")
	scene.tick(37, true)
	var shape: MeshInstance3D = scene.get_node("Scenery/Gulp")
	var mouth_pose := shape.transform
	scene.tick(85, true)
	_check(not shape.transform.is_equal_approx(mouth_pose), "moving mouth")
	scene.tick(37, false)
	_check(shape.transform.is_equal_approx(mouth_pose), "course motion follows replay seeks")
	scene.free()


func _check_pair(id: String) -> void:
	var f := Data.two_way(id)
	var r := Data.two_way(id, true)
	var n: int = f.path.size()
	_check(f.two_way and r.two_way and not f.reverse and r.reverse, id + " views")
	_check(n == r.path.size() and n == Data.route(id).path.size(), id + " road length")
	_check(not Data.route(id).has("two_way"), id + " original unchanged")
	for i in n:
		_check(f.points[i] == r.points[-i], id + " opposing points")
		_check(f.patches[i] == r.patches[-i - 1], id + " opposing surfaces")
		if f.tunnels.size():
			_check(f.tunnels[i] == r.tunnels[-i - 1], id + " opposing canopy")
		_check(is_zero_approx(f.road_accel[i] + r.road_accel[-i - 1]), id + " grade")
	for j in f.ramps.size():
		_check(n - f.ramps[j] == r.landings[-j - 1], id + " far bank")
		_check(n - f.landings[j] == r.ramps[-j - 1], id + " opposing lip")
		_check(f.heights[f.ramps[j]] == f.heights[f.landings[j]], id + " equal crest")
	if not f.has("hazards"):
		return
	var first := Hazards.new()
	var second := Hazards.new()
	first.build(f)
	second.build(r)
	root.add_child(first)
	root.add_child(second)
	first.tick(500, true)
	second.tick(500, true)
	if id == "orbit":
		var marks := Orbit.indicators(Path.new(Data.route(id)), true).mesh()
		var expected := marks.surface_get_array_len(0) * 2
		for pair in [first, second]:
			_check(pair._light.mesh.surface_get_array_len(0) == expected, "arrows on both approaches")
	for j in f.hazards.size():
		var a: Dictionary = first._items[j]
		var b: Dictionary = second._items[-j - 1]
		_check(a.spec.kind == b.spec.kind and b.spec.mirrored, id + " mirrored hit")
		_check(a.frame.transform.is_equal_approx(b.frame.transform), id + " crossing axis")
		_check(a.bodies[0].global_transform.is_equal_approx(b.bodies[0].global_transform),
			id + " same obstacle transform")
	first.free()
	second.free()


func _exercise(hazards: Hazards, spec: Dictionary, n: int) -> void:
	var frame := hazards.get_child(n) as Node3D
	var deck: bool = spec.kind in ["bridge", "crumble"]
	for t: float in [.5, .01, .9, .34, .62, .8, .5]:
		var elapsed := posmod(roundi(t * spec.period) - int(spec.phase), int(spec.period))
		hazards.tick(elapsed, true)
		var clock := Road.clock(spec, elapsed)
		if deck:
			_check((frame.get_node("Kicker").rotation.x > .1) == (clock >= .28 and clock < .72), spec.kind + " kicker")
			var leaf := frame.get_node("Deck0") as Node3D
			var moved := leaf.rotation.x < 0. or leaf.position.y < 0.
			_check(moved == (clock >= .35 and clock < .65), spec.kind + " opening")
			continue
		var body: MeshInstance3D = frame.get_node({"rock": "Roller", "rotor": "Spinner"}.get(spec.kind, "Carriage0"))
		_check(frame.visible and is_equal_approx(body.position.x, Road.center(spec.kind, clock)), spec.kind)
	hazards.tick(2400, false)
	if deck:
		_check(frame.get_node("Deck0").position.y == 0 and frame.get_node("Deck0").rotation.x == 0, "time trial deck")
		_check(frame.get_node("Kicker").rotation.x == 0 and not frame.get_node("Warning").visible, "time trial approach")
	else:
		_check(not frame.visible, "no obstacles during a time trial")
