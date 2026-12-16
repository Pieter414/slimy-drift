extends RefCounted
## Local-space props centred on the server's 2 m collision radius.
## A convoy moves along +X, a rolling object spins about Z.

const G := preload("res://client/world/geometry.gd")
const Decor := preload("res://client/world/master_scenery.gd")
const INK := Decor.INK
const MILK := Decor.MILK
const RED := Decor.RED
const GOLD := Decor.CITRUS
const MINT := Decor.MINT
const PINK := Color("#ff4181")
const BLUE := Color("#176ad1")
const FROST := Color("#74dfff")
const LIME := Color("#b5ff32")
const GREEN := Color("#24975d")
const ORANGE := Color("#ff7621")
const BROWN := Color("#97513d")
const CHROME := Color("#9fbad7")
const COURSES := [
	"puncak", "banjir", "kelok", "pasar", "bromo", "mudik",
	"bolivia", "venice", "antarctic", "volcano", "grocery", "stomach",
]


static func body(id: String, train: bool, n: int) -> G:
	var g := G.new()
	var paint := Color([RED, GOLD, MINT][n])
	match id:
		"banjir", "venice": _boat(g, id, paint)
		"grocery": _cart(g, paint)
		"antarctic": _penguin(g, paint)
		"stomach": _cell(g, [LIME, PINK, MINT][n])
		"volcano": _cell(g, [ORANGE, RED, GOLD][n])
		"bolivia": _llama(g, paint)
		"pasar": _kiosk(g, paint)
		_: _truck(g, id, train, n, paint)
	return g


static func _boat(g: G, id: String, paint: Color) -> void:
	var tint := INK if id == "venice" else ORANGE
	g.oval(Vector3.UP * .53, Vector3(2.15, .51, 1.08), tint, 10, 4)
	g.oval(Vector3.UP * .87, Vector3(1.76, .28, .91), paint, 8, 4)
	var p := Vector3(-.42, 1.52, 0.)
	g.oval(p, Vector3(.91, .94, .76), MINT)
	Decor.eyes(g, p + Vector3(.22, .18, .64), .32, .18)
	if id == "venice":
		g.column(p + Vector3.UP * .77, .14, 1., 1., GOLD)
		g.column(p + Vector3.UP * .87, .44, .59, .53, GOLD)
		g.beam(Vector3(-1.54, 1.86, .71), Vector3(.45, .11, 1.13), .11, .12, BROWN)
		g.beam(Vector3(1.51, .65, 0), Vector3(2.06, 1.46, 0), .28, .19, INK)
	else:
		g.box(Vector3(.98, 1.35, 0), Vector3(.98, .91, 1.04), GOLD)
		g.box(Vector3(.98, 1.35, 0), Vector3(.27, .99, 1.07), MILK)
		g.box(Vector3(-1.38, 1.21, -.07), Vector3(.49, 1.25, 1.), BLUE)


static func _cart(g: G, paint: Color) -> void:
	var silver := CHROME
	for side: int in [-1, 1]:
		var p := Vector3(0., .45, .77 * side)
		g.beam(p + Vector3.LEFT * 1.32, p + Vector3.RIGHT * 1.54, .19, .19, silver)
		g.beam(p + Vector3.LEFT * 1.32, p + Vector3(-1.71, 2.39, 0.), .19, .19, silver)
		for j in 6:
			var root := p + Vector3(.51 * j - 1.28, .59, 0.)
			g.beam(root, root + Vector3(.13 * (j - 2.), 1.35, .18 * side), .08, .09, silver)
		for height in [1.02, 2.32]:
			g.box(Vector3(0., height, (height * .14 + .64) * side), Vector3(3.18, .12, .18), RED)
		for j in [-1.21, 1.2]:
			g.oval(Vector3(j, .24, .76 * side), Vector3(.25, .25, .18), INK, 6, 3)
	g.box(Vector3(-1.69, 2.82, 0.), Vector3(.24, .26, 1.96), RED)
	g.box(Vector3(0., 1., 0.), Vector3(2.62, .17, 1.61), silver)
	g.oval(Vector3(.59, 1.95, 0.), Vector3.ONE * .96, paint)
	g.oval(Vector3(-.72, 2.41, .06), Vector3(.54, 1.72, .53), GOLD, 7, 4, Basis(Vector3.BACK, .23))


