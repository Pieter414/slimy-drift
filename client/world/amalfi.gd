extends "res://client/world/riviera.gd"
## From the lighthouse to a high stone aqueduct and a town built in steps
## down to the water. Sailboats mark the coves below the last switchbacks.
const CHURCH := Vector3(86., 30., 183.)
const ROCK := Color("#b67e6e")
const STONE := Color("#efb474")


func build(scene: Scenery, terrain: Terrain) -> void:
	town(scene, terrain, CHURCH)
	_town_steps(scene)
	_church(scene)
	_aqueduct(scene)
	_sea(scene)
	_orchards(scene, terrain)


func _town_steps(scene: Scenery) -> void:
	var village := Geometry.new()
	var rng := scene.random
	# Five rows with convex ends curving back to the cliff. Each row
	# sits on a different stone terrace, independent of the terrain LOD.
	for row in 5:
		for k in range(-10 + row, 11 - row):
			var x := 65. + 12.5 * k + 3.5 * (row % 2)
			var z := 174. + 11.5 * row - absf(k) * 2.32
			var y := 37. - row * 9.7 + rng.randf_range(-1., 1.1)
			var p := Vector3(x, y, z)
			if not scene.path.fits(p, 9.) or (absf(x - CHURCH.x) < 25. and z < 203.):
				continue
			var h := y - Terrain.WATER_Y + 2.
			village.box(p + Vector3.DOWN * h * .5, Vector3(13., h, 14.34), ROCK)
			village.box(p, Vector3(13.14, .58, 14.42), CREAM)
			if absi(k) == 10 - row:
				# At the ends the retaining walls vanish into the headland.
				var base := p + Vector3(7. * signi(k), -h, 0.)
				village.column(base, h * .91, 19., 7., STONE, 7)
				village.column(base + Vector3.UP * h * .91, 2., 7., 5.85, JADE, 7)
				scene.place(&"Cypresses", base + Vector3.UP * (h * .91 + 1.85), .92)
			if k % 5 == 0:
				scene.place(&"Cypresses", p + Vector3.RIGHT * 2., 1.16)
				scene.place(&"Cypresses", p + Vector3.LEFT * 2., .89)
				continue
			var index := rng.randi_range(0, INNS.size() - 1)
			scene.place(INNS[index], p, rng.randf_range(.91, 1.13), sin(k * 5.8) * .08)
	var pier := Vector3(65., Terrain.WATER_Y, 228.)
	village.column(pier, 1.38, 92., 90., Color("#76fff1"), 20, Vector3.ZERO, Vector3(1., 1., .26))
	village.column(pier, 3.11, 86., 80., Color("#efc076"), 20, Vector3.ZERO, Vector3(1., 1., .23))
	for k in 16:
		var spot := pier + Vector3((k - 7.5) * 7.3, 3.01, 6.6 * sin(k * .22))
		village.column(spot, 2.84, .12, .12, WHITE, 5)
		var shade := CORAL if k % 2 == 0 else BLUE
		village.column(spot + Vector3.UP * 2.43, 1.06, 2.94, .14, shade, 10)
		village.box(spot + Vector3(1.67, .26, 1.), Vector3(1.19, .36, 3.98), WHITE)
	village.attach(scene.root, "SteppedPromenade")


func _church(scene: Scenery) -> void:
	var church := Geometry.new()
	church.box(Vector3.DOWN * 22., Vector3(38., 44., 35.), ROCK)
	church.box(Vector3.ZERO, Vector3(39., 1.2, 36.), WHITE)
	for i in 9:
		var y := -1.8 - i * 3.21
		church.box(Vector3(0., y, 18. + i * 1.36), Vector3(16.12, 3.65, 3.), CREAM)
	for side: int in [-1, 1]:
		for level in 4:
			church.box(Vector3(13.7 * side, -6.1 - level * 7.6, 17.62), Vector3(10.42, .78, .92), WHITE)
			for offset in 3:
				var point := Vector3(side * (10.2 + 3.48 * offset), -3.7 - level * 7.6, 17.55)
				church.panel(point, Vector3.RIGHT, Vector3.UP * 1.85, NAVY)
	church.box(Vector3.UP * 7.2, Vector3(21., 14., 24.), WHITE)
	for side: int in [-1, 1]:
		church.box(Vector3(7.54 * side, 14.25, 0.), Vector3(6.54, .9, 24.75), GOLD)
		church.box(Vector3(7.54 * side, 9.12, 12.17), Vector3(3., 7., .48), TILES)
		church.column(Vector3(14. * side, 0., 12.), 1.94, 1.14, .93, CREAM, 6)
	church.box(Vector3(0., 10., 12.), Vector3(10.54, 20., 1.5), CREAM)
	church.box(Vector3(0., 4., 12.86), Vector3(4.8, 8., .76), NAVY)
	church.box(Vector3(0., 9., 12.86), Vector3(10.76, .76, 1.47), WHITE)
	church.tri(Vector3(-6., 19., 12.86), Vector3(0., 23., 12.86), Vector3(6., 19., 12.86), GOLD)
	for n in 12:
		var inner := Vector3(sin(n * TAU / 12.), cos(n * TAU / 12.), 0.)
		var outer := inner.rotated(Vector3.BACK, -TAU / 12.)
		var p := Vector3(0., 14., 12.91)
		church.tri(p, p + 2.93 * inner, p + 2.93 * outer, TILES if n % 2 else BLUE)
	church.column(Vector3.UP * 14., 6.31, 8.91, 8.91, CREAM, 12)
	church.column(Vector3.UP * 20., .82, 9.42, 9.42, WHITE, 12)
	spire(church, Vector3.UP * 20.72, 9.42, Color("#0c94c1"))
	var campanile := Vector3(14., 0., 5.)
	church.box(campanile + Vector3.UP * 13., Vector3(6., 26., 6.), CORAL)
	for y: float in [9., 16., 24., 26.]:
		church.box(campanile + Vector3.UP * y, Vector3(6.78, .84, 6.78), WHITE)
	for n in 4:
		var axis := Vector3.BACK.rotated(Vector3.UP, n * PI * .5)
		church.panel(campanile + axis * 3.02 + Vector3.UP * 20., Vector3.UP.cross(axis) * 1.5, Vector3.UP * 2.28, NAVY)
	church.column(campanile + Vector3.UP * 26., 8.31, 4.45, .16, TILES, 4)
	var node := church.attach(scene.root, "Chiesa")
	node.position = CHURCH


