extends "res://client/vehicles/family_mesh.gd"
## The steel pickup, long luxury sedan and expedition car leave the sprint
## pair room to take a different line. Use the same panel joints throughout.


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	if d.id == "cyber":
		_pickup()
		return build()
	cabin()
	match d.id:
		"egg":
			_hypercar()
		"rice":
			_limo()
		"rover":
			_expedition()
		"fit":
			_five_door()
	return build()


func _pickup() -> void:
	# A single roof ridge and two long creases define the pickup in profile.
	_bumper(.91, d.nose, -1.)
	_bumper(.919, d.tail, 1.)
	var n := Vector3(0., 1.048, -2.116)
	var ridge := Vector3(0., 1.844, -.241)
	var rear := Vector3(0., 1.157, 2.29)
	var x := Vector3.RIGHT
	var front := Vector3(0., 1.136, -1.813)
	var back := Vector3(0., 1.573, .777)
	quad(n - x * .916, n + x * .916, ridge + x * .781, ridge - x * .781, Vector3.UP, TRIM)
	quad(front - x * .863, front + x * .863, ridge + x * .761, ridge - x * .761, Vector3.UP, GLASS)
	quad(rear - x * .895, rear + x * .895, ridge + x * .781, ridge - x * .781, Vector3.UP, TRIM)
	quad(back - x * .759, back + x * .759, ridge + x * .761, ridge - x * .761, Vector3.UP, GLASS)
	for s: float in [-1., 1.]:
		var r := ridge + x * (.781 * s)
		var a := n + x * (.916 * s)
		var b := rear + x * (.895 * s)
		var out := x * s
		var panel_a := Vector3(.957 * s, .934, -2.137)
		var panel_b := Vector3(.938 * s, .995, 2.285)
		face([r, a, panel_a, panel_b, b], out, PAINT)
		var shift := out * .023
		var tip := r + shift * 1.5 - Vector3.UP * .045
		var heel := Vector3(.966 * s, 1.172, -1.676)
		var foot := Vector3(.956 * s, 1.236, .778)
		var top := back + x * (.859 * s) - Vector3.UP * .069
		quad(tip, heel, foot, top, out, GLASS)
		beam(tip, heel, .058, .045, BLACK)
		beam(tip, top, .056, .049, BLACK)
		beam(heel, foot, .056, .073, BLACK)
		beam(top, foot, .067, .073, TRIM)
		beam(tip.lerp(top, .45), heel.lerp(foot, .76), .072, .083, BLACK)
		beam(r, b, .089, .083, METAL)
		beam(r, a, .086, .064, METAL)
		beam(panel_a, panel_b, .088, .068, METAL)
		box(Vector3(s * 1.019, 1.174, -1.087), Vector3(.302, .096, .179), TRIM)
		# Angular fender plates deliberately break the usual circular wheel arch.
		for z: float in [d.wheel_z.x, d.wheel_z.y]:
			var axle := Vector3(.999 * s, .424, z)
			var path := [Vector2(-.544, -.14), Vector2(-.445, .267), Vector2(-.222, .481),
				Vector2(.248, .481), Vector2(.489, .261), Vector2(.548, -.17)]
			for i in range(1, path.size()):
				var p := axle + Vector3(0., path[i - 1].y, path[i - 1].x)
				var q := axle + Vector3(0., path[i].y, path[i].x)
				beam(p, q, .111, .114, TRIM)
		box(Vector3(.964 * s, .277, .0), Vector3(.176, .113, 1.992), TRIM)
		box(Vector3(s * .68, .517, d.nose - .034), Vector3(.311, .138, .107), BLACK)
		box(Vector3(s * .68, .517, d.nose - .092), Vector3(.217, .053, .031), AMBER)
	# A slatted tonneau on the bed and a single continuous light bar at each end.
	for i in 10:
		var p := back.lerp(rear, (i + .6) / 10.)
		box(p, Vector3(1.562 + .013 * i, .045, .103), EDGE, Basis(Vector3.RIGHT, .272))
	var face_z := d.nose - .042
	box(Vector3(0., .881, face_z), Vector3(1.729, .089, .092), TRIM)
	box(Vector3(0., .883, face_z - .052), Vector3(1.688, .043, .022), LAMP)
	box(Vector3(0., .381, face_z - .041), Vector3(1.584, .271, .112), BLACK)
	box(Vector3(0., .309, face_z - .108), Vector3(.832, .032, .035), METAL)
	var tail := Vector3(0., 1.031, d.tail + .048)
	box(tail, Vector3(1.847, .129, .119), TRIM)
	box(tail + Vector3.BACK * .062, Vector3(1.788, .046, .031), TAIL)
	_plate(Vector3(0., .548, d.tail + .046))
	Letters.draw(self, "ZZZ", Vector3(0., .787, d.tail + .033), .017, TRIM)


