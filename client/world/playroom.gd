extends RefCounted
## Miniature tracks above a toy-strewn rug and a tiled bathroom. Every prop
## uses the low floor as its datum so there are real shadows beneath the road.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const BLUE := Color("#277acb")
const AQUA := Color("#56deed")
const MINT := Color("#5be997")
const RED := Color("#f4355e")
const INK := Color("#322448")
const GOLD := Color("#ffbc0e")
const IVORY := Color("#fff5ec")
const BRONZE := Color("#a04535")
const PINK := Color("#fe86b5")


func build(scene: Scenery) -> void:
	var bath := scene.path.id == "bath"
	_walls(scene, bath)
	if bath:
		_bath(scene)
	else:
		_bedroom(scene)
	scene.model(&"Doodles", _bubble() if bath else _star(), true, bath)
	scene.model(&"Supplies", _brushes() if bath else _books())
	scene.model(&"Toys", _duck() if bath else _blocks())
	var rng := scene.random
	for i in range(0, scene.path.count, 9):
		var side := 1 if i % 2 == 0 else -1
		var h := rng.randf_range(8., 24.)
		var p := scene.path.at(i, side * 11.6, h)
		scene.place(&"Doodles", p, rng.randf_range(.71, 2.), i * .27)
		if i % 3 == 0 and scene.path.fits(p, 3.7):
			scene.place(&"Doodles", p + Vector3.UP * 6., .74, .64)
	for x in range(-277, 278, 41):
		for z in range(-233, 234, 41):
			var p := Vector3(x + rng.randf_range(-7., 7.), -5., z + rng.randf_range(-7., 7.))
			if bath and (p.z < -63. and p.x < 40. or absf(p.x) < 45. and p.z < 80.):
				continue
			if not bath and (p.z < -181. or p.distance_to(Vector3(-47, -5, -70)) < 67.):
				continue
			var size := rng.randf_range(.74, 1.42)
			if not scene.path.fits(p, 14.1 * size):
				continue
			var item := &"Supplies" if rng.randf() > .5 else &"Toys"
			scene.place(item, p, size, rng.randf() * TAU)
	scene.thin_on_low([&"Doodles"])


func _walls(scene: Scenery, bath: bool) -> void:
	var g := G.new()
	var glow := G.new()
	for k in 4:
		var axis := Basis(Vector3.UP, k * PI * .5)
		var edge := -axis.z * 374.
		g.box(edge + Vector3.UP * 161., Vector3(759, 339, 9), BLUE if bath else Color("#654790"), axis)
		for i in range(-9, 10):
			var p := edge + axis.x * 39.5 * i
			if bath:
				for j in 8:
					g.box(p + Vector3.UP * (j * 41. + 15.) + axis.z * 4.68, Vector3(38.8, 40.3, 2),
						[AQUA, Color("#80edfb")][(j + i) % 2], axis)
			else:
				g.box(p + Vector3.UP * 159. + axis.z * 4.48, Vector3(19.6, 331., 2), Color("#755699"), axis)
				var h := 195. - 25. * sin(i * TAU / 6.)
				glow.oval(p + Vector3.UP * h + axis.z * 9., Vector3(6., 7., 6.), [GOLD, AQUA, PINK][posmod(i, 3)])
				g.beam(p + Vector3.UP * h + axis.z * 9.,
					p + axis.x * 39.5 + Vector3.UP * (195. - 25. * sin((i + 1) * TAU / 6.)) + axis.z * 9.,
					1., 1., INK)
		g.box(edge + Vector3.UP * 320., Vector3(760, 16, 13), IVORY, axis)
		g.box(edge + Vector3.UP * 7., Vector3(760, 23, 14), AQUA if bath else BRONZE, axis)
		var frame := edge + Vector3.UP * 174. + axis.z * 10.
		g.box(frame, Vector3(164, 148, 5), IVORY, axis)
		for a: int in [-1, 1]:
			for b: int in [-1, 1]:
				glow.panel(frame + axis.z * 3. + axis.x * 39.5 * a + Vector3.UP * 35.7 * b,
					axis.x * 37.2, Vector3.UP * 33.2, Color("#fff3c6") if not bath else Color("#defbff"))
	g.attach(scene.root, "Wallpaper", false)
	glow.attach(scene.root, "Windows", false, true)


