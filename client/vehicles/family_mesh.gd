extends "res://client/vehicles/car_mesh.gd"
## MPVs, tall SUVs and city cars. Each face, lamp cluster and roof load is
## drawn into the same paintable mesh as the body. Distances are metres.

const Letters := preload("res://client/vehicles/lettering.gd")
const FOAM := Color("#e1faff")
const MARINE := Color("#13c6cf")
const TANGERINE := Color("#ff7738")
const PINK := Color("#ff5682")
const SUN := Color("#ffd458")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	cabin()
	_fascias()
	match d.id:
		"avanzo":
			_beach_wagon()
		"xania":
			_daytrip()
		"innoy":
			_executive()
		"paje":
			_desert_sport()
		"fort":
			_night_rider()
		"brio":
			_pocket_hatch()
		"panther":
			_diesel()
	return build()


func _fascias() -> void:
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	_plate(Vector3(0., d.floor_y + .336, d.tail + .041))
	_exhaust(Vector3(-.496, d.floor_y + .075, d.tail + .097), .85)
	for s: float in [-1., 1.]:
		# Second row doors. The front row is already jointed by Coachwork.
		_handle(s, .977 if d.id not in ["brio", "fit"] else .782, d.at(.865).z)
		var top := Vector3(s * d.at(.999).y, d.at(.999).z - .163, .999)
		beam(top, Vector3(s * d.at(.803).y, d.floor_y + .189, .803), .014, .012, PAINT.darkened(.36))
		joint = Joint.BUMPER
		var p := Vector3(s * .623, d.floor_y + .133, d.tail + .05)
		box(p, Vector3(.174, .061, .033), BLACK)
		box(p + Vector3.BACK * .019, Vector3(.126, .033, .011), TAIL)
		joint = Joint.FIXED
		# Door pickups, on a rail slightly inside the roof line.
		if d.id in ["innoy", "paje", "fort", "panther", "rover"]:
			var x := s * (d.roof_width - .086)
			var y := d.roof_y + .108
			var z := d.cabin.y + .124
			var end := d.cabin.z - .096
			for t: float in [z + .124, end - .147]:
				box(Vector3(x, y - .042, t), Vector3(.086, .104, .164), BLACK)
			beam(Vector3(x, y, z), Vector3(x, y, end), .055, .062, METAL)
			box(Vector3(s * (d.track + .068), d.floor_y, 0.), Vector3(.172, .078, 1.658), TRIM)
			box(Vector3(s * (d.track + .155), d.floor_y + .023, 0.), Vector3(.026, .039, 1.511), METAL)


func _intake(top: float, bottom: float, upper: float, lower: float, bars: int, chrome: bool) -> void:
	var z := d.nose - .077
	prism([Vector2(-lower, bottom), Vector2(-upper, top),
		Vector2(upper, top), Vector2(lower, bottom)], z, .095, TRIM if not chrome else METAL)
	prism([Vector2(.032 - lower, bottom + .026), Vector2(.032 - upper, top - .026),
		Vector2(upper - .032, top - .026), Vector2(lower - .032, bottom + .026)], z - .012, .036, BLACK)
	for i in bars:
		var f := float(i + 1) / (bars + 1)
		var side := lerpf(lower, upper, f)
		var tint := METAL if i == bars - 1 and chrome else EDGE
		box(Vector3(0., lerpf(bottom, top, f), z - .02),
			Vector3(2. * (side - .039), .021, .019), tint)
	var mark := Vector3(0., top - .095, z - .047)
	box(mark, Vector3(.142, .086, .042), METAL)
	box(mark + Vector3.FORWARD * .027, Vector3(.104, .051, .019), TRIM)
	box(mark + Vector3.FORWARD * .038, Vector3(.026, .026, .011), AMBER, Basis(Vector3.BACK, .785))