func _hypercar() -> void:
	var z := d.nose
	var end := d.tail
	_bumper(.899, end, 1.)
	_plate(Vector3(0., .673, end + .079))
	# Two-tone raised shoulders guide air around the compact central canopy.
	prism([Vector2(-.653, .142), Vector2(-.421, .431), Vector2(.421, .431),
		Vector2(.653, .142)], z - .027, .217, BLACK)
	box(Vector3(0., .154, z + .054), Vector3(1.639, .048, .193), TRIM)
	box(Vector3(0., .173, z - .039), Vector3(1.589, .023, .047), MARINE)
	box(Vector3(0., .589, end + .021), Vector3(1.697, .364, .065), TRIM)
	for s: float in [-1., 1.]:
		var x := Vector3.RIGHT * s
		var lens := Vector3(.689 * s, .608, -1.936)
		var turn := Basis(Vector3.UP, .321 * s) * Basis(Vector3.RIGHT, -.514)
		oval(lens, Vector3(.135, .082, .278), BLACK, 12, 5, turn)
		for j in 3:
			var dot := lens + turn * Vector3(.059 * (j - 1) * s, .072, -.147)
			beam(dot, dot + turn.z * (.223 + .031 * j), .027, .028, LAMP)
		var inlet := Vector3(.968 * s, .59, .473)
		quad(inlet + Vector3(0., -.248, -.227), inlet + Vector3(0., .212, .046),
			inlet + Vector3(.046 * s, .26, .533), inlet + Vector3(.037 * s, -.206, .254), x, BLACK)
		beam(inlet + Vector3(.045 * s, -.242, -.181), inlet + Vector3(.077 * s, .242, .259),
			.083, .071, PAINT)
		var lower := Vector3(.925 * s, .178, -.818)
		beam(lower, lower + Vector3(.042 * s, .002, 1.597), .132, .103, TRIM)
		beam(lower + x * .067, lower + Vector3(.131 * s, .037, 1.623), .056, .019, MARINE)
		var pillar := Vector3(.463 * s, 1.194, .268)
		beam(pillar, Vector3(.791 * s, .946, 1.503), .108, .115, PAINT)
		_lamp_bar(s, Vector2(.351, .599), Vector2(.799, .682), TAIL, true, .044)
		_lamp_bar(s, Vector2(.391, .519), Vector2(.737, .556), TAIL, true, .044)
		for i in 3:
			box(Vector3(s * (.276 + .141 * i), .208, end + .037),
				Vector3(.037, .212, .296), BLACK, Basis(Vector3.RIGHT, .321))
		# A thin stanchion and a moving blade meet at the same pivot.
		beam(Vector3(s * .493, .766, 1.769), Vector3(s * .599, 1.143, 1.959), .063, .134, BLACK)
		joint = Joint.ACCESSORY
		box(Vector3(s * .937, 1.171, 1.969), Vector3(.044, .19, .398), PAINT)
		box(Vector3(s * .968, 1.18, 1.958), Vector3(.031, .039, .213), MARINE)
		joint = Joint.FIXED
	# Engine visible through a smoked central cover.
	for i in 5:
		box(Vector3(0., .949 - .016 * i, 1.346 + .1 * i),
			Vector3(.657 - i * .016, .044, .066), TRIM)
	_exhaust(Vector3(0., .372, end + .153), 1.34)
	_deck_stripe(0., .127, TRIM)
	_deck_stripe(.096, .025, MARINE)
	joint = Joint.ACCESSORY
	box(Vector3(0., 1.145, 1.955), Vector3(1.892, .054, .338), TRIM)
	box(Vector3(0., 1.17, 2.116), Vector3(1.894, .036, .035), MARINE)
	joint = Joint.FIXED


func _limo() -> void:
	_fascias()
	var z := d.nose
	box(Vector3(0., .867, d.tail + .045), Vector3(1.238, .049, .073), METAL)
	box(Vector3(0., .706, z - .068), Vector3(.862, .794, .162), METAL)
	box(Vector3(0., .714, z - .147), Vector3(.765, .691, .068), BLACK)
	for i in range(-6, 7):
		box(Vector3(i * .056, .709, z - .186), Vector3(.027, .648, .032), METAL)
	joint = Joint.HOOD
	box(Vector3(0., 1.147, -1.687), Vector3(.899, .031, 1.366), PALE, Basis(Vector3.RIGHT, -.039))
	# A little rice-grain mascot on a polished pedestal.
	var mascot := Vector3(0., 1.23, z - .017)
	box(mascot - Vector3.UP * .084, Vector3(.169, .099, .13), METAL)
	for s: float in [-1., 1.]:
		oval(mascot + Vector3(.047 * s, .033, 0.), Vector3(.042, .125, .044),
			SUN, 7, 4, Basis(Vector3.BACK, -.409 * s))
	joint = Joint.FIXED
	for s: float in [-1., 1.]:
		var light := Vector3(.64 * s, .796, z - .074)
		box(light, Vector3(.377, .281, .163), METAL)
		box(light + Vector3.FORWARD * .085, Vector3(.33, .216, .064), TRIM)
		for i in 2:
			_lamp(light + Vector3(s * (i - .5) * .147, -.016, -.136), .068, LAMP)
		box(light + Vector3(0., .067, -.129), Vector3(.289, .036, .027), LAMP)
		_lamp_bar(s, Vector2(.711, .556), Vector2(.711, .878), TAIL, true, .172)
		_lamp_bar(s, Vector2(.538, .379), Vector2(.813, .379), AMBER, false, .043)
		for i in range(1, d.sections.size()):
			var a := d.sections[i - 1]
			var b := d.sections[i]
			var start := Vector3(s * (a.y + .01), .973, a.x)
			var finish := Vector3(s * (b.y + .01), .973, b.x)
			beam(start, finish, .024, .026, SUN)
			beam(start - Vector3.UP * .034, finish - Vector3.UP * .034, .021, .017, METAL)
		box(Vector3(.978 * s, .234, 0.), Vector3(.09, .047, 2.008), METAL)


