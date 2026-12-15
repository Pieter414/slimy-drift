extends RefCounted
## Static parts of the optional routes. Keep the thin shortcuts unguarded.

const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const Road := preload("res://client/driving/road_features.gd")
const Path := preload("res://client/world/circuit_path.gd")
const INK := Color("#242042")
const MINT := Color("#55ffe1")
const BRASS := Color("#ffbf40")
const IVORY := Color("#fff8da")
const HOT := Color("#ff3468")

var _steel := Geometry.new()
var _neon := Geometry.new()


func build(scene: Scenery, color: Color) -> void:
	var path := scene.path
	for cut: Dictionary in path.shortcuts:
		_shortcut(path.at(int(cut.from)), path.at(int(cut.to)), path.two_way)
	for pair: Array in path.crossings:
		var a := path.at(int(pair[0]))
		var b := path.at(int(pair[1]))
		if is_equal_approx(a.y, b.y):
			_crossroad((a + b) * .5)
	_steel.attach(scene.root, "NarrowBridges", false)
	_neon.attach(scene.root, "RouteLights", false, true)
	_windsocks(scene, color)


func _shortcut(a: Vector3, b: Vector3, two_way: bool) -> void:
	var dir := a.direction_to(b)
	var right := dir.cross(Vector3.UP)
	var half := Road.SHORTCUT_WIDTH
	var length := a.distance_to(b)
	var mid := (a + b) * .5
	var basis := Basis(right, Vector3.UP, -dir)
	_steel.box(mid + Vector3.DOWN * .37, Vector3(2. * half, .81, length), Color("#117d80"), basis)
	_neon.panel(mid + Vector3.UP * .048, right * (half - .33), dir * length * .5, Color("#176073"))
	for side: int in [-1, 1]:
		var edge := mid + right * (half - .18) * side
		_neon.panel(edge + Vector3.UP * .055, right * .18, dir * length * .5, MINT)
		_steel.beam(a - Vector3.UP * .86 + right * side, b - Vector3.UP * .86 + right * side, .38, .3, INK)
	var repeats := maxi(4, floori(length / 6.))
	for i in repeats:
		var p := a.lerp(b, (i + .5) / repeats) + Vector3.UP * .065
		var peak := p + dir * (-.94 if two_way and i % 2 else .94)
		for side: int in [-1, 1]:
			var end := p + right * side * 1.04
			var tint := MINT if i % 3 else IVORY
			_neon.beam(end, peak, .38, .026, tint)


func _crossroad(center: Vector3) -> void:
	# A single raised marking covers both copies of the crossing surface.
	# The octagonal edge is flush enough for the tyres to stay grounded.
	_steel.column(center + Vector3.DOWN * .12, .17, 10., 10., INK, 12)
	_neon.column(center + Vector3.UP * .06, .01, 8.8, 8.8, BRASS, 12)
	_neon.column(center + Vector3.UP * .08, .01, 8.3, 8.3, Color("#621c64"), 12)
	for side: int in [-1, 1]:
		var tip := Vector3(4.1, 0, side * 4.1)
		var base := center + Vector3.UP * .11
		_neon.beam(base - tip, base + tip, 1.12, .025, HOT)
		_neon.beam(base - tip + Vector3.UP * .024, base + tip + Vector3.UP * .024, .56, .025, IVORY)


func _windsocks(scene: Scenery, color: Color) -> void:
	var flag := Geometry.new()
	flag.box(Vector3.UP * 1.6, Vector3(.12, 5.9, .12), INK)
	flag.box(Vector3.UP * 4.45, Vector3(.24, .24, .24), IVORY)
	for j in 3:
		var a := Vector3(.7 * j, 4.2 - j * .07, sin(j * 1.3) * .15)
		var b := Vector3(.7 * (j + 1), 4.13 - j * .07, sin((j + 1) * 1.3) * .15)
		var c := b + Vector3.DOWN * (1. - .29 * j)
		var d := a + Vector3.DOWN * (1.29 - .29 * j)
		var band := color if j != 1 else IVORY
		flag.sheet(a, b, c, band)
		flag.sheet(c, d, a, band)
	scene.model(&"RacePennants", flag, true)
	var path := scene.path
	for i in range(3, path.count, 9):
		if path.is_gap(i, 8) or path.near_crossing(i, 6) or absf(path.bend(i)) > .32:
			continue
		var sign_x := 1 if i % 2 else -1
		var edge := path.at(i, sign_x * (path.half_width + Path.SHOULDER + .08))
		if path.near_cut(edge, 5.):
			continue
		var out := sign_x * path.right[i]
		scene.place(&"RacePennants", edge, .94, atan2(-out.z, out.x))
	scene.thin_on_low([&"RacePennants"])
