extends SceneTree

const Plan := preload("res://client/game/blueprint.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Race := preload("res://client/driving/local_race.gd")
const Pilot := preload("res://client/driving/pilot.gd")
const CODE := "SD6030404040404040447220e6122126e30586e581458620f455a0c02"
const RIDGE := "SD6050604040404040447220e5a13126e30586e581458620f455a0c2a"
const SUMS := [
	"7328ccb887d3dc0363355a91d8f81dc97188bad67ac12ba257614bc1adbe5af1",
	"ccd843ff4bce7ba05a0cc46f92e14a5442099f4b14e4f9f68a77ddeded362ad6",
]
var failures := 0


func _initialize() -> void:
	create_timer(50.).timeout.connect(func(): quit(1))
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("Workshop failed: " + label)


func _jump(route: Dictionary, road: Dictionary, car: Dictionary) -> void:
	var lip := int(route.ramps[0])
	var bank := int(route.landings[0])
	var start := int(route.ramp_starts[0])
	var path: PackedVector2Array = route.path
	check(path == road.path, "jump preserves the racing line")
	check(route.heights.slice(0, start + 1) == road.heights.slice(0, start + 1)
		and route.heights.slice(bank) == road.heights.slice(bank), "unchanged neighboring roads")
	check(is_equal_approx(route.heights[lip] - route.heights[bank], 4.696), "lip above far bank")
	var tangent := (path[lip + 1] - path[lip]).normalized()
	var span := path[lip].distance_to(path[bank])
	var target := Drive.jump_kmh(Drive.ramp_target(span), car.mass)
	var state := Drive.spawn(path[lip] - tangent * 0.1, atan2(-tangent.x, -tangent.y))
	state.y = route.heights[lip]
	state.vx = tangent.x * target / 3.6
	state.vz = tangent.y * target / 3.6
	for tick in 120:
		Drive.step(state, car, 1.0, 0.0, false, Race.STEP)
		var near := Drive.nearest(state, path)
		Drive.surface(state, route, near, Race.STEP)
		if state.air == 0.0 or state.fall > 0.0:
			break
	check(state.air == 0.0 and Drive.nearest(state, path).segment >= bank,
		"%s lip %d at HUD speed %d km/h" % [route.name, lip, target])


func _run() -> void:
	var plan := Plan.new()
	check(plan.code() == CODE and plan.read(CODE), "round trip")
	for value in [null, 3, [], {}, "SD6", CODE.to_upper(), CODE.substr(1), CODE + "0", "SD6" + "a".repeat(8192)]:
		check(not Data.valid_route(value), "malformed code")
	var invalid := Plan.new()
	invalid.pins[0] = invalid.pins[1]
	check(not Data.valid_route(invalid.code()), "overlap")
	var tight := Plan.new()
	tight.pins[0][2] = -72
	for i in Plan.WIDTHS.size():
		tight.width = i
		check(Data.valid_route(tight.code()) == (i == 0), "inside edge clearance at width %d" % i)
	var hill := []
	for i in 11:
		hill.append([2.5 * i, 12.0 + 0.2 * i, 0.0])
	var original := hill.duplicate(true)
	check(not Plan._raise_ramp(hill, 6, 10) and hill == original, "steep candidate leaves road intact")
	for id in [CODE, RIDGE]:
		var jumps := Plan.new()
		check(jumps.read(id), "jump plan")
		for reverse in [false, true]:
			jumps.pins[2][3] = 0
			var road := Data.route(jumps.code(), reverse)
			for gap in [1, 2]:
				jumps.pins[2][3] = gap
				var course := Data.route(jumps.code(), reverse)
				check(not course.is_empty(), "jump compiles in both directions")
				if not course.is_empty():
					_jump(course, road, Data.cars.bus)
					_jump(course, road, Data.cars.grt)
	for reverse in [false, true]:
		var route := Data.route(CODE, reverse)
		var raw := ""
		for p in route.points:
			raw += "%d,%d,%d;" % [roundi(p[0] * 1000), roundi(p[1] * 1000), roundi(p[2] * 1000)]
		check(raw.sha256_text() == SUMS[int(reverse)], "server parity to a millimetre")
		var race := Race.new(route, 1, {"id": 1, "name": "Host", "paint": 1, "car": "grt"}, 0, 1)
		var pilot := Pilot.new(1, 1, route)
		for i in Race.COUNTDOWN + 60 * Race.LAP_SECONDS:
			var axes := Vector2.ZERO
			if race.frame.phase == "racing":
				axes = pilot.input_for(race.cars[0], Data.cars.grt, Race.STEP)
			race.step(axes, false)
			if race.frame.phase == "results":
				break
		check(race.cars[0].finish_ms > 0, "drive a full lap")
	var screen: Control = load("res://client/ui/workshop.gd").new()
	root.add_child(screen)
	await process_frame
	screen._show_tab(2)
	check(screen._publish.disabled and screen._copy.disabled, "draft cannot be shared")
	screen._test_drive()
	screen.finish(CODE, -1)
	check(screen._publish.disabled, "DNF is not a valid lap")
	screen.finish(CODE, 46000)
	screen._save_code()
	check(CODE in root.get_node("Profile").circuits and not screen._copy.disabled, "publish after lap")
	screen._show_tab(0)
	screen._step("x", 1)
	check(not screen._verified(), "edit invalidates lap")
	screen._revert()
	check(screen._verified(), "undo")
	screen._show_tab(2)
	screen._erase_slot()
	screen._import.text = CODE
	screen._read_code()
	check(CODE in root.get_node("Profile").circuits, "import a shared code")
	screen.queue_free()
	await process_frame
	if failures == 0:
		print("Workshop geometry, driving, verification, editing and code sharing passed")
	quit(int(failures != 0))
