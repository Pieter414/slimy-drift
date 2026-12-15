extends "res://client/vehicles/mesh_builder.gd"
## Part IDs in the mesh drive the deforming jelly shader. The face and arms
## follow the same stretch and bend field as the soft body.

const Style := preload("res://client/game/driver_style.gd")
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
const ROSE := Color(1., .14, .35, 9)


func make(model: String, style := 0) -> ArrayMesh:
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
	var expression := Style.read(style, "face")
	for s: float in [-1.0, 1.0]:
		oval(Vector3(s * 0.431, 0.15, 0.192), Vector3(0.158, 0.123, 0.145), HAND, 9, 5)
		var eye := Vector3(s * 0.156, 0.358, 0.339)
		var axis := Basis(Vector3.UP, s * 0.33) * Basis(Vector3.RIGHT, -0.255)
		_eye(eye, axis, s, expression)
		oval(
			Vector3(s * 0.25, 0.274, 0.315),
			Vector3(0.074, 0.031, 0.021),
			CHEEK,
			10,
			4,
			Basis(Vector3.UP, s * 0.573) * Basis(Vector3.RIGHT, -0.161)
		)
	match expression:
		1:
			oval(Vector3(0, .234, .424), Vector3(.052, .065, .018), MOUTH)
			oval(Vector3(0, .205, .438), Vector3(.035, .018, .008), TONGUE)
		2:
			oval(Vector3(0, .232, .423), Vector3(.112, .042, .017), MOUTH)
			oval(Vector3(0, .235, .435), Vector3(.092, .031, .009), Color(1, .99, .90, 3))
		_:
			_smile()
	_glasses(Style.read(style, "glasses"))
	oval(
		Vector3(-0.125, 0.58, 0.242),
		Vector3(0.102, 0.039, 0.038),
		SHINE,
		10,
		4,
		Basis(Vector3.UP, -0.441) * Basis(Vector3.BACK, 0.411)
	)
	oval(Vector3(-0.232, 0.51, 0.226), Vector3(0.032, 0.029, 0.032), SHINE, 8, 4)
	_hat(Style.read(style, "hat"), model)
	return build()


func _eye(pos: Vector3, axis: Basis, s: float, expression: int) -> void:
	if expression == 3:
		var red := Color(ROSE, 2)
		for sign_x: float in [-1., 1.]:
			var bulb := pos + axis * Vector3(.033 * sign_x, .03, .009)
			oval(bulb, Vector3(.05, .05, .028), red, 8, 4, axis)
		var base := pos + axis.z * .034
		face([base - axis.x * .079 + axis.y * .021, base + axis.x * .079 + axis.y * .021,
			base - axis.y * .081], axis.z, red)
		oval(pos + axis * Vector3(-.038, .043, .036), Vector3.ONE * .014, GLINT, 6, 3)
		return
	var radii := Vector3(.061, .091, .033)
	if expression == 1:
		radii = Vector3(.047, .053, .031)
	elif expression == 2:
		var slant := Basis(Vector3.BACK, s * .43)
		oval(pos + axis * Vector3(0, .062, .027), Vector3(.106, .027, .018), EYE, 9, 4, axis * slant)
		radii.y = .068
	oval(pos, radii, EYE, 12, 6, axis)
	oval(pos + axis * Vector3(-.014, .022, .031), Vector3(.019, .022, .012), GLINT, 8, 4)
	oval(pos + axis * Vector3(.018, -.029, .031), Vector3(.009, .009, .008), GLINT, 6, 3)


