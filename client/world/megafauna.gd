extends RefCounted
## Herds and the smaller animals that run across the road share silhouettes.
## Their feet sit at y = 0 and their noses point down the crossing's +X axis.

const G := preload("res://client/world/geometry.gd")
const INK := Color("#251832")
const IVORY := Color("#fff1cf")
const SUN := Color("#ffbf32")
const RED := Color("#ef5934")


static func mammoth(n := 0) -> G:
	var g := G.new()
	var hide := Color(["a65236", "804255", "d7793d"][n % 3])
	var wool := hide.lightened(.18)
	g.oval(Vector3(-.45, 1.71, 0), Vector3(1.58, 1.31, 1.11), hide, 9)
	g.oval(Vector3(.84, 2.16, 0), Vector3(.98, 1.07, 1.05), wool)
	for s: int in [-1, 1]:
		for x: float in [-1.18, .37]:
			var foot := Vector3(x, .02, s * .63)
			g.column(foot, 1.49, .31, .43, hide.darkened(.17))
			g.band(foot, .22, .32, .34, hide.darkened(.4))
		g.oval(Vector3(.47, 2.32, 1.01 * s), Vector3(.53, .69, .21), hide.darkened(.19), 7, 4)
		g.oval(Vector3(1.47, 2.31, s * .67), Vector3(.2, .19, .22), IVORY, 7, 4)
		g.box(Vector3(1.6, 2.31, s * .79), Vector3(.15, .2, .13), INK)
		var tusk := PackedVector3Array([
			Vector3(1.22, 1.9, s * .58), Vector3(1.79, 1.15, s * .72),
			Vector3(2.27, 1.12, s * .76), Vector3(2.54, 1.47, s * .78),
		])
		g.tube(tusk, .13, IVORY)
		g.column(tusk[-1] - Vector3.UP * .053, .48, .14, 0, IVORY, 6, Vector3.RIGHT * .08)
		for k in 4:
			g.column(Vector3(-1.49 + k * .52, 1., s * .75), .8, .04, .43, hide, 5)
	var nose := PackedVector3Array([
		Vector3(1.44, 2.14, 0), Vector3(1.82, 1.75, 0), Vector3(1.92, .78, 0),
		Vector3(2.31, .5, 0), Vector3(2.56, .82, 0),
	])
	g.tube(nose, .24, wool)
	g.column(nose[-1] - Vector3.UP * .1, .21, .24, .29, hide, 7)
	g.column(nose[-1] + Vector3.UP * .118, .024, .17, .16, INK, 7)
	for k in 3:
		g.column(Vector3(.77, 3., (k - 1) * .27), .5 - k * .07, .35, .07,
			hide, 6, Vector3.RIGHT * .42)
	return g


static func raptor(n := 0) -> G:
	var g := G.new()
	var shade := Color(["25bb85", "f57142", "26b3b5"][n % 3])
	var ridge := RED if n % 3 == 0 else SUN
	g.oval(Vector3(-.46, 1.47, 0), Vector3(1.25, .9, .79), shade)
	g.oval(Vector3(.07, 1.42, 0), Vector3(.94, .72, .76), Color("#ffe76f"))
	g.band(Vector3(.24, 1.39, 0), 1.4, .77, .61, shade, 7, Vector3.RIGHT * .71)
	g.oval(Vector3(1.19, 2.79, 0), Vector3(1.07, .87, .85), shade)
	g.box(Vector3(1.83, 2.69, 0), Vector3(1.16, .66, 1.22), shade)
	g.box(Vector3(1.73, 2.31, 0), Vector3(1.23, .23, 1.11), INK)
	g.box(Vector3(1.62, 2.12, 0), Vector3(1.27, .19, 1.08), shade)
	for s: int in [-1, 1]:
		var foot := Vector3(-.48 + s * .42, 0., s * .56)
		g.beam(foot, Vector3(-.48, 1.66, s * .58), .43, .46, shade.darkened(.22))
		g.box(foot + Vector3(.18, .16, 0), Vector3(.87, .32, .52), shade)
		g.beam(Vector3(.14, 1.68, s * .58), Vector3(.87, 1.29, .73 * s), .23, .27, shade)
		g.oval(Vector3(1.28, 2.97, s * .76), Vector3(.34, .36, .19), IVORY)
		g.box(Vector3(1.39, 3., s * .92), Vector3(.19, .34, .1), INK)
		g.box(Vector3(2.18, 2.98, .46 * s), Vector3(.15, .11, .16), INK)
		for t in 3:
			g.column(Vector3(1.47 + t * .31, 2.21, .58 * s), .18, .018, .12, IVORY, 4)
	for i in 3:
		g.column(Vector3(.5 + i * .29, 3.17, 0), .64 + .08 * i, .25, .015, ridge, 5,
			Vector3.LEFT * .29)
		g.column(Vector3(-1.3 + i * .45, 1.92 + i * .11, 0), .62, .29, 0, ridge, 5)
	g.column(Vector3(-1.21, 1.32, 0), .5, .63, .25, shade, 6, Vector3.LEFT * 1.03)
	g.column(Vector3(-2.23, 1.82, 0), .54, .25, 0., shade, 6, Vector3.LEFT * .44)
	return g


