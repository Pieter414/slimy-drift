extends "res://client/world/master_scenery.gd"
## Terraced tea gardens, the Kelok flyovers and the Yungas cliff road.

const TEA := Color("#96c947")
const PINE := Color("#297961")
const BRICK := Color("#a5413d")
const WOOD := Color("#774332")


func build(terrain: Terrain) -> void:
	_plants()
	match path.id:
		"puncak":
			_gardens()
			_forest(terrain, true)
			flags([RED, MILK])
		"kelok":
			_valley()
			_flyover()
			_rainforest()
			flags([RED, CITRUS, INK])
		"bolivia":
			_yungas(terrain)
			_forest(terrain, false)
			flags([RED, CITRUS, PINE])


func _plants() -> void:
	var vines := G.new()
	for j in 3:
		var reach := rng.randf_range(4., 13.)
		var anchor := Vector3(0., j * .37, -1.8 + j * 1.8)
		vines.oval(anchor, Vector3(1.1, 1.42, 2.4), PINE.lightened(j * .054), 6, 3)
		vines.column(anchor + Vector3.DOWN * reach, reach, .08, .96, TEA if j % 2 else PINE, 5)
		for i in 2:
			vines.oval(anchor + Vector3.DOWN * reach * (.18 + .21 * i), Vector3(.97, 1.66, .88), PINE, 5, 3)
	scene.model("Vines", vines)
	for i in range(3, path.count, 4):
		if path.is_gap(i, 4) or path.near_crossing(i, 8):
			continue
		var side := -1 if (i + 3) % 16 < 8 else 1
		var p := path.at(i, (path.half_width + 3.61) * side, -4.)
		if not path.near_cut(p, 6.5):
			scene.place("Vines", p, rng.randf_range(.77, 1.06), atan2(-path.right[i].z, path.right[i].x))
	scene.thin_on_low([&"Vines"])


func _valley() -> void:
	var shrubs := G.new()
	shrubs.oval(Vector3.UP, Vector3(9., 4., 8.), Color("#46934b"), 7, 3)
	shrubs.oval(Vector3(2., 3.7, 2.), Vector3(5.7, 4.6, 5.7), TEA, 6, 3)
	scene.model("Ferns", shrubs)
	for j in 640:
		var p := Vector3(rng.randf_range(-287., 312.), -28., rng.randf_range(-268., 282.))
		if absf(p.x + 32. * sin(p.z * .024)) > 14.:
			scene.place("Ferns", p, rng.randf_range(.84, 2.7), rng.randf() * TAU)
	scene.thin_on_low([&"Ferns"])
	var stream := G.new()
	for j in range(-64, 64):
		var z := j * 5.
		var a := Vector3(-32. * sin(z * .024), -27.6, z)
		var b := Vector3(-32. * sin((z + 5.) * .024), -27.6, z + 5.)
		var delta := Vector3.RIGHT * 11.
		stream.quad(a - delta, a + delta, b + delta, b - delta, Color("#27bfb2"))
		if j % 4 == 1:
			stream.beam(a + Vector3.LEFT * 6., b + Vector3.LEFT * 5., .74, .44, Color("#e5fff3"))
	stream.attach(scene.root, "River", false)


func _ledge(shape: G, origin: Vector3, height: float, radius: float) -> void:
	var p := origin
	for i in 5:
		var width := radius * (1. - i * .095)
		var tint := Color("#67554c").lightened(.064 * sin(i * 2.7) + .08)
		shape.column(p, height * .2 + .4, width, width * .87, tint, 7)
		p += Vector3.UP * height * .2
	shape.column(p, 1.64, radius * .66, radius * .53, Color("#7db651"), 7)
	for i in 4:
		var cap := p + Vector3.RIGHT.rotated(Vector3.UP, i * PI * .5) * radius * .44
		shape.oval(cap + Vector3.UP * 1.68, Vector3(2.3, 1.64, 2.3), PINE, 6, 3)


