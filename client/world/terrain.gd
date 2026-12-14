extends RefCounted
## Each bank ends at the lip. The rock drops away on its sides and ends,
## leaving space to fall before reaching the surrounding valley.

const Path := preload("res://client/world/circuit_path.gd")
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const WATER_Y := -8.0
const STRATA := {
	"tide": ["68994a", "efb476", "ce896f", "b57368", "d49075", "925561"],
	"mesa": ["d3964e", "bc513b", "fb994f", "be593e", "a23b30", "843532"],
	"grove": ["2b6957", "594865", "756385", "483e65", "514873", "382e57"],
}

var bank := PackedVector3Array()
var outer := PackedVector3Array()
var _points := PackedVector3Array()
var _plane := PackedVector2Array()
var _sides := PackedByteArray()
var _path: Path


func build(scene: Scenery) -> void:
	_path = scene.path
	_cliffs(scene)
	var rng := scene.random
	for i in _path.count:
		for side: int in [-1, 1]:
			# Keep points just inside the verge, slightly staggered so long
			# straights do not give the triangulator collinear input rows.
			var offset := _path.half_width + 1.9 + sin(i * 2.1) * .08
			var edge := _path.at(i, offset * side, -10.5)
			if _path.is_gap(i) or i in _path.landings:
				# Use the valley floor below the far bank, not the raised ramp lip.
				edge.y = _path.points[i + 1 if i in _path.ramps else i].y - 17.
			if _path.id == "tide":
				edge.y = WATER_Y - 2
			_add(edge, side > 0)
	var edge_count := _points.size()
	for i in range(0, _path.count, 3):
		for side in [-1, 1]:
			var distance := _path.half_width + rng.randf_range(9.4, 13.8)
			var p := _path.at(i, side * distance)
			# At a tight switchback the next leg can be closer than the
			# source point. Never seed terrain or props inside another leg.
			var nearest := _path.nearest(p)
			if _path.clearance(p, nearest) < 9.3:
				continue
			p.y = _elevation(p, nearest)
			_add(p, (p - _path.points[nearest]).dot(_path.right[nearest]) > 0)
			if _path.id != "tide" or p.y > WATER_Y + .5:
				bank.append(p)
	for z in range(-290, 291, 13):
		for x in range(-290, 291, 13):
			var p := _path.center + Vector3(x + rng.randf_range(-5, 5), 0, z + rng.randf_range(-5, 5))
			var i := _path.nearest(p)
			if _path.clearance(p, i) < 15.5:
				continue
			p.y = _elevation(p, i)
			_add(p, (p - _path.points[i]).dot(_path.right[i]) > 0)
			if (_path.id != "tide" or p.y > WATER_Y + .5) and _path.clearance(p, i) < 125:
				outer.append(p)
	_land(scene, edge_count)
	_horizon(scene)


func _cliffs(scene: Scenery) -> void:
	var rock := Geometry.new()
	var tones: Array = STRATA[_path.id]
	for i in _path.count:
		if _path.is_gap(i):
			continue
		if _path.is_pier(i):
			_pier(rock, i)
			continue
		if _path.is_gap(i - 1) or _path.is_pier(i - 1):
			_end_wall(rock, i, 1, tones)
		if _path.is_gap(i + 1) or _path.is_pier(i + 1):
			_end_wall(rock, i + 1, -1, tones)
		for side: int in [-1, 1]:
			var edge := (_path.half_width + Path.SHOULDER) * side
			var a := _path.at(i, edge)
			var b := _path.at(i + 1, edge)
			var shade := (sin(i * 9.3) + 1.) * .044
			for band in tones.size():
				var c := _step(i, edge, band)
				var d := _step(i + 1, edge, band)
				var tone := Color(tones[band]).darkened(shade)
				if side > 0:
					rock.quad(a, b, d, c, tone)
				else:
					rock.quad(b, a, c, d, tone)
				a = c
				b = d
	rock.attach(scene.root, "Cliffs", false)


func _pier(deck: Geometry, i: int) -> void:
	var w := _path.half_width + Path.SHOULDER
	deck.quad(
		_path.at(i, -w, -.6), _path.at(i, w, -.6),
		_path.at(i + 1, w, -.6), _path.at(i + 1, -w, -.6), Color("#673648")
	)
	for side: int in [-1, 1]:
		var edge := w * side
		deck.beam(_path.at(i, edge, -.33), _path.at(i + 1, edge, -.33), .29, .64, Color("#854240"))
		if i % 4 == 0:
			var p := _path.at(i, edge - side * .8)
			deck.column(Vector3(p.x, WATER_Y - 2, p.z), p.y - WATER_Y + 1.67, .84, .54, Color("#8d4940"), 7)
			for step: int in [-1, 1]:
				if _path.is_pier(i + step):
					var end := _path.at(i + step, edge - side * .8, -.55)
					deck.beam(p + Vector3.DOWN * 4., end, .42, .55, Color("#ae6146"))


## Close each exposed end with the same stepped profile as the cliff sides.
func _end_wall(rock: Geometry, i: int, side: int, tones: Array) -> void:
	var edge := (_path.half_width + Path.SHOULDER) * side
	var a := _path.at(i, -edge)
	var b := _path.at(i, edge)
	for band in tones.size():
		var c := _step(i, -edge, band)
		var d := _step(i, edge, band)
		rock.quad(c, a, b, d, Color(tones[band]).darkened(.08))
		a = c
		b = d


