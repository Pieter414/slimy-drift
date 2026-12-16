extends "res://client/vehicles/mesh_builder.gd"
## Lofted shell, window frames, cockpit and door trim shared across the fleet.

const Spec := preload("res://client/vehicles/car_spec.gd")
const PAINT := Color(1, 1, 1, 2)
const GLASS := Color(0.14, 0.28, 0.395, 3)
const LAMP := Color(0.79, 0.965, 1.0, 4)
const TAIL := Color(1.0, 0.135, 0.232, 5)
const METAL := Color(0.737, 0.821, 0.878, 6)
const AMBER := Color(1, 0.63, 0.148, 4)
const ACCENT := Color(1, 1, 1, 7)
const BLACK := Color("#10172b")
const TRIM := Color("#222d42")
const EDGE := Color("#455470")
const PALE := Color("#f0fcfb")
enum Joint { FIXED, LEFT, RIGHT, HOOD, BUMPER, FORKS, ACCESSORY, CLOTH }

var d: Spec


func door_joint(s: float) -> int:
	return Joint.LEFT if s < 0. else Joint.RIGHT


func shell() -> void:
	# Cut the outer skin at the exact bonnet edge and the two door pillars.
	var stations := PackedFloat32Array([d.cabin.x, d.hinge.y, d.door_end])
	for point in d.sections:
		stations.append(point.x)
	for axle: float in [d.wheel_z.x, d.wheel_z.y]:
		var r := d.radius + 0.046
		stations.append(axle - r - 0.012)
		stations.append(axle + r + 0.012)
		for k in 11:
			stations.append(axle - r * cos(PI * k / 10.0))
	stations.sort()
	for s: float in [-1.0, 1.0]:
		var prev := PackedVector3Array()
		for z in stations:
			var line := _station(z, s)
			if not prev.is_empty():
				_join(prev, line, s)
			prev = line
		_end_cap(d.nose, s, Vector3.FORWARD)
		_end_cap(d.tail, s, Vector3.BACK)
		_arch(d.wheel_z.x, s)
		_arch(d.wheel_z.y, s)
		if d.id not in ["skiff", "derby", "winch", "bus", "sundae", "trans", "metro", "angkot", "medic", "oleng"]:
			_door(s)
		if d.id != "skiff":
			_side_details(s)
	if d.id == "skiff":
		box(Vector3(0, 0.373, 0.133), Vector3(1.24, 0.357, 3.44), BLACK)
		return
	var floor_height := 0.332 if d.id != "bison" else 0.48
	box(
		Vector3(0, d.floor_y + floor_height * 0.5, 0),
		Vector3(1.25, floor_height, d.tail - d.nose - 0.26),
		BLACK
	)


func _station(z: float, s: float) -> PackedVector3Array:
	var p := d.at(z)
	var w := p.y * s
	var h := p.z
	var floor_height := d.floor_y
	var distance := minf(absf(z - d.wheel_z.x), absf(z - d.wheel_z.y))
	var r := d.radius + 0.046
	if distance <= r + 0.00001:
		floor_height = d.radius + sqrt(maxf(r * r - distance * distance, 0.0))
	if d.id == "skiff":
		var bow := smoothstep(1.68, 2.35, -z)
		floor_height += bow * .478
		var keel := w * (1. - bow * .693)
		return PackedVector3Array([
			Vector3(0, h, z), Vector3(w * .82, h - .011, z),
			Vector3(w * 1.053, h + .018, z), Vector3(w * 1.038, h - .077, z),
			Vector3(w, maxf(h - .162, floor_height + .03), z),
			Vector3(keel, floor_height, z), Vector3(keel * .707, floor_height - .026, z),
		])
	var bulge := d.fender * (1.0 - smoothstep(0.28, 0.95, distance))
	var shoulder := maxf(h - 0.14 + bulge, floor_height + 0.037)
	return PackedVector3Array(
		[
			Vector3(0, h, z),
			Vector3(w * 0.53, h - 0.004, z),
			Vector3(w * 0.829, h - 0.021 + bulge, z),
			Vector3(w * 0.97, h - 0.071 + bulge, z),
			Vector3(w, shoulder, z),
			Vector3(w, floor_height, z),
			Vector3(w * 0.707, floor_height - 0.026, z),
		]
	)


