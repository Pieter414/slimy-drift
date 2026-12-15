extends "res://client/vehicles/coachwork.gd"
## Each model gets its own lighting signature and aero kit. Everything fixed
## to the sprung body shares this one mesh, including the brake lamps.

var plate_mount := Vector3.ZERO
var plate_joint := 0

func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	cabin()
	_front()
	_rear()
	match d.id:
		"grt":
			_wing(1.843, 1.283, 0.892, 0.25)
			_hood_vents()
		"sprint":
			_roof_lip()
			_deck_stripe(0.21, 0.134, TRIM)
			_deck_stripe(0.333, 0.042, TRIM)
		"tofu":
			_wing(1.842, 1.089, 0.788, 0.238)
		"comet":
			_deck_stripe(-0.079, 0.114, PALE)
			_deck_stripe(0.079, 0.114, PALE)
		"bison":
			_truck_bed()
			_bonnet()
		"rocket":
			_ducktail()
			_hood_vents()
			_deck_stripe(0.0, 0.208, ACCENT)
	return build()


func _bumper(width: float, z: float, direction: float) -> void:
	if direction > 0:
		joint = Joint.BUMPER
	var y := d.floor_y
	var depth := 0.179 * direction
	var color := TRIM if d.id in ["tofu", "bison"] else PAINT
	var outline := PackedVector2Array(
		[
			Vector2(-width * 0.95, y),
			Vector2(-width - 0.055, y + 0.086),
			Vector2(-width - 0.015, y + 0.213),
			Vector2(width + 0.015, y + 0.213),
			Vector2(width + 0.055, y + 0.086),
			Vector2(width * 0.95, y),
		]
	)
	prism(outline, z - depth * 0.68, depth, color)
	box(Vector3(0, y + 0.021, z), Vector3(width * 1.99, 0.063, 0.188), BLACK)
	if d.id == "bison":
		box(Vector3(0, y + 0.009, z), Vector3(1.052, 0.095, 0.218), METAL)
		for s: int in [-1, 1]:
			box(Vector3(s * 0.64, y + 0.133, z), Vector3(0.176, 0.353, 0.271), TRIM)
	joint = Joint.FIXED


