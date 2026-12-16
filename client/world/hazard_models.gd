extends RefCounted
## Small, reusable local-space models. A crossing vehicle drives towards +X,
## and the approach camera sees +Z. Origins coincide with the collision discs.

const G := preload("res://client/world/geometry.gd")
const Convoy := preload("res://client/world/convoy.gd")
const Crossing := preload("res://client/world/crossing_models.gd")
const INK := Color("#23213c")
const ICE := Color("#d9fbff")
const GOLD := Color("#ffbd32")
const RED := Color("#f8394b")
const TEAL := Color("#24cfc6")
const BLUE := Color("#2676d6")
const GLASS := Color("#193866")
const CREAM := Color("#fff3cc")
const LIME := Color("#c6ff31")


static func carriage(id: String, train: bool, n: int) -> G:
	if id in Convoy.COURSES:
		return Convoy.body(id, train, n)
	if id == "port":
		return _container(n)
	if id in ["dino", "stone", "bath", "airport", "build", "wall", "orbit", "bedroom"]:
		return Crossing.crossing(id, train, n)
	var toy := G.new()
	var paint: Color = [RED, GOLD, TEAL][n]
	if train:
		paint = RED if id == "swiss" else TEAL if id == "shibuya" else BLUE
	elif id == "shibuya":
		paint = GOLD if n == 0 else RED if n == 1 else INK
	var length := 4.8 if train else 3.65
	var axle := length * .31
	var y := 1.73 if train else 1.25
	toy.box(Vector3(0, .66, 0), Vector3(length, .66, 2.1), paint)
	toy.box(Vector3(0, .35, 0), Vector3(length + .12, .19, 2.2), INK)
	for side: int in [-1, 1]:
		for x: float in [-axle, axle]:
			var hub := Vector3(x, .43, 1.18 * side)
			var out := Vector3.BACK * side
			var axle_line := PackedVector3Array([hub - out * .51, hub])
			toy.tube(axle_line, .44, INK, 10)
			for k in 10:
				var a := Vector3.UP.rotated(out, -TAU * k / 10.)
				var b := Vector3.UP.rotated(out, -TAU * (k + 1) / 10.)
				toy.tri(hub, hub + a * .44, hub + b * .44, INK)
				var rim := hub + out * .02
				toy.tri(rim, rim + a * .23, rim + b * .23, ICE)
		var lip := Vector3(length * .5 + .02, .71, .72 * side)
		toy.box(lip, Vector3(.09, .26, .48), CREAM)
		toy.box(-lip + Vector3.UP * 1.42, Vector3(.09, .26, .48), RED)
	if train:
		toy.box(Vector3(0, 1.93, 0), Vector3(length, 2.17, 2.19), paint)
		toy.box(Vector3(0, 1.28, 0), Vector3(length + .025, .25, 2.24), CREAM)
		toy.box(Vector3(0, 3.05, 0), Vector3(length + .16, .27, 2.38), ICE)
		toy.box(Vector3(.08, 3.28, 0), Vector3(2.4, .23, 1.42), INK)
		toy.box(Vector3(0, 2.19, 0), Vector3(length + .07, 1.03, 1.84), GLASS)
		for k in 4:
			toy.box(Vector3((k - 1.5) * 1.13, 2.15, 0), Vector3(.88, .91, 2.24), GLASS)
			toy.box(Vector3((k - 1.5) * 1.13, 2.47, 0), Vector3(.76, .11, 2.27), TEAL)
		if n < 2:
			toy.box(Vector3(-2.95, .85, 0), Vector3(1.14, .2, .37), INK)
	else:
		toy.box(Vector3(-.25, y, 0), Vector3(2.24, .86, 1.9), GLASS)
		toy.box(Vector3(-.27, 1.75, 0), Vector3(2.45, .19, 2.04), paint)
		toy.box(Vector3(-.27, y, 0), Vector3(.16, .81, 1.95), paint)
		toy.box(Vector3(-.22, 1.94, 0), Vector3(.88, .26, .44), CREAM)
		toy.box(Vector3(-.44, 1.98, 0), Vector3(.34, .18, .48), RED)
		if id == "junction":
			toy.box(Vector3(0, .39, 0), Vector3(length + .22, .14, 2.33), LIME)
			toy.box(Vector3(-1.55, 1.32, 0), Vector3(.41, .14, 2.86), paint)
	return toy


