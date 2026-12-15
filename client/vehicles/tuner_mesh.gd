extends "res://client/vehicles/sport_mesh.gd"
## The new road cars share a lofted shell, with individually cut aero kits,
## glazing and lighting. Keep the rear silhouettes easy to recognise at speed.

const RALLY_BLUE := Color("#1278b2")
const RALLY_RED := Color("#ff4942")
const BROWN := Color("#9c4938")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	cabin()
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	match d.id:
		"rsr":
			_rally()
		"bull":
			_wedge()
		"soup":
			_drifter()
		"brick":
			_wagon()
	return build()


func _rally() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.399, .43, .189, .471, 3)
	_deck_stripe(-.151, .141, RALLY_BLUE)
	_deck_stripe(-.024, .077, RALLY_RED)
	_deck_stripe(.151, .141, RALLY_BLUE)
	# Auxiliary lights grouped on a tubular steel bar above the sump guard.
	box(Vector3(0, .274, front - .101), Vector3(1.117, .076, .23), METAL)
	box(Vector3(0, .497, front - .179), Vector3(1.177, .072, .076), TRIM)
	box(Vector3(0, .693, rear + .04), Vector3(1.626, .238, .102), BLACK)
	box(Vector3(0, .69, rear + .1), Vector3(1.413, .048, .017), TAIL)
	_plate(Vector3(0, .472, rear + .066))
	_wing(1.914, 1.147, .864, .227)
	for s: float in [-1., 1.]:
		oval(Vector3(s * .649, .774, -1.783), Vector3(.219, .197, .223), PAINT)
		_lamp(Vector3(s * .648, .779, -1.956), .193, LAMP, BLACK)
		_lamp(Vector3(s * .579, .538, front - .024), .086, AMBER)
		for i in 2:
			_lamp(Vector3(s * (.141 + .279 * i), .647, front - .172), .134, AMBER if i else LAMP)
		box(Vector3(s * .677, .701, rear + .089), Vector3(.287, .127, .039), TAIL)
		_exhaust(Vector3(s * .493, .337, rear + .037))
		# Mud flaps, diagonal stripes and a raised rear wing.
		for axle: float in [d.wheel_z.x, d.wheel_z.y]:
			var p := Vector3(s * .89, .242, axle + .434)
			box(p, Vector3(.266, .361, .037), RALLY_RED, Basis(Vector3.RIGHT, .09))
			box(p + Vector3(0, -.11, .026), Vector3(.185, .034, .019), PALE)
		joint = door_joint(s)
		for i in 3:
			var a := Vector3(s * (.891 + i * .005), .288, -.598 + i * .232)
			var b := a + Vector3(s * .018, .566, .42)
			beam(a, b, .019, .154 if i != 1 else .088, RALLY_RED if i == 1 else RALLY_BLUE)
		joint = Joint.FIXED
		box(Vector3(s * .844, 1.112, 1.909), Vector3(.061, .253, .292), RALLY_BLUE)
	# Rear rack with a full-size spare tyre and a pair of bright straps.
	var center := Vector3(0, 1.417, 1.04)
	var rack := Basis(Vector3.RIGHT, .409)
	box(center - rack.y * .104, Vector3(1.214, .079, .841), BLACK, rack)
	oval(center, Vector3(.426, .146, .426), TRIM, 14, 5, rack)
	oval(center + rack.y * .089, Vector3(.298, .087, .298), METAL, 12, 4, rack)
	for s: float in [-1., 1.]:
		var line := center + rack.x * .142 * s
		var top := line + rack.y * .181
		box(top, Vector3(.073, .027, .871), RALLY_RED, rack)
		for end: float in [-.423, .423]:
			box(line + rack.z * end + rack.y * .039, Vector3(.072, .318, .041), RALLY_RED, rack)