func _front() -> void:
	var z := d.nose
	var h := d.sections[0].z
	var w := d.sections[0].y
	var y := d.floor_y
	_bumper(w, z, -1.0)
	var grille := 0.43 if d.id != "bison" else 0.497
	var top := h - 0.243
	if d.id in ["grt", "bison"]:
		top = h - 0.086
	var bottom := y + 0.079
	prism(
		PackedVector2Array(
			[
				Vector2(-grille, bottom),
				Vector2(-grille * 0.872, top),
				Vector2(grille * 0.872, top),
				Vector2(grille, bottom),
			]
		),
		z - 0.067,
		0.091,
		BLACK
	)
	var bars := 4 if d.id == "bison" else 3
	for i in bars:
		var fraction := float(i + 1) / (bars + 1)
		var tint := EDGE if d.id == "bison" else TRIM
		box(
			Vector3(0, lerpf(bottom, top, fraction), z - 0.071),
			Vector3(grille * 1.67, 0.021, 0.016),
			tint
		)
	if d.id in ["grt", "bison"]:
		box(Vector3(0, h - 0.18, z - 0.086), Vector3(0.167, 0.092, 0.031), METAL)
		box(Vector3(0, h - 0.18, z - 0.106), Vector3(0.119, 0.063, 0.031), TRIM)
		box(
			Vector3(0, h - 0.18, z - 0.125),
			Vector3(0.04, 0.04, 0.021),
			AMBER,
			Basis(Vector3.BACK, 0.785)
		)
	for s: float in [-1.0, 1.0]:
		var x := w * 0.779 * s
		var p := Vector3(x, h - 0.136, z - 0.032)
		match d.id:
			"grt":
				prism(
					PackedVector2Array(
						[
							Vector2(s * 0.399, h - 0.202),
							Vector2(s * 0.471, h - 0.084),
							Vector2(s * 0.783, h - 0.006),
							Vector2(s * 0.741, h - 0.173),
						]
					),
					z - 0.046,
					0.15,
					TRIM
				)
				var start := Vector3(s * 0.452, h - 0.155, z - 0.061)
				var end := Vector3(s * 0.729, h - 0.055, z - 0.061)
				beam(start, end, 0.023, 0.05, LAMP)
				beam(end, end + Vector3(-s * 0.025, -0.089, 0), 0.021, 0.049, LAMP)
				box(Vector3(s * 0.591, y + 0.186, z - 0.05), Vector3(0.227, 0.142, 0.055), TRIM)
				box(Vector3(s * 0.591, y + 0.222, z - 0.086), Vector3(0.168, 0.027, 0.018), LAMP)
			"comet":
				_pop_up(s)
				var marker := Vector3(s * 0.465, h - 0.095, z - 0.013)
				box(marker, Vector3(0.177, 0.067, 0.048), TRIM)
				box(marker + Vector3.FORWARD * 0.025, Vector3(0.122, 0.035, 0.027), AMBER)
			"rocket":
				var axis := Basis(Vector3.RIGHT, 0.487)
				var pos := Vector3(s * 0.639, 0.729, z + 0.289)
				oval(pos + axis.z * 0.092, Vector3(0.225, 0.202, 0.269), PAINT, 12, 6, axis)
				var rim := pos + axis * Vector3.FORWARD * 0.188
				oval(rim, Vector3(0.169, 0.182, 0.092), BLACK, 12, 6, axis)
				oval(rim - axis.z * 0.042, Vector3(0.137, 0.149, 0.088), LAMP, 12, 6, axis)
				box(Vector3(s * 0.491, y + 0.132, z - 0.059), Vector3(0.117, 0.061, 0.032), AMBER)
			"bison":
				p.y -= 0.061
				box(p, Vector3(0.311, 0.29, 0.108), TRIM)
				box(p - Vector3.BACK * 0.061, Vector3(0.245, 0.16, 0.03), LAMP)
				box(p + Vector3(0, -0.113, -0.06), Vector3(0.249, 0.04, 0.04), AMBER)
			"sprint":
				var angle := Basis(Vector3.BACK, s * 0.176)
				oval(p, Vector3(0.191, 0.109, 0.101), TRIM, 10, 5, angle)
				oval(p + Vector3.FORWARD * 0.037, Vector3(0.149, 0.089, 0.083), LAMP, 10, 5, angle)
				_disc(Vector3(s * 0.582, y + 0.15, z - 0.079), 0.068, -1.0, AMBER)
			"tofu":
				p.y += 0.03
				box(p, Vector3(0.357, 0.157, 0.094), BLACK)
				box(p - Vector3.BACK * 0.043, Vector3(0.32, 0.084, 0.038), LAMP)
				box(p + Vector3(s * 0.129, 0, -0.056), Vector3(0.063, 0.101, 0.042), AMBER)
				_disc(Vector3(s * 0.558, y + 0.127, z - 0.091), 0.092, -1.0, AMBER)
				box(Vector3(s * 0.189, h - 0.116, z - 0.022), Vector3(0.39, 0.12, 0.067), BLACK)


func _pop_up(s: float) -> void:
	var pos := Vector3(s * 0.508, 0.836, d.nose + 0.384)
	box(pos, Vector3(0.305, 0.216, 0.208), TRIM)
	box(
		pos + Vector3(0, 0.106, 0.055),
		Vector3(0.331, 0.053, 0.369),
		PAINT,
		Basis(Vector3.RIGHT, 0.261)
	)
	box(pos + Vector3(0, 0, -0.114), Vector3(0.243, 0.138, 0.032), LAMP)
	box(pos + Vector3(0, 0.023, -0.133), Vector3(0.223, 0.032, 0.018), PALE)


func _disc(pos: Vector3, radius: float, side: float, lamp: Color) -> void:
	var x := Vector3.RIGHT * radius * side
	var y := Vector3.UP * radius
	var n := Vector3.BACK * 0.006 * side
	ring(pos, x, y, 0.0, BLACK, 14)
	ring(pos + n, x * 0.834, y * 0.834, 0.0, lamp, 14)
	ring(pos + n * 2, x * 0.495, y * 0.495, 0.0, TRIM)
	ring(pos + n * 3, x * 0.25, y * 0.25, 0.0, lamp, 8)


