extends RefCounted

const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Terrain := preload("res://client/world/terrain.gd")
const HALO := preload("res://client/world/lanterns.gdshader")

const BARK := Color("#462941")
const WOOD := Color("#a86a53")
const ROOF := Color("#883c61")
const SNOW := Color("#ceddff")
const AMBER := Color("#ffbe51")
const CREAM := Color("#fff5ac")
const PASSES := [181, 365, 491]

var _glow_points := PackedVector3Array()
var _glow_sizes := PackedFloat32Array()


func build(scene: Scenery, land: Terrain) -> void:
	_woodland(scene, land)
	_lights(scene)
	if not scene.path.custom:
		_chalets(scene)
		scene.clear_around([&"Spruces", &"SilverFirs"], &"Lodges", 8.4)
		_bridges(scene)
	_halos(scene)
	scene.thin_on_low([&"Spruces", &"SilverFirs", &"Boulders"])


func _woodland(scene: Scenery, land: Terrain) -> void:
	scene.model(&"Spruces", _fir(false))
	scene.model(&"SilverFirs", _fir(true))
	var stone := Geometry.new()
	stone.column(Vector3.DOWN * 1.3, 2.8, 2.7, 1.6, Color("#5a668f"), 6, Vector3(.75, 0, .24))
	stone.column(Vector3(1.83, -.72, .75), 1.46, 1.35, .9, Color("#63709e"), 5)
	scene.model(&"Boulders", stone)
	var ferns := Geometry.new()
	for j in 8:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 8)
		var across := dir.cross(Vector3.UP) * .28
		ferns.sheet(across, -across, dir * 1.4 + Vector3.UP * (1.32 - (j % 3) * .31), Color("#48a68b"))
	scene.model(&"Ferns", ferns, true)
	var rng := scene.random
	for p in land.outer:
		if p.x < 0 and p.x > -31 and absf(p.z + 60) < 18:
			continue
		var pick := rng.randf()
		if pick < .64:
			var scale := rng.randf_range(.8, 1.85)
			if p.x > 0 and p.x < 73 and p.z > -108 and p.z < -15:
				# Frame the moon above the first climb.
				scale *= .56
			scene.place(&"Spruces" if pick < .46 else &"SilverFirs", p, scale, rng.randf() * TAU)
		elif pick < .76:
			scene.place(&"Boulders", p, rng.randf_range(.9, 3.2), rng.randf() * TAU)
	for p in land.bank:
		if p.x < 0 and absf(p.z + 54) < 17:
			scene.place(&"Ferns", p)
			continue
		var pick := rng.randf()
		if pick < .45:
			scene.place(&"Spruces" if pick < .32 else &"SilverFirs", p, rng.randf_range(.58, 1.23))
		elif pick < .73:
			scene.place(&"Boulders", p, rng.randf_range(.6, 1.42), rng.randf() * TAU)
		else:
			scene.place(&"Ferns", p, rng.randf_range(.44, 1.4))
		if pick > .63:
			for i in 3:
				var glow := p + Vector3(rng.randf_range(-2, 2), rng.randf_range(.6, 3.2), rng.randf_range(-2, 2))
				_point(glow, rng.randf_range(.18, .34))


func _fir(frosted: bool) -> Geometry:
	var tree := Geometry.new()
	var green := Color("#2a827e") if frosted else Color("#125554")
	tree.band(Vector3.DOWN * 1.8, 7.3, .51, .22, BARK, 5)
	tree.column(Vector3.UP * 1.65, 5.65, 3.1, 0, green.darkened(.15), 7)
	tree.column(Vector3.UP * 4.28, 5.33, 2.65, 0, green, 7)
	tree.column(Vector3.UP * 6.66, 4.94, 1.96, 0, green.lightened(.11), 7)
	if frosted:
		tree.column(Vector3.UP * 9.4, 2.42, .98, 0, SNOW, 7)
	return tree