func _glasses(choice: int) -> void:
	if not choice:
		return
	# UV part 9 follows the head, independently of the blink field.
	box(Vector3(0, .384, .418), Vector3(.14, .024, .02), NAVY)
	for s: float in [-1., 1.]:
		var pos := Vector3(s * .159, .369, .392)
		var axis := Basis(Vector3.UP, .36 * s) * Basis(Vector3.RIGHT, -.18)
		beam(pos + axis.x * (.097 * s), Vector3(s * .406, .372, .024), .029, .029, NAVY)
		if choice == 1:
			ring(pos, axis.x * .135, axis.y * .131, .815, NAVY, 14)
			ring(pos + axis.z * .002, axis.x * .111, axis.y * .108, .936, GOLD, 14)
		elif choice == 2:
			oval(pos, Vector3(.157, .124, .026), NAVY, 10, 5, axis)
			var top := pos + axis.y * .095
			box(top, Vector3(.32, .043, .03), NAVY, axis)
			for i in 2:
				var reflection := pos + axis * Vector3(-.044 + i * .058, .005, .027)
				box(reflection, Vector3(.029 - i * .013, .131, .008), CYAN, axis * Basis(Vector3.BACK, -.53))
		else:
			var lens := Basis(Vector3.UP, s * .23)
			box(pos, Vector3(.352, .185, .057), NAVY, lens)
			box(pos + lens.z * .031, Vector3(.333, .134, .018), CYAN, lens)
			box(pos + lens * Vector3(0, -.031, .044), Vector3(.329, .061, .014), Color(.12, .42, .99, 9), lens)
			box(pos + lens.x * (.173 * s), Vector3(.048, .15, .072), ROSE, lens)


func _hat(choice: int, model: String) -> void:
	match choice:
		0:
			_crown(model)
		1:
			oval(Vector3(.036, .612, -.021), Vector3(.305, .219, .287), ROSE, 14, 6)
			oval(Vector3(.036, .606, .182), Vector3(.319, .032, .296), NAVY, 12, 4)
			oval(Vector3(.036, .831, -.025), Vector3(.041, .023, .041), GOLD, 8, 4)
			var axis := Basis(Vector3.RIGHT, -.45)
			var badge := Vector3(.038, .711, .244)
			ring(badge, axis.x * .078, axis.y * .074, 0., IVORY, 10)
			ring(badge + axis.z * .004, axis.x * .044, axis.y * .045, .5, ROSE, 8)
		2:
			_sailor()
		3:
			_crown("pony")
		4:
			_crown("winch")
		5:
			var cream := Color(.99, .96, .97, 9)
			oval(Vector3(.041, .75, 0), Vector3(.24, .205, .237), cream, 10, 5)
			oval(Vector3(.041, .709, 0), Vector3(.27, .053, .254), ROSE, 12, 4)
			for i in 6:
				var angle := i * TAU / 6.
				var puff := Vector3(.041 + .155 * cos(angle), .881, .152 * sin(angle))
				oval(puff, Vector3(.148, .159, .145), cream if i % 2 else IVORY, 8, 5)
			oval(Vector3(.041, .949, 0), Vector3(.165, .127, .176), cream, 9, 5)
		6:
			var center := Vector3(.035, .86, 0)
			var axis := Basis(Vector3.BACK, -.273) * Basis(Vector3.RIGHT, .18)
			oval(center, Vector3(.179, .164, .18), CYAN, 12, 7)
			ring(center, axis.x * .371, axis.z * .365, .62, GOLD, 20)
			ring(center, -axis.x * .371, axis.z * .365, .62, GOLD, 20)
			oval(center + axis * Vector3(-.312, .067, .099), Vector3.ONE * .067, ROSE, 8, 5)
		7:
			_tiara()


func _tiara() -> void:
	var center := Vector3(.042, .683, 0)
	oval(center, Vector3(.252, .09, .232), GOLD, 14, 4)
	oval(center + Vector3.UP * .07, Vector3(.187, .136, .174), ROSE, 12, 6)
	for i in 7:
		var angle := i * TAU / 7.
		var radial := Vector3(sin(angle), 0, cos(angle))
		var rim := Vector3.UP.cross(radial)
		var bottom := center + radial * .21
		var tip := center + radial * .251 + Vector3.UP * (.253 if i == 0 else .205)
		for side in [-1., 1.]:
			face([bottom - rim * .108, bottom + rim * .108, tip], radial * side, GOLD)
		oval(tip, Vector3.ONE * .038, IVORY, 7, 4)
		oval(bottom + radial * .026 + Vector3.UP * .056, Vector3.ONE * .043,
			CYAN if i % 2 else ROSE, 7, 4)


