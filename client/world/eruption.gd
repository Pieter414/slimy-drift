extends "res://client/world/master_scenery.gd"
## The ash plain above the crater and the lava vault below it.

const LAVA := Color("#ff681c")
const OBSIDIAN := Color("#431833")
const GLOW := Color("#ffcf46")


func build(terrain: Terrain) -> void:
	if path.id == "volcano":
		_chamber()
		flags([GLOW, RED])
	else:
		_sand(terrain)
		flags([RED, MILK])


func _sand(terrain: Terrain) -> void:
	var foot := Vector3(70., -11., -70.)
	var crater := G.new()
	var streams := G.new()
	crater.column(Vector3.ZERO, 23., 58., 31., Color("#914347"), 14)
	crater.column(Vector3.UP * 22.9, 19., 31.2, 20.6, Color("#764053"), 14)
	crater.band(Vector3.UP * 41.9, 3., 20.7, 21., OBSIDIAN, 14)
	streams.column(Vector3.UP * 44., .53, 21., 21., LAVA, 14)
	for j in 14:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 14.)
		var shade := Color("#582545") if j % 3 else Color("#803149")
		crater.beam(radial * 45. + Vector3.UP * 10., radial * 20. + Vector3.UP * 43., 3., 3., shade)
		if j % 4 == 2:
			var start := radial.rotated(Vector3.UP, .21)
			streams.tube(PackedVector3Array([
				start * 19.9 + Vector3.UP * 45., start * 28. + Vector3.UP * 35.,
				start * 35. + Vector3.UP * 23., start * 54. + Vector3.UP * 7.,
			]), 1.23, LAVA)
		if j % 2 == 0:
			var p := radial * 20. + Vector3.UP * 43.
			crater.oval(p, Vector3(4., 3., 4.), OBSIDIAN, 6, 4)
	feature(crater, "Bromo", foot)
	feature(streams, "HotLava", foot, false)
	claim(foot, 58.)
	_eruption(foot + Vector3.UP * 44., 1., true)
	_temple()
	# Thin, wind-scoured tufts and small lava bombs across the ash field.
	var tuft := G.new()
	for i in 6:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.)
		tuft.sheet(axis * .45, axis * .9, axis * 1.15 + Vector3.UP * (1.7 + .2 * i), Color("#f5b659"))
	var bomb := G.new()
	bomb.oval(Vector3.ZERO, Vector3(2.61, 2.06, 3.17), Color("#663244"), 7, 4)
	bomb.oval(Vector3.UP * 1.14, Vector3(1.63, 1.54, 2.35), Color("#a54f48"), 7, 3)
	scene.model("AshGrass", tuft)
	scene.model("Bombs", bomb)
	for p in terrain.outer + terrain.bank:
		var size := rng.randf_range(.57, 2.52)
		if not claim(p, size * 3.22):
			continue
		var key := "AshGrass" if rng.randf() < .66 else "Bombs"
		scene.place(key, p, size, rng.randf() * TAU)
	scene.thin_on_low([&"Bombs", &"AshGrass"])
	for j in 3:
		var ash := G.new()
		for i in 13:
			var p := Vector3(7. * i - 42., rng.randf_range(-4., 4.), rng.randf_range(-18., 18.))
			ash.oval(p, Vector3(9., 4., 12.), Color("#fcb87c"), 6, 3)
		moving(ash, "AshFront", Vector3(-18., j * 43. + 28., -247. - 33. * j),
			Motion.BOB, 922 + j * 97, Vector3(97., 6., 13.), j / 3.)


func _temple() -> void:
	var shrine := G.new()
	var base := Vector3(-43., -7., -56.)
	claim(base, 21.)
	for i in 6:
		var p := Vector3.UP * 1.25 * i
		shrine.box(p, Vector3(26. - i * 1.2, 1.43, 18. - i * .92), Color("#d16c46"))
	shrine.box(Vector3.UP * 8., Vector3(10., 3.7, 9.), Color("#a53e34"))
	for i in 7:
		var r := 6.81 - i * .8
		var p := Vector3.UP * (9. + i * 2.76)
		shrine.column(p, 1.95, r, r * .35, OBSIDIAN, 6)
		shrine.column(p + Vector3.UP * 1.89, 1.4, r * .35, r * .35, GLOW, 6)
		shrine.band(p, .29, r, r, GLOW, 6)
	shrine.column(Vector3.UP * 28.8, 5., 1.3, 0., CITRUS, 8)
	for side: int in [-1, 1]:
		for i in 8:
			var p := Vector3(side * (9.2 + .42 * i), 7.8 + i * 1.4, 6.)
			shrine.box(p, Vector3(4.8 - i * .5, 1.46, 3.), Color("#a53e34"))
	feature(shrine, "SeaOfSand", base).rotation.y = .67


