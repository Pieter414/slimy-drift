extends "res://client/vehicles/car_mesh.gd"
## Details by discipline. The body, trim and lamps share one paint surface.

const AQUA := Color("#44ffda")
const COPPER := Color("#fdaa42")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	cabin()
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	match d.id:
		"papaya":
			_longtail()
		"zed":
			_fastback()
		"pony":
			_pony()
		"derby":
			_stock()
		"sting":
			_muscle()
	return build()


func _diffuser(width: float, count: int) -> void:
	joint = Joint.BUMPER
	var z := d.tail + .079
	box(Vector3(0, d.floor_y + .06, z), Vector3(width, .175, .145), BLACK)
	for i in count:
		var x := width * ((i + .5) / count - .5)
		box(Vector3(x, d.floor_y + .015, z + .072), Vector3(.028, .152, .201), EDGE,
			Basis(Vector3.RIGHT, -.25))
	joint = Joint.FIXED


func _intake(bottom: float, width: float, height: float, top: float, slats: int) -> void:
	var z := d.nose - .078
	prism(PackedVector2Array([
		Vector2(-width, bottom), Vector2(-top, bottom + height),
		Vector2(top, bottom + height), Vector2(width, bottom),
	]), z, .10, BLACK)
	for i in slats:
		var t := (i + 1.) / (slats + 1.)
		box(Vector3(0, bottom + height * t, z - .004),
			Vector3(lerpf(width, top, t) * 1.88, .016, .017), EDGE)


func _longtail() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.19, .476, .14, .28, 1)
	_diffuser(1.61, 8)
	box(Vector3(0, .159, front - .105), Vector3(1.403, .059, .126), BLACK)
	# Vertical blade headlamps wrap around the front, rising onto each wing.
	for s: float in [-1., 1.]:
		var inner := Vector3(s * .317, .427, front - .081)
		var corner := Vector3(s * .648, .543, front - .073)
		var outer := Vector3(s * .853, .643, -2.092)
		var low := Vector3(s * .694, .178, front - .107)
		var lip := Vector3(s * .869, .222, -2.076)
		var side := Vector3.RIGHT * s
		quad(inner, corner, low, Vector3(s * .589, .167, front - .099), Vector3.FORWARD, BLACK)
		quad(corner, outer, lip, low, side, TRIM)
		face([outer, lip, Vector3(s * .928, .269, -1.791)], side, TRIM)
		beam(inner, corner, .078, .069, TRIM)
		beam(corner, outer, .078, .069, TRIM)
		var top := Vector3.UP * .039
		beam(inner + top, corner + top, .052, .033, LAMP)
		beam(corner + top, outer + top, .052, .033, LAMP)
		beam(outer, low, .058, .076, PAINT)
		beam(low, lip, .085, .061, BLACK)
		beam(Vector3(s * .448, .396, front - .108), Vector3(s * .596, .438, front - .107),
			.025, .033, LAMP)
		# A deep side scoop with a floating diagonal strake.
		var a := Vector3(s * .914, .614, -.314)
		var b := Vector3(s * 1.006, .817, .921)
		var c := Vector3(s * .995, .339, .773)
		var e := Vector3(s * .935, .285, .426)
		quad(a, b, c, e, Vector3.RIGHT * s, BLACK)
		beam(a, b, .047, .045, TRIM)
		beam(b, e, .048, .081, PAINT)
		beam(Vector3(s * .94, .154, -.86), Vector3(s * .952, .167, .793), .157, .069, BLACK)
		# Bridge fins above the engine bay.
		beam(Vector3(s * .489, 1.226, .256), Vector3(s * .802, .956, 1.599), .105, .083, PAINT)
		for i in 4:
			var z := 1.352 + .106 * i
			box(Vector3(s * .302, d.at(z).z + .015, z), Vector3(.49, .042, .058), BLACK,
				Basis(Vector3.RIGHT, .19))
		var p := Vector3(s * .52, .626, rear + .033)
		box(p, Vector3(.689, .314, .102), BLACK)
		beam(p + Vector3(-s * .287, .076, .057), p + Vector3(s * .277, .086, .057), .022, .045, TAIL)
		beam(p + Vector3(s * .277, .086, .057), p + Vector3(s * .251, -.051, .057), .023, .048, TAIL)
		_exhaust(Vector3(s * .244, .555, rear + .078), .999)
		var stand := Vector3(s * .48, 1.131, 1.993)
		beam(Vector3(s * .47, .842, 1.853), stand, .056, .089, TRIM)
		beam(stand, stand + Vector3(s * .454, -.042, -.051), .287, .057, PAINT)
		box(stand + Vector3(s * .448, -.017, -.041), Vector3(.037, .167, .322), BLACK)
	box(Vector3(0, 1.13, 1.993), Vector3(.96, .061, .295), TRIM, Basis(Vector3.RIGHT, -.126))
	box(Vector3(0, .702, rear + .071), Vector3(.418, .04, .046), TAIL)
	_plate(Vector3(0, .403, rear + .092))


