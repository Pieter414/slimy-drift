extends RefCounted
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Landmarks := preload("res://client/world/landmarks.gd")
const Terrain := preload("res://client/world/terrain.gd")
const District := preload("res://client/world/district.gd")
const WHITE := Color("#fff1d0")
const STONE := Color("#e4b789")
const SLATE := Color("#424461")
const IRON := Color("#694350")
const BLUE := Color("#2452b7")
const RED := Color("#ef3b52")
const GOLD := Color("#ffbf49")
const PARK := Vector3(-68., 3., -164.)
const ARCH := Vector3(119., 13., -39.)


func build(scene: Scenery, terrain: Terrain) -> void:
	_eiffel(scene)
	_arch(scene)
	_seine(scene)
	_boulevards(scene, terrain)
	_lamps(scene)


func _eiffel(scene: Scenery) -> void:
	var tower := Geometry.new()
	tower.box(Vector3.DOWN * 6., Vector3(68., 12., 68.), Color("#80904c"))
	for side: int in [-1, 1]:
		tower.box(Vector3(2.5 * side, .09, 0.), Vector3(5., .18, 68.), WHITE)
		tower.box(Vector3(19.5 * side, .09, 0.), Vector3(29., .18, 8.), WHITE)
		for i in 6:
			var foot := Vector3(31. * side, 0., 10. * (i - 2.5))
			tower.column(foot, 2.3, .35, .24, IRON, 5)
			tower.column(foot + Vector3.UP * 1.73, 5.61, 2., .9, Color("#66a052"), 7)
	for face in 4:
		var front := Vector3.BACK.rotated(Vector3.UP, face * PI * .5)
		var across := Vector3.UP.cross(front)
		var foot := (front + across) * 18.
		var shoulder := (front + across) * 10.4 + Vector3.UP * 20.
		tower.box(foot, Vector3(9., 4., 9.), STONE)
		tower.beam(foot, shoulder, 4.46, 4.46, IRON)
		tower.beam(foot + across * 3.1, shoulder + across * 2., 1.67, 1.74, IRON)
		tower.beam(foot + front * 3.1, shoulder + front * 2., 1.67, 1.74, IRON)
		# An open arch on each face between the four splayed feet.
		var last := Vector3.ZERO
		for i in 17:
			var step := (i - 8.) / 8.
			var rise := sqrt(1. - step * step)
			var p := front * (18. - 5.5 * rise) + Vector3.UP * (2. + 13.52 * rise) + across * step * 16.
			if i != 0:
				tower.beam(last, p, .98, .98, IRON)
			if absf(step) < .7:
				tower.beam(p, front * 11.74 + Vector3.UP * 20. + across * step * 16., .42, .42, IRON)
			last = p
	var profile: Array[Vector3] = [
		Vector3(20, 10.4, 3.34), Vector3(29, 7.6, 2.72), Vector3(39, 5.8, 2.38),
		Vector3(48, 4.3, 1.9), Vector3(61, 3.4, 1.47), Vector3(72, 2.65, 1.26),
		Vector3(83, 2.05, 1.11), Vector3(95, 1.74, .97), Vector3(105, 1.3, .81),
	]
	Landmarks.truss(tower, profile, [IRON])
	for p: Vector2 in [Vector2(20., 26.), Vector2(39., 17.), Vector2(102., 7.39)]:
		tower.box(Vector3.UP * p.x, Vector3(p.y, 3.23, p.y), IRON)
		tower.box(Vector3.UP * (p.x + .87), Vector3(p.y + .34, .46, p.y + .34), GOLD)
	tower.box(Vector3.UP * 105., Vector3(4.83, 4., 4.83), IRON)
	tower.column(Vector3.UP * 107., 8.15, .69, .43, SLATE)
	tower.column(Vector3.UP * 115., .78, .64, .37, GOLD)
	var node := tower.attach(scene.root, "EiffelTower")
	node.position = PARK
	node.rotation.y = .31


func _arch(scene: Scenery) -> void:
	var stone := Geometry.new()
	stone.box(Vector3.UP * 20., Vector3(29., 7., 13.), STONE)
	stone.box(Vector3.UP * 23., Vector3(30., .92, 14.), WHITE)
	stone.box(Vector3.UP * 18., Vector3(30., .92, 14.), WHITE)
	for side: int in [-1, 1]:
		stone.box(Vector3(10.37 * side, -7., 0.), Vector3(8.25, 48., 13.), STONE)
		stone.box(Vector3(10.37 * side, 8.4, 0.), Vector3(5.25, 8., 13.32), WHITE)
		stone.box(Vector3(10.37 * side, 3., 0.), Vector3(8.8, .93, 13.66), WHITE)
	for i in 16:
		var x := (i - 7.5) * .81
		var y := 10. + sqrt(maxf(0., 6.47 ** 2 - x * x))
		stone.box(Vector3(x, (17. + y) * .5, 0.), Vector3(.84, 17. - y, 12.98), STONE)
	for i in 12:
		stone.box(Vector3((i - 5.5) * 2., 21., 0.), Vector3(.73, .89, 13.12), IRON)
	var node := stone.attach(scene.root, "VictoryArch")
	node.position = ARCH
	node.rotation.y = -1.1


