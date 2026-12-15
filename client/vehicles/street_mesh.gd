extends "res://client/vehicles/sport_mesh.gd"
## Coupes, compacts and rally sedans. Each uses a different set of loft
## stations, with window trim, lamps and suspension accessories in one batch.
const CORAL := Color("#ff4057")
const SUN := Color("#ffc338")
const SKY := Color("#18b6f3")


func make(spec: Spec) -> ArrayMesh:
	d = spec
	shell()
	cabin()
	_bumper(d.sections[0].y, d.nose, -1.)
	_bumper(d.sections[-1].y, d.tail, 1.)
	match d.id:
		"civic":
			_club()
		"rotary":
			_rotary()
		"rally":
			_boxer()
		"evo":
			_sprint()
		"bug":
			_quad_turbo()
		"firenza":
			_v8()
		"banso":
			_family()
		"safari":
			_trail()
	return build()


func _club() -> void:
	var z := d.nose
	var tail := d.tail
	_plate(Vector3(0, .618, tail + .069))
	_intake(.22, .422, .246, .529, 3)
	box(Vector3(0, .585, z - .041), Vector3(1.491, .14, .099), TRIM)
	box(Vector3(0, .624, z - .096), Vector3(.135, .097, .028), CORAL)
	box(Vector3(0, .154, z - .051), Vector3(1.664, .073, .218), BLACK)
	box(Vector3(0, .156, z - .16), Vector3(1.702, .034, .027), CORAL)
	_hood_vents()
	# A floating hatch wing and the central triple exhaust.
	box(Vector3(0, 1.361, 1.675), Vector3(1.706, .069, .318), BLACK, Basis(Vector3.RIGHT, -.12))
	box(Vector3(0, 1.391, 1.849), Vector3(1.634, .034, .027), CORAL)
	box(Vector3(0, .879, tail + .021), Vector3(1.51, .102, .077), BLACK)
	_diffuser(1.55, 6)
	for i in [-1, 0, 1]:
		_exhaust(Vector3(i * .204, .305, tail + .138), 1.071 if i else .747)
	for s: float in [-1., 1.]:
		var eye := Vector3(s * .369, .596, z - .112)
		var wing := Vector3(s * .81, .693, z - .015)
		beam(eye, wing, .066, .114, TRIM)
		beam(eye + Vector3.FORWARD * .026, wing + Vector3.FORWARD * .035, .068, .041, LAMP)
		box(Vector3(.661 * s, .359, z - .083), Vector3(.274, .177, .034), BLACK)
		_lamp(Vector3(.672 * s, .382, z - .116), .071, LAMP)
		beam(Vector3(s * .744, 1.008, 1.667), Vector3(s * .786, 1.369, 1.667), .08, .242, PAINT)
		box(Vector3(s * .87, .171, .005), Vector3(.173, .055, 1.695), CORAL)
		var elbow := Vector3(s * .736, .818, tail + .087)
		beam(elbow, Vector3(s * .49, .885, tail + .085), .062, .058, TAIL)
		beam(elbow, Vector3(s * .518, .643, tail + .084), .062, .082, TAIL)
		beam(elbow, Vector3(s * .864, .904, 1.75), .073, .083, TAIL)


func _rotary() -> void:
	var z := d.nose
	var rear := d.tail
	_intake(.187, .523, .259, .451, 4)
	_diffuser(1.493, 5)
	_plate(Vector3(0, .508, rear + .078))
	box(Vector3(0., .661, rear + .05), Vector3(1.528, .189, .099), TRIM)
	# A repeated rotor motif on the nose, diffuser and engine lid.
	for pair: Vector2 in [Vector2(z - .093, .532), Vector2(rear + .191, .264)]:
		var sign_z := signf(pair.x)
		prism([Vector2(-.101, pair.y + .072), Vector2(.101, pair.y + .072),
			Vector2(0, pair.y - .073)], pair.x, sign_z * .029, METAL)
		prism([Vector2(-.066, pair.y + .055), Vector2(.066, pair.y + .055),
			Vector2(0, pair.y - .046)], pair.x + sign_z * .031, sign_z * .023, TRIM)
	for s: float in [-1., 1.]:
		var tip := Vector3(s * .397, .527, z - .046)
		var high := Vector3(s * .773, .724, -1.969)
		var edge := Vector3(s * .764, .502, -2.101)
		face([tip, high, edge], Vector3.FORWARD, BLACK)
		beam(tip, high, .042, .04, LAMP)
		_lamp(Vector3(s * .679, .584, -2.106), .081, LAMP)
		_lamp(Vector3(s * .639, .268, z - .074), .079, AMBER)
		# Small rear half-door and three vent gills.
		var line := Vector3(.894 * s, .802, .434)
		beam(line, Vector3(.868 * s, .259, .494), .021, .018, TRIM)
		_handle(s, .674, .985)
		joint = door_joint(s)
		for j in 3:
			var p := Vector3(s * .881, .365 + .082*j, -.749)
			beam(p, p + Vector3(0, .059, .227 - .028*j), .037, .042, TRIM)
		joint = Joint.FIXED
		_lamp(Vector3(s * .602, .659, rear + .112), .155, TAIL, PALE)
		_lamp(Vector3(s * .358, .66, rear + .111), .089, LAMP, METAL)
		_exhaust(Vector3(s * .559, .246, rear + .092), 1.314)
		beam(Vector3(s*.571, .887, 1.959), Vector3(0., .924, 1.956), .085, .075, PAINT)