func _aqueduct(scene: Scenery) -> void:
	# Supporting arches stop at either side of the 95-metre-high jump.
	var path := scene.path
	var arches := Geometry.new()
	var jump := 1 if path.reverse else 2
	var lip := path.ramps[jump]
	var bank := path.landings[jump]
	var exit := [bank, bank + 5, bank + 11] if path.reverse else [bank, bank + 8, bank + 17]
	for run: Array in [[lip - 15, lip - 7, lip], exit]:
		var previous := Vector3.ZERO
		for i: int in run:
			var p := path.at(i, 0., -3.)
			var back := -path.forward(i)
			var base := Basis(Vector3.UP, atan2(back.x, back.z))
			arches.box(p + Vector3.DOWN * 52., Vector3(11.2, 106., 4.28), ROCK, base)
			for k in 4:
				arches.box(p + Vector3.DOWN * (5. + k * 23.), Vector3(11.85, 1.5, 4.88), STONE, base)
			if i != run[0]:
				arches.beam(previous, p, 12., 4., STONE)
				for j in 4:
					var start := previous + Vector3.DOWN * (18. + j * 23.)
					var end := p + Vector3.DOWN * (18. + j * 23.)
					var last := start
					for n in range(1, 9):
						var t := n * PI / 8.
						var point := start.lerp(end, .5 - .5 * cos(t)) + Vector3.UP * (sin(t) * 11.7)
						arches.beam(last, point, 10.67, 3.36, STONE)
						last = point
					arches.beam(start + Vector3.UP * 14., end + Vector3.UP * 14., 11.2, 3.8, ROCK)
			previous = p
	arches.attach(scene.root, "Aqueduct")


func _sea(scene: Scenery) -> void:
	boats(scene, false)
	var rng := scene.random
	for i in 15:
		var angle := (i - 2.) * PI / 24.
		var p := Vector3(-159. * cos(angle), Terrain.WATER_Y, 284. * sin(angle))
		scene.place(&"Moorings", p, rng.randf_range(.57, 1.07), -angle - .52)
	for i in range(-1, 3):
		scene.place(&"Moorings", Vector3(62. + i * 41., Terrain.WATER_Y, 267. + i % 2 * 12.), .55, .89)
	var beacon := Geometry.new()
	beacon.column(Vector3.DOWN, 1.86, 29., 27., Color("#78fff5"), 12)
	beacon.column(Vector3.DOWN, 10., 25., 18., STONE, 12)
	beacon.column(Vector3.UP * 9., 3.3, 18., 16., Color("#95b642"), 12)
	for k in 5:
		beacon.column(Vector3.UP * (12. + 5.1 * k), 5.12, 4.94 - k * .41, 4.54 - k * .41, WHITE if k % 2 == 0 else RED)
	beacon.column(Vector3.UP * 37.5, 1.41, 4.46, 4.46, NAVY, 12)
	beacon.column(Vector3.UP * 38.89, 3.58, 2.64, 2.64, GOLD, 8)
	beacon.column(Vector3.UP * 42.46, 3.46, 4.1, 0., RED, 8)
	var origin := Vector3(-57., Terrain.WATER_Y, -87.)
	var node := beacon.attach(scene.root, "Lighthouse")
	node.position = origin
	scene.place(&"Cypresses", origin + Vector3(8., 12., 7.), 1.4)
	scene.place(&"Pearl", origin + Vector3(-10., 12., 3.), .81)
	for p: Vector3 in [Vector3(-82., -8., 25.), Vector3(-139., -8., -181.), Vector3(215., -8., 244.)]:
		var stack := Geometry.new()
		stack.column(p, 39., 18., 7., ROCK, 8, Vector3(4., 0., 1.5))
		stack.column(p + Vector3(4., 39., 1.5), 4., 7.2, 3.8, JADE, 8)
		stack.column(p + Vector3(-22., 0., 3.), 25., 11., 4., STONE, 7)
		stack.attach(scene.root, "SeaStack")


func _orchards(scene: Scenery, land: Terrain) -> void:
	var tree := District.tree(Color("#6ab634"))
	for i in 9:
		var axis := Vector3.BACK.rotated(Vector3.UP, i * TAU / 9.)
		var p := Vector3.UP * (5.5 + sin(i * 3.1 + .9) * .77) + axis * 2.83
		tree.box(p, Vector3(.98, .98, .98), GOLD)
	scene.model(&"LemonTrees", tree)
	for p: Vector3 in land.bank:
		if p.x > 5. and scene.random.randf() < .41:
			scene.place(&"LemonTrees", p, scene.random.randf_range(.88, 1.52), scene.random.randf() * TAU)
	scene.clear_around([&"LemonTrees"], &"Cypresses", 4.)
	scene.thin_on_low([&"LemonTrees"])
