extends RefCounted
## Small pieces for the objective races. Batch opaque details into one mesh
## per moving part so ten cars still cost one extra draw each.
const Geometry := preload("res://client/world/geometry.gd")
const INK := Color("32204e")
const CREAM := Color("fff7dd")
const MINT := Color("45f9c1")
const ROSE := Color("ff456a")
const HONEY := Color("ffcb32")
const GOLD := Color("f18615")
const PLUM := Color("8542da")


static func crown() -> Mesh:
	var g := Geometry.new()
	g.column(Vector3.ZERO, .44, .67, .85, HONEY, 12)
	g.column(Vector3.UP * .064, .12, .736, .791, GOLD, 12)
	g.column(Vector3.UP * .35, .12, .88, .895, CREAM, 12)
	g.column(Vector3.UP * .452, .041, .807, .794, ROSE, 12)
	for i in 6:
		var arm := Basis(Vector3.UP, i * TAU / 6.)
		var point := arm * Vector3(0., .92, .873)
		g.column(arm * Vector3(0., .43, .61), .59, .355, .032, HONEY, 5, arm * Vector3(0., 0., .29))
		g.oval(point + Vector3.UP * .095, Vector3.ONE * .096, CREAM, 6, 4)
		g.oval(arm * Vector3(0, .317, .84), Vector3(.148, .191, .085), PLUM if i % 2 else ROSE, 4, 2, arm)
	return g.mesh()


static func spring_pad() -> Mesh:
	var g := Geometry.new()
	g.column(Vector3.ZERO, .11, 1.57, 1.48, INK, 12)
	g.column(Vector3.UP * .11, .06, 1.34, 1.33, PLUM, 12)
	g.column(Vector3.UP * .17, .018, .88, .86, ROSE, 12)
	for i in 12:
		var edge := Basis(Vector3.UP, i * TAU / 12.)
		g.box(edge * Vector3(0, .125, 1.400), Vector3(.39, .055, .302), HONEY, edge)
	# Twin chevrons point in the direction of the impulse (local +X).
	for x in [-.24, .19]:
		for z in [-1., 1.]:
			g.beam(Vector3(x - .18, .2, z * .48), Vector3(x + .19, .2, 0), .19, .045, CREAM)
	return g.mesh()


static func shield(job: int) -> Mesh:
	var g := Geometry.new()
	if job == 1:
		g.box(Vector3.ZERO, Vector3(.812, .738, .798), GOLD)
		for i in 3:
			g.box(Vector3(0, 0, (i - 1) * .295), Vector3(.84, .766, .062), CREAM)
		for side in [-1., 1.]:
			g.box(Vector3(0, 0, side * .411), Vector3(.526, .502, .047), HONEY)
			g.oval(Vector3(0, 0, side * .452), Vector3(.122, .178, .051), INK, 4, 2)
	else:
		var tint := ROSE if job == 2 else MINT
		for side in [-1., 1.]:
			g.box(Vector3(0., 0., side * .085), Vector3(.756, .686, .059), tint, Basis(Vector3.BACK, PI * .25))
			for i in 2:
				g.box(Vector3(0., 0., side * .13), Vector3(.162, .555, .058), INK,
					Basis(Vector3.BACK, i * PI * .5 + (PI * .25 if job == 2 else 0.)))
		g.box(Vector3.ZERO, Vector3(.865, .793, .155), INK, Basis(Vector3.BACK, PI * .25))
	return g.mesh()


static func passenger() -> Mesh:
	var g := Geometry.new()
	# A nervous commuter in a sun hat, holding a little carry-on suitcase.
	g.oval(Vector3(0., .355, 0.), Vector3(.439, .424, .381), HONEY, 9, 6)
	g.column(Vector3.ZERO, .142, .458, .403, GOLD, 8)
	for side in [-1., 1.]:
		g.oval(Vector3(side * .154, .441, .348), Vector3(.045, .093, .043), INK)
		g.oval(Vector3(side * .282, .331, .273), Vector3(.081, .032, .032), ROSE)
	g.oval(Vector3(0., .322, .373), Vector3(.071, .044, .036), INK)
	g.column(Vector3.UP * .666, .053, .47, .476, PLUM, 10)
	g.column(Vector3.UP * .719, .175, .311, .216, PLUM, 10)
	g.column(Vector3.UP * .719, .071, .324, .289, MINT, 10)
	g.box(Vector3(.496, .335, .211), Vector3(.181, .195, .072), INK)
	g.box(Vector3(.496, .165, .211), Vector3(.283, .307, .261), PLUM)
	g.box(Vector3(.496, .165, .211), Vector3(.07, .323, .275), MINT)
	g.oval(Vector3(-.442, .589, .167), Vector3(.099, .18, .121), HONEY, 6, 4, Basis(Vector3.BACK, .31))
	return g.mesh()


static func stop(pickup: bool) -> Mesh:
	var g := Geometry.new()
	var tint := MINT if pickup else HONEY
	g.box(Vector3(0., .074, 0.), Vector3(2.05, .253, 1.9), INK)
	g.box(Vector3(0., .228, 0.), Vector3(1.91, .095, 1.76), tint)
	for x in [-.885, .885]:
		g.column(Vector3(x, .23, -.61), 2., .086, .076, INK, 6)
	g.box(Vector3(0., 2.334, -.61), Vector3(2.47, .843, .258), INK)
	g.box(Vector3(0., 2.334, -.46), Vector3(2.28, .674, .046), tint)
	g.box(Vector3(0., 2.831, -.104), Vector3(2.66, .148, 1.783), INK)
	g.box(Vector3(0., 2.919, -.104), Vector3(2.62, .118, 1.768), tint)
	# Large seven-segment speed sign, readable without a font atlas.
	for i in 2:
		var x := .735 + .308 * i
		for j in [-1, 0, 1]:
			g.box(Vector3(x, 2.335 + j * .214, -.424), Vector3(.236, .069, .04), INK)
		g.box(Vector3(x + .086, 2.443, -.423), Vector3(.064, .155, .04), INK)
		g.box(Vector3(x + (.086 if i == 0 else -.086), 2.225, -.423), Vector3(.064, .155, .04), INK)
	# Bus glyph with two wheels and up/down arrow.
	g.box(Vector3(-.675, 2.354, -.419), Vector3(.663, .39, .043), INK)
	for x in [-.847, -.612, -.422]:
		g.box(Vector3(x, 2.408, -.384), Vector3(.141, .135, .037), CREAM)
	for x in [-.869, -.482]:
		g.oval(Vector3(x, 2.164, -.4), Vector3.ONE * .095, INK)
	var sign_y := 1. if pickup else -1.
	g.box(Vector3(.069, 2.334, -.401), Vector3(.081, .464, .054), INK)
	for side in [-1., 1.]:
		g.beam(Vector3(.069, 2.334 + sign_y * .219, -.4), Vector3(.069 + side * .188, 2.334 + sign_y * .045, -.4), .093, .078, INK)
	return g.mesh()