func _wedge() -> void:
	var z := d.nose
	var tail := d.tail
	_intake(.167, .397, .156, .201, 2)
	_diffuser(1.692, 7)
	box(Vector3(0, .143, z - .098), Vector3(1.57, .056, .157), TRIM)
	box(Vector3(0, .592, tail + .055), Vector3(1.757, .459, .142), BLACK)
	box(Vector3(0, .816, tail + .083), Vector3(1.762, .076, .092), TRIM)
	_plate(Vector3(0, .611, tail + .145))
	for s: float in [-1., 1.]:
		var out := Vector3.RIGHT * s
		# Arrow-shaped LED strips that turn back over the fender.
		var tip := Vector3(s * .335, .476, z - .034)
		var peak := Vector3(s * .805, .676, -1.807)
		var edge := Vector3(s * .825, .502, -2.188)
		face([tip, peak, edge], Vector3(0, 1, -1), BLACK)
		var split := tip.lerp(peak, .535) + Vector3.UP * .017
		for pt: Vector3 in [tip, peak, edge]:
			beam(split, pt + Vector3.UP * .017, .031, .036, LAMP)
		var lip := Vector3(s * .767, .173, z - .061)
		face([tip, lip, edge], Vector3.FORWARD, BLACK)
		var mouth := Vector3(s * .717, .351, z - .076)
		face([tip, lip, mouth], Vector3.FORWARD, BLACK)
		face([tip, mouth, edge], Vector3.FORWARD, BLACK)
		face([mouth, lip, edge], Vector3.FORWARD, BLACK)
		beam(lip, edge, .068, .057, PAINT)
		beam(tip, lip, .048, .091, TRIM)
		# Blade beneath a deep triangular vent.
		var a := Vector3(s * .918, .26, -.57)
		var b := Vector3(s * 1.014, .793, .834)
		var c := Vector3(s * .976, .325, .778)
		face([a, b, c], out, BLACK)
		beam(a, b, .064, .082, TRIM)
		beam(a, c + out * .013, .062, .072, PAINT)
		beam(Vector3(s * .937, .137, -.84), Vector3(s * .985, .165, .821), .149, .067, BLACK)
		var light := Vector3(s * .834, .716, tail + .144)
		var stem := light - out * .311
		beam(light, stem, .037, .049, TAIL)
		for rise: float in [-.088, .074]:
			beam(stem, stem - out * .167 + Vector3.UP * rise, .038, .049, TAIL)
		for i in 2:
			_exhaust(Vector3(s * (.486 + .227 * i), .445, tail + .111), 1.16)
		beam(Vector3(s * .482, 1.225, .372), Vector3(s * .869, .98, 1.858), .112, .115, PAINT)
		box(Vector3(s * .814, .971, 2.024), Vector3(.127, .152, .357), BLACK)
	# A shadowed louver bank sweeps down the centre of the engine cover.
	for i in 6:
		var p := Vector3(0, 1.203 - .041 * i, .656 + .243 * i)
		box(p, Vector3(1.084 + .091 * i, .045, .175), TRIM, Basis(Vector3.RIGHT, .225))
	box(Vector3(0, 1.071, 2.012), Vector3(1.903, .055, .239), BLACK, Basis(Vector3.RIGHT, -.148))


func _drifter() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.172, .529, .295, .444, 5)
	_hood_vents()
	box(Vector3(0, .144, front - .112), Vector3(1.615, .066, .147), TRIM)
	box(Vector3(0, .687, rear + .047), Vector3(1.655, .284, .124), TRIM)
	_plate(Vector3(0, .544, rear + .122))
	_exhaust(Vector3(.596, .257, rear + .133), 1.47)
	for s: float in [-1., 1.]:
		var tilt := Basis(Vector3.UP, -.493 * s) * Basis(Vector3.BACK, .206 * s)
		var lens := Vector3(s * .581, .575, front + .023)
		oval(lens, Vector3(.342, .144, .102), BLACK, 10, 5, tilt)
		for i in 3:
			var spot := lens + tilt * Vector3((i - 1) * .163 * s, 0., -.078)
			_lamp(spot, .094 - i * .012, AMBER if i == 2 else LAMP)
		for i in 2:
			_lamp(Vector3(s * (.408 + i * .269), .703, rear + .109), .129, TAIL, BLACK)
		# Wide body flares and an arching spoiler with body-colour posts.
		box(Vector3(s * .924, .194, 0), Vector3(.161, .136, 1.571), PAINT)
		box(Vector3(s * .936, .133, 0), Vector3(.169, .054, 1.621), BLACK)
		var foot := Vector3(s * .721, .936, 1.81)
		var crest := Vector3(s * .66, 1.371, 2.004)
		beam(foot, crest, .124, .236, PAINT)
		beam(crest, Vector3(0, 1.41, 2.037), .093, .216, PAINT)
		beam(crest + Vector3.BACK * .108, Vector3(0, 1.414, 2.148), .033, .036, TRIM)
		for i in 3:
			var fin := Vector3(s * .927, .41, .607 + i * .06)
			beam(fin, fin + Vector3(s * .033, .235, .082), .029, .045, TRIM)
	box(Vector3(0, 1.408, 2.149), Vector3(.513, .043, .021), TAIL)


