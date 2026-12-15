extends RefCounted
## Two mountain roads. Spring has a ropeway and groves of flowering cherry
## trees. The snowy pass faces a volcano with a five-floor pagoda below it.
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const WEATHER := preload("res://client/world/flurries.gdshader")
const RED := Color("#e33118")
const INK := Color("#31243e")
const WHITE := Color("#fff6d9")
const SNOW := Color("#edfaff")
const GOLD := Color("#ffbf43")
const SLATE := Color("#38405c")
const TRUNK := Color("#593047")
const TORII := &"VermilionGates"


func build(scene: Scenery, terrain: Terrain) -> void:
	var winter := scene.path.id == "fuji"
	_forest(scene, terrain, winter)
	_shrines(scene, winter)
	if winter:
		_volcano(scene)
	else:
		_ropeway(scene)
	_weather(scene, winter)


func _forest(scene: Scenery, terrain: Terrain, winter: bool) -> void:
	var rng := scene.random
	var trees: Array[StringName] = []
	if winter:
		trees = [&"WinterPine", &"SnowCedar"]
		scene.model(trees[0], _cedar(Color("#247496"), true))
		scene.model(trees[1], _cedar(Color("#1f636e"), false))
	else:
		trees = [&"PinkBlossoms", &"WhiteBlossoms", &"Plum"]
		scene.model(trees[0], _cherry(Color("#ff89ba")))
		scene.model(trees[1], _cherry(Color("#ffdbeb")))
		scene.model(trees[2], _cherry(Color("#f54c8b")))
	# The first turn opens a window on the summit. The others put the
	# canopy on both sides of each switchback, well outside the shoulders.
	for band in [terrain.bank, terrain.outer]:
		for p: Vector3 in band:
			var edge := absf(p.x) < 20. and p.z < 80. and p.z > -131.
			if winter and edge and p.x > 0. and p.z < -26.:
				continue
			if not edge and rng.randf() > (.50 if winter else .42):
				continue
			var scale := rng.randf_range(.76, 1.26) if not edge else rng.randf_range(.83, 1.14)
			if not winter and p.x < 0. and p.z < 0.:
				scale *= 1.15
			var pick := rng.randf()
			var tree := 0 if pick < .51 else (1 if winter or pick < .82 else 2)
			scene.place(trees[tree], p, scale, rng.randf() * TAU)
	scene.thin_on_low(trees)


func _cherry(tint: Color) -> Geometry:
	var tree := Geometry.new()
	tree.band(Vector3.DOWN * 2., 5.5, .59, .42, TRUNK, 5, Vector3(.45, 0, .21))
	for i in 4:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.1)
		var reach := 2.51 if i < 3 else .36
		var height: float = 6.13 + [.24, -.47, .71, 2.49][i]
		var p := axis * reach + Vector3.UP * height
		var joint := Vector3(.45, 3.1, .21)
		tree.band(joint, 0., .37, .23, TRUNK, 4, p - joint)
		var width := 3.27 if i < 3 else 3.66
		for j in 5:
			var a := Vector3.RIGHT.rotated(Vector3.UP, -TAU * j / 5.) * width
			var b := a.rotated(Vector3.UP, -TAU / 5.)
			var cap := p + Vector3.UP * width * .72
			var paint := tint.lightened(.052 * i)
			tree.tri(p + a, p + Vector3.DOWN * 1.82, p + b, tint.darkened(.15))
			tree.quad(p + a, p + b, cap + b * .56, cap + a * .56, paint)
			tree.tri(cap, cap + a * .56, cap + b * .56, paint)
	return tree


func _cedar(tint: Color, frost: bool) -> Geometry:
	var tree := Geometry.new()
	tree.band(Vector3.DOWN * 2., 7.6, .59, .34, TRUNK, 5)
	for i in 4:
		var p := Vector3.UP * (1.8 + 2.4 * i)
		var radius := 3.26 - i * .46
		var rise := 5.1 - .33 * i
		tree.column(p, rise, radius, 0., tint, 6)
		if frost or i > 1:
			tree.column(p + Vector3.UP * .69, rise - .26, radius * .97, 0., SNOW, 6)
	return tree


