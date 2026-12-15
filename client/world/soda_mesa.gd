extends RefCounted

const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")

const RUST := Color("#b34236")
const RED := Color("#de6135")
const SAND := Color("#fba350")
const CLAY := Color("#e4753b")
const POPPY := Color("#fc3451")
const LEMON := Color("#ffce35")
const IVORY := Color("#fff3cf")
const BLUE := Color("#283552")
const AQUA := Color("#1ecabf")

var _arch_feet := PackedVector3Array()


func build(scene: Scenery, land: Terrain) -> void:
	for i: int in [35, 198, 395]:
		if scene.path.custom or scene.path.is_gap(i, 17):
			continue
		var left := scene.path.at(i, -20)
		var right := scene.path.at(i, 20)
		if scene.path.fits(left, 9) and scene.path.fits(right, 9):
			_rock_arch(scene, i)
			_arch_feet.append(left)
			_arch_feet.append(right)
	if not scene.path.custom:
		_soda_stop(scene)
	_balloons(scene)
	scene.model(&"Buttes", _butte())
	scene.model(&"Saguaro", _cactus())
	if not scene.path.custom:
		scene.place(&"Saguaro", Vector3(17.5, -3.25, -33), 1.25, -.54)
		scene.place(&"Saguaro", Vector3(-15, -2.52, -59), 1.62, .4)
	scene.model(&"Agave", _agave(), true)
	var sandstone := Geometry.new()
	sandstone.column(Vector3.DOWN * 1.4, 2.8, 2.55, 1.65, RED, 6, Vector3(.4, 0, .3))
	sandstone.column(Vector3(-1.7, -.8, 0), 1.7, 1.3, 1.1, CLAY, 5)
	scene.model(&"Sandstone", sandstone)
	var rng := scene.random
	for p in land.outer:
		var clear := scene.path.clearance(p, scene.path.nearest(p))
		if _reserved(p):
			continue
		var pick := rng.randf()
		if pick < .094 and clear > 15:
			var scale := minf((clear - 4.) / 11.5, rng.randf_range(.67, 2.4))
			scene.place(&"Buttes", p, scale, rng.randf() * TAU)
		elif pick < .225:
			scene.place(&"Sandstone", p, rng.randf_range(.8, 2.7), rng.randf() * TAU)
		elif pick < .32:
			scene.place(&"Saguaro", p, rng.randf_range(.7, 1.6), rng.randf() * TAU)
	for p in land.bank:
		if _reserved(p):
			continue
		var pick := rng.randf()
		if pick < .235:
			scene.place(&"Saguaro", p, rng.randf_range(.57, 1.36), rng.randf() * PI)
		elif pick < .44:
			scene.place(&"Sandstone", p, rng.randf_range(.38, 1.26), rng.randf() * TAU)
		else:
			scene.place(&"Agave", p, rng.randf_range(.54, 1.23), rng.randf() * TAU)
	scene.clear_around([&"Saguaro"], &"Buttes", 8.1)
	scene.thin_on_low([&"Sandstone", &"Saguaro"])


func _reserved(p: Vector3) -> bool:
	# Keep the first vista and the sandstone arches clear of scattered props.
	if p.x > 0 and p.x < 42 and p.z > -115 and p.z < -20:
		return true
	for foot in _arch_feet:
		if p.distance_squared_to(foot) < 15.0 * 15.0:
			return true
	return false


func _butte() -> Geometry:
	var formation := Geometry.new()
	formation.band(Vector3.DOWN * 6, 11, 11, 7.4, RUST, 7, Vector3(.9, 0, 0))
	formation.band(Vector3(.9, 5, 0), 3.5, 7.4, 6.9, RED, 7)
	formation.band(Vector3(.9, 8.5, 0), 1.5, 6.9, 6.6, SAND, 7)
	formation.band(Vector3(.9, 10, 0), 7, 6.6, 6.2, CLAY, 7, Vector3(-.6, 0, 0))
	formation.band(Vector3(.3, 17, 0), 2.8, 6.2, 6.28, RED, 7)
	formation.column(Vector3(.3, 19.8, 0), 1.33, 6.28, 5.94, SAND, 7)
	formation.band(Vector3(-4.34, -5, 3), 11, 6, 3.4, RED, 6)
	formation.band(Vector3(-4.34, 6, 3), 8, 3.4, 3.1, RUST, 6)
	formation.column(Vector3(-4.34, 14, 3), 1, 3.1, 3.14, CLAY, 6)
	return formation


