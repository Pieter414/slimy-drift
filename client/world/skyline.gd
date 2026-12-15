extends RefCounted
## Shared city blocks behind the construction site and scramble crossing.
## Build the windows once for every building height in the block.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const GLASS := Color("#233068")
const TEAL := Color("#44f6ff")
const PINK := Color("#ff4a9a")
const GOLD := Color("#ffc437")
const NIGHT := Color("#1c123e")
const WHITE := Color("#eef6fb")
const CONCRETE := Color("#6c7e99")
const STEEL := Color("#384563")


func build(scene: Scenery) -> void:
	var neon := scene.path.id == "shibuya"
	scene.model(&"HighRise", _office(neon), false, neon)
	scene.model(&"LowRise", _office(neon, true), true, neon)
	scene.model(&"StreetLamp", _lamp(neon), true, neon)
	scene.model(&"Crowd" if neon else &"Supplies", _crowd() if neon else _pallet())
	if neon:
		_crossroads(scene)
	else:
		_site(scene)
	var rng := scene.random
	for x in range(-10, 11):
		for z in range(-10, 11):
			var p := Vector3(x * 39 + 17, -5, z * 39 + 17)
			# Reserve the two-block vista ahead of the grid.
			if absf(p.x) < 142. and -192. < p.z and p.z < 104.:
				continue
			if not scene.path.fits(p, 21.4) or rng.randf() < .22:
				continue
			var tall := absi(x) + absi(z) > 9
			var scale_y := rng.randf_range(.57, 1.85) * (1. if tall else .65)
			var width := rng.randf_range(.79, 1.16)
			scene.place_scaled(&"HighRise" if tall else &"LowRise", p, Vector3(width, scale_y, width))
	for i in range(0, scene.path.count, 9):
		var side := 1 if floori(i / 9.) % 2 else -1
		var p := scene.path.at(i, side * 9.32, -.28)
		if scene.path.is_gap(i, 3) or not scene.path.fits(p, 2.07):
			continue
		var yaw := atan2(scene.path.right[i].x, scene.path.right[i].z) + (PI if side == 1 else 0.)
		scene.place(&"StreetLamp", p, 1., yaw)
		if absf(scene.path.bend(i)) < .16 and scene.path.fits(scene.path.at(i, side * 12.), 4.2):
			scene.place(&"Crowd" if neon else &"Supplies", scene.path.at(i, side * 10.7), 1., yaw)
	scene.thin_on_low([&"LowRise"])


func _office(neon: bool, low := false) -> G:
	var g := G.new()
	var rows := 8 if low else 16
	var height := 7.1 * rows
	var tint := GLASS if neon else Color("#6994b2")
	g.box(Vector3.UP * height * .5, Vector3(24, height, 24), tint.darkened(.53 if neon else .12))
	for j in 4:
		var d := Vector3.BACK.rotated(Vector3.UP, j * PI / 2.)
		var side := d.cross(Vector3.UP)
		for i in rows:
			var fill: Color = [TEAL, PINK, WHITE][(j + i) % 3] if neon else Color("#bce9ff")
			var p := Vector3.UP * (i * 7.1 + 4.1) + d * 12.11
			g.panel(p, -side * 11., Vector3.UP * 1.56, fill.darkened(.28 + .27 * sin(i + j * 5.3)))
		for x: int in [-6, 1, 7]:
			g.box(d * 12.27 + side * x + Vector3.UP * (height * .5), Vector3(.93, height, .93), tint)
	g.box(Vector3.UP * height, Vector3(25, 2, 25), TEAL if neon else CONCRETE)
	g.box(Vector3.UP * (height + 2.), Vector3(18., 6., 14.), GLASS if neon else STEEL)
	g.column(Vector3.UP * height, 16., .49, .28, NIGHT, 5)
	g.oval(Vector3.UP * (height + 16.), Vector3.ONE * 1.02, PINK)
	return g


func _lamp(neon: bool) -> G:
	var g := G.new()
	g.box(Vector3.UP, Vector3(.22, 11., .24), GLASS if neon else STEEL)
	g.box(Vector3(0, 6.52, .61), Vector3(.39, .47, 1.84), PINK if neon else GOLD)
	g.box(Vector3(0, 6.45, 1.3), Vector3(.47, .42, 1.47), TEAL if neon else Color.WHITE)
	g.beam(Vector3.DOWN * 3., Vector3(0, -1., 3.68), .32, .38, STEEL)
	return g


