extends RefCounted
## Snow-covered fishing huts, a working pier and a striped beacon.
const Scenery := preload("res://client/world/scenery.gd")
const Geometry := preload("res://client/world/geometry.gd")
const Terrain := preload("res://client/world/terrain.gd")
const WHITE := Color("#e4fcff")
const NAVY := Color("#252044")
const RED := Color("#f6474c")
const LAMP := Color("#ffdb72")
const WOOD := Color("#834f54")


func build(scene: Scenery, terrain: Terrain) -> void:
	_models(scene)
	_harbor(scene)
	var rng := scene.random
	var cottages: Array[StringName] = [&"RustCabin", &"GoldCabin", &"BlueCabin"]
	for point in terrain.bank:
		var size := rng.randf_range(.6, 1.35)
		if rng.randf() < .54:
			scene.place(&"Spruce", point, size, rng.randf_range(-PI, PI))
		elif rng.randf() < .56:
			scene.place(&"Drifts", point, size, point.z)
	for point in terrain.outer:
		if point.z < -191.:
			continue
		if rng.randf() < .19 and scene.path.fits(point, 7.):
			scene.place(cottages[rng.randi_range(0, 2)], point, rng.randf_range(.75, 1.12), .47 + sin(point.x))
		elif rng.randf() < .33:
			scene.place(&"Spruce", point, rng.randf_range(1.1, 2.25), point.z)
	for cottage in cottages:
		scene.clear_around([&"Spruce", &"Drifts"], cottage, 5.6)
	scene.thin_on_low([&"Spruce", &"Drifts"])


func _models(scene: Scenery) -> void:
	var fir := Geometry.new()
	fir.column(Vector3.DOWN * 2.4, 6.8, .56, .21, WOOD, 6)
	for i in 4:
		var origin := Vector3.UP * (1.35 + i * 1.82)
		var radius := 3.3 - i * .57
		fir.column(origin, 4., radius, 0., Color("#14546a"), 7)
		fir.column(origin + Vector3.UP * .61, 3.75, radius * .9, .04, WHITE, 7)
	scene.model(&"Spruce", fir)
	var mound := Geometry.new()
	mound.column(Vector3.DOWN * 1.8, 3., 3.6, 2.8, Color("#7d9bc6"), 6)
	mound.column(Vector3.UP * .86, .98, 3.1, 1.7, WHITE, 6)
	scene.model(&"Drifts", mound)
	_cabin(scene, &"RustCabin", RED)
	_cabin(scene, &"GoldCabin", Color("#ffad34"))
	_cabin(scene, &"BlueCabin", Color("#1f9ac1"))
	var boat := Geometry.new()
	boat.column(Vector3.DOWN * .42, 1.42, 1.43, 1.91, RED, 8, Vector3.ZERO, Vector3(1,1,2.6))
	boat.column(Vector3.UP, .34, 1.94, 2., WHITE, 8, Vector3.ZERO, Vector3(1,1,2.6))
	boat.box(Vector3(0, 2., .83), Vector3(2.86, 1.38, 3.31), WHITE)
	boat.box(Vector3(0, 2.5, .83), Vector3(2.92, .74, 3.4), NAVY)
	boat.box(Vector3(0, 3., .83), Vector3(3.28, .37, 3.79), RED)
	boat.box(Vector3(0, 3.65, 2.4), Vector3(.21, 4.2, .21), NAVY)
	boat.box(Vector3(.8, 5.27, 2.4), Vector3(1.65, .86, .06), LAMP)
	for side in [-1, 1]:
		boat.box(Vector3(1.68 * side, 1.59, 1.), Vector3(.34, .65, .85), NAVY)
	scene.model(&"Trawlers", boat)


