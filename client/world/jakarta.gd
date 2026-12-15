extends RefCounted
## Rush-hour flyovers at sunset. Monas, a raised commuter line and a
## red-and-white skyline frame the first jump without closing the shoulder.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const District := preload("res://client/world/district.gd")
const WHITE := Color("#fff1d5")
const RED := Color("#ed2b3c")
const GOLD := Color("#ffcb2f")
const BLUE := Color("#2f4684")
const GLASS := Color("#233755")
const LOT := Vector3(31, -5, -71)
const TOWERS: Array[StringName] = [&"SkyLofts", &"Offices", &"BusinessDistrict"]


func build(scene: Scenery) -> void:
	_square(scene)
	_skytrain(scene)
	var rng := scene.random
	for i in TOWERS.size():
		scene.model(TOWERS[i], _tower(i))
	scene.model(&"GardenTrees", District.tree(Color("#259578")))
	scene.model(&"CityBuses", _bus(), true)
	# Leave the opening vista free of towers. Near the track choose small
	# blocks according to the radius actually available between flyovers.
	for x in range(-12, 12):
		for z in range(-12, 12):
			var p := Vector3(25. * x + 12.5, -5., 25. * z + 12.5)
			if p.distance_to(LOT) < 39. or absf(p.z + 104.) < 12.:
				continue
			if p.x > -22. and p.x < 65. and p.z > -140. and p.z < 80.:
				continue
			if not scene.path.fits(p, 12.):
				if scene.path.fits(p, 5.):
					scene.place(&"GardenTrees", p, 1.43, rng.randf() * TAU)
				continue
			var variant := rng.randi_range(0, 2)
			var height := rng.randf_range(.45, 1.62)
			if absf(p.x) < 96 and p.z > -180 and p.z < 130:
				height *= .61
			scene.place_scaled(TOWERS[variant], p, Vector3(1, height, 1), PI * .5 * (x % 2))
			if rng.randf() < .37:
				scene.place(&"CityBuses", p + Vector3(12.5, 0, -7), rng.randf_range(.76, 1.04), PI * .5)
	for i in 91:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 91.)
		var root := dir * rng.randf_range(359., 400.) + Vector3.DOWN * 5
		scene.place_scaled(TOWERS[i % 3], root, Vector3(1.72, rng.randf_range(1.85, 3.5), 1.62))
	for i in 31:
		var p := LOT + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 31.) * 20.
		scene.place(&"GardenTrees", p + Vector3.UP * .62, rng.randf_range(.81, 1.29))
	scene.thin_on_low([&"GardenTrees", &"CityBuses"])


func _square(scene: Scenery) -> void:
	var stone := G.new()
	var flame := G.new()
	stone.column(Vector3.DOWN * .2, .73, 23., 22.9, Color("#83b861"), 24)
	stone.column(Vector3.UP * .52, .2, 18.4, 18.4, Color("#29caca"), 24)
	for i in 4:
		var p := Vector3.UP * (.76 + i * .64)
		stone.box(p, Vector3(26. - i * 2., .71, 26. - i * 2.), WHITE)
	for k in 4:
		var angle := k * PI * .5
		var outward := Vector3.BACK.rotated(Vector3.UP, angle)
		var right := Vector3.UP.cross(outward)
		for i in range(-3, 4):
			stone.box(outward * 8.8 + right * i * 2.9 + Vector3.UP * 5.3, Vector3(.72, 5., .72), WHITE)
		stone.panel(outward * 8.26 + Vector3.UP * 5.14, right * 8.35, Vector3.UP * 2.36, GLASS)
	stone.box(Vector3.UP * 7.66, Vector3(21.77, .83, 21.77), WHITE)
	stone.box(Vector3.UP * 8.33, Vector3(17.8, .84, 17.8), WHITE)
	stone.box(Vector3.UP * 9.14, Vector3(14.88, .84, 14.88), BLUE)
	stone.box(Vector3.UP * 9.8, Vector3(16.23, .58, 16.23), WHITE)
	stone.box(Vector3.UP * 30.9, Vector3(4.96, 43.1, 4.96), WHITE)
	stone.box(Vector3.UP * 51.65, Vector3(7.85, 2.15, 7.85), WHITE)
	stone.box(Vector3.UP * 53.1, Vector3(8.98, 1.31, 8.98), GLASS)
	stone.box(Vector3.UP * 54.1, Vector3(10.22, .76, 10.22), WHITE)
	stone.column(Vector3.UP * 54.38, 1.42, 3.3, 1.7, WHITE, 10)
	for i in 9:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.)
		var p := a * 1.51 + Vector3.UP * 55.68
		flame.column(p, 3., 1.13, 1.59, GOLD, 7, a * .42)
		flame.column(p + Vector3.UP * 3. + a * .42, 6. + (i % 3) * 1.3, 1.58, .05,
			Color("#ff942e") if i % 2 else GOLD, 6, a * -1.71 + Vector3.RIGHT * 1.06)
	stone.attach(scene.root, "IndependenceSquare").position = LOT
	flame.attach(scene.root, "GoldenFlame", false, true).position = LOT
	var flags := G.new()
	for i in 9:
		var post := Vector3(-12, -5., 15. - i * 12.)
		flags.column(post, 18.5, .21, .09, WHITE, 6)
		for n in 2:
			var start := post + Vector3.UP * (18.18 - n * 1.57)
			var mid := start + Vector3(-3.2, -.75, .8)
			var end := mid + Vector3(-2.71, .36, -.78)
			var down := Vector3.DOWN * 1.6
			var color := RED if n == 0 else WHITE
			flags.sheet(start, start + down, mid, color)
			flags.sheet(mid, start + down, mid + down, color)
			flags.sheet(mid, mid + down, end, color)
			flags.sheet(end, mid + down, end + down, color)
	flags.attach(scene.root, "MerahPutih")


