extends "res://client/vehicles/mesh_builder.gd"
## Wheel axis +X, outboard face on the right. Build once, instance four times.

const Spec := preload("res://client/vehicles/car_spec.gd")
const ALLOY := Color(0.81, 0.89, 0.94, 6.0)
const GUNMETAL := Color(0.34, 0.4, 0.5, 6.0)
const RUBBER := Color("#202433")
const INK := Color("#101528")
const BRONZE := Color(1, .69, .26, 6)
const ENAMEL := Color("#fff2d8")
const PAINT := Color(1, 1, 1, 2)


func make(d: Spec) -> ArrayMesh:
	var r := d.radius
	var truck := d.id in ["bison", "winch"]
	var rim := 0.54 if truck else 0.673
	if d.id in ["papaya", "zed", "sting"]:
		rim = .727
	elif d.id in ["pip", "skiff", "derby"]:
		rim = .59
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
	var rim_color := BRONZE if d.id in ["tofu", "zed"] else ALLOY
	ring(-edge, Vector3.UP * r, Vector3.FORWARD * r, 0, INK, segments)
	ring(edge, Vector3.UP * rr, Vector3.BACK * rr, 0, INK, segments)
	if d.id in ["pip", "skiff"]:
		ring(edge * 1.05, Vector3.UP * r * .844, Vector3.BACK * r * .844, .77, ENAMEL, segments)
	if d.id in ["derby", "sting", "papaya"]:
		rim_color = PAINT if d.id != "derby" else Color("#40ffcf")
		ring(edge * 1.04, Vector3.UP * r * .843, Vector3.BACK * r * .843, .953, rim_color, segments)
		rim_color = GUNMETAL
	ring(edge * 1.018, Vector3.UP * rr, Vector3.BACK * rr, 0.871, rim_color, segments)
	ring(edge * 1.021, Vector3.UP * rr, Vector3.BACK * rr, 0.969, GUNMETAL, segments)
	if d.id in ["pip", "derby", "winch"]:
		_steel(d.id, edge, rr)
		return build()
	var spokes := 5
	if d.id in ["bison", "sprint"]:
		spokes = 6
	if d.id in ["tofu", "papaya"]:
		spokes = 8
	if d.id == "zed":
		spokes = 7
	if d.id == "sting":
		spokes = 10
	if d.id == "skiff":
		spokes = 3
	for i in spokes:
		var phi := TAU * i / spokes
		var twist := 0.28 if d.id in ["rocket", "sprint", "papaya", "skiff"] else 0.0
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
	var color := GUNMETAL if id == "derby" else ALLOY
	var count := 6 if id == "winch" else 8
	ring(edge * 1.04, Vector3.UP * rr * .91, Vector3.BACK * rr * .91, 0, color, 16)
	for i in count:
		var angle := TAU * i / count
		var r := Vector3(0, cos(angle), sin(angle)) * rr
		var hole := edge * 1.057 + r * .706
		ring(hole, Vector3.UP * rr * .158, Vector3.BACK * rr * .158, 0, INK, 8)
	if id == "pip":
		oval(edge * 1.082, Vector3(rr * .217, rr * .544, rr * .544), ALLOY, 10, 5)
	else:
		var center := Color("#ff9837") if id == "winch" else Color("#40ffcf")
		ring(edge * 1.089, Vector3.UP * rr * .359, Vector3.BACK * rr * .359, 0, INK)
		ring(edge * 1.11, Vector3.UP * rr * .244, Vector3.BACK * rr * .244, 0, center, 8)
