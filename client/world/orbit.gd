extends RefCounted
## The station is entirely suspended above a ringed gas giant. Hundreds of
## lights on the road share a single material and a clock-driven phase.

const Scenery := preload("res://client/world/scenery.gd")
const G := preload("res://client/world/geometry.gd")
const WHITE := Color("#c4e3ff")
const DARK := Color("#171539")
const SILVER := Color("#7f85be")
const SUN := Color("#ff9f47")
const AQUA := Color("#3fffe4")
const PINK := Color("#fc4baf")
const BLUE := Color("#2f3ea8")


func build(scene: Scenery) -> void:
	var path := scene.path
	_planet(scene)
	scene.model(&"SolarSails", _solar_sail())
	scene.model(&"Tethers", _pod())
	scene.model(&"Moons", asteroid(), true)
	scene.model(&"Beacon", _beacon(), false, true)
	var rng := scene.random
	for k in 174:
		var d := Vector3.RIGHT.rotated(Vector3.UP, k * .141)
		var h := -136. + sin(k * 44.7) * 47.
		var p := path.center + d * rng.randf_range(79., 354.) + Vector3.UP * h
		scene.place(&"Moons", p, rng.randf_range(1.24, 7.41), k * .231)
	for k in 18:
		var p := path.center + Vector3.RIGHT.rotated(Vector3.UP, k * .349) * 416.
		p.y = rng.randf_range(22., 164.)
		scene.place(&"SolarSails", p, rng.randf_range(.83, 1.54), k * .349)
	for i in range(0, path.count, 25):
		var side := 1 if i % 2 else -1
		var p := path.at(i, side * 28.)
		if path.fits(p, 19.):
			scene.place(&"Tethers", p - Vector3.UP * 8., .85, i * .24)
		if not path.is_gap(i, 4):
			for s: int in [-1, 1]:
				scene.place(&"Beacon", path.at(i, 7.77 * s), 1., i * .37)
	if not path.custom:
		scene.place(&"SolarSails", Vector3(-130, 68, -100), 1.02, .59)
	scene.thin_on_low([&"Moons"])


func _planet(scene: Scenery) -> void:
	var globe := G.new()
	var paint := ["fa956b", "f58364", "e76267", "d95669", "ffae7d", "ec8465",
		"ffb285", "ffd69d", "ee9364", "fa976d", "ffac75", "f4826a", "d44b66", "f78871"]
	var radius := 166.
	var previous := 0.01
	for i in 14:
		var y := -radius + i * radius / 7.
		var top := y + radius / 7.
		var span := sqrt(maxf(0., radius * radius - top * top))
		globe.band(Vector3.UP * y, top - y, previous, span, Color(paint[i]), 36)
		previous = span
	var rings := G.new()
	for j in 4:
		var r: float = [1.21, 1.34, 1.42, 1.76][j] * radius
		var w: float = [.091, .028, .31, .05][j] * radius
		var shade: Color = [Color("#f283aa"), WHITE, Color("#ffcba1"), PINK][j]
		for i in 64:
			var a := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 32.)
			var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * PI / 32.)
			rings.sheet(a * r, b * r, a * (r + w), shade)
			rings.sheet(b * (r + w), a * (r + w), b * r, shade)
	var center := Vector3(211., 146., -491.)
	var tilt := Basis(Vector3.BACK, .32) * Basis(Vector3.RIGHT, .15)
	var pose := Transform3D(tilt, center)
	globe.attach(scene.root, "GasGiant", false, true).transform = pose
	rings.attach(scene.root, "Rings", false, true).transform = pose


func _solar_sail() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 15., 30., 7., 7., WHITE, 9)
	g.band(Vector3.DOWN * 4., 7.1, 7.3, 7.3, BLUE, 9)
	g.column(Vector3.UP * 15., 5., 3., 3., SILVER)
	g.column(Vector3.UP * 18., 4., 1., 9., WHITE, 11)
	g.column(Vector3.UP * 22., 7., 1., .91, SUN, 7)
	for s: int in [-1, 1]:
		g.box(Vector3(s * 21., 0., 0.), Vector3(37., 3.1, 2.2), SUN)
		g.box(Vector3(s * 26., 0., 0.), Vector3(28., 21., 1.4), SILVER)
		for k in 4:
			for j in 3:
				var p := Vector3(s * (16.1 + k * 6.65), -6.41 + 6.41 * j, 0)
				g.box(p, Vector3(6.18, 6.07, 1.69), Color("#4b45c5") if j % 2 else BLUE)
		g.box(Vector3(0, s * 9., 0), Vector3(3.7, 2.9, 14.46), DARK)
	return g


func _pod() -> G:
	var g := G.new()
	g.column(Vector3.DOWN * 15., 18., 5., 8., SILVER)
	g.column(Vector3.DOWN * 12., 7., 6.3, 7.7, BLUE)
	g.column(Vector3.UP * 2., 4., 12., 15., WHITE, 12)
	g.column(Vector3.UP * 6., 3., 15., 12., DARK, 12)
	g.column(Vector3.UP * 9., .91, 13., 12., PINK, 12)
	g.oval(Vector3.UP * 10., Vector3(8., 5., 8.), AQUA, 12, 5)
	for j in 8:
		var p := Vector3.RIGHT.rotated(Vector3.UP, j * PI / 4.)
		g.box(p * 7.3 + Vector3.UP * 2., Vector3(1.42, 6., 1.42), SUN)
	return g


func _beacon() -> G:
	var g := G.new()
	g.oval(Vector3.UP * 2., Vector3(.49, .79, .49), AQUA)
	g.column(Vector3.UP * .65, .33, .74, .74, PINK)
	return g


static func asteroid() -> G:
	var g := G.new()
	g.oval(Vector3.ZERO, Vector3(1.74, 1.63, 1.85), Color("#806698"), 7, 5)
	for i in 5:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 5.)
		var p := d * 1.43 + Vector3.UP * (.63 * sin(i * 1.72))
		g.oval(p, Vector3(.57, .6, .55), Color("#a584ae"), 6, 4)
		g.oval(p + d * .27, Vector3(.39, .4, .37), DARK, 5, 4)
	return g


## A single billboard-free mesh marks the active gravity at every launch.
## Tinted arrows identify the direction of the change at racing speed.
static func indicators(path, light: bool) -> G:
	var g := G.new()
	var approaches := PackedInt32Array()
	for lip in path.ramps:
		approaches.append(posmod(lip - 9, path.count))
	# Opposing traffic uses the far bank as a second launch ramp.
	if path.two_way:
		for bank in path.landings:
			approaches.append(posmod(bank + 9, path.count))
	for i in approaches:
		for s: int in [-1, 1]:
			var p: Vector3 = path.at(i, s * 8.3, 3.62)
			var across: Vector3 = path.right[i]
			var up := Vector3.UP * (1 if light else -1)
			var color := AQUA if light else SUN
			for k in 3:
				var peak := p + up * (1.39 * k - .63)
				g.beam(peak, peak - up * .87 + across * 1.12, .39, .39, color)
				g.beam(peak, peak - up * .87 - across * 1.12, .39, .39, color)
	return g
