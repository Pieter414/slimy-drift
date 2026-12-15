extends RefCounted

const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")

const CORAL := Color("#ff485d")
const INK := Color("#243054")
const WHITE := Color("#fff5e2")
const TEAL := Color("#32d2d3")
const YELLOW := Color("#ffd644")
const ISLANDS := [
	# X, Z, radius. The first island carries the lighthouse.
	Vector3(-31, -120, 19), Vector3(82, -205, 14), Vector3(176, -252, 26),
	Vector3(41, -115, 16), Vector3(277, -39, 17), Vector3(385, -51, 22),
	Vector3(364, 154, 25), Vector3(137, 62, 16), Vector3(85, 177, 19),
	Vector3(-67, 91, 26), Vector3(-92, -24, 22), Vector3(224, 18, 20),
	Vector3(270, -159, 21), Vector3(125, -81, 17), Vector3(245, 185, 16),
	Vector3(410, 51, 24),
]


func build(scene: Scenery, land: Terrain) -> void:
	scene.model(&"Palms", _palm())
	scene.model(&"Parasol", _umbrella(CORAL), true)
	scene.model(&"Sunshade", _umbrella(TEAL), true)
	scene.model(&"Sailboat", _boat())
	scene.model(&"Cabanas", _cabana())
	var rock := Geometry.new()
	rock.column(Vector3.DOWN * .45, 1.2, 1.13, .56, Color("#785780"), 6, Vector3(.18, 0, .24))
	rock.column(Vector3(.66, -.35, .24), .85, .72, .35, Color("#967191"), 5)
	scene.model(&"ShoreRocks", rock)
	var rng := scene.random
	for point in land.bank:
		var pick := rng.randf()
		if pick < .35 and not (point.x < 0 and point.z > -91 and point.z < -40):
			scene.place(&"Palms", point, rng.randf_range(.7, 1.3), rng.randf() * TAU)
		elif pick < .55:
			var key := &"Parasol" if pick < .45 else &"Sunshade"
			scene.place(key, point, rng.randf_range(.88, 1.1), rng.randf() * TAU)
		elif pick < .78:
			scene.place(&"ShoreRocks", point, rng.randf_range(.6, 1.8), rng.randf() * TAU)
	for p in land.outer:
		if rng.randf() < .42:
			scene.place(&"Palms", p, rng.randf_range(.9, 1.4), rng.randf() * TAU)
	var earth := Geometry.new()
	for island: Vector3 in ISLANDS:
		var point := Vector3(island.x, Terrain.WATER_Y + 1.6, island.y)
		if scene.path.fits(point, island.z * 1.16):
			_island(scene, earth, point, island.z, island == ISLANDS[0])
	for p: Vector3 in [
		Vector3(-58, 0, -60), Vector3(21, 0, -202), Vector3(135, 0, -214),
		Vector3(311, 0, -152), Vector3(271, 0, -2), Vector3(345, 0, -161),
		Vector3(163, 0, 193), Vector3(-43, 0, 142), Vector3(-65, 0, 32),
		Vector3(204, 0, 133), Vector3(409, 0, -5), Vector3(351, 0, 194),
		Vector3(-105, 0, -112),
	]:
		p.y = Terrain.WATER_Y
		if scene.path.fits(p, 28):
			scene.place(&"Sailboat", p, rng.randf_range(.86, 1.45), rng.randf_range(-1, 1))
	_outcrops(scene, earth)
	earth.attach(scene.root, "Islands", false)
	if not scene.path.custom:
		_festival(scene)
	scene.thin_on_low([&"Palms", &"ShoreRocks"])


