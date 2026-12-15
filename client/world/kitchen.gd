extends RefCounted
## A miniature breakfast race on a gingham table. Crockery and food share
## repeated meshes. The runaway whisks and rolling egg live in Hazards.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const TANGERINE := Color("#ffa433")
const WHITE := Color("#fff7df")
const JAM := Color("#f14361")
const MINT := Color("#34c6b9")
const INK := Color("#382239")
const CRUST := Color("#cd6331")
const CAKE := Color("#ffcf6c")
const SYRUP := Color("#883420")
const BUTTER := Color("#ffed6a")
const STEEL := Color("#a7bcd0")


func build(scene: Scenery) -> void:
	_pantry(scene)
	_breakfast(scene)
	scene.model(&"Skillets", _pan())
	scene.model(&"Mugs", _cup())
	scene.model(&"PepperMills", _mill())
	scene.model(&"Strawberries", _berry())
	scene.model(&"Cookies", _cookie())
	scene.place(&"Mugs", Vector3(-49, -5., -85), 1.35, .21)
	scene.place(&"PepperMills", Vector3(95, -5., -95), 1.58)
	scene.place(&"Skillets", Vector3(-113, -5., -68), 1.2, 2.13)
	var keys: Array[StringName] = [&"Skillets", &"Mugs", &"PepperMills", &"Strawberries", &"Cookies"]
	var radius := PackedFloat32Array([24., 12., 8., 4., 5.6])
	var rng := scene.random
	for x in range(-7, 8):
		for z in range(-6, 7):
			var p := Vector3(x * 39 + rng.randf_range(-4., 4.), -5., z * 39 + rng.randf_range(-4., 4.))
			if p.z < 27. and p.z > -146. and p.x > -146 and p.x < 133.:
				continue
			var size := rng.randf_range(.77, 1.46)
			for j in range(rng.randi_range(0, 3), keys.size()):
				if scene.path.fits(p, size * radius[j]):
					scene.place(keys[j], p, size, TAU * rng.randf())
					break
	for i in 24:
		var p := Vector3(17 + i % 2 * 20., -5., -i * 5.12 + 2.)
		if p.distance_to(Vector3(49, -5., -95)) > 32. and scene.path.fits(p, 5.6):
			scene.place(&"Strawberries" if i % 3 else &"Cookies", p, .81, i * .42)
	# A dash of powdered sugar on the outer shelves.
	for i in 16:
		scene.place(&"Mugs", Vector3(-245 + i * 33, 122., -263.), 1.39, -.23)
		scene.place(&"PepperMills", Vector3(-276, 121., -220 + 28 * i), .82 + (i % 2) * .41)
	scene.thin_on_low([&"Strawberries", &"Cookies"])


func _pantry(scene: Scenery) -> void:
	var room := G.new()
	for k in 4:
		var front := Vector3.BACK.rotated(Vector3.UP, k * PI / 2.)
		var side := Vector3.UP.cross(front)
		var center := front * 325.
		var basis := Basis(side, Vector3.UP, front)
		room.box(center + Vector3.UP * 104., Vector3(655., 230., 15.), MINT, basis)
		room.box(center + Vector3.UP * 214., Vector3(657., 14., 18.), WHITE, basis)
		var stone := Color("#90dbd7")
		for i in 12:
			var p := center + side * ((i - 5.5) * 54.) - front * 13.
			room.box(p + Vector3.UP * 50., Vector3(53., 112., 28.), stone, basis)
			room.box(p + Vector3.UP * 53. - front * 14., Vector3(47., 83., 2.), MINT, basis)
			room.box(p + Vector3.UP * 83. - front * 17., Vector3(16., 3.6, 4.71), WHITE, basis)
			room.box(p + Vector3.UP * 89 - front * 28., Vector3(51., 52., 36.), Color("#9d5b40"), basis)
			room.box(p + Vector3.UP * 86 - front * 46., Vector3(37., 3., 4.), WHITE, basis)
		room.box(center + Vector3.UP * 117. - front * 32., Vector3(642., 10., 96.), WHITE, basis)
		if k % 2 == 0:
			room.box(center + Vector3.UP * 171. - front * 10., Vector3(320., 78., 14.), WHITE, basis)
			for pane in 4:
				var p := center + side * ((pane - 1.5) * 79.) - front * 18.
				room.panel(p + Vector3.UP * 171., -side * 36., Vector3.UP * 33., Color("#91e9ff"))
	room.attach(scene.root, "Cupboards", false)


