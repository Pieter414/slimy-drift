extends RefCounted
## An arcade city of pinball bumpers, colossal controls and neon ribbons.
## The central X is an open collision crossing, the other passes are stacked.

const Scenery := preload("res://client/world/scenery.gd")
const G := preload("res://client/world/geometry.gd")
const INK := Color("#221543")
const BLUE := Color("#3953de")
const PURPLE := Color("#641c91")
const PINK := Color("#ff2687")
const CYAN := Color("#27efff")
const YELLOW := Color("#ffe54a")
const WHITE := Color("#fff6fa")
const CORNER := Vector3(132, 66, 5)


func build(scene: Scenery) -> void:
	_ribbons(scene)
	_marquee(scene)
	_arcade(scene)
	var rng := scene.random
	scene.model(&"Flippers", _bumper())
	scene.model(&"JoySticks", _stick())
	scene.model(&"Coin", _coin(), true, true)
	scene.model(&"Equalizer", _towers(), false, true)
	for i in 86:
		var point := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 86.) * rng.randf_range(386., 445.)
		point += scene.path.center + Vector3.DOWN * 5.
		scene.place_scaled(&"Equalizer", point, Vector3(1., rng.randf_range(.42, 1.58), 1.), i * .38)
	for x in range(-7, 10):
		for z in range(-8, 8):
			var p := Vector3(x * 33. + 16.5, -5., z * 33. + 16.5)
			if p.z > -160. and p.z < 70. and p.x > -111 and p.x < 25.:
				continue
			if p.x > 82 and p.x < 230 and p.z < 170 and p.z > -110:
				continue
			if not scene.path.fits(p, 14.2):
				continue
			var lift := rng.randf_range(.44, 1.35)
			if (x + z) % 3 == 0:
				scene.place(&"JoySticks", p, minf(1.05, lift), p.z)
			else:
				scene.place_scaled(&"Flippers", p, Vector3(.96, lift, .96))
	scene.place(&"JoySticks", Vector3(32., -5, -55.), 1.18)
	scene.place(&"JoySticks", Vector3(171., -5, 21.), 1.36)
	scene.place_scaled(&"Flippers", Vector3(106, -5., 31.), Vector3(.92, 1.94, .92))
	for i in range(1, scene.path.count, 7):
		var p := scene.path.at(i, -12. if i % 2 else 12., 3.7)
		if not scene.path.fits(p, 2.6) or scene.path.near_crossing(i, 11):
			continue
		var facing := scene.path.forward(i)
		scene.place(&"Coin", p, 1., atan2(facing.x, facing.z) + .4)
	scene.thin_on_low([&"Coin"])


func _ribbons(scene: Scenery) -> void:
	var light := G.new()
	var path := scene.path
	for i in path.count:
		if path.is_gap(i) or path.near_crossing(i, 4):
			continue
		for side: int in [-1, 1]:
			var edge := side * (path.half_width + 2.81)
			var a := path.at(i, edge, -.42)
			var b := path.at(i + 1, edge, -.42)
			light.beam(a, b, .22, .42, PINK if side == 1 else CYAN)
	for center: int in [41, 395, 490]:
		var mid := path.count - center if path.reverse else center
		for k in range(-6, 7, 3):
			var points := PackedVector3Array()
			for i in 15:
				var a := -PI * i / 14.
				points.append(path.at(mid + k, 10.2 * cos(a), 1. - 11. * sin(a)))
			light.tube(points, .41, PINK if k % 2 else CYAN, 5)
	light.attach(scene.root, "EdgeNeon", false, true)


func _marquee(scene: Scenery) -> void:
	var art := G.new()
	var screen := G.new()
	# Pixel-art warning boards stand beyond all four approaches. The central
	# crossing stays clear of posts and illuminated floor edges.
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			var p := CORNER + Vector3(x * 10.96, .64, z * 10.96)
			var normal := Vector3(-x, 0, -z).normalized()
			var tangent := Vector3.UP.cross(normal)
			var top := p + Vector3.UP * 6.8
			art.column(p + Vector3.DOWN * 74, 81., .78, .48, INK, 8)
			art.column(p + Vector3.UP * .2, 3., .63, .72, BLUE, 8)
			var basis := Basis(tangent, Vector3.UP, normal)
			screen.box(top, Vector3(6.02, 6.02, .71), YELLOW, basis)
			screen.box(top, Vector3(5.51, 5.51, .87), INK, basis)
			for side: int in [-1, 1]:
				for i in range(-2, 3):
					var pos := top + tangent * i * .95 + Vector3.UP * side * i * .95
					screen.box(pos, Vector3(.91, .91, 1.1), PINK, basis)
	art.attach(scene.root, "BillboardStands")
	screen.attach(scene.root, "WarningMarquees", false, true)