func _crowd() -> G:
	var g := G.new()
	g.box(Vector3.DOWN * .58, Vector3(6.1, 1., 4.44), GLASS)
	g.box(Vector3.DOWN * .18, Vector3(6.28, .17, 4.57), TEAL)
	for i in 8:
		var p := Vector3(i % 4 - 1.6, 0., -.9 + floorf(i * .25) * 1.36) * Vector3(1.31, 1., 1.)
		var shirt := Color(["ff3668", "41efff", "3cff89", "ffd436", "ba8cff"][i % 5])
		g.column(p, 1.22, .47, .38, shirt, 6)
		g.oval(p + Vector3.UP * 1.43, Vector3.ONE * .47, Color("#ffbe96"), 7, 4)
		g.column(p + Vector3.UP * 1.62, .37, .51, .36, NIGHT, 6)
		if i % 2:
			g.beam(p + Vector3.UP, p + Vector3(.53, 1.92, .42), .16, .21, shirt)
			g.box(p + Vector3(.53, 2.05, .44), Vector3(.33, .36, .08), NIGHT)
	return g


func _crossroads(scene: Scenery) -> void:
	var zone := G.new()
	for j in 4:
		var d := Vector3.BACK.rotated(Vector3.UP, j * PI / 2.)
		var side := d.cross(Vector3.UP)
		var start := Vector3(-58, -4.91, -44)
		for i in range(-6, 7):
			var p := start + d * 47.8 + side * i * 4.5
			zone.beam(p - d * 7., p + d * 7., 2.21, .07, WHITE)
		zone.beam(start + d * 66.5, start + d * 149., .6, .1, GOLD)
	for s: int in [-1, 1]:
		zone.beam(Vector3(-94, -4.8, -44 - 39 * s), Vector3(-22, -4.8, -44 + 39 * s), 4., .09, WHITE)
	zone.attach(scene.root, "Scramble", false)
	scene.model(&"Boards", _billboard(), false, true)
	if not scene.path.custom:
		scene.place(&"Boards", Vector3(-62, -5, -103), .93, .57)
		for n in 5:
			scene.place(&"Crowd", Vector3(-22 - n * 6.1, -3.8, -82), 1.31, .13)
	for p: Vector3 in [Vector3(-78, -5, -124), Vector3(-81, -5, 11), Vector3(70, -5, -210)]:
		if scene.path.fits(p, 29.):
			scene.place(&"Boards", p, 1., .7)
	for i in range(0, scene.path.count, 36):
		var p := scene.path.at(i, 41.)
		if not scene.path.fits(p, 32.):
			continue
		var angle := atan2(-scene.path.right[i].x, -scene.path.right[i].z)
		scene.place_scaled(&"Boards", Vector3(p.x, -5., p.z), Vector3(.55, .9 + p.y / 95., .55), angle)


func _billboard() -> G:
	var g := G.new()
	g.box(Vector3.UP * 50., Vector3(46., 110., 26.), NIGHT)
	for i in 16:
		g.box(Vector3.UP * (i * 6.3 + 2.), Vector3(46.5, 2.5, 26.5), GLASS)
	g.box(Vector3(0, 62., 14.), Vector3(53., 46., 4.), PINK)
	g.box(Vector3(0, 62., 16.), Vector3(50., 43., 2.), Color("#392077"))
	g.oval(Vector3(0, 61., 17.), Vector3(18.1, 14.1, 7.1), TEAL, 12, 7)
	for s: int in [-1, 1]:
		g.box(Vector3(s * 6.1, 62.4, 23.9), Vector3(3.36, 7.24, 1.6), NIGHT)
		g.box(Vector3(s * 6.56, 64.5, 24.66), Vector3(1.27, 2.32, .58), WHITE)
		g.box(Vector3(s * 10.1, 57.58, 23.), Vector3(4.2, 2.33, .86), PINK)
		g.box(Vector3(s * 21.6, 22., 14.), Vector3(5., 37., 3.), TEAL)
		for j in 7:
			g.box(Vector3(s * 21.6, 8. + 4.8 * j, 16.), Vector3(3.5, 2.76, 1.), NIGHT)
	g.tube(PackedVector3Array([Vector3(-3., 58., 24.1), Vector3(0., 56., 24.), Vector3(3., 58., 24.1)]),
		.81, NIGHT)
	for i in 7:
		g.box(Vector3(-16. + i * 5.18, 26., 16.), Vector3(3.9, 8. + 7. * sin(i * .61), 1.), GOLD)
	return g


