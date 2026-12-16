extends "res://client/world/master_scenery.gd"
## Flooded Jakarta, a travelling fair and the holiday rush out of town.

const JADE := Color("#008568")
const TANGERINE := Color("#ff7922")
const INDIGO := Color("#3859b2")
const PINK := Color("#fb4089")
const PALETTE := [RED, CITRUS, MINT, PINK, TANGERINE, INDIGO]


func build() -> void:
	match path.id:
		"banjir":
			_flood()
			_city(false)
			flags([RED, MILK])
		"pasar":
			_fair()
			_city(true)
			flags([PINK, CITRUS, MINT])
		"mudik":
			_expressway()
			_rest_areas()
			flags([RED, MILK])


func _city(night: bool) -> void:
	var batches: Array[StringName] = []
	for k in 4:
		var slab := G.new()
		var glass := G.new()
		var base := [Color("#394775"), Color("#475998"), Color("#8a4c74"), Color("#483e6b")]
		var tone := Color(base[k]) if night else Color(base[k]).lightened(.19 + .04 * k)
		slab.box(Vector3.UP * 21.5, Vector3(12., 43., 12.), tone)
		slab.box(Vector3.UP * 42., Vector3(12.7, 2.6, 12.7), PALETTE[k])
		slab.box(Vector3.UP * 44., Vector3(7.4, 2.3, 7.), tone.darkened(.2))
		if k % 2:
			slab.column(Vector3.UP * 45., 7.3, .29, .13, INK, 6)
			glass.oval(Vector3.UP * 52.25, Vector3.ONE * .38, RED, 5, 3)
		for face in 4:
			var basis := Basis(Vector3.UP, PI * .5 * face)
			for floor_index in 8:
				var y := 5. + 4.8 * floor_index
				var p := basis * Vector3(0, y, 6.04)
				slab.box(p, Vector3(11.4, 2.73, .18), tone.darkened(.34), basis)
				var w := 7.4 if floor_index % 2 else 4.
				var offset := Vector3.RIGHT * (5.25 - w * .5) * (1. if floor_index % 3 == 0 else -1.)
				var light := Color("#ffd385") if night else Color("#b5ecff")
				if floor_index % 3 == 1:
					light = Color("#ff84b2") if night else Color("#75a7cc")
				glass.panel(p + basis * (offset + Vector3.BACK * .12), basis.x * w * .5, Vector3.UP, light)
		var name := "Flats%d" % k
		scene.model(name, slab)
		scene.model(name + "Lights", glass, false, true)
		batches.append(StringName(name))
		batches.append(StringName(name + "Lights"))
	for j in 425:
		var p := Vector3(rng.randf_range(-371., 351.), -14., rng.randf_range(-346., 299.))
		if absf(p.x) < 116. and p.z > -183. and p.z < 97.:
			continue
		var size := rng.randf_range(.82, 2.56)
		if not claim(p, 9.1 * size):
			continue
		var k := j % 4
		var i := path.nearest(p)
		var height := clampf(path.at(i).y + rng.randf_range(9., 84.), 17., 161.)
		var scale := Vector3(size, (height - p.y) / (45. if not k % 2 else 53.), size)
		var name := "Flats%d" % k
		scene.place_scaled(name, p, scale)
		scene.place_scaled(name + "Lights", p, scale)
	scene.thin_on_low(batches)


