extends RefCounted
## Two mountain valleys. The open shoulder stays clear of the parapets.
## Only the separate footpath on the surrounding ridge has battlements.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const BRICK := Color("#c83c32")
const OCHRE := Color("#ffbc31")
const INK := Color("#393055")
const SNOW := Color("#fff5e3")
const STONE := Color("#ad7152")
const PALETTE := ["38bfff", "ffcf28", "ff4635", "fff9df", "10ca85"]


func build(scene: Scenery, terrain: Terrain) -> void:
	var path := scene.path
	var rng := scene.random
	var icy := path.id == "himalaya"
	scene.model(&"Steps", _shrine() if icy else _tower())
	scene.model(&"Grove", _tree(icy))
	scene.model(&"Verge", _rocks(icy), true)
	scene.model(&"Festoons", _pennants(icy))
	if not icy:
		_ridge(scene)
	if not path.custom:
		# A landmark is reserved on the inside of the first bend.
		var seat := Vector3(-54, 2, -64) if icy else Vector3(52, -2, -61)
		scene.place(&"Steps", seat, 2.77 if icy else 3.13, .61 if icy else -.44)
	for i in range(0, terrain.outer.size(), 3):
		var p := terrain.outer[i]
		if not path.custom and absf(p.x) < 85. and p.z < 11. and p.z > -119.:
			continue
		var size := rng.randf_range(.7, 1.28)
		if i % 17 == 0 and path.fits(p, 14.):
			scene.place(&"Steps", p, size, rng.randf_range(-.78, .78))
		elif path.fits(p, 4.3):
			scene.place(&"Grove", p, size, TAU * rng.randf())
	for i in range(0, terrain.bank.size(), 2):
		var p := terrain.bank[i]
		if path.fits(p, 3.1):
			scene.place(&"Verge", p, rng.randf_range(.54, 1.25), rng.randf() * TAU)
	# Only span locally straight sections, well outside the air path and gates.
	for i in range(6, path.count, 17):
		if path.is_gap(i, 18) or absf(path.bend(i)) > .25:
			continue
		if absi(i - path.gate(roundi(float(i) * path.GATES / path.count))) < 5:
			continue
		if path.fits(path.at(i, 9.3), .9) and path.fits(path.at(i, -9.3), .9):
			var aim := path.forward(i)
			scene.place(&"Festoons", path.at(i), 1., atan2(-aim.x, -aim.z))
	scene.thin_on_low([&"Grove", &"Verge"])


func _shrine() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 54., 53., 8., 6.74, Color("#847ca3"), 7)
	for j in 4:
		var width := 11.76 - j * 1.26
		g.box(Vector3.UP * (j * .89 - .61), Vector3(width, .92, width), SNOW if j % 2 else BRICK)
	g.oval(Vector3.UP * 5., Vector3(4.1, 4.55, 4.1), SNOW, 16, 8)
	g.column(Vector3.UP * 8.48, .39, 3.55, 3.08, OCHRE, 12)
	g.box(Vector3.UP * 9.98, Vector3(3.92, 2.39, 3.92), SNOW)
	g.box(Vector3.UP * 11.07, Vector3(4.47, .38, 4.47), BRICK)
	for k in 4:
		var normal := Vector3.BACK.rotated(Vector3.UP, k * PI * .5)
		var side := Vector3.UP.cross(normal)
		for sign_x: int in [-1, 1]:
			var p := normal * 1.971 + side * .89 * sign_x + Vector3.UP * 10.05
			g.panel(p, side * .57, Vector3.UP * .19, INK)
			g.box(p + normal * .053, Vector3(.24, .58, .24), Color("#1675b0"))
			g.beam(p - side * .38 + Vector3.UP * .31, p + side * .33 + Vector3.UP * .35, .08, .09, INK)
		# Three ropes fall from the spire to the four corners.
		var top := Vector3.UP * 16.
		var corner := normal * 4.58 + side * 4.58 + Vector3.UP * 2.5
		g.beam(top, corner, .061, .061, INK)
		for j in 10:
			var p := top.lerp(corner, .076 + j * .086)
			g.sheet(p, p + side * .72, p + Vector3.DOWN * .8, Color(PALETTE[(k + j) % 5]))
	g.column(Vector3.UP * 11.2, 6., 1.87, .19, OCHRE, 11)
	for j in 8:
		var r := 2.13 - j * .235
		g.column(Vector3.UP * (11.4 + j * .66), .19, r, r, Color("#ffdb41"), 11)
	g.oval(Vector3.UP * 17.47, Vector3.ONE * .53, OCHRE)
	return g