func _fastback() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.221, .434, .221, .449, 3)
	_plate(Vector3(0, .571, rear + .046))
	_diffuser(.736, 4)
	# A subtle kick in the deck and a contrasting lip.
	box(Vector3(0, 1.019, 1.893), Vector3(1.57, .076, .194), PAINT, Basis(Vector3.RIGHT, -.24))
	box(Vector3(0, 1.071, 1.96), Vector3(1.594, .037, .091), TRIM)
	box(Vector3(0, .812, rear + .024), Vector3(.41, .054, .061), TAIL)
	for s: float in [-1., 1.]:
		_swept_lamp(s)
		box(Vector3(s * .588, .284, front - .073), Vector3(.151, .06, .04), AMBER)
		# Swept-back lenses rise along the rear quarters.
		var inner := Vector3(s * .318, .783, rear + .031)
		var outer := Vector3(s * .792, .634, rear + .027)
		var tip := Vector3(s * .973, .927, 1.537)
		var corner := Vector3(s * .776, .864, rear + .025)
		var edge := Vector3(s * .937, .911, 1.75)
		var low := Vector3(s * .938, .757, 1.75)
		face([inner, outer, corner], Vector3.BACK, TAIL)
		quad(outer, corner, edge, low, Vector3.RIGHT * s, TAIL)
		face([edge, low, tip], Vector3.RIGHT * s, TAIL)
		beam(inner, outer, .044, .066, TAIL)
		beam(inner + Vector3.BACK * .017, corner + Vector3.BACK * .021, .023, .024, AMBER)
		beam(outer + Vector3(0, -.096, .009), inner + Vector3(0, -.095, .009), .032, .029, METAL)
		_exhaust(Vector3(s * .562, .243, rear + .111), 1.07)
		var side := Vector3(s * .909, .605, -.621)
		ring(side, Vector3.FORWARD * s * .082, Vector3.UP * .082, .0, METAL)
		ring(side + Vector3.RIGHT * s * .006, Vector3.FORWARD * s * .062, Vector3.UP * .062, .0, TRIM)
		for i in 3:
			var from := Vector3(s * .916, .326, -.45 + .121 * i)
			beam(from, from + Vector3(0, .176, .097), .034, .035, ACCENT)


func _swept_lamp(s: float) -> void:
	# Loft the lens over the same hood stations as the shell. A single
	# triangle here cuts into the rising fender when viewed at an angle.
	var a := Vector3(s * .433, .492, d.nose - .023)
	var b := Vector3(s * .649, .438, d.nose - .024)
	for z: float in [d.nose, -1.901, -1.631]:
		var row := _station(z, s)
		var u := inverse_lerp(d.nose, -1.631, z)
		var c := row[2].lerp(row[3], .845) + Vector3.UP * .027
		var e := row[1].lerp(row[2], .312 + u * .61) + Vector3.UP * .03
		var normal := Vector3.UP
		if z == d.nose:
			c.z -= .022
			e.z -= .022
			normal = Vector3.FORWARD
		quad(a, b, c, e, normal, BLACK)
		var out := (Vector3.UP + Vector3.FORWARD) * .008
		quad(a.lerp(b, .17) + out, a.lerp(b, .81) + out, e.lerp(c, .81) + out,
			e.lerp(c, .17) + out, normal, LAMP)
		a = e
		b = c