func _arcade(scene: Scenery) -> void:
	var body := G.new()
	var display := G.new()
	# A giant cabinet on the left of the first run-up.
	body.box(Vector3.UP * 28., Vector3(49., 62., 31.), INK)
	body.box(Vector3(0, 72., -4.5), Vector3(49., 26., 22.), INK)
	body.box(Vector3(0, 85., 6.5), Vector3(49.2, 14., 37.), BLUE)
	body.box(Vector3(0, 36., 10.), Vector3(52., 7., 37.), BLUE)
	display.box(Vector3(0, 85., 25.1), Vector3(45., 11., 1.16), PINK)
	for side: int in [-1, 1]:
		display.box(Vector3(side * 24.65, 46., -.77), Vector3(.58, 91., 31.8), PURPLE)
		display.box(Vector3(side * 24.5, 46., 16.), Vector3(1.36, 91., .97), CYAN)
		display.box(Vector3(side * 18.7, 85., 25.75), Vector3(4.5, 4.5, .36), YELLOW, Basis(Vector3.BACK, PI / 4))
	for i in 11:
		display.box(Vector3((i - 5) * 2.57, 85., 25.75), Vector3(.94, 6.25, .32), WHITE, Basis(Vector3.BACK, -.29))
	display.box(Vector3(0, 16., 15.51), Vector3(15., 9., .65), PINK)
	display.box(Vector3(0, 16., 15.9), Vector3(12., 7., .74), INK)
	display.box(Vector3(0, 16., 16.41), Vector3(7.6, 1.25, .74), CYAN)
	display.box(Vector3(0, 58., 16.), Vector3(44., 35., 1.8), PURPLE)
	display.box(Vector3(0, 58., 17.), Vector3(40., 31., .8), INK)
	var pixels := [
		"....mmmm....", "..mmmmmmmm..", ".mmmmmmmmmm.", ".mm..mm..mm.",
		"mmm..mm..mmm", "mmm..mm..mmm", "mppmmmmmmppm", "mmmmm..mmmmm",
		".mmmmmmmmmm.", "..bbbbbbbb.."
	]
	for y in pixels.size():
		var line: String = pixels[y]
		for x in line.length():
			if line[x] == ".":
				continue
			var color := CYAN if line[x] == "m" else (PINK if line[x] == "p" else BLUE)
			display.box(Vector3((x - 5.5) * 2.74, 70.4 - 2.74 * y, 18.), Vector3(2.73, 2.73, .64), color)
	for j in 3:
		body.column(Vector3(4.4 * j, 39.4, 22.), 1.63, 1.96, 2., PINK if j == 0 else YELLOW)
	body.column(Vector3(-13., 39., 22.), 5.6, .61, .61, WHITE)
	body.column(Vector3(-13., 44., 22.), 4.84, 2.6, 2.6, PINK)
	var pose := Transform3D(Basis(Vector3.UP, .54), Vector3(-71., -5., -128.))
	body.attach(scene.root, "GiantArcade").transform = pose
	display.attach(scene.root, "CabinetScreen", false, true).transform = pose


func _bumper() -> G:
	var bump := G.new()
	bump.column(Vector3.ZERO, 17., 10., 7.6, INK, 10)
	for j in 6:
		bump.column(Vector3.UP * (1 + j * 2.51), .81, 10.2 - j * .32, 10.05 - j * .32, BLUE, 10)
	bump.column(Vector3.UP * 17., 3., 11.6, 12.6, CYAN, 12)
	bump.column(Vector3.UP * 20., 7.9, 12.64, 12.6, PINK, 12)
	bump.column(Vector3.UP * 27.86, 1.6, 12.6, 11., YELLOW, 12)
	bump.column(Vector3.UP * 29.46, 1.34, 10., 8., INK, 12)
	bump.column(Vector3.UP * 30.8, .63, 6., 4., CYAN, 12)
	return bump


func _stick() -> G:
	var stick := G.new()
	stick.column(Vector3.ZERO, 2.4, 11.22, 10.4, CYAN, 12)
	stick.column(Vector3.UP * 2.4, 3.46, 10.54, 6.5, BLUE, 12)
	stick.column(Vector3.UP * 5.86, 31.13, 1.84, 1.67, WHITE, 8)
	stick.column(Vector3.UP * 32., 4.61, 4., 8.2, PURPLE, 10)
	stick.band(Vector3.UP * 36.6, 6.32, 8.2, 8.16, PINK, 10)
	stick.column(Vector3.UP * 42.9, 4.68, 8.16, 3.45, PINK, 10)
	stick.box(Vector3(-3, 43., 6.4), Vector3(3.6, 2.65, 1.48), WHITE)
	return stick


func _coin() -> G:
	var coin := G.new()
	for i in 12:
		var a := Vector3.UP.rotated(Vector3.BACK, TAU * i / 12.) * 1.64
		var b := Vector3.UP.rotated(Vector3.BACK, TAU * (i + 1) / 12.) * 1.64
		coin.beam(a, b, .43, .39, YELLOW)
	coin.box(Vector3.ZERO, Vector3(.49, 1.87, .42), YELLOW)
	return coin


func _towers() -> G:
	var towers := G.new()
	for i in 3:
		var base := Vector3(i * 12 - 12, 0, i * i * 4.)
		var count := 7 + (3 * i) % 5
		var height := count * 12.
		towers.box(base + Vector3.UP * (height * .5), Vector3(11., height, 11.), INK)
		for j in count:
			var color := PINK if i == 1 else BLUE
			towers.box(base + Vector3.UP * (j * 12 + 11), Vector3(11.48, 1.24, 11.48), color)
	return towers
