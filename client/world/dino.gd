extends RefCounted
## In a valley of palm ferns, the adults tower over the road and their
## much smaller offspring sprint across the gaps in the pack.

const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const Herd := preload("res://client/world/megafauna.gd")
const G := preload("res://client/world/geometry.gd")


func build(scene: Scenery, terrain: Terrain) -> void:
	var path := scene.path
	var rng := scene.random
	scene.model(&"Longnecks", Herd.longneck())
	scene.model(&"Hunters", Herd.raptor(1))
	scene.model(&"Gliders", Herd.glider())
	scene.model(&"Nests", _nest())
	scene.model(&"Fern", _fern(), true)
	scene.model(&"Fronds", _palm())
	scene.model(&"GiantCaps", _mushroom(), true)
	scene.model(&"Clifftop", _ledge())
	if not path.custom:
		var p := Vector3(52, 1, -81)
		_rock(scene, p, 38.)
		scene.place(&"Longnecks", p, 3.26, PI + .26)
		scene.place(&"Nests", Vector3(31, 1, -61), 2.26, 1.5)
		p = Vector3(-52, 8, -53)
		_rock(scene, p, 26.)
		scene.place(&"Hunters", p, 9.8, -.32)
	for i in range(0, terrain.outer.size(), 12):
		var p := terrain.outer[i]
		if p.y < -3. or not path.fits(p, 10.7):
			continue
		if _reserved(p):
			continue
		var yaw := rng.randf() * TAU
		_rock(scene, p, 9.3)
		match i % 5:
			0, 2: scene.place(&"Hunters", p, 2.3, yaw)
			1: scene.place(&"Longnecks", p, .66, yaw)
			_: scene.place(&"Nests", p, 1.38, yaw)
	for i in range(0, terrain.bank.size(), 2):
		var p := terrain.bank[i]
		if _reserved(p) or not path.fits(p, 2.93):
			continue
		var yaw := rng.randf() * TAU
		scene.place(&"Fern", p, rng.randf_range(.8, 1.41), yaw)
		if i % 10 == 0:
			scene.place(&"GiantCaps", p, rng.randf_range(.76, 1.44), yaw)
		elif path.fits(p, 5.7):
			scene.place(&"Fronds", p, rng.randf_range(.65, 1.36), yaw)
	for i in range(0, path.count, 89):
		var target := path.at(i, 8., rng.randf_range(46., 71.))
		for j in [0, 1, 2]:
			scene.place(&"Gliders", target + Vector3(14 * j, -j * 5, 15 * j),
				1.48 - .28 * j, .37 + i * .13)
	scene.thin_on_low([&"Fern", &"GiantCaps", &"Fronds"])


func _reserved(p: Vector3) -> bool:
	var flat := Vector2(p.x, p.z)
	return flat.distance_to(Vector2(64, -81)) < 50. or flat.distance_to(Vector2(-52, -53)) < 30.


func _rock(scene: Scenery, p: Vector3, radius: float) -> void:
	scene.place_scaled(&"Clifftop", p, Vector3(radius, p.y + 40., radius))


func _ledge() -> G:
	var g := G.new()
	g.column(Vector3.DOWN, .98, .85, 1., Color("#755154"), 11)
	g.column(Vector3.DOWN * .025, .025, 1.01, .94, Color("#92ce3c"), 11)
	return g


func _fern() -> G:
	var g := G.new()
	for j in 9:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 9.)
		var side := d.cross(Vector3.UP)
		var a := Vector3.DOWN * .7
		var b := d * .7 + Vector3.UP * (2.07 + sin(j * 1.92))
		var c := b * .7 + d * .87
		var tint := Color("#3bc95d").lightened(.18 * (j % 3))
		g.sheet(a, b - side * .64, c, tint)
		g.sheet(a, c, b + side * .56, tint.darkened(.17))
	return g


func _palm() -> G:
	var g := G.new()
	var top := Vector3(.97, 12., 0)
	g.column(Vector3.DOWN * 2.7, 14.7, .83, .43, Color("#7e4749"), 7, Vector3.RIGHT * .97)
	for j in 8:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 8.)
		var side := d.cross(Vector3.UP)
		var mid := top + d * 2.5 + Vector3.UP * (1.7 + .59 * sin(j * 1.32))
		var end := top + d * 4.92 - Vector3.UP * .63
		var tint := Color("#3c9960").lightened(j * .045)
		for s: int in [-1, 1]:
			var edge := mid + side * 1.39 * s - Vector3.UP * .71
			g.sheet(top, edge, mid, tint.darkened(.13))
			g.sheet(mid, edge, end, tint)
			tint = tint.lightened(.08)
	return g


func _mushroom() -> G:
	var g := G.new()
	g.column(Vector3.DOWN, 4.58, .72, .43, Color("#ffc365"), 6)
	g.column(Vector3.UP * 3.35, 1.88, 2.05, .53, Color("#fa4963"), 8)
	for j in 5:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 5.)
		g.oval(d * 1.02 + Vector3.UP * 4.58, Vector3(.38, .34, .41), Color.WHITE, 6, 3)
	return g


func _nest() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * .2, .84, 3.18, 3.7, Color("#7d4436"), 11)
	for j in 12:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 12.)
		var side := d.cross(Vector3.UP)
		var p := d * 3.12 + Vector3.UP * .81
		g.beam(p - side * 1.62, p + side * 1.62, .46, .39, Color("#aa6942"))
	for j in 3:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 3.)
		var p := d * 1.34 + Vector3.UP * 1.73
		g.oval(p, Vector3(1.13, 1.58, 1.13), Color("#ffedbc"))
		for k in 4:
			var u := d.rotated(Vector3.UP, TAU * k / 4.)
			g.oval(p + u * .95 + Vector3.UP * (.59 - .73 * (k % 2)),
				Vector3(.32, .36, .32), Color("#ef8735"), 6, 3)
	return g