func _cactus() -> Geometry:
	var plant := Geometry.new()
	var teal := Color("#139472")
	var jade := Color("#35bc77")
	plant.band(Vector3.DOWN * 6, 11.1, .42, .6, teal, 7)
	plant.column(Vector3.UP * 5.1, .34, .6, .37, jade, 7)
	for side: int in [-1, 1]:
		var origin := Vector3(0, 1.96 + side * .54, 0)
		plant.box(origin + Vector3.RIGHT * side * .8, Vector3(1.62, .65, .69), teal)
		plant.column(origin + Vector3(1.55 * side, -.31, 0), 2.02, .39, .42, jade, 7)
		plant.column(origin + Vector3(1.55 * side, 1.71, 0), .32, .42, .19, teal, 7)
	plant.column(Vector3.UP * 5.44, .42, .15, .48, POPPY, 6)
	plant.column(Vector3.UP * 5.83, .21, .2, .15, LEMON, 6)
	return plant


func _agave() -> Geometry:
	var plant := Geometry.new()
	for i in 11:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 11)
		var side := axis.cross(Vector3.UP)
		var tip := axis * (1.22 - (i % 3) * .28) + Vector3.UP * (.7 + .54 * (i % 3))
		plant.sheet(side * .3 + Vector3.DOWN * .23, -side * .3, tip, Color("#678077") if i % 2 else Color("#8fc47a"))
	return plant


func _rock_arch(scene: Scenery, index: int) -> void:
	var gate := Geometry.new()
	for side: int in [-1, 1]:
		var base := Vector3(19.8 * side, -4, 0)
		gate.column(base + Vector3.DOWN * 15, 25, 8.3, 7.3, RUST, 7)
		gate.column(base + Vector3.UP * 10, 2.3, 7.38, 7.1, SAND, 7)
		gate.column(base + Vector3.UP * 12.3, 5.5, 7.2, 6.8, CLAY, 7)
		gate.column(base + Vector3(6 * side, 0, -2), 22, 5.6, 3.7, RED, 6)
		gate.column(base + Vector3(6 * side, 22, -2), 2.5, 4.1, 3.65, SAND, 6)
	# Each profile gives horizontal position, soffit, crest and depth. The
	# narrowing middle leaves at least 8 m of headroom over both lanes.
	var sections: Array[Vector4] = [
		Vector4(-25, 9, 17, 5), Vector4(-16, 6, 21, 6), Vector4(-11, 10, 20, 5.4),
		Vector4(-7, 12.6, 19, 4.6), Vector4(2, 13.4, 18.4, 4), Vector4(8, 12.4, 20.8, 5),
		Vector4(13, 8, 19.5, 6.1), Vector4(17, 7, 18.3, 6.5), Vector4(25, 9, 17, 4.8),
	]
	for i in range(1, sections.size()):
		var a := sections[i - 1]
		var b := sections[i]
		var near_a := Vector3(a.x, a.y, a.w)
		var near_b := Vector3(b.x, b.y, b.w)
		var far_a := Vector3(a.x, a.y, -a.w)
		var far_b := Vector3(b.x, b.y, -b.w)
		gate.quad(near_a, near_b, far_b, far_a, RUST)
		for band in 3:
			var high_a := Vector3(a.x, a.z - (2 - band) * 1.38, a.w)
			var high_b := Vector3(b.x, b.z - (2 - band) * 1.38, b.w)
			var back_a := Vector3(a.x, high_a.y, -a.w)
			var back_b := Vector3(b.x, high_b.y, -b.w)
			var color: Color = [CLAY, RED, SAND][band]
			gate.quad(near_a, high_a, high_b, near_b, color)
			gate.quad(far_b, back_b, back_a, far_a, color)
			near_a = high_a
			near_b = high_b
			far_a = back_a
			far_b = back_b
		gate.quad(far_a, far_b, near_b, near_a, SAND)
	var node := gate.attach(scene.root, "SandstoneArch")
	node.position = scene.path.at(index)
	node.basis = Basis.looking_at(scene.path.at(index + 2) - scene.path.at(index - 2))


