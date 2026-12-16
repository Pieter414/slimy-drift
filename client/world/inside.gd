extends "res://client/world/master_scenery.gd"
## From the supermarket shelf to the inside of a very hungry slime.

const RIND := Color("#ab2055")
const CANDY := Color("#ff6493")
const TONGUE := Color("#ff5686")
const LIME := Color("#c6f73a")
const BLUE := Color("#3987df")
const WHITE := Color("#fffff9")
const CHROME := Color("#7b86b2")


func build() -> void:
	if path.id == "grocery":
		_shopping()
		_shelves()
		_checkout()
		flags([RED, WHITE])
	else:
		_mouth()
		_stomach()
		_cells()
		flags([TONGUE, LIME])


func _shopping() -> void:
	var trolley := G.new()
	var frame := G.new()
	var spot := Vector3(-22., -5., -187.)
	claim(spot, 43.)
	# Tapered wire basket, a low load shelf and four casters.
	for side: int in [-1, 1]:
		var a := Vector3(-28., 10., 13. * side)
		var b := Vector3(31., 10., 13. * side)
		frame.beam(a, b, 1.7, 1.48, CHROME)
		frame.beam(a, a + Vector3(-4., 48., 0.), 1.44, 1.66, RED)
		frame.beam(a + Vector3(0., 26., 0.), b, 1.63, 1.82, CHROME)
		for x in [-23., 24.]:
			var p := Vector3(x, 5.6, side * 13.)
			frame.oval(p, Vector3(5.51, 5.67, 2.38), INK, 10, 6)
			frame.oval(p + Vector3.BACK * 1.25 * side, Vector3(3.26, 3.28, 1.63), MILK, 9, 5)
			frame.beam(p, p + Vector3.UP * 5., 1.37, 1.52, CHROME)
		for i in 10:
			var low := Vector3(-27. + 5.91 * i, 24., 13. * side)
			var high := Vector3(-29. + 6.99 * i, 49., 17. * side)
			frame.beam(low, high, .66, .71, CHROME)
			if i in [0, 9]:
				frame.beam(low, Vector3(low.x, low.y, -low.z), 1.4, 1.4, CHROME)
				frame.beam(high, Vector3(high.x, high.y, -high.z), 1.5, 1.5, RED)
		for i in 5:
			var a1 := Vector3(-27. - .5 * i, 24. + 6.25 * i, (13. + i) * side)
			var b1 := a1 + Vector3.RIGHT * (53. + 2.5 * i)
			frame.beam(a1, b1, 1.32, 1.34, RED if i == 4 else CHROME)
	frame.box(Vector3(-32., 58., 0.), Vector3(3.4, 3.74, 36.), RED)
	frame.box(Vector3(0, 24., 0.), Vector3(54., 2., 27.), CHROME)
	trolley.oval(Vector3(-15., 52., 2.), Vector3(11., 30., 9.), Color("#df8c42"), 10, 7, Basis(Vector3.BACK, .27))
	for i in 4:
		trolley.oval(Vector3(-16.9 - i * 1.8, 59. + 5.48 * i, 9.), Vector3(7., 1.6, 2.17), MILK, 7, 4)
	trolley.oval(Vector3(14., 43., -1.), Vector3(15., 16., 16.), RED, 10, 6)
	trolley.beam(Vector3(14., 54., 0.), Vector3(16., 65., 1.), 1.4, 1.5, Color("#86403b"))
	trolley.oval(Vector3(20., 63., 0.), Vector3(6., 2., 3.), LIME, 7, 4, Basis(Vector3.BACK, .4))
	eyes(trolley, Vector3(14., 51., 11.8), 4., 2.21)
	for shape: G in [frame, trolley]:
		feature(shape, "Cart" if shape == frame else "Groceries", spot).rotation.y = .21
	var drink := _milk()
	var carton := Vector3(64., -5., -183.)
	feature(drink, "MilkRun", carton).basis = Basis(Vector3.UP, -.57).scaled(Vector3.ONE * 3.38)
	claim(carton, 21.)


func _milk() -> G:
	var milk := G.new()
	milk.box(Vector3.UP * 7.2, Vector3(8., 14.4, 8.), MILK)
	milk.box(Vector3.UP * 3.4, Vector3(8.1, 6.8, 8.1), BLUE)
	milk.box(Vector3.UP * 7.8, Vector3(8.2, .61, 8.2), RED)
	milk.box(Vector3.UP * 14.44, Vector3(7.97, 5.8, 5.8), WHITE, Basis(Vector3.RIGHT, PI / 4.))
	milk.box(Vector3.UP * 18.33, Vector3(8., 1.62, .61), BLUE)
	eyes(milk, Vector3(0., 11.36, 4.09), 1.62, 1.08)
	milk.oval(Vector3(0., 3.93, 4.12), Vector3(1.64, 2.21, .68), WHITE)
	return milk


