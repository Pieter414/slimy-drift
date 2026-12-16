extends "res://client/vehicles/family_mesh.gd"
## A rug on glimmering runes, a self-opening casket and one remarkably
## mobile cubicle. These have individual structures instead of a car shell.

const PLUM := Color("#481753")
const SILK := Color("#ffcc62")
const JADE := Color("#2ae0bb")
const FLASH := Color(.451, 1., .939, 4.)
const WOOD := Color("#bb6641")
const PARCHMENT := Color("#ffe3ac")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	match d.id:
		"carpet":
			_carpet()
		"coffin":
			_coffin()
		"desk":
			_office()
	return build()


func _carpet() -> void:
	# Intricate, but all on one surface. Keep each motif short enough that
	# its vertices follow the same travelling wave as the cloth underneath.
	joint = Joint.CLOTH
	for i in 22:
		var a := _rug_line(i)
		var b := _rug_line(i + 1)
		var lower := Vector3.DOWN * .049
		var right := Vector3.RIGHT * .859
		quad(a - right, a + right, b + right, b - right, Vector3.UP, PAINT)
		quad(a - right + lower, a + right + lower, b + right + lower, b - right + lower, Vector3.DOWN, PLUM)
		for s: float in [-1., 1.]:
			var x := Vector3.RIGHT * s
			var u := a + right * s
			var v := b + right * s
			quad(u, v, v + lower, u + lower, x, SILK)
			beam(u, v, .051, .059, SILK)
			var p := u - x * .135
			var q := v - x * .135
			beam(p, q, .188, .031, PLUM)
			beam((p + q) * .5 - x * .066, (p + q) * .5 + x * .066, .088, .041,
				MARINE if i % 2 else TANGERINE)
			beam(u - x * .245, v - x * .245, .029, .042, SILK)
	for k: float in [-1., 1.]:
		for i in 3:
			var y := .459 + i * .05
			var p := Vector3(0., y, (.63 + .336 * i) * k)
			var col := SILK if i % 2 else JADE
			ring(p, Vector3.RIGHT * .433, Vector3.FORWARD * .211, .717, col, 4)
			ring(p + Vector3.UP * .001, Vector3.RIGHT * .203, Vector3.FORWARD * .098, 0., PLUM, 4)
		var end := _rug_line(22 if k > 0. else 0)
		beam(end + Vector3.LEFT * .861, end + Vector3.RIGHT * .861, .108, .104, SILK)
		for i in range(-7, 8):
			var p := end + Vector3.RIGHT * .115 * i
			var q := p + Vector3(.008 * i, -.091 - .069 * (i % 2), .164 * k)
			beam(p, q, .023, .026, PARCHMENT)
			oval(q, Vector3(.045, .073, .051), SILK if i % 2 else PINK, 6, 3)
		for s: float in [-1., 1.]:
			_lamp(end + Vector3(.667 * s, .048, .034 * k), .126, TAIL if k > 0. else LAMP, PLUM)
	# Enchanted side flaps open when struck. The ruby on the nose and
	# rear embroidered badge are independent detachable pieces.
	for s: float in [-1., 1.]:
		joint = door_joint(s)
		var p := Vector3(.856 * s, .411, -.744)
		beam(p, p + Vector3.BACK * 1.488, .08, .073, SILK)
		for i in 8:
			var top := p + Vector3.BACK * (.082 + .185 * i)
			var tassel := top + Vector3(.075 * s, -.154, .014)
			beam(top, tassel, .026, .026, SILK)
			oval(tassel, Vector3(.05, .088, .051), JADE if i % 3 else SILK, 6, 3)
	joint = Joint.HOOD
	oval(Vector3(0., .566, -1.242), Vector3(.222, .066, .171), SILK)
	oval(Vector3(0., .646, -1.242), Vector3(.15, .147, .15), GLASS, 8, 4)
	oval(Vector3(-.037, .713, -1.338), Vector3(.041, .04, .042), FLASH, 6, 3)
	joint = Joint.BUMPER
	_plate(Vector3(0., .642, 1.659))
	joint = Joint.FIXED
	oval(Vector3(0., .471, .03), Vector3(.572, .107, .492), PLUM, 12, 5)
	oval(Vector3(0., .493, .03), Vector3(.568, .044, .496), SILK, 12, 4)


func _rug_line(index: int) -> Vector3:
	var t := (index - 11) / 11.
	return Vector3(0., .425 + .184 * pow(absf(t), 4.), t * 1.621)