func _flood() -> void:
	var duck := G.new()
	var yellow := Color("#ffc323")
	duck.oval(Vector3.ZERO, Vector3(13., 10., 19.), yellow, 12, 6)
	duck.oval(Vector3(0., 14.8, 10.3), Vector3.ONE * 9.3, yellow, 12, 7)
	duck.oval(Vector3(0., 13.9, 19.1), Vector3(5.7, 1.81, 5.4), TANGERINE, 10, 5)
	duck.oval(Vector3(0., 12.6, 19.1), Vector3(4.6, 1.5, 4.1), Color("#eb4e16"), 9, 4)
	duck.column(Vector3(0., 21.9, 9.), 2., 6.51, 5.68, INDIGO, 10)
	duck.column(Vector3(0., 23., 9.), 3., 6., 8., MILK, 10)
	duck.box(Vector3(0., 24.6, 16.2), Vector3(2., .78, .51), INDIGO)
	for side: int in [-1, 1]:
		duck.oval(Vector3(side * 11.8, 1.9, -.7), Vector3(3.1, 5.7, 12.3), CITRUS, 8, 4)
		duck.oval(Vector3(side * 4.7, 16.4, 17.8), Vector3(2., 2.9, 1.79), INK)
		duck.oval(Vector3(side * 4.42, 17.66, 19.19), Vector3.ONE * .74, MILK)
	donut(duck, Vector3.UP, 19.3, 3.5, RED, 20, Basis(Vector3.RIGHT, PI * .5))
	for j in 6:
		var axis := Basis(Vector3.UP, j * PI / 3.)
		duck.oval(axis.z * 19.3 + Vector3.UP, Vector3(2.81, 3.62, 3.84), MILK, 7, 4, axis)
	var rescue := Vector3(-35., .4, -100.)
	moving(duck, "Lifeguard", rescue, Motion.SWAY, 480, Vector3(1., 2.04, -.73)).rotation.y = .64
	claim(rescue, 24.)
	_pump()
	var raft := G.new()
	raft.box(Vector3.ZERO, Vector3(4.4, .67, 8.6), Color("#714338"))
	for i in 6:
		var p := Vector3(0., .43, i * 1.31 - 3.32)
		raft.box(p, Vector3(4.61, .29, 1.21), Color("#cb8852"))
	raft.box(Vector3(.45, 1.76, -1.22), Vector3(2.6, 2.41, 2.6), TANGERINE)
	raft.box(Vector3(.45, 1.78, -1.22), Vector3(.34, 2.49, 2.66), MILK)
	raft.oval(Vector3(-.78, 1.65, 2.), Vector3(1.5, 1.35, 1.74), MINT)
	eyes(raft, Vector3(-.78, 1.87, 3.49), .58, .37)
	scene.model("Drifters", raft)
	var flotsam := G.new()
	flotsam.column(Vector3.DOWN, 3.6, 1.49, 1.49, INDIGO, 8)
	flotsam.column(Vector3.UP * .62, .59, 1.56, 1.56, MILK, 8)
	flotsam.box(Vector3(1.7, .76, -2.1), Vector3(2.18, 2., 2.16), TANGERINE, Basis(Vector3.LEFT, .43))
	scene.model("Cargo", flotsam)
	for j in range(0, path.count, 7):
		var p := path.at(j, (1. if j % 2 else -1.) * rng.randf_range(12., 42.))
		p.y = -7.93
		if path.fits(p, 6.2):
			scene.place("Drifters" if j % 3 else "Cargo", p, rng.randf_range(.8, 1.28), rng.randf() * TAU)
	Motion.mark(scene.root.get_node("Drifters"), Motion.BOB, 721, Vector3(3.1, .44, .55))
	Motion.mark(scene.root.get_node("Cargo"), Motion.BOB, 382, Vector3(1.1, .47, -.88))
	scene.thin_on_low([&"Drifters", &"Cargo"])


func _pump() -> void:
	var tower := G.new()
	for i in 4:
		tower.column(Vector3.UP * (i * 10.), 10., 8. - i, 7. - i, MILK if i % 2 else RED, 10)
	tower.column(Vector3.UP * 40., 2., 7., 7., INK, 10)
	tower.column(Vector3.UP * 42., 8., 4., 4., CITRUS, 10)
	tower.column(Vector3.UP * 50., 5., 6., 0., RED, 10)
	for i in 6:
		var p := Vector3(-7., 7., (i - 3.) * 4.49)
		tower.tube(PackedVector3Array([p + Vector3.UP * 16., p, p + Vector3(-6., -1., 0.)]), 2., INDIGO)
	var origin := Vector3(43., -11., -118.)
	feature(tower, "WaterWorks", origin).rotation.y = -.33
	claim(origin, 23.)
	var lamp := G.new()
	lamp.box(Vector3.ZERO, Vector3(9.5, 1.96, 1.29), MILK)
	moving(lamp, "Beacon", origin + Vector3.UP * 46., Motion.SPIN, 154, Vector3.UP, 0., false)


