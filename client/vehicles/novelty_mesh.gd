extends "res://client/vehicles/car_mesh.gd"
## Compact and unconventional entries use their own frames instead of
## inheriting a conventional car's wheel arches or window shape.

const RED := Color("#ff3659")
const TOMATO := Color("#fc482a")
const MINT := Color("#31fbc5")
const MILK := Color("#fff1c8")
const BREAD := Color("#f2a047")
const GOLD := Color("#ffb514")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	match d.id:
		"peel":
			_bubble()
		"cart":
			_basket()
		"fork":
			_loader()
		"chair":
			_office()
	return build()


func _bubble() -> void:
	var front := d.nose
	var rear := d.tail
	# One rear contact, two outboard front wheels in individual round pods.
	box(Vector3(0, .611, 0), Vector3(1.044, .626, 1.977), PAINT)
	oval(Vector3(0, .642, -.972), Vector3(.564, .361, .299), PAINT, 12, 6)
	oval(Vector3(0, .711, .897), Vector3(.533, .283, .313), PAINT, 12, 6)
	box(Vector3(0, .349, -.194), Vector3(1.117, .266, 1.468), TRIM)
	cabin()
	# Single round headlamp, peeking through the removable bonnet.
	joint = Joint.HOOD
	oval(Vector3(0, .817, -.97), Vector3(.394, .222, .306), PAINT)
	_lamp(Vector3(0, .818, front + .006), .195, LAMP)
	joint = Joint.FIXED
	for i in 3:
		box(Vector3(0, .457 + i * .051, front - .008), Vector3(.464, .022, .041), TRIM)
		box(Vector3(0, .764 + i * .051, rear - .014), Vector3(.491, .022, .041), BLACK)
	box(Vector3(0, .371, front - .062), Vector3(1.038, .084, .103), METAL)
	joint = Joint.BUMPER
	box(Vector3(0, .479, rear + .034), Vector3(1.039, .093, .132), METAL)
	_plate(Vector3(0, .578, rear + .049))
	joint = Joint.FIXED
	for s: float in [-1., 1.]:
		for i in 9:
			var a := PI * i / 9.
			var b := PI * (i + 1) / 9.
			var axle := Vector3(.657 * s, .262, -.739)
			var p := axle + Vector3(0, .333 * sin(a), .333 * cos(a))
			var q := axle + Vector3(0, .333 * sin(b), .333 * cos(b))
			beam(p, q, .259, .054, PAINT)
			beam(p + Vector3.RIGHT * s * .128, q + Vector3.RIGHT * s * .128, .023, .036, MILK)
		_lamp(Vector3(s * .415, .64, -1.18), .075, AMBER)
		_lamp(Vector3(s * .378, .708, 1.126), .097, TAIL)
		joint = door_joint(s)
		box(Vector3(s * .534, .64, .147), Vector3(.063, .662, 1.127), PAINT)
		box(Vector3(s * .567, .876, .147), Vector3(.016, .057, 1.119), MILK)
		box(Vector3(s * .58, .796, .493), Vector3(.03, .047, .143), TRIM)
		joint = Joint.FIXED
		var stalk := Vector3(s * .516, .781, -.631)
		beam(stalk, stalk + Vector3(s * .215, .201, -.087), .021, .024, METAL)
		oval(stalk + Vector3(s * .215, .201, -.087), Vector3(.079, .081, .024), TRIM, 8, 4)
	_exhaust(Vector3(-.354, .341, 1.066), .627)


