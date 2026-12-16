extends "res://client/vehicles/family_mesh.gd"
## Heavy equipment. The offset cab leaves an uninterrupted path for the
## machine's boom, even as the bucket swings under cornering loads.


func make(spec: Spec) -> ArrayMesh:
	d = spec
	if d.id == "plow":
		_tractor()
	else:
		_digger()
	return build()


func _cab(x: float, half: float, low: float, front: float, back: float) -> void:
	var roof := d.roof_y
	var z := (back + front) * .5
	var h := roof - low
	box(Vector3(x, roof - .028, z), Vector3(2. * half + .18, .145, back - front + .199), PALE)
	box(Vector3(x, roof - .137, z), Vector3(2. * half + .08, .081, back - front + .139), BLACK)
	box(Vector3(x, roof - .55 * h, z), Vector3(2. * half - .02, h * .8, back - front), GLASS)
	box(Vector3(x, low, z), Vector3(2. * half + .09, .188, back - front + .079), TRIM)
	for s: float in [-1., 1.]:
		var side := x + half * s
		for plane: float in [front, back]:
			box(Vector3(side, low + h * .5, plane), Vector3(.072, h, .081), BLACK)
			box(Vector3(side, roof - .167, plane), Vector3(.137, .12, .117), EDGE)
			var outward := Vector3.FORWARD if plane == front else Vector3.BACK
			box(Vector3(side, roof - .167, plane) + outward * .064,
				Vector3(.106, .084, .027), LAMP if plane == front else AMBER)
		joint = door_joint(s)
		box(Vector3(side, low + .105, z), Vector3(.077, .211, back - front - .107), PAINT)
		box(Vector3(side, low + .46 * h, z + .207), Vector3(.045, h * .748, .046), BLACK)
		box(Vector3(side + .031 * s, low + .225, z + .331), Vector3(.051, .083, .169), METAL)
		joint = Joint.FIXED
	# Beacon and counterweight, deliberately offset from the roof passenger.
	var mount := Vector3(x - half, roof + .066, back - .017)
	box(mount, Vector3(.174, .076, .141), TRIM)
	oval(mount + Vector3.UP * .093, Vector3(.084, .106, .078), AMBER, 9, 5)


func _tractor() -> void:
	box(Vector3(0., .442, -.067), Vector3(1.028, .239, 3.284), TRIM)
	box(Vector3(0., .948, .586), Vector3(1.208, .713, 1.929), PAINT)
	for z: float in [d.wheel_z.x, d.wheel_z.y]:
		box(Vector3(0., .412, z), Vector3(1.678, .141, .159), BLACK)
	_cab(0., .582, 1.219, -.278, 1.345)
	# Arched hood with an exposed fan and a counterweight on the front.
	joint = Joint.HOOD
	prism([Vector2(-.533, .551), Vector2(-.533, 1.134), Vector2(-.412, 1.274),
		Vector2(.412, 1.274), Vector2(.533, 1.134), Vector2(.533, .551)], -1.793, 1.565, PAINT)
	box(Vector3(0., .845, -1.781), Vector3(.899, .494, .111), BLACK)
	box(Vector3(0., 1.136, -1.819), Vector3(.877, .103, .067), TRIM)
	for s: float in [-1., 1.]:
		_lamp(Vector3(.337 * s, 1.132, -1.873), .102, LAMP, METAL)
		box(Vector3(.532 * s, .995, -1.076), Vector3(.03, .188, 1.332), SUN)
		for i in 9:
			box(Vector3(.548 * s, 1., -.735 - .082 * i), Vector3(.026, .14, .04), TRIM,
				Basis(Vector3.RIGHT, -.28))
	joint = Joint.FIXED
	# The grille remains beneath the loose hood when it detaches.
	var hub := Vector3(0., .881, -1.855)
	oval(hub + Vector3.BACK * .134, Vector3(.257, .257, .171), TRIM)
	ring(hub, Vector3.LEFT * .225, Vector3.UP * .225, .914, METAL, 12)
	joint = Joint.ACCESSORY
	for i in 5:
		var turn := Basis(Vector3.BACK, TAU * i / 5.)
		beam(hub, hub + turn.y * .186 + turn.x * .052, .029, .067, METAL)
	oval(hub + Vector3.FORWARD * .036, Vector3(.072, .072, .056), PAINT)
	joint = Joint.FIXED
	box(Vector3(0., .395, -1.798), Vector3(.902, .258, .324), BLACK)
	for i in 7:
		box(Vector3((i - 3) * .109, .393, -1.886), Vector3(.089, .299, .222), EDGE)
	# Pair of rear mudguards stand just above the oversized tyres.
	for s: float in [-1., 1.]:
		var arch := Vector3(.834 * s, .589, .982)
		for j in 7:
			var a := .187 + j * .351
			var from := arch + Vector3(0., sin(a), -cos(a)) * .691
			var to := arch + Vector3(0., sin(a + .36), -cos(a + .36)) * .691
			beam(from, to, .47, .084, PAINT)
		box(Vector3(.811 * s, .447, -.296), Vector3(.359, .082, .469), EDGE)
		box(Vector3(.654 * s, .621, -.221), Vector3(.084, .47, .151), TRIM)
		for i in 3:
			box(Vector3(.867 * s, .49, -.447 + .148 * i), Vector3(.206, .037, .051), METAL)
		_lamp(Vector3(.822 * s, 1.168, 1.421), .119, TAIL, BLACK)
		beam(Vector3(.423 * s, .415, 1.238), Vector3(.244 * s, .456, 1.828), .084, .096, METAL)
	# An upright exhaust with a curved rain cap and a painted slow sign.
	box(Vector3(.563, 1.312, -.88), Vector3(.127, 1.064, .147), BLACK)
	box(Vector3(.564, 1.114, -.88), Vector3(.157, .561, .177), METAL)
	box(Vector3(.563, 1.86, -.891), Vector3(.152, .143, .218), TRIM, Basis(Vector3.RIGHT, -.199))
	var tip := Vector2(.0, 1.151)
	prism([tip, Vector2(-.301, .707), Vector2(.301, .707)], 1.608, -.097, TANGERINE)
	prism([tip - Vector2(0., .075), Vector2(-.209, .746), Vector2(.209, .746)], 1.615, -.013, AMBER)
	joint = Joint.BUMPER
	box(Vector3(0., .469, 1.742), Vector3(.792, .256, .202), BLACK)
	_plate(Vector3(0., .493, 1.851))
	joint = Joint.FIXED


