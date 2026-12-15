extends RefCounted
## Tokyo Bay after midnight. Towers share a window shader and the bridge
## lights are unlit geometry, so neither adds a light per window or cable.
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Landmarks := preload("res://client/world/landmarks.gd")
const Terrain := preload("res://client/world/terrain.gd")
const SKYLINE := preload("res://client/world/skyline.gdshader")
const INK := Color("#292446")
const STEEL := Color("#706baa")
const ICE := Color("#bcfbff")
const BLUE := Color("#26d9ff")
const ROSE := Color("#ff479a")
const AMBER := Color("#ff823d")
const IVORY := Color("#ffedab")


func build(scene: Scenery) -> void:
	_skyline(scene)
	_broadcast_tower(scene)
	_bridge(scene)
	_lights(scene)
	_exits(scene)


func _skyline(scene: Scenery) -> void:
	var block := Geometry.new()
	block.box(Vector3.UP * .5, Vector3.ONE, Color.WHITE)
	var facade := ShaderMaterial.new()
	facade.shader = SKYLINE
	scene.model(&"HighRises", block, false, true).material_override = facade
	var base := Geometry.new()
	base.box(Vector3.DOWN * 2., Vector3(1.04, 4.01, 1.04), INK)
	base.box(Vector3.DOWN * .1, Vector3(1.05, .25, 1.05), STEEL)
	scene.model(&"Quays", base, false, true)
	var random := scene.random
	# A crescent of towers around the bay. Leave a channel open in front
	# of the broadcast mast and an unbroken view of the suspension bridge.
	for z in range(-332, 312, 25):
		for x in range(-223, 525, 25):
			var origin := Vector3(x + random.randf_range(-3., 3.), Terrain.WATER_Y + 1.4, z + random.randf_range(-3., 3.))
			var outside := absf(x - 145.) > 269. or absf(z) > 247.
			if not outside and (x < 42 or z > 131 or random.randf() < .28):
				continue
			var width := random.randf_range(11., 18.)
			var depth := random.randf_range(10., 17.)
			if not scene.path.fits(origin, maxf(width, depth) * .74):
				continue
			var height := random.randf_range(26., 112.) if outside else random.randf_range(18., 69.)
			scene.place_scaled(&"Quays", origin, Vector3(21., 1., 21.))
			scene.place_scaled(&"HighRises", origin, Vector3(width, height, depth))
			if random.randf() < .35:
				var top := origin + Vector3.UP * height
				scene.place_scaled(&"HighRises", top, Vector3(width * .68, height * .18, depth * .68))
	var wheel := Landmarks.ferris_wheel(ROSE, ICE)
	scene.model(&"ObservationWheel", wheel, false, true)
	scene.place(&"ObservationWheel", Vector3(-81., Terrain.WATER_Y, 46.), 1.82, 1.25)
	scene.place_scaled(&"Quays", Vector3(-81., Terrain.WATER_Y - .05, 46.), Vector3(37., 1., 72.))


func _broadcast_tower(scene: Scenery) -> void:
	var tower := Geometry.new()
	var profile: Array[Vector3] = [
		Vector3(0, 16, 2.8), Vector3(15, 10, 2.25), Vector3(28, 6.8, 1.95),
		Vector3(40, 5.2, 1.44), Vector3(52, 4.3, 1.3), Vector3(62, 3.2, 1.1),
		Vector3(74, 2.9, 1.), Vector3(84, 2.3, .8), Vector3(95, 1.45, .75),
	]
	Landmarks.truss(tower, profile, [AMBER, AMBER, AMBER, IVORY, AMBER, IVORY, AMBER, IVORY])
	tower.box(Vector3.UP * 3., Vector3(37., 6., 37.), INK)
	tower.box(Vector3.UP * 6., Vector3(38., .74, 38.), ROSE)
	for deck: Vector2 in [Vector2(45, 17), Vector2(83, 8)]:
		tower.box(Vector3.UP * deck.x, Vector3(deck.y, 4.4, deck.y), AMBER)
		tower.box(Vector3.UP * deck.x, Vector3(deck.y + .35, 2.1, deck.y + .35), IVORY)
	for i in 7:
		tower.column(Vector3.UP * (95. + i * 4.), 4., 1.77 - .22 * i, 1.55 - .22 * i, AMBER if i % 2 == 0 else IVORY)
	tower.column(Vector3.UP * 123., 1.4, 1., .4, ROSE)
	var node := tower.attach(scene.root, "RadioTower", false, true)
	node.position = Vector3(-49., Terrain.WATER_Y - .55, -199.)
	node.rotation.y = .55


