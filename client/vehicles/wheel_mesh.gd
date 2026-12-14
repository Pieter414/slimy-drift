extends "res://client/vehicles/mesh_builder.gd"
## Wheel axis +X, outboard face on the right. Build once, instance four times.

const Spec := preload("res://client/vehicles/car_spec.gd")
const ALLOY := Color(0.81, 0.89, 0.94, 6.0)
const GUNMETAL := Color(0.34, 0.4, 0.5, 6.0)
const RUBBER := Color("#202433")
const INK := Color("#101528")


func make(d: Spec) -> ArrayMesh:
	var r := d.radius
	var truck := d.id == "bison"
	var rim := 0.54 if truck else 0.673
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
	var rim_color := Color(1, 0.7, 0.285, 6) if d.id == "tofu" else ALLOY
	ring(-edge, Vector3.UP * r, Vector3.FORWARD * r, 0, INK, segments)
	ring(edge, Vector3.UP * rr, Vector3.BACK * rr, 0, INK, segments)
	ring(edge * 1.018, Vector3.UP * rr, Vector3.BACK * rr, 0.871, rim_color, segments)
	ring(edge * 1.021, Vector3.UP * rr, Vector3.BACK * rr, 0.969, GUNMETAL, segments)
	var spokes := 5
	if d.id in ["bison", "sprint"]:
		spokes = 6
	if d.id == "tofu":
		spokes = 8
	for i in spokes:
		var phi := TAU * i / spokes
		var twist := 0.28 if d.id in ["rocket", "sprint"] else 0.0
		var start := Vector3(0, cos(phi), sin(phi)) * rr
		var end := Vector3(0, cos(phi + twist), sin(phi + twist)) * rr
		var w := Vector3.RIGHT.cross(start)
		var color := GUNMETAL if d.id in ["grt", "rocket", "bison"] else rim_color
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