func _soda_stop(scene: Scenery) -> void:
	var stall := Geometry.new()
	stall.box(Vector3(0, -2, 0), Vector3(15, 14.4, 8), IVORY)
	stall.box(Vector3(0, 1.35, 0), Vector3(15.1, 4.7, 8.2), BLUE)
	stall.box(Vector3(0, -1.25, 0), Vector3(15.3, .55, 8.4), AQUA)
	for x: float in [-7, -3.5, 0, 3.5, 7]:
		stall.box(Vector3(x, 1.65, 4.21), Vector3(.36, 5.5, .3), AQUA)
	for i in range(-8, 9):
		stall.box(Vector3(i, 4.5, 4.65), Vector3(1, .96, 2.2), IVORY if i % 2 else POPPY)
	stall.box(Vector3(0, 5.52, 0), Vector3(17.4, 1.1, 10.5), AQUA)
	# A smiling soda cup crowns the roadside refreshment stand.
	stall.column(Vector3.UP * 6, 9.2, 3.8, 4.9, POPPY, 16)
	stall.column(Vector3.UP * 15.2, .88, 5.38, 5.12, IVORY, 16)
	stall.column(Vector3.UP * 16.08, .6, 4.8, 4.38, IVORY, 16)
	for i in 5:
		stall.column(Vector3(.16 * i, 16.6 + i * .85, 0), .85, .42, .42, POPPY if i % 2 else IVORY, 7, Vector3(.16, 0, 0))
	stall.beam(Vector3(.76, 20.7, 0), Vector3(4, 22.5, 0), .82, .82, AQUA)
	for side: int in [-1, 1]:
		stall.box(Vector3(side * 1.8, 11.56, 4.08), Vector3(.66, 1.58, .72), BLUE)
		stall.box(Vector3(side * 1.8, 11.92, 4.46), Vector3(.25, .29, .07), IVORY)
		stall.box(Vector3(side * 2.46, 10.53, 3.55), Vector3(.9, .47, .55), LEMON)
		stall.beam(Vector3(.82 * side, 10.31, 4.28), Vector3(.29 * side, 9.88, 4.36), .28, .29, BLUE)
	stall.box(Vector3(0, 9.9, 4.32), Vector3(.67, .3, .25), BLUE)
	var shop := stall.attach(scene.root, "SodaStand")
	shop.position = Vector3(24, .5, -56)
	shop.rotation.y = -.68


func _balloons(scene: Scenery) -> void:
	var shapes := Geometry.new()
	var profile: Array[Vector2] = [
		Vector2(1, 3), Vector2(3.5, 6), Vector2(6.35, 10), Vector2(6.6, 13),
		Vector2(5.55, 16), Vector2(3.5, 18), Vector2(0, 18.8),
	]
	for i in 12:
		var a := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 12)
		var b := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / 12)
		for k in range(1, profile.size()):
			var lo := profile[k - 1]
			var hi := profile[k]
			var tint: Color = [POPPY, IVORY, AQUA, LEMON][i % 4]
			shapes.quad(
				a * lo.x + Vector3.UP * lo.y, b * lo.x + Vector3.UP * lo.y,
				b * hi.x + Vector3.UP * hi.y, a * hi.x + Vector3.UP * hi.y, tint
			)
	shapes.box(Vector3.UP * .74, Vector3(2.16, 1.48, 2.16), RUST)
	for x: int in [-1, 1]:
		shapes.column(Vector3(x, 1.4, 0), 2.7, .105, .105, BLUE, 5)
	scene.model(&"Balloons", shapes, false, true)
	for p: Vector3 in [
		Vector3(-23, 63, -167), Vector3(106, 42, -127), Vector3(-202, 41, -227),
		Vector3(-322, 67, 135), Vector3(-153, 48, 32), Vector3(52, 29, 64),
		Vector3(-156, 56, 226), Vector3(-385, 61, -68), Vector3(-98, 58, -21),
	]:
		var near := scene.path.nearest(p)
		p.y = maxf(p.y, scene.path.points[near].y + 24.0)
		scene.place(&"Balloons", p, scene.random.randf_range(.78, 1.31))
