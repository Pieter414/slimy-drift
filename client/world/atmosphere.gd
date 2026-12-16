extends RefCounted

const Scenery := preload("res://client/world/scenery.gd")
const Geometry := preload("res://client/world/geometry.gd")
const Terrain := preload("res://client/world/terrain.gd")
const SKY := preload("res://client/world/horizon.gdshader")
const SURF := preload("res://client/world/lagoon.gdshader")

# Zenith, horizon, glow, disc, cloud top and base, air, ambient fill, key light.
const TONES := {
	"tide": ["7659ce", "ffbb94", "ff9650", "fff7bd", "ffdfbd", "ffa8af", "efacbb", "ffeaf8", "ffe3b3"],
	"mesa": ["2280da", "9beefd", "ffed90", "fffbd7", "fff9e9", "c8edff", "edd4ba", "eeeafe", "ffedd0"],
	"grove": ["1b154a", "887bcd", "91c1ff", "fffce6", "9d94da", "7568b4", "6e67b4", "afcaff", "cbdfff"],
	"neon": ["10123b", "7d5ab7", "495ff3", "b3f6ff", "443a8d", "2d2462", "654d9b", "94a6ef", "a6caff"],
	"sakura": ["5db5f1", "ffd7ca", "ffd6a6", "fff4de", "fff9ee", "ffdee8", "ffcfdc", "fff1fb", "fff4d9"],
	"paris": ["8265be", "ffb483", "ff8d46", "fff3ac", "ffdfb2", "ff9ca8", "f4b197", "ffe5ee", "ffe5a8"],
	"fuji": ["2367cc", "b3defb", "bdeaff", "fff8ce", "ffffff", "c6e3f9", "bad7f4", "d7e7ff", "ffefd7"],
	"bali": ["2184dc", "85eeeb", "fff0a2", "fffde7", "fffdeb", "a2effc", "b1eafd", "fff4ec", "fff3c7"],
	"monaco": ["4770d5", "a4d0f1", "ffdbb5", "fffbd4", "fff8de", "ddddee", "cbbcd5", "ffefff", "ffedca"],
	"amalfi": ["1389db", "ffe4b3", "ffe28e", "fff6d8", "fff5d2", "f6d4bf", "fee1ca", "ffede6", "ffeca2"],
	"aurora": ["110e41", "817edb", "4181d4", "e8ffff", "685dbe", "3a468f", "617ac7", "bbd7ff", "c4f1ff"],
	"caldera": ["482781", "ff8863", "ff421f", "fff59a", "e87a76", "a4426d", "ee726d", "ffe2eb", "ffbd87"],
	"swiss": ["3270e2", "baf8ff", "d6faff", "fffced", "ffffff", "c8ebff", "afd9ec", "e2f2ff", "fff4d5"],
	"jakarta": ["4537a1", "ff9656", "ff862c", "fffba4", "ffda94", "ec7583", "fa9788", "ffebfb", "ffdab7"],
	"dragon": ["817dc7", "ffd6ac", "ffb249", "fff7b7", "ffe7c2", "eeaeac", "ebc6c3", "ffeef2", "ffdc9f"],
	"kitchen": ["4cced4", "ffeed2", "fff0ca", "fffcc9", "fff5d9", "ffe6bc", "ffefc6", "fffaf7", "ffe0b4"],
	"port": ["126ec6", "9fd4ff", "ffe599", "fff4ed", "fff8e7", "becbee", "a9c9e8", "f4f1ff", "fff0ca"],
	"junction": ["160e3c", "b145bc", "f72980", "ffe441", "6d4399", "352057", "a34bbb", "bfcfff", "ffd8f6"],
	"himalaya": ["4a599b", "ffcfbb", "ff9d85", "fff9d5", "ffe4dc", "f699b6", "efb7bf", "ece9ff", "fff8e5"],
	"shibuya": ["101533", "714699", "8c30ff", "ffb8db", "523586", "241c5e", "7842ab", "9cc5ff", "ffe4f9"],
	"bath": ["4eb4e3", "f5ffff", "ffdbae", "fff3ee", "fff8ef", "e4f8ff", "b4d5ef", "ffebef", "fff3e8"],
	"airport": ["274ab3", "ffab68", "ff7c47", "fffbd0", "ffe1ae", "d77e91", "e8a49b", "f4e4ff", "ffebc0"],
	"wall": ["e88969", "ffdea5", "ffb555", "fffabc", "ffe3a0", "f0884f", "fcb080", "ffe6ed", "fff1ca"],
	"build": ["1c81ca", "b8feff", "ffd574", "fffad0", "ffffef", "aadbed", "b6ddf8", "f1ebff", "fff5dd"],
	"bedroom": ["575fae", "ffd7c0", "ff8b52", "ffefaa", "ffd9a7", "ffaaac", "ffc69b", "ffe0e4", "ffe9bc"],
	"orbit": ["090b2f", "37165f", "765df8", "abffff", "e4e6fe", "ada1da", "613faa", "c8daff", "ffeeff"],
	"stone": ["ff7b4c", "ffe49e", "ff9b53", "fff9b2", "ffde94", "ed914f", "e89e6d", "ffe5c1", "fff1d9"],
	"dino": ["0c86b4", "aef3cb", "ffe65e", "fff6b0", "fffbe1", "a5e0cf", "94e5b6", "defbff", "fff5c0"],
	"puncak": ["66b883", "f4fbd2", "fff39a", "fffff8", "fff6ce", "b6decd", "dfeacf", "f0ffe3", "fff5ca"],
	"banjir": ["35659e", "ffb3a1", "ffc355", "fffee7", "f2fbff", "c6c1fe", "7899cd", "e8efff", "ffcfc5"],
	"kelok": ["3b81d2", "ffe9bf", "ff9733", "ffff9b", "fff5d3", "b3e6ec", "a2d3cb", "cbfefe", "fff2b9"],
	"pasar": ["191849", "562b73", "ff897e", "ffe79b", "9372a0", "6260a5", "5b377e", "f8d4ea", "ffc390"],
	"bromo": ["532a73", "f8804c", "ffb438", "ffffaa", "eb9d74", "a96966", "c76163", "f9ddcb", "ffd771"],
	"mudik": ["29a5ed", "f9eee0", "ffc056", "ffffa9", "ffffff", "a2cbf1", "c3eaf4", "dcfff8", "fff4c8"],
	"bolivia": ["2c6a9e", "fff8bd", "ffc48a", "fffda5", "fff4c8", "96bdce", "68acad", "e8ffef", "fff8ae"],
	"venice": ["6556cb", "ffa7a1", "ffbc47", "fff5c6", "ffd8bb", "d08fa4", "e5a6bb", "fff3ee", "fff4cf"],
	"antarctic": ["30429b", "ffd6ec", "f58eb4", "fffef7", "ffffff", "b5bbe2", "b4ceec", "dfeaff", "ffdcdf"],
	"volcano": ["2c123f", "f4321f", "ff8022", "fff052", "e74b26", "a72830", "b53345", "f4c3d0", "ffd8a1"],
	"grocery": ["30c3f0", "ffe2bc", "ff8d61", "ffffcb", "ffffdf", "ccd8d1", "e9cdcb", "e7faff", "fff5d4"],
	"stomach": ["6a2359", "f97381", "ffbb23", "fff784", "ffbb58", "b04c87", "e34373", "ffe4ed", "fff9bd"],
}

