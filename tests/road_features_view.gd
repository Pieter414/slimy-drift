extends SceneTree
## Moving art follows the same collision positions in either direction, on
## cold launch and after rewinding. Time trials always see a solid bridge.

const Circuit := preload("res://client/world/circuit.gd")
const Hazards := preload("res://client/world/hazards.gd")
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
		var no_jumps: Array[Dictionary] = []
		map.layout(Rect2(0, 0, 192, 192), track.path, no_jumps, track.shortcuts)
		await process_frame
		hazards.free()
		total += 1
	_check(total >= 12, "exercise both directions of six moving courses")
	var plan := Plan.new()
	plan.pins[2][3] = 0 # The editor need not include a jump.
	var circuit := Circuit.new()
	root.add_child(circuit)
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