func _join(a: PackedVector3Array, b: PackedVector3Array, s: float) -> void:
	var side := Vector3.RIGHT * s
	for i in 6:
		var normal := Vector3.UP if i <= 2 else side
		var color := PAINT
		if i == 5:
			color = BLACK
			normal = Vector3.DOWN
		elif i < 2 and d.id == "tofu" and b[0].z < -0.82:
			color = TRIM
		elif d.id == "skiff" and i in [2, 3]:
			color = Color("#065087") if i == 2 else Color("#00d0bb")
			normal = side
		elif i == 4:
			color = PAINT.darkened(0.062)
		var z := (a[i].z + b[i].z) * .5
		if i == 0 and z < d.cabin.x:
			_panel(a[i], a[i + 1], b[i + 1], b[i], normal, color, Joint.HOOD)
		elif i == 4 and z > d.hinge.y and z < d.door_end:
			_panel(a[i], a[i + 1], b[i + 1], b[i], normal, color, door_joint(s))
		else:
			quad(a[i], a[i + 1], b[i + 1], b[i], normal, color)


func _panel(
	a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color, id: int
) -> void:
	# The recessed inner shell stays in place. The darker backside of
	# the outer sheet becomes visible when a panel spins or swings out.
	var gap := normal * .044
	quad(a - gap, b - gap, c - gap, e - gap, normal, TRIM)
	joint = id
	quad(a, b, c, e, normal, color)
	quad(a, b, c, e, -normal, color.darkened(.35))
	joint = Joint.FIXED


func _end_cap(z: float, s: float, normal: Vector3) -> void:
	var row := _station(z, s)
	row.remove_at(6)
	row.append(Vector3(0, row[-1].y, z))
	# A rising gunwale or fender can reverse the first triangle, so use an
	# interior point and orient each face independently on these caps.
	var center := (row[0] + row[5]) * .5
	for i in row.size():
		face([center, row[i], row[(i + 1) % row.size()]], normal, PAINT)


func _arch(axle: float, s: float) -> void:
	var a: Vector3
	var b: Vector3
	var c: Vector3
	var wide := d.id in ["sprint", "bison", "tofu", "pip", "winch", "rsr", "bus", "safari",
		"trans", "metro", "oleng", "paje", "fort", "rover", "cyber"]
	for i in 11:
		var radial := Vector3(0, sin(PI * i / 10.0), -cos(PI * i / 10.0))
		var start := Vector3(0, d.radius, axle) + radial * (d.radius + 0.04)
		start.x = s * (d.at(start.z).y + 0.024)
		var end := start + radial * (0.066 if wide else 0.04)
		end.x = s * (d.at(end.z).y + 0.011)
		var inside := start - Vector3(s * 0.20, 0, 0)
		if i > 0:
			var color := TRIM if wide else PAINT
			quad(a, start, end, b, Vector3.RIGHT * s, color)
			quad(a, c, inside, start, -radial, BLACK)
		a = start
		b = end
		c = inside


