extends "res://client/vehicles/mesh_builder.gd"
## Part IDs in the mesh drive the deforming jelly shader. The face and arms
## follow the same stretch and bend field as the soft body.

const BODY := Color.WHITE
const EYE := Color(0.119, 0.076, 0.245, 2)
const GLINT := Color(1.0, 1.0, 0.982, 2)
const MOUTH := Color(0.138, 0.066, 0.203, 3)
const TONGUE := Color(1.0, 0.393, 0.572, 3)
const CHEEK := Color(1.0, 0.53, 0.578, 4)
const HAND := Color(1, 1, 1, 5)
const DROPLET := Color(1, 1, 1, 6)
const SHINE := Color(1, 1, 0.91, 7)
const SPARKLE := Color(1, 1, 0.95, 8)
const IVORY := Color(1.0, 0.955, 0.785, 9)
const NAVY := Color(.09, .122, .236, 9)
const GOLD := Color(1., .671, .111, 9)
const ORANGE := Color(1., .333, .149, 9)
const CYAN := Color(.166, .95, 1., 9)


func make(model: String) -> ArrayMesh:
	var section := PackedVector2Array(
		[
			Vector2(0.013, 0.293),
			Vector2(0.058, 0.449),
			Vector2(0.126, 0.482),
			Vector2(0.205, 0.455),
			Vector2(0.283, 0.436),
			Vector2(0.39, 0.407),
			Vector2(0.498, 0.365),
			Vector2(0.591, 0.305),
			Vector2(0.654, 0.218),
			Vector2(0.693, 0.111),
			Vector2(0.701, 0.055),
		]
	)
	var prev := PackedVector3Array()
	for layer in section:
		var row := PackedVector3Array()
		for j in 20:
			var a := TAU * j / 20.0
			var lump := 1.0 + 0.107 * cos(5 * a + 0.72) * (1.0 - smoothstep(0.16, 0.31, layer.x))
			var width := layer.y * lump
			var tilt := smoothstep(0.29, 0.72, layer.x) * 0.043
			row.append(Vector3(cos(a) * width + tilt, layer.x, sin(a) * width * 0.877))
		if prev.is_empty():
			_cap(row, Vector3(0, layer.x, 0), Vector3.DOWN)
		else:
			for i in 20:
				var next := (i + 1) % 20
				var out := Vector3(row[i].x, layer.x - 0.26, row[i].z)
				quad(row[i], prev[i], prev[next], row[next], out, BODY)
		prev = row
	_cap(prev, Vector3(0.043, 0.705, 0), Vector3.UP)
	for s: float in [-1.0, 1.0]:
		oval(Vector3(s * 0.431, 0.15, 0.192), Vector3(0.158, 0.123, 0.145), HAND, 9, 5)
		var eye := Vector3(s * 0.156, 0.358, 0.339)
		var axis := Basis(Vector3.UP, s * 0.33) * Basis(Vector3.RIGHT, -0.255)
		oval(eye, Vector3(0.061, 0.091, 0.033), EYE, 12, 6, axis)
		oval(eye + axis * Vector3(-0.014, 0.028, 0.031), Vector3(0.019, 0.022, 0.012), GLINT, 8, 4)
		oval(eye + axis * Vector3(0.018, -0.029, 0.031), Vector3(0.009, 0.009, 0.008), GLINT, 6, 3)
		oval(
			Vector3(s * 0.25, 0.274, 0.315),
			Vector3(0.074, 0.031, 0.021),
			CHEEK,
			10,
			4,
			Basis(Vector3.UP, s * 0.573) * Basis(Vector3.RIGHT, -0.161)
		)
	_smile()
	oval(
		Vector3(-0.125, 0.58, 0.242),
		Vector3(0.102, 0.039, 0.038),
		SHINE,
		10,
		4,
		Basis(Vector3.UP, -0.441) * Basis(Vector3.BACK, 0.411)
	)
	oval(Vector3(-0.232, 0.51, 0.226), Vector3(0.032, 0.029, 0.032), SHINE, 8, 4)
	_crown(model)
	return build()


