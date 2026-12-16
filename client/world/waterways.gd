extends "res://client/world/master_scenery.gd"
## The canal circuit and Antarctic research station share the open lagoon.

const TERRACOTTA := Color("#d85f3d")
const JADE := Color("#237769")
const BRONZE := Color("#bb6349")
const ICE := Color("#a7f5ff")
const GLACIER := Color("#6ec6ee")
const SNOW := Color("#f3ffff")
const NAVY := Color("#342654")


func build() -> void:
	if path.id == "venice":
		_lagoon()
		_palaces()
		_gondolas()
		flags([JADE, MILK, RED])
	else:
		_expedition()
		_ice()
		flags([RED, CITRUS])


func _lagoon() -> void:
	var dome := G.new()
	var piazza := Vector3(-54., -9., -153.)
	claim(piazza, 45.)
	dome.column(Vector3.ZERO, 4.6, 41., 39., BRONZE, 12)
	dome.column(Vector3.UP * 4., 1.56, 39., 39., MILK, 12)
	dome.box(Vector3.UP * 12., Vector3(49., 16., 28.), Color("#f5bd81"))
	for i in range(-3, 4):
		_arch(dome, Vector3(i * 6.74, 6., 14.2), 2.41, 6.3, JADE)
		dome.box(Vector3(i * 6.74 - 3.24, 12.79, 14.56), Vector3(.81, 13.91, .89), MILK)
		dome.box(Vector3(i * 6.74, 17., 14.37), Vector3(2.36, 1.18, .8), BRONZE)
	dome.box(Vector3.UP * 20., Vector3(51., 2., 31.), TERRACOTTA)
	_cupola(dome, Vector3.UP * 20., 1.26)
	for side: int in [-1, 1]:
		for z: int in [-1, 1]:
			_cupola(dome, Vector3(side * 18.4, 20.3, z * 9.7), .69)
	feature(dome, "Basilica", piazza).rotation.y = .31
	var tower := G.new()
	tower.box(Vector3.UP * 2., Vector3(23., 6., 23.), BRONZE)
	tower.box(Vector3.UP * 5.1, Vector3(23.4, 1.23, 23.4), MILK)
	tower.box(Vector3.UP * 33., Vector3(13., 55., 13.), TERRACOTTA)
	for face in 4:
		var basis := Basis(Vector3.UP, PI * .5 * face)
		for x in range(-2, 3):
			var p := basis * Vector3(x * 2.24, 33., 6.59)
			tower.box(p, Vector3(1.42, 47., .32), BRONZE, basis)
			tower.box(basis * Vector3(x * 2.24, 65.7, 6.41), Vector3(.87, 8.1, .78), MILK, basis)
		var p := basis * Vector3(0., 54., 6.91)
		tower.oval(p, Vector3(3.32, 3.32, .58), MILK, 12, 5, basis)
		tower.beam(p + basis.z * .59, p + basis * Vector3(1.58, 1.32, .57), .37, .32, INK)
		tower.beam(p + basis.z * .59, p + basis * Vector3(-1.31, .35, .57), .31, .37, INK)
	for y in [60., 70.]:
		tower.box(Vector3.UP * y, Vector3(15.39, 1.84, 15.39), MILK)
	tower.column(Vector3.UP * 61.6, 4.7, 3.69, 2.29, CITRUS, 9)
	tower.column(Vector3.UP * 70.5, 17., 10.41, 0., JADE, 4)
	tower.oval(Vector3.UP * 87.4, Vector3.ONE * 1.37, CITRUS)
	feature(tower, "BellTower", Vector3(38., -10., -106.)).rotation.y = -.3
	claim(Vector3(38., -10., -106.), 21.)


