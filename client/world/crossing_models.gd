extends RefCounted
## Keep each prop centred on the moving disc used by RoadFeatures. Wings,
## tracks and handles stay close to its footprint at road level.

const G := preload("res://client/world/geometry.gd")
const Herd := preload("res://client/world/megafauna.gd")
const Orbit := preload("res://client/world/orbit.gd")
const WHITE := Color("#effcff")
const ROSE := Color("#ff5482")
const SKY := Color("#33d5fa")
const MANGO := Color("#ffab26")
const DARK := Color("#241e43")
const LIME := Color("#c1f849")


static func crossing(id: String, train: bool, n: int) -> G:
	var g := G.new()
	var shade: Color = [MANGO, ROSE, SKY][n]
	match id:
		"stone": return Herd.mammoth(n)
		"dino": return Herd.raptor(n)
		"bath":
			g.box(Vector3.UP * .7, Vector3(3.2, 1.16, 2.3), shade)
			g.oval(Vector3.UP * 1.33, Vector3(1.66, .59, 1.28), shade)
			for i in 5:
				var p := Vector3(i * .52 - 1.13, 1.83 + .39 * sin(i * 3.62), .2 * sin(i))
				g.oval(p, Vector3.ONE * (.48 + .12 * cos(i * 2.1)), WHITE, 7, 4)
		"orbit":
			g.oval(Vector3.UP * 1.44, Vector3(1.02, 1.19, 1.07), WHITE)
			g.oval(Vector3(0, 1.71, .48), Vector3(.99, .77, .76), DARK)
			g.box(Vector3(0, 1.88, 1.22), Vector3(.74, .24, .12), SKY)
			for s: int in [-1, 1]:
				g.box(Vector3(s * 1.58, 1.45, 0), Vector3(1.13, .83, 1.27), shade)
		"wall":
			g.column(Vector3.UP * .25, .43, 1.63, 1.45, MANGO)
			g.oval(Vector3.UP * 1.85, Vector3(1.52, 1.67, 1.52), Color("#ee382b"), 10, 5)
			g.column(Vector3.UP * 3.19, .36, .97, .74, MANGO)
			for j in 3:
				g.band(Vector3.UP * (1.18 + .54 * j), .094, 1.53, 1.53, MANGO, 10)
		"bedroom":
			g.box(Vector3.UP * 1.55, Vector3(3.12, 3.12, 3.12), shade)
			for k in 4:
				var normal := Vector3.BACK.rotated(Vector3.UP, k * PI / 2.)
				var side := Vector3.UP.cross(normal)
				var p := normal * 1.58 + Vector3.UP * 1.55
				g.panel(p, side * 1.18, Vector3.UP * 1.18, WHITE)
				for j in n + 1:
					var spot := p + side * (j - n * .5) * .72
					g.oval(spot, Vector3.ONE * .32, shade, 7, 4)
		"airport", "build":
			g.box(Vector3.UP * .65, Vector3(4., .58, 2.18), DARK)
			for s: int in [-1, 1]:
				for a: int in [-1, 1]:
					g.oval(Vector3(1.34 * a, .46, s), Vector3(.5, .48, .44), DARK)
			if train and n == 0:
				g.box(Vector3(-.41, 1.59, 0), Vector3(2.61, 1.37, 2.16), MANGO)
				g.box(Vector3(-.45, 2.32, 0), Vector3(2.47, .72, 1.98), DARK)
				g.box(Vector3(-.41, 2.76, 0), Vector3(2.79, .23, 2.19), WHITE)
			else:
				for j in 3:
					var p := Vector3(j * 1.13 - 1.12, 1.58, 0)
					if id == "airport":
						g.box(p, Vector3(1.06, 1.27, 1.88), [MANGO, ROSE, SKY][(n + j) % 3])
						g.box(p + Vector3.UP * .63, Vector3(.63, .26, .32), DARK)
						g.box(p, Vector3(.13, 1.28, 1.9), WHITE)
					else:
						g.column(p - Vector3.UP * .64, 1.74, .61, .6, MANGO, 9)
						g.column(p, .33, .65, .65, DARK, 9)
			if train and n < 2:
				g.box(Vector3(-3., .59, 0), Vector3(2., .21, .4), DARK)
	return g


static func roller(id: String) -> G:
	var g := G.new()
	match id:
		"orbit": return Orbit.asteroid()
		"bath", "bedroom":
			for i in 8:
				var y := -1.72 + i * .43
				var a := sqrt(maxf(.001, 2.96 - y*y))
				var b := sqrt(maxf(0., 2.96 - pow(y + .43, 2.)))
				g.band(Vector3.UP * y, .43, a, b, [SKY, WHITE, ROSE, MANGO][i % 4], 12)
		"dino":
			g.oval(Vector3.ZERO, Vector3(1.64, 1.98, 1.65), Color("#fff0c5"), 10, 8)
			for j in 12:
				var d := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 6.)
				var p := d * 1.45 + Vector3.UP * (.51 if j < 6 else -.72)
				g.oval(p, Vector3(.39, .43, .36), Color("#56b553"), 6, 5)
		"airport", "stone":
			var stone := id == "stone"
			var rim := Color("#907589") if stone else DARK
			g.oval(Vector3.ZERO, Vector3(1.83, 1.83, 1.13), rim, 10, 7)
			for side: int in [-1, 1]:
				var p := Vector3.BACK * side
				g.oval(p * .86, Vector3(1.13, 1.13, .42), MANGO if stone else WHITE, 10, 6)
				g.oval(p * 1.19, Vector3(.53, .53, .26), DARK)
				g.box(p * 1.18 + Vector3.RIGHT * .61, Vector3(.7, .21, .13), ROSE)
		"build":
			g.oval(Vector3.ZERO, Vector3.ONE * 1.76, DARK, 11, 8)
			g.band(Vector3.DOWN * .22, .44, 1.81, 1.81, MANGO, 11)
			g.oval(Vector3.UP * 1.74, Vector3(.36, .41, .39), MANGO)
	return g


static func spinner(id: String) -> G:
	var g := G.new()
	var paint := ROSE if id == "bath" else MANGO if id == "build" else SKY
	if id == "stone":
		paint = Color("#cc733f")
	elif id == "wall":
		paint = Color("#fa3733")
	g.column(Vector3.UP * .33, 6.08, .31, .23, DARK)
	if id == "build":
		g.box(Vector3.UP * 1.57, Vector3(3.63, 2.15, 1.78), MANGO)
		for k in range(-2, 3):
			g.box(Vector3(k * .72, 1.6, 0.), Vector3(.36, 1.6, 1.86), DARK, Basis(Vector3.BACK, -.38))
		g.box(Vector3.UP * .37, Vector3(3.76, .4, 2.16), DARK)
	elif id == "bath":
		g.column(Vector3.UP * .23, 1.09, 1.51, 1.57, SKY, 12)
		for i in 9:
			var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.)
			g.oval(d * 1.23 + Vector3.UP * .88, Vector3(.51, .79, .47), WHITE)
		g.column(Vector3.UP * 1.29, .42, 1.57, 1.41, paint, 12)
	else:
		g.column(Vector3.UP * .24, 2.48, .91, .75, paint)
		for i in 4:
			var yaw := i * PI * .5
			var d := Vector3.RIGHT.rotated(Vector3.UP, yaw)
			g.box(d * 1.16 + Vector3.UP * 1.32, Vector3(.92, 2.1, .48), paint, Basis(Vector3.UP, yaw))
			g.box(d * 1.64 + Vector3.UP * 1.32, Vector3(.21, 1.91, .49), LIME, Basis(Vector3.UP, yaw))
	return g