func _palm() -> Geometry:
	var tree := Geometry.new()
	var trunk := Color("#a95e48")
	var crown := Vector3(.82, 6.8, 0)
	tree.band(Vector3.DOWN, 3.8, .52, .37, trunk, 7, Vector3(.9, 0, 0))
	tree.band(Vector3(.9, 2.8, 0), 2.2, .37, .31, trunk.lightened(.14), 7, Vector3(.22, 0, 0))
	tree.column(Vector3(1.12, 5, 0), 1.8, .31, .25, trunk, 7, Vector3(-.3, 0, 0))
	for i in 9:
		var angle := TAU * i / 9
		var radial := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3.UP.cross(radial)
		var height := 1.35 if i % 2 == 0 else .5
		var ridge := crown + radial * 1.85 + Vector3.UP * height
		var tip := crown + radial * (4.3 - height * .38) + Vector3.UP * (height * 2.15 - 2.58)
		var green := Color("#4eae66") if i % 2 else Color("#7ed64e")
		for sign_value: int in [-1, 1]:
			var p := ridge + side * sign_value * .75 + Vector3.DOWN * .43
			var tint := green if sign_value > 0 else green.darkened(.16)
			tree.sheet(crown, p, ridge, tint)
			tree.sheet(tip, p, ridge, tint)
	for x: float in [-.26, .32]:
		tree.column(crown + Vector3(x, -.59, .08), .55, .23, .33, Color("#a65631"), 5)
	return tree


func _umbrella(tint: Color) -> Geometry:
	var shade := Geometry.new()
	shade.column(Vector3.DOWN * .45, 3.45, .08, .07, WHITE, 6)
	for i in 10:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 10)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 10)
		var edge := Vector3.UP * 2.25
		var color := WHITE if i % 2 else tint
		shade.sheet(Vector3.UP * 3.0, edge + a * 2.25, edge + b * 2.25, color)
		shade.sheet(edge + a * 2.25, edge + b * 2.25, edge + (a + b) * 1.125 + Vector3.DOWN * .32, color)
	return shade


func _island(scene: Scenery, earth: Geometry, point: Vector3, radius: float, beacon: bool) -> void:
	earth.column(point + Vector3.DOWN * 2.5, 1.1, radius * 1.16, radius * 1.12, Color("#c8fcdb"), 11)
	earth.column(point + Vector3.DOWN * 1.42, 2.0, radius * 1.09, radius * .92, Color("#ffcb86"), 11)
	earth.column(point + Vector3.UP * .53, 1.12, radius * .82, radius * .7, Color("#92d762"), 11)
	var rng := scene.random
	for i in 6:
		var angle := TAU * i / 6 + .65
		var spoke := Vector3(cos(angle), 0, sin(angle))
		var palm := point + spoke * radius * rng.randf_range(.48, .68) + Vector3.UP * 1.6
		scene.place(&"Palms", palm, rng.randf_range(.8, 1.55), angle)
		scene.place(&"ShoreRocks", point + spoke * radius * .96, rng.randf_range(.95, 3.6), angle)
	if beacon:
		_lighthouse(scene, point + Vector3.UP * 1.6)
	else:
		scene.place(&"Cabanas", point + Vector3.UP * 1.65, radius / 15.0, rng.randf_range(-.5, .5))


## Isolated stacks of coastal rock bring palms up to the higher turns.
func _outcrops(scene: Scenery, earth: Geometry) -> void:
	var rng := scene.random
	for i in range(6, scene.path.count, 11):
		if scene.path.points[i].y < 16. or scene.path.is_pier(i) or scene.path.is_gap(i, 14):
			continue
		var side := rng.randf_range(18., 24.) * (-1 if rng.randf() < .5 else 1)
		var p := scene.path.at(i, side, -rng.randf_range(3.8, 9.5))
		var radius := rng.randf_range(6.8, 9.6)
		if not scene.path.fits(p, radius):
			continue
		var base := Vector3(p.x, Terrain.WATER_Y - 1, p.z)
		earth.band(base, p.y - base.y - 3., radius, radius * .63, Color("#b57368"), 7)
		earth.band(p + Vector3.DOWN * 3., 2.6, radius * .63, radius * .68, Color("#efb476"), 7)
		earth.column(p + Vector3.DOWN * .4, .4, radius * .68, radius * .63, Color("#85c654"), 7)
		scene.place(&"Palms", p, rng.randf_range(.8, 1.4), rng.randf() * TAU)