static func _container(n: int) -> G:
	var box := G.new()
	var tint: Color = [RED, BLUE, GOLD][n]
	box.box(Vector3(0, 1.65, 0), Vector3(4.65, 2.65, 2.28), tint)
	for side: int in [-1, 1]:
		box.box(Vector3(2.34 * side, 1.65, 0), Vector3(.12, 2.71, 2.42), tint.darkened(.41))
		for z: float in [-.65, .65]:
			box.box(Vector3(2.42 * side, 1.65, z), Vector3(.11, 2.49, .11), CREAM)
	for i in 11:
		box.box(Vector3(.41 * (i - 5), 1.65, 0), Vector3(.17, 2.43, 2.33), tint.darkened(.16))
	box.box(Vector3(0, 3.09, 0), Vector3(4.92, .31, 2.43), INK)
	box.box(Vector3(0, 3.47, 0), Vector3(1.43, .48, 1.32), GOLD)
	for x: float in [-.4, .4]:
		box.box(Vector3(x, 6.12, 0), Vector3(.12, 5.25, .12), INK)
	return box


static func roller(id: String) -> G:
	if id in Convoy.COURSES:
		return Convoy.roller(id)
	if id in ["dino", "stone", "bath", "airport", "build", "orbit", "bedroom"]:
		return Crossing.roller(id)
	var ball := G.new()
	var shell := Color("#a5dcff") if id in ["swiss", "himalaya"] else Color("#675572")
	var trim := ICE if id in ["swiss", "himalaya"] else Color("#d94835")
	if id == "kitchen":
		# The white rolls end over end with a runny yolk on both sides.
		ball.column(Vector3.DOWN * 1.85, 1.38, .83, 1.61, CREAM, 9)
		ball.band(Vector3.DOWN * .47, 1.35, 1.61, 1.45, Color("#fffcdf"), 9)
		ball.column(Vector3.UP * .88, 1.15, 1.45, .4, CREAM, 9)
		ball.box(Vector3.UP * .04, Vector3(1.42, 1.52, 3.11), GOLD)
		ball.box(Vector3(0, .14, 0), Vector3(1.15, 1.16, 3.36), Color("#ff8d1e"))
		return ball
	var shift := Vector3(.28, 0, .04)
	ball.column(Vector3(-.3, -1.7, -.04), 1.2, .85, 1.89, shell, 7, shift)
	ball.band(Vector3.DOWN * .5, 1.08, 1.89, 1.7, shell.lightened(.13), 7)
	ball.column(Vector3.UP * .58, 1.2, 1.71, .52, trim, 7, -shift)
	for i in 5:
		var a := Vector3.RIGHT.rotated(Vector3.UP, .3 + i * TAU / 5)
		ball.box(a * 1.61, Vector3(.43, .77, .34), trim, Basis(Vector3.BACK, i * .97))
	return ball


static func spinner(id: String) -> G:
	if id in Convoy.COURSES:
		return Convoy.spinner(id)
	if id in ["bath", "build", "orbit", "stone", "bedroom", "wall"]:
		return Crossing.spinner(id)
	var paddle := G.new()
	if id == "kitchen":
		paddle.column(Vector3.UP * 2.68, 3.64, .27, .27, ICE, 8)
		paddle.column(Vector3.UP * 2.35, .53, .75, .54, RED, 8)
		for i in 8:
			var direction := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 4.)
			var base := direction * .61 + Vector3.UP * .23
			var side := direction * 1.56 + Vector3.UP * 1.17
			paddle.beam(base, side, .27, .28, ICE)
			paddle.beam(side, direction * .38 + Vector3.UP * 2.46, .27, .28, ICE)
			paddle.beam(base, Vector3.UP * .12, .21, .21, ICE)
		paddle.column(Vector3.UP * .37, 1.42, .74, .46, GOLD)
	else:
		paddle.column(Vector3.ZERO, .36, 1.27, 1.59, INK, 10)
		paddle.column(Vector3.UP * .36, 1.41, 1.56, 1.38, RED, 10)
		paddle.column(Vector3.UP * 1.77, .33, 1.48, 1.07, LIME, 10)
		paddle.column(Vector3.UP * 2.1, 4.46, .29, .29, TEAL, 8)
		for i in 5:
			var angle := i * TAU / 5.
			var p := Vector3(1.46, 1., 0).rotated(Vector3.UP, angle)
			paddle.box(p, Vector3(.23, .85, .54), ICE, Basis(Vector3.UP, angle))
	return paddle
