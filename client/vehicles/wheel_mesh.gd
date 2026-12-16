extends "res://client/vehicles/mesh_builder.gd"
## Wheel axis +X, outboard face on the right. One mesh serves all axles.

const Spec := preload("res://client/vehicles/car_spec.gd")
const ALLOY := Color(0.81, 0.89, 0.94, 6.0)
const GUNMETAL := Color(0.34, 0.4, 0.5, 6.0)
const RUBBER := Color("#202433")
const INK := Color("#101528")
const BRONZE := Color(1, .69, .26, 6)
const ENAMEL := Color("#fff2d8")
const PAINT := Color(1, 1, 1, 2)


func make(d: Spec, choice := 0) -> ArrayMesh:
	# Negative joint exempts tyres from the chassis crumple field. Their
	# suspension, bent axles and flat profiles are posed separately.
	joint = -1
	var r := d.radius
	if d.id == "flint" and choice == 0:
		return _roller(r)
	if d.id in ["carpet", "becak"] and choice == 0:
		return _open_spokes(r, d.id == "carpet")
	var truck := d.id in ["bison", "winch", "bus", "rsr", "fork", "safari", "trans", "metro",
		"oleng", "rover", "plow", "digger", "paje"]
	var rim := 0.54 if truck else 0.673
	if d.id in ["papaya", "zed", "sting", "bull", "soup", "bug", "firenza", "rotary", "egg", "fit", "fort"]:
		rim = .727
	elif d.id in ["pip", "skiff", "derby", "peel", "cart", "sundae", "chair", "desk", "odong"]:
		rim = .59
	if choice:
		rim = .726
	var segments := 18
	var profile := [
		Vector2(-0.37, rim),
		Vector2(-0.37, 0.87),
		Vector2(-0.27, 1.0),
		Vector2(0.26, 1.0),
		Vector2(0.355, 0.902),
		Vector2(0.373, 0.77),
		Vector2(0.36, rim),
	]
	for i in segments:
		var a := Vector3(0, cos(TAU * i / segments), sin(TAU * i / segments))
		var b := Vector3(0, cos(TAU * (i + 1) / segments), sin(TAU * (i + 1) / segments))
		for k in range(1, profile.size()):
			var before: Vector2 = profile[k - 1] * r
			var after: Vector2 = profile[k] * r
			var out := Vector3.LEFT if k <= 2 else Vector3.RIGHT
			var c := RUBBER
			if k == 3:
				out = a
				c = Color("#252a38") if i % 2 == 0 else RUBBER
			elif k == 6:
				c = INK
			var x := Vector3.RIGHT * before.x
			var y := Vector3.RIGHT * after.x
			quad(x + a * before.y, x + b * before.y, y + b * after.y, y + a * after.y, out, c)
		if truck and i % 2 == 0:
			box(
				a * r,
				Vector3(r * 0.52, 0.026, 0.078),
				RUBBER,
				Basis(Vector3.RIGHT, TAU * i / segments)
			)
	var edge := Vector3.RIGHT * r * 0.362
	var rr := r * rim
	var rim_color := BRONZE if d.id in ["tofu", "zed", "rsr", "paje", "brio", "coffin"] else ALLOY
	ring(-edge, Vector3.UP * r, Vector3.FORWARD * r, 0, INK, segments)
	ring(edge, Vector3.UP * rr, Vector3.BACK * rr, 0, INK, segments)
	if choice:
		_custom(choice, edge, rr)
		return build()
	if d.id in ["pip", "skiff", "sundae", "peel", "odong", "rice", "coffin"]:
		ring(edge * 1.05, Vector3.UP * r * .844, Vector3.BACK * r * .844, .77, ENAMEL, segments)
	if d.id in ["derby", "sting", "papaya", "bull", "chair", "egg", "fit", "innoy"]:
		rim_color = PAINT if d.id != "derby" else Color("#40ffcf")
		ring(edge * 1.04, Vector3.UP * r * .843, Vector3.BACK * r * .843, .953, rim_color, segments)
		rim_color = GUNMETAL
	ring(edge * 1.018, Vector3.UP * rr, Vector3.BACK * rr, 0.871, rim_color, segments)
	ring(edge * 1.021, Vector3.UP * rr, Vector3.BACK * rr, 0.969, GUNMETAL, segments)
	if d.id in ["odong", "cyber", "rice"]:
		_covers(d.id, edge, rr)
		return build()
	if d.id in ["pip", "derby", "winch", "peel", "brick", "fork", "bus", "sundae", "cart",
			"trans", "metro", "angkot", "bajaj", "safari", "medic", "banso", "plow", "digger",
			"oleng", "panther", "rover", "xania"]:
		_steel(d.id, edge, rr)
		return build()
	var spokes := 5
	if d.id in ["bison", "sprint", "soup", "civic", "evo", "paje", "brio", "innoy"]:
		spokes = 6
	if d.id in ["tofu", "papaya", "rsr", "rally", "rotary", "fit", "coffin"]:
		spokes = 8
	if d.id in ["zed", "fort"]:
		spokes = 7
	if d.id in ["sting", "bull", "bug", "firenza", "egg"]:
		spokes = 10
	if d.id in ["skiff", "chair", "desk"]:
		spokes = 3
	for i in spokes:
		var phi := TAU * i / spokes
		var twist := .28 if d.id in ["rocket", "sprint", "papaya", "skiff", "bull", "chair", "rotary",
			"bug", "egg", "fort", "desk", "innoy"] else 0.
		var start := Vector3(0, cos(phi), sin(phi)) * rr
		var end := Vector3(0, cos(phi + twist), sin(phi + twist)) * rr
		var w := Vector3.RIGHT.cross(start)
		var color := GUNMETAL if d.id in ["grt", "rocket", "bison", "pony"] else rim_color
		var outer := edge * 1.031 + end * 0.91
		var inner := edge * 1.08 + start * 0.23
		quad(
			inner - w * 0.116,
			inner + w * 0.116,
			outer + w * 0.183,
			outer - w * 0.183,
			Vector3.RIGHT,
			color
		)
		quad(
			inner + w * 0.1,
			inner + w * 0.154,
			outer + w * 0.218,
			outer + w * 0.165,
			Vector3.RIGHT,
			ALLOY
		)
	ring(edge * 1.1, Vector3.UP * rr * 0.29, Vector3.BACK * rr * 0.29, 0, GUNMETAL)
	ring(edge * 1.12, Vector3.UP * rr * 0.17, Vector3.BACK * rr * 0.17, 0, Color("#ffbd45"), 8)
	return build()


