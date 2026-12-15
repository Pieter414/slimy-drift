extends RefCounted
## A festival at the top of the karst pillars. A golden-maned river dragon
## coils around the first peak. The pagodas and lantern trails mark the turns.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const GOLD := Color("#ffc239")
const JADE := Color("#188478")
const CORAL := Color("#fb3d30")
const LAVA := Color("#b01f2b")
const EBONY := Color("#351e3a")
const ROOF := Color("#144451")
const STONE := Color("#545176")
const CREAM := Color("#fff3c5")
const FACE := Vector3(-17.8, 29., -70.)


func build(scene: Scenery, terrain: Terrain) -> void:
	_dragon(scene)
	_tower(scene)
	scene.model(&"Karst", _karst())
	scene.model(&"Cedar", _tree())
	scene.model(&"Lanterns", _lantern(), false, true)
	var rng := scene.random
	for i in 58:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 58.)
		var p := scene.path.center + direction * rng.randf_range(350., 444.)
		p.y = Terrain.WATER_Y
		var width := rng.randf_range(2.4, 5.1)
		var scale_y := rng.randf_range(3.03, 8.12)
		if p.x > 177. and p.z > 127.:
			scale_y = minf(scale_y, 4.1)
		scene.place_scaled(&"Karst", p, Vector3(width, scale_y, width), i)
	for x in range(-8, 9):
		for z in range(-8, 9):
			var p := Vector3(x * 33 + rng.randf_range(-6, 6), Terrain.WATER_Y, z * 33 + rng.randf_range(-6, 6))
			if absf(p.x) < 62 and p.z < 21 and p.z > -153:
				continue
			var radius := rng.randf_range(.84, 1.88)
			if scene.path.fits(p, radius * 11.45):
				var altitude := rng.randf_range(.82, 4.0)
				scene.place_scaled(&"Karst", p, Vector3(radius, altitude, radius), p.z)
	for p in terrain.bank + terrain.outer:
		if rng.randf() < .49 and scene.path.fits(p, 5.5):
			scene.place(&"Cedar", p, rng.randf_range(.5, 1.6), p.x)
	_rows(scene)
	scene.clear_around([&"Cedar"], &"Karst", 9.)
	scene.thin_on_low([&"Cedar"])


func _karst() -> G:
	var peak := G.new()
	peak.column(Vector3.DOWN * 3, 12., 10.9, 8.57, Color("#4b5179"), 9, Vector3(-.8, 0, -.7))
	peak.band(Vector3(-.8, 9., -.7), 16., 8.57, 7.8, Color("#666c84"), 9, Vector3(.8, 0, .7))
	peak.column(Vector3.UP * 25., 5.2, 7.9, 6.48, STONE, 9)
	peak.column(Vector3.UP * 30.1, 1.54, 6.88, 5.77, JADE, 9)
	for i in 5:
		var branch := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5)
		var out := branch * 4.4 + Vector3.UP * 31.4
		peak.column(out, 1.86, 1.77, 1.03, Color("#296057"), 7, branch * .74)
		var p := branch * 7.3 + Vector3.UP * (13. + 3.32 * i)
		peak.column(p, 1.23, 2.42, 1.82, JADE, 6)
	return peak


func _tree() -> G:
	var plant := G.new()
	plant.column(Vector3.DOWN * 2., 6., .53, .24, EBONY, 5, Vector3(.55, 0., .26))
	for i in 4:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 1.8)
		var p := Vector3.UP * (3.1 + i * 1.65)
		plant.beam(p + Vector3.DOWN * 1.5, p + dir * 2., .24, .25, EBONY)
		plant.column(p + dir * 1.47, 1.04, 2.6, 1.48, JADE, 7)
	plant.beam(Vector3.UP * 3., Vector3.UP * 8.5, .28, .26, EBONY)
	return plant


func _lantern() -> G:
	var glow := G.new()
	glow.column(Vector3.DOWN * 1.07, .25, .46, .62, GOLD, 8)
	glow.band(Vector3.DOWN * .82, .54, .62, .94, LAVA, 8)
	glow.band(Vector3.DOWN * .28, .56, .94, .94, CORAL, 8)
	glow.band(Vector3.UP * .28, .54, .94, .62, LAVA, 8)
	glow.column(Vector3.UP * .82, .25, .62, .46, GOLD, 8)
	glow.column(Vector3.DOWN * 2., .96, .21, .08, GOLD, 6)
	return glow


func _rows(scene: Scenery) -> void:
	var frame := G.new()
	var path := scene.path
	for i in range(7, path.count, 12):
		if path.is_gap(i, 7):
			continue
		for side: int in [-1, 1]:
			var p := path.at(i, side * (path.half_width + 4.))
			if path.near_cut(p, 5.):
				continue
			var edge := path.right[i] * side
			frame.box(p, Vector3(.31, 12., .31), LAVA)
			frame.beam(p + Vector3.UP * 5.7 + edge, p + Vector3.UP * 5.7 - edge, .34, .33, EBONY)
			scene.place(&"Lanterns", p + Vector3.UP * 4.52 - edge * .8, .93)
	frame.attach(scene.root, "FestivalPoles", false)
	for i in 140:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.3)
		var p := scene.path.center + dir * scene.random.randf_range(136, 312)
		p.y = scene.random.randf_range(50., 151.)
		if scene.path.fits(p, 4.):
			scene.place(&"Lanterns", p, scene.random.randf_range(.7, 1.32))


