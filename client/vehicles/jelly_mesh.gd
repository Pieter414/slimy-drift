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