func _tower() -> G:
	var g := G.new()
	g.box(Vector3.DOWN * 28., Vector3(11., 59., 11.), STONE)
	g.box(Vector3.UP * 6.46, Vector3(9.84, 10.1, 9.84), Color("#d8a473"))
	for k in 4:
		var d := Vector3.BACK.rotated(Vector3.UP, k * PI * .5)
		var side := Vector3.UP.cross(d)
		for j: int in [-1, 0, 1]:
			var p := d * 4.95 + side * (j * 2.88) + Vector3.UP * 7.
			g.panel(p, side * .71, Vector3.UP * 1.61, INK)
			g.panel(p + d * .03, side * .43, Vector3.UP * 1.28, Color("#ff9141"))
		for j in 5:
			var p := d * 4.79 + side * (j - 2) * 2.18 + Vector3.UP * 11.79
			g.box(p, Vector3(1.19, 1.16, 1.19), STONE)
		var eave := d * 5.64 + Vector3.UP * 13.96
		var peak := Vector3.UP * 18.62
		g.sheet(eave + side * 5.64, eave - side * 5.64, peak, Color("#14606e"))
		g.beam(eave + side * 5.64, eave - side * 5.64, .42, .55, BRICK)
		g.beam(peak, eave + side * 5.64, .39, .42, Color("#69aa86"))
		g.column(eave + side * 5.64, 1.46, .72, .11, OCHRE, 6)
		g.box(d * 3.7 + side * 3.7 + Vector3.UP * 12.75, Vector3(.53, 4.47, .53), BRICK)
	g.box(Vector3.UP * 13.5, Vector3(9., .47, 9.), BRICK)
	g.column(Vector3.UP * 18.47, 3.39, .22, .17, INK, 6)
	g.sheet(Vector3.UP * 21.85, Vector3.UP * 19.68, Vector3(3.24, 20.75, .41), BRICK)
	return g


func _ridge(scene: Scenery) -> void:
	var wall := G.new()
	var path := scene.path
	var radius := 0.
	for p in path.points:
		radius = maxf(radius, Vector2(p.x - path.center.x, p.z - path.center.z).length())
	var last := Vector3.ZERO
	for k in 73:
		var d := Vector3.RIGHT.rotated(Vector3.UP, float(k) / 72 * TAU)
		var p := path.center + d * (radius + 56 + sin(k * PI / 6) * 21.)
		p.y = 85. + 38. * cos(k * PI / 6.) + 29. * sin(k * PI / 4.)
		if k > 0:
			var span := (p - last).normalized()
			var across := span.cross(Vector3.UP).normalized()
			wall.beam(last, p, 14., 3., Color("#e09b62"))
			wall.beam(last + Vector3.DOWN * 15., p + Vector3.DOWN * 15., 12.5, 30., STONE)
			for j in 5:
				var pos := last.lerp(p, j * .2)
				wall.box(pos + across * 5.72 + Vector3.UP * 2.65, Vector3(3.18, 3.1, 3.18), STONE)
				wall.column(Vector3(pos.x, -42., pos.z), pos.y + 23., 19.5, 9., Color("#935644"), 5)
		if k % 6 == 0 and k < 72:
			scene.place(&"Steps", p, 1.82, float(k) * PI / 36.)
		last = p
	wall.attach(scene.root, "Battlements", false)


func _pennants(icy: bool) -> G:
	var g := G.new()
	for k in [-1, 1]:
		g.box(Vector3(9.3 * k, 2.2, 0.), Vector3(.31, 18.6, .31), INK)
		g.column(Vector3(9.3 * k, 11.42, 0.), 1.19, .58, .04, OCHRE, 6)
	var a := Vector3(-9.3, 11., 0)
	for j in 16:
		var b := Vector3(-9.3 + 18.6 * (j + 1) / 16., 11. - 1.13 * sin((j + 1) * PI / 16.), 0.)
		g.beam(a, b, .07, .07, INK)
		var mid := a.lerp(b, .51)
		if icy:
			g.sheet(a, b, mid + Vector3(.22, -1.57, .39), Color(PALETTE[j % 5]))
		elif j % 2:
			g.oval(mid - Vector3.UP * .85, Vector3(.77, 1.03, .77), BRICK)
			g.column(mid - Vector3.UP * 2.26, .51, .17, .33, OCHRE, 7)
			g.band(mid - Vector3.UP * .99, .23, .79, .77, OCHRE)
		a = b
	return g


func _tree(icy: bool) -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 2.7, 7., .72, .35, INK, 7)
	if icy:
		for j in 3:
			var p := Vector3.UP * (2.17 + 3.07 * j)
			g.column(p, 5.6, 3.04 - .47 * j, .14, Color("#41608a"), 7)
			g.column(p + Vector3.UP * .83, 5.29, 2.73 - .4 * j, .17, SNOW, 7)
	else:
		for j in 3:
			var p := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 3) * 1.25
			g.oval(p + Vector3.UP * (5.57 + 1.36 * j), Vector3(2.6, 3.5, 2.6),
				Color(["f44537", "ff8030", "ffba2c"][j]), 7, 4)
	return g


func _rocks(icy: bool) -> G:
	var g := G.new()
	for j in 3:
		var p := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 3.) + Vector3.DOWN
		var tint := Color("#95cdf8") if icy else Color("#ab583b")
		g.column(p, 2.7 + j, 1.1, .4, tint, 5, Vector3.RIGHT * .7)
		g.column(p + Vector3(.7, 2.61 + j, 0), 1.36, .69, 0., SNOW if icy else OCHRE, 5)
	return g