func _step(i: int, edge: float, band: int) -> Vector3:
	var seam := sin(posmod(i, _path.count) * .38) * .64
	var depth: float = [.56, 3.9 + seam, 5.3 + seam, 12 + 2 * seam, 22 + 3 * seam, 38.0][band]
	var inset: float = [.09, .35, .22, 1.65 + seam, .92 - seam, .1][band]
	if i in _path.ramps or i in _path.landings:
		# Keep the cut face wider than the canyon floor at every depth.
		inset = minf(inset, .32)
	var point := _path.at(i, edge - signf(edge) * inset, -depth)
	if band == 5:
		point.y = -32
	return point


func _add(p: Vector3, right_bank: bool) -> void:
	_points.append(p)
	_plane.append(Vector2(p.x, p.z))
	_sides.append(1 if right_bank else 0)


func _elevation(p: Vector3, i: int) -> float:
	var d := _path.clearance(p, i)
	var relief := sin(p.x * .11 + p.z * .07) * .45 + cos(p.z * .132 - p.x * .032) * .55
	var road := _path.points[i].y
	match _path.id:
		"tide":
			if _path.is_pier(i) or _path.is_gap(i, 4):
				return WATER_Y - 3
			var coast := minf(road - 3., -.85) + relief * 2.
			return lerpf(coast, WATER_Y - 3, smoothstep(12, 27, d - relief * 5))
		"mesa":
			return road - 4.8 + minf(8, d * .23) * (relief + .23)
		_:
			return road + clampf((d - 9) * .47, .65, 25) * (.35 + relief) - 4.5


## The gaps expose the valley between the banks. Connect the matching
## verge points at the bottom and scatter small rocks by the walls.
func _canyon_floor(land: Geometry, lip: int, bank_index: int) -> void:
	var tint := Color(STRATA[_path.id][4])
	for j in range(lip, bank_index):
		var a := 2 * j
		land.tri(_points[a], _points[a + 2], _points[a + 3], tint.darkened(.09 * absf(sin(j))))
		land.tri(_points[a + 3], _points[a + 1], _points[a], tint.lightened(.04 * absf(cos(j))))
		for side in 2:
			var p := _points[a + side].lerp(_points[a + side + 2], .5)
			var radius := .5 + .6 * absf(cos(j + side * 1.32))
			land.column(p + Vector3.DOWN * .12, radius * .75, radius, radius * .46, tint.lightened(.15), 5)


func _land(scene: Scenery, edge_count: int) -> void:
	var faces := Geometry2D.triangulate_delaunay(_plane)
	var land := Geometry.new()
	if _path.id != "tide":
		for k in _path.landings.size():
			_canyon_floor(land, _path.ramps[k], _path.landings[k])
	for i in range(0, faces.size(), 3):
		if maxi(faces[i], maxi(faces[i + 1], faces[i + 2])) < edge_count:
			continue
		# Delaunay spans the whole course. Never connect opposite banks
		# across the road, even when the neighboring heights differ.
		var side := _sides[faces[i]]
		if _sides[faces[i + 1]] != side or _sides[faces[i + 2]] != side:
			continue
		var a := _points[faces[i]]
		var b := _points[faces[i + 1]]
		var c := _points[faces[i + 2]]
		var height := (a.y + b.y + c.y) / 3.0
		var tint: Color
		match _path.id:
			"tide":
				if height < WATER_Y - .5:
					continue
				tint = Color("#e6ac78") if height < -3.4 else Color("#80be5a")
			"mesa":
				tint = Color("#df9355") if height < 8 else Color("#e49c60")
			_:
				tint = Color("#30736a") if height < 16 else Color("#4f867e")
		tint = tint.darkened(scene.random.randf_range(0, .115))
		if (c - a).cross(b - a).y > 0:
			land.tri(a, b, c, tint)
		else:
			land.tri(a, c, b, tint)
	land.attach(scene.root, "Terrain", false)


func _horizon(scene: Scenery) -> void:
	var peaks := Geometry.new()
	var rng := scene.random
	var distance := 290.0
	for point in _path.points:
		distance = maxf(distance, point.distance_to(_path.center) + 115.0)
	for i in 35:
		var angle := TAU * i / 35
		var origin := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(distance, distance + 80)
		origin += _path.center + Vector3.DOWN * 20
		var radius := rng.randf_range(41, 78)
		var height := rng.randf_range(65, 137)
		var lean := Vector3(rng.randf_range(-18, 18), 0, rng.randf_range(-18, 18))
		match _path.id:
			"tide":
				if i % 5 < 2:
					continue
				peaks.column(origin, height * .41, radius, radius * .31, Color("#766ba4"), 7, lean)
				var cap := origin + lean + Vector3.UP * height * .41
				peaks.column(cap, 8, radius * .32, radius * .09, Color("#538f8e"), 7)
			"mesa":
				peaks.column(origin, height * .56, radius, radius * .66, Color("#c06055"), 7, lean)
				var cap := origin + lean + Vector3.UP * height * .56
				peaks.column(cap, 11, radius * .68, radius * .64, Color("#e8804d"), 7)
			_:
				peaks.column(origin, height * .76, radius, radius * .24, Color("#3c477f"), 7, lean)
				var cap := origin + lean + Vector3.UP * height * .76
				peaks.column(cap, height * .24, radius * .24, 0, Color("#cddffc"), 7, lean * .2)
	peaks.attach(scene.root, "DistantRidges", false)