func _bath(scene: Scenery) -> void:
	var g := G.new()
	var spot := Vector3(-117, -4.9, -177)
	var stretch := Vector3(1.47, 1, 1.)
	for i in 4:
		var d := Vector3.RIGHT.rotated(Vector3.UP, .78 + i * PI * .5)
		g.oval(spot + d * 49. * stretch + Vector3.UP * 11., Vector3(9, 14, 9), GOLD)
	g.column(spot + Vector3.UP * 13., 26., 51., 67., IVORY, 24, Vector3.ZERO, stretch)
	g.column(spot + Vector3.UP * 39., 6., 69., 69., Color("#fff7f5"), 24, Vector3.ZERO, stretch)
	g.column(spot + Vector3.UP * 44., 2., 63., 63., AQUA, 24, Vector3.ZERO, stretch)
	var tap := spot + Vector3(-86, 43, -12)
	var water := tap + Vector3(32, 64, 0)
	g.tube(PackedVector3Array([tap, tap + Vector3.UP * 69., tap + Vector3(8, 76, 0),
		tap + Vector3(25, 76, 0), tap + Vector3(32, 69, 0), water]), 5., Color("#9caed2"), 12)
	g.column(water - Vector3.UP * 62., 62., 3.18, 4.6, Color("#76faff"), 9)
	for j in 49:
		var p := spot + Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 49.) * stretch * (53. + 4.8 * sin(j))
		g.oval(p + Vector3.UP * 46., Vector3.ONE * (4.9 + 2.19 * cos(j * 1.14)), IVORY, 7, 4)
	g.attach(scene.root, "RunningBath")
	var duck := _duck().attach(scene.root, "Quackers")
	duck.position = spot + Vector3(27, 42, 15)
	duck.rotation.y = .73
	duck.scale = Vector3.ONE * 5.1


func _duck() -> G:
	var g := G.new()
	g.oval(Vector3.UP * 3.25, Vector3(6.7, 4.3, 7.73), GOLD, 13, 7)
	g.oval(Vector3(0, 9, 3.76), Vector3.ONE * 5.17, GOLD, 13, 8)
	for s: int in [-1, 1]:
		g.oval(Vector3(5.52 * s, 4.47, -.44), Vector3(1.84, 2.42, 4.09), Color("#ffdb3c"))
		g.oval(Vector3(3.44 * s, 9.65, 7.08), Vector3(.96, 1.21, .95), INK)
		g.oval(Vector3(3.74 * s, 10.16, 7.67), Vector3.ONE * .37, IVORY)
	g.oval(Vector3(0, 8.49, 9.21), Vector3(3.48, .92, 2.84), Color("#ff5c23"), 10, 5)
	g.oval(Vector3(0, 7.89, 9.02), Vector3(3.08, .7, 2.51), Color("#e2422e"), 10, 5)
	g.column(Vector3(0, 4.51, -6.3), 2.94, 2.95, .49, GOLD, 8, Vector3.FORWARD * 3.63)
	return g


func _brushes() -> G:
	var g := G.new()
	g.column(Vector3.ZERO, 21., 7.34, 9.12, PINK, 10)
	g.band(Vector3.UP * 19., 1.2, 9.13, 9.23, IVORY, 10)
	for i in [-1, 0, 1]:
		var p := Vector3(i * 6., 35. + i * 4., i * -3.)
		g.beam(Vector3(i * 3., 14., 0), p, 2.8, 1.9, [RED, BLUE, MINT][i + 1])
		g.box(p + Vector3.UP * 4., Vector3(3.46, 9., 1.9), [RED, BLUE, MINT][i + 1])
		for k in 5:
			g.box(p + Vector3(0, 1.14 + k * 1.55, 2.), Vector3(3., 1.23, 3.), IVORY if k % 2 else AQUA)
	return g


func _bubble() -> G:
	var g := G.new()
	for j in 4:
		var arc := PackedVector3Array()
		for k in 7:
			arc.append(Vector3.RIGHT.rotated(Vector3.BACK, j * PI / 2. + k * .26) * 1.85)
		g.tube(arc, .074, [IVORY, AQUA, PINK, IVORY][j])
	g.oval(Vector3(-.75, .95, .1), Vector3(.4, .25, .17), Color.WHITE)
	return g


func _bedroom(scene: Scenery) -> void:
	var bed := G.new()
	var p := Vector3(-119, 10, -286)
	bed.box(p, Vector3(275, 29, 99), BRONZE)
	bed.box(p + Vector3.UP * 39., Vector3(266, 51, 97), IVORY)
	bed.box(p + Vector3(-30, 68, 11), Vector3(211, 17, 119), AQUA)
	bed.box(p + Vector3(-30, 31, 65), Vector3(211, 68, 11), AQUA)
	for j in 8:
		bed.box(p + Vector3(-122 + j * 23, 31, 71), Vector3(11, 68, 1.2), BLUE)
	bed.box(p + Vector3(141, 71, 0), Vector3(18, 147, 104), BRONZE)
	bed.oval(p + Vector3(99, 81, 0), Vector3(29, 28, 52), IVORY, 12, 6)
	bed.attach(scene.root, "BouncingBed")
	var bear := _teddy().attach(scene.root, "Bear")
	bear.position = Vector3(-47, -5, -70)
	bear.rotation.y = .69
	bear.scale = Vector3.ONE * 3.37