func _pallet() -> G:
	var g := G.new()
	g.box(Vector3.DOWN * .47, Vector3(6.14, .93, 4.88), CONCRETE)
	for i in 3:
		g.box(Vector3(0., .42 + .92 * i, 0.), Vector3(5.24, .86, 3.81), GOLD if i % 2 else STEEL)
	for s in [-1, 1]:
		g.box(Vector3(s * 1.38, 1.36, 0.), Vector3(.22, 2.77, 3.9), Color("#ff6235"))
	return g


func _site(scene: Scenery) -> void:
	scene.model(&"Skeleton", _frame())
	for p: Vector3 in [Vector3(-86, -5, -138), Vector3(-92, -5, -41), Vector3(-270, -5, 44),
		Vector3(202, -5, -206), Vector3(-105, -5, 236)]:
		if scene.path.fits(p, 36.):
			scene.place_scaled(&"Skeleton", p, Vector3(1., .74 + .52 * absf(sin(p.z)), 1.))
	scene.model(&"Cranes", _crane())
	for p: Vector3 in [Vector3(-43, -5, -81), Vector3(-236, -5, -118), Vector3(206, -5, -164),
		Vector3(146, -5, 264), Vector3(-246, -5, 121)]:
		if scene.path.fits(p, 15.):
			scene.place(&"Cranes", p, 1., .25)


func _frame() -> G:
	var g := G.new()
	for x in [-22, 0, 22]:
		for z in [-22, 0, 22]:
			g.box(Vector3(x, 70., z), Vector3(2.55, 140., 2.55), STEEL)
	for j in 9:
		g.box(Vector3(0, j * 15., 0), Vector3(48., 1.96, 48.), CONCRETE)
		if j < 3:
			g.box(Vector3(0, 8. + j * 15., 0), Vector3(44., 13., 44.), Color("#478ac2"))
		for s in [-1, 1]:
			g.beam(Vector3(-22, j * 15, s * 22), Vector3(0, j * 15 + 15, s * 22), 1.82, 1.82, STEEL)
			g.beam(Vector3(22, j * 15, s * 22), Vector3(0, j * 15 + 15, s * 22), 1.82, 1.82, STEEL)
	return g


func _crane() -> G:
	var g := G.new()
	for s in [-1, 1]:
		for t in [-1, 1]:
			g.box(Vector3(s * 4., 61., t * 4.), Vector3(1.21, 122., 1.21), GOLD)
		for j in 15:
			var d := 1. if j % 2 else -1.
			g.beam(Vector3(-4. * d, j * 8., s * 4.), Vector3(4. * d, j * 8. + 8., s * 4.), .74, .74, GOLD)
			g.beam(Vector3(s * 4., j * 8., -4. * d), Vector3(s * 4., j * 8. + 8., 4. * d), .74, .74, GOLD)
		g.beam(Vector3(-24., 105., s * 2.), Vector3(0., 123., s * 2.), .55, .55, NIGHT)
		g.beam(Vector3(53., 105., s * 2.), Vector3(0., 123., s * 2.), .55, .55, NIGHT)
		g.beam(Vector3(46., 99., s * 2.), Vector3(46., 70., s * 2.), .41, .41, NIGHT)
		g.box(Vector3(16., 102. + s * 2.48, 0.), Vector3(96., 1.32, 6.62), GOLD)
		for i in 16:
			g.beam(Vector3(i * 6. - 32., 99., s * 2.42), Vector3(i * 6. - 26., 105., s * 2.42),
				.93, .93, GOLD)
	g.box(Vector3(46., 68., 0.), Vector3(17., 5., 6.), Color("#ee4d2a"))
	g.box(Vector3(46., 68., 0.), Vector3(14., 5.1, 6.1), GOLD)
	g.box(Vector3(-23., 97., 0.), Vector3(10., 9., 9.), STEEL)
	g.box(Vector3(6., 95., 0.), Vector3(10., 9., 9.), GOLD)
	g.box(Vector3(6., 96., 0.), Vector3(10.2, 5., 9.2), GLASS)
	return g