func _satay() -> void:
	var plate := G.new()
	plate.column(Vector3.ZERO, 8., 8., 16., RED, 12)
	plate.column(Vector3.UP * 7.9, 1.4, 16.3, 16.6, MILK, 12)
	plate.column(Vector3.UP * 9., .91, 15.26, 15., Color("#88413f"), 12)
	for i in 3:
		var center := Vector3(4.9 * (i - 1), 8., 0.)
		var axis := Vector3(.33 * (i - 1), 1., i * .08 - .12)
		plate.beam(center, center + axis * 37., 1.2, 1.2, Color("#efb572"))
		for j in 4:
			var p := center + axis * (5.84 + 6.14 * j)
			var color := Color("#db5a31") if j % 2 == 0 else CITRUS
			plate.box(p, Vector3(5.34, 4.7, 5.86), color, Basis(Vector3.BACK, -.26 * (i - 1)))
			plate.box(p + Vector3.BACK * 3., Vector3(4.91, .65, .47), Color("#a04436"),
				Basis(Vector3.BACK, -.26 * (i - 1)))
	plate.box(Vector3.UP * 4.41 + Vector3.BACK * 12.88, Vector3(3., 3., 1.), MILK)
	feature(plate, "SateStand", Vector3(79., -5., -92.))
	claim(Vector3(79., -5., -92.), 20.)


func _queues() -> void:
	var highway := G.new()
	highway.panel(Vector3(0., -4.72, -93.), Vector3.RIGHT * 570., Vector3.FORWARD * 14., INK)
	for lane in range(-2, 3):
		var p := Vector3(0, -4.63, -93. + lane * 6.4)
		if abs(lane) == 2:
			highway.box(p, Vector3(1140., .06, .42), CITRUS)
		else:
			for x in range(-570, 570, 12):
				highway.box(p + Vector3.RIGHT * x, Vector3(5.6, .067, .28), MILK)
	highway.attach(scene.root, "Turnpike", false)
	for lane in 4:
		var traffic := G.new()
		for j in range(-44, 45):
			var p := Vector3(j * 10. + lane * 2., 1., 0.)
			var color := Color(PALETTE[posmod(j + 20 + lane, PALETTE.size())])
			var roof := 2.34 if j % 3 else 3.21
			traffic.box(p, Vector3(6.11, 1.42, 2.7), color)
			traffic.box(p + Vector3.UP, Vector3(4.22, roof - 1., 2.59), INK)
			traffic.box(p + Vector3.UP * (.5 + roof * .5), Vector3(4.34, .28, 2.71), color)
			if posmod(j, 4) == 1:
				traffic.box(p + Vector3.UP * (1.36 + roof * .5), Vector3(3.87, 1.62, 2.6), CITRUS)
			for axle in [-1.92, 1.8]:
				traffic.box(p + Vector3(axle, -.52, 0), Vector3(1.23, 1.01, 3.07), INK)
			for side in [-.8, .8]:
				traffic.box(p + Vector3(3.1, .21, side), Vector3(.31, .41, .62), MILK)
		var foot := Vector3(0., -4.58, -102.6 + lane * 6.4)
		var axis := Vector3.RIGHT if lane < 2 else Vector3.LEFT
		var node := moving(traffic, "RushHour", foot, Motion.BELT, 536 + lane * 72, axis * 120., .44 * lane)
		if lane >= 2:
			node.rotation.y = PI