func _cabin(scene: Scenery, key: StringName, color: Color) -> void:
	var wall := Geometry.new()
	wall.box(Vector3(0, -3.9, 0), Vector3(7.6, 8., 7.6), WOOD)
	wall.box(Vector3(0, 2.2, 0), Vector3(8., 4.4, 8.), color)
	for side: int in [-1, 1]:
		var roof := Basis(Vector3.BACK, -.58 * side)
		wall.box(Vector3(2.19 * side, 5.67, 0), Vector3(5.63, .53, 9.64), NAVY, roof)
		wall.box(Vector3(2.19 * side, 6.01, 0), Vector3(5.5, .57, 9.47), WHITE, roof)
		wall.box(Vector3(3.96 * side, 2.21, 0), Vector3(.38, 4.41, 8.19), WHITE)
		var tip := Vector3(0, 7.21, side * 4.)
		wall.sheet(tip, tip + Vector3(4., -2.95, 0), tip + Vector3(-4., -2.95, 0), color)
		wall.box(Vector3(0, 1.61, side * 4.), Vector3(1.53, 3.27, .32), NAVY)
		for x in [-2.43, 2.43]:
			var p := Vector3(x, 2.21, side * 4.02)
			wall.box(p, Vector3(1.82, 2.1, .22), WHITE)
			wall.box(p, Vector3(1.49, 1.72, .29), LAMP)
			wall.box(p, Vector3(.13, 1.8, .36), WOOD)
			wall.box(p, Vector3(1.5, .12, .36), WOOD)
	wall.box(Vector3(2.5, 6.45, -2.1), Vector3(1.22, 3.25, 1.18), WOOD)
	wall.box(Vector3(2.5, 8.16, -2.1), Vector3(1.47, .4, 1.45), WHITE)
	scene.model(key, wall)


func _harbor(scene: Scenery) -> void:
	var base := Vector3(12., Terrain.WATER_Y, -262.)
	var harbor := Geometry.new()
	var windows := Geometry.new()
	harbor.column(base + Vector3.DOWN * 3., 5.6, 21., 13., Color("#596798"), 9)
	harbor.column(base + Vector3.UP * 2., 1.9, 14., 11., WHITE, 9)
	for n in 5:
		harbor.column(base + Vector3.UP * (3. + 7.9 * n), 8., 8. - .76 * n, 7.24 - .76 * n, RED if n % 2 else WHITE, 12)
	harbor.column(base + Vector3.UP * 42.5, 1.9, 6.2, 6.4, NAVY, 12)
	windows.column(base + Vector3.UP * 44.4, 5.1, 4.1, 4.1, LAMP, 12)
	harbor.column(base + Vector3.UP * 49.5, 5.3, 6.4, .85, RED, 12)
	harbor.column(base + Vector3.UP * 54., 4.2, .34, .34, NAVY, 6)
	for j in 10:
		var angle := j * TAU / 10
		harbor.column(base + Vector3(sin(angle) * 4.16, 44., cos(angle) * 4.16), 5.7, .23, .23, NAVY, 5)
	for side in [-1, 1]:
		var dock := base + Vector3(side * 51., 1.88, 0.)
		harbor.box(dock, Vector3(96., 1.73, 12.), WOOD)
		for i in 7:
			var p := dock + Vector3((i - 3) * 12.3, 0., 0.)
			var key: StringName = [&"RustCabin", &"GoldCabin", &"BlueCabin"][i % 3]
			scene.place(key, p + Vector3.UP * .85, 1.17)
			for x in [-4., 4.]:
				harbor.column(p + Vector3(x, -3., 5.94), 5., .41, .41, NAVY, 6)
			if i % 2:
				harbor.box(p + Vector3(0., -.84, 14.), Vector3(2., .86, 23.), WOOD)
				scene.place(&"Trawlers", p + Vector3(6., -1.88, 17.), 1.35, -.15 * side)
	for i in range(12):
		var p := Vector3(-156. + i * 30., Terrain.WATER_Y, -224. + 4. * sin(i))
		if scene.path.fits(p, 8.):
			scene.place(&"Trawlers", p, 1.38, 1.23)
			harbor.column(p + Vector3(5., -.78, -7.), 1.2, 6., 4., WHITE, 7)
	harbor.attach(scene.root, "Nordhavn")
	windows.attach(scene.root, "Beacon", false, true)