func _seine(scene: Scenery) -> void:
	var river := Geometry.new()
	for side: int in [-1, 1]:
		for i in range(-280, 290, 10):
			var a := Vector3(Terrain.river_center(i) + 21. * side, -6., i)
			var b := Vector3(Terrain.river_center(i + 10) + 21. * side, -6., i + 10)
			river.beam(a, b, 5.1, 9., STONE)
			river.beam(a + Vector3.UP * 4.24, b + Vector3.UP * 4.24, 5.34, .89, WHITE)
	# Separate stone footbridges further up and down the river, between
	# the two sections where the racing viaduct crosses the channel.
	for position: float in [-76., 38.]:
		var center := Vector3(Terrain.river_center(position), 0., position)
		river.box(center, Vector3(37., 1., 7.), STONE)
		for side: int in [-1, 1]:
			var ledge := center + Vector3(0., .46, 3.54 * side)
			river.box(ledge, Vector3(37., .84, .52), WHITE)
			for n in range(-2, 3):
				var p := ledge + Vector3.RIGHT * (8.2 * n)
				river.column(p, 2.3, .16, .11, SLATE, 6)
				river.column(p + Vector3.UP * 2.23, .86, .48, .36, GOLD, 6)
		for k in range(-1, 2):
			var last := center + Vector3(12. * k - 6., -8., 0.)
			for section in range(1, 10):
				var angle := section * PI / 9.
				var p := center + Vector3(12. * k - 6. * cos(angle), -8. + 7. * sin(angle), 0.)
				river.beam(last, p, 7.1, 1.38, STONE)
				last = p
	river.attach(scene.root, "PontPromenades")
	var barge := Geometry.new()
	barge.column(Vector3.DOWN * .2, 1.4, 1.93, 2.7, SLATE, 8, Vector3.ZERO, Vector3(1., 1., 3.1))
	barge.box(Vector3.UP * 1.23, Vector3(5.1, .51, 13.1), WHITE)
	barge.box(Vector3.UP * 2.46, Vector3(3.74, 2., 10.), BLUE)
	barge.box(Vector3.UP * 3.45, Vector3(4.3, .53, 10.43), WHITE)
	for z in 6:
		barge.box(Vector3(0., 2.5, z * 1.55 - 3.9), Vector3(3.98, 1.29, .13), WHITE)
	barge.column(Vector3(0., 1., 6.), 4., .1, .08, SLATE)
	barge.box(Vector3(-.8, 4.67, 6.), Vector3(1.69, 1., .06), RED)
	scene.model(&"Riverboats", barge)
	for z: float in [-127., -29., 14., 72., 152.]:
		var x := Terrain.river_center(z) + 6. * sin(z)
		scene.place(&"Riverboats", Vector3(x, Terrain.WATER_Y, z), 1., cos(z * .3) * .24)


func _boulevards(scene: Scenery, terrain: Terrain) -> void:
	var rng := scene.random
	var keys: Array[StringName] = [&"Limestone", &"Stucco", &"Sandstone"]
	for n in keys.size():
		var wall: Color = [WHITE, Color("#efbd87"), Color("#e6a18a")][n]
		scene.model(keys[n], District.townhouse(wall, SLATE))
	var skyline := Geometry.new()
	skyline.box(Vector3.ZERO, Vector3(1., 1., 1.), STONE)
	skyline.box(Vector3.UP * .55, Vector3(1.03, .14, 1.03), SLATE)
	for face in 4:
		var front := Vector3.BACK.rotated(Vector3.UP, face * PI * .5)
		for floor_index in 3:
			var p := front * .502 + Vector3.UP * (.104 + .13 * floor_index)
			skyline.panel(p, Vector3.UP.cross(front) * .432, Vector3.UP * .034, Color("#935f55"))
	scene.model(&"DistantTown", skyline, false)
	for z in range(-361, 350, 22):
		for x in range(-310, 410, 21):
			if (x > -57 and x < 96 and z > -221) or absf(x - Terrain.river_center(z)) < 33.:
				continue
			var p := Vector3(x, -3., z)
			if p.distance_to(PARK) < 52. or p.distance_to(ARCH) < 36.:
				continue
			var i := scene.path.nearest(p)
			var distance := scene.path.clearance(p, i)
			if distance < 15.8:
				continue
			if distance > 48.:
				scene.place_scaled(&"DistantTown", p, Vector3(19., rng.randf_range(26., 47.), 20.))
				continue
			p.y += minf(scene.path.points[i].y * .57, 11.)
			var height := rng.randf_range(.74, 1.49)
			scene.place_scaled(keys[rng.randi_range(0, 2)], p, Vector3(1.24, height, 1.42))
	scene.model(&"PlaneTrees", District.tree(Color("#7b9d44")))
	for p in terrain.bank:
		if absf(p.x - Terrain.river_center(p.z)) < 27. or rng.randf() < .33:
			continue
		scene.place(&"PlaneTrees", p, rng.randf_range(.72, 1.12), rng.randf() * TAU)
	for side: int in [-1, 1]:
		for i in range(-244, 235, 13):
			var p := Vector3(Terrain.river_center(i) + 22. * side, -1.48, i)
			if scene.path.fits(p, 4.):
				scene.place(&"PlaneTrees", p, .83, rng.randf() * TAU)
	scene.thin_on_low([&"PlaneTrees"])


func _lamps(scene: Scenery) -> void:
	var post := Geometry.new()
	post.column(Vector3.DOWN * 10., 14.39, .24, .14, SLATE, 5)
	post.column(Vector3.UP * 4.24, 1.34, .41, .61, GOLD, 6)
	post.column(Vector3.UP * 5.58, .55, .81, .11, SLATE, 6)
	for row in 3:
		var color: Color = [BLUE, WHITE, RED][row]
		post.box(Vector3(row * .57 + .32, 3., 0.), Vector3(.57, 1.48, .17), color)
	scene.model(&"TricolorLamps", post)
	for i in range(4, scene.path.count, 8):
		if scene.path.is_gap(i, 5):
			continue
		var side := 1 if i % 16 == 4 else -1
		var back := -scene.path.forward(i) * side
		scene.place(&"TricolorLamps", scene.path.at(i, 8.17 * side), 1., atan2(back.x, back.z))