func _pony() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.488, .604, .278, .681, 2)
	# Four sealed beams, bright bumpers and an exposed intake.
	box(Vector3(0, .403, front - .071), Vector3(1.764, .092, .106), METAL)
	joint = Joint.BUMPER
	box(Vector3(0, .419, rear + .067), Vector3(1.79, .125, .099), METAL)
	joint = Joint.FIXED
	box(Vector3(0, .739, rear + .023), Vector3(1.759, .365, .064), BLACK)
	_plate(Vector3(0, .624, rear + .088))
	joint = Joint.HOOD
	prism([Vector2(-.305, .936), Vector2(-.229, 1.082), Vector2(.229, 1.082), Vector2(.305, .936)],
		-1.669, .581, TRIM)
	box(Vector3(0, 1.018, -1.684), Vector3(.428, .065, .035), BLACK)
	joint = Joint.FIXED
	for s: float in [-1., 1.]:
		_deck_stripe(s * .174, .236, PALE)
		box(Vector3(s * .174, d.roof_y + .046, .154), Vector3(.236, .013, .791), PALE)
		_lamp(Vector3(s * .691, .65, front - .059), .164, LAMP)
		_lamp(Vector3(s * .41, .64, front - .093), .111, AMBER)
		box(Vector3(s * .511, .309, front - .08), Vector3(.205, .061, .054), AMBER)
		for i in 3:
			var p := Vector3(s * (.407 + .151 * i), .734, rear + .063)
			var tilt := Basis(Vector3.BACK, -s * .14)
			box(p, Vector3(.12, .269, .054), METAL, tilt)
			box(p + Vector3.BACK * .029, Vector3(.083, .233, .042), TAIL, tilt)
		_exhaust(Vector3(s * .623, .251, rear + .112), .88)
		beam(Vector3(s * .909, .424, -.837), Vector3(s * .925, .446, .797), .021, .059, ACCENT)
		beam(Vector3(s * .909, .511, -.837), Vector3(s * .926, .533, .797), .017, .021, ACCENT)
	var foot := minf(d.at(d.cabin.x).z, d.at(d.cabin.w).z)
	for i in range(1, 6):
		var t := i / 6.
		var pos := Vector3(0, lerpf(d.roof_y, foot, t) + .045, lerpf(d.cabin.z, d.cabin.w, t))
		box(pos, Vector3(1.176 + .216 * t, .035, .152), TRIM)


func _stock() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.216, .591, .217, .458, 2)
	_deck_stripe(.295, .185, PALE)
	_deck_stripe(.446, .066, AQUA)
	box(Vector3(0, .149, front - .076), Vector3(1.758, .067, .306), TRIM)
	box(Vector3(0, .174, front - .218), Vector3(1.742, .044, .03), AQUA)
	box(Vector3(0, .722, rear + .051), Vector3(1.71, .279, .108), BLACK)
	box(Vector3(0, 1.132, 2.198), Vector3(1.93, .256, .057), TRIM, Basis(Vector3.RIGHT, .338))
	box(Vector3(0, 1.248, 2.238), Vector3(1.949, .028, .073), AQUA)
	_diffuser(1.701, 6)
	for s: float in [-1., 1.]:
		var start := Vector3(s * .409, .494, front - .033)
		var end := Vector3(s * .784, .566, front - .032)
		beam(start, end, .061, .139, TRIM)
		beam(start + Vector3.FORWARD * .04, end + Vector3.FORWARD * .04, .019, .055, LAMP)
		for i in 3:
			var x := s * (.378 + .164 * i)
			box(Vector3(x, .731, rear + .109), Vector3(.113, .128, .044), TAIL)
		beam(Vector3(0, 1.12, 2.181), Vector3(s * .819, 1.053, 1.719), .019, .035, METAL)
		beam(Vector3(s * .977, .152, -.842), Vector3(s * .983, .152, .867), .095, .077, TRIM)
		for i in 2:
			var pipe := Vector3(s * 1.033, .205, .477 + i * .153)
			var side := Vector3.FORWARD * s * .076
			ring(pipe, side, Vector3.UP * .052, .0, BLACK, 10)
			ring(pipe + Vector3.RIGHT * .007 * s, side, Vector3.UP * .052, .74, METAL, 10)
		_number_panel(s)
	for i in 5:
		box(Vector3((i - 2) * .078, .726, rear + .108), Vector3(.05, .021, .022), AQUA)


