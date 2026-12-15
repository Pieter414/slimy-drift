extends RefCounted
## Dairy farms above the cloud line. The snowy peaks and self-supporting
## avalanche galleries are built to the course, including its reverse layout.

const G := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const RED := Color("#e73037")
const WHITE := Color("#fffdeb")
const NAVY := Color("#202951")
const TIMBER := Color("#87503a")
const HONEY := Color("#ffb62e")
const PINE := Color("#155658")


func build(scene: Scenery, land: Terrain) -> void:
	_peak(scene)
	_gondolas(scene)
	for i: int in [252, 676]:
		_gallery(scene, scene.path.count - i if scene.path.reverse else i)
	scene.model(&"Chalets", _chalet())
	scene.model(&"Fir", _pine(false))
	scene.model(&"Frosted", _pine(true))
	scene.model(&"Simmental", _cow())
	scene.model(&"Daisies", _flowers(), true)
	var rng := scene.random
	for p in land.bank + land.outer:
		if absf(p.x) < 63 and p.z > -142. and p.z < 20.:
			continue
		var alpine := p.y > 70.
		var seed := rng.randf()
		if not alpine and seed < .085 and scene.path.fits(p, 9.5):
			scene.place(&"Chalets", p, rng.randf_range(.77, 1.12), rng.randf_range(-.8, .8))
		elif seed < .48:
			scene.place(&"Frosted" if alpine else &"Fir", p, rng.randf_range(.65, 2.05), p.x)
		elif not alpine and seed < .57:
			scene.place(&"Simmental", p, rng.randf_range(.62, 1.14), p.z)
		elif not alpine:
			scene.place(&"Daisies", p, rng.randf_range(.86, 1.75), p.x)
	for p: Vector3 in [Vector3(31, -1, -50), Vector3(49, 1, -70), Vector3(30, .5, -104)]:
		scene.place(&"Chalets", p, 1.54, -.53)
	for i in 12:
		var p := Vector3(15. + 4 * cos(i * 2.3), -.24, -27 - i * 7.7 + sin(i) * 1.8)
		scene.place(&"Simmental", p, 1.12, rng.randf_range(-1.8, -.3))
		scene.place(&"Daisies", p + Vector3(1, 0, 4), 1.4, i)
		scene.place(&"Fir", Vector3(44 + sin(i) * 8, 0, -10 * i), 1.74, i)
		scene.place(&"Fir", Vector3(-12 - 2 * cos(i), 0, -11 * i), 1.16, i)
	scene.clear_around([&"Simmental", &"Fir", &"Daisies"], &"Chalets", 7.45)
	scene.thin_on_low([&"Fir", &"Frosted", &"Daisies"])


func _gallery(scene: Scenery, center: int) -> void:
	var rock := G.new()
	var ribs := G.new()
	var path := scene.path
	var wall := Color("#626b88")
	var verge := path.half_width + 4.25
	for i in range(center - 7, center + 7):
		var beam := path.at(i, 0, 11.8)
		var next := path.at(i + 1, 0, 11.8)
		rock.beam(beam, next, 2. * verge + 3.2, 3.7, wall)
		var depth := 4. + 6. * sin((i - center + 7.) * PI / 14.)
		rock.column(beam, depth, verge + 1.38, 3., Color("#a4b1c6"), 7)
		rock.column(beam + Vector3.UP * (depth - 1.), 3.8, 4.4, .67, WHITE, 7)
		for side: int in [-1, 1]:
			var p := path.at(i, side * verge, 0)
			rock.box(p, Vector3(2.67, 24., 2.67), wall)
			rock.beam(p + Vector3.UP * 6.62, beam, .92, .89, WHITE)
			ribs.box(p + Vector3.UP * 3.03, Vector3(2.73, .49, 2.73), RED if i % 2 else WHITE)
		if i % 2 == 0:
			ribs.beam(beam + Vector3.DOWN * 2., next + Vector3.DOWN * 2., .48, .36, HONEY)
	rock.attach(scene.root, "AvalancheGallery")
	ribs.attach(scene.root, "TunnelLights", false, true)


func _peak(scene: Scenery) -> void:
	var alpine := G.new()
	var foot := Vector3(-35., -36., -351.)
	var brow := foot + Vector3(5, 172, 4)
	var summit := brow + Vector3(21, 92, -4)
	alpine.column(foot, 174, 116, 39, Color("#6e7da5"), 8, brow - foot - Vector3.UP * 172)
	alpine.column(brow, 92, 41, 3.8, Color("#e2f7ff"), 8, Vector3(21, 0, -4))
	for i in 9:
		var p := brow + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 9.) * 35
		var a := p + (p - brow) * .9 - Vector3.UP * (42 + i % 3 * 14)
		alpine.sheet(a, p + Vector3(7., 4., 7.), summit, WHITE)
	alpine.attach(scene.root, "PyramidSummit", false)