func _teddy() -> G:
	var g := G.new()
	var cocoa := Color("#bd663f")
	var latte := Color("#ffbe73")
	g.oval(Vector3.UP * 6., Vector3(5.94, 6.35, 4.59), cocoa, 12, 7)
	g.oval(Vector3(0, 5.79, 2.46), Vector3(4.29, 5.06, 2.57), latte, 10, 6)
	g.oval(Vector3.UP * 14.43, Vector3(6.41, 5.54, 5.27), cocoa, 14, 8)
	for s: int in [-1, 1]:
		g.oval(Vector3(s * 4.73, 18.45, -.4), Vector3(2.36, 2.53, 1.38), cocoa)
		g.oval(Vector3(s * 4.73, 18.45, .33), Vector3(1.81, 1.71, .87), PINK)
		g.oval(Vector3(s * 2.44, 15.67, 4.62), Vector3.ONE * .71, INK)
		g.oval(Vector3(s * 2.24, 15.87, 5.13), Vector3.ONE * .26, IVORY)
		g.oval(Vector3(6.15 * s, 7.54, 1.88), Vector3(2., 3.96, 2.3), cocoa,
			8, 6, Basis(Vector3.FORWARD, s * -.56))
		g.oval(Vector3(4.43 * s, 2.73, 4.14), Vector3(3.1, 3.23, 3.51), cocoa)
		g.oval(Vector3(4.43 * s, 2.73, 6.58), Vector3(2.19, 2.28, 1.43), latte)
		g.box(Vector3(s * 1.65, 9.54, 4.), Vector3(3.04, 2.41, 1.15), RED,
			Basis(Vector3.BACK, s * .26))
	g.oval(Vector3(0, 13.54, 4.46), Vector3(3.16, 2.45, 1.57), latte, 12, 6)
	g.oval(Vector3(0, 14.04, 5.98), Vector3(1.09, .74, .63), INK)
	g.oval(Vector3(0, 9.56, 4.35), Vector3.ONE, GOLD)
	g.tube(PackedVector3Array([Vector3(-1., 13.1, 6.), Vector3(0, 12.68, 6.),
		Vector3(1., 13.1, 6.)]), .12, INK)
	return g


func _books() -> G:
	var g := G.new()
	for j in 7:
		var basis := Basis(Vector3.UP, .49 * sin(j * 1.72))
		var p := Vector3.UP * (1.44 + j * 3.22)
		g.box(p, Vector3(19, 2.7, 12), IVORY, basis)
		g.box(p + basis.z * 6., Vector3(20, 3.12, 1.22), [RED, BLUE, MINT][j % 3], basis)
		g.box(p + Vector3.UP * 1.42, Vector3(20.1, .5, 13.1), [RED, BLUE, MINT][j % 3], basis)
	return g


func _blocks() -> G:
	var g := G.new()
	for j in 4:
		var p := Vector3.UP * (5.19 + j * 10.31)
		g.box(p, Vector3.ONE * 10.3, [RED, AQUA, GOLD, MINT][j])
		for k in 4:
			var d := Vector3.BACK.rotated(Vector3.UP, k * PI / 2)
			var side := Vector3.UP.cross(d)
			g.panel(p + d * 5.16, side * 4., Vector3.UP * 4., IVORY)
			for b in range(j + 1):
				var dot := p + d * 5.31 + side * ((b % 2) * 3 - 1.5) + Vector3.UP * (floorf(b / 2.) * 3. - 1.5)
				g.oval(dot, Vector3.ONE * 1.29, [RED, AQUA, GOLD, MINT][j])
	return g


func _star() -> G:
	var g := G.new()
	for i in 5:
		var a := Vector3.UP.rotated(Vector3.BACK, TAU * i / 5.)
		var b := a.rotated(Vector3.BACK, PI / 5.)
		var c := b.rotated(Vector3.BACK, PI / 5.)
		g.sheet(Vector3.ZERO, a * 2.2, b, GOLD)
		g.sheet(Vector3.ZERO, b, c * 2.2, GOLD)
		g.sheet(Vector3.ZERO, a * 2.2, Vector3(0, 0, 1.), PINK)
	return g