func _cupola(g: G, p: Vector3, scale: float) -> void:
	var tint := Color("#65b2a4")
	g.column(p, 9. * scale, 8. * scale, 8. * scale, MILK, 12)
	for i in 12:
		var turn := Basis(Vector3.UP, TAU * (float(i) + .5) / 12.)
		g.box(p + turn * Vector3(0, 5.4, 7.8) * scale, Vector3(1.74, 4., .24) * scale, JADE, turn)
	g.column(p + Vector3.UP * 9. * scale, 1.44 * scale, 9.33 * scale, 9.33 * scale, TERRACOTTA, 12)
	g.oval(p + Vector3.UP * 10.31 * scale, Vector3(9., 8., 9.) * scale, tint, 12, 7)
	g.column(p + Vector3.UP * 17.89 * scale, 3.3 * scale, 1.4 * scale, 1.4 * scale, MILK, 9)
	g.oval(p + Vector3.UP * 21.2 * scale, Vector3.ONE * 1.61 * scale, CITRUS)


func _arch(g: G, p: Vector3, width: float, height: float, tone: Color) -> void:
	g.box(p + Vector3.UP * height * .5, Vector3(width * 2., height, .62), tone)
	g.oval(p + Vector3.UP * height, Vector3(width, width, .29), tone, 8, 4)
	for side: int in [-1, 1]:
		g.box(p + Vector3(width * side, height * .5, .34), Vector3(.42, height, .51), MILK)


func _palaces() -> void:
	var walls := [Color("#ffaf4d"), Color("#ff8370"), Color("#ffe5a2"), Color("#80d2c4")]
	var keys: Array[StringName] = []
	for i in 4:
		var house := G.new()
		house.box(Vector3.UP * 13., Vector3(12., 26., 10.), walls[i])
		house.box(Vector3.UP * 2.18, Vector3(13.6, 3.1, 11.6), BRONZE)
		house.box(Vector3.UP * 4., Vector3(13.9, .85, 12.), MILK)
		house.box(Vector3.UP * 27., Vector3(13.46, 2.42, 11.51), TERRACOTTA)
		house.box(Vector3(-4.2, 28.4, 2.4), Vector3(1.74, 4., 1.53), BRONZE)
		_arch(house, Vector3(0., 3., 5.36), 1.84, 5.3, JADE)
		for y in [13., 21.]:
			house.box(Vector3(0., y - 2.4, 5.23), Vector3(12.5, .63, 1.15), MILK)
			for x in [-4., 0., 4.]:
				house.box(Vector3(x, y + .49, 5.), Vector3(2.2, 4.92, .36), INK)
				for side: int in [-1, 1]:
					house.box(Vector3(x + 1.34 * side, y + .55, 5.33), Vector3(.72, 4.7, .26), JADE)
				house.box(Vector3(x, y + .91, 5.23), Vector3(2.1, .25, .21), MILK)
		var key := StringName("Palazzo%d" % i)
		scene.model(key, house)
		keys.append(key)
	for j in 491:
		var p := Vector3(rng.randf_range(-315., 328.), -11., rng.randf_range(-286., 294.))
		if absf(p.x) < 71. and p.z < 54. and p.z > -154.:
			continue
		var size := rng.randf_range(.81, 1.9)
		if not claim(p, size * 9.2):
			continue
		var i := path.nearest(p)
		var face := path.at(i) - p
		var h := minf(96., path.at(i).y + rng.randf_range(16., 34.))
		scene.place_scaled(keys[j % 4], p, Vector3(size, h / 24., size), atan2(face.x, face.z))
	scene.thin_on_low(keys)