func _shrines(scene: Scenery, snow: bool) -> void:
	var gate := Geometry.new()
	for side: int in [-1, 1]:
		gate.column(Vector3(8.6 * side, -15., 0.), 26., .73, .55, RED, 8)
		gate.column(Vector3(8.6 * side, -2., 0.), 3., .81, .8, INK, 8)
		gate.box(Vector3(8.6 * side, 10., 0.), Vector3(1.55, 1., 1.41), RED)
		gate.beam(Vector3(8.7 * side, 11.8, 0.), Vector3(12.34 * side, 12.42, 0.), 1.8, .74, INK)
		if snow:
			gate.beam(Vector3(8.7 * side, 12.26, 0.), Vector3(12.34 * side, 12.88, 0.), 1.84, .28, SNOW)
	gate.box(Vector3.UP * 8.8, Vector3(20.6, .8, .71), RED)
	gate.box(Vector3.UP * 11.1, Vector3(22.6, 1.08, 1.36), RED)
	gate.box(Vector3.UP * 11.88, Vector3(17.5, .74, 1.8), INK)
	if snow:
		gate.box(Vector3.UP * 12.33, Vector3(17.5, .28, 1.84), SNOW)
	gate.box(Vector3(0, 9.9, .63), Vector3(1.91, 2.6, .39), GOLD)
	gate.box(Vector3(0, 9.9, .72), Vector3(1.54, 2.26, .39), INK)
	gate.box(Vector3(0, 9.9, .8), Vector3(.66, .66, .42), GOLD, Basis(Vector3.BACK, PI / 4))
	scene.model(TORII, gate)
	var indices := [30, 75, 154, 261, 297, 494, 567, 579, 591, 690] if snow else [9, 153, 161, 169, 377, 466, 533, 593, 604]
	for i: int in indices:
		if not scene.path.is_gap(i, 5):
			var facing := -scene.path.forward(i)
			scene.place(TORII, scene.path.at(i), 1., atan2(facing.x, facing.z))
	var pagoda := _pagoda(5 if snow else 3, snow)
	scene.model(&"Pagodas", pagoda)
	if snow:
		scene.place(&"Pagodas", Vector3(31., 2., -86.), 1.24, -.72)
		scene.place(&"Pagodas", Vector3(-76., 47., -198.), .97, 1.07)
		scene.place(&"Pagodas", Vector3(-216., 11., 202.), .87, -1.86)
		scene.clear_around([&"WinterPine", &"SnowCedar"], &"Pagodas", 15.)
	else:
		scene.place(&"Pagodas", Vector3(36., 26., -27.), 1.22, -.61)
		scene.place(&"Pagodas", Vector3(-75., 41., -149.), 1.38, .78)
		scene.place(&"Pagodas", Vector3(225., 20., 173.), .92, 2.68)
		scene.clear_around([&"PinkBlossoms", &"WhiteBlossoms", &"Plum"], &"Pagodas", 14.)
	_lanterns(scene)


func _pagoda(levels: int, snowy: bool) -> Geometry:
	var temple := Geometry.new()
	temple.box(Vector3.DOWN * 30., Vector3(16., 60., 16.), SLATE)
	temple.box(Vector3.UP * .35, Vector3(17., .76, 17.), SNOW if snowy else WHITE)
	for level in levels:
		var y := 1. + level * 5.3
		var size := 12. - level * 1.18
		temple.box(Vector3.UP * (y + 1.9), Vector3(size, 4.7, size), RED)
		for side: int in [-1, 1]:
			for i in range(-2, 3):
				var slot := i * size * .18
				temple.box(Vector3(slot, y + 2.3, (size * .5 + .02) * side), Vector3(size * .136, 2.7, .13), WHITE)
				temple.box(Vector3((size * .5 + .02) * side, y + 2.3, slot), Vector3(.13, 2.7, size * .136), WHITE)
		temple.box(Vector3.UP * (y + 1.), Vector3(size * 1.15, .74, size * 1.15), RED)
		temple.box(Vector3.UP * (y + 3.85), Vector3(size + 2.3, .64, size + 2.3), GOLD)
		# Rising corners and shallow concave eaves give each floor its silhouette.
		var radius := size * .5 + 3.06
		for wall in 4:
			var normal := Vector3.BACK.rotated(Vector3.UP, wall * PI * .5)
			var across := Vector3.UP.cross(normal)
			var mid := Vector3.UP * (y + 4.11)
			var cap := mid + Vector3.UP * 2.6 + normal * .42 * radius
			for k in range(-3, 3):
				var u := k / 3.
				var v := (k + 1.) / 3.
				var a := mid + (normal + across * u) * radius + Vector3.UP * u * u
				var b := mid + (normal + across * v) * radius + Vector3.UP * v * v
				var c := cap + across * radius * .42 * v
				var d := cap + across * radius * .42 * u
				temple.quad(a, d, c, b, SNOW if snowy else SLATE)
				temple.quad(b, c, d, a, INK)
				temple.beam(a, b, .37, .65, SLATE)
	var top := Vector3.UP * (levels * 5.3 + 1.93)
	temple.column(top, 2.76, 4.2, .71, SNOW if snowy else SLATE, 8)
	temple.column(top + Vector3.UP * 1.8, 6.34, .4, .21, GOLD)
	for i in 4:
		temple.column(top + Vector3.UP * (3. + i * .68), .31, 1.16 - i * .12, .67, GOLD)
	return temple


