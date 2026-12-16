extends "res://client/vehicles/family_mesh.gd"
## Indonesian street favourites. The moving loads use the same indexed
## panel as the other accessories, so a whole cabin still needs one draw.

const VIOLET := Color("#5745c6")
const JADE := Color("#0d8270")
const OAK := Color("#bf5d2d")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	match d.id:
		"oleng":
			_lorry()
		"odong":
			_train()
		"becak":
			_rickshaw()
	return build()


func _lorry() -> void:
	shell()
	cabin()
	_bumper(.883, d.nose, -1.)
	_bumper(.914, d.tail, 1.)
	_plate(Vector3(0., .498, d.tail + .081))
	joint = Joint.HOOD
	_intake(1.042, .541, .461, .536, 5, true)
	joint = Joint.FIXED
	box(Vector3(0., .344, d.nose - .071), Vector3(1.823, .112, .095), TRIM)
	box(Vector3(0., 1.972, -2.341), Vector3(1.864, .178, .267), BLACK)
	Letters.draw(self, "OM TELOLET OM", Vector3(0., 1.973, -2.477), .017, SUN, -1.)
	for s: float in [-1., 1.]:
		var lens := Vector3(.681 * s, .774, d.nose - .069)
		box(lens, Vector3(.269, .459, .15), TRIM)
		for i in 2:
			_lamp(lens + Vector3(0., .107 - .17 * i, -.093), .084, LAMP)
		box(lens + Vector3(0., -.161, -.079), Vector3(.173, .05, .056), AMBER)
		# Long side mirrors, step under the door and chrome side rails.
		beam(Vector3(.818 * s, 1.927, -2.228), Vector3(1.142 * s, 1.905, -2.238), .056, .061, TRIM)
		box(Vector3(1.123 * s, 1.745, -2.225), Vector3(.167, .391, .106), BLACK)
		box(Vector3(1.123 * s, 1.745, -2.167), Vector3(.128, .341, .019), GLASS)
		box(Vector3(.951 * s, .207, -1.009), Vector3(.23, .075, .393), METAL)
		for i in 2:
			box(Vector3(.949 * s, .283 + i * .169, .076), Vector3(.093, .071, 1.561), METAL)
			box(Vector3(.938 * s, .351, -.411 + i * .967), Vector3(.057, .311, .058), BLACK)
		# Overloaded flatbed with a row of side-locks and festival ribbons.
		box(Vector3(.93 * s, 1.298, .856), Vector3(.079, .659, 2.967), PAINT)
		box(Vector3(.969 * s, .883, .849), Vector3(.077, .138, 2.995), BLACK)
		box(Vector3(.969 * s, 1.638, .849), Vector3(.078, .088, 3.011), SUN)
		for i in 8:
			var z := -.594 + i * .41
			box(Vector3(.997 * s, 1.256, z), Vector3(.073, .769, .07), PAINT)
			box(Vector3(1.003 * s, .936, z), Vector3(.075, .147, .111), METAL)
			if i < 7:
				var base := Vector3(1.023 * s, 1.026, z + .097)
				beam(base, base + Vector3(0., .49, .211), .034, .081, SUN if i % 2 else PINK)
		var tail := Vector3(.583 * s, .583, d.tail + .066)
		box(tail, Vector3(.617, .224, .154), BLACK)
		for i in 3:
			_lamp(tail + Vector3((i - 1) * .176 * s, 0., .084), .084, TAIL if i < 2 else AMBER)
		box(Vector3(.797 * s, .22, 1.89), Vector3(.369, .323, .066), TRIM)
		box(Vector3(.797 * s, .151, 1.93), Vector3(.318, .045, .026), PINK)
	box(Vector3(0., 1.268, d.tail - .042), Vector3(1.847, .787, .123), PAINT)
	for i in 3:
		box(Vector3(0., .981 + .312 * i, d.tail + .039), Vector3(1.984, .061, .081), SUN)
	box(Vector3(0., 1.314, d.tail + .095), Vector3(1.461, .353, .038), BLACK)
	Letters.draw(self, "OLENG", Vector3(0., 1.317, d.tail + .12), .037, FOAM)
	# Found cargo tied beneath a folded tarp. Its loose end swings in turns.
	joint = Joint.ACCESSORY
	for i in 4:
		var q := Vector3(0., 1.656, -.211 + i * .712)
		box(q, Vector3(1.731, .479, .694), OAK)
		box(q + Vector3.UP * .203, Vector3(1.762, .052, .701), SUN)
	prism([Vector2(-.877, 1.791), Vector2(-.771, 2.074), Vector2(-.211, 2.238),
		Vector2(.447, 2.157), Vector2(.821, 1.997), Vector2(.877, 1.791)], -.594, 2.915, MARINE)
	for i in 6:
		var z := -.561 + i * .563
		var a := Vector3(-.895, 1.757, z)
		var b := Vector3(-.789, 2.099, z)
		var c := Vector3(-.211, 2.264, z)
		var e := Vector3(.45, 2.182, z)
		var f := Vector3(.841, 2.019, z)
		beam(a, b, .057, .066, TRIM)
		beam(b, c, .057, .066, TRIM)
		beam(c, e, .057, .066, TRIM)
		beam(e, f, .057, .066, TRIM)
		beam(f, Vector3(.89, 1.747, z), .057, .066, TRIM)
	joint = Joint.FIXED