func _coffin() -> void:
	var cap := Vector3.UP * .821
	box(Vector3(.0, .33, .0), Vector3(.931, .237, 2.713), BLACK)
	for s: float in [-1., 1.]:
		for i in range(1, d.sections.size()):
			var p := d.sections[i - 1]
			var q := d.sections[i]
			var a := Vector3(s * p.y, 0., p.x)
			var b := Vector3(s * q.y, 0., q.x)
			var low := Vector3.UP * .281
			var x := Vector3.RIGHT * s
			quad(a + cap, b + cap, b * .826 + low, a * .826 + low, x, PAINT)
			quad(a + cap, b + cap, cap + Vector3.BACK * b.z, cap + Vector3.BACK * a.z, Vector3.UP, PLUM)
			beam(a + cap, b + cap, .071, .068, SILK)
			beam(a * .831 + low, b * .831 + low, .088, .063, TRIM)
			if i == 2:
				joint = door_joint(s)
			# Three polished handles down either side.
			var handle := (a + b) * .477 + Vector3.UP * .606
			for t: float in [-1., 1.]:
				var p0 := handle + Vector3.BACK * .144 * t
				beam(p0 - x * .041, p0 + x * .122, .067, .082, METAL)
			beam(handle + x * .121 - Vector3.BACK * .179,
				handle + x * .121 + Vector3.BACK * .179, .052, .047, SILK)
			joint = Joint.FIXED
			# Sloped lid, front half hinged at the shoulders.
			if i == 1:
				joint = Joint.ACCESSORY
			var v := cap + Vector3.UP * .083
			quad(a + cap, b + cap, b + v, a + v, x, PLUM)
			quad(a + v, b + v, v + Vector3.BACK * b.z, v + Vector3.BACK * a.z, Vector3.UP, PAINT)
			beam(a + v, b + v, .035, .038, SILK)
			joint = Joint.FIXED
	for i in [0, -1]:
		var q := d.sections[i]
		var side := Vector3.RIGHT * q.y
		var lower := Vector3.UP * .28 + Vector3.BACK * .826 * q.x
		var upper := cap + Vector3.BACK * q.x
		var facing := Vector3.FORWARD if i == 0 else Vector3.BACK
		quad(lower + side * .826, lower - side * .826, upper - side, upper + side, facing, PAINT)
		beam(upper + side, upper - side, .071, .068, SILK)
		if i == 0:
			joint = Joint.ACCESSORY
		box(upper + Vector3.UP * .045, Vector3(2. * side.x, .084, .019), PLUM)
		joint = Joint.FIXED
		for s: float in [-1., 1.]:
			var lamp := upper + Vector3(.359 * s, -.182, -.058 * facing.z)
			_lamp(lamp, .103, LAMP if i == 0 else TAIL, BLACK)
	joint = Joint.ACCESSORY
	box(Vector3(0., .926, -.982), Vector3(.597, .05, .598), PLUM, Basis(Vector3.UP, PI / 4.))
	# A tiny glow-eyed skull on the creaking lid.
	oval(Vector3(0., .97, -.982), Vector3(.222, .071, .223), PARCHMENT, 10, 4)
	for s: float in [-1., 1.]:
		oval(Vector3(s * .092, 1.026, -1.006), Vector3(.066, .029, .088), BLACK, 8, 4)
		oval(Vector3(s * .092, 1.048, -1.008), Vector3(.023, .012, .039), FLASH, 6, 3)
	for i in 3:
		box(Vector3(.082 * (i - 1), .975, -.803), Vector3(.061, .064, .165), PARCHMENT)
	joint = Joint.HOOD
	box(Vector3(0., .621, -1.437), Vector3(.427, .207, .126), TRIM)
	box(Vector3(0., .643, -1.505), Vector3(.341, .112, .057), GLASS)
	Letters.draw(self, "RIP", Vector3(0., .641, -1.537), .014, FLASH, -1.)
	joint = Joint.BUMPER
	box(Vector3(0., .384, 1.392), Vector3(.973, .178, .246), PLUM)
	_plate(Vector3(0., .401, 1.515))
	joint = Joint.FIXED
	for s: float in [-1., 1.]:
		var candle := Vector3(s * .384, .969, 1.031)
		oval(candle, Vector3(.121, .073, .121), SILK, 8, 4)
		box(candle + Vector3.UP * .111, Vector3(.122, .262, .122), PARCHMENT)
		oval(candle + Vector3.UP * .327, Vector3(.064, .119, .062), AMBER, 7, 4)