func _boxer() -> void:
	var z := d.nose
	var rear := d.tail
	_intake(.259, .557, .227, .463, 3)
	_plate(Vector3(0, .607, rear + .073))
	box(Vector3(0, .65, z - .055), Vector3(.845, .237, .109), METAL)
	box(Vector3(0, .646, z - .117), Vector3(.746, .186, .041), TRIM)
	box(Vector3(0, .632, z - .151), Vector3(.646, .024, .042), EDGE)
	box(Vector3(0, .918, rear + .045), Vector3(1.58, .072, .117), PAINT)
	# Bonnet scoop is part of the detachable panel.
	joint = Joint.HOOD
	prism([Vector2(-.397, .953), Vector2(-.339, 1.108), Vector2(.339, 1.108),
		Vector2(.397, .953)], -1.521, .507, PAINT)
	box(Vector3(0, 1.045, -1.522), Vector3(.616, .066, .042), BLACK)
	joint = Joint.FIXED
	_wing(1.938, 1.398, .819, .294)
	for s: float in [-1., 1.]:
		var rim := Vector3(.614*s, .684, z - .078)
		_lamp(rim, .197, LAMP, BLACK)
		_lamp(Vector3(.702*s, .377, z - .066), .132, AMBER)
		var cluster := Vector3(s * .634, .763, rear + .047)
		box(cluster, Vector3(.464, .297, .121), TAIL)
		box(cluster + Vector3(0., .022, .067), Vector3(.339, .066, .02), LAMP)
		box(Vector3(.782*s, 1.195, 1.944), Vector3(.078, .447, .35), PAINT)
		for axle: float in [d.wheel_z.x, d.wheel_z.y]:
			box(Vector3(s*.841, .233, axle+.417), Vector3(.284, .318, .051), CORAL)
		var side := Vector3(s*.926, .344, -.734)
		for j in 3:
			var p := side + Vector3(0., .081*j, .018*j)
			beam(p, p + Vector3(0, .279, 1.221), .072, .039, SUN)
	_exhaust(Vector3(-.553, .306, rear + .129), 1.41)


func _sprint() -> void:
	var z := d.nose
	var tail := d.tail
	_intake(.229, .496, .489, .391, 5)
	_diffuser(1.713, 5)
	_plate(Vector3(0, .558, tail + .065))
	_hood_vents()
	box(Vector3(.413, .327, z - .117), Vector3(.33, .129, .048), PALE)
	box(Vector3(0, .772, tail + .06), Vector3(1.591, .175, .11), TRIM)
	for s: float in [-1., 1.]:
		var inner := Vector3(.394*s, .626, z - .072)
		var outer := Vector3(.821*s, .737, z - .052)
		beam(inner, outer, .141, .178, BLACK)
		for j in 2:
			_lamp(inner.lerp(outer, .29 + .382*j) + Vector3.FORWARD*.076, .076, LAMP)
		var duct := Vector3(.642*s, .38, z - .084)
		box(duct, Vector3(.284, .218, .09), BLACK)
		for j in 3:
			box(duct + Vector3((j-1)*.073, 0, -.051), Vector3(.023, .186, .023), EDGE)
		_exhaust(Vector3(.586*s, .281, tail + .106), 1.066)
		_lamp(Vector3(.671*s, .753, tail + .113), .13, TAIL, BLACK)
		_lamp(Vector3(.438*s, .756, tail + .113), .088, TAIL, BLACK)
		beam(Vector3(.695*s, .96, 1.781), Vector3(.627*s, 1.467, 1.936), .123, .281, PAINT)
		beam(Vector3(.921*s, .254, -.605), Vector3(.933*s, .223, .701), .075, .146, TRIM)
		for j in 4:
			var p := Vector3(s * (.089 + .15*j), 1.485, .619)
			face([p, p + Vector3.UP*.055, p + Vector3.BACK*.128], Vector3.RIGHT*s, TRIM)
			face([p, p + Vector3.UP*.055, p + Vector3.BACK*.128], Vector3.LEFT*s, TRIM)
	box(Vector3(0, 1.454, 1.949), Vector3(1.498, .081, .327), TRIM, Basis(Vector3.RIGHT, -.118))