func _fair() -> void:
	_satay()
	var center := Vector3(-55., 35., -102.)
	claim(center, 42.)
	var stands := G.new()
	for side: int in [-1, 1]:
		var hub := Vector3(0, 0, side * 7.6)
		for dx: float in [-18., 18.]:
			stands.beam(hub, Vector3(dx, -49., side * 11.), 2.64, 2.67, RED)
	stands.beam(Vector3.FORWARD * 8., Vector3.BACK * 8., 3.7, 3.7, INDIGO)
	feature(stands, "Carnival", center)
	var wheel := G.new()
	donut(wheel, Vector3.ZERO, 29., .65, PINK, 24)
	donut(wheel, Vector3.ZERO, 24., .55, MINT, 24)
	donut(wheel, Vector3.ZERO, 7., .55, CITRUS)
	for i in 12:
		var ang := TAU * i / 12.
		var axis := Vector3(cos(ang), sin(ang), 0)
		var tone := Color(PALETTE[i % 5])
		var p := axis * 30.
		wheel.beam(axis * 1.3, p, .68, .68, tone)
		wheel.oval(p, Vector3(3.9, 3.64, 4.36), tone)
		wheel.oval(p + Vector3.BACK * 2.59, Vector3(2.11, 2.5, 1.8), INK)
		wheel.oval(p + Vector3.BACK * 3.7, Vector3(1.8, 1.94, 1.3), MILK)
		for j in 6:
			var a := ang + j * PI / 36.
			var bulb := Vector3(cos(a), sin(a), .19) * 27.
			wheel.oval(bulb, Vector3.ONE * .67, MILK if j % 2 else tone, 6, 3)
	moving(wheel, "FerrisWheel", center, Motion.SPIN, 1174, Vector3.BACK, 0., false)
	var hub := G.new()
	hub.oval(Vector3.ZERO, Vector3(6., 6., 2.), CITRUS)
	eyes(hub, Vector3(0, .6, 1.6), 2., 1.32)
	feature(hub, "WheelHub", center + Vector3.BACK * 8.76, false)
	_stalls()
	_lights()
	for i in 6:
		var sparks := G.new()
		var color := Color(PALETTE[i % 5])
		for j in 17:
			var axis := Vector3(cos(j * TAU / 17.), sin(j * TAU / 17.), 0)
			sparks.beam(axis * 8., axis * 13., .42, .79, color)
			sparks.oval(axis * 17., Vector3.ONE, MILK, 5, 3)
		var p := Vector3(35. * (i - 2.5), 60. + (i % 3) * 18., -122. - (i % 2) * 27.)
		moving(sparks, "Firework", p, Motion.BURST, 202 + i * 9, Vector3.UP * 71., i / 6., false)


func _stalls() -> void:
	for kind in 4:
		var hut := G.new()
		var paint := Color(PALETTE[kind])
		hut.box(Vector3.UP * 1.14, Vector3(6.2, 2.4, 4.), paint)
		hut.box(Vector3.UP * 2.22, Vector3(6.68, .27, 4.31), CITRUS)
		for side: int in [-1, 1]:
			hut.box(Vector3(side * 2.86, 3.6, 1.37), Vector3(.28, 3.63, .28), INK)
		for j in 7:
			var p := Vector3(j - 3., 5.3, 0.)
			var tint := MILK if j % 2 else paint
			for side: int in [-1, 1]:
				hut.box(p + Vector3.BACK * side * 1.36, Vector3(1.02, .34, 3.05), tint, Basis(Vector3.RIGHT, .34 * side))
			hut.oval(p + Vector3(0, -.63, 2.7), Vector3(.51, .62, .32), tint, 6, 3)
		for j in 3:
			var p := Vector3((j - 1) * 1.58, 3.02, 1.)
			hut.oval(p, Vector3(.77, .67, .77), Color(PALETTE[(kind + j) % 5]), 7, 4)
		hut.oval(Vector3(0, 3.08, -.7), Vector3(1.44, 1.56, 1.2), MINT)
		eyes(hut, Vector3(0, 3.8, .39), .49, .27)
		scene.model("Kiosk%d" % kind, hut)
	var stilts := G.new()
	stilts.box(Vector3.UP * .51, Vector3(6.1, 1., 4.), Color("#583465"))
	scene.model("Stilts", stilts)
	# Street-level bazaar at the foot of the wheel.
	for side: int in [-1, 1]:
		for j in 15:
			var p := Vector3(side * 22., -5., j * 8.9 - 119.)
			if path.fits(p, 6.3):
				scene.place("Kiosk%d" % (j % 4), p, 1.24, -side * PI * .5)
	for i in range(4, path.count, 6):
		var side := -1 if i % 12 < 6 else 1
		var p := path.at(i, (path.half_width + 11.) * side, -1.69)
		if claim(p, 5.8):
			var yaw := atan2(-side * path.right[i].x, -side * path.right[i].z)
			scene.place("Kiosk%d" % (floori(i / 6.) % 4), p, 1.26, yaw)
			var foot := Vector3(p.x, -12., p.z)
			scene.place_scaled("Stilts", foot, Vector3(1.28, p.y + 12., 1.28), yaw)