func _steel(id: String, edge: Vector3, rr: float) -> void:
	var color := GUNMETAL if id in ["derby", "bus", "fork"] else ALLOY
	if id in ["plow", "digger"]:
		color = BRONZE if id == "plow" else PAINT
	var count := 6 if id == "winch" else 8
	ring(edge * 1.04, Vector3.UP * rr * .91, Vector3.BACK * rr * .91, 0, color, 16)
	for i in count:
		var angle := TAU * i / count
		var r := Vector3(0, cos(angle), sin(angle)) * rr
		var hole := edge * 1.057 + r * .706
		ring(hole, Vector3.UP * rr * .158, Vector3.BACK * rr * .158, 0, INK, 8)
	if id in ["pip", "sundae", "peel", "panther", "rover"]:
		oval(edge * 1.082, Vector3(rr * .217, rr * .544, rr * .544), ALLOY, 10, 5)
	else:
		var center := Color("#ff9837") if id in ["winch", "bus", "fork"] else Color("#40ffcf")
		ring(edge * 1.089, Vector3.UP * rr * .359, Vector3.BACK * rr * .359, 0, INK)
		ring(edge * 1.11, Vector3.UP * rr * .244, Vector3.BACK * rr * .244, 0, center, 8)


func _covers(id: String, edge: Vector3, rr: float) -> void:
	var tint := {"odong": Color("#ff466b"), "cyber": RUBBER, "rice": ALLOY}
	var blades := 7 if id == "cyber" else 12
	var hub: Color = tint[id]
	for i in blades:
		var axis := Basis(Vector3.RIGHT, TAU * i / blades)
		var ray := axis.y * rr
		var width := axis.z * rr
		var end := edge * 1.039 + ray * (1.28 if id == "cyber" else .939)
		var start := edge * 1.17 + ray * .217
		var spread := width * (.35 if id == "cyber" else .116)
		quad(start - width * .122, end - spread, end + spread, start + width * .122,
			Vector3.RIGHT, hub)
		face([start - width * .122, end - spread, end - spread * .51], Vector3.RIGHT, GUNMETAL)
	ring(edge * 1.184, Vector3.UP * rr * .55, Vector3.BACK * rr * .55, 0., hub, blades)
	ring(edge * 1.215, Vector3.UP * rr * .377, Vector3.BACK * rr * .377, 0., INK, blades)
	if id == "odong":
		oval(edge * 1.26 + Vector3.UP * rr * .211, Vector3(.19, .26, .26) * rr, BRONZE, 8, 4)
	else:
		ring(edge * 1.226, Vector3.UP * rr * .228, Vector3.BACK * rr * .228, .622, ALLOY, 6)