func _gondolas() -> void:
	var pole := G.new()
	for i in 11:
		pole.column(Vector3.UP * i * .71, .72, .61, .61, MILK if i % 2 else RED, 8)
	pole.column(Vector3.UP * 7.75, 1.66, .8, 0., CITRUS, 8)
	scene.model("Mooring", pole)
	var boat := G.new()
	boat.oval(Vector3.ZERO, Vector3(6.7, 1.64, 2.17), INK)
	boat.oval(Vector3.UP * 1.1, Vector3(5.14, .82, 1.9), TERRACOTTA)
	for side: int in [-1, 1]:
		var p := Vector3(side * 5.87, .57, 0.)
		boat.beam(p, p + Vector3(side * 1.41, 2.41, 0), .67, .53, INK)
		boat.oval(p + Vector3(side * 1.41, 2.53, 0), Vector3.ONE * .52, CITRUS, 6, 4)
	boat.oval(Vector3(-2., 2.91, 0), Vector3(1.89, 1.86, 1.74), MINT)
	eyes(boat, Vector3(-2., 3.47, 1.47), .62, .29)
	boat.column(Vector3(-2., 4.33, 0), .36, 2., 2., CITRUS)
	boat.column(Vector3(-2., 4.5, 0), 1., 1.23, 1., CITRUS)
	boat.beam(Vector3(-4., 4.61, 1.42), Vector3(1., -.5, 2.92), .19, .24, BRONZE)
	scene.model("Canal", boat)
	for i in range(0, path.count, 11):
		var p := path.at(i, 21. * (-1 if i % 2 else 1))
		p.y = -7.57
		if path.fits(p, 9.3):
			scene.place("Canal", p, 1., atan2(-path.forward(i).z, path.forward(i).x))
			scene.place("Mooring", p + path.right[i] * 4.2 - Vector3.UP, 1.3)
	Motion.mark(scene.root.get_node("Canal"), Motion.BOB, 573, Vector3(2.61, .63, 1.32))
	scene.thin_on_low([&"Canal", &"Mooring"])


static func penguin() -> G:
	var bird := G.new()
	bird.oval(Vector3.UP * 2.4, Vector3(1.56, 2.3, 1.36), NAVY, 9, 5)
	bird.oval(Vector3(0., 2.1, .61), Vector3(1.23, 1.83, 1.04), SNOW, 9, 5)
	bird.oval(Vector3.UP * 4.66, Vector3(1.61, 1.49, 1.5), NAVY, 9, 5)
	for side: int in [-1, 1]:
		bird.oval(Vector3(side * .69, 4.7, 1.12), Vector3(.8, .8, .51), SNOW)
		bird.oval(Vector3(side * .84, .22, .63), Vector3(.62, .26, 1.03), CITRUS, 7, 3)
		bird.oval(Vector3(side * 1.56, 2.4, 0.), Vector3(.52, 1.86, .56), NAVY,
			7, 4, Basis(Vector3.BACK, .42 * side))
	eyes(bird, Vector3(0., 4.74, 1.61), .61, .28)
	bird.oval(Vector3(0., 4.21, 1.51), Vector3(.59, .34, .69), CITRUS)
	bird.column(Vector3.UP * 3.32, .62, 1.64, 1.6, RED, 10)
	bird.box(Vector3(.67, 2.74, 1.52), Vector3(.61, 2.28, .39), RED, Basis(Vector3.BACK, .23))
	return bird