func _basket() -> void:
	# Shop trolley with slender tapered rails and a low shelf between casters.
	for i in 9:
		var z := -.954 + .237 * i
		box(Vector3(0, .417, z), Vector3(1.293, .036, .03), METAL)
	box(Vector3(0, .681, -.146), Vector3(1.287, .088, 1.81), TRIM)
	box(Vector3(0, .433, -1.268), Vector3(1.339, .087, .096), METAL)
	for s: float in [-1., 1.]:
		var out := Vector3.RIGHT * s
		var a := Vector3(.653 * s, .404, -1.278)
		var b := Vector3(.653 * s, .407, 1.197)
		var c := Vector3(.689 * s, 1.55, 1.354)
		var e := Vector3(.711 * s, 1.465, -1.245)
		beam(a, b, .088, .081, METAL)
		beam(b, c, .095, .101, METAL)
		beam(a, c, .052, .084, METAL)
		beam(a + Vector3(0., .292, .237), e, .079, .061, METAL)
		beam(c, c - Vector3.BACK * .326, .123, .125, PAINT)
		for k in [0, 2]:
			var p := d.wheel(k + int(s > 0.))
			beam(p + out * .122, p + out * .111 + Vector3.UP * .204, .043, .105, TRIM)
			beam(p + out * .113 + Vector3.UP * .204, p + Vector3.UP * .204, .041, .114, TRIM)
		joint = door_joint(s)
		var upper := c - Vector3.BACK * .321
		var toe := a + Vector3(0., .295, .231)
		var heel := b + Vector3(0., .292, -.346)
		beam(e, upper, .085, .076, PAINT)
		for j in 5:
			var f := j / 5.
			beam(toe.lerp(e, f), heel.lerp(upper, f), .032, .039, METAL)
		for i in 13:
			beam(toe.lerp(heel, i / 12.), e.lerp(upper, i / 12.), .033, .034, METAL)
		var label := Vector3(.685 * s, 1.071, -.16)
		box(label, Vector3(.068, .517, .831), PAINT)
		box(label + out * .036, Vector3(.012, .051, .798), ACCENT)
		joint = Joint.FIXED
		_lamp(Vector3(.486 * s, .439, -1.324), .096, LAMP, TRIM)
		box(Vector3(.516 * s, 1.502, 1.081), Vector3(.191, .144, .127), TRIM)
		_lamp(Vector3(.516 * s, 1.475, 1.139), .094, TAIL, TRIM)
	for z: float in [-1., 1.]:
		var low := Vector3(0, .695, -.104 + z * .942)
		var high := Vector3(0, 1.5 + z * .044, -.107 + z * 1.14)
		box(high, Vector3(1.466, .078, .073), PAINT)
		for i in 5:
			box(low.lerp(high, i / 5.), Vector3(1.35, .036, .028), METAL)
		for i in 8:
			var dx := Vector3.RIGHT * ((i - 3.5) * .178)
			beam(low + dx, high + dx, .028, .031, METAL)
	box(Vector3(0, 1.55, 1.362), Vector3(1.468, .153, .157), PAINT)
	box(Vector3(0, 1.565, 1.363), Vector3(1.116, .163, .181), MILK)
	# The seat and register are fixed. A collision scatters the groceries.
	box(Vector3(0, 1.334, .283), Vector3(1.158, .111, .891), PAINT)
	box(Vector3(0, 1.219, .283), Vector3(1.037, .151, .805), TRIM)
	box(Vector3(0, 1.287, -1.258), Vector3(.809, .308, .072), TRIM)
	box(Vector3(0, 1.287, -1.295), Vector3(.716, .211, .018), GLASS)
	for i in 12:
		box(Vector3((i - 5.5) * .049, 1.289, -1.308), Vector3(.01 + (i % 3) * .009, .151, .016), PALE)
	joint = Joint.BUMPER
	box(Vector3(0, .424, 1.179), Vector3(1.443, .116, .157), PAINT)
	_plate(Vector3(0, .426, 1.269))
	joint = Joint.HOOD
	for s: float in [-1., 1.]:
		var angle := Basis(Vector3.BACK, .29 * s) * Basis(Vector3.RIGHT, -.19)
		var pos := Vector3(-.337 + .121*s, 1.269, -.69 + s * .104)
		oval(pos, Vector3(.141, .58 - .124*s, .124), BREAD, 8, 6, angle)
		for j in 3:
			var score := pos + angle * Vector3(0., .087 * j + .136, .109)
			box(score, Vector3(.137, .025, .027), MILK, angle * Basis(Vector3.BACK, .37))
	for i in 4:
		var p := Vector3(.144 + .269 * (i % 2), 1.195 + i * .05, -.607 - .134 * (i / 2))
		oval(p, Vector3.ONE * .22, TOMATO if i % 2 else Color("#b2df45"), 8, 5)
		oval(p + Vector3.UP * .223, Vector3(.088, .021, .045), Color("#32b748"), 7, 4)
	joint = Joint.FIXED


