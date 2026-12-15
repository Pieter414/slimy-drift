extends RefCounted
## The first ramp runs beside the departure apron, beneath the glide path.

const Scenery := preload("res://client/world/scenery.gd")
const G := preload("res://client/world/geometry.gd")
const SEA := Color("#2278c3")
const GLASS := Color("#263a6b")
const WHITE := Color("#f6fffb")
const SILVER := Color("#899ac8")
const CORAL := Color("#ff503b")
const YELLOW := Color("#ffc020")


func build(scene: Scenery) -> void:
	var path := scene.path
	var rng := scene.random
	var pavement := G.new()
	var light := G.new()
	for j in range(-12, 13):
		var p := Vector3(-45, -4.84, j * 24.)
		pavement.box(p, Vector3(74., .19, 24.), Color("#313453"))
		light.box(p + Vector3.UP * .13, Vector3(.8, .11, 13.), WHITE)
		for s: int in [-1, 1]:
			pavement.box(p + Vector3(s * 32., .12, 0.), Vector3(1.1, .07, 24.), YELLOW)
			light.box(p + Vector3(s * 34., .24, 0.), Vector3(1.6, .4, 2.8), CORAL)
	for j in range(-6, 7):
		light.box(Vector3(-45 + 4 * j, -4.58, 13.), Vector3(2.42, .16, 14.), WHITE)
	for i in range(0, path.count, 4):
		if path.is_gap(i):
			continue
		for s: int in [-1, 1]:
			light.box(path.at(i, 5.4 * s, .08), Vector3(.34, .18, .44), WHITE if i % 8 else YELLOW)
	pavement.attach(scene.root, "Runway", false)
	light.attach(scene.root, "ApproachLights", false, true)
	scene.model(&"Towers", _tower())
	scene.model(&"Gates", _terminal())
	scene.model(&"Jet", jet())
	scene.model(&"Fuel", _tank(), true)
	scene.model(&"Windsocks", _windsock(), true)
	if not path.custom:
		scene.place(&"Jet", Vector3(-42, 42, -83), 1.27, -.54)
		scene.place(&"Towers", Vector3(-91, -5, -84), 1.23)
		scene.place(&"Gates", Vector3(-124, -5, -111), .94)
	# The wide-body planes have 34 m wingspans and sit above a free apron.
	for x in range(-300, 360, 64):
		for z in range(-263, 288, 64):
			var p := Vector3(x, -5, z)
			if -219 < x and x < 55 and z < 149:
				continue
			if not path.fits(p, 34.):
				continue
			var v := rng.randf()
			if v < .53:
				scene.place(&"Jet", p + Vector3.UP * 4.8, .72, rng.randf() * TAU)
			elif v < .69:
				scene.place(&"Towers", p, rng.randf_range(.72, 1.18))
			elif v < .82:
				scene.place(&"Gates", p)
			else:
				scene.place_scaled(&"Fuel", p, Vector3(1., rng.randf_range(.78, 1.84), 1.))
	for i in range(0, path.count, 16):
		var p := path.at(i, 11.6 if i % 32 else -11.6)
		if not path.is_gap(i, 4) and path.fits(p, 3.91):
			scene.place(&"Windsocks", p, 1., .35)
	scene.thin_on_low([&"Fuel", &"Windsocks"])


static func jet() -> G:
	var g := G.new()
	g.oval(Vector3.ZERO, Vector3(25., 4.86, 4.82), WHITE, 16, 9)
	g.oval(Vector3(18., 1.43, 0), Vector3(5.41, 1.54, 3.11), GLASS, 10, 5)
	for s: int in [-1, 1]:
		var wing := Vector3(-10., 1.64, s * 25.)
		g.beam(Vector3(0, -.9, 0), wing, 8., .77, SILVER)
		g.beam(wing, wing + Vector3(-.6, 5., s * 1.8), 5., .66, SEA)
		g.beam(Vector3(-17., 1.35, 0), Vector3(-24., 2.73, s * 11.), 4.5, .8, SEA)
		g.oval(Vector3(.51, -2.32, s * 11.), Vector3(5.34, 2.18, 2.29), SEA, 10, 5)
		g.oval(Vector3(3.86, -2.32, s * 11.), Vector3(1.21, 1.97, 2.03), GLASS)
		for i in range(-7, 8):
			var z := sqrt(1. - pow(i * .089, 2)) * 4.52
			g.box(Vector3(i * 2.18, 1.26, z * s), Vector3(1.34, 1.21, .69), GLASS)
		for x: float in [-7., 14.]:
			g.box(Vector3(x, -4.4, s * 1.68), Vector3(.47, 3.84, .52), SILVER)
			g.oval(Vector3(x, -6., s * 1.68), Vector3(1., 1., .71), GLASS)
	g.beam(Vector3(-16., 1.98, 0), Vector3(-24., 13., 0), 1.48, 6.1, CORAL)
	g.box(Vector3(-21., 10., 0.), Vector3(2.94, 2.94, 2.33), YELLOW, Basis(Vector3.BACK, .79))
	return g


func _tower() -> G:
	var g := G.new()
	g.column(Vector3.ZERO, 55., 6., 3.86, WHITE)
	for j in 6:
		g.band(Vector3.UP * (6. + 7.32 * j), 2.6, 6.12 - .28 * j, 5.99 - .28 * j, CORAL)
	g.column(Vector3.UP * 48., 7., 4.89, 12., SILVER, 10)
	g.column(Vector3.UP * 55., 7., 9., 12., GLASS, 10)
	g.column(Vector3.UP * 62., 2., 13., 13., CORAL, 10)
	g.column(Vector3.UP * 64., 6., 3.1, 1.2, WHITE)
	g.box(Vector3.UP * 71., Vector3(12., 2.7, .78), YELLOW)
	return g


func _terminal() -> G:
	var g := G.new()
	g.box(Vector3.UP * 14., Vector3(34., 28., 52.), SEA)
	g.box(Vector3.UP * 24., Vector3(35., 11., 53.), GLASS)
	for j in range(-5, 6):
		g.box(Vector3(0., 22., 5. * j), Vector3(35.6, 14., .57), SILVER)
		g.beam(Vector3(-22., 35., 5. * j), Vector3(22., 29., 5. * j), 4.94, 1.65, WHITE)
	return g


func _tank() -> G:
	var g := G.new()
	g.column(Vector3.ZERO, 18.1, 14., 14., WHITE, 14)
	g.column(Vector3.UP * 18., 3.63, 14., 2., SILVER, 14)
	g.band(Vector3.UP * 10.1, 4., 14.1, 14.1, CORAL, 14)
	return g


func _windsock() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 7., 14., .36, .17, GLASS, 6)
	for j in 5:
		var p := Vector3(j * .65, 7. - .15 * j, 0)
		g.beam(p, p + Vector3(.65, -.15, 0), 1.2 - .13 * j, 1.2 - .13 * j, CORAL if j % 2 else WHITE)
	return g