func _rear() -> void:
	var z := d.tail
	var h := d.sections[-1].z
	var w := d.sections[-1].y
	var y := d.floor_y
	_bumper(w, z, 1.0)
	var plate := Vector3(0, y + 0.294, z + 0.045)
	if d.id in ["tofu", "grt", "rocket"]:
		box(Vector3(0, h - 0.166, z + 0.007), Vector3(w * 1.978, 0.252, 0.063), TRIM)
	if d.id == "rocket":
		plate.y -= 0.083
		box(Vector3(0, h - 0.141, z + 0.043), Vector3(1.236, 0.051, 0.051), TAIL)
	if d.id == "bison":
		box(Vector3(0, h - 0.131, z + 0.052), Vector3(0.303, 0.086, 0.08), TRIM)
		box(Vector3(0, h - 0.114, z + 0.094), Vector3(0.24, 0.017, 0.015), METAL)
	if d.id == "comet":
		plate.y -= 0.055
	_plate(plate)
	for s: float in [-1.0, 1.0]:
		var pos := Vector3(s * w * 0.789, h - 0.166, z + 0.062)
		match d.id:
			"grt", "comet":
				var radius := 0.144 if d.id == "grt" else 0.132
				if d.id == "grt":
					_disc(pos - Vector3(s * 0.257, 0.0, 0), 0.117, 1.0, TAIL)
				else:
					oval(pos, Vector3(0.175, 0.131, 0.069), TRIM, 10, 4)
					pos.z += 0.067
				_disc(pos, radius, 1.0, TAIL)
			"rocket":
				pos.y += 0.023
				box(pos, Vector3(0.24, 0.091, 0.036), TAIL)
				box(pos + Vector3(0, 0.014, 0.015), Vector3(0.19, 0.024, 0.023), AMBER)
			"tofu":
				box(pos, Vector3(0.334, 0.136, 0.047), TAIL)
				box(pos + Vector3(-s * 0.209, 0, 0), Vector3(0.064, 0.133, 0.042), AMBER)
				box(pos + Vector3(-s * 0.283, 0, 0), Vector3(0.073, 0.133, 0.042), TAIL)
			_:
				pos.x = s * (w - 0.127)
				box(pos, Vector3(0.233, 0.39, 0.127), TRIM)
				box(pos + Vector3.BACK * 0.067, Vector3(0.163, 0.297, 0.039), TAIL)
				box(pos + Vector3(0, 0.027, 0.091), Vector3(0.165, 0.054, 0.023), AMBER)
		if s < 0 or d.id in ["grt", "rocket", "comet"]:
			var pipe := Vector3(s * w * 0.644, y + 0.072, z + 0.105)
			_exhaust(pipe)
		if d.id == "grt":
			joint = Joint.BUMPER
			for x: float in [0.091, 0.229, 0.358]:
				box(Vector3(s * x, y + 0.017, z + 0.069), Vector3(0.044, 0.149, 0.197), TRIM)
			joint = Joint.FIXED


func _plate(plate: Vector3) -> void:
	plate_mount = plate
	plate_joint = joint
	box(plate, Vector3(0.397, 0.178, 0.072), BLACK)
	box(plate + Vector3.BACK * 0.039, Vector3(0.338, 0.125, 0.025), Color("#ffe390"))
	# Embossed chevrons on the little licence plate.
	for x: float in [-0.086, 0.0, 0.086]:
		var dot := plate + Vector3(x, 0, 0.058)
		beam(dot + Vector3(-0.025, 0.035, 0), dot + Vector3(0.026, 0, 0), 0.017, 0.022, TRIM)
		beam(dot + Vector3(-0.025, -0.035, 0), dot + Vector3(0.026, 0, 0), 0.017, 0.022, TRIM)


func _exhaust(pipe: Vector3, size := 1.0) -> void:
	var x := Vector3.RIGHT * (0.089 * size)
	var y := Vector3.UP * (0.082 * size)
	oval(pipe - Vector3.BACK * 0.041, Vector3(0.101 * size, 0.094 * size, 0.135), TRIM, 10, 4)
	ring(pipe + Vector3.BACK * 0.096, x, y, 0.0, BLACK)
	ring(pipe + Vector3.BACK * 0.101, x, y, 0.766, METAL)


func _lamp(center: Vector3, radius: float, color: Color, rim := METAL) -> void:
	# A glass lens with a stepped, reflective surround.
	var axis := Vector3.FORWARD if center.z < 0 else Vector3.BACK
	var side := Vector3.RIGHT * axis.z * radius
	var up := Vector3.UP * radius
	oval(center, Vector3(radius, radius, radius * .42), rim, 12, 4)
	var level := center + axis * radius * .38
	ring(level, side * .84, up * .84, .0, BLACK)
	ring(level + axis * .004, side * .72, up * .72, .0, color)
	ring(level + axis * .008, side * .54, up * .54, .77, PALE)