func _loader() -> void:
	# Rear counterweight, operator's floor, and a cage with clear sightlines.
	box(Vector3(0, .383, .127), Vector3(1.259, .462, 2.317), TRIM)
	box(Vector3(0, .76, 1.126), Vector3(1.341, .804, .893), PAINT)
	oval(Vector3(0, .719, 1.407), Vector3(.682, .45, .319), PAINT, 10, 5)
	box(Vector3(0, .683, .145), Vector3(1.383, .123, 1.284), PAINT)
	box(Vector3(0, 1.889, .124), Vector3(1.489, .117, 1.348), PAINT)
	box(Vector3(0, 1.234, .773), Vector3(1.078, 1.008, .06), GLASS)
	box(Vector3(0, .861, .253), Vector3(.717, .163, .662), BLACK)
	box(Vector3(0, 1.129, .561), Vector3(.689, .548, .151), TRIM, Basis(Vector3.RIGHT, .113))
	beam(Vector3(-.126, .594, -.356), Vector3(-.126, 1.031, -.21), .056, .058, TRIM)
	var steering := Basis(Vector3.RIGHT, .48)
	for s: float in [-1., 1.]:
		ring(Vector3(-.126, 1.031, -.21), steering.x * .178, steering.z * .16 * s, .764, TRIM)
		var x := .649 * s
		for z: float in [-.448, .727]:
			beam(Vector3(x, .649, z), Vector3(x, 1.899, z), .089, .096, BLACK)
		joint = door_joint(s)
		box(Vector3(x, .633, .216), Vector3(.133, .713, .889), PAINT)
		beam(Vector3(x, .966, -.231), Vector3(x, 1.263, .687), .063, .057, BLACK)
		joint = Joint.FIXED
		# Rails and hydraulic rams, capped by a pair of work lamps.
		box(Vector3(s * .51, 1.164, -.994), Vector3(.139, 2.168, .164), BLACK)
		box(Vector3(s * .517, 1.213, -1.088), Vector3(.061, 2.011, .055), METAL)
		box(Vector3(s * .334, .886, -.945), Vector3(.098, 1.312, .136), PAINT)
		box(Vector3(s * .334, 1.676, -.945), Vector3(.063, .81, .065), METAL)
		_lamp(Vector3(s * .544, 2.082, -1.128), .131, LAMP)
		_lamp(Vector3(s * .461, .884, 1.639), .102, TAIL, TRIM)
		joint = Joint.FORKS
		box(Vector3(s * .426, .126, -1.664), Vector3(.181, .096, 1.186), EDGE)
		box(Vector3(s * .426, .449, -1.182), Vector3(.185, .709, .142), TRIM)
		box(Vector3(s * .426, .134, -2.184), Vector3(.19, .102, .118), AMBER)
		joint = Joint.FIXED
	box(Vector3(0., 2.17, -.998), Vector3(1.236, .138, .153), BLACK)
	joint = Joint.FORKS
	box(Vector3(0., .614, -1.113), Vector3(1.317, .278, .098), TRIM)
	for i in 6:
		var a := Vector3(-.551 + .183 * i, .499, -1.171)
		beam(a, a + Vector3(.099, .226, 0), .032, .086, GOLD)
	joint = Joint.HOOD
	oval(Vector3(0, 1.312, 1.248), Vector3(.671, .212, .221), METAL, 12, 6)
	for s: float in [-1., 1.]:
		box(Vector3(s * .329, 1.312, 1.248), Vector3(.051, .398, .412), TRIM)
	joint = Joint.BUMPER
	box(Vector3(0, .424, 1.648), Vector3(1.387, .196, .204), BLACK)
	_plate(Vector3(0, .434, 1.774))
	joint = Joint.FIXED
	oval(Vector3(-.548, 2.006, .684), Vector3(.089, .132, .089), AMBER, 8, 4)