func _forest(terrain: Terrain, tea: bool) -> void:
	scene.model("Pines", canopy(Color("#68b846"), PINE, true))
	scene.model("Broadleaf", canopy(TEA, Color("#378441")))
	var bush := G.new()
	bush.oval(Vector3.UP * .8, Vector3(1.6, 1.15, 1.45), TEA if tea else PINE, 6, 3)
	scene.model("Hedge", bush, true)
	for p in terrain.bank + terrain.outer:
		var size := rng.randf_range(.67, 1.67)
		if not claim(p, size * 3.48):
			continue
		var tree := "Pines" if rng.randf() < (.48 if tea else .21) else "Broadleaf"
		scene.place(tree, p, size, rng.randf() * TAU)
		if rng.randf() < .62:
			scene.place("Hedge", p + Vector3.LEFT * size * 1.22, size)
	scene.thin_on_low([&"Pines", &"Broadleaf"])


func _gardens() -> void:
	# Row upon row of clipped tea bushes climb the terraced orchard.
	var hill := G.new()
	hill.band(Vector3.DOWN * 198., 190., 30., 30., PINE.darkened(.22), 11)
	for j in 7:
		var radius := 31. - j * 3.5
		var foot := Vector3(0, j * 4.84 - 8., 0)
		hill.column(foot, 5., radius, radius - .36, PINE.darkened(.16), 18)
		hill.band(foot + Vector3.UP * 3., 1.92, radius + .1, radius - .19, TEA, 18)
		hill.column(foot + Vector3.UP * 4.8, .62, radius - .19, radius - .4, Color("#bbe044"), 18)
		for i in 28:
			var angle := TAU * i / 28.
			var p := foot + Vector3(cos(angle), 0., sin(angle)) * (radius - 1.54) + Vector3.UP * 5.75
			hill.oval(p, Vector3(1.2, 1.3, radius * .121), TEA if i % 3 else Color("#69b534"),
				6, 3, Basis(Vector3.UP, -angle))
	scene.model("TeaTerraces", hill)
	var center := Vector3(52., -4., -78.)
	claim(center, 32.)
	scene.place("TeaTerraces", center)
	# Teahouse beneath a cup-shaped sign, including its lacquered saucer.
	var house := G.new()
	house.column(Vector3.DOWN * .65, 6.12, 8., 7.4, MILK, 10)
	house.band(Vector3.UP * 5.21, 3.24, 10., 5.3, BRICK, 10)
	house.column(Vector3.UP * 8.31, .69, 5.58, 5.67, CITRUS, 10)
	for j in 10:
		var yaw := TAU * (j + .5) / 10.
		var axis := Vector3.BACK.rotated(Vector3.UP, yaw)
		house.box(axis * 7.65 + Vector3.UP * 2.41, Vector3(2.95, 3.7, .28), PINE, Basis(Vector3.UP, yaw))
		house.box(axis * 7.84 + Vector3.UP * 2.41, Vector3(.21, 3.7, .23), CITRUS, Basis(Vector3.UP, yaw))
	var anchor := center + Vector3.UP * 26.
	feature(house, "TeaRoom", anchor)
	var cup := G.new()
	cup.column(Vector3.ZERO, 1.2, 7.6, 8.5, MILK, 14)
	cup.column(Vector3.UP, 7.8, 3.72, 7.34, MILK, 14)
	cup.column(Vector3.UP * 6.8, 1.08, 6.45, 7., PINE, 14)
	cup.column(Vector3.UP * 8.78, .09, 6.94, 6.9, Color("#bf7528"), 14)
	donut(cup, Vector3(6.9, 5.75, 0), 2.43, .85, MILK)
	eyes(cup, Vector3(0, 5.1, 5.37), 2.02, 1.02)
	feature(cup, "TeaSign", anchor + Vector3.UP * 8.89).rotation.y = -.53
	for i in 4:
		var steam := G.new()
		steam.oval(Vector3.ZERO, Vector3(2.74, 3.17, 2.74), MILK, 7, 4)
		moving(steam, "Steam%d" % i, anchor + Vector3.UP * 18., Motion.VENT, 318,
			Vector3(3., 25., -6.), i / 4.)
	var cloud := G.new()
	for i in 19:
		var p := Vector3(rng.randf_range(-98., 93.), rng.randf_range(-4., 4.), rng.randf_range(-31., 34.))
		cloud.oval(p, Vector3(rng.randf_range(8., 20.), 2.3, 5.6), Color("#e8fbef"), 7, 3)
	moving(cloud, "CloudForest", Vector3(-42., 57., -274.), Motion.BOB, 1050, Vector3.RIGHT * 66.)
	for j in range(48, path.count, 37):
		var p := path.at(j, rng.randf_range(27., 64.) * (-1 if j % 2 else 1), -12.)
		var size := rng.randf_range(.4, .84)
		if absf(p.x) > 72. and claim(p, size * 32.):
			scene.place("TeaTerraces", p, size)
	_glider(Vector3(-44., 27., -81.), RED)
	_glider(Vector3(102., 241., -66.), CITRUS)