func _lights(scene: Scenery) -> void:
	var posts := Geometry.new()
	var glass := Geometry.new()
	var ink := Color("#282042")
	posts.column(Vector3.DOWN * 12, 17.65, .16, .145, BARK, 6)
	posts.box(Vector3(-.66, 5.5, 0), Vector3(2.1, .19, .21), WOOD)
	posts.beam(Vector3(0, 4.65, 0), Vector3(-.79, 5.5, 0), .14, .14, WOOD)
	posts.column(Vector3(-1.4, 5.17, 0), .34, .05, .05, ink, 5)
	posts.column(Vector3(-1.4, 4.96, 0), .24, .65, .15, BARK, 8)
	posts.column(Vector3(-1.4, 3.6, 0), .22, .41, .48, ink, 8)
	glass.column(Vector3(-1.4, 3.82, 0), .27, .4, .55, AMBER, 8)
	glass.band(Vector3(-1.4, 4.09, 0), .63, .55, .55, CREAM, 8)
	glass.column(Vector3(-1.4, 4.72, 0), .24, .55, .39, AMBER, 8)
	scene.model(&"LampPosts", posts)
	scene.model(&"Lanterns", glass, false, true)
	scene.breakable(&"Lanterns", "sign")
	for index in range(4, scene.path.count - 3, 4):
		if index == 12 or scene.path.is_gap(index, 5):
			continue
		var side := 1 if index % 8 == 0 else -1
		var outward := scene.path.right[index] * side
		var foot := scene.path.at(index, side * (scene.path.half_width + 5.1))
		if scene.path.custom and (scene.path.viaduct(index) or scene.path.near_crossing(index, 10)
			or (not scene.path.tunnels.is_empty() and scene.path.tunnels[index]) or not scene.path.fits(foot, 1.8)):
			continue
		var yaw := atan2(-outward.z, outward.x)
		scene.place(&"LampPosts", foot, 1, yaw)
		scene.place(&"Lanterns", foot, 1, yaw)
		_point(foot - outward * 1.41 + Vector3.UP * 4.43, 5.12)
	if not scene.path.custom:
		_strings(scene)


func _strings(scene: Scenery) -> void:
	var garland := Geometry.new()
	for index: int in [13, 40, 70, 138, 159, 214, 281, 301, 337, 401, 435, 468, 516, 552, 606]:
		if scene.path.is_gap(index, 14):
			continue
		var p := scene.path.at(index, 0, 1.9)
		var right := scene.path.right[index]
		for side: int in [-1, 1]:
			garland.column(p + right * side * 10.1 + Vector3.DOWN * 11, 20.25, .18, .14, BARK, 6)
		var previous := p - right * 10.1 + Vector3.UP * 9.1
		for j in range(1, 15):
			var next := p + right * (j / 7.0 - 1) * 10.1
			next.y += 9.1 - 1.38 * sin(j * PI / 14)
			garland.beam(previous, next, .065, .065, BARK)
			var bulb := (previous + next) * .5 + Vector3.DOWN * .29
			garland.column(bulb, .35, .14, .19, AMBER if j % 2 else CREAM, 6)
			_point(bulb + Vector3.UP * .1, 1.48)
			previous = next
	garland.attach(scene.root, "LanternStrings", false, true)


func _point(p: Vector3, radius: float) -> void:
	_glow_points.append(p)
	_glow_sizes.append(radius)


func _halos(scene: Scenery) -> void:
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.mesh = QuadMesh.new()
	var poses: Array[Transform3D] = []
	var custom := PackedColorArray()
	for i in _glow_points.size():
		poses.append(Transform3D(Basis.IDENTITY, _glow_points[i]))
		var size := _glow_sizes[i]
		custom.append(Color(size, scene.random.randf() * TAU, 1.0 if size < 1 else 0.0))
	Scenery.fill_batch(sprites, poses, custom)
	var layer := MultiMeshInstance3D.new()
	layer.name = "LanternGlow"
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.multimesh = sprites
	var light := ShaderMaterial.new()
	light.shader = HALO
	layer.material_override = light
	scene.detail.add_child(layer)