func _quad_turbo() -> void:
	var z := d.nose
	var rear := d.tail
	_diffuser(1.637, 8)
	_plate(Vector3(0., .556, rear + .084))
	box(Vector3(0., .513, rear + .021), Vector3(1.844, .394, .097), BLACK)
	box(Vector3(0., .706, rear + .079), Vector3(1.884, .036, .038), TAIL)
	oval(Vector3(0, .385, z - .027), Vector3(.275, .271, .093), METAL, 14, 8)
	oval(Vector3(0, .381, z - .055), Vector3(.24, .25, .112), TRIM, 14, 8)
	_deck_stripe(0., .049, ACCENT)
	for s: float in [-1., 1.]:
		box(Vector3(s*.601, .341, z+.029), Vector3(.578, .221, .197), BLACK)
		for j in 4:
			var p := Vector3(s*(.372+.127*j), .551+.019*j, z-.016+.028*j)
			box(p, Vector3(.133, .117, .115), BLACK)
			box(p + Vector3.FORWARD*.064, Vector3(.091, .057, .035), LAMP)
		# Arched C-pillar sweeps down around the intake.
		var a := Vector3(s*.994, .239, .272)
		var b := Vector3(s*.993, .421, .968)
		var c := Vector3(s*.995, .879, .65)
		face([a,b,c], Vector3.RIGHT*s, BLACK)
		var last := Vector3(s*.623, 1.213, .255)
		for j in 11:
			var phi := j * PI * .1
			var p := Vector3(s * (.631 + .39 * smoothstep(0., 1.41, phi)),
				.748 + .498*cos(phi), .293 + .756*sin(phi))
			beam(last, p, .046, .063, METAL)
			last = p
		beam(last, Vector3(s*.917, .174, -.741), .072, .071, METAL)
		for j in 2:
			_exhaust(Vector3(s*(.119+j*.211), .279, rear+.154), 1.07)
		oval(Vector3(s*.337, .977, 1.382), Vector3(.244,.112,.468), TRIM, 10, 5)
		for i in 4:
			box(Vector3(s*.333, 1.084, 1.217+.102*i), Vector3(.311,.022,.042), EDGE)


func _v8() -> void:
	var z := d.nose
	var rear := d.tail
	_diffuser(1.521, 5)
	_plate(Vector3(0., .567, rear + .097))
	box(Vector3(0., .241, z-.091), Vector3(1.398,.178,.121), BLACK)
	box(Vector3(0., .646, rear+.048), Vector3(1.697,.297,.09), TRIM)
	for s: float in [-1., 1.]:
		var head := Vector3(s*.537,.417,z-.026)
		var tip := Vector3(s*.821,.838,-1.34)
		var base := Vector3(s*.788,.513,-2.149)
		face([head, tip, base], Vector3(0,1,-1), TRIM)
		var eye := head.lerp(base,.617) + Vector3.UP*.024
		_lamp(eye,.093,LAMP,BLACK)
		for j in 6:
			var p := base.lerp(tip, .167 + .139*j) + Vector3.UP*.021
			box(p, Vector3(.062,.035,.05), LAMP)
		beam(Vector3(s*.118,.32,z-.152),Vector3(s*.717,.38,z-.022),.112,.059,PAINT)
		_lamp(Vector3(s*.656,.792,rear+.101),.153,TAIL,BLACK)
		box(Vector3(s*.617,.402,rear+.067),Vector3(.416,.146,.083),BLACK)
		beam(Vector3(s*.553,1.219,.241), Vector3(s*.816,.917,1.729), .088,.094,PAINT)
		for j in 3:
			box(Vector3(s*.561,.916+.047*j,1.67-.197*j),Vector3(.261,.032,.098),TRIM)
		var foot := Vector3(.903*s,.173,-.868)
		beam(foot, Vector3(.944*s,.253,.749),.103,.085,BLACK)
	for i in range(-1,2):
		_exhaust(Vector3(.204*i,.291,rear+.102),.933)