static func _penguin(g: G, paint: Color) -> void:
	g.column(Vector3.ZERO, .36, 1.7, 1.62, FROST, 7)
	g.column(Vector3.UP * .36, .23, 1.63, 1.58, MILK, 7)
	g.oval(Vector3.UP * 1.65, Vector3(.88, 1.19, .73), INK)
	g.oval(Vector3(0., 1.53, .37), Vector3(.7, .97, .62), MILK)
	for side: int in [-1, 1]:
		g.oval(Vector3(.88 * side, 1.65, .1), Vector3(.26, .96, .27), INK, 6, 4,
			Basis(Vector3.BACK, .91 * side))
		g.oval(Vector3(.39 * side, .61, .32), Vector3(.42, .16, .64), GOLD, 6, 4)
	g.oval(Vector3.UP * 2.79, Vector3(.83, .76, .83), INK)
	g.oval(Vector3(0., 2.74, .33), Vector3(.84, .72, .6), MILK)
	Decor.eyes(g, Vector3(0., 2.85, .86), .33, .16)
	g.oval(Vector3(0., 2.54, .91), Vector3(.36, .16, .44), GOLD)
	g.column(Vector3.UP * 2., .42, .95, .87, paint)


static func _cell(g: G, paint: Color) -> void:
	g.oval(Vector3.UP * 1.14, Vector3(1.32, 1.12, 1.3), paint, 8, 4)
	for i in 6:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.)
		g.beam(Vector3.UP * 1.28 + axis * .93, Vector3.UP * 2.36 + axis * 1.43, .24, .24, paint)
		g.oval(Vector3.UP * 2.31 + axis * 1.43, Vector3.ONE * .33, GOLD, 6, 3)
	Decor.eyes(g, Vector3(0., 1.16, 1.15), .66, .39)
	g.oval(Vector3(0., .65, 1.18), Vector3(.32, .24, .13), INK)


static func _llama(g: G, paint: Color) -> void:
	for side: int in [-1, 1]:
		for x: int in [-1, 1]:
			g.box(Vector3(.81 * x, .54, side * .48), Vector3(.33, 1.08, .34), BROWN)
		g.oval(Vector3(1.18, 3.2, side * .34), Vector3(.27, .63, .23), MILK, 6, 4)
	g.oval(Vector3.UP * 1.41, Vector3(1.52, .75, .89), MILK)
	g.column(Vector3(.94, 1.34, 0), 1.4, .52, .43, MILK, 8, Vector3(.23, 0, 0))
	g.oval(Vector3(1.21, 2.84, 0.), Vector3(.72, .56, .57), MILK)
	g.oval(Vector3(1.8, 2.65, 0.), Vector3(.31, .31, .42), BROWN)
	for side: int in [-1, 1]:
		g.oval(Vector3(1.43, 2.97, side * .51), Vector3.ONE * .13, INK, 6, 4)
	g.box(Vector3(-.15, 1.53, 0), Vector3(1.11, 1.31, 1.79), paint)
	g.box(Vector3(-.15, 1.53, 0), Vector3(.47, 1.36, 1.85), GOLD)


static func _kiosk(g: G, paint: Color) -> void:
	g.box(Vector3.UP * .86, Vector3(3.2, 1.06, 1.88), paint)
	for side: int in [-1, 1]:
		g.box(Vector3(side * 1.37, 1.91, .54), Vector3(.14, 2.48, .14), INK)
		g.oval(Vector3(0., .58, side * .98), Vector3(.61, .61, .22), INK)
	for j in 5:
		var p := Vector3(.75 * j - 1.5, 3.26, 0)
		var shade := paint if j % 2 == 0 else MILK
		g.box(p, Vector3(.75, .34, 2.49), shade)
		g.oval(p + Vector3(0., -.13, 1.11), Vector3(.38, .41, .27), shade, 6, 4)
	g.oval(Vector3.UP * 2.11, Vector3(.8, .83, .73), MINT)
	Decor.eyes(g, Vector3(0., 2.21, .69), .31, .16)