func _office() -> void:
	# Five caster base. Each arm terminates just above a rolling wheel.
	for i in d.wheel_count:
		var p := d.wheel(i)
		var axis := Vector3(p.x, 0., p.z).normalized()
		var top := p + Vector3.UP * d.radius
		beam(Vector3.UP * .446, top - axis * .176, .141, .114, EDGE)
		beam(top - axis * .18, top, .123, .107, PAINT)
		box(top, Vector3(.151, .087, .16), TRIM)
	box(Vector3(0., .55, 0), Vector3(.261, .437, .254), TRIM)
	box(Vector3(0., .735, 0), Vector3(.157, .267, .164), METAL)
	beam(Vector3(0., .728, 0.), Vector3(.668, .511, .159), .058, .053, TRIM)
	box(Vector3(.681, .509, .154), Vector3(.213, .088, .123), RED)
	# Slime faces the chase camera. A short lumbar pad sits toward the nose.
	oval(Vector3(0, .853, .094), Vector3(.799, .172, .682), BLACK, 12, 5)
	oval(Vector3(0, .967, .094), Vector3(.798, .149, .681), PAINT, 12, 5)
	oval(Vector3(0, 1.069, .094), Vector3(.735, .114, .644), TRIM, 12, 5)
	var tilt := Basis(Vector3.RIGHT, -.257)
	box(Vector3(0., 1.013, -.566), Vector3(.258, .449, .132), TRIM, tilt)
	oval(Vector3(0., 1.245, -.619), Vector3(.666, .257, .161), PAINT, 12, 6, tilt)
	oval(Vector3(0., 1.23, -.522), Vector3(.584, .207, .086), TRIM, 12, 5, tilt)
	for s: float in [-1., 1.]:
		var base := Vector3(s * .642, .826, -.15)
		joint = door_joint(s)
		beam(base, base + Vector3(s * .069, .418, 0.), .111, .147, METAL)
		box(Vector3(s * .714, 1.251, -.009), Vector3(.169, .121, .833), TRIM)
		box(Vector3(s * .714, 1.175, -.011), Vector3(.216, .046, .786), PAINT)
		box(Vector3(s * .714, 1.31, -.009), Vector3(.191, .067, .792), BLACK)
		joint = Joint.FIXED
		_lamp(Vector3(s * .467, 1.238, -.721), .093, LAMP)
		_lamp(Vector3(s * .417, .901, .642), .079, TAIL)
	joint = Joint.BUMPER
	box(Vector3(0., .846, .677), Vector3(.751, .212, .167), PAINT)
	_plate(Vector3(0., .848, .785))
	for s: float in [-1., 1.]:
		box(Vector3(s * .292, .848, .772), Vector3(.051, .18, .033), GOLD)
	joint = Joint.HOOD
	# A screen with a graph and a stack of reports to lose on impact.
	box(Vector3(0., 1.227, -.802), Vector3(.571, .382, .036), BLACK, tilt)
	box(Vector3(0., 1.219, -.832), Vector3(.528, .349, .024), GLASS, tilt)
	for i in 5:
		var h := [.084, .111, .184, .093, .24][i] as float
		box(Vector3(0., 1.219, -.863) + tilt * Vector3(-.188 + .094 * i, -.13 + h * .5, 0),
			Vector3(.051, h, .026), MINT if i != 3 else RED, tilt)
	for i in 3:
		var p := Vector3(-.28 - .023 * i, 1.433 + .018*i, -.677)
		box(p, Vector3(.393, .021, .32), MILK if i != 1 else GOLD, Basis(Vector3.UP, i * .204))
	joint = Joint.FIXED