func _bridge(scene: Scenery) -> void:
	var arch := Geometry.new()
	var light := Geometry.new()
	for side: int in [-1, 1]:
		var x := 11.8 * side
		var tint := BLUE if side > 0 else ROSE
		for z: float in [-28., -107.]:
			arch.box(Vector3(x, 14., z), Vector3(2.65, 46., 3.6), STEEL)
			arch.box(Vector3(x, -6.3, z), Vector3(6., 4., 9.), INK)
			light.box(Vector3(x, 18., z + 1.86), Vector3(1.03, 36., .2), tint)
			light.box(Vector3(x, 37.1, z), Vector3(2.79, .51, 3.68), ICE)
			if side == -1:
				arch.box(Vector3(0, 31., z), Vector3(23., 5., 2.6), STEEL)
				for width: int in [-1, 1]:
					arch.beam(Vector3(0., 29., z), Vector3(11.8 * width, 21., z), 1.65, 1.74, STEEL)
				for i in 8:
					var bulb := Vector3((float(i) - 3.5) * 2.8, 30., z)
					light.box(bulb, Vector3(2.82, 1., 2.73), ROSE.lerp(BLUE, i / 7.))
		var last := Vector3(x, 36., -28.)
		for i in range(1, 25):
			var t := i / 24.
			var point := Vector3(x, 36. - t * (1. - t) * 92., -28. - t * 79.)
			light.beam(last, point, .49, .49, ICE)
			light.beam(last + Vector3.UP, point + Vector3.UP, .35, .35, tint)
			var section := roundi(-point.z / 2.79)
			if scene.path.reverse:
				section = scene.path.count - section
			if not scene.path.is_gap(section, 2):
				var anchor := scene.path.at(section, (-7.28 if scene.path.reverse else 7.28) * side, -.75)
				light.beam(point, anchor, .17, .17, tint)
			last = point
	arch.attach(scene.root, "BridgePylons")
	light.attach(scene.root, "SuspensionCables", false, true)


func _lights(scene: Scenery) -> void:
	for side: int in [-1, 1]:
		var post := Geometry.new()
		post.box(Vector3(0, 2.4, 0), Vector3(.21, 8.2, .21), STEEL)
		post.beam(Vector3(0., 6.35, 0.), Vector3(-2.7, 7.48, 0.), .22, .22, STEEL)
		post.box(Vector3(-3.16, 7.45, 0.), Vector3(1.5, .24, .36), ICE)
		post.box(Vector3(-.12, 3.14, .01), Vector3(.08, 5.6, .26), BLUE if side > 0 else ROSE)
		var key := &"EastLamps" if side > 0 else &"WestLamps"
		scene.model(key, post, false, true)
		for i in range(48 if side > 0 else 52, scene.path.count - 7, 8):
			if scene.path.is_gap(i, 5):
				continue
			var direction := scene.path.right[i] * side
			scene.place(key, scene.path.at(i, 7.31 * side, .91), 1., atan2(-direction.z, direction.x))
	scene.thin_on_low([&"WestLamps", &"EastLamps"])


func _exits(scene: Scenery) -> void:
	var frame := Geometry.new()
	var green := Color("#079878")
	for side: int in [-1, 1]:
		frame.box(Vector3(8.3 * side, 2.8, 0.), Vector3(.46, 15.1, .46), STEEL)
		frame.box(Vector3(3.58 * side, 9., 0.), Vector3(6.96, 3.16, .39), ICE)
		frame.box(Vector3(3.58 * side, 9., .1), Vector3(6.66, 2.88, .39), green)
		var arrow := Vector3(4.94 * side, 9., .32)
		frame.beam(arrow - Vector3.UP * .9, arrow + Vector3.UP * .86, .2, .24, ICE)
		for j: int in [-1, 1]:
			frame.beam(arrow + Vector3.UP * .98, arrow + Vector3(.75 * j, .26, 0), .19, .26, ICE)
		frame.box(Vector3(2.18 * side, 9.32, .31), Vector3(2.6, .31, .12), ICE)
		frame.box(Vector3(1.78 * side, 8.52, .31), Vector3(1.8, .37, .12), IVORY)
	frame.box(Vector3(0., 8., -.36), Vector3(17., .76, .53), STEEL)
	scene.model(&"ExitSigns", frame, false, true)
	for i: int in [62, 119, 162, 261, 316, 417, 487, 583, 657]:
		var back := -scene.path.forward(i)
		scene.place(&"ExitSigns", scene.path.at(i), 1., atan2(back.x, back.z))
