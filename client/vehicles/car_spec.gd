extends RefCounted
## Cross sections are (distance along Z, half-width, deck Y) in metres.
## Z runs from nose to tail. The roof, wheel openings and trim follow these lines.

var id: String
var sections: Array[Vector3]
var wheel_z: Vector2  # Front and rear axle
var radius: float
var track: float  # Half track
var floor_y := 0.17
var cabin: Vector4  # Foot of windscreen, leading and trailing roof, rear glass bottom
var roof_y: float
var roof_width: float
var mount: Vector3
var nose: float
var tail: float
var jelly: Color
var jelly_base: Color


func _init(model_id: String) -> void:
	id = model_id
	match id:
		"sprint":
			# Upright hot hatch with almost no rear overhang.
			sections = [
				Vector3(-1.94, 0.70, 0.76),
				Vector3(-1.75, 0.85, 0.86),
				Vector3(-1.18, 0.89, 0.94),
				Vector3(-0.66, 0.87, 0.97),
				Vector3(0.68, 0.87, 1.01),
				Vector3(1.28, 0.90, 1.03),
				Vector3(1.74, 0.85, 1.01),
				Vector3(1.9, 0.78, 0.96),
			]
			wheel_z = Vector2(-1.22, 1.22)
			radius = 0.34
			track = 0.792
			cabin = Vector4(-1.02, -0.43, 1.26, 1.78)
			roof_y = 1.57
			roof_width = 0.672
			jelly = Color("#ffae49")
			jelly_base = Color("#f36241")
		"tofu":
			# Low, angular wedge with a long, flat rear hatch.
			sections = [
				Vector3(-2.10, 0.77, 0.69),
				Vector3(-1.86, 0.84, 0.78),
				Vector3(-1.22, 0.877, 0.859),
				Vector3(-0.8, 0.85, 0.9),
				Vector3(0.7, 0.85, 0.921),
				Vector3(1.21, 0.887, 0.95),
				Vector3(1.93, 0.85, 0.933),
				Vector3(2.08, 0.78, 0.85),
			]
			wheel_z = Vector2(-1.26, 1.24)
			radius = 0.32
			track = 0.792
			cabin = Vector4(-0.95, -0.26, 0.65, 1.77)
			roof_y = 1.379
			roof_width = 0.62
			jelly = Color("#ff8ab1")
			jelly_base = Color("#e64389")
		"comet":
			# Two-seat open roadster.
			sections = [
				Vector3(-1.92, 0.56, 0.635),
				Vector3(-1.75, 0.769, 0.71),
				Vector3(-1.48, 0.856, 0.781),
				Vector3(-1.14, 0.875, 0.812),
				Vector3(-0.65, 0.81, 0.813),
				Vector3(0.53, 0.811, 0.797),
				Vector3(1.19, 0.893, 0.85),
				Vector3(1.72, 0.793, 0.811),
				Vector3(1.89, 0.651, 0.73),
			]
			wheel_z = Vector2(-1.15, 1.16)
			radius = 0.307
			track = 0.78
			cabin = Vector4(-0.697, -0.298, 0.7, 0.97)
			roof_y = 1.245
			roof_width = 0.61
			jelly = Color("#59f4e3")
			jelly_base = Color("#22a2dd")
		"bison":
			# Short-bed pickup. More arch clearance and taller sidewalls.
			sections = [
				Vector3(-2.25, 0.826, 1.047),
				Vector3(-2.08, 0.96, 1.14),
				Vector3(-1.42, 0.98, 1.16),
				Vector3(-0.8, 0.944, 1.154),
				Vector3(0.68, 0.944, 1.154),
				Vector3(1.425, 0.98, 1.16),
				Vector3(2.18, 0.936, 1.15),
				Vector3(2.258, 0.892, 1.058),
			]
			wheel_z = Vector2(-1.37, 1.38)
			radius = 0.407
			track = 0.894
			floor_y = 0.272
			cabin = Vector4(-1.06, -0.664, 0.427, 0.61)
			roof_y = 1.797
			roof_width = 0.748
			jelly = Color("#ffe35d")
			jelly_base = Color("#ff922c")
		"rocket":
			# Rounded rear-engine coupe with a continuous falling roofline.
			sections = [
				Vector3(-2.125, 0.56, 0.589),
				Vector3(-2.017, 0.778, 0.696),
				Vector3(-1.791, 0.868, 0.774),
				Vector3(-1.19, 0.913, 0.865),
				Vector3(-0.52, 0.862, 0.892),
				Vector3(0.55, 0.865, 0.889),
				Vector3(1.195, 0.973, 0.957),
				Vector3(1.65, 0.942, 0.87),
				Vector3(1.95, 0.807, 0.749),
				Vector3(2.09, 0.625, 0.67),
			]
			wheel_z = Vector2(-1.22, 1.16)
			radius = 0.343
			track = 0.83
			cabin = Vector4(-0.98, -0.303, 0.383, 1.555)
			roof_y = 1.394
			roof_width = 0.615
			jelly = Color("#bb99ff")
			jelly_base = Color("#7e56ed")
		_:
			id = "grt"
			sections = [
				Vector3(-2.157, 0.752, 0.768),
				Vector3(-1.922, 0.913, 0.843),
				Vector3(-1.318, 0.955, 0.929),
				Vector3(-0.843, 0.891, 0.964),
				Vector3(0.548, 0.892, 0.964),
				Vector3(1.211, 0.97, 1.022),
				Vector3(1.878, 0.92, 0.997),
				Vector3(2.14, 0.808, 0.90),
			]
			wheel_z = Vector2(-1.312, 1.273)
			radius = 0.357
			track = 0.862
			cabin = Vector4(-1.033, -0.339, 0.542, 1.511)
			roof_y = 1.42
			roof_width = 0.636
			jelly = Color("#9afc56")
			jelly_base = Color("#22de9a")
	nose = sections[0].x
	tail = sections[-1].x
	mount = Vector3(0.0, roof_y + 0.015, (cabin.y + cabin.z) * 0.5)
	if id == "comet":
		mount = Vector3(0.0, 0.991, 0.329)


func at(z: float) -> Vector3:
	for i in range(1, sections.size()):
		var a := sections[i - 1]
		var b := sections[i]
		if z <= b.x:
			return a.lerp(b, clampf((z - a.x) / (b.x - a.x), 0, 1))
	return sections[-1]


func wheel(index: int) -> Vector3:
	var side := -1.0 if index % 2 == 0 else 1.0
	var z := wheel_z.x if index < 2 else wheel_z.y
	return Vector3(side * track, radius, z)