func _open_spokes(r: float, enchanted: bool) -> ArrayMesh:
	# The rear cycle wheel is visible from both sides. A carpet rides on four
	# weightless glyphs, so leave air between its ground shadow and the rim.
	var outer := Color(.37, .93, 1., 4.) if enchanted else RUBBER
	var inside := BRONZE if enchanted else ALLOY
	var radius := r * (.804 if enchanted else 1.)
	var axle := Vector3.RIGHT * radius * (.178 if enchanted else .111)
	var count := 12 if enchanted else 20
	for sign_x: float in [-1., 1.]:
		var p := axle * sign_x
		var z := Vector3.BACK * radius * sign_x
		var y := Vector3.UP * radius
		ring(p, y, z, .872, outer, count)
		ring(p, y * .875, z * .875, .935, inside, count)
		ring(p * 1.44, y * .252, z * .252, 0., inside, 8)
		ring(p * 1.49, y * .177, z * .177, 0., INK, 8)
	for i in count:
		var a := Basis(Vector3.RIGHT, TAU * i / count).y * radius
		var b := Basis(Vector3.RIGHT, TAU * (i + 1) / count).y * radius
		quad(a + axle, a - axle, b - axle, b + axle, a, outer)
		quad(a * .821 + axle, a * .821 - axle, b * .821 - axle, b * .821 + axle, -a, inside)
		if not enchanted or i % 3 == 0:
			var width := .023 if enchanted else .009
			beam(axle * (1 if i % 2 else -1), a * .863, width, width, inside)
	beam(axle * -1.433, axle * 1.433, radius * .309, radius * .307, inside)
	return build()


func _custom(choice: int, edge: Vector3, rr: float) -> void:
	var tint: Color = [ALLOY, ENAMEL, BRONZE, Color(.23, 1., .86, 4.)][choice]
	var blades: int = [0, 14, 10, 5][choice]
	var twist: float = [0., .57, 0., -.62][choice]
	var width: float = [0., .162, .075, .235][choice]
	ring(edge * 1.027, Vector3.UP * rr, Vector3.BACK * rr, .913, tint, 20)
	if choice == 1:
		ring(edge * 1.04, Vector3.UP * rr * .89, Vector3.BACK * rr * .89, 0., ALLOY, 20)
	elif choice == 3:
		ring(edge * 1.041, Vector3.UP * rr * 1.15, Vector3.BACK * rr * 1.15, .951, tint, 20)
	for i in blades:
		var a := TAU * i / blades
		var shaft := Vector3(0., cos(a), sin(a)) * rr
		var fin := Vector3(0., cos(a + twist), sin(a + twist)) * rr
		var crossbeam := Vector3.RIGHT.cross(shaft) * width
		var outer := edge * 1.072 + fin * .952
		var inner := edge * 1.111 + shaft * .239
		var dark := INK if choice == 1 else GUNMETAL
		quad(inner, inner + crossbeam, outer + crossbeam * .41, outer, Vector3.RIGHT, dark)
		quad(inner - crossbeam, inner, outer, outer - crossbeam * .66, Vector3.RIGHT, tint)
	ring(edge * 1.144, Vector3.UP * rr * .347, Vector3.BACK * rr * .347, 0., GUNMETAL, 12)
	ring(edge * 1.16, Vector3.UP * rr * .193, Vector3.BACK * rr * .193, 0., tint, 8)


func _roller(r: float) -> ArrayMesh:
	# A quarried stone with a wood axle and pale chisel facets.
	var face := Vector3.RIGHT * r * .391
	var rock := Color("#b9a491")
	ring(face, Vector3.UP * r * .902, Vector3.BACK * r * .902, 0., rock, 12)
	ring(-face, Vector3.UP * r, Vector3.FORWARD * r, 0., Color("#79635e"), 12)
	for i in 12:
		var a := TAU * i / 12.
		var b := a + TAU / 12.
		var u := Vector3(0., cos(a), sin(a)) * r
		var v := Vector3(0., cos(b), sin(b)) * r
		var c := Color("#957c6b") if i % 3 else Color("#7c665a")
		quad(u - face, v - face, v + face * .69, u + face * .69, u, c)
		quad(u + face * .69, v + face * .69, v * .901 + face, u * .901 + face,
			Vector3.RIGHT, Color("#d3bfab") if i % 2 else rock)
	ring(face * 1.03, Vector3.UP * r * .57, Vector3.BACK * r * .57, .87, Color("#967d6b"), 9)
	ring(face * 1.05, Vector3.UP * r * .34, Vector3.BACK * r * .34, 0., Color("#6e4631"), 8)
	oval(face * 1.06, Vector3(.141,.235,.235) * r, Color("#d39248"), 8, 4)
	return build()