func _tower(scene: Scenery) -> void:
	var spire := G.new()
	spire.column(Vector3.DOWN * 2., 13., 20., 14., STONE, 9)
	spire.column(Vector3.UP * 11., 1.3, 14.6, 14.5, JADE, 9)
	for i in 5:
		var base := Vector3.UP * (12.2 + i * 8.)
		var w := 8.85 - i * 1.11
		spire.column(base, 5.9, w * .88, w * .85, CORAL, 8)
		for j in 8:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 8.)
			var right := Vector3.UP.cross(out)
			var foot := base + out * w * .86
			spire.column(foot, 6.5, .35, .29, LAVA, 7)
			var panel := base + Vector3.UP * 3.03 + out.rotated(Vector3.UP, PI / 8.) * w * .825
			spire.panel(panel, right.rotated(Vector3.UP, PI / 8.) * w * .21, Vector3.UP * 1.56, GOLD)
			var hip := base + Vector3.UP * 5.56 + out * w * 1.46
			spire.beam(hip - out * 1.24, hip + out * 1.43 + Vector3.UP * 1.17, .48, .47, GOLD)
		spire.column(base + Vector3.UP * 5.11, .62, w * 1.46, w * 1.47, EBONY, 8)
		spire.column(base + Vector3.UP * 5.69, 2.67 if i != 4 else 4.46, w * 1.46, .12 if i == 4 else w * .72, ROOF, 8)
	spire.column(Vector3.UP * 53., 6.3, .89, .1, GOLD, 7)
	scene.model(&"Pagodas", spire)
	for p: Vector3 in [Vector3(31., -8., -62.), Vector3(-56., -8., -192.), Vector3(217., -8., 159.), Vector3(-224., -8., 89.)]:
		if scene.path.fits(p, 20.):
			var s := 1. if p.x == 31. else 1.38
			scene.place_scaled(&"Pagodas", p, Vector3(1, s, 1), .42)


func _dragon(scene: Scenery) -> void:
	var ridge := G.new()
	var body := G.new()
	var mane := G.new()
	var base := Vector3(-37, -8, -85)
	ridge.column(base, 26., 15.85, 11.37, STONE, 10)
	ridge.column(base + Vector3.UP * 26., 29., 11.37, 9.5, Color("#646583"), 10)
	ridge.column(base + Vector3.UP * 55., 2.5, 9.67, 7.39, JADE, 10)
	ridge.attach(scene.root, "DragonRock")
	var curve := PackedVector3Array()
	for i in 43:
		var t := i / 42.
		var dir := Vector3.RIGHT.rotated(Vector3.UP, 12.67 * t)
		var point := base + Vector3.UP * (5. + 47. * t) + dir * (19. - 3.7 * t)
		curve.append(point)
		if i % 2 == 0:
			var start := point + Vector3.UP * 2.45
			mane.column(start, 3.35, 1.18, .05, GOLD, 5, -dir.cross(Vector3.UP) * 2.09)
	curve.append(Vector3(-15, 41, -86))
	curve.append(Vector3(-18, 34, -76))
	curve.append(FACE)
	body.tube(curve, 3.35, LAVA, 9)
	var belly := PackedVector3Array()
	for p in curve:
		belly.append(p + Vector3.DOWN * 2.41)
	body.tube(belly, 1.51, GOLD, 7)
	body.box(FACE, Vector3(9.18, 8.42, 7.06), CORAL)
	var nose := FACE + Vector3(1.46, -1.54, 4.7)
	body.box(nose, Vector3(8.02, 3.24, 4.72), CORAL)
	body.box(nose + Vector3.DOWN * 2.13, Vector3(7.88, 1.34, 4.49), EBONY)
	body.box(nose + Vector3.DOWN * 3.13, Vector3(7.63, 1.04, 4.12), GOLD)
	for side: int in [-1, 1]:
		var eye := FACE + Vector3(2.58 * side, 1.14, 3.61)
		body.box(eye, Vector3(3.05, 3.26, .4), CREAM)
		body.box(eye + Vector3(.61, .01, .34), Vector3(1.41, 2.49, .46), EBONY)
		mane.box(eye + Vector3(.81, .71, .62), Vector3(.42, .43, .11), CREAM)
		mane.box(eye + Vector3(0, 2.03, .48), Vector3(4.78, 1.16, .86), GOLD, Basis(Vector3.BACK, .21 * side))
		var tooth := nose + Vector3(2.84 * side, -2.27, 1.94)
		body.column(tooth + Vector3.DOWN * .85, 1.68, .05, .65, CREAM, 5)
		body.box(nose + Vector3(1.96 * side, .39, 2.39), Vector3(1.1, .77, .21), LAVA)
		var horn := FACE + Vector3(2.57 * side, 3.95, 0)
		var tip := horn + Vector3(2.5 * side, 4., -1.)
		mane.beam(horn, tip, 1.04, 1.4, GOLD)
		mane.beam(tip, tip + Vector3(1.5 * side, 2., -4.), .89, 1.24, GOLD)
		mane.beam(tip, tip + Vector3(.41 * side, 3.7, .78), .69, .72, GOLD)
		var whisker := PackedVector3Array()
		for j in 9:
			var p := nose + Vector3(2.6 * side, .2, 1.76)
			whisker.append(p + Vector3(j * 1.78 * side, sin(.73 * j) * 1.98, j * .16))
		mane.tube(whisker, .24, GOLD, 5)
	body.attach(scene.root, "RiverDragon")
	mane.attach(scene.root, "DragonGold", false, true)