func _number_panel(s: float) -> void:
	joint = door_joint(s)
	var p := Vector3(s * .971, .555, -.066)
	var right := Vector3.FORWARD * s
	var up := Vector3.UP + right * .18
	var out := Vector3.RIGHT * s
	for i in 3:
		var a := right * (.441 - .046 * i)
		var b := up * (.262 - .028 * i)
		# Tag the original plate so a custom number or decal can replace it.
		quad(p - a - b, p + a - b, p + a + b, p - a + b, out, Color([BLACK, AQUA, PALE][i], 9))
		p += out * .004
	# Hand-cut numerals on both doors, legible from either side.
	for line: Vector4 in [
		Vector4(-.242, .139, -.043, .139), Vector4(-.043, .158, -.043, .0),
		Vector4(-.043, .0, -.22, -.069), Vector4(-.216, -.057, -.216, -.15),
		Vector4(-.237, -.142, -.04, -.142), Vector4(.036, .139, .239, .139),
		Vector4(.224, .147, .088, -.159),
	]:
		var a := p + right * line.x + up * line.y
		var b := p + right * line.z + up * line.w
		var w := (a - b).normalized().cross(out) * .032
		quad(a - w, a + w, b + w, b - w, out, Color(TRIM, 9))
	for i in 4:
		var a := p + right * (.449 + .078 * i) + up * (.066 + .073 * (i % 2))
		quad(a, a + right * .079, a + right * .079 + up * .076, a + up * .076, out, Color(PALE, 9))
	joint = Joint.FIXED


func _muscle() -> void:
	var front := d.nose
	var rear := d.tail
	_intake(.21, .713, .264, .481, 3)
	box(Vector3(0, .658, front - .046), Vector3(1.598, .182, .111), BLACK)
	box(Vector3(0, .744, rear + .045), Vector3(1.677, .199, .112), TRIM)
	_plate(Vector3(0, .482, rear + .062))
	_diffuser(.702, 3)
	_wing(1.92, 1.138, .821, .214)
	# Matte center of the hood, edged by two slim copper strips.
	_deck_stripe(0, .632, TRIM)
	for s: float in [-1., 1.]:
		_deck_stripe(s * .345, .027, COPPER)
		var p := Vector3(s * .576, .672, front - .108)
		var angle := Basis(Vector3.BACK, s * .142)
		box(p, Vector3(.41, .061, .041), LAMP, angle)
		box(p + Vector3(s * .173, -.052, 0), Vector3(.051, .131, .041), LAMP)
		box(Vector3(s * .671, .421, front - .064), Vector3(.14, .071, .038), TRIM)
		box(Vector3(s * .671, .421, front - .087), Vector3(.098, .023, .018), AMBER)
		for i in 2:
			var light := Vector3(s * (.394 + i * .261), .733, rear + .101)
			box(light, Vector3(.224, .129, .04), TAIL)
			box(light + Vector3.BACK * .025, Vector3(.161, .064, .02), BLACK)
			_exhaust(Vector3(s * (.468 + i * .155), .236, rear + .103), .765)
		for i in 3:
			var point := Vector3(s * (.941 + i * .012), .397, .483 + i * .11)
			beam(point, point + Vector3(0, .207, .087), .037, .052, TRIM)
		box(Vector3(s * .954, .21, 0), Vector3(.095, .082, 1.681), TRIM)
	joint = Joint.HOOD
	for i in 4:
		var z := -1.694 + .105 * i
		box(Vector3(0, d.at(z).z + .033, z), Vector3(.511 - .051 * i, .043, .074), BLACK,
			Basis(Vector3.RIGHT, .262))
	joint = Joint.FIXED
