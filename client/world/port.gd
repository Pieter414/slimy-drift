extends RefCounted
## Narrow quay roads between freighters, container stacks and gantry cranes.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const ORANGE := Color("#ff5e31")
const GOLD := Color("#ffc125")
const WHITE := Color("#fff7d7")
const SKY := Color("#278ecf")
const GLASS := Color("#163967")
const CHARCOAL := Color("#262339")
const SEA := Color("#13bbb2")
const DECK := Color("#8896ac")
const RED := Color("#e62b3f")
const PALLET := [ORANGE, GOLD, SKY, WHITE, SEA, RED]


func build(scene: Scenery) -> void:
	scene.model(&"Freighters", _freighter())
	scene.model(&"GantryCranes", _crane())
	scene.model(&"Tugs", _tug())
	scene.model(&"Beacons", _buoy())
	scene.model(&"Containers", _yard())
	scene.model(&"Gulls", _birds(), true, true)
	var quay := G.new()
	quay.box(Vector3(-69, -8., -154.), Vector3(31., 5.22, 139.), DECK)
	quay.box(Vector3(20.7, -8., -71.), Vector3(18.6, 5.22, 108.), DECK)
	for i: int in [0, 1, 3]:
		var p := Vector3(20.7, -5.4, -114. + 24 * i)
		scene.place_scaled(&"Containers", p, Vector3(.81, 1.18 if i == 1 else .89, 1.4), PI * .5)
	scene.place(&"Freighters", Vector3(-33., Terrain.WATER_Y, -140.))
	scene.place(&"GantryCranes", Vector3(-69., -5.4, -146.))
	scene.place_scaled(&"GantryCranes", Vector3(20.7, -5.4, -66.), Vector3(.55, 1.05, .58), PI)
	scene.place(&"Tugs", Vector3(-21, Terrain.WATER_Y, -55.), 1.1, -.79)
	scene.place(&"Tugs", Vector3(-20., Terrain.WATER_Y, -17.), .92, 1.2)
	quay.attach(scene.root, "Quays")
	var rng := scene.random
	for i in 38:
		var p := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 38.) * rng.randf_range(307., 402.)
		p.y = Terrain.WATER_Y
		if i % 6 == 0:
			scene.place(&"Freighters", p, rng.randf_range(1.11, 1.46), i * .67)
		elif i % 5 == 0:
			scene.place(&"GantryCranes", p, rng.randf_range(1.03, 1.63), i * .81)
		else:
			scene.place(&"Tugs", p, rng.randf_range(.81, 1.47), i * 1.17)
	for x in range(-8, 9):
		for z in range(-7, 8):
			var p := Vector3(27 * x, Terrain.WATER_Y, 27 * z)
			if p.x > -90 and p.x < 67 and p.z < 0:
				continue
			if p.x < -35. and p.z > -75.:
				if scene.path.fits(p, 13.1):
					p.y = -5.93
					scene.place_scaled(&"Containers", p, Vector3(1., rng.randf_range(.83, 1.58), 1.), (x % 2) * PI / 2.)
			elif scene.path.fits(p, 8.9):
				if rng.randf() < .26:
					scene.place(&"Tugs", p, rng.randf_range(.71, 1.18), rng.randf() * TAU)
				else:
					scene.place(&"Beacons", p, rng.randf_range(.85, 1.45), p.z)
	for i in 48:
		var p := Vector3(rng.randf_range(-230, 230), rng.randf_range(21., 134.), rng.randf_range(-210., 210.))
		if scene.path.fits(p, 7.4):
			scene.place(&"Gulls", p, rng.randf_range(.6, 1.36), i * 1.7)
	scene.thin_on_low([&"Beacons", &"Gulls"])


func _crane() -> G:
	var iron := G.new()
	for side: int in [-1, 1]:
		var rail := Vector3.BACK * 8.25 * side
		for sign_x: int in [-1, 1]:
			var p := rail + Vector3.RIGHT * 8.5 * sign_x
			iron.box(p, Vector3(3.73, 4.47, 5.83), CHARCOAL)
			iron.beam(p, rail + Vector3(6.2 * sign_x, 43., 0), 2.38, 2.36, ORANGE)
			iron.beam(rail + Vector3(sign_x * 7., 19., 0), rail + Vector3(sign_x * -7., 36., 0), 1.16, 1.38, GOLD)
		iron.beam(rail + Vector3(2, 42, 0), rail + Vector3(-4., 66., 0), 2.71, 2.51, ORANGE)
		iron.beam(rail + Vector3(-11, 42, 0), rail + Vector3(-4., 66., 0), 1.43, 1.31, ORANGE)
		iron.box(rail + Vector3(13.5, 42, 0), Vector3(74., 3.72, 2.67), ORANGE)
		iron.box(rail + Vector3(13.5, 39.7, 0), Vector3(73.7, .94, 1.52), CHARCOAL)
		iron.box(rail + Vector3(13.5, 44.2, 0), Vector3(74.4, .63, 2.96), WHITE)
		for x: float in [-23., 19., 34., 49.]:
			iron.beam(rail + Vector3(x, 44, 0), rail + Vector3(-4., 66., 0), .39, .4, GLASS)
		iron.box(rail + Vector3(49, 42, 0), Vector3(2.91, 4.35, 2.98), GOLD)
		iron.box(rail + Vector3(0, 18, 0), Vector3(16.8, 1.72, 2.14), ORANGE)
		iron.beam(Vector3(7.62 * side, 42., -8.), Vector3(7.62 * side, 42., 8.), 2.17, 2.28, ORANGE)
	iron.box(Vector3(-4, 66., 0), Vector3(3.16, 3.11, 19.45), ORANGE)
	iron.box(Vector3(-13., 46., 0), Vector3(15.82, 10.7, 14.8), WHITE)
	iron.box(Vector3(-13., 47., 0), Vector3(15.93, 4.6, 14.9), GLASS)
	iron.box(Vector3(-13., 52., 0), Vector3(16.82, 1.4, 15.42), GOLD)
	iron.box(Vector3(24., 41., 0), Vector3(6.8, 2.8, 17.8), GOLD)
	for side: int in [-1, 1]:
		iron.box(Vector3(24., 33.5, side * 4.), Vector3(.32, 13.85, .32), CHARCOAL)
	iron.box(Vector3(24., 26.48, 0), Vector3(6.1, 1.5, 11.22), GOLD)
	iron.box(Vector3(24., 22.86, 0), Vector3(5.92, 5.59, 11.04), SKY)
	for i in 12:
		iron.box(Vector3(24., 22.85, i * .86 - 4.73), Vector3(6.01, 5.47, .34), GLASS)
	return iron


