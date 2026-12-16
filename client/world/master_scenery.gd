extends RefCounted
## Shared placement helpers for the mountain, city, ocean and indoor courses.

const Scene := preload("res://client/world/scenery.gd")
const G := preload("res://client/world/geometry.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Terrain := preload("res://client/world/terrain.gd")
const Motion := preload("res://client/world/course_motion.gd")
const INK := Color("#272146")
const MILK := Color("#fff6dd")
const CITRUS := Color("#ffcd38")
const RED := Color("#f63a4f")
const MINT := Color("#48ecc3")

var scene: Scene
var path: Path
var rng: RandomNumberGenerator
var _plots := PackedVector3Array()


func _init(source: Scene) -> void:
	scene = source
	path = scene.path
	rng = scene.random


## Keep the entire footprint away from a different leg, even if it lies
## a hundred metres above this one. This also protects shortcuts.
func claim(p: Vector3, radius: float) -> bool:
	if not path.fits(p, radius):
		return false
	if absf(p.x) < 14. + radius and p.z > -61. - radius and p.z < 63. + radius:
		return false # drone and player sight lines down the opening straight
	for other in _plots:
		var r := radius + other.y
		if (p.x - other.x)**2 + (p.z - other.z)**2 < r*r:
			return false
	_plots.append(Vector3(p.x, radius, p.z))
	return true


func feature(shape: G, title: String, location: Vector3, lit := true) -> MeshInstance3D:
	var part := shape.attach(scene.root, title, lit, not lit)
	part.position = location
	return part


func moving(
	shape: G, title: String, location: Vector3, kind: int, period: int,
	axis: Vector3, phase := 0., lit := true
) -> MeshInstance3D:
	var part := feature(shape, title, location, lit)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Motion.mark(part, kind, period, axis, phase)
	return part


## Simple low-poly tree with a tapered leaning trunk and irregular canopy.
func canopy(light: Color, shadow: Color, conifer := false) -> G:
	var tree := G.new()
	tree.column(Vector3.DOWN * 1.3, 5.9, .46, .27, Color("#8d5446"), 6, Vector3(.39, 0, 0))
	if conifer:
		tree.column(Vector3(.18, 2.6, 0), 4.8, 2.33, .05, shadow, 7)
		tree.column(Vector3(.18, 4.7, 0), 4.6, 1.75, 0., light, 7)
	else:
		tree.oval(Vector3(-.37, 4.5, -.2), Vector3(2.53, 2.14, 2.44), shadow, 6, 3)
		tree.oval(Vector3(1.2, 5.6, .33), Vector3(2.3, 2.23, 2.04), light, 7, 3)
	return tree


## A dark oval pupil with a pinpoint highlight. The face looks toward +Z.
static func eyes(shape: G, p: Vector3, spacing: float, size: float) -> void:
	for side: int in [-1, 1]:
		var eye := p + Vector3.RIGHT * side * spacing
		shape.oval(eye, Vector3(.66, 1., .51) * size, INK, 7, 4)
		shape.oval(eye + Vector3(-.13, .42, .41) * size, Vector3.ONE * size * .21, MILK, 5, 3)


static func donut(shape: G, p: Vector3, radius: float, thickness: float, tone: Color,
		sides := 14, face := Basis.IDENTITY) -> void:
	var line := PackedVector3Array()
	for i in range(sides + 1):
		var angle := TAU * i / sides
		line.append(p + face * Vector3(cos(angle), sin(angle), 0.) * radius)
	shape.tube(line, thickness, tone, 6)


## Distant jagged skyline. Foreground landmarks use the same scale on both grids.
func ridge(shadow: Color, middle: Color, peak: Color, tall := 1.) -> void:
	var skyline := G.new()
	for i in 36:
		var yaw := TAU * (i + rng.randf_range(-.18, .18)) / 36.
		var p := Vector3.RIGHT.rotated(Vector3.UP, yaw) * rng.randf_range(411., 536.)
		var r := rng.randf_range(67., 104.)
		var h := rng.randf_range(118., 312.) * tall
		p.y = -31.
		var lean := Vector3(14. * cos(yaw), 0., 14. * sin(yaw))
		skyline.band(p, h * .62, r, r * .51, shadow, 7, lean)
		p += Vector3.UP * h * .62 + lean
		skyline.band(p, h * .23, r * .51, r * .21, middle, 7, lean * .24)
		skyline.column(p + Vector3.UP * h * .23 + lean * .24, h * .15, r * .21, 0., peak, 7)
	skyline.attach(scene.root, "OuterRange", false)


## Roadside marker with unique pennant shape per country, clear of junctions.
func flags(colors: Array[Color], key := "Pennants") -> void:
	var marker := G.new()
	marker.beam(Vector3.LEFT * 1.5 + Vector3.DOWN * .3, Vector3.DOWN * .75, .22, .24, INK)
	marker.column(Vector3.DOWN * 1.3, 6.16, .12, .09, INK, 6)
	for i in colors.size():
		var y := 4.85 - (i + .5) * 1.36 / colors.size()
		marker.box(Vector3(1.09, y, .04), Vector3(2.19, 1.4 / colors.size(), .11), colors[i])
	scene.model(key, marker)
	for i in range(10, path.count, 12):
		if path.is_gap(i, 4) or path.near_crossing(i, 9) or (path.tunnels.size() and path.tunnels[i]):
			continue
		var side := -1 if (i % 24) < 12 else 1
		var p := path.at(i, (path.half_width + 3.2) * side, -.35)
		if path.near_cut(p, 5.1):
			continue
		# Put the cloth on the side away from the road.
		var axis := path.right[i] * side
		scene.place(key, p, 1., atan2(-axis.z, axis.x))
	scene.thin_on_low([StringName(key)])