func _eruption(center: Vector3, size: float, smoke: bool) -> void:
	for j in 4:
		var stones := G.new()
		for i in 11:
			var axis := Vector3.RIGHT.rotated(Vector3.UP, j + i * TAU / 11.)
			var p := axis * rng.randf_range(8., 18.) + Vector3.UP * rng.randf_range(1., 18.)
			var tone := GLOW if i % 3 else LAVA
			stones.oval(p * size, Vector3.ONE * size * rng.randf_range(.76, 2.28), tone, 6, 3)
		moving(stones, "Burst", center, Motion.BURST, 199, Vector3.UP * (116. * size), j * .25, false)
	if not smoke:
		return
	var vent := G.new()
	vent.oval(Vector3.UP * 1.6, Vector3(9., 8., 9.), Color("#ee7937"), 8, 4)
	vent.oval(Vector3.UP * 9.4, Vector3(8., 8., 8.), Color("#a75c52"), 8, 4)
	moving(vent, "RedFume", center, Motion.PULSE, 86, Vector3(.18, .24, .17))
	for j in 7:
		var cloud := G.new()
		for i in 6:
			var p := Vector3.RIGHT.rotated(Vector3.UP, j + i * TAU / 6.) * 8.
			p.y = rng.randf_range(-6., 8.)
			cloud.oval(p, Vector3(8., 11.8, 8.), Color("#653750") if i % 2 else Color("#7c4361"), 8, 4)
		moving(cloud, "AshCloud", center, Motion.VENT, 477, Vector3(35., 99., -19.), j / 7.)


func _chamber() -> void:
	var pool: MeshInstance3D = scene.root.get_node("Lagoon")
	Motion.mark(pool, Motion.BOB, 1032, Vector3.UP * 4.6)
	var roof := G.new()
	var hot := G.new()
	# A hollow faceted caldera, with inward-facing walls for the player
	# and the same culling on the exterior so the drone can see through it.
	for j in 38:
		var a := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 38.)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (j + 1) * TAU / 38.)
		var tone := OBSIDIAN.darkened(.13 + .075 * sin(1.73 * j))
		roof.quad(a * 381., b * 381., b * 376. + Vector3.UP * 224.,
			a * 376. + Vector3.UP * 224., tone)
		roof.quad(a * 376. + Vector3.UP * 224., b * 376. + Vector3.UP * 224.,
			b * 68. + Vector3.UP * 311., a * 68. + Vector3.UP * 311., Color("#5f2443"))
		if j % 3 == 2:
			hot.beam(a * 365. + Vector3.UP * 221., a * 355., 7., 4., LAVA)
		for i in 4:
			var p := a * (i * 28. + 113.) + Vector3.UP * (298. - 9. * i)
			var h := rng.randf_range(17., 45.)
			roof.column(p - Vector3.UP * h, h, .3, 8., tone, 6)
	roof.attach(scene.root, "Vault", false)
	hot.attach(scene.root, "MagmaFalls", false, true)
	claim(Vector3(39., -12., -92.), 28.)
	claim(Vector3(-79., -8., -126.), 24.)
	var stone := G.new()
	stone.band(Vector3.ZERO, 23., 4., 3.7, OBSIDIAN, 6)
	stone.band(Vector3.UP * 23., 1.2, 3.7, 3.65, LAVA, 6)
	stone.column(Vector3.UP * 24.2, 1.8, 3.65, 3.71, Color("#763052"), 6)
	scene.model("Basalt", stone)
	for j in range(0, path.count, 3):
		var side := -1 if j % 2 else 1
		var p := path.at(j, rng.randf_range(18., 51.) * side)
		if (absf(p.x) < 63. and p.z > -106. and p.z < 72.) or not claim(p, 10.):
			continue
		var height := maxf(13., p.y + rng.randf_range(-14., 28.))
		for i in 5:
			var base := Vector3(p.x, -14., p.z) + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.) * 5.91
			var scale_y := (height + 14. + 8. * sin(j * i * 1.53)) / 26.
			scene.place_scaled("Basalt", base, Vector3(.87, scale_y, .87))
	scene.thin_on_low([&"Basalt"])
	# A cheeky living volcano watches takeoff through two dark goggles.
	var face := G.new()
	var core := G.new()
	var spot := Vector3(39., -12., -92.)
	face.column(Vector3.ZERO, 36., 27., 14., OBSIDIAN, 9)
	face.column(Vector3.UP * 35.7, 10., 14., 10., Color("#75344a"), 9)
	core.column(Vector3.UP * 45.5, 1.4, 10.48, 10., GLOW, 9)
	for side: int in [-1, 1]:
		var eye := Vector3(side * 7., 29., 14.7)
		face.oval(eye, Vector3(6., 6.53, 3.9), Color("#cd3440"))
		core.oval(eye + Vector3.BACK * 1.2, Vector3(4.6, 5.28, 3.5), GLOW)
		core.oval(eye + Vector3(-.73, .35, 4.), Vector3(1., 3., 1.06), INK)
		core.beam(eye + Vector3(-side * 4., 3.1, 4.), eye + Vector3(side * 5., 6.6, 3.), 1.8, 2.1, INK)
		core.beam(Vector3(side * 8., 45., 6.), Vector3(side * 14., 9., 18.), 3.1, 2.4, LAVA)
	face.oval(Vector3(0, 19., 20.3), Vector3(4.9, 3.1, 1.76), INK)
	for x in [-2., 2.]:
		face.box(Vector3(x, 20.6, 22.), Vector3(2.29, 1.84, 1.7), MILK)
	feature(face, "Fuming", spot).rotation.y = -.54
	feature(core, "FireEyes", spot, false).rotation.y = -.54
	_eruption(spot + Vector3.UP * 46., 1.32, false)
	_eruption(Vector3(-79., -8., -126.), 1.4, false)