func _lamp_bar(s: float, a: Vector2, b: Vector2, tint: Color, rear := false, size := .062) -> void:
	# Extrude all the way into the body, even on tapered corners. Building
	# in XY keeps angled and vertical strips the same width from the front.
	var z := d.tail if rear else d.nose
	var axis := 1. if rear else -1.
	a.x *= s
	b.x *= s
	var dir := a.direction_to(b)
	var n := dir.orthogonal()
	var lip := n * (size * .5 + .026)
	var l := a - dir * .018
	var r := b + dir * .018
	prism([l - lip, l + lip, r + lip, r - lip], z + axis * .066, -axis * .169, TRIM)
	lip = n * size * .5
	prism([a - lip, a + lip, b + lip, b - lip], z + axis * .079, -axis * .023, tint)
	var point := Vector3(a.x, a.y, z + axis * .081)
	var end := Vector3(b.x, b.y, point.z)
	var stripe := Vector3(n.x, n.y, 0.) * .009
	quad(point - stripe, point + stripe, end + stripe, end - stripe,
		Vector3.BACK * axis, FOAM if tint == LAMP else Color("#ff9468"))


func _roof_wing(width: float, color: Color) -> void:
	var p := Vector3(0., d.roof_y + .023, d.cabin.z + .105)
	box(p, Vector3(width * 2., .097, .267), color, Basis(Vector3.RIGHT, .095))
	box(p + Vector3(0., -.031, .135), Vector3(.514, .046, .018), TAIL)
	for s: float in [-1., 1.]:
		box(p + Vector3(width * .871 * s, -.075, .022), Vector3(.066, .155, .173), TRIM)


func _roof_rack(z: float, length: float) -> void:
	var h := d.roof_y + .106
	for s: float in [-1., 1.]:
		var x := (d.roof_width - .096) * s
		box(Vector3(x, h - .044, z), Vector3(.067, .102, length), TRIM)
		for offset: float in [-.42, .42]:
			var t := z + offset * length
			box(Vector3(x, h - .014, t), Vector3(.123, .123, .192), BLACK)
			if s > 0.:
				box(Vector3(0., h, t), Vector3(d.roof_width * 2., .062, .107), METAL)


func _case(p: Vector3, size: Vector3, color: Color) -> void:
	box(p, size, color)
	for s: float in [-1., 1.]:
		box(p + Vector3(s * size.x * .32, 0., 0.), size * Vector3(.071, 1.04, 1.022), TRIM)
		box(p + Vector3(s * size.x * .32, .017, size.z * .51), Vector3(.071, .079, .022), SUN)
	box(p + Vector3.BACK * (size.z * .5 + .01), Vector3(.142, .033, .047), METAL)


func _beach_wagon() -> void:
	# Two boards ride side by side. The fins point up and clear the tailgate.
	_intake(.782, .294, .418, .501, 4, true)
	_roof_rack(.525, 1.68)
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.419, .664), Vector2(.738, .742), LAMP, false, .092)
		_lamp(Vector3(.651 * s, .411, d.nose - .062), .086, AMBER, BLACK)
		_lamp_bar(s, Vector2(.679, .621), Vector2(.679, .979), TAIL, true, .091)
		var p := Vector3(s * .666, 1.036, 1.981)
		beam(p, Vector3(s * .592, 1.43, 1.764), .083, .091, TAIL)
		var x := .495 * s
		var center := Vector3(x, 1.883, .541 + .084 * s)
		oval(center, Vector3(.211, .057, 1.301), MARINE if s < 0. else TANGERINE, 12, 4)
		oval(center + Vector3.UP * .051, Vector3(.036, .014, 1.104), PALE, 8, 4)
		for at: float in [-.41, .41]:
			box(Vector3(x, 1.941, .525 + at * 1.68), Vector3(.411, .033, .064), TRIM)
		var fin := center + Vector3(0., .028, .951)
		face([fin, fin + Vector3.BACK * .219, fin + Vector3(0., .153, .174)], Vector3.RIGHT, PALE)
		face([fin, fin + Vector3.BACK * .219, fin + Vector3(0., .153, .174)], Vector3.LEFT, PALE)