func _wing(z: float, height: float, width: float, depth: float) -> void:
	for s: float in [-1.0, 1.0]:
		var stand := Vector3(s * width * 0.605, d.at(z).z - 0.02, z - 0.057)
		beam(stand, Vector3(stand.x, height, z), 0.061, 0.133, TRIM)
		if d.id == "grt":
			box(Vector3(s * width, height, z), Vector3(0.054, 0.176, depth + 0.111), PAINT)
	var color := TRIM if d.id == "tofu" else PAINT
	box(
		Vector3(0, height, z),
		Vector3(2.0 * width, 0.064, depth),
		color,
		Basis(Vector3.RIGHT, -0.126)
	)
	box(Vector3(0, height + 0.025, z + depth * 0.5), Vector3(2.0 * width, 0.025, 0.048), TRIM)


func _roof_lip() -> void:
	box(Vector3(0, d.roof_y + 0.014, 1.341), Vector3(1.433, 0.101, 0.283), TRIM)
	box(Vector3(0, d.roof_y, 1.484), Vector3(0.644, 0.063, 0.029), TAIL)
	beam(Vector3(-0.31, 1.06, 1.768), Vector3(0.425, 1.133, 1.689), 0.035, 0.042, BLACK)


func _truck_bed() -> void:
	box(Vector3(0, 1.161, 1.412), Vector3(1.685, 0.041, 1.544), TRIM)
	for i in range(-5, 6):
		box(Vector3(i * 0.131, 1.185, 1.429), Vector3(0.049, 0.03, 1.364), BLACK)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.819, 1.162, 1.425), Vector3(0.191, 0.175, 1.601), PAINT)
		box(Vector3(s * 0.819, 1.247, 1.425), Vector3(0.172, 0.041, 1.601), TRIM)
		var upright := Vector3(s * 0.691, 1.738, 0.718)
		beam(upright, Vector3(s * 0.764, 1.177, 0.717), 0.087, 0.088, TRIM)
		beam(upright, Vector3(s * 0.777, 1.192, 1.388), 0.081, 0.081, TRIM)
	box(Vector3(0, 1.741, 0.718), Vector3(1.461, 0.1, 0.133), TRIM)
	box(Vector3(0, 1.162, 2.166), Vector3(1.744, 0.133, 0.088), PAINT)
	for i in range(-2, 3):
		var marker := Vector3(i * 0.234, d.roof_y + 0.038, d.cabin.y + 0.079)
		box(marker, Vector3(0.156, 0.068, 0.125), TRIM)
		box(marker + Vector3.FORWARD * 0.063, Vector3(0.102, 0.037, 0.022), AMBER)


func _bonnet() -> void:
	joint = Joint.HOOD
	var z := d.nose + 0.438
	prism(
		PackedVector2Array(
			[
				Vector2(-0.376, 1.13),
				Vector2(-0.291, 1.231),
				Vector2(0.291, 1.231),
				Vector2(0.376, 1.13),
			]
		),
		z,
		0.547,
		PAINT
	)
	box(Vector3(0, 1.189, z), Vector3(0.541, 0.057, 0.018), BLACK)
	joint = Joint.FIXED


func _deck_stripe(x: float, width: float, color: Color) -> void:
	var across := Vector3.RIGHT * width * 0.5
	for i in range(1, d.sections.size()):
		var a := d.sections[i - 1]
		var b := d.sections[i]
		if a.x < d.cabin.x:
			b = d.at(minf(d.cabin.x, b.x))
		elif b.x > d.cabin.w:
			a = d.at(maxf(d.cabin.w, a.x))
		else:
			continue
		var start := Vector3(x, a.z + 0.004, a.x)
		var end := Vector3(x, b.z + 0.004, b.x)
		joint = Joint.HOOD if a.x < d.cabin.x else Joint.FIXED
		quad(start - across, start + across, end + across, end - across, Vector3.UP, color)
		joint = Joint.FIXED
	if d.id == "rocket":
		var start := Vector3(x, d.roof_y + 0.049, d.cabin.y)
		var end := Vector3(x, d.roof_y + 0.049, d.cabin.z)
		quad(start - across, start + across, end + across, end - across, Vector3.UP, color)


func _ducktail() -> void:
	var rot := Basis(Vector3.RIGHT, -0.262)
	box(Vector3(0, 0.855, 1.779), Vector3(1.541, 0.145, 0.247), PAINT, rot)
	box(Vector3(0, 0.947, 1.856), Vector3(1.587, 0.038, 0.174), TRIM, rot)


func _hood_vents() -> void:
	joint = Joint.HOOD
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var z := d.nose + 0.579 + i * 0.086
			var width := 0.223 - i * 0.024
			var pos := Vector3(s * 0.35, d.at(z).z + 0.013, z)
			box(pos, Vector3(width, 0.022, 0.058), TRIM, Basis(Vector3.UP, s * 0.176))
	joint = Joint.FIXED