static func longneck() -> G:
	var g := G.new()
	var green := Color("#22ba91")
	var spots := Color("#a2e14c")
	g.oval(Vector3(-.4, 4.6, 0), Vector3(5.8, 3.4, 3.2), green, 12, 7)
	for s: int in [-1, 1]:
		for x: float in [-3.1, 2.25]:
			var heel := Vector3(x, 0, s * 1.93)
			g.column(heel, 5, 1.07, 1.34, green.darkened(.12), 7)
			g.column(heel, .55, 1.22, 1.21, Color("#317876"), 7)
		for j in 5:
			var x := -4.3 + j * 1.79
			var z := 2.68 * sqrt(1. - pow((x + .4) / 5.8, 2))
			g.oval(Vector3(x, 6.05, s * z), Vector3(.67, .58, .32), spots, 7, 4)
	var neck := Vector3(2.75, 5.77, 0)
	for lean: Vector3 in [Vector3(2.9, 3.43, 0), Vector3(1., 4.05, 0), Vector3(.78, 3., 0)]:
		var radius := 1.63 if neck.y < 9. else 1.07
		g.column(neck, lean.y, radius, 1.07, green, 9, Vector3.RIGHT * lean.x)
		neck += lean
	g.oval(neck + Vector3.RIGHT, Vector3(2.4, 1.65, 1.63), green, 10, 6)
	g.oval(neck + Vector3(2.6, -.45, 0), Vector3(1.64, .9, 1.3), spots)
	for s: int in [-1, 1]:
		g.oval(neck + Vector3(.91, .4, s * 1.41), Vector3(.62, .73, .35), IVORY)
		g.oval(neck + Vector3(1., .32, s * 1.65), Vector3(.38, .5, .19), INK)
		g.box(neck + Vector3(3.24, .36, .54 * s), Vector3(.28, .26, .22), INK)
	g.column(Vector3(-4.17, 4.46, 0), .8, 2.53, 1.2, green, 9, Vector3.LEFT * 4.8)
	g.column(Vector3(-8.97, 5.26, 0), 2.77, 1.2, 0, green, 9, Vector3.LEFT * 5.)
	for j in 5:
		g.column(Vector3(-5.3 + j * 1.75, 6.3 + sin(.75 * j), 0), 2.,
			.71, .021, Color("#ff9249"), 5, Vector3.LEFT * .58)
	return g


static func glider() -> G:
	var g := G.new()
	g.oval(Vector3.ZERO, Vector3(2.5, .73, .73), RED)
	g.oval(Vector3(2.3, .8, 0), Vector3(.98, .87, .84), RED)
	g.column(Vector3(2.8, .47, 0), .13, .73, .06, SUN, 5, Vector3.RIGHT * 2.4)
	g.column(Vector3(2.22, .88, 0), 1.1, .6, .05, RED, 6, Vector3.LEFT * 1.7)
	for s: int in [-1, 1]:
		var elbow := Vector3(1., .97, s * 3.7)
		var hand := Vector3(-1.4, .12, s * 7.)
		g.sheet(Vector3(-2.5, 0, 0), elbow, Vector3(1.4, 0, 0), SUN)
		g.sheet(Vector3(-2.5, 0, 0), hand, elbow, RED)
		g.beam(elbow, hand, .22, .27, RED)
		g.beam(elbow, Vector3(1.36, 0, 0), .39, .32, RED)
		g.box(Vector3(2.62, 1.07, .69 * s), Vector3(.34, .3, .14), INK)
	return g