func _freighter() -> G:
	var ship := G.new()
	var keel := Vector3(1., 1., 4.1)
	ship.column(Vector3.DOWN * 1.6, 3.7, 10., 11.6, RED, 12, Vector3.ZERO, keel)
	ship.column(Vector3.UP * 2.1, 7.6, 11.6, 12.4, GLASS, 12, Vector3.ZERO, keel)
	ship.column(Vector3.UP * 9.7, .84, 12.4, 12.47, WHITE, 12, Vector3.ZERO, keel)
	for i in 4:
		var bridge := Vector3(0, 11.7 + i * 2.7, -31.)
		ship.box(bridge, Vector3(14.68, 3.2, 10.84), WHITE)
		ship.box(bridge, Vector3(14.91, 1.26, 11.16), GLASS)
	ship.box(Vector3(0, 22.6, -31.), Vector3(16.86, 1.18, 12.17), ORANGE)
	ship.box(Vector3(0, 26., -31.), Vector3(.72, 7.62, .72), WHITE)
	ship.box(Vector3(1.81, 29., -31.), Vector3(4.67, 2.36, .21), RED)
	for i in 5:
		for j in 4:
			var x := (i - 2) * 4.
			if i in [0, 4] and j == 3:
				continue
			for k in 1 + (i * 5 + j * 2) % 3:
				var p := Vector3(x, 12.47 + k * 3.86, -16.53 + j * 13.15)
				ship.box(p, Vector3(3.92, 3.72, 12.89), PALLET[(k * 5 + j + i * 2) % PALLET.size()])
				ship.box(p + Vector3.UP * 1.79, Vector3(3.98, .14, 12.93), CHARCOAL)
	for x: float in [-5., 5.]:
		ship.column(Vector3(x, 10.44, 38.41), 1.36, 1.81, 1.82, ORANGE, 9)
	return ship


func _tug() -> G:
	var boat := G.new()
	var keel := Vector3(1, 1, 2.1)
	boat.column(Vector3.DOWN, 2.54, 2.5, 3.38, GLASS, 9, Vector3.ZERO, keel)
	boat.column(Vector3.UP * 1.54, .81, 3.39, 3.56, ORANGE, 9, Vector3.ZERO, keel)
	boat.box(Vector3(0., 3.67, -1.), Vector3(4.52, 2.81, 4.62), WHITE)
	boat.box(Vector3(0., 4.43, -1.), Vector3(4.63, 1.33, 4.71), GLASS)
	boat.box(Vector3(0., 5.35, -1.), Vector3(5.12, .61, 5.24), GOLD)
	boat.box(Vector3(0., 6.81, -2.), Vector3(.56, 2.73, .62), CHARCOAL)
	return boat


func _yard() -> G:
	var stack := G.new()
	stack.box(Vector3.DOWN, Vector3(18., 2., 13.), DECK)
	for j in 4:
		for k in 2 + j % 3:
			var p := Vector3(j * 4.31 - 6.45, 2. + 4.06 * k, 0)
			var color: Color = PALLET[(j * 5 + k * 2) % PALLET.size()]
			stack.box(p, Vector3(4.27, 3.91, 11.13), color)
			for side: int in [-1, 1]:
				stack.box(p + Vector3.RIGHT * 1.42 * side, Vector3(.17, 3.68, 11.31), color.darkened(.42))
			stack.box(p + Vector3.UP * 1.97, Vector3(4.3, .13, 11.24), CHARCOAL)
	return stack


func _buoy() -> G:
	var post := G.new()
	post.column(Vector3.DOWN, 2.1, 1.28, 1.43, RED, 8)
	post.column(Vector3.UP * 1.1, 1.8, 1.42, .5, WHITE, 8)
	post.column(Vector3.UP * 2.9, 1.28, .52, .64, RED, 8)
	post.column(Vector3.UP * 4.17, .83, .68, .25, GOLD, 8)
	return post


func _birds() -> G:
	var flock := G.new()
	for i in 3:
		var p := Vector3(i * 2.52 - 2.51, sin(i * 2.), i * 2.41 - 2.)
		for side: int in [-1, 1]:
			var mid := p + Vector3(side * .74, .32, 0.)
			flock.sheet(p, mid, p + Vector3.BACK * .52, WHITE)
			flock.sheet(mid, p + Vector3(side * 1.46, .13, 0.), p + Vector3.BACK * .52, WHITE)
	return flock