func _daytrip() -> void:
	# A black visor, orange skirt and two-part angular light clusters.
	_intake(.761, .269, .424, .352, 6, false)
	_roof_wing(.718, BLACK)
	box(Vector3(0., 1.614, -.606), Vector3(1.466, .057, .19), TRIM, Basis(Vector3.RIGHT, -.227))
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.418, .627), Vector2(.703, .694), LAMP)
		_lamp_bar(s, Vector2(.563, .592), Vector2(.679, .406), AMBER)
		_lamp_bar(s, Vector2(.312, .859), Vector2(.726, .877), TAIL, true)
		_lamp_bar(s, Vector2(.705, .88), Vector2(.621, .737), TAIL, true)
		var door := Vector3(.873 * s, .323, .001)
		box(door, Vector3(.075, .141, 1.53), TRIM)
		beam(door + Vector3(.042 * s, -.044, -.726), door + Vector3(.042 * s, .057, .667),
			.029, .056, TANGERINE)
		for i in 3:
			box(Vector3(s * .902, .451 + i * .021, .511 + i * .093),
				Vector3(.014, .159, .047), PALE, Basis(Vector3.RIGHT, .414))
	box(Vector3(0., .192, d.nose - .117), Vector3(1.466, .041, .081), TANGERINE)


func _executive() -> void:
	_intake(.919, .364, .426, .396, 3, true)
	_roof_wing(.783, PAINT)
	box(Vector3(0., d.roof_y + .046, .538), Vector3(.989, .024, 1.853), GLASS)
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.41, .802), Vector2(.774, .859), LAMP)
		_lamp_bar(s, Vector2(.466, .71), Vector2(.772, .729), LAMP, false, .033)
		box(Vector3(.64 * s, .457, d.nose - .059), Vector3(.269, .184, .095), TRIM)
		box(Vector3(.64 * s, .477, d.nose - .113), Vector3(.212, .083, .046), METAL)
		_lamp_bar(s, Vector2(.41, .924), Vector2(.821, .944), TAIL, true, .086)
		_lamp_bar(s, Vector2(.563, .839), Vector2(.817, .821), TAIL, true, .047)
		if s > 0.:
			_exhaust(Vector3(.484 * s, .255, d.tail + .095), .655)
		for i in range(3):
			beam(Vector3(s * .94, .771 + i * .029, 1.871), Vector3(s * .911, .739 + i * .029, 2.03),
				.046, .013, METAL)
	box(Vector3(0., .854, d.tail + .066), Vector3(.934, .043, .081), METAL)


func _desert_sport() -> void:
	_intake(.943, .411, .477, .227, 5, true)
	_roof_rack(.532, 1.673)
	_roof_wing(.813, TRIM)
	_case(Vector3(.0, 2.096, 1.271), Vector3(1.049, .172, .413), SUN)
	for i in 5:
		var p := Vector3((i - 2) * .258, 2.086, -.26)
		_lamp(p, .119, AMBER, TRIM)
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.474, .907), Vector2(.821, .953), LAMP)
		_lamp_bar(s, Vector2(.736, .518), Vector2(.736, .773), LAMP, false, .073)
		beam(Vector3(.343 * s, .675, d.nose - .108),
			Vector3(.632 * s, .301, d.nose - .081), .066, .089, METAL)
		_lamp_bar(s, Vector2(.631, .591), Vector2(.777, 1.053), TAIL, true, .076)
		_lamp_bar(s, Vector2(.643, 1.016), Vector2(.755, .931), TAIL, true, .061)
		for i in 3:
			box(Vector3(s * .954, .41 + i * .094, .605 - i * .097),
				Vector3(.058, .081, .447), ACCENT, Basis(Vector3.RIGHT, -.133))
	box(Vector3(0., .319, d.nose - .106), Vector3(.844, .201, .151), METAL)
	for i in range(-2, 3):
		box(Vector3(.127 * i, .309, d.nose - .185), Vector3(.053, .123, .016), TRIM)


