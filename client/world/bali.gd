extends RefCounted
## Basalt sea temples, split entrance gates, a strip of sand and outriggers.
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const INK := Color("#392d40")
const ROCK := Color("#644354")
const BRICK := Color("#c15135")
const ROOF := Color("#332641")
const GOLD := Color("#ffa823")
const WHITE := Color("#fff4c9")
const LIME := Color("#97d643")
const TEAL := Color("#19968b")
const RED := Color("#f04a3f")


func build(scene: Scenery, terrain: Terrain) -> void:
	scene.model(&"CoconutTrees", _palms())
	scene.model(&"Meru", _shrine(7))
	scene.model(&"Pavilions", _shrine(3))
	_groups(scene)
	_beach(scene)
	_paddies(scene, terrain)
	_gates(scene)
	scene.thin_on_low([&"CoconutTrees"])


func _palms() -> Geometry:
	var tree := Geometry.new()
	var top := Vector3(1.8, 8., .14)
	var wood := Color("#885238")
	tree.band(Vector3.DOWN * 2., 6., .62, .38, wood, 6, Vector3(1.63, 0., .24))
	tree.band(Vector3(1.63, 4., .24), 4., .38, .31, wood.lightened(.1), 6, Vector3(.17, 0., -.1))
	for i in 10:
		var axis := Vector3.BACK.rotated(Vector3.UP, i * TAU / 10.)
		var wing := Vector3.UP.cross(axis)
		var tip := top + axis * (4.47 + i % 2 * .47) + Vector3.UP * (1.34 if i % 2 else -2.26)
		var apex := top + axis * 2.61 + Vector3.UP * (2.36 if i % 2 else .81)
		var leaf := LIME if i % 2 else Color("#35b968")
		for sign_value: int in [-1, 1]:
			var p := apex + wing * sign_value * 1.04 + Vector3.DOWN * .72
			var color := leaf if sign_value > 0 else leaf.darkened(.18)
			tree.sheet(top, p, apex, color)
			tree.sheet(p, tip, apex, color)
	return tree


func _shrine(levels: int) -> Geometry:
	var house := Geometry.new()
	house.box(Vector3.DOWN * 2.5, Vector3(9., 7.8, 9.), ROCK)
	house.box(Vector3.UP * 1.4, Vector3(9.6, .48, 9.6), INK)
	house.box(Vector3.UP * 3.45, Vector3(6.54, 3.9, 6.54), BRICK)
	for side: int in [-1, 1]:
		house.box(Vector3(0., 3.13, side * 3.31), Vector3(2.7, 3.45, .24), GOLD)
		house.box(Vector3(0., 3.13, side * 3.44), Vector3(1.88, 3.45, .24), INK)
		for corner: int in [-1, 1]:
			house.box(Vector3(3.24 * side, 3.4, 3.24 * corner), Vector3(.42, 3.9, .42), GOLD)
	for level in levels:
		var y := 5. + 2.68 * level
		var width := 7.31 - .68 * level
		var center := Vector3.UP * y
		house.box(center + Vector3.UP * 2.2, Vector3(width * .62, 1.46, width * .62), BRICK)
		house.box(center, Vector3(width * 1.62, .32, width * 1.62), INK)
		var crown := center + Vector3.UP * 2.37
		for i in 4:
			var a := Vector3(1., 0., 1.).rotated(Vector3.UP, -i * PI * .5) * width
			var b := a.rotated(Vector3.UP, -PI * .5)
			house.quad(center + a * .81, center + b * .81, crown + b * .34, crown + a * .34, ROOF)
	var finial := Vector3.UP * (5. + levels * 2.68)
	house.column(finial - Vector3.UP * .2, 2.81, 2.18, .13, INK, 4)
	house.column(finial + Vector3.UP * 1.84, 1.02, .48, .16, GOLD)
	return house


func _groups(scene: Scenery) -> void:
	var outcrop := Geometry.new()
	for slot: Vector3 in [Vector3(-56., -70., 1.), Vector3(-111., 102., 1.46), Vector3(125., 235., 1.17)]:
		var p := Vector3(slot.x, Terrain.WATER_Y - .49, slot.y)
		var scale := slot.z
		outcrop.column(p, 1., 29. * scale, 28. * scale, Color("#a9fff4"), 13)
		outcrop.column(p, 4., 26. * scale, 23.8 * scale, ROCK, 11)
		outcrop.column(p + Vector3.UP * 4., 9.8, 21.8 * scale, 24.1 * scale, INK, 11)
		outcrop.column(p + Vector3.UP * 13.65, 1.1, 24.1 * scale, 23.4 * scale, LIME, 11)
		p.y += 14.7
		scene.place(&"Meru", p + Vector3(-4., 0., -3.) * scale, 1.18 * scale, PI * .25)
		scene.place(&"Pavilions", p + Vector3(9., 0., 8.) * scale, .91 * scale, PI * .25)
		for i in 6:
			var axis := Vector3.BACK.rotated(Vector3.UP, (i + .42) * TAU / 6.)
			scene.place(&"CoconutTrees", p + axis * 19. * scale, 1.14 * scale, -.49 * i)
			outcrop.column(p + axis * 24. * scale + Vector3.DOWN * 14.84, 5.8, 3.76 * scale, 2.4 * scale, ROCK, 7)
	outcrop.attach(scene.root, "SeaTempleRocks")