func _door(s: float) -> void:
	var front := d.wheel_z.x + d.radius + 0.117
	var rear := d.wheel_z.y - d.radius - 0.117
	var y := d.floor_y
	var height := d.at(0).z
	var w := d.at(0).y
	var rail := TRIM if d.id in ["tofu", "bison", "sprint"] else PAINT.darkened(0.26)
	box(Vector3(s * (w - 0.011), y + 0.048, 0), Vector3(0.137, 0.123, rear - front), rail)
	box(Vector3(s * (w + 0.011), y, 0), Vector3(0.108, 0.035, rear - front + 0.06), BLACK)
	var handle_z := .205 if d.id in ["sprint", "avanzo", "xania", "innoy", "paje", "fort",
		"brio", "panther", "cyber", "rice", "rover", "fit"] else .382
	joint = door_joint(s)
	_handle(s, handle_z, height)
	joint = Joint.FIXED
	if d.id == "sprint":
		_handle(s, 0.825, height + 0.024)
	var seam_z := handle_z + 0.151
	var seam := Vector3(s * (d.at(seam_z).y + 0.002), height - 0.149, seam_z)
	beam(seam, seam - Vector3(0, height - y - 0.28, 0.047), 0.011, 0.013, PAINT.darkened(0.46))
	var start := Vector3(s * (d.at(front).y + 0.005), y + 0.18, front)
	var end := Vector3(s * (d.at(rear).y + 0.005), y + 0.18, rear)
	if d.id in ["grt", "rocket"]:
		var length := 0.41 if d.id == "grt" else 0.324
		var anchor := start if d.id == "grt" else end
		var dz := length if d.id == "grt" else -length
		var side := Vector3(s * 0.017, 0, 0)
		var vent := anchor + Vector3(0, 0.136, 0) + side
		quad(
			vent,
			vent + Vector3(0, 0.193, dz * 0.1),
			vent + Vector3(0, 0.18, dz),
			vent + Vector3(0, 0.116, dz * 0.83),
			side,
			TRIM
		)
		beam(
			vent + Vector3(s * 0.009, 0.127, dz * 0.13),
			vent + Vector3(s * 0.009, 0.144, dz * 0.74),
			0.012,
			0.023,
			METAL
		)
	elif d.id == "bison":
		box(Vector3(s * 0.976, y - 0.016, 0), Vector3(0.123, 0.061, 1.59), EDGE)
	elif d.id == "tofu":
		for i in range(1, d.sections.size()):
			var a := d.sections[i - 1]
			var b := d.sections[i]
			beam(
				Vector3(s * (a.y + 0.003), a.z - 0.18, a.x),
				Vector3(s * (b.y + 0.003), b.z - 0.18, b.x),
				0.016,
				0.074,
				BLACK
			)
	if d.id in ["sprint", "tofu", "comet", "rocket"]:
		var main := BLACK if d.id != "comet" else PALE
		var stripe := Color("#ffbc3d") if d.id == "tofu" else main
		beam(start, end, 0.024, 0.061, main)
		beam(start + Vector3.UP * 0.063, end + Vector3.UP * 0.063, 0.022, 0.016, stripe)


func _handle(s: float, z: float, height: float) -> void:
	var w := d.at(z).y
	box(Vector3(s * w, height - 0.189, z), Vector3(0.03, 0.047, 0.173), TRIM)
	box(Vector3(s * (w + 0.017), height - 0.176, z), Vector3(0.025, 0.019, 0.113), METAL)


func _side_details(s: float) -> void:
	# Marker lamps wrap around the tapered corners.
	for rear: bool in [false, true]:
		if d.id == "papaya" and not rear:
			continue
		var start := d.tail - 0.102 if rear else d.nose + 0.092
		var end := start - 0.123 if rear else start + 0.123
		var height := d.at(start).z * 0.584
		var a := Vector3((d.at(start).y + 0.007) * s, height, start)
		var b := Vector3((d.at(end).y + 0.007) * s, height, end)
		beam(a, b, 0.025, 0.063, TRIM)
		var n := Vector3(s * 0.014, 0, 0)
		beam(a.lerp(b, 0.09) + n, a.lerp(b, 0.91) + n, 0.016, 0.035, TAIL if rear else AMBER)
	if d.id == "grt":
		for i in 3:
			var z := -0.284 + i * 0.16
			var base := Vector3(s * (d.at(z).y + 0.011), 0.347, z)
			var top := base + Vector3(0, 0.173 + i * 0.061, 0.177)
			quad(
				base,
				base + Vector3.BACK * 0.103,
				top + Vector3.BACK * 0.093,
				top,
				Vector3.RIGHT * s,
				ACCENT
			)
	elif d.id == "bison":
		var pos := Vector3(s * 0.956, 0.591, -0.306)
		box(pos, Vector3(0.043, 0.093, 0.336), TRIM)
		for i in 3:
			box(
				pos + Vector3(s * 0.022, 0, -0.091 + i * 0.087), Vector3(0.012, 0.043, 0.044), METAL
			)
	elif d.id == "sprint":
		for i in 5:
			var p := Vector3(s * 0.879, 0.487 + 0.089 * (i % 2), 0.089 * i - 0.391)
			box(p, Vector3(0.014, 0.09, 0.09), TRIM)