func _office() -> void:
	# Rolling pedestal drawers and an overhanging desk top.
	for s: float in [-1., 1.]:
		box(Vector3(.558 * s, .626, .0), Vector3(.417, .682, 1.989), TRIM)
		box(Vector3(.558 * s, .843, .0), Vector3(.451, .294, 2.076), PAINT)
		_lamp(Vector3(.561 * s, .831, -1.052), .127, LAMP, TRIM)
		for i in 3:
			var pos := Vector3(.554 * s, .435 + .208 * i, .993)
			box(pos, Vector3(.384, .186, .106), PAINT)
			box(pos + Vector3.BACK * .084, Vector3(.209, .047, .056), TAIL if i == 2 else METAL)
		joint = door_joint(s)
		box(Vector3(.783 * s, .618, .102), Vector3(.089, .529, .986), PAINT)
		box(Vector3(.828 * s, .673, .472), Vector3(.031, .122, .067), METAL)
		joint = Joint.FIXED
	box(Vector3(0., .963, 0.), Vector3(1.787, .153, 2.265), WOOD)
	box(Vector3(0., 1.023, .0), Vector3(1.803, .061, 2.273), PARCHMENT)
	box(Vector3(0., .687, -.957), Vector3(.801, .424, .141), EDGE)
	box(Vector3(0., .634, -1.039), Vector3(.614, .3, .056), BLACK)
	Letters.draw(self, "OOO", Vector3(0., .635, -1.076), .027, LAMP, -1.)
	joint = Joint.BUMPER
	box(Vector3(0., .326, 1.016), Vector3(1.606, .16, .133), BLACK)
	_plate(Vector3(0., .334, 1.102))
	joint = Joint.FIXED
	# Monitor on a spring base, sticky notes, a keyboard, coffee and receipts.
	box(Vector3(-.022, 1.075, -.821), Vector3(.614, .058, .343), TRIM)
	joint = Joint.ACCESSORY
	box(Vector3(-.022, 1.252, -.822), Vector3(.119, .31, .113), EDGE)
	box(Vector3(-.022, 1.54, -.822), Vector3(1.197, .667, .136), BLACK)
	box(Vector3(-.022, 1.553, -.748), Vector3(1.122, .564, .022), GLASS)
	box(Vector3(-.022, 1.737, -.731), Vector3(.821, .056, .019), TANGERINE)
	Letters.draw(self, "NO SIGNAL", Vector3(-.022, 1.535, -.728), .016, FLASH)
	for i in 4:
		box(Vector3(-.319 + i * .048, 1.309, -.727), Vector3(.032, .046, .026),
			[MARINE, SUN, PINK, FOAM][i])
	oval(Vector3(.396, 1.287, -.725), Vector3(.012, .012, .023), FLASH, 6, 3)
	for i in 6:
		box(Vector3(.296 + i * .036, 1.711, -.893), Vector3(.018, .139, .027), EDGE)
	box(Vector3(-.021, 1.53, -.902), Vector3(.426, .244, .046), TRIM)
	Letters.draw(self, "PC", Vector3(-.022, 1.53, -.931), .018, FOAM, -1.)
	for i in 2:
		var axis := Basis(Vector3.BACK, .145 if i else -.084)
		var q := Vector3(.479 - i * .163, 1.273, -.707)
		box(q, Vector3(.157, .151, .014), SUN if i else PINK, axis)
		for j in 2:
			box(q + Vector3(0., .022 - j * .045, .011), Vector3(.108 - j * .038, .019, .008), TRIM, axis)
	joint = Joint.FIXED
	box(Vector3(0., 1.077, .227), Vector3(1.004, .044, .851), TRIM)
	box(Vector3(0., 1.074, -.42), Vector3(.829, .048, .29), BLACK)
	for i in 11:
		for j in 3:
			var key := Vector3((i - 5) * .071, 1.105, -.511 + j * .084)
			box(key, Vector3(.062, .026, .071), PINK if i == 10 else FOAM)
	oval(Vector3(.618, 1.077, -.238), Vector3(.076, .068, .123), BLACK)
	for i in 4:
		var axis := Basis(Vector3.UP, .07 * i)
		var p := Vector3(.452, 1.068 + i * .019, .86)
		box(p, Vector3(.527, .017, .396), PALE, axis)
		if i == 3:
			for j in 3:
				box(p + axis * Vector3(-.04, .011, -.093 + .087 * j),
					Vector3(.311 - .061 * j, .007, .026), EDGE, axis)
	joint = Joint.HOOD
	var mug := Vector3(-.674, 1.213, -.593)
	oval(mug, Vector3(.149, .18, .149), PAINT)
	oval(mug + Vector3.LEFT * .141, Vector3(.073, .092, .049), PAINT)
	oval(mug + Vector3.UP * .103, Vector3(.146, .067, .146), FOAM)
	oval(mug + Vector3.UP * .144, Vector3(.116, .041, .116), Color("#6c3414"))
	joint = Joint.FIXED