func _digger() -> void:
	box(Vector3(0., .497, .249), Vector3(1.299, .393, 2.969), BLACK)
	box(Vector3(0., .804, .224), Vector3(1.827, .107, 2.857), EDGE)
	box(Vector3(0., .956, .428), Vector3(1.786, .215, 2.424), PAINT)
	_cab(-.411, .399, 1.016, -.751, .573)
	# Low blade and hydraulic outriggers.
	box(Vector3(0., .384, -1.493), Vector3(1.923, .483, .115), TRIM, Basis(Vector3.RIGHT, .115))
	box(Vector3(0., .168, -1.547), Vector3(1.931, .087, .137), METAL)
	for s: float in [-1., 1.]:
		beam(Vector3(.531 * s, .564, -.544), Vector3(.558 * s, .312, -1.54), .083, .147, PAINT)
		for i in 3:
			beam(Vector3(.986 * s, .354 + .167 * i, -.383),
				Vector3(.986 * s, .354 + .167 * i, .415), .258, .087, TRIM)
		box(Vector3(.89 * s, .541, .033), Vector3(.087, .684, .271), PAINT)
		var pod := Vector3(.641 * s, .964, -.803)
		box(pod, Vector3(.339, .194, .107), BLACK)
		_lamp(pod + Vector3.FORWARD * .072, .092, LAMP)
		var tail := Vector3(.662 * s, 1.043, 1.758)
		box(tail, Vector3(.299, .161, .104), BLACK)
		_lamp(tail + Vector3.BACK * .057, .082, TAIL)
	# A hinged engine cover at the rear on this model.
	joint = Joint.HOOD
	box(Vector3(0., 1.198, 1.16), Vector3(1.73, .298, 1.119), PAINT)
	box(Vector3(0., 1.301, 1.226), Vector3(1.611, .18, .914), TRIM)
	for i in 8:
		box(Vector3(-.347, 1.394, .94 + .083 * i), Vector3(.686, .046, .041), EDGE)
	box(Vector3(.446, 1.545, 1.276), Vector3(.123, .45, .141), BLACK)
	box(Vector3(.446, 1.766, 1.267), Vector3(.169, .06, .253), METAL, Basis(Vector3.RIGHT, .317))
	box(Vector3(0., 1.229, 1.721), Vector3(1.708, .238, .065), BLACK)
	Letters.draw(self, "DIG IT", Vector3(0., 1.231, 1.762), .026, SUN)
	joint = Joint.BUMPER
	box(Vector3(0., .632, 1.673), Vector3(1.562, .251, .171), PAINT)
	_plate(Vector3(0., .634, 1.787))
	for s: float in [-1., 1.]:
		for i in 4:
			box(Vector3((.332 + .123 * i) * s, .636, 1.765), Vector3(.059, .251, .042), BLACK,
				Basis(Vector3.BACK, -.284 * s))
	joint = Joint.FIXED
	_arm()


func _arm() -> void:
	box(Vector3(.458, 1.156, -.072), Vector3(.766, .307, 1.098), TRIM)
	joint = Joint.ACCESSORY
	var pivot := Vector3(.466, 1.044, -.273)
	var elbow := Vector3(.466, 2.127, -.996)
	var end := Vector3(.466, 1.891, -1.712)
	var hand := Vector3(.466, .911, -2.09)
	beam(pivot, elbow, .28, .292, PAINT)
	beam(elbow, end, .269, .263, PAINT)
	beam(end, hand, .207, .257, PAINT)
	# Paired rams with bright piston rods and pivot caps at each joint.
	for s: float in [-1., 1.]:
		var side := Vector3.RIGHT * s
		var offset := side * .151
		for p: Vector3 in [pivot, elbow, end, hand]:
			oval(p + offset, Vector3(.052, .118, .118), TRIM, 8, 4)
			oval(p + offset * 1.218, Vector3(.037, .068, .068), METAL, 8, 4)
		var a := pivot + offset + Vector3.FORWARD * .226
		var b := elbow + offset + Vector3.DOWN * .094
		beam(a, a.lerp(b, .61), .076, .092, TRIM)
		beam(a.lerp(b, .61), b, .057, .051, METAL)
		var edge := hand + side * .401
		face([edge + Vector3(0., .031, -.071), edge + Vector3(0., -.261, .295),
			edge + Vector3(0., -.41, .295), edge + Vector3(0., -.41, -.126),
			edge + Vector3(0., -.124, -.279)], side, EDGE)
	beam(elbow + Vector3.UP * .187, end + Vector3.UP * .167, .086, .071, TRIM)
	box(hand + Vector3(0., -.137, -.146), Vector3(.821, .39, .106), TRIM, Basis(Vector3.RIGHT, .498))
	box(hand + Vector3(0., -.372, .082), Vector3(.815, .102, .484), EDGE)
	for i in 5:
		box(hand + Vector3((i - 2) * .176, -.394, .353), Vector3(.096, .079, .177), METAL)
	joint = Joint.FIXED