func _wagon() -> void:
	var front := d.nose
	var rear := d.tail
	box(Vector3(0, .684, front - .056), Vector3(.782, .402, .091), METAL)
	box(Vector3(0, .684, front - .103), Vector3(.715, .353, .066), BLACK)
	for i in 10:
		box(Vector3(-.306 + .068*i, .684, front - .134), Vector3(.013, .351, .017), EDGE)
	beam(Vector3(-.303, .53, front - .15), Vector3(.303, .833, front - .15), .025, .051, METAL)
	box(Vector3(0, .684, front - .16), Vector3(.174, .134, .036), RALLY_BLUE)
	_plate(Vector3(0, .65, rear + .066))
	box(Vector3(0, 1.02, rear + .009), Vector3(1.577, .061, .098), EDGE)
	_exhaust(Vector3(-.617, .232, rear + .093), .818)
	for s: float in [-1., 1.]:
		var out := Vector3.RIGHT * s
		var light := Vector3(.613 * s, .672, front - .05)
		box(light, Vector3(.403, .313, .135), TRIM)
		box(light + Vector3.FORWARD * .069, Vector3(.361, .261, .046), LAMP)
		box(light + out * .19 + Vector3.FORWARD * .04, Vector3(.083, .292, .11), AMBER)
		# Vertical segmented tail lights wrap around the boot.
		var cluster := Vector3(s * .801, .773, rear + .063)
		box(cluster, Vector3(.202, .619, .137), BLACK)
		for i in 4:
			var pos := cluster + Vector3(0, .142 * i - .213, .071)
			box(pos, Vector3(.178, .121, .052), [TAIL, LAMP, AMBER, TAIL][i])
		joint = door_joint(s)
		box(Vector3(s * .943, .598, -.129), Vector3(.069, .101, 1.354), TRIM)
		joint = Joint.FIXED
		box(Vector3(s * .943, .598, .72), Vector3(.069, .101, .323), TRIM)
		_handle(s, .871, 1.073)
		box(Vector3(s * .608, 1.754, .697), Vector3(.053, .064, 2.097), METAL)
		for z: float in [-.226, .764, 1.661]:
			box(Vector3(s * .608, 1.693, z), Vector3(.097, .124, .114), TRIM)
	# Two mismatched travel cases secured behind the passenger.
	for z: float in [.842, 1.547]:
		box(Vector3(0., 1.773, z), Vector3(1.31, .062, .063), TRIM)
	for i in 2:
		var p := Vector3(-.253 + .565*i, 1.901 - .028*i, 1.19)
		var size := Vector3(.623 - i * .183, .21 - i * .056, .916 - i * .064)
		box(p, size, BROWN if i else Color("#fa9f54"))
		box(p + Vector3.BACK * size.z * .515, Vector3(.16, .049, .051), BLACK)
	for z: float in [.914, 1.428]:
		box(Vector3(-.251, 2.013, z), Vector3(.642, .026, .065), PALE)
		box(Vector3(.312, 1.959, z), Vector3(.467, .026, .065), PALE)
		beam(Vector3(.04, 2.012, z), Vector3(.119, 1.959, z), .065, .024, PALE)
		for s: float in [-1., 1.]:
			var top := Vector3(.553 * s, 2.01 if s < 0 else 1.959, z)
			beam(top, Vector3(.565 * s, 1.75, z), .065, .024, PALE)
