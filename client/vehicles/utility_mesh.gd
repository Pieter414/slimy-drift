extends "res://client/vehicles/car_mesh.gd"
## Compact and working vehicles. Parts tagged 8 pivot about the Z axis
## inside the vehicle shader, keeping the entire chassis in one draw call.

const HAZARD := Color("#ff9139")
const CABLE := Color(.12, .16, .23, 8.)
const HOOK := Color(1., .62, .146, 8.)
const BRASS := Color(1., .843, .354, 8.)
const WOOD := Color("#c17142")
const NAVY := Color("#103960")
const CORAL := Color("#ff5539")
const SEA := Color("#25ded4")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	if d.id == "skiff":
		_runabout()
	else:
		cabin()
		if d.id == "pip":
			_city()
		else:
			_rescue()
	return build()


func _city() -> void:
	var front := d.nose
	var rear := d.tail
	_bumper(d.sections[0].y, front, -1.)
	_bumper(d.sections[-1].y, rear, 1.)
	# Stacked chrome slats tucked behind the rally lamps.
	box(Vector3(0, .594, front - .03), Vector3(.743, .358, .092), METAL)
	box(Vector3(0, .594, front - .08), Vector3(.69, .312, .022), BLACK)
	for i in 5:
		box(Vector3(0, .479 + i * .058, front - .093), Vector3(.656, .019, .021), METAL)
	for z: float in [front - .085, rear + .085]:
		box(Vector3(0, .312, z), Vector3(1.4, .112, .122), METAL)
		box(Vector3(0, .311, z * 1.032), Vector3(1.398, .036, .042), BLACK)
	box(Vector3(0, .989, 1.361), Vector3(1.359, .058, .116), PAINT)
	_plate(Vector3(0, .524, rear + .048))
	box(Vector3(0, .751, rear + .036), Vector3(.364, .061, .094), METAL)
	for s: float in [-1., 1.]:
		var p := Vector3(s * .538, .677, front - .009)
		oval(p + Vector3.BACK * .182, Vector3(.203, .242, .271), PAINT, 12, 6)
		_lamp(p + Vector3.FORWARD * .052, .177, LAMP)
		# Chrome quarter bumpers and yellow rally spots.
		_lamp(Vector3(s * .243, .443, front - .184), .124, AMBER)
		_lamp(Vector3(s * .567, .425, front - .051), .054, AMBER)
		for z: float in [front - .118, rear + .118]:
			box(Vector3(s * .462, .357, z), Vector3(.084, .196, .117), TRIM)
		box(Vector3(s * .548, .642, rear + .034), Vector3(.159, .327, .095), METAL)
		box(Vector3(s * .548, .588, rear + .081), Vector3(.126, .171, .035), TAIL)
		box(Vector3(s * .548, .744, rear + .081), Vector3(.126, .086, .035), AMBER)
		for i in range(1, d.sections.size()):
			var a := d.sections[i - 1]
			var b := d.sections[i]
			beam(Vector3(s * a.y, a.z - .144, a.x), Vector3(s * b.y, b.z - .144, b.x),
				.032, .029, METAL)
		beam(Vector3(s * .679, 1.515, -.71), Vector3(s * .68, 1.515, 1.147), .046, .033, METAL)
		var seam := Vector3(s * .788, .421, -.646)
		for i in 2:
			box(seam + Vector3.UP * (.259 * i), Vector3(.048, .04, .095), METAL)
	_exhaust(Vector3(-.313, .166, rear + .098), .689)