func _train() -> void:
	box(Vector3(0., .338, 0.), Vector3(1.377, .249, 4.137), TRIM)
	box(Vector3(0., .704, -.038), Vector3(1.873, .117, 4.208), PAINT)
	box(Vector3(0., .791, -.031), Vector3(1.758, .085, 4.069), SUN)
	# Boiler, brass bands, smokestack and headlamp.
	var center := Vector3(0., 1.168, -2.063)
	var radius := .49
	joint = Joint.HOOD
	for part in 14:
		var a := Basis(Vector3.BACK, TAU * part / 14.).x * radius
		var b := Basis(Vector3.BACK, TAU * (part + 1) / 14.).x * radius
		var back := Vector3.BACK * 1.643
		quad(center + a, center + b, center + b + back, center + a + back, a, PAINT)
		for j in 3:
			var p := center + Vector3.BACK * (.051 + .677 * j)
			beam(p + a, p + b, .041, .051, SUN)
	ring(center, Vector3.LEFT * radius, Vector3.UP * radius, 0., TRIM, 14)
	ring(center + Vector3.FORWARD * .008, Vector3.LEFT * radius, Vector3.UP * radius, .89, SUN, 14)
	_lamp(center + Vector3.FORWARD * .033, .256, LAMP, TANGERINE)
	var stack := Vector3(0., 1.749, -1.642)
	oval(stack, Vector3(.178, .289, .178), TRIM)
	oval(stack + Vector3.UP * .107, Vector3(.291, .149, .293), VIOLET)
	oval(stack + Vector3.UP * .168, Vector3(.301, .131, .317), PAINT)
	oval(stack + Vector3.UP * .251, Vector3(.312, .067, .337), SUN)
	oval(stack + Vector3.UP * .286, Vector3(.24, .051, .256), BLACK)
	oval(Vector3(0., 1.659, -.885), Vector3(.165, .215, .167), AMBER)
	joint = Joint.FIXED
	# Open-sided fairground carriage. The seats bounce on brass poles.
	var x := .869
	for end: float in [-.472, 1.923]:
		box(Vector3(0., 1.071, end), Vector3(1.764, .611, .105), PAINT)
		box(Vector3(0., 1.598, end), Vector3(1.607, .471, .079), GLASS)
		box(Vector3(0., 1.38, end), Vector3(1.798, .069, .129), SUN)
		box(Vector3(0., 1.612, end), Vector3(.061, .499, .123), PAINT)
		for s: float in [-1., 1.]:
			box(Vector3(s * x, 1.33, end), Vector3(.121, 1.151, .137), VIOLET)
	for s: float in [-1., 1.]:
		joint = door_joint(s)
		box(Vector3(s * x, .996, .739), Vector3(.129, .406, 2.336), PAINT)
		box(Vector3(s * x, 1.197, .739), Vector3(.148, .079, 2.341), SUN)
		for i in 9:
			box(Vector3(s * .933, 1., -.289 + i * .253), Vector3(.023, .15, .15),
				PINK if i % 2 else FOAM, Basis(Vector3.RIGHT, PI / 4.))
		joint = Joint.FIXED
		for i in 2:
			var p := Vector3(.522 * s, 1.293, i * 1.028 + .15)
			box(p, Vector3(.052, 1.187, .052), SUN)
			joint = Joint.ACCESSORY
			oval(p, Vector3(.206, .131, .321), PINK if i else MARINE, 8, 4)
			var head := p + Vector3(0., .162, -.204)
			oval(head, Vector3(.167, .159, .156), SUN, 8, 4)
			oval(head + Vector3.FORWARD * .128, Vector3(.097, .043, .111), TANGERINE, 8, 4)
			oval(head + Vector3(.147 * s, .037, -.064), Vector3.ONE * .033, BLACK, 6, 3)
			joint = Joint.FIXED
		box(Vector3(s * .805, 1.859, .725), Vector3(.286, .167, 2.654), VIOLET)
		for i in 9:
			oval(Vector3(.955 * s, 1.829, -.45 + i * .293),
				Vector3(.055, .054, .052), AMBER if i % 2 else LAMP, 6, 3)
		_lamp(Vector3(.697 * s, .869, -1.955), .099, LAMP, SUN)
		_lamp(Vector3(.662 * s, 1.041, 1.994), .119, TAIL, SUN)
	for i in 9:
		box(Vector3((i - 4) * .218, 1.918, .721), Vector3(.22, .073, 2.685), PINK if i % 2 else PAINT)
	# Front pilot and a bumper with a central coupling.
	box(Vector3(0., .549, -2.105), Vector3(1.779, .188, .158), VIOLET)
	for i in range(-4, 5):
		beam(Vector3(.161 * i, .51, -2.178), Vector3(.197 * i, .16, -2.311), .086, .071,
			SUN if i % 2 else PINK)
	joint = Joint.BUMPER
	box(Vector3(0., .57, 2.079), Vector3(1.803, .209, .147), VIOLET)
	_plate(Vector3(0., .576, 2.182))
	joint = Joint.FIXED
	box(Vector3(0., 1.089, 1.993), Vector3(.987, .291, .049), BLACK)
	Letters.draw(self, "ODONG", Vector3(0., 1.085, 2.023), .026, SUN)


