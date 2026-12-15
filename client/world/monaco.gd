extends "res://client/world/riviera.gd"
## A climb from the port up to the casino, with a covered promenade
## and a hairpin back down to the grandstands on the waterfront.
const CASINO := Vector3(112., 43., -230.)


func build(scene: Scenery, terrain: Terrain) -> void:
	town(scene, terrain, CASINO)
	_port(scene)
	_promenade(scene)
	_grandstands(scene)
	_casino(scene)
	_flags(scene)


func _port(scene: Scenery) -> void:
	boats(scene, true)
	var pier := Geometry.new()
	pier.box(Vector3(-11., -8., -54.), Vector3(7.32, 2.45, 145.), Color("#dfb9a2"))
	for z in range(-122, 18, 22):
		pier.box(Vector3(-30., -8., z), Vector3(32., 1.86, 1.36), CREAM)
		pier.column(Vector3(-45., -9., z), 3.52, .54, .41, NAVY)
		pier.column(Vector3(-45., -5.5, z), .74, .43, .35, RED)
		for n in 2:
			var q := Vector3(-32., Terrain.WATER_Y, z + 5.72 + 10.68 * n)
			scene.place(&"Moorings", q, scene.random.randf_range(.72, 1.), PI * .5)
	pier.attach(scene.root, "Quay")
	for group: Vector3 in [Vector3(-121, 0, -91), Vector3(-157, 0, 32), Vector3(89, 0, 253)]:
		for i in 5:
			var q := group + Vector3(sin(i * .95) * 34., Terrain.WATER_Y, 26. * (i - 2.))
			scene.place(&"Moorings", q, 1.22 + .27 * cos(i * 4.1), 1.24 * sin(i * .67))


func _grandstands(scene: Scenery) -> void:
	var bleachers := Geometry.new()
	var roof := Basis(Vector3.BACK, -.17)
	var shirts: Array[Color] = [RED, CORAL, WHITE, NAVY, BLUE, GOLD]
	for j in 6:
		var row := Vector3(j * 1.36, .94 * j, 0.)
		bleachers.box(row + Vector3.DOWN * 5.66, Vector3(1.38, 11.4, 22.), NAVY)
		bleachers.box(row + Vector3.UP * .13, Vector3(1.38, .29, 22.), RED if j % 2 else WHITE)
		for i in 19:
			if scene.random.randf() < .23:
				continue
			var spectator := row + Vector3(0., .67, (i - 9.) * 1.07)
			var index := scene.random.randi_range(0, shirts.size() - 1)
			bleachers.box(spectator, Vector3(.59, .96, .68), shirts[index])
			bleachers.box(spectator + Vector3.UP * .67, Vector3(.48, .51, .51), CREAM if index % 2 else CORAL)
	for j in 8:
		bleachers.box(Vector3(3.7, 10.8, (j - 3.5) * 2.75), Vector3(11., .52, 2.75), RED if j % 2 else WHITE, roof)
	for side: int in [-1, 1]:
		bleachers.beam(Vector3(6., 1., 9. * side), Vector3(8., 10., 9. * side), .48, .61, NAVY)
		bleachers.beam(Vector3(7.5, 6., 9. * side), Vector3(.6, 11., 9. * side), .48, .61, NAVY)
	scene.model(&"Grandstand", bleachers)
	for n in 5:
		scene.place(&"Grandstand", Vector3(10., .3, -6. - 22.34 * n))
	var wall := Geometry.new()
	wall.box(Vector3(22., -2.2, -52.), Vector3(7.2, 19., 118.), Color("#ba8286"))
	wall.box(Vector3(22., 7.4, -52.), Vector3(7.45, 1., 118.), CREAM)
	for n in 16:
		scene.place(&"Cypresses", Vector3(21., 7., 2. - 7.2 * n), scene.random.randf_range(.82, 1.48))
	wall.attach(scene.root, "TerraceWall")


