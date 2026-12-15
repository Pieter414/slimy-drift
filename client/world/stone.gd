extends RefCounted
## Rust-coloured escarpments, flint huts and mammoth herds at a scale the
## stone rollers make obvious. Teeth are round on the original wheel here.

const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const Herd := preload("res://client/world/megafauna.gd")
const G := preload("res://client/world/geometry.gd")
const IVORY := Color("#fff2c9")
const CHAR := Color("#452c43")
const CLAY := Color("#b65137")


func build(scene: Scenery, terrain: Terrain) -> void:
	var path := scene.path
	var rng := scene.random
	scene.model(&"Mammas", Herd.mammoth())
	scene.model(&"Calves", Herd.mammoth(1))
	scene.model(&"StoneHuts", _hut())
	scene.model(&"Flint", _flint(), true)
	scene.model(&"BigWheels", _wheel())
	scene.model(&"Fire", _fire(), false, true)
	scene.model(&"Acacia", _acacia())
	if not path.custom:
		_plateau(scene, Vector3(55, 2, -82), 39.)
		scene.place(&"Mammas", Vector3(55, 2, -82), 13.2, PI + .12)
		scene.place(&"Calves", Vector3(44, 2, -57), 5.4, PI + .53)
		_plateau(scene, Vector3(-103, 34, 43), 24.)
		scene.place(&"BigWheels", Vector3(-103, 34, 43), 7.7, -.55)
		scene.place(&"Fire", Vector3(-95, 34, 35), 2.)
	# The whole camp is on a level ledge, including the fire pit.
	for k in range(3, terrain.outer.size(), 16):
		var p := terrain.outer[k]
		if not path.fits(p, 9.) or p.y < -4.:
			continue
		if not path.custom and (p.distance_to(Vector3(55, 2, -82)) < 56. or p.distance_to(Vector3(-103, 34, 43)) < 37.):
			continue
		_plateau(scene, p, 8.)
		match k % 5:
			0, 1:
				scene.place(&"StoneHuts", p, 1.36, rng.randf_range(-1.3, 1.3))
				scene.place(&"Fire", p + Vector3.BACK * 5.2, 1.15)
			2:
				scene.place(&"BigWheels", p, 2.15, k * .18)
			_:
				scene.place(&"Mammas", p, 1.85, k * .11)
				scene.place(&"Calves", p + Vector3.RIGHT * 5.7, .93, PI * .89)
	for i in range(0, terrain.bank.size(), 3):
		var p := terrain.bank[i]
		if p.y < -12. or not path.fits(p, 2.9):
			continue
		scene.place(&"Flint", p, rng.randf_range(.7, 1.45), rng.randf() * TAU)
		if i % 4 == 0 and path.fits(p, 4.5):
			scene.place(&"Acacia", p, rng.randf_range(.73, 1.2), rng.randf() * TAU)
	scene.thin_on_low([&"Flint", &"Acacia"])


func _plateau(scene: Scenery, p: Vector3, radius: float) -> void:
	if not scene.root.has_node("RockTable"):
		var table := G.new()
		table.column(Vector3.DOWN * 11., 10.85, 1.16, .9, Color("#a04a3e"), 9)
		table.band(Vector3.DOWN * .53, .35, .93, .91, Color("#ffd468"), 9)
		table.column(Vector3.DOWN * .2, .2, 1., .93, Color("#e99643"), 9)
		scene.model(&"RockTable", table)
	scene.place_scaled(&"RockTable", p, Vector3(radius, maxf(1., (p.y + 34.) / 11.), radius))


func _hut() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 1.4, 4.35, 3.8, 2.83, CLAY, 9)
	g.column(Vector3.UP * 2.8, 3.8, 3.96, .2, Color("#ffd164"), 11)
	g.band(Vector3.UP * 3.09, .41, 3.75, 3.36, Color("#aa5936"), 11)
	g.box(Vector3(0, 1.04, 3.06), Vector3(1.68, 2.16, .43), CHAR)
	for side: int in [-1, 1]:
		g.beam(Vector3(2.1 * side, -.2, 3.33), Vector3(-.53 * side, 4.67, 3.2), .35, .32, IVORY)
		g.beam(Vector3(3.33 * side, 0, .49), Vector3(-.6 * side, 7.18, 0), .22, .21, CHAR)
	return g


func _flint() -> G:
	var g := G.new()
	for j in 3:
		var foot := Vector3((j - 1) * .71, -.75, sin(j * 2.3))
		g.column(foot, 1.45 + j * .37, .76, .2, Color("#806185").lightened(j * .15), 5,
			Vector3((j - 1) * .31, 0., .16))
	return g


func _wheel() -> G:
	var g := G.new()
	var ring := PackedVector3Array()
	for j in 13:
		var d := Vector3.RIGHT.rotated(Vector3.BACK, j * TAU / 12)
		ring.append(Vector3.UP * 2.57 + d * 2.)
		if j % 3 == 0 and j < 12:
			g.beam(Vector3.UP * 2.57, Vector3.UP * 2.57 + d * 1.9, .51, .56, CLAY)
	g.tube(ring, .63, Color("#816481"), 7)
	g.beam(Vector3(0, 2.57, -1.), Vector3(0, 2.57, 1.), .89, .89, IVORY)
	for s: int in [-1, 1]:
		g.box(Vector3(1.72 * s, .4, 0), Vector3(1.62, .85, 1.83), CHAR)
	return g


func _fire() -> G:
	var g := G.new()
	for j in 6:
		var v := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 6)
		g.beam(v * 1.22, Vector3.UP * .68 + v * .26, .38, .42, CHAR)
		g.column(v * .59 + Vector3.UP * .36, 1.85 + .39 * sin(j * 4.), .53, 0., Color("#fc502c"), 5,
			v * .19)
	g.column(Vector3.UP * .64, 2.6, .87, .03, Color("#ffdc43"), 7, Vector3.RIGHT * .46)
	for i in 3:
		g.box(Vector3(sin(i * 3.6), 2.66 + i * .55, .41), Vector3.ONE * .22, IVORY)
	return g


func _acacia() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 2., 7.2, .56, .24, CHAR, 6)
	for j in 3:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 3)
		var cap := dir * 1.91 + Vector3.UP * (5.55 + j * .78)
		g.beam(Vector3.UP * 2.6, cap, .32, .38, CHAR)
		g.column(cap, .78, 2.13, 1.62, Color("#8c9c46").lightened(j * .13), 7)
	return g