func _beach(scene: Scenery) -> void:
	var shore := Geometry.new()
	# The first straight looks across the beach to a temple on its own islet.
	var p := Vector3(-15., Terrain.WATER_Y - 1., -32.)
	shore.column(p, 1.91, 7., 6.52, Color("#aeffec"), 14, Vector3.ZERO, Vector3(1., 1., 7.6))
	shore.column(p + Vector3.UP * 1.49, 2.34, 6.39, 5.86, Color("#ffd091"), 14, Vector3.ZERO, Vector3(1., 1., 7.6))
	shore.attach(scene.root, "WhiteSand", false)
	for tint: Color in [RED, TEAL]:
		var parasol := Geometry.new()
		parasol.column(Vector3.DOWN, 4.46, .082, .082, WHITE, 6)
		for i in 12:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 12.)
			var edge := Vector3.UP * 2.43
			parasol.sheet(Vector3.UP * 3.76, edge + a * 2.58, edge + b * 2.58, tint if i % 2 else WHITE)
		parasol.box(Vector3(-1.3, .1, .1), Vector3(1.26, .24, 3.26), tint)
		scene.model(&"CoralShade" if tint == RED else &"SeaShade", parasol, true)
	for j in range(-5, 6):
		var q := p + Vector3(0., 3.82, j * 7.1)
		if j % 3:
			scene.place(&"CoralShade" if j % 2 else &"SeaShade", q, 1., j * 1.3)
		else:
			scene.place(&"CoconutTrees", q, 1.16, PI * .82)
	var hull := Geometry.new()
	hull.column(Vector3.DOWN * .39, 1.24, .64, 1., GOLD, 8, Vector3.ZERO, Vector3(1., 1., 5.7))
	hull.column(Vector3.UP * .72, .39, .99, 1.07, WHITE, 8, Vector3.ZERO, Vector3(1., 1., 5.7))
	hull.column(Vector3.UP, 9.2, .12, .095, INK, 5)
	for side: int in [-1, 1]:
		hull.beam(Vector3(-3.9, .9, side * 1.86), Vector3(3.9, .9, side * 1.86), .26, .26, WHITE)
		hull.box(Vector3(3.7 * side, .46, 0.), Vector3(.43, .81, 7.98), TEAL)
	hull.sheet(Vector3.UP * 10., Vector3(0., 1.6, -3.53), Vector3(0., 1.3, 4.9), RED)
	scene.model(&"Outriggers", hull)
	for q: Vector2 in [Vector2(-62., -17.), Vector2(-107., -114.), Vector2(-110., -36.), Vector2(-40., 175.), Vector2(44., 228.)]:
		scene.place(&"Outriggers", Vector3(q.x, Terrain.WATER_Y, q.y), 1.41, -.88)


func _paddies(scene: Scenery, land: Terrain) -> void:
	var terrace := Geometry.new()
	terrace.column(Vector3.DOWN * 66., 54., 43., 45., ROCK, 10)
	for i in 5:
		var radius := 46. - 6.2 * i
		terrace.column(Vector3.UP * (i * 6. - 12.), 5., radius, radius, Color("#8b693e"), 10)
		terrace.column(Vector3.UP * (i * 6. - 7.), 1.1, radius, radius, LIME if i % 2 else Color("#55b648"), 10)
	scene.model(&"RiceTerraces", terrace)
	for p: Vector3 in [Vector3(16., 32., -233.), Vector3(293., 18., 57.), Vector3(172., 42., -218.)]:
		if scene.path.fits(p, 47.):
			scene.place(&"RiceTerraces", p)
			scene.place(&"Pavilions", p + Vector3.UP * 18., 1.34, 2.51)
	var rng := scene.random
	for point: Vector3 in land.bank:
		if point.x > 0. and rng.randf() < .58:
			var space := scene.path.clearance(point, scene.path.nearest(point)) - 2.75
			var size := minf(rng.randf_range(.78, 1.31), space / 6.8)
			scene.place(&"CoconutTrees", point, size, rng.randf() * TAU)
	for point: Vector3 in land.outer:
		if point.x > -1. and rng.randf() < .55:
			scene.place(&"CoconutTrees", point, rng.randf_range(1.1, 1.81), rng.randf() * TAU)
	scene.clear_around([&"CoconutTrees"], &"RiceTerraces", 42.)


func _gates(scene: Scenery) -> void:
	# The straight inner cuts are paired across the track. Their stepped
	# outer silhouettes rise to a point on both sides of the open passage.
	var gate := Geometry.new()
	for side: int in [-1, 1]:
		var base := Vector3(7.72 * side, 0., 0.)
		gate.box(base + Vector3(3.8 * side, -6.5, 0.), Vector3(7.6, 15., 6.3), ROCK)
		for i in 8:
			var width := 7.3 - i * .82
			var p := base + Vector3(side * width * .5, 2. + i * 1.93, 0.)
			gate.box(p, Vector3(width, 2.16, width * .59), BRICK if i < 4 else ROCK)
			gate.box(p + Vector3.UP * .91, Vector3(width + .61, .37, width * .62 + .55), INK)
			gate.box(p + Vector3(0., -.14, width * .31), Vector3(width * .59, .48, .28), GOLD)
		gate.column(base + Vector3(.74 * side, 16.5, 0.), 2.35, .86, .29, ROCK, 6)
	scene.model(&"SplitGates", gate)
	for i: int in [8, 41, 119, 298, 502, 633, 731]:
		var back := -scene.path.forward(i)
		if scene.path.fits(scene.path.at(i, -11.8), 4.) and scene.path.fits(scene.path.at(i, 11.8), 4.):
			scene.place(&"SplitGates", scene.path.at(i), 1., atan2(back.x, back.z))
