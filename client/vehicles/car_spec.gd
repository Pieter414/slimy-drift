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
		"civic":
			sections = [
				Vector3(-2.063, .781, .704), Vector3(-1.89, .88, .84),
				Vector3(-1.23, .922, .947), Vector3(-.778, .893, .996),
				Vector3(.684, .892, 1.015), Vector3(1.245, .94, 1.034),
				Vector3(1.934, .891, .983), Vector3(2.045, .822, .951),
			]
			wheel_z = Vector2(-1.251, 1.225)
			radius = .336
			track = .821
			cabin = Vector4(-1.136, -.349, .863, 1.794)
			roof_y = 1.431
			roof_width = .654
			jelly = Color("#ff7ea9")
			jelly_base = Color("#e02f5e")
		"rotary":
			sections = [
				Vector3(-2.121, .657, .613), Vector3(-1.909, .86, .72),
				Vector3(-1.557, .945, .808), Vector3(-1.239, .945, .85),
				Vector3(-.865, .872, .875), Vector3(.529, .853, .914),
				Vector3(1.267, .964, .921), Vector3(1.858, .896, .882),
				Vector3(2.036, .827, .82),
			]
			wheel_z = Vector2(-1.268, 1.254)
			radius = .344
			track = .822
			fender = .117
			cabin = Vector4(-.891, -.266, .603, 1.478)
			roof_y = 1.386
			roof_width = .613
			jelly = Color("#ffdd41")
			jelly_base = Color("#fb672a")
		"rally":
			sections = [
				Vector3(-2.144, .755, .806), Vector3(-1.888, .932, .941),
				Vector3(-1.33, .965, .982), Vector3(-.951, .903, 1.032),
				Vector3(.664, .897, 1.021), Vector3(1.294, .966, 1.038),
				Vector3(1.971, .915, 1.014), Vector3(2.166, .859, .948),
			]
			wheel_z = Vector2(-1.313, 1.322)
			radius = .368
			track = .851
			floor_y = .196
			fender = .055
			cabin = Vector4(-.987, -.368, .812, 1.559)
			roof_y = 1.52
			roof_width = .634
			jelly = Color("#ffeb71")
			jelly_base = Color("#fe8529")
		"evo":
			sections = [
				Vector3(-2.13, .787, .765), Vector3(-2, .944, .864),
				Vector3(-1.32, .968, .963), Vector3(-.854, .887, .974),
				Vector3(.593, .869, .99), Vector3(1.232, .972, 1.002),
				Vector3(2.046, .937, .952), Vector3(2.185, .832, .926),
			]
			wheel_z = Vector2(-1.297, 1.29)
			radius = .35
			track = .862
			fender = .074
			cabin = Vector4(-.973, -.348, .701, 1.443)
			roof_y = 1.467
			roof_width = .657
			jelly = Color("#aa7bfc")
			jelly_base = Color("#7250de")
		"bug":
			sections = [
				Vector3(-2.265, .481, .582), Vector3(-2.104, .831, .704),
				Vector3(-1.801, .96, .76), Vector3(-1.35, 1.03, .809),
				Vector3(-.81, .939, .848), Vector3(.405, .956, .908),
				Vector3(1.338, 1.045, .964), Vector3(1.906, 1.006, .869),
				Vector3(2.188, .943, .788), Vector3(2.212, .883, .751),
			]
			wheel_z = Vector2(-1.332, 1.313)
			radius = .366
			track = .914
			floor_y = .14
			fender = .101
			cabin = Vector4(-1.158, -.407, .371, 1.258)
			roof_y = 1.246
			roof_width = .597
			jelly = Color("#ff9671")
			jelly_base = Color("#ec3475")
		"firenza":
			sections = [
				Vector3(-2.193, .572, .49), Vector3(-1.986, .891, .573),
				Vector3(-1.338, .98, .747), Vector3(-.85, .932, .763),
				Vector3(-.25, .893, .796), Vector3(.58, .944, .856),
				Vector3(1.316, 1.035, .927), Vector3(1.898, .921, .939),
				Vector3(2.223, .872, .861),
			]
			wheel_z = Vector2(-1.319, 1.288)
			radius = .339
			track = .891
			floor_y = .138
			fender = .148
			cabin = Vector4(-1.169, -.451, .304, 1.318)
			roof_y = 1.194
			roof_width = .594
			jelly = Color("#fdfd8c")
			jelly_base = Color("#f28925")
		"banso":
			sections = [
				Vector3(-2.121, .75, .874), Vector3(-1.973, .842, 1.003),
				Vector3(-1.294, .889, 1.114), Vector3(-.95, .89, 1.121),
				Vector3(.824, .899, 1.148), Vector3(1.4, .913, 1.149),
				Vector3(2.118, .853, 1.122), Vector3(2.183, .784, 1.086),
			]
			wheel_z = Vector2(-1.328, 1.31)
			radius = .33
			track = .791
			floor_y = .224
			cabin = Vector4(-1.37, -.682, 1.705, 2.124)
			roof_y = 1.784
			roof_width = .734
			jelly = Color("#93e053")
			jelly_base = Color("#22bc8e")
		"safari":
			sections = [
				Vector3(-1.804, .763, .986), Vector3(-1.697, .85, 1.037),
				Vector3(-1.08, .926, 1.074), Vector3(-.68, .839, 1.073),
				Vector3(.604, .839, 1.083), Vector3(1.126, .938, 1.084),
				Vector3(1.714, .858, 1.055), Vector3(1.755, .825, 1.022),
			]
			wheel_z = Vector2(-1.126, 1.137)
			radius = .407
			track = .861
			floor_y = .275
			cabin = Vector4(-.743, -.558, 1.52, 1.702)
			roof_y = 1.809
			roof_width = .713
			jelly = Color("#fdae6a")
			jelly_base = Color("#ef6a48")
		"bajaj":
			sections = [
				Vector3(-1.441, .216, .714), Vector3(-1.11, .543, .894),
				Vector3(-.588, .62, .932), Vector3(.788, .746, 1.059),
				Vector3(1.412, .689, 1.012),
			]
			wheel_z = Vector2(-1.038, .907)
			radius = .288
			track = .693
			wheel_count = 3
			cabin = Vector4(-1.143, -.842, 1.137, 1.397)
			roof_y = 1.805
			roof_width = .645
			jelly = Color("#ffcb5b")
			jelly_base = Color("#f96044")
		"medic":
			sections = [
				Vector3(-2.216, .768, .895), Vector3(-2.093, .908, 1.042),
				Vector3(-1.476, .939, 1.152), Vector3(-.86, .947, 1.154),
				Vector3(.712, .953, 1.147), Vector3(1.417, .954, 1.15),
				Vector3(2.181, .93, 1.145), Vector3(2.245, .893, 1.072),
			]
			wheel_z = Vector2(-1.472, 1.414)
			radius = .366
			track = .845
			floor_y = .199
			cabin = Vector4(-1.778, -1.346, 2.139, 2.224)
			roof_y = 1.984
			roof_width = .795
			jelly = Color("#ff8cbc")
			jelly_base = Color("#fd436e")
		"loo":
			sections = [
				Vector3(-1.183, .439, .733), Vector3(-.8, .628, .776),
				Vector3(.8, .649, .789), Vector3(1.166, .532, 1.058),
			]
			wheel_z = Vector2(-.727, .728)
			radius = .227
			track = .625
			cabin = Vector4(-.549, -.231, .367, .869)
			roof_y = .947
			roof_width = .566
			jelly = Color("#71fefc")
			jelly_base = Color("#2183f9")
		"fridge":
			sections = [
				Vector3(-1.294, .701, 1.133), Vector3(-.85, .767, 1.278),
				Vector3(.711, .726, 1.275), Vector3(1.245, .666, 1.118),
			]
			wheel_z = Vector2(-.837, .798)
			radius = .276
			track = .709
			cabin = Vector4(-.945, -.739, .785, .819)
			roof_y = 2.051
			roof_width = .694
			jelly = Color("#bee5ff")
			jelly_base = Color("#5b77ed")
		"trans":
			sections = [
				Vector3(-2.483, .862, .976), Vector3(-2.412, .979, 1.154),
				Vector3(-1.825, 1.01, 1.182), Vector3(1.716, 1.011, 1.193),
				Vector3(2.458, .987, 1.177), Vector3(2.508, .922, 1.084),
			]
			wheel_z = Vector2(-1.641, 1.55)
			radius = .369
			track = .917
			floor_y = .204
			cabin = Vector4(-2.462, -2.265, 2.399, 2.445)
			roof_y = 2.194
			roof_width = .961
			jelly = Color("#98ff56")
			jelly_base = Color("#0ea7a9")
		"metro":
			sections = [
				Vector3(-2.321, .758, .933), Vector3(-2.142, .932, 1.123),
				Vector3(-1.499, .963, 1.161), Vector3(1.547, .969, 1.168),
				Vector3(2.15, .95, 1.112), Vector3(2.31, .803, .994),
			]
			wheel_z = Vector2(-1.452, 1.465)
			radius = .353
			track = .876
			floor_y = .193
			cabin = Vector4(-2.186, -1.902, 2.092, 2.213)
			roof_y = 2.074
			roof_width = .907
			jelly = Color("#97fcff")
			jelly_base = Color("#2873ff")
		"angkot":
			sections = [
				Vector3(-1.957, .661, .863), Vector3(-1.831, .831, 1.042),
				Vector3(-1.245, .871, 1.116), Vector3(-.679, .87, 1.122),
				Vector3(1.119, .882, 1.137), Vector3(1.897, .874, 1.112),
				Vector3(1.948, .796, 1.071),
			]
			wheel_z = Vector2(-1.23, 1.225)
			radius = .313
			track = .787
			floor_y = .198
			cabin = Vector4(-1.635, -1.292, 1.728, 1.918)
			roof_y = 1.743
			roof_width = .747
			jelly = Color("#cc92fe")
			jelly_base = Color("#7e55fe")
		"flint":
			sections = [
				Vector3(-2.005, .863, .864), Vector3(-.905, .821, .925),
				Vector3(.867, .82, .924), Vector3(2.012, .851, .926),
			]
			wheel_z = Vector2(-1.389, 1.376)
			radius = .491
			track = .797
			floor_y = .202
			cabin = Vector4(-.967, -.723, .872, .997)
			roof_y = 1.929
			roof_width = .822
			jelly = Color("#92f36c")
			jelly_base = Color("#0caf99")
		"avanzo":
			sections = [
				Vector3(-2.039, .703, .827), Vector3(-1.934, .839, .933),
				Vector3(-1.324, .886, 1.027), Vector3(-.883, .872, 1.042),
				Vector3(.827, .875, 1.091), Vector3(1.283, .899, 1.099),
				Vector3(1.873, .847, 1.083), Vector3(2.022, .759, 1.025),
			]
			wheel_z = Vector2(-1.322, 1.282)
			radius = 0.323
			track = 0.798
			floor_y = 0.196
			cabin = Vector4(-1.264, -.627, 1.657, 1.972)
			roof_y = 1.704
			roof_width = 0.727
			jelly = Color("#ff9278")
			jelly_base = Color("#e83855")
		"xania":
			sections = [
				Vector3(-1.953, .698, .796), Vector3(-1.824, .835, .904),
				Vector3(-1.276, .873, .984), Vector3(-.62, .839, 1.029),
				Vector3(.74, .836, 1.074), Vector3(1.279, .877, 1.094),
				Vector3(1.803, .849, 1.085), Vector3(1.966, .789, .997),
			]
			wheel_z = Vector2(-1.29, 1.252)
			radius = 0.311
			track = 0.781
			floor_y = 0.177
			fender = 0.024
			cabin = Vector4(-1.232, -.552, 1.459, 1.868)
			roof_y = 1.62
			roof_width = 0.697
			jelly = Color("#fff169")
			jelly_base = Color("#ee9326")
		"innoy":
			sections = [
				Vector3(-2.194, .771, .959), Vector3(-2.001, .907, 1.077),
				Vector3(-1.396, .949, 1.123), Vector3(-.855, .909, 1.136),
				Vector3(.791, .912, 1.19), Vector3(1.426, .951, 1.222),
				Vector3(2.076, .901, 1.187), Vector3(2.194, .818, 1.094),
			]
			wheel_z = Vector2(-1.419, 1.371)
			radius = 0.365
			track = 0.854
			floor_y = 0.203
			fender = 0.036
			cabin = Vector4(-1.185, -.518, 1.7, 2.047)
			roof_y = 1.813
			roof_width = 0.76
			jelly = Color("#65fcf4")
			jelly_base = Color("#076ed6")
		"paje":
			sections = [
				Vector3(-2.205, .808, 1.051), Vector3(-2.052, .906, 1.132),
				Vector3(-1.39, .953, 1.199), Vector3(-.827, .9, 1.196),
				Vector3(.671, .908, 1.177), Vector3(1.389, .974, 1.201),
				Vector3(2.064, .901, 1.203), Vector3(2.188, .809, 1.127),
			]
			wheel_z = Vector2(-1.39, 1.406)
			radius = 0.41
			track = 0.881
			floor_y = 0.271
			fender = 0.048
			cabin = Vector4(-1.02, -.512, 1.742, 2.105)
			roof_y = 1.882
			roof_width = 0.758
			jelly = Color("#adff57")
			jelly_base = Color("#12ba86")
		"fort":
			sections = [
				Vector3(-2.224, .77, .964), Vector3(-2.052, .922, 1.104),
				Vector3(-1.392, .969, 1.137), Vector3(-.961, .944, 1.164),
				Vector3(.724, .942, 1.177), Vector3(1.367, .976, 1.196),
				Vector3(1.949, .929, 1.212), Vector3(2.207, .849, 1.096),
			]
			wheel_z = Vector2(-1.408, 1.342)
			radius = 0.401
			track = 0.878
			floor_y = 0.251
			fender = 0.009
			cabin = Vector4(-1.078, -.569, 1.467, 2.054)
			roof_y = 1.812
			roof_width = 0.736
			jelly = Color("#66c8ff")
			jelly_base = Color("#4b57ff")
		"brio":
			sections = [
				Vector3(-1.805, .605, .74), Vector3(-1.689, .791, .836),
				Vector3(-1.174, .853, .911), Vector3(-.616, .818, .949),
				Vector3(.617, .821, .991), Vector3(1.17, .864, 1.025),
				Vector3(1.722, .806, .986), Vector3(1.787, .712, .91),
			]
			wheel_z = Vector2(-1.168, 1.164)
			radius = 0.309
			track = 0.765
			floor_y = 0.165
			fender = 0.016
			cabin = Vector4(-1.088, -.431, 1.19, 1.642)
			roof_y = 1.469
			roof_width = 0.656
			jelly = Color("#ff8acb")
			jelly_base = Color("#de3976")
		"panther":
			sections = [
				Vector3(-2.104, .775, .954), Vector3(-1.977, .86, 1.043),
				Vector3(-1.386, .897, 1.066), Vector3(-.908, .887, 1.078),
				Vector3(.822, .888, 1.091), Vector3(1.377, .909, 1.098),
				Vector3(2.053, .867, 1.091), Vector3(2.107, .793, 1.054),
			]
			wheel_z = Vector2(-1.422, 1.355)
			radius = 0.358
			track = 0.821
			floor_y = 0.223
			cabin = Vector4(-1.046, -.678, 1.811, 2.063)
			roof_y = 1.786
			roof_width = 0.73
			jelly = Color("#ffb444")
			jelly_base = Color("#ef5c40")
		"oleng":
			sections = [
				Vector3(-2.354, .802, 1.119), Vector3(-2.24, .952, 1.218),
				Vector3(-1.674, .961, 1.237), Vector3(-.807, .957, 1.22),
				Vector3(-.588, .933, .981), Vector3(.987, .949, .972),
				Vector3(1.389, .966, .983), Vector3(2.363, .913, .918),
			]
			wheel_z = Vector2(-1.648, 1.375)
			radius = 0.374
			track = 0.883
			floor_y = 0.186
			cabin = Vector4(-2.387, -2.201, -.85, -.768)
			roof_y = 2.01
			roof_width = 0.841
			jelly = Color("#74ffb6")
			jelly_base = Color("#07a4df")
		"odong":
			sections = [
				Vector3(-2.154, .681, .949), Vector3(-1.958, .792, 1.11),
				Vector3(-1.248, .833, 1.13), Vector3(-.541, .919, 1.018),
				Vector3(1.264, .916, 1.073), Vector3(2.132, .912, 1.095),
			]
			wheel_z = Vector2(-1.373, 1.411)
			radius = 0.309
			track = 0.865
			floor_y = 0.187
			cabin = Vector4(-.556, -.491, 1.837, 1.907)
			roof_y = 1.94
			roof_width = 0.856
			jelly = Color("#ffdb36")
			jelly_base = Color("#eb6b14")
		"becak":
			sections = [
				Vector3(-1.451, .59, .78), Vector3(-1.172, .658, .91),
				Vector3(-.33, .637, 1.028), Vector3(.361, .609, 1.048),
				Vector3(.489, .241, .826), Vector3(1.415, .147, .714),
			]
			wheel_z = Vector2(-.738, 1.063)
			radius = 0.35
			track = 0.748
			floor_y = 0.231
			wheel_count = 3
			cabin = Vector4(-1.278, -.955, .386, .539)
			roof_y = 1.738
			roof_width = 0.672
			jelly = Color("#b1f85d")
			jelly_base = Color("#4a8e45")
		"cyber":
			sections = [
				Vector3(-2.31, .85, .991), Vector3(-2.057, .945, 1.058),
				Vector3(-1.489, .983, 1.105), Vector3(-.815, .959, 1.162),
				Vector3(.751, .953, 1.189), Vector3(1.481, .983, 1.181),
				Vector3(2.283, .914, 1.09),
			]
			wheel_z = Vector2(-1.488, 1.469)
			radius = 0.408
			track = 0.918
			floor_y = 0.246
			cabin = Vector4(-1.974, -.191, -.12, 2.11)
			roof_y = 1.806
			roof_width = 0.781
			jelly = Color("#bf98fd")
			jelly_base = Color("#7332d7")
		"egg":
			sections = [
				Vector3(-2.214, .489, .49), Vector3(-2.08, .812, .543),
				Vector3(-1.707, .954, .681), Vector3(-1.327, .997, .783),
				Vector3(-.817, .943, .817), Vector3(.03, .887, .817),
				Vector3(.643, .972, .896), Vector3(1.345, 1.023, .929),
				Vector3(1.962, .972, .887), Vector3(2.16, .812, .797),
			]
			wheel_z = Vector2(-1.322, 1.376)
			radius = 0.343
			track = 0.902
			floor_y = 0.12
			fender = 0.123
			cabin = Vector4(-1.313, -.436, .341, 1.345)
			roof_y = 1.186
			roof_width = 0.578
			jelly = Color("#7ef5ff")
			jelly_base = Color("#2698ff")
		"rice":
			sections = [
				Vector3(-2.371, .856, 1.074), Vector3(-2.233, .954, 1.129),
				Vector3(-1.55, .998, 1.141), Vector3(-.74, .96, 1.169),
				Vector3(.66, .955, 1.157), Vector3(1.506, .992, 1.148),
				Vector3(2.242, .96, 1.092), Vector3(2.385, .871, 1.017),
			]
			wheel_z = Vector2(-1.543, 1.511)
			radius = 0.379
			track = 0.891
			floor_y = 0.193
			fender = 0.027
			cabin = Vector4(-.991, -.527, 1.106, 1.861)
			roof_y = 1.711
			roof_width = 0.757
			jelly = Color("#f7ff80")
			jelly_base = Color("#d98523")
		"rover":
			sections = [
				Vector3(-2.161, .858, 1.111), Vector3(-2.093, .944, 1.148),
				Vector3(-1.383, .972, 1.16), Vector3(-.724, .916, 1.175),
				Vector3(.599, .914, 1.16), Vector3(1.299, .962, 1.174),
				Vector3(1.982, .894, 1.131),
			]
			wheel_z = Vector2(-1.386, 1.277)
			radius = 0.423
			track = 0.892
			floor_y = 0.289
			fender = 0.017
			cabin = Vector4(-.902, -.644, 1.799, 1.938)
			roof_y = 1.917
			roof_width = 0.813
			jelly = Color("#feb77c")
			jelly_base = Color("#fb493b")
		"fit":
			sections = [
				Vector3(-1.88, .719, .687), Vector3(-1.732, .845, .751),
				Vector3(-1.214, .891, .879), Vector3(-.726, .872, .95),
				Vector3(.712, .88, 1.038), Vector3(1.237, .914, 1.067),
				Vector3(1.68, .854, 1.057), Vector3(1.866, .767, .984),
			]
			wheel_z = Vector2(-1.193, 1.221)
			radius = 0.325
			track = 0.794
			floor_y = 0.141
			fender = 0.052
			cabin = Vector4(-1.372, -.494, 1.143, 1.666)
			roof_y = 1.516
			roof_width = 0.637
			jelly = Color("#70fff6")
			jelly_base = Color("#00a8c0")
		"plow":
			sections = [
				Vector3(-1.789, .506, 1.204), Vector3(-1.315, .521, 1.271),
				Vector3(-.382, .552, 1.291), Vector3(.184, .622, 1.26),
				Vector3(1.682, .671, 1.218),
			]
			wheel_z = Vector2(-1.233, .98)
			radius = 0.345
			track = 0.818
			floor_y = 0.282
			cabin = Vector4(-.359, -.207, 1.225, 1.378)
			roof_y = 2.124
			roof_width = 0.677
			jelly = Color("#fece43")
			jelly_base = Color("#ef5d10")
		"digger":
			sections = [
				Vector3(-2.35, .447, .931), Vector3(-1.399, .644, .883),
				Vector3(-.786, .816, 1.139), Vector3(.603, .812, 1.173),
				Vector3(1.765, .868, 1.211),
			]
			wheel_z = Vector2(-.962, .998)
			radius = 0.419
			track = 0.827
			floor_y = 0.246
			cabin = Vector4(-.858, -.695, .557, .631)
			roof_y = 1.934
			roof_width = 0.651
			jelly = Color("#8ec7ff")
			jelly_base = Color("#334ddd")
		"carpet":
			sections = [
				Vector3(-1.682, .842, .632), Vector3(-1.263, .863, .463),
				Vector3(-.65, .864, .433), Vector3(.69, .879, .442),
				Vector3(1.682, .866, .588),
			]
			wheel_z = Vector2(-1.139, 1.133)
			radius = 0.173
			track = 0.671
			floor_y = 0.307
			cabin = Vector4(-1.112, -.701, .596, .987)
			roof_y = 0.479
			roof_width = 0.692
			jelly = Color("#fcc85a")
			jelly_base = Color("#dd495e")
		"coffin":
			sections = [
				Vector3(-1.506, .504, .757), Vector3(-.471, .741, .837),
				Vector3(.715, .658, .816), Vector3(1.49, .502, .761),
			]
			wheel_z = Vector2(-.931, .958)
			radius = 0.268
			track = 0.694
			floor_y = 0.175
			cabin = Vector4(-.706, -.357, .648, .895)
			roof_y = 0.917
			roof_width = 0.602
			jelly = Color("#adefff")
			jelly_base = Color("#8484ff")
		"desk":
			sections = [
				Vector3(-1.147, .769, 1.038), Vector3(-.651, .843, 1.038),
				Vector3(.516, .845, 1.043), Vector3(1.15, .819, 1.059),
			]
			wheel_z = Vector2(-.79, .759)
			radius = 0.188
			track = 0.735
			floor_y = 0.182
			cabin = Vector4(-.571, -.32, .414, .689)
			roof_y = 1.026
			roof_width = 0.738
			jelly = Color("#bafe6d")
			jelly_base = Color("#31b77f")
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
		"avanzo":
			mount.z = -.091
		"panther", "rover":
			mount.z = -.203
		"paje":
			mount.z = .367
		"oleng":
			mount.z = -1.509
			door_end = -.797
			hood_center = Vector3(0., 1.059, -2.355)
			bumper_center = Vector3(0., .372, 2.412)
		"odong":
			mount.z = .474
			hinge = Vector2(.882, -.477)
			hood_center = Vector3(0., 1.27, -1.56)
			bumper_center = Vector3(0., .329, 2.119)
		"becak":
			mount.z = -.37
			hinge = Vector2(.629, -.86)
			hood_center = Vector3(0., .74, -1.242)
			bumper_center = Vector3(0., .658, 1.2)
		"cyber":
			mount.z = -.122
		"plow":
			mount.z = .531
			hinge = Vector2(.649, -.373)
			hood_center = Vector3(0., 1.24, -1.119)
			bumper_center = Vector3(0., .57, 1.69)
		"digger":
			mount = Vector3(-.404, 1.998, -.092)
			hinge = Vector2(.774, -.63)
			hood_center = Vector3(0., 1.269, 1.131)
			bumper_center = Vector3(0., .793, 1.69)
		"carpet":
			mount = Vector3(.0, .529, .05)
			hinge = Vector2(.86, -.809)
			hood_center = Vector3(0., .52, -1.291)
			bumper_center = Vector3(0., .581, 1.663)
		"coffin":
			mount = Vector3(.0, .914, .145)
			hinge = Vector2(.741, -.479)
			hood_center = Vector3(0., .887, -.871)
			bumper_center = Vector3(0., .335, 1.523)
		"desk":
			mount = Vector3(.0, 1.104, .288)
			hinge = Vector2(.797, -.418)
			hood_center = Vector3(-.674, 1.213, -.593)
			bumper_center = Vector3(0., .29, .993)
		"comet":
			mount = Vector3(0.0, 0.991, 0.329)
		"skiff":
			mount = Vector3(0.0, 1.003, 0.181)
			bumper_center = Vector3(0., .71, tail + .11)
		"bajaj":
			hinge = Vector2(.613, -.522)
			hood_center = Vector3(0., .942, -1.203)
			bumper_center = Vector3(0., .45, 1.408)
		"medic":
			mount.z = .124
		"banso":
			mount.z = -.101
		"trans", "metro", "angkot":
			mount.z = -.326
			hinge = Vector2(track + .094, wheel_z.x + radius + .078)
			door_end = -.269
		"loo":
			mount = Vector3(0., 1.027, -.184)
			hinge = Vector2(.625, -.36)
			hood_center = Vector3(0., .783, -.985)
			bumper_center = Vector3(0., .31, 1.041)
		"fridge":
			hinge = Vector2(.725, -.758)
			hood_center = Vector3(0., .788, -1.038)
			bumper_center = Vector3(0., .328, 1.126)
		"flint":
			mount = Vector3(.01, 1.978, .078)
			hinge = Vector2(.82, -.736)
			hood_center = Vector3(0., .926, -1.36)
			bumper_center = Vector3(0., .512, 1.926)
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
	if id == "bajaj":
		# One steerable wheel, then the wide rear axle.
		if index == 0:
			return Vector3(0., radius, wheel_z.x)
		return Vector3(-track if index == 1 else track, radius, wheel_z.y)
	if id in ["peel", "becak"] and index >= 2:
		return Vector3(0., radius, wheel_z.y)
	if id == "chair":
		# The front caster and two pairs of outriggers form a star.
		var angle: float = [-1., 1., -2., 0., 2.][index] * TAU / 5.
		return Vector3(sin(angle) * .88, radius, -cos(angle) * .88)
	var side := -1.0 if index % 2 == 0 else 1.0
	var z := wheel_z.x if index < 2 else wheel_z.y
	if id == "plow" and index >= 2:
		return Vector3(side * track, radius * 1.69, z)
	return Vector3(side * track, radius, z)


func rear_wheel(index: int) -> Vector3:
	return wheel(1 + index) if id == "bajaj" else wheel(2 if index == 0 else wheel_count - 1)