func _lanterns(scene: Scenery) -> void:
	var lantern := Geometry.new()
	lantern.column(Vector3.DOWN * 12., 15., .35, .29, SLATE, 6)
	lantern.box(Vector3.UP * 2.74, Vector3(1.32, .4, 1.32), INK)
	lantern.box(Vector3.UP * 3.3, Vector3(.84, .76, .84), GOLD)
	lantern.column(Vector3.UP * 3.67, .59, 1.36, .25, SLATE, 4)
	lantern.column(Vector3.UP * 4.2, .4, .29, .08, INK, 6)
	scene.model(&"StoneLanterns", lantern, true)
	for i in range(6, scene.path.count, 10):
		if scene.path.is_gap(i, 5):
			continue
		for side: int in [-1, 1]:
			scene.place(&"StoneLanterns", scene.path.at(i, 8.64 * side), 1., i * .79)


func _volcano(scene: Scenery) -> void:
	# Individual snowy spurs reach lower into the gullies below the summit.
	var mountain := Geometry.new()
	var rings := [
		Vector2(321, 0), Vector2(196, 50), Vector2(124, 104),
		Vector2(101, 129), Vector2(57, 176), Vector2(31, 205),
	]
	var colors := [Color("#617cb2"), Color("#5474b5"), Color("#5e84bb"), Color("#d1e7f8"), SNOW]
	for i in 48:
		var lo := _ridge(i, rings)
		var hi := _ridge(i + 1, rings)
		for k in colors.size():
			var tint: Color = colors[k]
			if i % 2 == 0:
				tint = tint.darkened(.076)
			if k == 2 and i % 3 == 0:
				tint = Color("#b6d5eb")
			mountain.quad(lo[k], hi[k], hi[k + 1], lo[k + 1], tint)
		mountain.tri(Vector3.UP * 205., lo[-1], hi[-1], SNOW)
	var peak := mountain.attach(scene.root, "Summit", false)
	peak.position = Vector3(-57., -16., -451.)


func _ridge(index: int, rings: Array) -> PackedVector3Array:
	var p := PackedVector3Array()
	var i := index % 48
	var normal := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 48.)
	var variation := .038 * sin(i * 4.27)
	for k in rings.size():
		var width := 1. + variation
		var y: float = rings[k].y
		if k == 3:
			y += sin(i * 1.8) * 17.
			width -= sin(i * 1.8) * .154
		elif k == 5:
			y += sin(i * .93) * 2.6
		p.append(normal * rings[k].x * width + Vector3.UP * y)
	return p


func _ropeway(scene: Scenery) -> void:
	var rail := Geometry.new()
	var start := Vector3(-82., 45., -25.)
	var end := Vector3(182., 106., -129.)
	rail.beam(start, end, .21, .21, INK)
	for p: Vector3 in [start, start.lerp(end, .52), end]:
		rail.beam(p, p + Vector3.DOWN * 65., 1.13, 1.13, SLATE)
		rail.box(p, Vector3(2., 1., 6.), RED)
	for t: float in [.13, .35, .69, .9]:
		var p := start.lerp(end, t)
		rail.box(p + Vector3.DOWN * 1.45, Vector3(.53, 3., .52), INK)
		rail.box(p + Vector3.DOWN * 4., Vector3(5.85, 3.96, 4.24), RED)
		rail.box(p + Vector3.DOWN * 3.46, Vector3(6., 1.96, 4.4), Color("#265676"))
		rail.box(p + Vector3.DOWN * 2., Vector3(6.43, .45, 4.75), WHITE)
		rail.box(p + Vector3.DOWN * 3.46, Vector3(.2, 2., 4.48), RED)
	rail.attach(scene.root, "MountainRopeway", false)


func _weather(scene: Scenery, winter: bool) -> void:
	var flakes := MultiMesh.new()
	flakes.transform_format = MultiMesh.TRANSFORM_3D
	flakes.mesh = QuadMesh.new()
	var poses: Array[Transform3D] = []
	var custom := PackedColorArray()
	var rand := scene.random
	for i in (2100 if winter else 1200):
		poses.append(Transform3D(Basis.IDENTITY, Vector3(rand.randf() * 52., rand.randf() * 21., rand.randf() * 52.)))
		custom.append(Color(rand.randf(), rand.randf(), rand.randf(), rand.randf()))
	Scenery.fill_batch(flakes, poses, custom)
	var node := MultiMeshInstance3D.new()
	node.name = "SnowFlurries" if winter else "SakuraPetals"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = flakes
	node.custom_aabb = AABB(Vector3(-500., -50., -500.), Vector3(1000., 350., 1000.))
	var material := ShaderMaterial.new()
	material.shader = WEATHER
	material.set_shader_parameter("snow", winter)
	node.material_override = material
	# Particle density is independent from the roadside detail preset.
	scene.root.add_child(node)