func _rickshaw() -> void:
	# A narrow tubular frame with a single spoked back wheel.
	for s: float in [-1., 1.]:
		var axle := Vector3(.081 * s, .35, 1.063)
		var crank := Vector3(.069 * s, .421, .669)
		var post := Vector3(0., 1.011, .846)
		var stem := Vector3(0., 1.016, .374)
		beam(axle, crank, .044, .046, PAINT)
		beam(axle, post, .042, .04, PAINT)
		beam(crank, post, .054, .052, PAINT)
		beam(crank, stem, .056, .055, TRIM)
		beam(post, stem - Vector3.UP * .081, .059, .059, PAINT)
		beam(stem, Vector3(s * .405, 1.079, .438), .05, .054, METAL)
		box(Vector3(s * .391, 1.091, .463), Vector3(.205, .068, .074), BLACK)
		beam(Vector3(.619 * s, .383, -.74), Vector3(.081 * s, .39, .411), .066, .072, TRIM)
		beam(Vector3(.619 * s, .383, -.74), Vector3(.559 * s, .731, .134), .056, .06, PAINT)
		# Exposed side crank and pedals.
		joint = Joint.ACCESSORY
		var pedal := Vector3(s * .171, .421 + s * .169, .669)
		beam(crank, pedal, .044, .045, METAL)
		box(pedal + Vector3.RIGHT * s * .063, Vector3(.156, .049, .091), BLACK)
		joint = Joint.FIXED
		# Curved front mudguards.
		for i in 8:
			var fender := Vector3(.75 * s, .352, -.738)
			var angle := -.14 + .427 * i
			var a := Vector3(0., sin(angle), -cos(angle))
			var b := Vector3(0., sin(angle + .429), -cos(angle + .429))
			beam(fender + a * .417, fender + b * .417, .123, .121, PAINT)
	oval(Vector3(0., 1.097, .845), Vector3(.22, .073, .238), BLACK)
	oval(Vector3(0., 1.129, .842), Vector3(.214, .048, .204), OAK)
	box(Vector3(0., .864, 1.209), Vector3(.524, .066, .446), METAL)
	beam(Vector3(0., .808, 1.364), Vector3(0., .976, .892), .051, .049, TRIM)
	beam(Vector3(-.769, .351, -.738), Vector3(.769, .351, -.738), .065, .065, TRIM)
	box(Vector3(0., .422, -.519), Vector3(1.239, .122, 1.681), PAINT)
	box(Vector3(0., .661, -.137), Vector3(1.204, .496, .911), OAK)
	box(Vector3(0., .901, -.21), Vector3(1.168, .213, .751), PINK)
	box(Vector3(0., 1.187, .176), Vector3(1.229, .692, .141), PAINT, Basis(Vector3.RIGHT, .143))
	box(Vector3(0., 1.193, .095), Vector3(1.136, .563, .112), PINK, Basis(Vector3.RIGHT, .143))
	for s: float in [-1., 1.]:
		joint = door_joint(s)
		box(Vector3(.603 * s, .742, -.253), Vector3(.072, .571, 1.042), PAINT)
		box(Vector3(.621 * s, 1.053, -.28), Vector3(.111, .074, 1.193), SUN)
		for i in 4:
			box(Vector3(.644 * s, .924, -.622 + i * .214), Vector3(.027, .119, .129),
				SUN if i % 2 else MARINE, Basis(Vector3.RIGHT, PI / 4.))
		joint = Joint.FIXED
		beam(Vector3(.616 * s, 1.033, -.51), Vector3(.632 * s, 1.69, .214), .043, .043, METAL)
		beam(Vector3(.621 * s, 1.013, .178), Vector3(.622 * s, 1.663, -.941), .049, .049, METAL)
		_lamp(Vector3(.574 * s, .714, -1.412), .107, LAMP)
	# Striped awning and a scalloped hem over the seat.
	for i in range(-4, 5):
		var ink := JADE if i % 2 else SUN
		var p := Vector3(i * .15, 1.709, -.355)
		box(p, Vector3(.151, .091, 1.357), ink)
		oval(p + Vector3(0., -.083, -.642), Vector3(.077, .093, .049), ink, 8, 4)
		beam(p + Vector3.BACK * .631, p + Vector3(0., -.413, .769), .151, .059, ink)
	joint = Joint.HOOD
	box(Vector3(0., .661, -1.373), Vector3(1.274, .431, .111), PAINT, Basis(Vector3.RIGHT, -.14))
	box(Vector3(0., .671, -1.459), Vector3(.876, .242, .051), GLASS)
	Letters.draw(self, "BECAK", Vector3(0., .677, -1.49), .023, SUN, -1.)
	joint = Joint.BUMPER
	box(Vector3(0., .811, 1.414), Vector3(.591, .152, .087), PAINT)
	_plate(Vector3(0., .804, 1.482))
	for s: float in [-1., 1.]:
		_lamp(Vector3(.255 * s, .832, 1.478), .061, TAIL, BLACK)
	joint = Joint.FIXED