func _glider(center: Vector3, tone: Color) -> void:
	var kite := G.new()
	for side: int in [-1, 1]:
		var tip := Vector3(10.2 * side, 2., 3.)
		var ridge := Vector3(0, 4.5, -4.)
		var tail := Vector3(0, 2.6, 1.7)
		var join := ridge.lerp(tip, .38)
		kite.sheet(ridge, tail, join, MILK)
		kite.sheet(join, tail, tip, tone)
		kite.beam(tip, Vector3.DOWN * 1.64, .086, .086, INK)
		kite.beam(ridge, Vector3.DOWN * 1.64, .085, .085, INK)
	kite.oval(Vector3.DOWN * 1.52, Vector3(1.24, 1.09, 1.56), MINT)
	eyes(kite, Vector3(0, -1.43, 1.4), .51, .28)
	moving(kite, "Glider", center, Motion.SHUTTLE, 1014, Vector3(16., 2., 4.))


func _flyover() -> void:
	ridge(Color("#2e725f"), Color("#448641"), Color("#a2cd49"), .81)
	var home := G.new()
	home.box(Vector3.UP * 4.2, Vector3(17., 6.7, 8.), BRICK)
	home.box(Vector3.UP * 1.67, Vector3(17.28, .84, 8.4), CITRUS)
	for j in range(-4, 5):
		var p := Vector3(j * 2., 2.5, 4.06)
		home.box(p + Vector3.UP * 2.55, Vector3(1., 2.45, .18), CITRUS)
		home.box(p + Vector3.UP * 2.55, Vector3(.73, 2.1, .26), INK)
		home.box(p + Vector3.DOWN * 1.8, Vector3(.34, 2.37, .28), WOOD)
	# Twin upturned roofs with gold spines and tall horn tips.
	for wing: int in [-1, 1]:
		var spine := PackedVector3Array()
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		for j in range(-5, 6):
			var x := .2 * j
			var z := 5.35 - 1.9 * x*x
			var p := Vector3(4.52 * wing + 5.27 * x, 7.14 + 1.54 * x*x, 0)
			spine.append(p + Vector3.UP * (4.28 + 6.35 * pow(x, 4)))
			left.append(p + Vector3.BACK * z)
			right.append(p + Vector3.FORWARD * z)
			if j > -5:
				for edge: PackedVector3Array in [left, right]:
					home.sheet(edge[-2], edge[-1], spine[-1], INK)
					home.sheet(spine[-1], spine[-2], edge[-2], INK)
		home.tube(spine, .23, CITRUS)
		home.tube(left, .22, CITRUS)
		home.tube(right, .22, CITRUS)
		for end: int in [0, -1]:
			home.sheet(spine[end], left[end], right[end], BRICK)
	scene.model("RumahGadang", home)
	var p := Vector3(-69., 7., -74.)
	claim(p, 44.)
	var terraces := G.new()
	terraces.column(Vector3.DOWN * 36., 36., 45., 36., Color("#277952"), 10)
	terraces.column(Vector3.DOWN * 3., 3., 36.32, 36.2, TEA, 10)
	feature(terraces, "GadangHill", p)
	scene.place("RumahGadang", p, 2.78, .51)
	_cables()