func cabin() -> void:
	var z := d.cabin
	var belt := minf(d.at(z.x).z, d.at(z.w).z) - 0.034
	var width := d.roof_width + 0.133
	var top := d.roof_y
	var roof := _roof_color()
	_glass_end(z.x, z.y, belt, width, Vector3.FORWARD)
	if d.id == "comet":
		_roadster()
	else:
		_glass_end(z.w, z.z, belt, width, Vector3.BACK)
		var center := (z.y + z.z) * 0.5
		for s: float in [-1.0, 1.0]:
			var outside := Vector3.RIGHT * s
			var bottom_a := Vector3(width * s, belt, z.x)
			var bottom_b := Vector3(width * s, belt, z.w)
			var top_a := Vector3(s * d.roof_width, top, z.y)
			var top_b := Vector3(s * d.roof_width, top, z.z)
			quad(bottom_a, bottom_b, top_b, top_a, outside, roof)
			var glass_a := bottom_a.lerp(top_a, 0.08)
			var glass_b := bottom_b.lerp(top_b, 0.08)
			var front := bottom_a.lerp(top_a, 0.922)
			var back := bottom_b.lerp(top_b, 0.922)
			var inset := outside * 0.006
			var aa := glass_a.lerp(glass_b, 0.041) + inset
			var bb := glass_a.lerp(glass_b, 0.891) + inset
			var cc := front.lerp(back, 0.89) + inset
			var dd := front.lerp(back, 0.051) + inset
			quad(aa, bb, cc, dd, outside, BLACK)
			var divide := 0.61 if d.id == "sprint" else 0.706
			var long_roof := d.id in ["avanzo", "xania", "innoy", "paje", "fort", "panther", "rover"]
			if long_roof or d.id in ["brio", "fit", "rice"]:
				divide = .489 if long_roof else .57
			elif d.id in ["bison", "winch", "papaya", "zed", "egg", "oleng"]:
				divide = 0.984
			_side_glass(aa, bb, cc, dd, 0.012, divide - 0.009, outside)
			if long_roof:
				_side_glass(aa, bb, cc, dd, divide + .037, .787, outside)
				_side_glass(aa, bb, cc, dd, .829, .981, outside)
			elif divide < 0.92:
				_side_glass(aa, bb, cc, dd, divide + 0.037, 0.969, outside)
			if d.id == "derby":
				# The safety net is part of the same single-surface mesh.
				for i in range(1, 7):
					var u := 0.7 * i / 7.
					beam(aa.lerp(bb, u) + inset, dd.lerp(cc, u) + inset, .016, .023, EDGE)
				for i in range(1, 3):
					var v := i / 3.
					var low := aa.lerp(dd, v) + inset
					var high := bb.lerp(cc, v) + inset
					beam(low, low.lerp(high, .70), .019, .021, EDGE)
			beam(aa, bb, 0.03, 0.032, TRIM)
			var peak := Vector3(s * d.roof_width * 0.812, top + 0.044, center)
			var start := Vector3(s * d.roof_width * 0.846, top + 0.028, z.y)
			var end := Vector3(s * d.roof_width * 0.846, top + 0.028, z.z)
			quad(top_a, top_b, end, start, Vector3.UP, roof)
			quad(start, end, Vector3(0, peak.y, z.z), Vector3(0, peak.y, z.y), Vector3.UP, roof)
	for s: float in [-1.0, 1.0]:
		var pos := Vector3(s * (d.at(z.x).y + 0.088), belt + 0.137, z.x + 0.256)
		beam(Vector3(width * s, belt + 0.047, pos.z), pos, 0.064, 0.062, TRIM)
		oval(pos, Vector3(0.132, 0.083, 0.088), PAINT, 8, 4)
		oval(pos + Vector3(0, 0, 0.054), Vector3(0.11, 0.064, 0.042), TRIM, 8, 4)
		oval(pos + Vector3(0, 0, 0.077), Vector3(0.084, 0.046, 0.026), METAL, 8, 4)