func _night_rider() -> void:
	_intake(.858, .329, .399, .502, 5, false)
	_roof_wing(.829, TRIM)
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.401, .795), Vector2(.788, .834), LAMP)
		_lamp_bar(s, Vector2(.645, .541), Vector2(.726, .367), AMBER)
		_lamp_bar(s, Vector2(.326, .925), Vector2(.792, .981), TAIL, true, .072)
		_lamp_bar(s, Vector2(.669, .932), Vector2(.835, .805), TAIL, true, .051)
		var base := Vector3(.871 * s, 1.181, 1.577)
		var top := Vector3(.756 * s, 1.771, 1.345)
		quad(base, top, top + Vector3.BACK * .166, base + Vector3.BACK * .452, Vector3.RIGHT * s, TRIM)
		beam(base + Vector3.UP * .053, base + Vector3(.023 * s, .139, .397), .043, .062, METAL)
		box(Vector3(s * .908, .376, .133), Vector3(.117, .11, 1.257), TRIM)
	box(Vector3(0., 1.969, -.042), Vector3(1.357, .122, .159), BLACK)
	for i in range(8):
		box(Vector3((i - 3.5) * .162, 1.981, -.127), Vector3(.127, .065, .029), AMBER)
	box(Vector3(0., .882, d.tail + .092), Vector3(.94, .062, .061), TRIM)


func _pocket_hatch() -> void:
	_intake(.642, .212, .276, .44, 3, false)
	_roof_wing(.677, TRIM)
	_deck_stripe(-.21, .101, TRIM)
	_deck_stripe(-.298, .031, MARINE)
	for s: float in [-1., 1.]:
		var center := Vector3(.475 * s, .596, d.nose - .047)
		var tilt := Basis(Vector3.BACK, .273 * s)
		oval(center, Vector3(.207, .133, .087), TRIM, 10, 5, tilt)
		_lamp(center + Vector3(-.022 * s, 0., -.072), .083, LAMP)
		_lamp(Vector3(.548 * s, .313, d.nose - .066), .078, AMBER, TRIM)
		_lamp_bar(s, Vector2(.415, .803), Vector2(.687, .736), TAIL, true)
		_lamp_bar(s, Vector2(.663, .776), Vector2(.684, .553), TAIL, true, .076)
		for j in 6:
			var p := Vector3(.863 * s, .37 + (j % 2) * .094, .631 - j * .099)
			box(p, Vector3(.019, .094, .094), MARINE if j % 2 else TRIM)
	box(Vector3(0., .818, d.tail + .026), Vector3(.984, .19, .055), TRIM)
	box(Vector3(0., .836, d.tail + .072), Vector3(.19, .042, .043), METAL)


func _diesel() -> void:
	_intake(.791, .515, .431, .431, 4, true)
	_roof_rack(.653, 1.852)
	_case(Vector3(-.233, 2.045, 1.327), Vector3(.713, .229, .635), TANGERINE)
	_case(Vector3(.395, 2.031, 1.277), Vector3(.44, .199, .641), MARINE)
	for s: float in [-1., 1.]:
		_lamp_bar(s, Vector2(.437, .687), Vector2(.762, .687), LAMP, false, .123)
		_lamp_bar(s, Vector2(.513, .537), Vector2(.762, .537), AMBER, false, .036)
		_lamp_bar(s, Vector2(.692, .577), Vector2(.692, .959), TAIL, true, .125)
		box(Vector3(.689 * s, .788, d.tail + .067), Vector3(.163, .062, .05), AMBER)
		var guard := Vector3(.439 * s, .575, -2.283)
		box(guard, Vector3(.086, .497, .096), TRIM)
		beam(guard + Vector3.UP * .219, Vector3(.797 * s, .784, -2.268), .047, .052, METAL)
		for i in range(1, d.sections.size()):
			var a := d.sections[i - 1]
			var b := d.sections[i]
			var start := Vector3(s * (a.y + .013), .851, a.x)
			var end := Vector3(s * (b.y + .013), .851, b.x)
			beam(start, end, .029, .052, SUN)
			beam(start + Vector3.UP * .061, end + Vector3.UP * .061, .023, .047, PALE)
	box(Vector3(0., .372, -2.26), Vector3(1.697, .089, .129), METAL)
	box(Vector3(0., .773, -2.277), Vector3(.928, .057, .057), TRIM)
	Letters.draw(self, "DIESEL", Vector3(0., .927, d.tail + .062), .018, PALE)