func _expedition() -> void:
	ridge(Color("#4c90c8"), ICE, SNOW, .77)
	var ice := G.new()
	ice.column(Vector3.DOWN * 5., 8., 25., 22., GLACIER, 8)
	ice.column(Vector3.UP * 2.8, 2.16, 22.24, 21.6, SNOW, 8)
	var floe := Vector3(44., -8., -56.)
	feature(ice, "Shelf", floe)
	claim(floe, 28.)
	var giant := moving(penguin(), "Penguin", floe + Vector3.UP * 4.9, Motion.PENDULUM,
		235, Vector3.BACK * .063)
	giant.basis = Basis(Vector3.UP, -.82).scaled(Vector3.ONE * 6.2)
	var vessel := G.new()
	vessel.box(Vector3.UP, Vector3(42., 6., 14.), RED)
	vessel.box(Vector3.UP * 4.7, Vector3(42.8, 1.83, 14.8), NAVY)
	vessel.box(Vector3.UP * 6.4, Vector3(43., 1.86, 14.88), SNOW)
	vessel.box(Vector3(-5., 10., 0.), Vector3(17., 7., 11.92), RED)
	vessel.box(Vector3(-4., 14.8, 0.), Vector3(21., 2.62, 12.21), NAVY)
	vessel.box(Vector3(-4., 16.7, 0.), Vector3(22., 1.7, 12.79), MILK)
	for j in range(-2, 3):
		vessel.box(Vector3(-4. + 3.4 * j, 14.8, 0.), Vector3(.61, 2.69, 12.35), SNOW)
	vessel.column(Vector3(-11., 17.4, 0.), 7.21, 2.7, 2.46, RED)
	vessel.column(Vector3(-11., 24.4, 0.), 1.2, 2.41, 2.5, INK)
	vessel.beam(Vector3(2., 15.9, 0.), Vector3(2., 26., 0.), .48, .44, JADE)
	vessel.beam(Vector3(16., 6., 0.), Vector3(16., 18.6, 0.), .78, .93, CITRUS)
	vessel.beam(Vector3(16., 18.6, 0.), Vector3(8.3, 15.9, 0.), .79, .93, CITRUS)
	for j in 6:
		vessel.oval(Vector3(-14. + j * 5.48, 2.79, 7.16), Vector3(1.12, 1.12, .44), NAVY, 7, 4)
	var boat := Vector3(-70., -8., -164.)
	claim(boat, 25.)
	feature(vessel, "Icebreaker", boat)
	var antenna := G.new()
	antenna.box(Vector3.ZERO, Vector3(12., 1.66, .88), MILK)
	moving(antenna, "Radar", boat + Vector3(2., 26., 0.), Motion.SPIN, 204, Vector3.UP)
	for j in 4:
		var flurry := G.new()
		flurry.oval(Vector3.ZERO, Vector3(3.5, 3.84, 3.5), SNOW, 6, 4)
		moving(flurry, "Vapor", boat + Vector3(-11., 26., 0.), Motion.VENT, 272, Vector3(-11., 16., 0.), j * .25)


func _ice() -> void:
	var shard := G.new()
	shard.column(Vector3.ZERO, 15., 8., 7., Color("#539dd6"), 7, Vector3(0., 0., 1.32))
	shard.column(Vector3(0., 14.9, 1.32), 7., 7.1, 3.8, GLACIER, 7, Vector3(1.31, 0., 0.))
	shard.column(Vector3(1.31, 21.9, 1.32), 2.2, 3.92, 3.24, SNOW, 7)
	var floe := G.new()
	floe.column(Vector3.DOWN * 1.8, 2.93, 6.5, 6., ICE, 7)
	floe.column(Vector3.UP * 1.1, .85, 6., 5.62, SNOW, 7)
	scene.model("IceFloes", floe)
	scene.model("Colony", penguin())
	scene.model("Berg", shard)
	for j in 674:
		var p := Vector3(rng.randf_range(-319., 354.), -8., rng.randf_range(-278., 297.))
		var size := rng.randf_range(.68, 2.76)
		if not claim(p, size * 9.21):
			continue
		var i := path.nearest(p)
		if (j % 3 != 1 and absf(p.x) >= 61.) or path.at(i).y > 92.:
			var h := clampf(path.at(i).y + rng.randf_range(-42., 58.), 19., 177.)
			scene.place_scaled("Berg", p + Vector3.DOWN * 5., Vector3(size, h / 24., size), rng.randf() * TAU)
		else:
			scene.place("IceFloes", p, size, float(j))
			for k in range(j % 3):
				var spot := p + Vector3(2. * k - 1., 1.96, .31) * size
				scene.place("Colony", spot, .39 * size, rng.randf_range(-1., 1.))
	scene.thin_on_low([&"Berg", &"Colony"])
	for key: StringName in [&"IceFloes", &"Colony"]:
		Motion.mark(scene.root.get_node(NodePath(key)), Motion.BOB, 664, Vector3(1.13, .26, -1.83))
	Motion.mark(scene.root.get_node("Berg"), Motion.BOB, 1150, Vector3(-1.86, -.18, .62))
