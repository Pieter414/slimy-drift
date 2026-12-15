extends "res://client/vehicles/mesh_builder.gd"
## A miniature diorama sits on the far edge of the rotating display. Build
## once per theme and keep each set of props in a single mesh.
const Letters := preload("res://client/vehicles/lettering.gd")
const NAMES := ["Studio", "Kota depot", "Night shift", "Rock camp"]
const PALETTES := [
	["251849", "966bff", "fff1dd", "a7acfa", "827ed0"],
	["1d2457", "2c9aff", "ffea86", "78d7da", "4d7fb1"],
	["231342", "ff3297", "00f5eb", "622faf", "352361"],
	["562845", "f36f45", "ffee5a", "cf9055", "ca724b"],
]
const INK := Color("#161234")
const MINT := Color("#5bffe8")
const SUN := Color("#ffca42")
const PINK := Color("#ff538a")
static var _themes: Dictionary[int, ArrayMesh] = {}


static func pieces(id: int) -> ArrayMesh:
	if not _themes.has(id):
		var builder := new()
		builder._platform(id)
		match id:
			1: builder._depot()
			2: builder._after_hours()
			3: builder._camp()
		var mesh := builder.build()
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = .85
		mesh.surface_set_material(0, material)
		_themes[id] = mesh
	return _themes[id]


func _platform(id: int) -> void:
	# A separate deck extends behind the turntable, out of the swept
	# radius of the long city buses.
	for side: float in [-1., 1.]:
		var center := Vector3(1.836 * side, -.173, -1.752)
		box(center, Vector3(1.793, .219, 1.327), Color(PALETTES[id][0]))
		box(center + Vector3.UP * .111, Vector3(1.841, .072, 1.386), Color(PALETTES[id][1]))
		box(center + Vector3.UP * .161, Vector3(1.826, .053, 1.377), Color(PALETTES[id][3]))


func _depot() -> void:
	# Stagger the platform lights and terminal canopy behind the car.
	var blue := Color("#3178db")
	for x: float in [-2.24, -1.56]:
		box(Vector3(x, .96, -1.72), Vector3(.077, 2.12, .077), INK)
	box(Vector3(-1.9, 2., -1.69), Vector3(1.371, .49, .111), INK)
	box(Vector3(-1.9, 2.288, -1.72), Vector3(1.47, .085, .35), blue)
	Letters.draw(self, "KOTA", Vector3(-1.9, 2., -1.623), .046, SUN)
	for i in 4:
		box(Vector3(-2.34 + .296 * i, 1.59, -1.706), Vector3(.262, .123, .092),
			SUN if i % 2 == 0 else Color.WHITE)
	for i in 3:
		var base := Vector3(1.18 + .56 * i, 0., -1.89)
		var h := [1.54, 2.13, 1.83][i] as float
		box(base + Vector3.UP * h * .5, Vector3(.49, h, .45), blue if i != 1 else INK)
		for j in 4:
			box(base + Vector3(0., h - .176 - j * .253, .23),
				Vector3(.354, .087, .027), MINT if j % 3 else SUN)
		box(base + Vector3.UP * h, Vector3(.53, .085, .49), Color("#ecf8ff"))
		if i == 1:
			box(base + Vector3.UP * (h + .186), Vector3(.041, .33, .041), INK)
			oval(base + Vector3.UP * (h + .348), Vector3.ONE * .063, PINK, 8, 4)


func _after_hours() -> void:
	for side: float in [-1., 1.]:
		var foot := Vector3(side * 2.555, -.111, -1.211)
		var hip := Vector3(side * 2.354, 1.89, -1.74)
		var top := Vector3(side * 1.699, 2.27, -1.95)
		var offset := Vector3.BACK * .124
		var tint := PINK if side < 0. else MINT
		beam(foot, hip, .243, .196, INK)
		beam(hip, top, .243, .196, INK)
		beam(foot + offset, hip + offset, .08, .088, tint)
		beam(hip + offset, top + offset, .08, .088, tint)
		for i in 3:
			var point := Vector3(side * (1.02 + i * .303), 1.24, -2.221)
			beam(point, point + Vector3(.39 * side, .537, 0.), .159, .147, tint)
			beam(point, point + Vector3(.39 * side, -.537, 0.), .159, .147, tint)
		for i in 4:
			var a := Vector3(side * (1.49 + .184 * i), .13, -1.528)
			beam(a, a + Vector3(0., .513, -.223), .107, .106, tint)


func _camp() -> void:
	var basalt := Color("#773c57")
	var wood := Color("#874543")
	var leaf := Color("#28c58c")
	for side: float in [-1., 1.]:
		var base := Vector3(1.924 * side, 0., -1.596)
		for i in 4:
			var rock := base + Vector3(side * (.28 - i * .25), .108, -.076 * i)
			var size := Vector3(.35, .32 + .197 * (i % 2), .271)
			oval(rock, size, basalt if i % 2 else Color("#bd6a49"), 7, 4)
		var bend := base + Vector3(.191 * side, 1.033, -.142)
		var crown := base + Vector3(.113 * side, 1.808 if side > 0. else 2.083, -.189)
		beam(base, bend, .203, .26, wood)
		beam(bend, crown, .153, .187, wood)
		for i in 7:
			var angle := TAU * i / 7.
			var direction := Vector3(cos(angle), .019, sin(angle))
			var mid := crown + direction * .38 + Vector3.UP * .202
			beam(crown, mid, .29, .164, leaf)
			beam(mid, mid + direction * .309 + Vector3.DOWN * .321, .213, .123,
				Color("#99dd44") if i % 2 == 0 else leaf)
	for i in 5:
		oval(Vector3(-.99 + i * .384, .14, -2.38), Vector3(.34,.186,.214), basalt, 7, 4)
		var tip := Vector3(-.961 + i * .369, .662 + .225 * (i % 2), -2.417)
		oval(tip, Vector3(.179, .49, .195), Color("#ff5d24"), 6, 3)
		oval(tip + Vector3(.065, -.151, .104), Vector3(.131, .361, .112), SUN, 6, 3)
