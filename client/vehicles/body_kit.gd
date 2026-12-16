extends "res://client/vehicles/coachwork.gd"
## Optional trim shares one material and one surface with the licence plate.
## Decorative mounting points are derived from the existing shell or axle.
const Letters := preload("res://client/vehicles/lettering.gd")
const Style := preload("res://client/game/driver_style.gd")
const NEON := Color(.153, .982, .735, 4.)
const GOLD := Color(1., .74, .18, 4.)


func make(spec: Spec, style: int, plate_mount: Vector3, plate_joint: int) -> ArrayMesh:
	d = spec
	var kit := Style.read(style, "kit")
	var wing := Style.read(style, "wing")
	var text := Style.plate(style)
	var embroidery := d.id == "carpet" and (Style.read(style, "number") or Style.read(style, "decal"))
	if not (kit or wing or embroidery) and text.is_empty():
		return null
	if embroidery:
		for s: float in [-1., 1.]:
			joint = door_joint(s)
			box(Vector3(.918 * s, .42, .07), Vector3(.054, .367, .821), PAINT)
			box(Vector3(.921 * s, .596, .07), Vector3(.058, .04, .834), GOLD)
		joint = Joint.FIXED
	if kit:
		_sills(kit)
	if wing:
		_wing(wing)
	if text:
		joint = plate_joint
		_inscription(text, plate_mount)
	return build()


func _sills(kit: int) -> void:
	var x := d.at(0.).y
	var y := maxf(.126, d.floor_y + .007)
	var length := d.wheel_z.y - d.wheel_z.x - 2. * d.radius - .197
	var z := (d.wheel_z.x + d.wheel_z.y) * .5
	var tint := NEON if kit == 3 else METAL if kit == 2 else PAINT
	# Wrap beneath the floor to keep the running boards attached even
	# on the narrow novelty vehicles and at full suspension travel.
	box(Vector3(0., y, z), Vector3(x * 2.12, .083, length), TRIM)
	for side: float in [-1., 1.]:
		var rail := Vector3(side * (x + .062), y, z)
		box(rail, Vector3(.154, .117, length), BLACK)
		box(rail + Vector3(side * .08, .013, 0.), Vector3(.024, .049, length), tint)
		if kit == 2:
			for i in 4:
				var a := (i / 3. - .5) * length * .73
				box(rail + Vector3(.05 * side, .062, a), Vector3(.138, .013, .046), EDGE)
			var flap := Vector3(side * d.track, y + .105, d.wheel_z.y + d.radius + .064)
			box(flap, Vector3(d.radius * .73, .304, .041), BLACK)
			box(flap + Vector3(0., -.094, .025), Vector3(.16, .043, .013), AMBER)
		else:
			var start := rail + Vector3(0., .046, length * .25)
			beam(start, rail + Vector3(side * .062, .189, length * .493), .068, .041, tint)
	if d.id in ["bajaj", "peel", "chair", "fork", "skiff", "becak", "carpet", "digger", "desk", "coffin"]:
		return
	var width := d.at(d.nose).y * 2.12
	var tip := Vector3(0., y + .018, d.nose - .032)
	box(tip, Vector3(width, .091, .312), BLACK)
	box(tip + Vector3.FORWARD * .15, Vector3(width, .039, .033), tint)
	if kit == 2:
		for i in 5:
			box(tip + Vector3((i - 2) * width * .147, .043, -.154),
				Vector3(.052, .131, .048), METAL)


func _wing(wing: int) -> void:
	# Use roof anchors on upright buses and hatchbacks. The slab above
	# a low tail needs stanchions to clear the car's factory aero.
	var roof := d.cabin.w > d.tail - .233 or d.id in [
		"fridge", "loo", "safari", "bajaj", "sundae", "bus", "medic", "banso",
		"angkot", "trans", "metro", "sprint", "brick", "pip"]
	if d.id in ["civic", "zed", "cyber"]:
		roof = false
	var z := d.cabin.z - .037 if roof else d.tail - .104
	if d.id in ["sundae", "peel"]:
		z = d.tail - .213
	var y := d.roof_y if roof else d.at(z).z
	if d.id == "oleng":
		y = 2.149
		joint = Joint.ACCESSORY
	elif d.id in ["avanzo", "panther", "paje", "rover"]:
		y += .253
	elif d.id == "becak":
		y = .895
	elif d.id == "digger":
		y = 1.387
	elif d.id == "carpet":
		joint = Joint.CLOTH
	var width := maxf(.665, d.at(z).y + .098)
	var depth := .187 if wing == 1 else .299
	var pos := Vector3(0., y + [.0, .067, .341, .507][wing], z + .117)
	if d.id in ["grt", "rally", "evo", "firenza", "rsr", "derby", "egg"]:
		pos.y += .263
	if d.id == "loo":
		pos = Vector3(0., 1.807 + .134 * wing, .742)
		y = 1.584
		z = .675
	var tint := NEON if wing == 3 else PAINT
	for side: float in [-1., 1.]:
		var x := side * width * .434
		var anchor := y - .091
		if d.id in ["avanzo", "panther", "paje", "rover"]:
			anchor = d.roof_y - .032
		elif d.id == "becak":
			anchor = .851
			x *= .607
		beam(Vector3(x, anchor, z), pos + Vector3.RIGHT * x, .06, .104, TRIM)
		if wing >= 2:
			box(pos + Vector3(side * width, -.054, .0), Vector3(.047, .257, depth * 1.145), tint)
			box(pos + Vector3(side * width, -.174, .0), Vector3(.061, .041, depth * 1.146), TRIM)
	box(pos, Vector3(width * 2., .062, depth), PAINT, Basis(Vector3.RIGHT, -.119))
	box(pos + Vector3(.0, .021, depth * .49), Vector3(width * 2., .042, .033), tint)
	if wing == 3:
		box(pos + Vector3(.0, -.138, -.037), Vector3(width * 2., .046, depth * .86), BLACK)
	joint = Joint.FIXED


func _inscription(text: String, mount: Vector3) -> void:
	if mount == Vector3.ZERO:
		mount = Vector3(0., d.floor_y + .341, d.tail + .069)
		if d.id == "skiff":
			mount = Vector3(-.503, .721, d.tail + .038)
	var panel := mount + Vector3.BACK * .092
	box(panel, Vector3(.545, .21, .038), TRIM)
	box(panel + Vector3.BACK * .024, Vector3(.51, .182, .011), GOLD)
	Letters.draw(self, text, panel + Vector3.BACK * .034, .019, BLACK)
