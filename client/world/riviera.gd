extends RefCounted
## The two coastal courses share a palette of stucco, tile and cypress.
## Monaco climbs in apartment blocks and Amalfi in stepped fishing villages.
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const District := preload("res://client/world/district.gd")
const WHITE := Color("#fff6dd")
const CREAM := Color("#ffdaa4")
const CORAL := Color("#fa8764")
const GOLD := Color("#ffb934")
const JADE := Color("#286557")
const BLUE := Color("#227eaa")
const TILES := Color("#146e84")
const NAVY := Color("#22375e")
const RED := Color("#e52141")
const INNS: Array[StringName] = [&"Apricot", &"Pearl", &"Coral", &"Honey"]


func town(scene: Scenery, land: Terrain, landmark: Vector3) -> void:
	var city := scene.path.id == "monaco"
	var rng := scene.random
	var stems := Geometry.new()
	stems.band(Vector3.DOWN * 2., 6., .36, .24, Color("#74403a"), 5)
	stems.band(Vector3.UP * 1.63, 2.1, .56, 1.74, JADE.darkened(.19), 6)
	stems.column(Vector3.UP * 3.73, 8.17, 1.74, .21, JADE, 6)
	scene.model(&"Cypresses", stems)
	for i in INNS.size():
		var paint: Color = [CREAM, WHITE, CORAL, GOLD][i]
		var stories := 5 + i if city else 2 + (i % 2)
		var shutters: Color = [JADE, BLUE, WHITE, TILES][i]
		scene.model(INNS[i], District.inn(paint, shutters, stories))
	for p: Vector3 in land.bank:
		if p.x > 10. and p.distance_to(landmark) > 25. and rng.randf() < .46:
			scene.place(&"Cypresses", p, rng.randf_range(.84, 1.43))
	# Keep long views of the sea from the hairpins. Only the landward
	# flanks carry buildings. Stop well before the steep distant backdrop.
	for p: Vector3 in land.outer:
		if p.x < 18. or p.z > (190. if city else 134.):
			continue
		if city and (p.distance_to(landmark) < 55. or (p.x < 40. and p.z > -131.)):
			continue
		if not city and (p.distance_to(landmark) < 27. or p.x < 72.):
			continue
		var distance := scene.path.clearance(p, scene.path.nearest(p))
		if distance > 92. or rng.randf() > (.44 if city else .25):
			continue
		var index := rng.randi_range(0, INNS.size() - 1)
		var size := rng.randf_range(.78, 1.25)
		scene.place(INNS[index], p - Vector3.UP * 1.5, size, rng.randf_range(-.31, .31))
	scene.thin_on_low([&"Cypresses"])


func spire(shape: Geometry, base: Vector3, size: float, color: Color) -> void:
	# A ribbed cupola with a lantern and gold finial.
	var previous := 1.
	var y := 0.
	for layer in 5:
		var angle := (layer + 1) * PI / 10.
		var radius := maxf(.13, cos(angle))
		shape.band(base + Vector3.UP * y * size, (sin(angle) - y) * size,
			previous * size, radius * size, color, 12)
		for i in 6:
			var axis := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6.)
			var a := base + (axis * previous + Vector3.UP * y) * size
			var b := base + (axis * radius + Vector3.UP * sin(angle)) * size
			shape.beam(a, b, .052 * size, .052 * size, GOLD)
		previous = radius
		y = sin(angle)
	shape.column(base + Vector3.UP * size, size * .36, size * .17, size * .13, WHITE, 8)
	shape.column(base + Vector3.UP * size * 1.36, size * .48, size * .14, .02, GOLD, 8)


func boats(scene: Scenery, yacht: bool) -> void:
	var hull := Geometry.new()
	var shade := Color("#cfddef") if yacht else BLUE
	var trim := NAVY if yacht else CREAM
	var span := Vector3(1., 1., 3.65)
	hull.column(Vector3.DOWN * .53, 2.77, 2.62, 4.47, shade, 12, Vector3.ZERO, span)
	hull.column(Vector3.UP * 2.18, .54, 4.42, 4.54, trim, 12, Vector3.ZERO, span)
	hull.column(Vector3.UP * 2.71, .61, 4.56, 4.61, WHITE, 12, Vector3.ZERO, span)
	hull.box(Vector3(0., 3.9, .7), Vector3(6.76, 2.13, 14.76), shade)
	hull.box(Vector3(0., 4.68, .7), Vector3(6.91, 1.22, 14.91), NAVY)
	hull.box(Vector3(0., 5.56, .7), Vector3(7.34, .46, 16.42), WHITE)
	if yacht:
		hull.box(Vector3(0., 6.06, 1.), Vector3(5.7, 1.41, 10.54), WHITE)
		hull.box(Vector3(0., 7.04, 1.), Vector3(5.84, .93, 10.61), NAVY)
		hull.box(Vector3(0., 7.66, 1.), Vector3(6.3, .43, 11.12), WHITE)
		hull.column(Vector3(0., 7.76, 4.), 4.24, .41, .23, WHITE)
		hull.box(Vector3(0., 11.01, 4.), Vector3(3.21, .34, .4), WHITE)
		hull.column(Vector3(0., 11.97, 4.), 1.43, .84, .54, WHITE)
	else:
		hull.column(Vector3(0., 3., -7.6), 24., .27, .18, NAVY)
		hull.sheet(Vector3(0., 27., -7.6), Vector3(0., 8.3, -7.6), Vector3(0., 8.3, 14.3), WHITE)
		hull.sheet(Vector3(0., 25., -7.9), Vector3(0., 6., -8.), Vector3(0., 6., -16.), GOLD)
	hull.column(Vector3(0., 3., 13.7), 4.52, .13, .08, NAVY)
	hull.box(Vector3(0., 7.06, 15.), Vector3(.11, .94, 2.9), RED)
	hull.box(Vector3(0., 6.12, 15.), Vector3(.11, .94, 2.9), WHITE)
	scene.model(&"Moorings", hull)