const WATER := {
	"neon": ["234784", "101b40", "82dff8"],
	"paris": ["4ea4be", "40558a", "fff4a5"],
	"bali": ["45f4cf", "127cce", "fffed3"],
	"monaco": ["22caf6", "064bb5", "fffbca"],
	"amalfi": ["2adacf", "0069b5", "fff6dc"],
	"aurora": ["117da4", "242968", "86ffdf"],
	"caldera": ["ff9421", "cf2c3a", "fff893"],
	"dragon": ["ffb873", "77334f", "fffab6"],
	"port": ["1fc5c7", "0953ad", "fffdd0"],
	"dino": ["25daba", "10688c", "fffb9d"],
	"banjir": ["4ed8f9", "295690", "ffdf75"],
	"venice": ["34c8cf", "403477", "ffed99"],
	"antarctic": ["50ddff", "233978", "ffc4ea"],
	"volcano": ["ff7d0e", "a20525", "ffdf60"],
	"stomach": ["d7f936", "367548", "e5ffb1"],
}

var light: DirectionalLight3D
var clouds: Node3D


func build(scene: Scenery) -> void:
	# The loader can cancel before its first generation step. Allocate the
	# two nodes only here, when this step will parent them to the view.
	light = DirectionalLight3D.new()
	clouds = Node3D.new()
	var id := scene.path.id
	var tones: Array = TONES[id]
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY
	sky_material.set_shader_parameter("zenith", Color(tones[0]))
	sky_material.set_shader_parameter("horizon", Color(tones[1]))
	sky_material.set_shader_parameter("glow", Color(tones[2]))
	sky_material.set_shader_parameter("disc", Color(tones[3]))
	var night := id in ["grove", "neon", "aurora", "junction", "shibuya", "orbit", "pasar", "volcano", "stomach"]
	sky_material.set_shader_parameter("night", night)
	sky_material.set_shader_parameter("orbital", id == "orbit")
	sky_material.set_shader_parameter("aurora", id == "aurora")
	var direction := Vector3(-1., 0.235, -1.0)
	if id == "mesa":
		direction = Vector3(0.25, 0.33, -1.0)
	if id == "grove":
		direction = Vector3(0.136, 0.36, -1.0)
	if id == "neon":
		direction = Vector3(-.52, .49, -1.)
	if id == "paris":
		direction = Vector3(-.22, .22, -1.)
	if id == "fuji":
		direction = Vector3(.83, .42, -1.)
	if id == "aurora":
		direction = Vector3(.37, .28, -1.)
	if id == "caldera":
		direction = Vector3(-.34, .38, -1.)
	if id in ["jakarta", "dragon", "junction"]:
		direction = Vector3(-.27, .28, -1.)
	if id in ["himalaya", "airport", "wall", "stone", "dino"]:
		direction = Vector3(.47, .42, -1.)
	if id == "orbit":
		direction = Vector3(-.86, .57, -.24)
	sky_material.set_shader_parameter("direction", direction.normalized())

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(tones[7])
	environment.ambient_light_energy = 0.52
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 15
	environment.fog_depth_end = 500 if id in ["mesa", "grove"] else 750
	if id in ["dragon", "jakarta"]:
		environment.fog_depth_end = 490
	environment.fog_depth_curve = 1.18
	environment.fog_sky_affect = 0
	environment.fog_light_color = Color(tones[1] if id == "tide" else tones[6])
	var sky_node := WorldEnvironment.new()
	sky_node.name = "Sky"
	sky_node.environment = environment
	scene.root.add_child(sky_node)

	light.name = "KeyLight"
	light.light_color = Color(tones[8])
	light.light_energy = 0.60 if night else 0.72
	if id == "orbit":
		environment.fog_depth_end = 1160.
	if id in ["shibuya", "wall"]:
		environment.fog_depth_end = 560.
	if id in ["puncak", "bromo", "bolivia"]:
		environment.fog_depth_end = 370. if id == "puncak" else 495.
	if id in ["pasar", "volcano", "stomach", "grocery", "venice"]:
		environment.fog_depth_end = 565.
	if id in ["puncak", "grocery"]:
		light.light_energy = .63
		environment.ambient_light_energy = .47
	if id == "fuji":
		light.light_energy = .55
		environment.ambient_light_energy = .47
	if id in ["monaco", "amalfi"]:
		light.light_energy = .64
		environment.ambient_light_energy = .48
	light.basis = Basis.looking_at(Vector3(0.7, -0.85, 0.42), Vector3.UP)
	light.shadow_normal_bias = 0.85
	light.shadow_bias = 0.035
	light.directional_shadow_blend_splits = true
	scene.root.add_child(light)
	_clouds(scene, Color(tones[4]), Color(tones[5]))
	if Terrain.has_water(id) or scene.path.terrain == 1:
		_water(scene)