func _crown(model: String) -> void:
	# The tip spring carries a different little silhouette on every car.
	match model:
		"civic":
			# Stiff little ears and the tiny striped hairband between them.
			for s: float in [-1., 1.]:
				var edge := Vector2(.177*s, .586)
				prism([edge + Vector2(.162*s,-.052), edge + Vector2(.114*s,.223),
					edge + Vector2(-.092*s,.036)], -.035, .131, NAVY)
				prism([edge + Vector2(.12*s,.003), edge + Vector2(.105*s,.159),
					edge + Vector2(-.026*s,.041)], .098, .021, ROSE)
			box(Vector3(.031,.62,.169),Vector3(.308,.082,.103),IVORY)
			oval(Vector3(.042,.621,.223),Vector3(.033,.033,.018),ROSE,8,4)
		"rotary":
			# A triangular rotor on a brass stand.
			var middle := Vector3(.043,.825,.032)
			box(middle-Vector3.UP*.112,Vector3(.041,.147,.046),GOLD)
			prism([Vector2(-.126,.926),Vector2(.039,.683),Vector2(.205,.926)],0.,.071,NAVY)
			ring(middle+Vector3.BACK*.042,Vector3.RIGHT*.071,Vector3.UP*.071,.58,GOLD)
		"rally":
			# Knitted winter cap with a yellow bobble.
			oval(Vector3(.043,.701,0.),Vector3(.301,.173,.261),NAVY,12,5)
			oval(Vector3(.043,.638,0.),Vector3(.341,.074,.302),GOLD,12,4)
			oval(Vector3(.06,.897,0.),Vector3.ONE*.082,GOLD,8,4)
		"evo":
			# Three standing hair tufts follow the roof fins.
			for i in 3:
				oval(Vector3(.054,.766-.029*i,.134-.124*i),Vector3(.07,.174-.023*i,.081),
					ROSE if i != 1 else IVORY,8,4,Basis(Vector3.RIGHT,-.324))
		"bug":
			# Racing monocle and top hat.
			oval(Vector3(.014,.673,0.),Vector3(.304,.039,.271),NAVY,12,4)
			box(Vector3(.014,.767,0.),Vector3(.32,.213,.322),NAVY)
			box(Vector3(.014,.731,0.),Vector3(.333,.054,.333),CYAN)
		"firenza":
			var tie := Basis(Vector3.BACK,.139)
			oval(Vector3(.023,.719,0.),Vector3(.35,.118,.282),ROSE,12,5,tie)
			oval(Vector3(.091,.848,0.),Vector3(.052,.032,.038),ROSE,8,4)
			box(Vector3(.137,.71,.242),Vector3(.075,.124,.038),GOLD,tie)
		"banso":
			# Wind-up key from a tin car.
			box(Vector3(.061,.798,0.),Vector3(.062,.253,.051),NAVY)
			for s: float in [-1.,1.]:
				ring(Vector3(.054+s*.102,.9,.048),Vector3.RIGHT*.119,Vector3.UP*.114,.58,GOLD)
		"safari":
			oval(Vector3(.05,.639,0.),Vector3(.38,.035,.324),GOLD,12,4)
			oval(Vector3(.05,.675,0.),Vector3(.261,.154,.242),IVORY,12,6)
			oval(Vector3(.05,.678,0.),Vector3(.291,.057,.266),ORANGE,12,4)
			box(Vector3(.031,.693,.264),Vector3(.064,.067,.028),NAVY)
		"bajaj":
			# A tiny roof sign.
			oval(Vector3(.039,.699,0.),Vector3(.255,.067,.179),NAVY)
			box(Vector3(.039,.78,.011),Vector3(.343,.136,.131),GOLD)
			for i in range(-1,2):
				box(Vector3(.039+.092*i,.783,.078),Vector3(.048,.078,.018),NAVY)
		"medic":
			# Blue cap and heartbeat pin.
			oval(Vector3(.018,.685,0.),Vector3(.291,.142,.248),IVORY)
			box(Vector3(.02,.694,.212),Vector3(.273,.11,.04),NAVY)
			beam(Vector3(-.081,.693,.243),Vector3(.021,.733,.243),.017,.019,CYAN)
			beam(Vector3(.021,.733,.243),Vector3(.039,.654,.243),.017,.019,CYAN)
			beam(Vector3(.039,.654,.243),Vector3(.125,.69,.243),.017,.019,CYAN)
		"loo":
			for p: Vector3 in [Vector3(-.072,.767,.086),Vector3(.101,.825,.064),
					Vector3(.161,.726,-.122),Vector3(.232,.939,.086)]:
				_drop(p, .061 if p.y > .89 else .117)
		"fridge":
			# Pink ice pop in a paper wrapper.
			box(Vector3(.067,.782,0.),Vector3(.041,.273,.042),GOLD)
			box(Vector3(.067,.88,0.),Vector3(.189,.231,.138),ROSE)
			oval(Vector3(.067,.997,0.),Vector3(.096,.081,.071),ROSE)
			box(Vector3(.02,.927,.074),Vector3(.022,.147,.01),IVORY)
		"trans":
			_conductor(NAVY, GOLD)
			box(Vector3(-.263,.457,.011),Vector3(.167,.104,.095),NAVY)
			beam(Vector3(-.307,.488,.01),Vector3(-.337,.909,.01),.018,.022,NAVY)
		"metro":
			_conductor(IVORY, CYAN)
			for s: float in [-1.,1.]:
				beam(Vector3(.041,.793,-.041),Vector3(.033+.172*s,.918,-.074),.039,.037,NAVY)
				oval(Vector3(.033+.178*s,.918,-.074),Vector3.ONE*.066,CYAN,8,4)
		"angkot":
			# A bright folded bandana, tied at the side.
			oval(Vector3(.014,.626,-.021),Vector3(.313,.062,.277),CYAN,12,4)
			oval(Vector3(.293,.623,.063),Vector3.ONE*.086,NAVY,8,4)
			for s: float in [-1.,1.]:
				oval(Vector3(.389,.624+.083*s,.054),Vector3(.138,.061,.059),
					CYAN,8,4,Basis(Vector3.BACK,s*.681))
		"flint":
			# A bone hairpin and a row of tiny rocky scales.
			var a := Vector3(-.183,.697,.103)
			var b := Vector3(.218,.799,.103)
			beam(a,b,.069,.057,IVORY)
			for p: Vector3 in [a,b]:
				for s: float in [-1.,1.]:
					oval(p+Vector3.UP*.042*s,Vector3.ONE*.066,IVORY,7,4)
			for j in 3:
				oval(Vector3(.053,.797-.054*j,-.031-.089*j),
					Vector3(.119,.151-.023*j,.081),ORANGE if j%2 else GOLD,7,4)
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
		"rsr":
			# Racing goggles worn above the eyes.
			oval(Vector3(.016, .603, 0), Vector3(.336, .057, .298), ORANGE, 12, 5)
			for s: float in [-1., 1.]:
				var p := Vector3(.021 + s * .132, .622, .259)
				var axis := Basis(Vector3.UP, s * .29)
				oval(p, Vector3(.145, .099, .056), NAVY, 10, 5, axis)
				oval(p + axis.z * .031, Vector3(.108, .069, .045), CYAN, 9, 4, axis)
				box(p + axis * Vector3(-.031, 0., .077), Vector3(.024, .088, .018),
					IVORY, axis * Basis(Vector3.BACK, -.55))
		"bull":
			for s: float in [-1., 1.]:
				var base := Vector3(s * .215, .566, 0.)
				var tip := Vector3(s * .352, .862, -.031)
				var elbow := Vector3(s * .395, .688, 0.)
				oval((base + elbow) * .5, Vector3(.093, .208, .096), GOLD,
					8, 4, Basis(Vector3.BACK, -.873 * s))
				for i in 8:
					var a := Vector3(cos(i * TAU / 8.), 0, sin(i * TAU / 8.)) * .079
					var b := Vector3(cos((i+1) * TAU / 8.), 0, sin((i+1) * TAU / 8.)) * .079
					face([elbow + a, elbow + b, tip], a + b, IVORY)
		"soup":
			var p := Vector3(.036, .729, 0.)
			oval(p, Vector3(.237, .13, .196), ROSE, 12, 6)
			oval(p + Vector3.UP * .065, Vector3(.26, .058, .232), IVORY, 12, 4)
			oval(p + Vector3.UP * .103, Vector3(.196, .049, .194), GOLD, 10, 4)
			oval(p + Vector3(-.094, .158, .077), Vector3(.087, .064, .039), IVORY,
				9, 4, Basis(Vector3.BACK, -.344))
			oval(p + Vector3(-.095, .157, .108), Vector3.ONE * .041, ORANGE, 7, 4)
			for s: float in [-1., 1.]:
				beam(p + Vector3(.09, .125, -.036),
					p + Vector3(.235 + s * .044, .329, -.039), .017, .015, NAVY)
		"brick":
			oval(Vector3(.036, .624, 0.), Vector3(.296, .229, .267), NAVY, 11, 5)
			oval(Vector3(.036, .674, 0.), Vector3(.309, .069, .294), CYAN, 11, 4)
			oval(Vector3(.036, .883, 0.), Vector3.ONE * .087, IVORY, 8, 5)
		"peel":
			oval(Vector3(.036, .62, 0.), Vector3(.291, .184, .264), CYAN, 9, 5)
			beam(Vector3(.036, .779, 0.), Vector3(.036, .893, 0.), .025, .023, NAVY)
			for s: float in [-1., 1.]:
				oval(Vector3(.036 + s * .14, .901, 0.), Vector3(.145, .041, .069),
					ROSE, 8, 4, Basis(Vector3.BACK, .138))
			oval(Vector3(.036, .902, 0.), Vector3.ONE * .049, IVORY, 8, 4)
		"cart":
			# A crown of strawberry leaves.
			var green := Color(.24, .85, .25, 9.)
			for i in 6:
				var rot := Basis(Vector3.UP, i * TAU / 6.)
				var pos := Vector3(.034, .679, 0) + rot.z * .117
				oval(pos, Vector3(.079, .041, .173), green, 8, 4, rot * Basis(Vector3.RIGHT, .375))
			beam(Vector3(.034, .645, 0), Vector3(.124, .868, 0.), .047, .042, NAVY)
		"bus":
			# Graduation cap and tassel.
			oval(Vector3(.034, .654, 0), Vector3(.239, .141, .209), NAVY, 10, 5)
			box(Vector3(.034, .761, 0), Vector3(.539, .043, .53), NAVY, Basis(Vector3.UP, .667))
			beam(Vector3(.034, .796, 0.), Vector3(-.32, .791, .08), .024, .018, GOLD)
			beam(Vector3(-.32, .796, .08), Vector3(-.36, .617, .08), .021, .027, GOLD)
			oval(Vector3(-.36, .617, .08), Vector3(.048, .073, .041), GOLD, 7, 4)
		"fork":
			box(Vector3(.037, .704, 0.), Vector3(.322, .039, .318), ORANGE)
			for i in 4:
				var size := .159 - .035 * i
				oval(Vector3(.037, .751 + .071 * i, 0.),
					Vector3(size, .091, size), IVORY if i == 1 else ORANGE, 8, 4)
		"sundae":
			for i in 6:
				var rot := Basis(Vector3.UP, i * TAU / 6.)
				var p := Vector3(.039, .697, 0.) + rot.z * .144
				oval(p, Vector3(.108, .089, .086), IVORY, 8, 4, rot)
				box(p + rot.z * .091, Vector3(.072, .023, .029), ROSE if i % 2 else CYAN, rot)
			oval(Vector3(.037, .779, 0.), Vector3(.169, .117, .154), IVORY, 9, 4)
			oval(Vector3(.037, .902, 0.), Vector3.ONE * .102, ROSE, 10, 4)
			beam(Vector3(.037, .962, 0.), Vector3(.128, 1.063, .032), .019, .018, NAVY)
		"chair":
			# A folded paper boat made from office stationery.
			var p := Vector3(.038, .708, 0.)
			for s: float in [-1., 1.]:
				box(p + Vector3(0, 0, s * .153), Vector3(.57, .12, .047), IVORY,
					Basis(Vector3.RIGHT, .375 * s))
				var start := p + Vector3(-.22, .038, s * .129)
				var end := p + Vector3(.22, .038, s * .129)
				face([start, end, p + Vector3.UP * .282], Vector3.BACK * s, IVORY)
				box(p + Vector3(0, -.014, s * .18), Vector3(.521, .019, .021), CYAN)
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


func _conductor(cloth: Color, band: Color) -> void:
	oval(Vector3(.041,.67,.172),Vector3(.263,.038,.199),NAVY,12,4)
	oval(Vector3(.041,.724,0.),Vector3(.302,.129,.276),cloth,12,5)
	oval(Vector3(.041,.69,0.),Vector3(.312,.041,.287),band,12,4)
	ring(Vector3(.041,.739,.268),Vector3.RIGHT*.061,Vector3.UP*.061,.0,GOLD,8)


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