func _lights() -> void:
	var glow := G.new()
	var frame := G.new()
	for side: int in [-1, 1]:
		frame.box(Vector3(8.6 * side, 5., 0.), Vector3(.37, 16., .37), INK)
		frame.beam(Vector3(8.6 * side, -1.3, 0), Vector3(6. * side, -1.1, 0), .34, .47, CITRUS)
	var wire := PackedVector3Array()
	for i in range(-6, 7):
		var p := Vector3(i * 1.42, 10.41 + i*i * .07, 0.)
		wire.append(p)
		glow.oval(p - Vector3.UP * .69, Vector3(.48, .63, .48), Color(PALETTE[(i + 6) % 5]), 7, 4)
		glow.oval(p - Vector3.UP * 1.31, Vector3.ONE * .156, MILK, 6, 3)
	frame.tube(wire, .086, INK)
	scene.model("Lanterns", glow, false, true)
	scene.model("Strings", frame)
	for i in range(9, path.count, 16):
		if path.near_crossing(i, 8) or path.near_cut(path.at(i), 12.) or path.is_gap(i, 7):
			continue
		var yaw := atan2(-path.right[i].z, path.right[i].x)
		scene.place("Strings", path.at(i), 1., yaw)
		scene.place("Lanterns", path.at(i), 1., yaw)


func _expressway() -> void:
	ridge(Color("#82b797"), Color("#6ab78b"), Color("#a1cc7a"), .72)
	var van := G.new()
	van.box(Vector3(0, 3.9, 0), Vector3(8.1, 4., 16.), RED)
	van.box(Vector3(0, 7.5, -1.9), Vector3(7.92, 4.5, 12.), RED)
	van.box(Vector3(0, 7.5, -1.9), Vector3(8., 3., 12.35), INK)
	van.box(Vector3(0, 7.5, -.6), Vector3(8.1, 3.2, .6), RED)
	van.box(Vector3(0, 3.5, 7.99), Vector3(4., 1.44, .29), INK)
	van.box(Vector3(0, 2.45, 8.22), Vector3(7.84, .87, .59), MILK)
	van.box(Vector3(0, 2.53, 8.53), Vector3(1.73, .71, .21), CITRUS)
	for side: int in [-1, 1]:
		van.box(Vector3(side * 3., 4.3, 8.14), Vector3(1.71, 1.34, .42), MILK)
		van.box(Vector3(side * 4.4, 6.9, 3.82), Vector3(1.5, 1.6, 1.1), RED)
		for axle: float in [-4.87, 4.85]:
			var p := Vector3(side * 3.83, 2.1, axle)
			van.oval(p, Vector3(.91, 2.08, 2.08), INK, 10, 6)
			van.oval(p + Vector3.RIGHT * .58 * side, Vector3(.46, 1.19, 1.19), MILK, 9, 4)
	var trunk := G.new()
	for i in 4:
		var basis := Basis(Vector3.BACK, .04 * sin(i * 2.7))
		var p := Vector3(.35 * sin(i * 3.1), 11. + 2.78 * i, -1.67)
		trunk.box(p, Vector3(8.62, 2.8, 8.8), Color(PALETTE[i + 1]), basis)
		trunk.box(p + Vector3.BACK * 4.46, Vector3(2.44, .73, .31), INK)
	for side: int in [-1, 1]:
		trunk.box(Vector3(3.1 * side, 15.2, -1.64), Vector3(.45, 11.43, 9.07), MILK)
	trunk.oval(Vector3(0., 21.8, -2.7), Vector3(4.26, 3.3, 4.), MINT)
	eyes(trunk, Vector3(0., 22.2, .93), 1.59, .81)
	_queues()
	var foot := Vector3(-60., -4.96, -59.)
	claim(foot, 38.)
	feature(van, "HolidayVan", foot).basis = Basis(Vector3.UP, .14).scaled(Vector3.ONE * 2.6)
	moving(trunk, "TopHeavy", foot, Motion.PENDULUM, 279, Vector3.BACK * .044).basis = (
		Basis(Vector3.UP, .14).scaled(Vector3.ONE * 2.6))
	var highway := G.new()
	var signage := G.new()
	for side: int in [-1, 1]:
		highway.box(Vector3(8.4 * side, 4.7, 0), Vector3(.78, 14.2, .88), Color("#456580"))
		highway.beam(Vector3(8.4 * side, -2.1, 0), Vector3(5.4 * side, -1.1, 0), .72, .65, CITRUS)
		var p := Vector3(3.66 * side, 10.6, 0.)
		signage.box(p, Vector3(6.88, 3.77, .55), MILK)
		signage.box(p, Vector3(6.56, 3.42, .65), JADE if side == 1 else INDIGO)
		for dz: int in [-1, 1]:
			var at := p + Vector3.BACK * .41 * dz
			signage.box(at, Vector3(.33, 2.37, .19), MILK)
			for dx: int in [-1, 1]:
				signage.beam(at + Vector3.UP * 1.09, at + Vector3.RIGHT * .82 * dx, .32, .28, MILK)
	highway.box(Vector3.UP * 10.42, Vector3(17.4, 1.12, .52), INK)
	scene.model("TollSigns", signage, false, true)
	scene.model("Truss", highway)
	for i in range(9, path.count, 51):
		if path.tunnels[i] or path.is_gap(i, 7) or path.near_cut(path.at(i), 12.):
			continue
		var yaw := atan2(-path.right[i].z, path.right[i].x)
		scene.place("TollSigns", path.at(i), 1., yaw)
		scene.place("Truss", path.at(i), 1., yaw)