func _chalets(scene: Scenery) -> void:
	var homes := Geometry.new()
	var windows := Geometry.new()
	homes.box(Vector3(0, -3.85, 0), Vector3(11.6, 18, 8.8), WOOD)
	for side: int in [-1, 1]:
		var ridge := Vector3(0, 10.5, 0)
		var eave := Vector3(side * 6.9, 4.32, 0)
		homes.beam(ridge, eave, 10.9, .75, ROOF)
		homes.beam(ridge + Vector3.UP * .45, eave + Vector3.UP * .45, 11, .28, SNOW)
		homes.sheet(Vector3(-5.8, 5, side * 4.4), Vector3(5.8, 5, side * 4.4), Vector3(0, 10.35, side * 4.4), WOOD)
		homes.box(Vector3(5 * side, 1.5, 0), Vector3(.42, 8, 9.2), BARK)
	for x in [-3, 0, 3]:
		windows.box(Vector3(x, 2.75, 0), Vector3(1.96, 2.42, 8.95), AMBER)
		homes.box(Vector3(x, 2.75, 0), Vector3(.15, 2.45, 9.1), BARK)
	windows.box(Vector3(0, 6.68, 0), Vector3(2.16, 1.9, 8.95), CREAM)
	homes.box(Vector3(0, 6.68, 0), Vector3(.16, 2.0, 9.1), BARK)
	homes.box(Vector3(0, 6.68, 0), Vector3(2.3, .16, 9.1), BARK)
	homes.box(Vector3(0, 2.75, 0), Vector3(11.6, .18, 9.1), BARK)
	homes.box(Vector3(2.86, 8.66, -.48), Vector3(1.32, 5.1, 1.45), BARK)
	scene.model(&"Lodges", homes)
	scene.model(&"Windows", windows, false, true)
	for slot: Vector2i in [
		Vector2i(19, -1), Vector2i(77, 1), Vector2i(150, 1), Vector2i(225, 1),
		Vector2i(312, 1), Vector2i(391, 1), Vector2i(441, -1), Vector2i(538, -1),
	]:
		var p := scene.path.at(slot.x, slot.y * 21.0)
		if not scene.path.fits(p, 10.) or scene.path.is_gap(slot.x, 12):
			continue
		var facing := -scene.path.forward(slot.x) - scene.path.right[slot.x] * slot.y
		var yaw := atan2(facing.x, facing.z)
		scene.place(&"Lodges", p, 1, yaw)
		scene.place(&"Windows", p, 1, yaw)


func _bridges(scene: Scenery) -> void:
	var timber := Geometry.new()
	for side: int in [-1, 1]:
		var x := side * 9.75
		timber.beam(Vector3(0, 10, 0), Vector3(11 * side, 6.54, 0), 30, .6, ROOF)
		timber.box(Vector3(x, 6.48, 0), Vector3(.72, .64, 30), WOOD)
		for z in range(-14, 15, 7):
			timber.box(Vector3(x, -2.5, z), Vector3(.84, 18.82, .82), WOOD)
			timber.beam(Vector3(x, 4.56, z), Vector3(x * .88, 6.46, z), .46, .46, BARK)
	for z in range(-14, 15, 7):
		timber.box(Vector3(0, 6.55, z), Vector3(19.55, .45, .56), BARK)
		timber.box(Vector3(0, 8, z), Vector3(.46, 3.42, .56), BARK)
	var mesh := timber.mesh()
	for index: int in PASSES:
		# The footprint is 30 m long. Both ends must stay on this straight.
		if scene.path.is_gap(index, 17) or scene.path.forward(index - 6).dot(scene.path.forward(index + 6)) < .999:
			continue
		var bridge := MeshInstance3D.new()
		bridge.name = "CoveredPass"
		bridge.mesh = mesh
		bridge.position = scene.path.at(index, 0, 3.25)
		bridge.basis = Basis.looking_at(scene.path.at(index + 3) - scene.path.at(index - 3))
		scene.root.add_child(bridge)