func _family() -> void:
	var z := d.nose
	var rear := d.tail
	_intake(.279,.508,.437,.413,6)
	_plate(Vector3(0.,.681,rear+.081))
	box(Vector3(0.,.834,z-.064),Vector3(.933,.158,.113),METAL)
	box(Vector3(0.,.896,rear+.042),Vector3(1.361,.078,.078),METAL)
	for s: float in [-1.,1.]:
		beam(Vector3(s*.397,.771,z-.087),Vector3(s*.785,.849,z-.048),.144,.202,LAMP)
		_lamp(Vector3(s*.667,.434,z-.09),.094,AMBER)
		_handle(s,1.083,1.121)
		beam(Vector3(.877*s,1.147,1.166),Vector3(.757*s,1.721,1.248),.089,.069,TRIM)
		box(Vector3(.697*s,.878,rear+.053),Vector3(.204,.527,.09),TAIL)
		box(Vector3(.697*s,.911,rear+.106),Vector3(.188,.101,.045),LAMP)
		var low := Vector3(s*.64,1.792,-.561)
		beam(low, low+Vector3.BACK*2.125, .068,.089,EDGE)
	# Roof rack with camping rolls and cross straps.
	box(Vector3(0,1.876,1.141),Vector3(1.346,.066,.843),TRIM)
	for j in 2:
		var pos := Vector3(0.,2.014, .958 + j*.346)
		oval(pos,Vector3(.721,.159,.173), SUN if j else SKY,14,6)
	for s: float in [-1.,1.]:
		box(Vector3(s*.368,2.157,1.138),Vector3(.057,.029,.828),TRIM)
		for dz: float in [-.411,.411]:
			box(Vector3(s*.368,2.015,1.138+dz),Vector3(.057,.277,.029),TRIM)


func _trail() -> void:
	var z := d.nose
	var rear := d.tail
	box(Vector3(0.,.819,z-.069),Vector3(1.534,.343,.166),TRIM)
	box(Vector3(0.,.42,z-.091),Vector3(1.649,.247,.239),BLACK)
	for j in range(-2,3):
		box(Vector3(.164*j,.82,z-.164),Vector3(.101,.286,.032),BLACK)
	box(Vector3(0,1.835,.479),Vector3(1.535,.097,2.219),TRIM)
	for j in range(-2,3):
		_lamp(Vector3(j*.268,1.907,-.68),.101,LAMP,TRIM)
	for s: float in [-1.,1.]:
		_lamp(Vector3(s*.599,.829,z-.16),.161,LAMP,METAL)
		box(Vector3(s*.523,.388,z-.226),Vector3(.108,.139,.055),CORAL)
		# Broad fender flares with a chunky three-facet arch.
		for axle: float in [d.wheel_z.x, d.wheel_z.y]:
			var p := Vector3(s*.891,.882,axle)
			box(p,Vector3(.248,.097,.691),TRIM)
			for tip: float in [-1.,1.]:
				beam(p+Vector3.BACK*.324*tip,Vector3(p.x,.36,axle+.561*tip),.239,.099,TRIM)
		var taillight := Vector3(s*.646,.428,rear+.061)
		box(taillight,Vector3(.39,.20,.159),BLACK)
		box(taillight+Vector3.BACK*.086,Vector3(.318,.133,.028),TAIL)
		beam(Vector3(s*.851,.253,-.508),Vector3(s*.851,.253,.518),.131,.097,TRIM)
	var spare := Vector3(.164,1.074,rear+.169)
	oval(spare,Vector3(.452,.452,.196),BLACK,16,8)
	oval(spare+Vector3.BACK*.126,Vector3(.257,.257,.104),METAL,12,6)
	ring(spare+Vector3.BACK*.231,Vector3.RIGHT*.156,Vector3.UP*.156,0.,TRIM)
	_plate(Vector3(0.,.459,rear+.083))