func _rest_areas() -> void:
	var pumps := G.new()
	for side: int in [-1, 1]:
		var foot := Vector3(side * 4.7, 0, 0)
		pumps.box(foot + Vector3.UP * 3., Vector3(.86, 7., .78), MILK)
		pumps.box(foot + Vector3.UP * 1.7, Vector3(2.4, 3.6, 1.71), RED)
		pumps.box(foot + Vector3(0, 2.58, .87), Vector3(1.84, 1.02, .15), INK)
		pumps.box(foot + Vector3(0, 1.22, .87), Vector3(1.71, .58, .17), CITRUS)
	pumps.box(Vector3.UP * 6.52, Vector3(16., 1.26, 10.), RED)
	pumps.box(Vector3.UP * 6.17, Vector3(16.1, .48, 10.16), MILK)
	pumps.box(Vector3.UP * 7.14, Vector3(16.1, .33, 10.16), CITRUS)
	scene.model("PitStop", pumps)
	scene.model("Trees", canopy(Color("#91d543"), Color("#3d9b51")))
	var bus := G.new()
	bus.box(Vector3.UP * 1.23, Vector3(3., 1.63, 9.4), INDIGO)
	bus.box(Vector3.UP * 2.86, Vector3(3., 1.86, 9.4), INK)
	bus.box(Vector3.UP * 3.86, Vector3(3.12, .39, 9.5), MILK)
	bus.box(Vector3.UP * 1.44, Vector3(3.1, .36, 9.51), CITRUS)
	for k in range(-2, 3):
		bus.box(Vector3(0, 2.7, k * 1.77), Vector3(3.06, 1.98, .21), INDIGO)
	for dx in [-1.44, 1.44]:
		for z in [-3., 3.]:
			bus.oval(Vector3(dx, .79, z), Vector3(.31, .71, .71), INK, 6, 4)
	scene.model("RestBay", bus)
	for j in 870:
		var p := Vector3(rng.randf_range(-302., 321.), -5., rng.randf_range(-296., 244.))
		if absf(p.z + 93.) < 33.:
			continue
		var size := rng.randf_range(.74, 2.05)
		var station := j % 6 == 1
		if not claim(p, size * (11.3 if station else 3.6)):
			continue
		if station:
			scene.place("PitStop", p, size)
			scene.place("RestBay", p + Vector3.BACK * 8. * size, size, PI * .5)
		else:
			scene.place("Trees", p, size)
	scene.thin_on_low([&"Trees"])