func _cables() -> void:
	# A red suspension span established at the first broken road and again
	# at the high switchbacks. Its trusses leave the shoulders open.
	var tower := G.new()
	var spans := G.new()
	for side: int in [-1, 1]:
		var axis := Vector3.RIGHT * side
		tower.beam(axis * 9.4 + Vector3.DOWN * 12., axis * 8.1 + Vector3.UP * 33., 1.63, 1.9, BRICK)
		tower.beam(axis * 8.12 + Vector3.UP * 32., axis * 8.09 + Vector3.UP * 34., 1.98, 2.1, CITRUS)
		tower.beam(axis * 8.7 + Vector3.UP * 13., Vector3.UP * 17., 1.1, 1.6, RED)
	for height in [17., 28., 32.]:
		tower.box(Vector3.UP * height, Vector3(17.1, 1.14, 1.5), RED)
	for side: int in [-1, 1]:
		var x := side * 8.3
		var rope := PackedVector3Array()
		for k in range(-8, 9):
			var a := Vector3(x, 12. + 20. * (k / 8.)**2, k * 3.9)
			rope.append(a)
			if abs(k) < 8 and k % 2 == 0:
				spans.beam(a, Vector3(x, -2., a.z), .18, .2, CITRUS)
		spans.tube(rope, .39, CITRUS, 7)
		for sign_z: int in [-1, 1]:
			spans.beam(rope[0 if sign_z == -1 else -1], Vector3(x, -1., 59. * sign_z), .53, .53, CITRUS)
	scene.model("Pylons", tower)
	scene.model("Cables", spans)
	for z in [-31.2, 31.2]:
		scene.place("Pylons", Vector3(0, -.5, -61. + z))
	scene.place("Cables", Vector3(0, -.5, -61.))
	for j in [2, 3, 4]:
		var i := path.ramp_starts[j]
		if path.near_crossing(i, 12):
			continue
		var direction := path.forward(i)
		scene.place("Pylons", path.at(i), 1., atan2(-direction.x, -direction.z))


func _rainforest() -> void:
	var tower := G.new()
	tower.column(Vector3.DOWN * 1., 28., 10., 8., Color("#286e5a"), 7)
	tower.column(Vector3.UP * 26., 4., 8.1, 6.8, Color("#82c044"), 7)
	scene.model("Karst", tower)
	scene.model("Crown", canopy(TEA, PINE))
	for i in range(13, path.count, 4):
		var side := 1. if i % 8 == 1 else -1.
		var p := path.at(i, side * rng.randf_range(21., 87.))
		var size := rng.randf_range(.79, 2.15)
		if (absf(p.x) < 88. and absf(p.z) < 88.) or not claim(p, size * 10.):
			continue
		var height := maxf(20., p.y + rng.randf_range(-37., 23.))
		scene.place_scaled("Karst", Vector3(p.x, -27., p.z), Vector3(size, (height + 27.) / 30., size))
		if i % 13 == 0:
			scene.place("RumahGadang", Vector3(p.x, height, p.z), size * .64, .6)
		else:
			for j in 5:
				var offset := Vector3.RIGHT.rotated(Vector3.UP, j * TAU * .2) * (size * 4.)
				scene.place("Crown", Vector3(p.x, height - 1., p.z) + offset, size, float(j))
	scene.thin_on_low([&"Crown"])