func _water(scene: Scenery) -> void:
	var water := MeshInstance3D.new()
	water.name = "Lagoon"
	var plane := PlaneMesh.new()
	# Extend beyond the 1600 m drone far plane, including wide displays.
	plane.size = Vector2(4000, 4000)
	var surf := ShaderMaterial.new()
	surf.shader = SURF
	surf.set_shader_parameter("magma", scene.path.id in ["caldera", "volcano"])
	if WATER.has(scene.path.id):
		var colors: Array = WATER[scene.path.id]
		surf.set_shader_parameter("shallow", Color(colors[0]))
		surf.set_shader_parameter("deep", Color(colors[1]))
		surf.set_shader_parameter("glitter", Color(colors[2]))
	plane.material = surf
	water.mesh = plane
	water.position = scene.path.center + Vector3.UP * Terrain.WATER_Y
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.root.add_child(water)


func _clouds(scene: Scenery, top: Color, base: Color) -> void:
	clouds.name = "Clouds"
	clouds.position = scene.path.center
	scene.root.add_child(clouds)
	if scene.path.id in ["orbit", "bath", "bedroom", "volcano", "stomach", "grocery"]:
		return
	var shapes := Geometry.new()
	var rng := scene.random
	for i in 19:
		var angle := TAU * i / 19
		var axis := Vector3(sin(angle), 0, cos(angle))
		var center := axis * rng.randf_range(314, 390) + Vector3.UP * rng.randf_range(65, 149)
		var stretch := Vector3(1.5, 1.0, 1.15)
		for j in range(-2, 3):
			var p := center + Vector3.UP.cross(axis) * j * 13.0
			var radius := rng.randf_range(9.5, 16.5) * (1.0 - absf(j) * .14)
			shapes.column(p, radius * .35, radius * .8, radius, base, 7, Vector3.ZERO, stretch)
			p.y += radius * .35
			shapes.column(p, radius * rng.randf_range(.38, 1.1), radius, radius * .5, top, 7, Vector3.ZERO, stretch)
	var layer := shapes.attach(clouds, "Skyline", false, true)
	var paint: StandardMaterial3D = layer.mesh.surface_get_material(0)
	paint.disable_fog = true