func _promenade(scene: Scenery) -> void:
	# Both sides stay open between columns. Under the canopy, amber strips
	# trace the bend above the road without adding dozens of real lights.
	var arcade := Geometry.new()
	var lights := Geometry.new()
	var path := scene.path
	for i in range(609, 646):
		var a := path.at(i, 0., 11.42)
		var b := path.at(i + 1, 0., 11.42)
		var x := path.right[i] * 10.88
		var y := path.right[i + 1] * 10.88
		arcade.quad(a - x, a + x, b + y, b - y, NAVY)
		var rise := Vector3.UP * 1.37
		arcade.quad(a - x + rise, b - y + rise, b + y + rise, a + x + rise, CREAM)
		for side: int in [-1, 1]:
			var edge := a + x * side
			var end := b + y * side
			arcade.beam(edge + rise * .5, end + rise * .5, .83, 1.62, WHITE)
			lights.beam(a + x * (.32 * side), b + y * (.32 * side), .36, .35, Color("#ffdd66"))
			if i % 4 == 1:
				var p := path.at(i, side * 9.47)
				arcade.box(p + Vector3.DOWN * 13., Vector3(1.53, 49., 1.55), WHITE)
				arcade.beam(p + Vector3.UP * 7.54, a + x * side * .45, 1.06, 1.41, WHITE)
		if i == 609 or i == 645:
			var p := a if i == 609 else b
			var axis := x if i == 609 else y
			arcade.beam(p - axis + rise * .5, p + axis + rise * .5, .84, 1.76, RED)
	arcade.attach(scene.root, "PortGallery")
	lights.attach(scene.root, "CanopyLights", false, true)


func _casino(scene: Scenery) -> void:
	var hall := Geometry.new()
	hall.box(Vector3.DOWN * 24., Vector3(72., 48., 46.), CREAM)
	hall.box(Vector3.DOWN, Vector3(73., 2., 47.), WHITE)
	hall.box(Vector3.UP * 10., Vector3(58., 20., 22.), Color("#f9ba80"))
	hall.box(Vector3.UP * 20., Vector3(60., 2., 24.), WHITE)
	hall.box(Vector3.UP * 23., Vector3(55., 5., 20.), JADE)
	for side: int in [-1, 1]:
		var corner := Vector3(side * 19., 0., 11.)
		hall.box(corner + Vector3.UP * 13., Vector3(11., 26., 11.), CREAM)
		for y: float in [5., 16.5, 25.9]:
			hall.box(corner + Vector3.UP * y, Vector3(12., 1.3, 12.), WHITE)
		for k in 3:
			hall.box(corner + Vector3((k - 1) * 3., 11., 5.53), Vector3(1.44, 6.51, .23), NAVY)
		hall.column(corner + Vector3.UP * 26., 4.21, 5.1, 4.98, WHITE, 12)
		spire(hall, corner + Vector3.UP * 30., 5.37, TILES)
	hall.box(Vector3(0., 9., 14.), Vector3(25., 18., 6.), CREAM)
	hall.box(Vector3(0., 18., 14.), Vector3(27., 1.62, 8.), WHITE)
	for j in range(-3, 4):
		hall.column(Vector3(4. * j, 0., 17.7), 18., .7, .63, WHITE)
		if j < 3:
			hall.box(Vector3(4. * j + 2., 7., 17.06), Vector3(2.76, 12., .14), NAVY)
	hall.column(Vector3.UP * 25., 3.45, 10., 9.77, CREAM, 12)
	spire(hall, Vector3.UP * 28., 10.11, JADE)
	var building := hall.attach(scene.root, "Casino")
	building.position = CASINO
	building.rotation.y = -.16


func _flags(scene: Scenery) -> void:
	var flag := Geometry.new()
	flag.column(Vector3.DOWN * 13., 21., .21, .13, NAVY, 5)
	for n in 2:
		flag.box(Vector3(1.64, 7.42 - 1.1 * n, 0.), Vector3(3.26, 1.11, .11), RED if n == 0 else WHITE)
	scene.model(&"MarinaFlags", flag)
	for i in range(3, scene.path.count, 11):
		if scene.path.is_gap(i, 3) or (i > 609 and i < 646):
			continue
		var side := 1 if i % 22 == 3 and i > 50 else -1
		var back := -scene.path.forward(i) * side
		scene.place(&"MarinaFlags", scene.path.at(i, 8.34 * side), 1., atan2(back.x, back.z))