func _yungas(terrain: Terrain) -> void:
	# Separate strips of darker strata drop behind a stepped waterfall.
	var center := Vector3(-54., -9., -56.)
	claim(center, 42.)
	var cliff := G.new()
	for j in range(-2, 3):
		var p := Vector3(j * 9.5, -22., 0)
		var h := 3.17 + cos(float(j)) * .49
		for k in 12:
			var layer := Color("#716051") if k % 3 == 0 else Color("#655950")
			if k == 11:
				layer = Color("#7ebd41")
			var radius := 15. - k * .47
			cliff.column(p, 2.1 * h, radius + .52, radius, layer, 8)
			p.y += 2.08 * h
	for side: int in [-1, 1]:
		_ledge(cliff, Vector3(16. * side, -6., 13.), 48., 8.3)
		_ledge(cliff, Vector3(26. * side, -9., 6.), 57., 7.4)
	_ledge(cliff, Vector3(0, -23., 15.), 24., 23.)
	var pool := G.new()
	for j in 8:
		var x := (j - 3.5) * 1.26
		var spray := Color("#b6fff7") if j % 3 == 0 else Color("#48d7cf")
		pool.beam(Vector3(x, 69., 7.), Vector3(x, 1., 19.6), 1.5, 4.2, spray)
	pool.column(Vector3(0, 1., 18.), 1., 13., 14., Color("#55ccd4"), 12)
	for j in 22:
		var pos := Vector3(rng.randf_range(-9., 9.), 2.6, rng.randf_range(14., 24.))
		pool.oval(pos, Vector3(2., rng.randf_range(1., 2.3), 2.), MILK, 6, 3)
	feature(cliff, "FallingMesa", center).rotation.y = .71
	feature(pool, "Cascade", center).rotation.y = .71
	for j in 5:
		var foam := G.new()
		for i in 4:
			foam.box(Vector3(i * 2.49 - 3.7, 2.7 * sin(j + i), 0.), Vector3(.82, 4., .47), Color.WHITE)
		var base := center + Vector3(0, 69., 10.).rotated(Vector3.UP, .71)
		var vector := Vector3(0, -66., 13.).rotated(Vector3.UP, .71)
		moving(foam, "Falls%d" % j, base, Motion.VENT, 113, vector, j * .2).rotation.y = .71
	_raptor(Vector3(12., 47., -115.), 683)
	_raptor(Vector3(-224., 217., -56.), 1056)
	var hut := G.new()
	hut.column(Vector3.DOWN * 12., 12., 5., 3.52, Color("#556243"), 7)
	hut.box(Vector3.UP * 2., Vector3(5., 5., 4.), Color("#dd8651"))
	hut.box(Vector3(.6, 1.4, 2.1), Vector3(1.6, 3.2, .35), BRICK)
	for side: int in [-1, 1]:
		hut.box(Vector3(1.5 * side, 4.99, 0), Vector3(3.7, .49, 5.4), BRICK, Basis(Vector3.BACK, -.45 * side))
		hut.beam(Vector3(2 * side, 0., 1.7), Vector3(2 * side, -13., 1.7), .47, .47, WOOD)
	scene.model("Hut", hut)
	for p in terrain.outer:
		if p.y > 8. and absf(p.x) > 58. and rng.randf() < .18 and claim(p, 7.7):
			scene.place("Hut", p, 1.43, -.72)


func _raptor(p: Vector3, period: int) -> void:
	var bird := G.new()
	bird.oval(Vector3.ZERO, Vector3(.93, 1., 2.41), INK)
	bird.oval(Vector3(0, .4, 1.68), Vector3(1.1, 1.04, .86), MILK)
	bird.oval(Vector3(0, .9, 2.5), Vector3(.8, .77, .84), BRICK)
	bird.oval(Vector3(0, .7, 3.27), Vector3(.43, .37, .71), CITRUS)
	for side: int in [-1, 1]:
		bird.beam(Vector3(.5 * side, 0, 0), Vector3(5.8 * side, 1.4, -.4), 3.4, .65, INK)
		bird.beam(Vector3(5.8 * side, 1.4, -.4), Vector3(10.4 * side, 2.2, .1), 3.24, .53, MILK)
		for i in 5:
			var wing := Vector3(9.4 * side, 2., i * .58 - 1.16)
			bird.beam(wing, wing + Vector3((3.5 - .1 * i) * side, 1.37, .23 * (i - 2)), .68, .39, INK)
	moving(bird, "Condor", p, Motion.SHUTTLE, period, Vector3(19., 7., 5.))
