extends RefCounted
## Cross sections are (distance along Z, half-width, deck Y) in metres.
## Z runs from nose to tail. The roof, wheel openings and trim follow these lines.

var id: String
var sections: Array[Vector3]
var wheel_z: Vector2  # Front and rear axle
var radius: float
var track: float  # Half track
var floor_y := 0.17
var fender := 0.0  # Crown of the outer fender above the bonnet
var cabin: Vector4  # Foot of windscreen, leading and trailing roof, rear glass bottom
var roof_y: float
var roof_width: float
var mount: Vector3
var nose: float
var tail: float
var jelly: Color
var jelly_base: Color
var pivot := Vector2.ZERO # Optional cable or propeller pivot in the XY plane.
var wheel_count := 4
var hinge: Vector2 # Right door hinge in XZ. Left mirrors it.
var door_end: float
var hood_center: Vector3
var bumper_center: Vector3


func _init(model_id: String) -> void:
	id = model_id
	match id:
		"sprint":
			# Upright hot hatch with almost no rear overhang.
			sections = [
				Vector3(-1.94, 0.70, 0.76),
				Vector3(-1.75, 0.85, 0.86),
				Vector3(-1.18, 0.89, 0.94),
				Vector3(-0.66, 0.87, 0.97),
				Vector3(0.68, 0.87, 1.01),
				Vector3(1.28, 0.90, 1.03),
				Vector3(1.74, 0.85, 1.01),
				Vector3(1.9, 0.78, 0.96),
			]
			wheel_z = Vector2(-1.22, 1.22)
			radius = 0.34
			track = 0.792
			cabin = Vector4(-1.02, -0.43, 1.26, 1.78)
			roof_y = 1.57
			roof_width = 0.672
			jelly = Color("#ffae49")
			jelly_base = Color("#f36241")
		"tofu":
			# Low, angular wedge with a long, flat rear hatch.
			sections = [
				Vector3(-2.10, 0.77, 0.69),
				Vector3(-1.86, 0.84, 0.78),
				Vector3(-1.22, 0.877, 0.859),
				Vector3(-0.8, 0.85, 0.9),
				Vector3(0.7, 0.85, 0.921),
				Vector3(1.21, 0.887, 0.95),
				Vector3(1.93, 0.85, 0.933),
				Vector3(2.08, 0.78, 0.85),
			]
			wheel_z = Vector2(-1.26, 1.24)
			radius = 0.32
			track = 0.792
			cabin = Vector4(-0.95, -0.26, 0.65, 1.77)
			roof_y = 1.379
			roof_width = 0.62
			jelly = Color("#ff8ab1")
			jelly_base = Color("#e64389")
		"comet":
			# Two-seat open roadster.
			sections = [
				Vector3(-1.92, 0.56, 0.635),
				Vector3(-1.75, 0.769, 0.71),
				Vector3(-1.48, 0.856, 0.781),
				Vector3(-1.14, 0.875, 0.812),
				Vector3(-0.65, 0.81, 0.813),
				Vector3(0.53, 0.811, 0.797),
				Vector3(1.19, 0.893, 0.85),
				Vector3(1.72, 0.793, 0.811),
				Vector3(1.89, 0.651, 0.73),
			]
			wheel_z = Vector2(-1.15, 1.16)
			radius = 0.307
			track = 0.78
			cabin = Vector4(-0.697, -0.298, 0.7, 0.97)
			roof_y = 1.245
			roof_width = 0.61
			jelly = Color("#59f4e3")
			jelly_base = Color("#22a2dd")
		"bison":
			# Short-bed pickup. More arch clearance and taller sidewalls.
			sections = [
				Vector3(-2.25, 0.826, 1.047),
				Vector3(-2.08, 0.96, 1.14),
				Vector3(-1.42, 0.98, 1.16),
				Vector3(-0.8, 0.944, 1.154),
				Vector3(0.68, 0.944, 1.154),
				Vector3(1.425, 0.98, 1.16),
				Vector3(2.18, 0.936, 1.15),
				Vector3(2.258, 0.892, 1.058),
			]
			wheel_z = Vector2(-1.37, 1.38)
			radius = 0.407
			track = 0.894
			floor_y = 0.272
			cabin = Vector4(-1.06, -0.664, 0.427, 0.61)
			roof_y = 1.797
			roof_width = 0.748
			jelly = Color("#ffe35d")
			jelly_base = Color("#ff922c")
		"rocket":
			# Rounded rear-engine coupe with a continuous falling roofline.
			sections = [
				Vector3(-2.125, 0.56, 0.589),
				Vector3(-2.017, 0.778, 0.696),
				Vector3(-1.791, 0.868, 0.774),
				Vector3(-1.19, 0.913, 0.865),
				Vector3(-0.52, 0.862, 0.892),
				Vector3(0.55, 0.865, 0.889),
				Vector3(1.195, 0.973, 0.957),
				Vector3(1.65, 0.942, 0.87),
				Vector3(1.95, 0.807, 0.749),
				Vector3(2.09, 0.625, 0.67),
			]
			wheel_z = Vector2(-1.22, 1.16)
			radius = 0.343
			track = 0.83
			fender = 0.12
			cabin = Vector4(-0.98, -0.303, 0.383, 1.555)
			roof_y = 1.394
			roof_width = 0.615
			jelly = Color("#bb99ff")
			jelly_base = Color("#7e56ed")
		"papaya":
			# Cab-forward longtail with a low center deck and raised arches.
			sections = [
				Vector3(-2.226, 0.589, 0.524),
				Vector3(-2.067, 0.828, 0.593),
				Vector3(-1.706, 0.927, 0.674),
				Vector3(-1.269, 0.967, 0.749),
				Vector3(-0.791, 0.914, 0.796),
				Vector3(0.217, 0.889, 0.828),
				Vector3(0.873, 0.988, 0.889),
				Vector3(1.311, 1.021, 0.925),
				Vector3(1.914, 0.953, 0.857),
				Vector3(2.194, 0.842, 0.807),
			]
			wheel_z = Vector2(-1.278, 1.306)
			radius = 0.344
			track = 0.881
			floor_y = 0.14
			fender = 0.121
			cabin = Vector4(-1.252, -0.492, 0.278, 1.28)
			roof_y = 1.216
			roof_width = 0.562
			jelly = Color("#63eaff")
			jelly_base = Color("#2172d7")
		"zed":
			# Broad hips and a falling rear window over the rear axle.
			sections = [
				Vector3(-2.066, 0.668, 0.635),
				Vector3(-1.901, 0.833, 0.731),
				Vector3(-1.551, 0.887, 0.817),
				Vector3(-1.245, 0.923, 0.879),
				Vector3(-0.664, 0.891, 0.927),
				Vector3(0.654, 0.908, 0.966),
				Vector3(1.277, 0.976, 1.002),
				Vector3(1.75, 0.911, 0.997),
				Vector3(2.024, 0.771, 0.951),
			]
			wheel_z = Vector2(-1.245, 1.257)
			radius = 0.349
			track = 0.846
			fender = 0.068
			cabin = Vector4(-0.914, -0.217, 0.511, 1.817)
			roof_y = 1.39
			roof_width = 0.571
			jelly = Color("#ffbd63")
			jelly_base = Color("#e86d4b")
		"pony":
			# Vintage pony car, deep chrome nose and a long flat bonnet.
			sections = [
				Vector3(-2.269, 0.841, 0.874),
				Vector3(-2.063, 0.925, 0.931),
				Vector3(-1.36, 0.951, 0.942),
				Vector3(-0.767, 0.894, 0.947),
				Vector3(0.566, 0.893, 0.918),
				Vector3(0.831, 0.939, 0.987),
				Vector3(1.31, 0.968, 1.001),
				Vector3(2.036, 0.942, 0.939),
				Vector3(2.196, 0.878, 0.984),
			]
			wheel_z = Vector2(-1.327, 1.324)
			radius = 0.354
			track = 0.84
			floor_y = 0.188
			cabin = Vector4(-0.721, -0.242, 0.552, 1.641)
			roof_y = 1.434
			roof_width = 0.641
			jelly = Color("#ff9962")
			jelly_base = Color("#e3503e")
		"derby":
			# Broad low stock racer with a long tail for the kicking spoiler.
			sections = [
				Vector3(-2.254, 0.773, 0.665),
				Vector3(-2.021, 0.932, 0.764),
				Vector3(-1.377, 0.98, 0.891),
				Vector3(-0.885, 0.963, 0.956),
				Vector3(0.693, 0.963, 0.968),
				Vector3(1.29, 0.999, 0.986),
				Vector3(2.073, 0.972, 1.039),
				Vector3(2.248, 0.858, 1.026),
			]
			wheel_z = Vector2(-1.341, 1.312)
			radius = 0.352
			track = 0.886
			floor_y = 0.134
			cabin = Vector4(-1.141, -0.39, 0.581, 1.612)
			roof_y = 1.353
			roof_width = 0.682
			jelly = Color("#52ffd6")
			jelly_base = Color("#08a7ae")
		"winch":
			# Cab-over recovery truck, high front shoulders and a sunken bed.
			sections = [
				Vector3(-2.093, 0.83, 1.153),
				Vector3(-1.942, 0.944, 1.216),
				Vector3(-1.301, 0.972, 1.227),
				Vector3(-0.206, 0.95, 1.217),
				Vector3(-0.085, 0.929, 1.031),
				Vector3(0.676, 0.929, 1.009),
				Vector3(1.398, 0.966, 1.027),
				Vector3(2.182, 0.936, 1.013),
				Vector3(2.256, 0.875, 0.953),
			]
			wheel_z = Vector2(-1.278, 1.389)
			radius = 0.397
			track = 0.88
			floor_y = 0.232
			cabin = Vector4(-1.976, -1.712, -0.37, -0.224)
			roof_y = 1.867
			roof_width = 0.729
			jelly = Color("#ffcb34")
			jelly_base = Color("#fe6642")
			pivot = Vector2(.366, 1.836)
		"pip":
			# Tiny round-corner city saloon with wheels at the extremes.
			sections = [
				Vector3(-1.704, 0.604, 0.85),
				Vector3(-1.577, 0.747, 0.893),
				Vector3(-1.111, 0.783, 0.942),
				Vector3(-0.688, 0.779, 0.996),
				Vector3(0.682, 0.777, 1.004),
				Vector3(1.106, 0.789, 1.009),
				Vector3(1.53, 0.761, 0.977),
				Vector3(1.692, 0.668, 0.873),
			]
			wheel_z = Vector2(-1.122, 1.107)
			radius = 0.281
			track = 0.712
			cabin = Vector4(-0.864, -0.655, 1.112, 1.474)
			roof_y = 1.507
			roof_width = 0.614
			jelly = Color("#ff8ab8")
			jelly_base = Color("#e23a70")
		"skiff":
			# Open runabout. The pointed prow widens before the front axle.
			sections = [
				Vector3(-2.352, 0.076, 1.045),
				Vector3(-2.104, 0.459, 0.983),
				Vector3(-1.709, 0.801, 0.917),
				Vector3(-1.142, 0.948, 0.862),
				Vector3(-0.658, 0.952, 0.826),
				Vector3(0.682, 0.944, 0.838),
				Vector3(1.237, 0.933, 0.846),
				Vector3(1.863, 0.889, 0.891),
				Vector3(1.978, 0.83, 0.887),
			]
			wheel_z = Vector2(-1.083, 1.206)
			radius = 0.33
			track = 0.861
			floor_y = 0.194
			cabin = Vector4(-0.905, -0.589, 0.76, 1.051)
			roof_y = 1.281
			roof_width = 0.703
			jelly = Color("#6de5ff")
			jelly_base = Color("#4255c3")
			pivot = Vector2(0, .488)
		"sting":
			# High waist and flared wheel openings around a shallow glasshouse.
			sections = [
				Vector3(-2.203, 0.804, 0.827),
				Vector3(-2.086, 0.936, 0.853),
				Vector3(-1.312, 0.991, 0.961),
				Vector3(-0.842, 0.945, 1.028),
				Vector3(0.516, 0.934, 1.01),
				Vector3(1.307, 1.002, 1.062),
				Vector3(2.003, 0.943, 1.038),
				Vector3(2.164, 0.828, 0.987),
			]
			wheel_z = Vector2(-1.312, 1.29)
			radius = 0.366
			track = 0.895
			fender = 0.044
			cabin = Vector4(-0.882, -0.229, 0.71, 1.462)
			roof_y = 1.386
			roof_width = 0.646
			jelly = Color("#c196ff")
			jelly_base = Color("#5a32de")
		"rsr":
			# Long-travel rally coupe with the engine behind the rear axle.
			sections = [
				Vector3(-2.08, .66, .711), Vector3(-1.95, .82, .786),
				Vector3(-1.56, .92, .84), Vector3(-1.18, .962, .91),
				Vector3(-.72, .871, .958), Vector3(.45, .866, .97),
				Vector3(1.24, 1.008, 1.016), Vector3(1.68, .958, .915),
				Vector3(2.038, .792, .851),
			]
			wheel_z = Vector2(-1.25, 1.2)
			radius = .368
			track = .869
			floor_y = .237
			fender = .14
			cabin = Vector4(-.942, -.36, .525, 1.63)
			roof_y = 1.49
			roof_width = .609
			jelly = Color("#54fcd1")
			jelly_base = Color("#00bcba")
		"bull":
			# Pointed, low wedge with a forward glass canopy.
			sections = [
				Vector3(-2.258, .647, .454), Vector3(-2.06, .869, .511),
				Vector3(-1.706, .947, .62), Vector3(-1.323, .972, .746),
				Vector3(-.938, .915, .794), Vector3(.178, .89, .854),
				Vector3(.886, 1.006, .948), Vector3(1.302, 1.039, .997),
				Vector3(2.032, .972, .933), Vector3(2.189, .881, .916),
			]
			wheel_z = Vector2(-1.31, 1.323)
			radius = .35
			track = .9
			floor_y = .142
			fender = .125
			cabin = Vector4(-1.251, -.418, .436, 1.247)
			roof_y = 1.211
			roof_width = .548
			jelly = Color("#bf91ff")
			jelly_base = Color("#7437ed")
		"soup":
			sections = [
				Vector3(-2.233, .686, .654), Vector3(-2.094, .823, .741),
				Vector3(-1.764, .892, .797), Vector3(-1.296, .949, .853),
				Vector3(-.694, .881, .903), Vector3(.61, .896, .937),
				Vector3(1.285, .987, .974), Vector3(1.91, .939, .962),
				Vector3(2.198, .784, .913),
			]
			wheel_z = Vector2(-1.287, 1.284)
			radius = .343
			track = .857
			fender = .042
			cabin = Vector4(-.861, -.169, .615, 1.819)
			roof_y = 1.375
			roof_width = .596
			jelly = Color("#87ebff")
			jelly_base = Color("#0076ec")
		"brick":
			sections = [
				Vector3(-2.252, .812, .867), Vector3(-2.088, .905, .96),
				Vector3(-1.363, .922, .987), Vector3(-.87, .915, 1.003),
				Vector3(.569, .916, 1.036), Vector3(1.376, .935, 1.06),
				Vector3(2.209, .902, 1.059), Vector3(2.305, .876, 1.005),
			]
			wheel_z = Vector2(-1.367, 1.326)
			radius = .339
			track = .815
			cabin = Vector4(-.814, -.429, 1.891, 2.247)
			roof_y = 1.624
			roof_width = .706
			jelly = Color("#ffbb4c")
			jelly_base = Color("#ee5223")
		"bus":
			sections = [
				Vector3(-2.464, .779, 1.018), Vector3(-2.287, .944, 1.109),
				Vector3(-1.63, .968, 1.141), Vector3(-1.409, .989, 1.193),
				Vector3(2.335, .989, 1.193), Vector3(2.48, .912, 1.114),
			]
			wheel_z = Vector2(-1.744, 1.605)
			radius = .398
			track = .889
			floor_y = .224
			cabin = Vector4(-1.427, -1.26, 2.357, 2.452)
			roof_y = 2.08
			roof_width = .91
			jelly = Color("#b299ff")
			jelly_base = Color("#6542e8")
		"sundae":
			sections = [
				Vector3(-2.081, .739, .905), Vector3(-1.921, .923, 1.002),
				Vector3(-1.398, .94, 1.08), Vector3(-.971, .911, 1.124),
				Vector3(-.169, .918, 1.131), Vector3(.139, .963, 1.112),
				Vector3(2.01, .963, 1.112), Vector3(2.142, .904, 1.025),
			]
			wheel_z = Vector2(-1.391, 1.394)
			radius = .349
			track = .862
			floor_y = .192
			cabin = Vector4(-1.622, -1.23, -.149, -.047)
			roof_y = 1.848
			roof_width = .732
			jelly = Color("#47fbd4")
			jelly_base = Color("#149bb6")
		"peel":
			sections = [Vector3(-1.241, .572, .839), Vector3(1.196, .525, .846)]
			wheel_z = Vector2(-.739, .804)
			radius = .257
			track = .655
			wheel_count = 3
			cabin = Vector4(-.886, -.422, .635, .966)
			roof_y = 1.443
			roof_width = .463
			jelly = Color("#ffe354")
			jelly_base = Color("#ff9625")
		"cart":
			sections = [Vector3(-1.439, .632, 1.258), Vector3(1.426, .824, 1.511)]
			wheel_z = Vector2(-1.062, 1.034)
			radius = .202
			track = .665
			cabin = Vector4(-1.021, -.18, .734, 1.129)
			roof_y = 1.242
			roof_width = .584
			jelly = Color("#fc7aab")
			jelly_base = Color("#db2068")
		"fork":
			sections = [Vector3(-2.11, .745, .238), Vector3(-.923, .754, 1.026),
				Vector3(1.437, .856, 1.112), Vector3(1.672, .717, 1.042)]
			wheel_z = Vector2(-.643, 1.059)
			radius = .355
			track = .766
			cabin = Vector4(-.577, -.399, .742, .878)
			roof_y = 1.905
			roof_width = .618
			jelly = Color("#a1ff61")
			jelly_base = Color("#28b658")
		"chair":
			sections = [Vector3(-1.008, .629, .972), Vector3(1.018, .641, .956)]
			wheel_z = Vector2(-.853, .756)
			radius = .164
			track = .67
			wheel_count = 5
			cabin = Vector4(-.598, -.283, .537, .607)
			roof_y = 1.013
			roof_width = .572
			jelly = Color("#ffca56")
			jelly_base = Color("#fa722c")
		_:
			id = "grt"
			sections = [
				Vector3(-2.157, 0.752, 0.768),
				Vector3(-1.922, 0.913, 0.843),
				Vector3(-1.318, 0.955, 0.929),
				Vector3(-0.843, 0.891, 0.964),
				Vector3(0.548, 0.892, 0.964),
				Vector3(1.211, 0.97, 1.022),
				Vector3(1.878, 0.92, 0.997),
				Vector3(2.14, 0.808, 0.90),
			]
			wheel_z = Vector2(-1.312, 1.273)
			radius = 0.357
			track = 0.862
			cabin = Vector4(-1.033, -0.339, 0.542, 1.511)
			roof_y = 1.42
			roof_width = 0.636
			jelly = Color("#9afc56")
			jelly_base = Color("#22de9a")
	nose = sections[0].x
	tail = sections[-1].x
	mount = Vector3(0.0, roof_y + 0.015, (cabin.y + cabin.z) * 0.5)
	door_end = minf(.55, wheel_z.y - radius - .104)
	var leading := wheel_z.x + radius + .107
	hinge = Vector2(at(leading).y, leading)
	hood_center = Vector3(0., at(nose).z, (nose + cabin.x) * .5)
	bumper_center = Vector3(0., floor_y + .11, tail)
	match id:
		"comet":
			mount = Vector3(0.0, 0.991, 0.329)
		"skiff":
			mount = Vector3(0.0, 1.003, 0.181)
			bumper_center = Vector3(0., .71, tail + .11)
		"brick":
			mount.z = -.042
		"bus":
			mount.z = .094
			door_end = -.431
		"sundae":
			mount.z = -.711
			door_end = -.044
		"peel":
			hinge = Vector2(.575, -.39)
		"cart":
			mount.y = 1.382
			hinge = Vector2(.67, -1.24)
			bumper_center = Vector3(0., .426, 1.19)
			hood_center = Vector3(.24, 1.29, -.841)
		"fork":
			hinge = Vector2(.673, -.231)
			hood_center = Vector3(0., 1.251, 1.252)
		"chair":
			mount.y = 1.172
			hinge = Vector2(.631, -.369)
			bumper_center = Vector3(0., .876, .58)
			hood_center = Vector3(-.185, 1.29, -.615)


func at(z: float) -> Vector3:
	for i in range(1, sections.size()):
		var a := sections[i - 1]
		var b := sections[i]
		if z <= b.x:
			return a.lerp(b, clampf((z - a.x) / (b.x - a.x), 0, 1))
	return sections[-1]


func wheel(index: int) -> Vector3:
	if id == "peel" and index >= 2:
		return Vector3(0., radius, wheel_z.y)
	if id == "chair":
		# The front caster and two pairs of outriggers form a star.
		var angle: float = [-1., 1., -2., 0., 2.][index] * TAU / 5.
		return Vector3(sin(angle) * .88, radius, -cos(angle) * .88)
	var side := -1.0 if index % 2 == 0 else 1.0
	var z := wheel_z.x if index < 2 else wheel_z.y
	return Vector3(side * track, radius, z)