func _shelves() -> void:
	# Retail-scale sets around tiny racers. The high shelves are visible
	# from the top of the course, including the rows behind the start.
	var room := G.new()
	var lights := G.new()
	room.panel(Vector3.UP * 298., Vector3.RIGHT * 540., Vector3.BACK * 540., Color("#e3d4bb"))
	for row in range(-5, 6):
		for k in range(-4, 5):
			var p := Vector3(73. * row, 276., 82. * k)
			lights.box(p, Vector3(46., 3., 11.), WHITE)
			room.box(p + Vector3.UP * 11., Vector3(1.4, 22., 1.6), INK)
	room.attach(scene.root, "Atrium", false)
	lights.attach(scene.root, "Lightboxes", false, true)
	var shelf := G.new()
	var tins := G.new()
	var colors := [CITRUS, RED, MINT, BLUE]
	for k in 5:
		var y := k * 17.
		shelf.box(Vector3(0., y, 0.), Vector3(46., 1.7, 14.), CHROME)
		shelf.box(Vector3(0., y, 7.3), Vector3(46., 2.46, .8), RED)
		if k == 4:
			break
		for side in [-1, 1]:
			shelf.box(Vector3(22. * side, y + 8., -5.8), Vector3(1.7, 18., 1.42), INK)
		for j in 4:
			var p := Vector3(j * 10.7 - 16.05, y + .8, .72)
			var color := Color(colors[(k + j) % 4])
			if k % 2:
				tins.column(p, 13.4, 4.59, 4.59, color, 8)
				tins.column(p + Vector3.UP * 8., 1., 4.74, 4.74, WHITE, 8)
				tins.column(p + Vector3.UP * 13.27, .76, 4.74, 4.74, CITRUS, 8)
			else:
				tins.box(p + Vector3.UP * 6.8, Vector3(9., 13.49, 7.43), color)
				tins.box(p + Vector3(0., 7.48, 3.81), Vector3(6.36, 4.1, .36), MILK)
			shelf.box(p + Vector3(0., -.8, 7.05), Vector3(6.9, 1.53, .41), CITRUS)
	scene.model("Shelving", shelf)
	scene.model("Stock", tins)
	for side in 4:
		var basis := Basis(Vector3.UP, side * PI * .5)
		for j in range(-5, 6):
			var p := basis * Vector3(j * 57., -5., -348.)
			_place_shelf(p, side * PI * .5, Vector3(1.22, 3.36, 1.62))
	for i in range(29, path.count, 13):
		var p := path.at(i, 44. if i % 2 else -49.)
		if absf(p.x) < 113. and p.z < 94. and p.z > -241.:
			continue
		if not claim(p, 25.):
			continue
		var along := path.forward(i)
		var height := clampf(p.y + 24., 46., 204.)
		_place_shelf(Vector3(p.x, -5., p.z), atan2(-along.z, along.x), Vector3(1., height / 69., 1.))
	scene.thin_on_low([&"Stock"])


func _place_shelf(p: Vector3, yaw: float, size: Vector3) -> void:
	scene.place_scaled("Shelving", p, size, yaw)
	scene.place_scaled("Stock", p, size, yaw)


func _checkout() -> void:
	# Moving stock on the checkout belt to the right of the start.
	var belt := G.new()
	belt.box(Vector3(27., -4.77, 0.), Vector3(19., .59, 212.), INK)
	for x in [18., 36.]:
		belt.box(Vector3(x, -4.18, 0.), Vector3(1.23, 1.8, 212.), RED)
	for z in [-98., 98.]:
		belt.box(Vector3(27., 1.5, z), Vector3(22., 12., 21.), CHROME)
		belt.box(Vector3(27., 8., z), Vector3(23., 2., 22.), RED)
	belt.attach(scene.root, "Conveyor")
	var purchases := G.new()
	for i in range(-3, 4):
		var p := Vector3(26. * i, 0., 0.)
		purchases.oval(p + Vector3.UP * 3., Vector3(4.32, 4.29, 4.), CITRUS, 8, 4)
		purchases.column(p + Vector3(1., 6.48, 0.), 1.7, 1., .35, MINT, 6)
		purchases.box(p + Vector3(13., 3., .83), Vector3(8., 5.59, 8.), MINT)
		purchases.box(p + Vector3(13., 3., .83), Vector3(8.14, 1.89, 8.14), WHITE)
	moving(purchases, "Purchases", Vector3(27., -4.17, 0.), Motion.BELT, 208,
		Vector3.FORWARD * 26.).rotation.y = PI * .5


func _mouth() -> void:
	var head := G.new()
	var pupil := G.new()
	var origin := Vector3(0., 7., -83.)
	donut(head, Vector3.ZERO, 23., 5.33, Color("#69cf65"), 24)
	donut(head, Vector3.BACK * 2.7, 18.74, 3.38, CANDY, 24)
	for side: int in [-1, 1]:
		var orbit := Vector3(side * 10.22, 20.61, 1.62)
		head.oval(orbit - Vector3.BACK * 1.6, Vector3(10.24, 11.3, 8.1), MINT, 10, 6)
		head.oval(orbit + Vector3.BACK * 2.31, Vector3(7.54, 8., 6.69), WHITE, 10, 6)
		pupil.oval(orbit + Vector3.BACK * 7.25, Vector3(4.32, 5.27, 3.16), INK, 9, 5)
		pupil.oval(orbit + Vector3(-1.72, 1.7, 9.76), Vector3.ONE * 1.35, WHITE, 6, 4)
		head.oval(Vector3(side * 20.62, 1.08, 5.), Vector3(6.6, 5.7, 3.27), TONGUE, 8, 4)
		claim(origin + Vector3.RIGHT * side * 20., 12.)
	for i in range(-2, 3):
		var p := Vector3(5.1 * i, 14.5 - .83 * i * i, 2.3)
		var basis := Basis(Vector3.BACK, -.26 * i)
		head.oval(p, Vector3(2.73, 4.85, 2.36), MILK, 7, 4, basis)
	moving(head, "Gulp", origin, Motion.PULSE, 162, Vector3(.02, .048, .02))
	moving(pupil, "LookOut", origin, Motion.BOB, 139, Vector3(1.66, .74, 0.))