func _rescue() -> void:
	var front := d.nose
	var rear := d.tail
	# Squared-off forward-control cab with a stepped bumper and light bars.
	box(Vector3(0, .394, front - .072), Vector3(1.881, .239, .196), TRIM)
	box(Vector3(0, .396, front - .17), Vector3(.854, .149, .067), METAL)
	box(Vector3(0, .723, front - .046), Vector3(1.683, .334, .135), BLACK)
	for i in 3:
		box(Vector3(0, .632 + .087 * i, front - .111), Vector3(.862, .025, .039), EDGE)
	joint = Joint.HOOD
	box(Vector3(0, 1.011, front - .027), Vector3(.856, .118, .091), PAINT)
	box(Vector3(0, 1.011, front - .072), Vector3(.43, .04, .019), METAL)
	joint = Joint.FIXED
	box(Vector3(0, 1.896, -1.711), Vector3(1.635, .071, .236), TRIM)
	box(Vector3(0, 1.018, 1.051), Vector3(1.687, .086, 2.241), TRIM)
	for i in 7:
		box(Vector3((i - 3) * .225, 1.061, 1.116), Vector3(.076, .035, 2.039), EDGE)
	joint = Joint.BUMPER
	box(Vector3(0, .531, rear + .043), Vector3(1.835, .451, .123), TRIM)
	_plate(Vector3(0, .524, rear + .111))
	joint = Joint.FIXED
	for s: float in [-1., 1.]:
		var p := Vector3(s * .637, .749, front - .117)
		box(p, Vector3(.302, .146, .072), LAMP)
		box(p + Vector3(0, -.129, .016), Vector3(.306, .064, .071), AMBER)
		box(Vector3(s * .566, 1.978, -1.714), Vector3(.351, .108, .176), AMBER)
		box(Vector3(s * .91, 1.068, 1.074), Vector3(.137, .188, 2.262), PAINT)
		box(Vector3(s * .941, .731, .319), Vector3(.088, .593, 1.008), TRIM)
		box(Vector3(s * .989, .749, .314), Vector3(.041, .489, .916), METAL)
		for i in 4:
			box(Vector3(s * 1.011, .577 + i * .086, .319), Vector3(.022, .034, .874), EDGE)
		box(Vector3(s * 1.027, .923, .317), Vector3(.024, .079, .21), BLACK)
		# Chevron tape on the deck and tool boxes.
		for i in 7:
			var point := Vector3(s * .985, 1.004, .09 + .322 * i)
			beam(point, point + Vector3(0, .131, .164), .017, .117, HAZARD)
		joint = Joint.BUMPER
		box(Vector3(s * .583, .6, rear + .114), Vector3(.411, .15, .047), BLACK)
		for i in 3:
			_disc(Vector3(s * (.439 + .145 * i), .601, rear + .147), .066, 1., AMBER if i == 2 else TAIL)
		joint = Joint.FIXED
		var stop := Vector3(s * .846, 1.322, .011)
		beam(stop, Vector3(s * .84, 1.037, .291), .094, .074, TRIM)
		box(stop, Vector3(.101, .698, .119), EDGE)
	# Winch drum and two hydraulic supports.
	box(Vector3(0, 1.676, .011), Vector3(1.791, .081, .124), TRIM)
	box(Vector3(0, 1.751, .011), Vector3(1.287, .086, .091), AMBER)
	var pivot := Vector3(d.pivot.x, d.pivot.y, 2.436)
	var base := Vector3(d.pivot.x, 1.15, .339)
	box(base, Vector3(.756, .213, .684), HAZARD)
	beam(base, pivot, .247, .187, HAZARD)
	beam(base.lerp(pivot, .543), pivot, .168, .226, EDGE)
	beam(Vector3(.38, 1.062, .683), base.lerp(pivot, .66), .09, .094, METAL)
	beam(Vector3(.38, 1.064, 1.516), base.lerp(pivot, .32), .105, .101, TRIM)
	box(pivot, Vector3(.286, .207, .214), HAZARD)
	var drum := Vector3(-.436, 1.273, .55)
	oval(drum, Vector3(.328, .196, .218), TRIM, 10, 5)
	for s: float in [-1., 1.]:
		box(drum + Vector3(s * .259, -.014, 0), Vector3(.075, .409, .524), HAZARD)
	beam(drum, pivot, .046, .048, BLACK)
	_hook(pivot)


func _hook(pivot: Vector3) -> void:
	var end := pivot + Vector3.DOWN * .443
	beam(pivot, end, .047, .053, CABLE)
	box(end, Vector3(.152, .121, .126), HOOK)
	var center := end - Vector3.UP * .209
	var prev := end
	for i in range(9):
		var angle := PI * .5 - PI * 1.57 * i / 8.
		var point := center + Vector3(cos(angle), sin(angle), 0) * .108
		beam(prev, point, .059, .069, HOOK)
		prev = point