func _breakfast(scene: Scenery) -> void:
	var tower := G.new()
	tower.column(Vector3.ZERO, 3.5, 17., 29., Color("#92bdce"), 24)
	tower.column(Vector3.UP * 3.25, 1.25, 29.25, 30., WHITE, 24)
	tower.column(Vector3.UP * 4.51, .17, 25., 25., MINT, 24)
	for n in 9:
		var p := Vector3(cos(n * 1.5) * .93, 4.63 + n * 4.5, sin(n * .82) * 1.61)
		tower.column(p, 1.23, 17.95, 21., CRUST, 18)
		tower.band(p + Vector3.UP * 1.2, 2.5, 21., 20.91, CAKE, 18)
		tower.column(p + Vector3.UP * 3.7, 1.39, 20.91, 17.75, TANGERINE, 18)
	tower.column(Vector3.UP * 45.65, .84, 17.18, 17.4, SYRUP, 20)
	for j in 9:
		var out := Vector3.BACK.rotated(Vector3.UP, (.71 * j) - .44)
		var length := 7. + 12. * absf(sin(j))
		var p := Vector3.UP * 46.22
		var curve := PackedVector3Array([
			p + out * 12., p + out * 19., p + out * 21.98 + Vector3.DOWN * 1.84,
			p + out * 22.26 + Vector3.DOWN * length,
		])
		tower.tube(curve, 1.18, SYRUP)
		tower.column(curve[-1] + Vector3.DOWN * 1.25, 1.38, .25, 1.19, SYRUP, 8)
	tower.box(Vector3(3, 48., 2.), Vector3(13., 4.6, 10.), BUTTER, Basis(Vector3.UP, .44))
	# A mischievous green jelly sits on the stack.
	tower.column(Vector3(-4, 46., -5), 8.32, 12., 10.35, Color("#1bab82"), 13)
	tower.column(Vector3(-4, 54.29, -5), 5.4, 10.35, 6.9, Color("#5ad869"), 13)
	tower.column(Vector3(-4, 59.67, -5), 2.62, 6.88, 2.5, Color("#87ef76"), 13)
	for side: int in [-1, 1]:
		var face := Vector3(-4. + side * 3.8, 54.03, 4.79)
		tower.box(face, Vector3(2.33, 3.58, .71), INK)
		tower.box(face + Vector3(.34, .73, .51), Vector3(.86, 1., .23), WHITE)
		tower.box(face + Vector3(side * 2.08, -2., -.49), Vector3(2.66, 1.22, .48), JAM)
	tower.box(Vector3(-4, 52., 6.), Vector3(2.38, .99, .84), INK)
	var plate := tower.attach(scene.root, "PancakeStack")
	plate.position = Vector3(49, -5., -95.)
	plate.rotation.y = -.42
	var eggs := G.new()
	for i in 3:
		var p := Vector3(i * 44 - 146., -6., -214.)
		eggs.column(p, 31., 14., 20., JAM, 18)
		eggs.column(p + Vector3.UP * 30., 2., 19.6, 20.5, WHITE, 18)
		for sign_x: int in [-1, 1]:
			var foot := p + Vector3.UP * 27.
			var hand := foot + Vector3(sign_x * 11, 44., i * 3)
			eggs.beam(foot, hand, 2., 1.65, STEEL)
			eggs.box(hand, Vector3(11., 13., 1.8), STEEL)
			for j in 4:
				eggs.box(hand + Vector3((j - 1.5) * 3.06, 11., 0), Vector3(1.94, 13., 1.67), STEEL)
	eggs.attach(scene.root, "Cutlery")


func _pan() -> G:
	var pan := G.new()
	pan.column(Vector3.ZERO, 2.91, 10., 12., INK, 14)
	pan.column(Vector3.UP * 2.9, .42, 12.02, 12.12, STEEL, 14)
	pan.column(Vector3.UP * 3.32, .11, 11.5, 11.5, INK, 14)
	pan.beam(Vector3.RIGHT * 8., Vector3(23., 5., 0.), 3.11, 1.82, INK)
	pan.column(Vector3.UP * 3.43, .58, 8., 8.59, WHITE, 11)
	pan.column(Vector3(1., 4., .57), 2.3, 4.85, 3.66, TANGERINE, 10)
	pan.column(Vector3(1., 6.21, .57), .86, 3.72, 2.08, BUTTER, 10)
	return pan


func _cup() -> G:
	var cup := G.new()
	cup.column(Vector3.ZERO, 23., 7.19, 8.25, MINT, 16)
	cup.column(Vector3.UP * 23., .77, 8.32, 8.26, WHITE, 16)
	cup.column(Vector3.UP * 23.82, .096, 7.75, 7.75, SYRUP, 16)
	for y in [2., 4., 17., 19.]:
		cup.band(Vector3.UP * y, .71, 7.32 + y * .046, 7.37 + y * .046, WHITE, 16)
	var hook := PackedVector3Array()
	for i in 11:
		var a := (i - 5.) * .36
		hook.append(Vector3(7.41 + 5.16 * cos(a), 12. + 6.97 * sin(a), 0.))
	cup.tube(hook, 1.14, MINT)
	return cup


func _mill() -> G:
	var pepper := G.new()
	var heights := [0., 2.3, 6., 9., 11., 23., 29., 31., 35., 37., 39., 43., 47., 50.]
	var widths := [7., 7.55, 7.1, 5.85, 6.33, 3.44, 3.68, 5.6, 6.1, 5.24, 6., 7.15, 6.1, 3.3]
	for i in range(1, heights.size()):
		pepper.column(Vector3.UP * heights[i - 1], heights[i] - heights[i - 1], widths[i - 1],
			widths[i], STEEL if i in [2, 8, 10] else CRUST, 10)
	pepper.column(Vector3.UP * 50., 2.9, 1.87, 2., STEEL, 8)
	return pepper


func _berry() -> G:
	var fruit := G.new()
	fruit.column(Vector3.ZERO, 4.7, 1.28, 3.62, JAM, 8)
	fruit.column(Vector3.UP * 4.7, 1.7, 3.62, 2.54, JAM, 8)
	fruit.column(Vector3.UP * 6.42, .66, 3., .31, MINT, 5)
	fruit.column(Vector3.UP * 6.7, 1.46, .46, .27, MINT, 5, Vector3.LEFT * .38)
	for j in 12:
		var p := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4) * (1.65 + .48 * (j % 4))
		fruit.box(p + Vector3.UP * (1.12 + j % 4), Vector3(.51, .67, .48), BUTTER)
	return fruit


func _cookie() -> G:
	var base := G.new()
	base.column(Vector3.ZERO, 1.72, 5.46, 5.31, CRUST, 11)
	base.column(Vector3.UP * 1.69, .68, 5.31, 4.51, CAKE, 11)
	for j in 12:
		var p := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4) * (.36 * j)
		base.column(p + Vector3.UP * 2.35, .3, .56, .38, SYRUP, 5)
	return base