func _stomach() -> void:
	# A continuous, twisting backdrop surrounds the road. Keep the
	# interior open so a drone can fly from the hills to the gateway.
	var spiral := G.new()
	for j in 7:
		var line := PackedVector3Array()
		for i in 49:
			var t := TAU * i / 48.
			var radius := 375. + 15. * cos(5. * t + j * .71)
			var y := j * 41. - 14. + 21. * sin(6. * t + j * .82)
			line.append(Vector3(sin(t) * radius, y, cos(t) * radius))
		spiral.tube(line, 36., RIND.lightened((j % 3) * .086), 8)
	spiral.attach(scene.root, "Coils", false)
	var polyp := G.new()
	var pink := Color("#fd7893")
	polyp.column(Vector3.ZERO, 21., 7., 5., RIND, 7, Vector3(3., 0., 1.))
	polyp.column(Vector3(3., 20., 1.), 5., 5.2, 3.96, CANDY, 7)
	polyp.oval(Vector3(3., 25.08, 1.), Vector3(5.13, 5.4, 5.1), pink, 7, 4)
	for i in 4:
		var p := Vector3.RIGHT.rotated(Vector3.UP, i * PI * .5) * 3.7
		polyp.oval(Vector3(3., 27., 1.) + p, Vector3(2., 2.26, 2.), CANDY, 6, 3)
	scene.model("Villi", polyp)
	for i in range(6, path.count, 4):
		var p := path.at(i, (-1. if i % 8 == 2 else 1.) * rng.randf_range(23., 53.))
		var size := rng.randf_range(.63, 1.56)
		if absf(p.x) < 61. and p.z > -103. and p.z < 42.:
			continue
		if not claim(p, size * 9.7):
			continue
		var height := maxf(16., p.y + rng.randf_range(-17., 37.))
		scene.place_scaled("Villi", Vector3(p.x, -11., p.z), Vector3(size, height / 29., size), rng.randf() * TAU)
	scene.thin_on_low([&"Villi"])
	# Moving outer muscles hug the tunnels. Oscillation is radial so
	# the lane and the holes stay clear for both travel directions.
	var tube := G.new()
	donut(tube, Vector3.ZERO, 10.53, 1.52, pink)
	donut(tube, Vector3.BACK * 2.87, 11., .72, LIME)
	scene.model("Muscle", tube)
	for i in range(24, path.count - 8, 3):
		if path.tunnels[i] and path.tunnels[i + 2]:
			var p := path.at(i, 0., 4.8)
			var yaw := atan2(-path.right[i].z, path.right[i].x)
			scene.place("Muscle", p, 1., yaw)
	Motion.mark(scene.root.get_node("Muscle"), Motion.BOB, 163, Vector3.UP * .62)


func _cells() -> void:
	var cell := G.new()
	cell.oval(Vector3.ZERO, Vector3(3., 2.45, 3.2), LIME, 8, 5)
	eyes(cell, Vector3(0., .4, 2.76), 1.31, .59)
	for j in 8:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 8.)
		cell.beam(axis * 1.45 + Vector3.UP * 1.61, axis * 3.45 + Vector3.UP * 2.3, .51, .51, LIME)
		cell.oval(axis * 3.46 + Vector3.UP * 2.34, Vector3.ONE * .73, MINT, 6, 3)
	scene.model("Cultures", cell)
	for j in 167:
		var p := Vector3(rng.randf_range(-285., 309.), -6., rng.randf_range(-237., 214.))
		var size := rng.randf_range(.67, 2.18)
		if path.fits(p, 5.4 * size):
			scene.place("Cultures", p, size, rng.randf() * TAU)
	Motion.mark(scene.root.get_node("Cultures"), Motion.BOB, 222, Vector3(.88, 1.62, .58))
	for j in 8:
		var bubble := G.new()
		for i in 9:
			var p := Vector3(rng.randf_range(-12., 12.), i * 2.7, rng.randf_range(-6., 6.))
			bubble.oval(p, Vector3.ONE * rng.randf_range(.62, 2.21), LIME if i % 2 else MINT, 7, 4)
		var spot := Vector3(-79., -16., -62.) if j % 2 else Vector3(67., -16., -164.)
		moving(bubble, "Bubbles", spot, Motion.VENT, 362, Vector3(0., 78., -12.), j * .125)
