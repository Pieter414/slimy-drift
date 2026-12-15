extends "res://client/vehicles/car_mesh.gd"
## Shortened commercial vehicles. The school shuttle and dessert van keep
## full-height cabins and bright rear markers within the miniature grid.

const CHERRY := Color("#fc3153")
const MILK := Color("#ffedcc")
const MINT := Color("#46edca")
const PEACH := Color("#ed9a45")
const BERRY := Color("#ff6bad")
const CLOVE := Color("#783b4a")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	if d.id == "bus":
		_school()
	else:
		cabin()
		_dessert()
	return build()


func _school() -> void:
	var front := d.nose
	var rear := d.tail
	# A tall, radiused roof cap over an uninterrupted band of windows.
	prism([
		Vector2(-.969, 1.772), Vector2(.969, 1.772), Vector2(.969, 1.941),
		Vector2(.846, 2.049), Vector2(.644, 2.082), Vector2(-.644, 2.082),
		Vector2(-.846, 2.049), Vector2(-.969, 1.941),
	], -1.457, 3.869, PAINT)
	box(Vector3(0, 1.446, .47), Vector3(1.886, .729, 3.839), PAINT)
	box(Vector3(0, 1.465, -1.463), Vector3(1.826, .619, .073), BLACK)
	box(Vector3(0, .708, front - .07), Vector3(.968, .613, .114), EDGE)
	box(Vector3(0, .721, front - .122), Vector3(.911, .546, .051), BLACK)
	for i in 7:
		box(Vector3(0, .489 + i * .078, front - .146), Vector3(.904, .031, .023), METAL)
	joint = Joint.BUMPER
	box(Vector3(0, .326, rear + .062), Vector3(1.953, .243, .135), TRIM)
	_plate(Vector3(0, .336, rear + .138))
	joint = Joint.FIXED
	box(Vector3(0, .355, front - .118), Vector3(1.927, .203, .116), BLACK)
	box(Vector3(0, .974, rear + .024), Vector3(.976, 1.415, .069), TRIM)
	box(Vector3(0, .958, rear + .059), Vector3(.896, 1.325, .061), PAINT)
	box(Vector3(0, .976, rear + .096), Vector3(.46, .057, .028), TRIM)
	for s: float in [-1., 1.]:
		for y: float in [.488, .651]:
			beam(
				Vector3(0., y, rear + .094), Vector3(.422 * s, y + .169, rear + .094),
				.029, .091, BLACK
			)
		box(Vector3(s * .447, 1.47, -1.499), Vector3(.818, .537, .025), GLASS)
		var low := Vector3(s * .839, 1.228, -1.526)
		beam(low, low + Vector3(-s * .512, .048, 0), .031, .024, TRIM)
		for i in 2:
			var x := s * (.607 + .209 * i)
			_lamp(Vector3(x, 1.913, -1.479), .086, AMBER if i else TAIL, BLACK)
			_lamp(Vector3(x, 1.913, 2.423), .086, TAIL if i else AMBER, BLACK)
		_lamp(Vector3(s * .677, .738, front - .076), .145, LAMP)
		_lamp(Vector3(s * .661, .516, front - .071), .062, AMBER, TRIM)
		for i in 2:
			_lamp(Vector3(s * .693, .633 + .297 * i, rear + .076), .119,
				TAIL if i == 0 else AMBER, BLACK)
		var mirror := Vector3(s * 1.139, 1.441, -1.476)
		beam(Vector3(s * .847, 1.744, -1.432), mirror, .038, .041, TRIM)
		box(mirror, Vector3(.178, .261, .093), BLACK)
		box(mirror + Vector3.BACK * .04, Vector3(.149, .223, .032), METAL)
		# Sliding glass panes, each with its own steel divider.
		for i in 5:
			var z := -.107 + i * .545
			var p := Vector3(s * .95, 1.477, z)
			box(p, Vector3(.042, .54, .504), BLACK)
			box(p + Vector3.RIGHT * .024 * s, Vector3(.031, .45, .438), GLASS)
			box(p + Vector3(s * .049, .052, 0.), Vector3(.017, .025, .462), METAL)
		# Two folding panels share a hinge with the lower door skin.
		joint = door_joint(s)
		for i in 2:
			var z := -1.054 + i * .411
			box(Vector3(s * .982, 1.461, z), Vector3(.064, .671, .405), BLACK)
			box(Vector3(s * 1.012, 1.458, z), Vector3(.031, .549, .331), GLASS)
			box(Vector3(s * .998, .617, z - .196), Vector3(.041, .732, .046), BLACK)
		joint = Joint.FIXED
		for y: float in [.879, 1.084]:
			box(Vector3(s * .991, y, .931), Vector3(.063, .079, 2.677), BLACK)
		# Stop disc and a pale horizontal stripe.
		var out := Vector3(s * 1.043, 1.011, .147)
		ring(out, Vector3.FORWARD * .229 * s, Vector3.UP * .229, 0., PALE, 8)
		ring(out + Vector3.RIGHT * .005 * s, Vector3.FORWARD * .2 * s, Vector3.UP * .2, 0., CHERRY, 8)
		box(out + Vector3.RIGHT * .012 * s, Vector3(.022, .064, .229), PALE)
	box(Vector3(0, 1.398, rear + .046), Vector3(1.848, .602, .165), BLACK)
	box(Vector3(0, 1.398, rear + .126), Vector3(1.694, .494, .03), GLASS)
	box(Vector3(0, 1.398, rear + .145), Vector3(.053, .532, .026), TRIM)
	_destination(-1.47, -1.)
	_destination(2.432, 1.)