func _boat() -> Geometry:
	var hull := Geometry.new()
	hull.column(Vector3.DOWN * .29, 1.32, 2.1, 3.5, CORAL, 8, Vector3.ZERO, Vector3(1.35, 1, .56))
	hull.column(Vector3.UP, .26, 3.57, 3.6, WHITE, 8, Vector3.ZERO, Vector3(1.35, 1, .56))
	hull.column(Vector3.UP, 10.4, .115, .1, INK, 6)
	hull.sheet(Vector3(0, 11, 0), Vector3(-4.1, 2, .2), Vector3(0, 2, 0), WHITE)
	hull.sheet(Vector3(.3, 9.5, 0), Vector3(.3, 2, 0), Vector3(3.95, 2, .3), YELLOW)
	hull.sheet(Vector3(0, 11, 0), Vector3(0, 12.4, 0), Vector3(-2, 11.5, 0), CORAL)
	return hull


func _cabana() -> Geometry:
	var house := Geometry.new()
	house.box(Vector3(0, 1.8, 0), Vector3(6.6, 3.7, 5.2), Color("#ff997c"))
	house.column(Vector3.UP * 3.55, 2.35, 5.9, 1.3, TEAL, 4, Vector3.ZERO, Vector3(1.15, 1, .95))
	for side: int in [-1, 1]:
		house.box(Vector3(side * 1.7, 1.8, 0), Vector3(1.6, 2.2, 5.32), WHITE)
		house.box(Vector3(side * 1.7, 1.8, 0), Vector3(1.22, 1.82, 5.4), INK)
	return house


func _lighthouse(scene: Scenery, p: Vector3) -> void:
	var tower := Geometry.new()
	tower.column(p, 2, 6, 5.3, INK, 12)
	for i in 5:
		var radius := 4.4 - .4 * i
		tower.column(p + Vector3.UP * (2 + i * 4), 4, radius, radius - .4, WHITE if i % 2 == 0 else CORAL, 12)
		tower.box(p + Vector3(radius * .64, 4 + 4 * i, radius * .64), Vector3(.86, 1.45, .82), INK)
	tower.column(p + Vector3.UP * 22, .76, 4.0, 4.3, INK, 12)
	tower.column(p + Vector3.UP * 22.75, 3.26, 2.45, 2.45, YELLOW, 12)
	tower.column(p + Vector3.UP * 26, 2.45, 3.8, .38, CORAL, 12)
	tower.column(p + Vector3.UP * 28.4, 1.8, .22, .18, INK, 6)
	for i in 12:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12)
		tower.column(p + axis * 2.46 + Vector3.UP * 22.6, 3.6, .13, .13, INK, 5)
		tower.column(p + axis * 4.05 + Vector3.UP * 22.6, 1.1, .095, .095, INK, 5)
		var next := axis.rotated(Vector3.UP, TAU / 12)
		var rim := p + Vector3.UP * 23.7
		tower.beam(rim + axis * 4.05, rim + next * 4.05, .15, .15, INK)
	tower.attach(scene.root, "Lighthouse")


func _festival(scene: Scenery) -> void:
	var bunting := Geometry.new()
	var flags := [CORAL, YELLOW, TEAL, WHITE]
	for i: int in [10, 64, 110, 170, 215, 283, 321, 362, 389, 458, 505, 552]:
		if scene.path.is_gap(i, 8):
			continue
		var p := scene.path.at(i, 0, 1.9)
		var right := scene.path.right[i]
		var previous := p - right * 11.45 + Vector3.UP * 9.7
		for side: int in [-1, 1]:
			var foot := p + right * side * 11.45
			var origin := Vector3(foot.x, Terrain.WATER_Y - 1, foot.z)
			bunting.column(origin, foot.y - origin.y + 9.95, .16, .12, INK, 6)
		for j in range(1, 19):
			var next := p + right * (j / 9.0 - 1) * 11.45
			next.y += 9.7 - 1.12 * sin(j * PI / 18)
			bunting.beam(previous, next, .06, .06, INK)
			var middle := (previous + next) * .5 + Vector3.DOWN * 1.07
			bunting.sheet(previous, next, middle, flags[j % flags.size()])
			previous = next
	bunting.attach(scene.root, "FestivalFlags", false, true)