func _tower(kind: int) -> G:
	var tower := G.new()
	var wall: Color = [Color("#38498a"), Color("#c36759"), Color("#5067aa")][kind]
	var trim: Color = [Color("#8a9eb9"), Color("#ffe0aa"), Color("#a8c3d3")][kind]
	var radius: float = [7., 7.5, 6.4][kind]
	tower.box(Vector3.UP * 24, Vector3(radius * 2, 48, radius * 2), wall)
	if kind != 2:
		tower.box(Vector3.UP * 49.8, Vector3(10.2, 3.6, 10.2), trim)
		tower.box(Vector3(1, 52.1, 1), Vector3(6.22, 1.42, 7.24), wall)
		tower.box(Vector3(2, 55.5, 1), Vector3(.14, 7., .14), GLASS)
		tower.box(Vector3(2, 59., 1), Vector3(.42, .62, .41), RED)
	else:
		tower.column(Vector3.UP * 48, 9, 8., 2.48, trim, 6)
	for face in 4:
		var front := Vector3.BACK.rotated(Vector3.UP, face * PI / 2.)
		var right := Vector3.UP.cross(front)
		for j in 12:
			var strip := front * (radius + .02) + Vector3.UP * (2.94 + j * 3.78)
			tower.panel(strip, right * radius, Vector3.UP * 1.29, GLASS if kind == 1 else wall.lightened(.17))
			tower.panel(strip + Vector3.UP * 1.32, right * radius, Vector3.UP * .14, trim)
			if (j + face) % 3 == 1:
				tower.panel(strip + front * .09 + right * 2., right * 2.1, Vector3.UP * 1.14, GOLD)
		for side: int in [-1, 1]:
			tower.panel(front * (radius + .15) + right * side * (radius - 1.) + Vector3.UP * 24.,
				right * .51, Vector3.UP * 24., trim)
		if kind == 2:
			tower.panel(front * (radius + .14) + Vector3.UP * 24, right * 1.5, Vector3.UP * 24., trim)
	return tower


func _skytrain(scene: Scenery) -> void:
	var rail := G.new()
	var p := Vector3(-5, 19, -104)
	rail.box(p, Vector3(41., 1.32, 3.14), BLUE)
	rail.box(p + Vector3.UP * .82, Vector3(41.2, .26, 3.47), WHITE)
	for side: int in [-1, 1]:
		rail.box(p + Vector3(side * 16, -12, 0), Vector3(.86, 24.5, 1.41), BLUE)
	for j in 4:
		var car := p + Vector3((j - 1.5) * 9.63, 2.54, 0)
		rail.box(car, Vector3(9.36, 3., 2.84), WHITE)
		rail.box(car + Vector3.UP * .38, Vector3(9.41, 1.31, 2.91), GLASS)
		rail.box(car + Vector3.DOWN * .68, Vector3(9.44, .58, 2.98), RED)
		rail.box(car + Vector3.UP * 1.57, Vector3(9.66, .38, 3.14), BLUE)
		for k in 4:
			rail.box(car + Vector3((k - 1.5) * 2.36, .38, 0), Vector3(.24, 1.44, 3.04), WHITE)
	rail.attach(scene.root, "CommuterTrain")


func _bus() -> G:
	var bus := G.new()
	bus.box(Vector3.UP * 1.96, Vector3(9., 3.46, 2.6), WHITE)
	bus.box(Vector3.UP * 2.45, Vector3(9.08, 1.46, 2.67), GLASS)
	bus.box(Vector3.UP * .82, Vector3(9.17, 1.16, 2.74), BLUE)
	for x: int in [-3, 3]:
		bus.box(Vector3(x, .3, 0), Vector3(1.19, 1.22, 2.84), GLASS)
	return bus