func _runabout() -> void:
	# Teak foredeck, cleats and navigation lights.
	joint = Joint.HOOD
	for i in range(-3, 4):
		var x := i * .124
		var z := -2.216 + absf(x) * .66
		for end: float in [-1.709, -1.142, -.933]:
			beam(Vector3(x, d.at(z).z + .018, z), Vector3(x, d.at(end).z + .018, end),
				.116, .031, WOOD)
			z = end
	box(Vector3(0, 1.061, -2.019), Vector3(.352, .059, .081), METAL)
	box(Vector3(0, 1.011, -2.019), Vector3(.113, .111, .074), TRIM)
	joint = Joint.FIXED
	box(Vector3(0, .832, .169), Vector3(1.511, .081, 2.081), NAVY)
	box(Vector3(0, .949, .186), Vector3(1.186, .123, .898), SEA)
	box(Vector3(0, 1.018, .719), Vector3(1.332, .277, .176), NAVY, Basis(Vector3.RIGHT, .19))
	box(Vector3(0, 1.096, .674), Vector3(1.247, .105, .212), PALE)
	joint = Joint.BUMPER
	box(Vector3(0, .845, 1.981), Vector3(1.737, .087, .069), NAVY)
	box(Vector3(0, .769, 1.981), Vector3(1.682, .064, .052), SEA)
	joint = Joint.FIXED
	box(Vector3(0, .981, -2.344), Vector3(.169, .114, .057), NAVY)
	_glass_end(d.cabin.x, d.cabin.y, .81, .811, Vector3.FORWARD)
	for s: float in [-1., 1.]:
		var top := Vector3(s * d.roof_width, d.roof_y, d.cabin.y)
		var back := Vector3(s * .842, .852, .139)
		var foot := Vector3(s * .811, .834, d.cabin.x)
		face([foot, top, back], Vector3.RIGHT * s, GLASS)
		beam(top, back, .058, .05, METAL)
		beam(back, Vector3(s * .83, .896, 1.873), .162, .086, PAINT)
		var marker := Vector3(s * .786, .971, -1.637)
		oval(marker, Vector3(.077, .057, .098), CORAL if s < 0 else SEA, 8, 4)
		_lamp(Vector3(s * .589, .652, -1.995), .133, LAMP)
		_lamp(Vector3(s * .621, .651, d.tail + .047), .109, TAIL)
		var mooring := Vector3(s * .819, 1.111, 1.781)
		beam(mooring, Vector3(s * .819, 1.057, .89), .041, .047, METAL)
		for point in [mooring, Vector3(s * .819, 1.057, .89)]:
			beam(point, point - Vector3.UP * .243, .052, .053, METAL)
		_buoy(Vector3(s * .569, .924, 1.46))
	# Outboard with a spinning three-blade propeller and a raised cowling.
	box(Vector3(0, .791, 2.086), Vector3(.239, .673, .322), TRIM)
	box(Vector3(0, 1.122, 2.074), Vector3(.475, .381, .478), NAVY)
	box(Vector3(0, 1.194, 2.078), Vector3(.487, .057, .492), CORAL)
	box(Vector3(0, 1.319, 2.079), Vector3(.431, .042, .381), PALE)
	var hub := Vector3(d.pivot.x, d.pivot.y, 2.272)
	oval(hub, Vector3(.077, .077, .116), TRIM, 8, 4)
	for i in 3:
		var axis := Basis(Vector3.BACK, TAU * i / 3.)
		oval(hub + axis.y * .144, Vector3(.065, .144, .04), BRASS, 7, 4,
			axis * Basis(Vector3.UP, .451))


func _buoy(center: Vector3) -> void:
	# Rescue floats lie on the deck. Alternate painted rope bands.
	for i in 16:
		var color := PALE if i % 4 == 0 else CORAL
		var a := Vector3(cos(TAU * i / 16.), 0, sin(TAU * i / 16.))
		var b := Vector3(cos(TAU * (i + 1) / 16.), 0, sin(TAU * (i + 1) / 16.))
		beam(center + a * .192, center + b * .192, .102, .103, color)