func _destination(z: float, s: float) -> void:
	box(Vector3(0, 1.915, z), Vector3(.858, .234, .053), BLACK)
	# BUS in three small, thick strokes per glyph.
	for i in 3:
		var p := Vector3((i - 1) * s * .244, 1.914, z + s * .031)
		for j in 3:
			if i != 1 or j == 0:
				box(p + Vector3.UP * (j - 1) * .071, Vector3(.165, .031, .016), AMBER)
		for j in 2:
			var x := s * (.069 if j else -.069)
			if i != 2 or j != 0:
				box(p + Vector3(x, -.034, 0), Vector3(.03, .07, .015), AMBER)
			if i != 2 or j != 1:
				box(p + Vector3(x, .034, 0), Vector3(.03, .07, .015), AMBER)


func _dessert() -> void:
	var front := d.nose
	var rear := d.tail
	box(Vector3(0, .649, front - .034), Vector3(.947, .292, .103), TRIM)
	for i in 4:
		box(Vector3(0, .549 + .066 * i, front - .087), Vector3(.851, .022, .024), METAL)
	box(Vector3(0, 1.307, .962), Vector3(1.892, 1.328, 2.17), MILK)
	box(Vector3(0, 1.979, .959), Vector3(1.947, .103, 2.233), PAINT)
	box(Vector3(0, 2.032, .951), Vector3(1.761, .047, 2.111), MILK)
	_plate(Vector3(0, .458, rear + .068))
	# Doors, windows, a stainless counter and two-tone scalloped awnings.
	for s: float in [-1., 1.]:
		_lamp(Vector3(s * .636, .697, front - .066), .143, LAMP)
		_lamp(Vector3(s * .626, .489, front - .061), .066, AMBER)
		joint = door_joint(s)
		_handle(s, -.233, 1.086)
		joint = Joint.FIXED
		var x := .958 * s
		var pane := Vector3(x, 1.373, .99)
		box(pane, Vector3(.069, .848, 1.816), PAINT)
		box(pane + Vector3.RIGHT * .029 * s, Vector3(.053, .711, 1.686), TRIM)
		box(pane + Vector3.RIGHT * .056 * s, Vector3(.023, .631, 1.61), GLASS)
		box(Vector3(1.038 * s, .99, .99), Vector3(.293, .07, 1.821), METAL)
		box(Vector3(1.029 * s, .935, .99), Vector3(.237, .063, 1.77), MINT)
		for i in 9:
			var z := .152 + i * .21
			var cloth := CHERRY if i % 2 == 0 else MILK
			box(Vector3(1.059 * s, 1.844, z), Vector3(.336, .038, .21), cloth,
				Basis(Vector3.BACK, -.358*s))
			oval(Vector3(1.21 * s, 1.744, z), Vector3(.026, .121, .106), cloth, 8, 4)
		for i in 4:
			var p := Vector3(1.039 * s, 1.077, .469 + i * .33)
			box(p, Vector3(.138, .131, .286), MILK)
			oval(p + Vector3.UP * .069, Vector3(.091, .082, .132), [MINT, CHERRY, PEACH, BERRY][i], 8, 4)
		var door := Vector3(.388 * s, 1.191, rear + .024)
		box(door, Vector3(.751, 1.434, .058), MILK)
		box(door + Vector3(0, .253, .04), Vector3(.606, .642, .042), PAINT)
		box(door + Vector3(0, .253, .071), Vector3(.537, .566, .03), GLASS)
		box(door + Vector3(-.272 * s, -.221, .061), Vector3(.08, .176, .034), TRIM)
		# A pair of fruit pops painted on the back doors.
		var tilt := Basis(Vector3.BACK, -.277 * s)
		var pop := door + Vector3(.066 * s, -.343, .04)
		var filling := MINT if s > 0. else CHERRY
		box(pop - tilt.y * .211, Vector3(.065, .167, .022), PEACH, tilt)
		box(pop, Vector3(.223, .246, .027), filling, tilt)
		oval(pop + tilt.y * .11, Vector3(.112, .114, .018), filling, 10, 5, tilt)
		box(pop + Vector3(-.034 * s, .042, .019), Vector3(.032, .147, .014), MILK, tilt)
		box(door + Vector3(0., -.673, .046), Vector3(.751, .085, .042), filling)
		for i in 2:
			_lamp(Vector3(.814 * s, .542 + i * .228, rear + .069), .094, TAIL if i else AMBER, BLACK)
	# Giant tilted cone surrounded by smaller cream swirls.
	var base := Vector3(0., 2.02, 1.104)
	oval(base + Vector3.UP * .026, Vector3(.214, .096, .209), CHERRY, 10, 4)
	oval(base + Vector3.UP * .103, Vector3(.127, .062, .118), MILK, 10, 4)
	var axis := Basis(Vector3.BACK, .232)
	var scoop := base + axis.y * .428
	for i in 12:
		var a := axis * Vector3(cos(i*TAU/12.), 0., sin(i*TAU/12.)) * .246
		var b := axis * Vector3(cos((i+1)*TAU/12.), 0., sin((i+1)*TAU/12.)) * .246
		face([base, scoop + a, scoop + b], a + b, PEACH if i % 2 else Color("#ffbc60"))
		beam(scoop + a, scoop + b, .057, .046, MILK)
	oval(scoop + axis.y * .118, Vector3(.307, .235, .308), BERRY)
	oval(scoop + axis.y * .315, Vector3(.244, .193, .25), MILK)
	oval(scoop + axis.y * .504, Vector3.ONE * .092, CHERRY, 8, 5)
	for i in 12:
		var a := TAU * i / 12.
		var spot := scoop + Vector3(cos(a) * .295, .152, sin(a) * .295)
		box(spot, Vector3(.059, .026, .037), MINT if i % 2 else CLOVE,
			Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, PI * .25))
	for s: float in [-1., 1.]:
		var speaker := Vector3(s * .632, 2.112, .181)
		oval(speaker, Vector3(.149, .117, .201), METAL, 9, 4)
		_lamp(speaker + Vector3.FORWARD * .134, .14, AMBER, TRIM)