func _crown(model: String) -> void:
	# The tip spring carries a different little silhouette on every car.
	match model:
		"sprint":
			oval(
				Vector3(-0.045, 0.748, 0),
				Vector3(0.117, 0.055, 0.059),
				Color(0.27, 0.945, 0.54, 9),
				8,
				4,
				Basis(Vector3.BACK, -0.41)
			)
			oval(
				Vector3(0.131, 0.781, 0),
				Vector3(0.131, 0.058, 0.051),
				Color(0.61, 1, 0.32, 9),
				8,
				4,
				Basis(Vector3.BACK, 0.62)
			)
		"tofu":
			var center := Vector3(0.24, 0.612, 0.169)
			for i in 5:
				var a := TAU * i / 5.0
				var offset := Vector3(cos(a), sin(a), 0) * 0.069
				oval(
					center + offset,
					Vector3(0.068, 0.043, 0.039),
					IVORY,
					7,
					4,
					Basis(Vector3.BACK, a)
				)
			oval(
				center + Vector3.BACK * 0.039,
				Vector3(0.046, 0.046, 0.044),
				Color(1, 0.67, 0.05, 9),
				8,
				4
			)
		"comet":
			_drop(Vector3(0.149, 0.805, -0.048), 0.079)
			_drop(Vector3(0.302, 0.705, -0.041), 0.043)
		"bison":
			for s: float in [-1.0, 1.0]:
				var base := Vector3(s * 0.238, 0.562, 0)
				var tip := Vector3(s * 0.412, 0.773, -0.012)
				var last := PackedVector3Array()
				for k in 4:
					var t := float(k) / 3.0
					var center := base.lerp(tip, t) + Vector3(0.056 * s, -0.045, 0) * sin(t * PI)
					var row := PackedVector3Array()
					for i in 8:
						var a := TAU * i / 8.0
						var radial := Vector3(s * cos(a), -0.72 * cos(a), sin(a))
						row.append(center + radial * (0.084 - 0.077 * t))
					if k > 0:
						for i in 8:
							var j := (i + 1) % 8
							quad(last[i], row[i], row[j], last[j], row[i] - center, IVORY)
					last = row
				face(last, Vector3.UP, IVORY)
		"rocket":
			var p := Vector3(0.131, 0.807, 0)
			_drop(p, 0.077)
			var axis := Basis(Vector3.BACK, -0.339)
			var x := axis * Vector3(0.168, 0, 0)
			var y := axis * Vector3(0, 0.044, -0.158)
			for s: float in [-1.0, 1.0]:
				ring(p, x, y * s, 0.78, Color(1, 0.885, 0.411, 8), 16)
		"papaya":
			_headset()
		"zed":
			_gem()
		"pony":
			# A wide floppy-brimmed hat with a contrasting band.
			var leather := Color(.489, .207, .118, 9)
			var tilt := Basis(Vector3.BACK, -.157)
			oval(Vector3(.026, .674, 0), Vector3(.409, .046, .321), leather, 12, 4, tilt)
			oval(Vector3(.049, .753, 0), Vector3(.242, .151, .204), leather, 10, 5, tilt)
			oval(Vector3(.047, .722, 0), Vector3(.254, .064, .221), GOLD, 10, 4, tilt)
		"derby":
			_pennant()
		"winch":
			# Tiny hard hat resting behind the brow.
			oval(Vector3(.036, .628, -.019), Vector3(.291, .216, .268), ORANGE, 12, 6)
			oval(Vector3(.036, .621, .045), Vector3(.328, .033, .353), GOLD, 12, 4)
			oval(Vector3(.036, .665, -.024), Vector3(.04, .197, .279), GOLD, 8, 6)
		"pip":
			for s: float in [-1., 1.]:
				var berry := Vector3(.057 + .087 * s, .749, .036)
				oval(berry, Vector3(.092, .091, .081), Color(.98, .085, .22, 9), 8, 5)
				oval(berry + Vector3(-.04, .04, .055), Vector3.ONE * .017, IVORY, 6, 3)
				beam(berry, Vector3(.051, .915, .029), .016, .019, Color(.1, .63, .3, 9))
			oval(Vector3(.128, .889, .029), Vector3(.102, .041, .063), Color(.3, .871, .249, 9),
				8, 4, Basis(Vector3.BACK, -.461))
		"skiff":
			_sailor()
		"sting":
			# A row of swept aquatic spines along the crown.
			for i in 4:
				var p := Vector3(.046, .735 - .018 * i, .122 - .112 * i)
				oval(p, Vector3(.052, .186, .074), CYAN if i % 2 == 0 else NAVY,
					6, 4, Basis(Vector3.RIGHT, -.5))
		_:
			oval(
				Vector3(0.177, 0.797, -0.04),
				Vector3(0.066, 0.086, 0.06),
				DROPLET,
				9,
				5,
				Basis(Vector3.BACK, -0.485)
			)
			oval(Vector3(0.16, 0.834, 0.008), Vector3(0.015, 0.019, 0.014), SPARKLE, 7, 4)