func _expedition() -> void:
	_bumper(.843, d.nose, -1.)
	_bumper(.87, d.tail, 1.)
	_intake(.947, .554, .391, .391, 6, false)
	_plate(Vector3(-.266, .541, d.tail + .057))
	_roof_rack(.608, 1.896)
	_case(Vector3(-.019, 2.159, 1.372), Vector3(1.287, .213, .672), TRIM)
	for s: float in [-1., 1.]:
		var lens := Vector3(.649 * s, .829, d.nose - .043)
		box(lens, Vector3(.383, .419, .125), TRIM)
		_lamp(lens + Vector3.FORWARD * .076, .138, LAMP)
		_lamp(lens - Vector3.UP * .14 + Vector3(.115 * s, .0, -.058), .039, AMBER)
		for i in 2:
			var lamp := Vector3(.741 * s, .654 + .251 * i, d.tail + .039)
			box(lamp, Vector3(.246, .244, .147), TRIM)
			_lamp(lamp + Vector3.BACK * .088, .102, TAIL, BLACK)
		box(Vector3(.909 * s, .285, -.03), Vector3(.26, .097, 1.372), TRIM)
		box(Vector3(.986 * s, .288, -.03), Vector3(.157, .098, 1.215), METAL)
		for i in range(3):
			box(Vector3(.954 * s, .903, -.726 + i * .068), Vector3(.037, .145, .036), TRIM)
	# Rear spare wheel with weatherproof cover and compass motif.
	var spare := Vector3(.142, 1.147, 2.099)
	oval(spare, Vector3(.444, .444, .178), BLACK, 16, 7)
	oval(spare + Vector3.BACK * .076, Vector3(.366, .366, .119), TRIM, 14, 6)
	var mark := spare + Vector3.BACK * .201
	ring(mark, Vector3.RIGHT * .24, Vector3.UP * .24, .937, PALE, 16)
	for i in 4:
		var turn := Basis(Vector3.BACK, i * PI * .5)
		face([mark - turn.x * .079, mark + turn.y * .207, mark + turn.x * .079],
			Vector3.BACK, TANGERINE if i == 0 else METAL)
	# Snorkel runs up the right edge of the windscreen.
	var intake := Vector3(.991, 1.199, -.994)
	beam(intake - Vector3.UP * .245, intake, .124, .119, BLACK)
	beam(intake, Vector3(.923, 1.912, -.697), .137, .132, TRIM)
	box(Vector3(.915, 1.921, -.717), Vector3(.213, .141, .236), BLACK)
	box(Vector3(.911, 1.919, -.842), Vector3(.112, .071, .021), EDGE)
	box(Vector3(0., .398, d.nose - .093), Vector3(.99, .152, .184), TRIM)
	box(Vector3(0., .389, d.nose - .193), Vector3(.366, .087, .048), METAL)


func _five_door() -> void:
	_fascias()
	_roof_wing(.777, PAINT)
	_intake(.585, .197, .289, .431, 4, false)
	for s: float in [-1., 1.]:
		var p := Vector3(.544 * s, .632, -1.834)
		var tilt := Basis(Vector3.UP, .53 * s) * Basis(Vector3.RIGHT, -.474)
		oval(p, Vector3(.217, .119, .201), TRIM, 10, 5, tilt)
		_lamp(p + Vector3(.011 * s, .021, -.142), .102, LAMP)
		_lamp_bar(s, Vector2(.391, .486), Vector2(.685, .438), LAMP, false, .034)
		_lamp_bar(s, Vector2(.414, .893), Vector2(.789, .829), TAIL, true, .074)
		var base := Vector3(.707 * s, .913, 1.897)
		beam(base, Vector3(.569 * s, 1.451, 1.326), .114, .126, TAIL)
		beam(Vector3(.917 * s, .271, -.712), Vector3(.923 * s, .373, .71), .059, .122, TRIM)
		for i in 3:
			var low := Vector3(.913 * s, .289 + .018 * i, .207 + .097 * i)
			beam(low, low + Vector3(0., .233, .169), .038, .061, PALE if i == 0 else MARINE)
		for i in 3:
			var fin := Vector3(.316 * s + i * .113 * s, 1.594, .899)
			box(fin, Vector3(.033, .114, .21), TRIM, Basis(Vector3.RIGHT, -.279))
	box(Vector3(0., .867, d.tail + .024), Vector3(.878, .044, .059), BLACK)
	box(Vector3(0., .164, d.nose - .061), Vector3(1.58, .035, .151), MARINE)
