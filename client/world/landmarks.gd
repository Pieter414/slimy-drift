extends RefCounted
## Skyline silhouettes shared by the cities. Coordinates are in metres,
## with the local origin at the foot of each structure.
const Geometry := preload("res://client/world/geometry.gd")


## Four latticed legs follow a profile of (elevation, radius, leg width).
static func truss(shape: Geometry, profile: Array[Vector3], colors: Array[Color]) -> void:
	for i in range(1, profile.size()):
		var a := profile[i - 1]
		var b := profile[i]
		var color := colors[(i - 1) % colors.size()]
		for side in 4:
			var outward := Vector3.RIGHT.rotated(Vector3.UP, side * PI * .5)
			var right := outward.cross(Vector3.UP)
			var lo := Vector3.UP * a.x + outward * a.y
			var hi := Vector3.UP * b.x + outward * b.y
			var web := b.z * .78
			shape.beam(lo - right * a.y, hi - right * b.y, a.z, a.z, color)
			shape.beam(hi - right * b.y, hi + right * b.y, web, web, color)
			for sign_value: int in [-1, 1]:
				shape.beam(lo - right * a.y * sign_value, hi + right * b.y * sign_value, web * .64, web * .64, color)


static func ferris_wheel(color: Color, bulb: Color) -> Geometry:
	var wheel := Geometry.new()
	for side: int in [-1, 1]:
		wheel.beam(Vector3(0, 26, -1), Vector3(12 * side, 0, -1), 1.25, 1.25, color.darkened(.35))
	wheel.box(Vector3(0, 26, 0), Vector3(3.5, 3.5, 2.25), bulb)
	for i in 28:
		var a := Vector3(0, 26, 0)
		var b := a + Vector3.UP.rotated(Vector3.BACK, TAU * i / 28.) * 22.
		var c := a + Vector3.UP.rotated(Vector3.BACK, TAU * (i + 1.) / 28.) * 22.
		wheel.beam(a, b, .23, .23, color)
		wheel.beam(b, c, .57, .57, bulb)
		wheel.box(b + Vector3.DOWN * .6, Vector3(2.36, 2.29, 2.42), color)
		wheel.box(b + Vector3.BACK * .09, Vector3(2.4, .78, 2.44), bulb)
	return wheel