func _roof_color() -> Color:
	if d.id in ["sprint", "papaya", "sting", "bull", "xania", "fort", "brio", "egg", "fit"]:
		return TRIM
	if d.id in ["pip", "sundae", "rice", "rover"]:
		return Color("#fff3cf")
	return PAINT


func _side_glass(
	a: Vector3, b: Vector3, c: Vector3, top: Vector3, u: float, v: float, out: Vector3
) -> void:
	var edge := out * 0.004
	var x := a.lerp(b, u)
	var y := a.lerp(b, v)
	var z := top.lerp(c, v)
	var w := top.lerp(c, u)
	quad(
		x.lerp(w, 0.051) + edge,
		y.lerp(z, 0.051) + edge,
		z.lerp(y, 0.06) + edge,
		w.lerp(x, 0.06) + edge,
		out,
		GLASS
	)


func _glass_end(bottom: float, top: float, y: float, w: float, out: Vector3) -> void:
	var a := Vector3(-w, y, bottom)
	var b := Vector3(w, y, bottom)
	var c := Vector3(d.roof_width, d.roof_y, top)
	var p := Vector3(-d.roof_width, d.roof_y, top)
	quad(a, b, c, p, out, TRIM)
	var offset := out * 0.008
	var left := a.lerp(p, 0.122) + offset
	var right := b.lerp(c, 0.122) + offset
	quad(
		left + Vector3.RIGHT * 0.042,
		right + Vector3.LEFT * 0.042,
		c.lerp(b, 0.06) + offset + Vector3.LEFT * 0.04,
		p.lerp(a, 0.06) + offset + Vector3.RIGHT * 0.04,
		out,
		GLASS
	)
	beam(a, p, 0.064, 0.066, PAINT)
	beam(b, c, 0.064, 0.066, PAINT)
	beam(c, p, 0.077, 0.066, _roof_color())
	if out == Vector3.FORWARD:
		beam(
			left.lerp(right, 0.11), left.lerp(right, 0.53) + Vector3.UP * 0.012, 0.033, 0.022, TRIM
		)
		beam(
			left.lerp(right, 0.54), left.lerp(right, 0.91) + Vector3.UP * 0.024, 0.033, 0.022, TRIM
		)


func _roadster() -> void:
	var z := d.cabin
	box(Vector3(0, 0.791, 0.111), Vector3(1.314, 0.081, 1.5), BLACK)
	box(Vector3(0, 0.906, 0.314), Vector3(0.822, 0.184, 0.651), TRIM)
	box(Vector3(0, 0.862, -0.37), Vector3(1.26, 0.096, 0.222), TRIM)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.65, 0.84, 0.158), Vector3(0.126, 0.074, 1.42), PAINT)
		var pos := Vector3(s * 0.393, 0.901, z.z)
		box(pos, Vector3(0.394, 0.251, 0.137), TRIM, Basis(Vector3.RIGHT, 0.17))
		box(pos + Vector3(0, 0.19, 0.025), Vector3(0.273, 0.138, 0.139), EDGE)
		for i in 6:
			var a := PI * i / 6.0
			var b := PI * (i + 1) / 6.0
			beam(
				pos + Vector3(0.202 * cos(a), 0.33 * sin(a), 0.15),
				pos + Vector3(0.202 * cos(b), 0.33 * sin(b), 0.15),
				0.061,
				0.057,
				TRIM
			)