static func _truck(g: G, id: String, train: bool, n: int, paint: Color) -> void:
	var size := 4.84 if train else 3.86
	g.box(Vector3.UP * .77, Vector3(size, .72, 2.09), paint)
	for side: int in [-1, 1]:
		for axle: int in [-1, 1]:
			var p := Vector3(axle * size * .33, .39, side * 1.02)
			g.oval(p, Vector3(.42, .42, .27), INK, 8, 4)
			g.oval(p + Vector3.BACK * side * .22, Vector3(.19, .19, .12), MILK, 6, 3)
		g.box(Vector3(size * .5, .93, side * .62), Vector3(.13, .31, .56), MILK)
	var cab := size if train else 1.73
	var p := Vector3((size - cab) * .5, 1.61, 0)
	g.box(p, Vector3(cab, 1.1, 2.02), INK)
	g.box(p + Vector3.UP * .67, Vector3(cab, .31, 2.13), paint)
	if id == "mudik":
		if not train:
			g.box(Vector3(-.87, 1.62, 0.), Vector3(2.1, 1.13, 1.98), INK)
			g.box(Vector3(-.87, 2.29, 0.), Vector3(2.11, .29, 2.1), paint)
		for j in 3:
			g.box(Vector3(0., 2.66 + j * .48, 0.), Vector3(2.67, .47, 1.79),
				Color([RED, MINT, GOLD][(n + j) % 3]))
		for x in [-.9, .9]:
			g.box(Vector3(x, 3.14, 0.), Vector3(.19, 1.48, 1.84), MILK)
	else:
		g.box(Vector3(-.91, 1.34, 0.), Vector3(2., .72, 2.1), BROWN)
		for j in 3:
			var cargo := GREEN if id == "puncak" else GOLD if id == "kelok" else BROWN
			g.oval(Vector3(-.87, 1.94, (j - 1) * .57), Vector3(.87, .52, .43), cargo, 6, 4)


static func roller(id: String) -> G:
	var g := G.new()
	match id:
		"banjir", "venice":
			g.oval(Vector3.ZERO, Vector3(1.7, 1.7, 1.61), RED if id == "venice" else BLUE, 9, 6)
			g.band(Vector3.DOWN * .47, .94, 1.72, 1.72, MILK, 9)
			Decor.donut(g, Vector3.UP * 1.67, .42, .13, GOLD)
		"grocery", "pasar":
			g.oval(Vector3.ZERO, Vector3(1.62, 1.56, 1.59), RED if id == "grocery" else LIME, 9, 6)
			g.beam(Vector3.UP * 1.39, Vector3(.22, 1.86, 0.), .17, .19, BROWN)
			g.oval(Vector3(.5, 1.61, 0.), Vector3(.58, .24, .42), GREEN, 6, 4)
		"antarctic":
			g.oval(Vector3.ZERO, Vector3(1.75, 1.67, 1.7), FROST, 7, 4)
			g.oval(Vector3.UP * .51, Vector3(1.46, 1.19, 1.44), MILK, 6, 4)
		"stomach":
			g.oval(Vector3.ZERO, Vector3.ONE * 1.67, PINK)
			for i in 7:
				var a := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 7.)
				g.oval(a * 1.46, Vector3.ONE * .31, GOLD, 6, 4)
			Decor.eyes(g, Vector3.BACK * 1.54, .61, .34)
		"volcano", "bromo":
			g.oval(Vector3.ZERO, Vector3.ONE * 1.68, INK, 7, 4)
			for i in 3:
				Decor.donut(g, Vector3.ZERO, 1.56, .13, ORANGE, 9, Basis(Vector3.UP, i * PI / 3.))
		_:
			g.oval(Vector3.ZERO, Vector3.ONE * 1.67, Color("#805653"), 6, 4)
			g.oval(Vector3.UP * .62, Vector3(1.28, 1.1, 1.3), GREEN, 6, 3)
	return g


static func spinner(id: String) -> G:
	var g := G.new()
	g.column(Vector3.UP * 1.83, 4.41, .21, .21, CHROME)
	if id == "pasar":
		for i in 6:
			var p := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.) * .96
			g.oval(p + Vector3.UP * 1.42, Vector3(.71, 1.12, .7), PINK if i % 2 else GOLD)
		g.column(Vector3.UP * .11, .52, 1.27, 1.55, GOLD)
	elif id == "grocery":
		g.column(Vector3.UP * .11, 2.77, 1.49, 1.49, BLUE, 12)
		g.column(Vector3.UP * .52, .42, 1.5, 1.5, MILK, 12)
		g.column(Vector3.UP * 2.78, .28, 1.58, 1.58, CHROME, 12)
		g.column(Vector3.UP * .06, .26, 1.57, 1.57, CHROME, 12)
		for side: int in [-1, 1]:
			g.oval(Vector3(0, 1.9, 1.47 * side), Vector3(.71, .71, .12), GOLD)
	else:
		_cell(g, MINT)
	return g
