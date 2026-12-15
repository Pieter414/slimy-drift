extends RefCounted
## A switchback circuit coiling around a volcanic cone. The falling
## cinders stay inside the crater so the racing line stays readable.
const Scenery := preload("res://client/world/scenery.gd")
const Geometry := preload("res://client/world/geometry.gd")
const Terrain := preload("res://client/world/terrain.gd")
const ERUPTION := preload("res://client/world/eruption.gdshader")
const CORE := Vector3(115., 0., -8.)
const BASALT := Color("#332442")
const WARM := Color("#853756")
const LAVA := Color("#fc5b21")
const LIGHT := Color("#ffec6a")


func build(scene: Scenery, terrain: Terrain) -> void:
	_cone(scene)
	_eruption(scene)
	_models(scene)
	var rng := scene.random
	for p in terrain.bank:
		if p.distance_to(CORE) < 35.:
			continue
		if rng.randf() < .38:
			var height := rng.randf_range(.48, 1.59)
			scene.place_scaled(&"Pillars", p, Vector3(1., height, 1.), rng.randf_range(0, TAU))
			scene.place_scaled(&"HotSeams", p, Vector3(1., height, 1.))
		else:
			scene.place(&"Cinders", p, rng.randf_range(.48, 1.27), rng.randf_range(0, TAU))
	for p in terrain.outer:
		if Vector2(p.x - CORE.x, p.z - CORE.z).length() < 60.:
			continue
		if rng.randf() < .22:
			scene.place(&"Crown", p, rng.randf_range(.61, 1.91), p.x)
		elif rng.randf() < .44:
			scene.place(&"Cinders", p, rng.randf_range(.97, 2.16), p.z)
	for k in 32:
		var point := CORE + Vector3(360. * cos(k * .66), -14, 365. * sin(k * .66))
		if scene.path.fits(point, 23.):
			scene.place(&"Crown", point, rng.randf_range(1.6, 3.2), k)
	scene.thin_on_low([&"Cinders", &"Crown"])


func _models(scene: Scenery) -> void:
	var rising := Geometry.new()
	rising.column(Vector3.DOWN * 8., 17., 2.8, 2., BASALT, 6)
	rising.column(Vector3.UP * 9., 3., 2., 1.62, WARM, 6)
	rising.column(Vector3(1.2, -4., 1.6), 11., 1.8, 1.44, WARM, 6)
	rising.column(Vector3(-1.6, -5., -.4), 13., 1.3, 1.17, Color("#512945"), 6)
	scene.model(&"Pillars", rising)
	var glow := Geometry.new()
	glow.column(Vector3.UP * 8.86, .39, 2.05, 2.07, LAVA, 10)
	glow.column(Vector3.UP * 12.02, .13, 1.32, 1.3, LIGHT, 7)
	scene.model(&"HotSeams", glow, false, true)
	var rocks := Geometry.new()
	rocks.column(Vector3.DOWN * 1.73, 3.75, 2.75, 1.61, BASALT, 5, Vector3.LEFT * .7)
	rocks.column(Vector3(1.4, -1.6, .3), 2.62, 1.87, .69, WARM, 5)
	rocks.column(Vector3(-.58, 1.62, .2), .7, 1.53, .91, LAVA, 6)
	scene.model(&"Cinders", rocks)
	var crown := Geometry.new()
	for i in 5:
		var origin := Vector3(sin(i * 4.7) * 3., -4., cos(i * 4.7) * 3.)
		var height := 12. + 4. * i
		var tip := Vector3(origin.x, 0, origin.z) * .77
		crown.column(origin, height, 3.13, .88, WARM if i % 2 else BASALT, 5, tip)
		crown.column(origin + tip + Vector3.UP * height, 2., .92, .17, LAVA, 5)
	scene.model(&"Crown", crown)


func _cone(scene: Scenery) -> void:
	var lava := Geometry.new()
	var cone := Geometry.new()
	var rng := scene.random
	var rings: Array[PackedVector3Array] = []
	var heights := [-17., 20., 53., 84., 91., 86.]
	var radii := [49., 42., 30., 19., 17., 13.5]
	for r in radii.size():
		var circle := PackedVector3Array()
		for j in 28:
			var angle := TAU * j / 28.
			var radial := Vector3(cos(angle), 0., sin(angle))
			var height: float = heights[r] + rng.randf_range(-2., 2.)
			circle.append(CORE + Vector3.UP * height + radial * (radii[r] + rng.randf_range(-1.2, 1.2)))
		rings.append(circle)
		if r == 0:
			continue
		for j in 28:
			var k := (j + 1) % 28
			var a := rings[r - 1][j]
			var b := rings[r - 1][k]
			var c := circle[k]
			var d := circle[j]
			var tint := BASALT.lerp(WARM, .14 * r + rng.randf_range(0., .25))
			cone.quad(a, b, c, d, tint)
			if j % 4 == 0 or (r >= 3 and j % 3 == 0):
				var p := (a + b) * .5
				var q := (c + d) * .5
				lava.beam(p, q, 3.2 + .4 * (5 - r), 1.5, LAVA)
				lava.beam(p + Vector3.UP * .65, q + Vector3.UP * .65, 1.65, 1.28, LIGHT)
	lava.column(CORE + Vector3.UP * 82., 5.1, 15., 13., LAVA, 16)
	lava.column(CORE + Vector3.UP * 87.1, .91, 12., 10., LIGHT, 16)
	cone.attach(scene.root, "FireMountain")
	lava.attach(scene.root, "Magma", false, true)


func _eruption(scene: Scenery) -> void:
	var poses := []
	var params := PackedColorArray()
	var rock := Geometry.new()
	rock.column(Vector3.DOWN, 1.5, 1., .83, LIGHT, 6)
	rock.column(Vector3.UP * .5, .4, .84, .42, LIGHT, 6)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = rock.mesh(true)
	var rng := scene.random
	for k in 86:
		var ash := k < 22
		var size := rng.randf_range(5.5, 10.) if ash else rng.randf_range(.48, 1.84)
		var pos := Vector3(rng.randf_range(-6., 6.), 88., rng.randf_range(-6., 6.))
		var pace := rng.randf_range(.11, .18) if ash else rng.randf_range(.33, .63)
		poses.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), pos))
		params.append(Color(rng.randf(), pace, rng.randf_range(0, TAU), float(ash)))
	Scenery.fill_batch(batch, poses, params)
	var plume := MultiMeshInstance3D.new()
	plume.name = "Eruption"
	plume.position = CORE
	plume.multimesh = batch
	plume.custom_aabb = AABB(Vector3(-43., 70., -43.), Vector3(106., 120., 86.))
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var effect := ShaderMaterial.new()
	effect.shader = ERUPTION
	plume.material_override = effect
	scene.root.add_child(plume)