func _headset() -> void:
	var prev := Vector3(.413, .397, 0)
	for i in range(1, 11):
		var phi := PI * i / 10.
		var next := Vector3(.413 * cos(phi), .397 + .383 * sin(phi), 0)
		beam(prev, next, .081, .049, NAVY)
		prev = next
	for s: float in [-1., 1.]:
		var pad := Vector3(s * .408, .392, .016)
		oval(pad, Vector3(.094, .163, .144), NAVY, 10, 5)
		oval(pad + Vector3(s * .056, 0, 0), Vector3(.067, .119, .113), ORANGE, 8, 4)
	beam(Vector3(.426, .332, .091), Vector3(.279, .185, .376), .025, .031, NAVY)
	oval(Vector3(.279, .185, .376), Vector3(.055, .043, .041), NAVY, 8, 4)


func _gem() -> void:
	var p := Vector3(.064, .825, 0)
	for i in 6:
		var a := Vector3(cos(TAU * i / 6.), 0, sin(TAU * i / 6.)) * .117
		var b := Vector3(cos(TAU * (i + 1) / 6.), 0, sin(TAU * (i + 1) / 6.)) * .117
		face([p + a, p + b, p + Vector3.UP * .161], a + b, CYAN if i % 2 == 0 else IVORY)
		face([p + a, p + b, p - Vector3.UP * .133], a + b, Color(.26, .45, .96, 9))


func _pennant() -> void:
	var p := Vector3(-.101, .918, .054)
	beam(Vector3(-.066, .663, .054), p, .019, .026, NAVY)
	for i in 4:
		for j in 2:
			var a := p + Vector3(.076 * i, -.068 * j, 0)
			var x := Vector3.RIGHT * .076
			var y := Vector3.DOWN * .068
			for s: float in [-1., 1.]:
				quad(a, a + x, a + x + y, a + y, Vector3.BACK * s, IVORY if (i + j) % 2 else NAVY)


func _sailor() -> void:
	var tilt := Basis(Vector3.BACK, .124)
	oval(Vector3(.05, .645, .106), Vector3(.289, .035, .264), NAVY, 12, 4, tilt)
	oval(Vector3(.047, .73, 0), Vector3(.329, .133, .271), IVORY, 12, 6, tilt)
	oval(Vector3(.044, .687, 0), Vector3(.294, .085, .264), NAVY, 12, 4, tilt)
	var badge := Vector3(.029, .733, .254)
	ring(badge, Vector3.RIGHT * .068, Vector3.UP * .068, 0., GOLD, 8)
	ring(badge + Vector3.BACK * .005, Vector3.RIGHT * .039, Vector3.UP * .039, 0., NAVY, 8)


func _drop(pos: Vector3, radius: float) -> void:
	oval(pos, Vector3.ONE * radius, DROPLET, 9, 5)
	oval(pos + Vector3(-0.26, 0.41, 0.808) * radius, Vector3.ONE * radius * 0.251, SPARKLE, 7, 4)


func _cap(row: PackedVector3Array, center: Vector3, direction: Vector3) -> void:
	# A rim-anchored triangle fan can invert on the lobed underside.
	for i in row.size():
		face(PackedVector3Array([center, row[i], row[(i + 1) % row.size()]]), direction, BODY)


func _smile() -> void:
	var top: Vector3
	var bottom: Vector3
	for i in 11:
		var u := float(i - 5) / 5.0
		var z := 0.425 - u * u * 0.014
		var a := Vector3(0.091 * u, 0.278 + 0.01 * u * u, z)
		var b := Vector3(0.091 * u, 0.191 + 0.078 * u * u, z + 0.012)
		if i > 0:
			quad(top, bottom, b, a, Vector3.BACK, MOUTH)
		top = a
		bottom = b
	oval(Vector3(0, 0.221, 0.44), Vector3(0.049, 0.02, 0.009), TONGUE, 10, 4)