func _gondolas(scene: Scenery) -> void:
	var cabin := G.new()
	cabin.box(Vector3.DOWN * 2., Vector3(.4, 4., .38), NAVY)
	cabin.box(Vector3.DOWN * 5.82, Vector3(5.36, 4.67, 4.2), RED)
	cabin.box(Vector3.DOWN * 5.26, Vector3(5.48, 2.24, 4.34), NAVY)
	cabin.box(Vector3.DOWN * 3.55, Vector3(5.91, .51, 4.62), WHITE)
	cabin.box(Vector3.DOWN * 7.98, Vector3(5.33, .33, 4.04), NAVY)
	for side: int in [-1, 1]:
		cabin.box(Vector3(side * 1.6, -5.34, 0), Vector3(.22, 2.36, 4.41), WHITE)
	cabin.box(Vector3.DOWN * 7.13, Vector3(1.11, .34, 4.34), WHITE)
	cabin.box(Vector3.DOWN * 7.13, Vector3(.34, 1.11, 4.34), WHITE)
	scene.model(&"CableCars", cabin)
	var wire := G.new()
	var from := Vector3(-16.6, 32., -50.)
	var to := Vector3(65., 64., -43.)
	for top: Vector3 in [from, to]:
		wire.column(top + Vector3.DOWN * 72., 72., 1.55, .69, NAVY, 7)
		wire.box(top + Vector3.DOWN, Vector3(1.7, 2., 8.), NAVY)
	for lane: int in [-1, 1]:
		var offset := Vector3.BACK * lane * 3.
		var last := from + offset
		for i in range(1, 17):
			var t := i / 16.
			var point := from.lerp(to, t) + Vector3.DOWN * sin(t * PI) * 5. + offset
			wire.beam(last, point, .16, .22, NAVY)
			if (lane == 1 and i in [4, 12]) or (lane == -1 and i in [2, 7, 15]):
				scene.place(&"CableCars", point)
			last = point
	wire.attach(scene.root, "LiftTowers")


func _chalet() -> G:
	var home := G.new()
	home.box(Vector3.DOWN, Vector3(10.8, 9.6, 8.76), WHITE)
	home.box(Vector3.UP * 5.4, Vector3(11.4, 3.77, 9.2), TIMBER)
	for sign_x: int in [-1, 1]:
		var p := Vector3(sign_x * 3.26, 8.65, 0)
		var tilt := Basis(Vector3.BACK, sign_x * -.48)
		home.box(p, Vector3(7.7, .91, 11.7), RED, tilt)
		home.box(p + Vector3.UP * .51, Vector3(7.68, .13, 11.69), WHITE, tilt)
		for sign_z: int in [-1, 1]:
			var front := Vector3(0, 7., 4.59 * sign_z)
			home.sheet(front + Vector3.LEFT * 5.85, front + Vector3.RIGHT * 5.85, front + Vector3.UP * 3.26, TIMBER)
			home.box(Vector3(sign_x * 5.2, 3., sign_z * 4.57), Vector3(.35, 9., .35), TIMBER)
	home.box(Vector3(3.68, 8.74, -2.9), Vector3(1.3, 3.65, 1.32), TIMBER)
	for j in 3:
		var x := 3.34 * (j - 1)
		home.box(Vector3(x, 1.71, 0), Vector3(1.8, 3.37 if j == 1 else 1.95, 9.), NAVY)
		home.box(Vector3(x, 5.4, 0), Vector3(2.24, 2.34, 9.47), WHITE)
		home.box(Vector3(x, 5.4, 0), Vector3(1.74, 1.85, 9.6), HONEY)
	home.box(Vector3(0, 3.84, 0), Vector3(12.02, .48, 10.76), NAVY)
	return home


func _pine(cold: bool) -> G:
	var tree := G.new()
	tree.column(Vector3.DOWN * 3., 8., .58, .45, TIMBER, 6)
	for j in 3:
		var p := Vector3.UP * (1.25 + j * 2.35)
		var radius := 3.04 - .6 * j
		tree.column(p, 5., radius, 0., PINE.lightened(j * .044), 7)
		if cold:
			tree.column(p + Vector3.UP * .7, 4.76, radius * .91, .08, WHITE, 7)
	return tree


func _cow() -> G:
	var cow := G.new()
	cow.box(Vector3(0, 1.35, 0), Vector3(1.86, 1.84, 3.56), WHITE)
	cow.box(Vector3(0, 1.65, -.82), Vector3(1.91, 1.34, 1.35), TIMBER)
	cow.box(Vector3(0, 1.7, 1.81), Vector3(1.6, 1.61, 1.29), TIMBER)
	cow.box(Vector3(0, 1.33, 2.46), Vector3(1.43, .79, .52), Color("#ffc3ad"))
	for side: int in [-1, 1]:
		cow.box(Vector3(.45 * side, 2., 2.5), Vector3(.17, .24, .11), NAVY)
		cow.box(Vector3(side, 2.42, 1.89), Vector3(.68, .41, .57), TIMBER)
		cow.column(Vector3(.52 * side, 2.43, 1.86), .46, .22, .05, HONEY, 6)
		for z: float in [-1.15, 1.18]:
			cow.box(Vector3(.63 * side, .15, z), Vector3(.45, 1.13, .48), NAVY)
	return cow


func _flowers() -> G:
	var patch := G.new()
	for i in 8:
		var p := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i) * (.28 * i)
		patch.column(p - Vector3.UP * .38, .79, .06, .05, PINE, 4)
		patch.column(p + Vector3.UP * .41, .21, .23, .28, WHITE if i % 2 else HONEY, 6)
	return patch
