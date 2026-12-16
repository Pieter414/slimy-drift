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
	"neon": ["354179", "202859", "3d4781", "242653", "1b2453", "131c3a"],
	"sakura": ["80b04c", "9c7458", "84626b", "735565", "6d596a", "554662"],
	"paris": ["c1a289", "ac867b", "deae83", "b58168", "a67563", "885e58"],
	"fuji": ["ebfcff", "addef4", "689bc9", "5277a9", "5a749e", "3a5785"],
	"bali": ["89bc47", "977559", "725961", "574956", "614c50", "473047"],
	"monaco": ["a5b6ca", "99858b", "dcc4ac", "a38575", "8a756d", "785861"],
	"amalfi": ["d9bd94", "dfa680", "f1bc89", "ad7a69", "b97860", "8e6054"],
	"aurora": ["dfffff", "94c3e9", "547bb4", "355591", "484897", "2b3275"],
	"caldera": ["442038", "863245", "4f3056", "633053", "3c234a", "271c38"],
	"swiss": ["6db65b", "a7958a", "727e98", "7d849a", "53597b", "494c67"],
	"jakarta": ["96a2c2", "616484", "fd9a62", "985272", "83567a", "3f305e"],
	"dragon": ["cc4a34", "843237", "ed953c", "9d5138", "803841", "552640"],
	"kitchen": ["ed425c", "df8744", "f6dd9f", "a84c37", "a13748", "813541"],
	"port": ["ffa439", "295586", "fd6646", "395889", "284372", "213d65"],
	"junction": ["ec3994", "2853a2", "27e8fb", "794689", "62288a", "331275"],
	"himalaya": ["ecf8ff", "c0ddff", "7e92ca", "676aa0", "4d547e", "414469"],
	"shibuya": ["ff4471", "35335a", "68f2ff", "503486", "452257", "221a43"],
	"bath": ["8ffaff", "c7ecfd", "fc7092", "548cd3", "3666ba", "464284"],
	"airport": ["ffce65", "524662", "ffeabe", "b4574a", "686885", "40364d"],
	"wall": ["dd8f47", "b97055", "c0987c", "835455", "994c44", "593246"],
	"build": ["ffcf39", "4e5379", "f88b23", "a18d8c", "806777", "3c365b"],
	"bedroom": ["ff7343", "523e90", "ffd64d", "f36168", "7b4b8e", "483468"],
	"orbit": ["9a5dfb", "191d4b", "56f1e4", "7f64cd", "3c348e", "292348"],
	"stone": ["eba046", "c7583d", "ffad50", "be5739", "d36d41", "703748"],
	"dino": ["8ac34b", "ae6f47", "9f4f45", "673f43", "556439", "37463c"],
	"puncak": ["93c343", "74a53e", "40874b", "386451", "527156", "294c51"],
	"banjir": ["82abc1", "485b89", "88deee", "615482", "5a6082", "242d5c"],
	"kelok": ["fbae45", "c27f57", "ffec99", "4f9563", "5d7946", "2b403e"],
	"pasar": ["ff5e79", "5c4257", "fff3a7", "8f4a62", "55334e", "322542"],
	"bromo": ["b08068", "793f51", "ee964c", "8c4752", "753c53", "612849"],
	"mudik": ["f7d574", "688b9d", "1f6db7", "f07435", "7697a5", "45627c"],
	"bolivia": ["8aaa4c", "887647", "c19761", "5d7b4a", "396b4c", "254549"],
	"venice": ["f8dfae", "914f54", "c57859", "947368", "9c4851", "683e51"],
	"antarctic": ["ffffff", "a8e7f6", "fff7f1", "699dc6", "4884b9", "314777"],
	"volcano": ["612448", "391838", "ff6522", "822a41", "5f2050", "2e1940"],
	"grocery": ["f75742", "466baa", "a9dcec", "438bb4", "dc5f36", "354680"],
	"stomach": ["ff8595", "ad3b5a", "fdb382", "a93565", "9d356b", "651f54"],
}
const FLOORS := {
	# tile width, grout width, primary, seam, secondary
	"jakarta": [25., 2.8, "625475", "483d61", "625475"],
	"junction": [25., .35, "261141", "ce328f", "261141"],
	"kitchen": [33., .11, "fff9dc", "ffdfae", "ef545f"],
	"shibuya": [39., 4.2, "211837", "382667", "2a2141"],
	"bath": [36., .64, "77bede", "ecf8ff", "a0e0eb"],
	"airport": [26., .21, "8282a2", "555878", "8383a1"],
	"build": [43., 3.1, "b2bccd", "6b748c", "adb8c3"],
	"bedroom": [50., .37, "ed9963", "ab5147", "ea8751"],
	"pasar": [18., .16, "76476b", "512859", "774864"],
	"mudik": [42., .5, "89c653", "e0c55d", "7dbf4c"],
	"grocery": [27., .44, "c3d9d6", "647895", "91acbb"],
}
const RAVINES := ["swiss", "himalaya", "wall", "stone", "dino", "puncak", "bolivia", "bromo"]
const BASINS := ["banjir", "venice", "antarctic", "volcano", "stomach"]

var bank := PackedVector3Array()
var outer := PackedVector3Array()
var _points := PackedVector3Array()
var _plane := PackedVector2Array()
var _sides := PackedByteArray()
var _path: Path


static func has_water(id: String) -> bool:
	return id in BASINS or id in ["tide", "neon", "paris", "bali", "monaco", "amalfi", "aurora", "caldera", "dragon", "port", "dino"]


func build(scene: Scenery) -> void:
	_path = scene.path
	_cliffs(scene)
	if _path.id == "orbit":
		# A tiny remote mesh keeps the common raycast contract without
		# introducing a visible ground plane below the floating station.
		var distant := Geometry.new()
		distant.panel(Vector3.DOWN * 1500., Vector3.RIGHT, Vector3.FORWARD, Color.BLACK)
		distant.attach(scene.root, "Terrain", false)
		return
	if _path.id in BASINS or _path.id == "kelok":
		# Keep the valley and the lower road at the Kelok flyover
		# completely open. Block scenery builds from the basin floor.
		var basin := Geometry.new()
		basin.panel(Vector3.DOWN * 28., Vector3.RIGHT * 900., Vector3.FORWARD * 900.,
			Color(STRATA[_path.id][4]))
		basin.attach(scene.root, "Terrain", false)
		return
	if _path.id in FLOORS:
		_floor(scene)
		return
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
			if _path.id == "tide" or _path.viaduct(i):
				edge.y = WATER_Y - 2
			_add(edge, side > 0)
	var edge_count := _points.size()
	if _path.id in RAVINES:
		for cut: Dictionary in _path.shortcuts:
			var a := _path.at(int(cut.from))
			var b := _path.at(int(cut.to))
			var across := a.direction_to(b).cross(Vector3.UP)
			var count := ceili(a.distance_to(b) / 6.)
			for step in range(1, count):
				for side: int in [-1, 1]:
					var p := a.lerp(b, float(step) / count) + across * side * 4.
					var nearest := _path.nearest(p)
					if _path.clearance(p, nearest) < 3.:
						continue
					p.y -= 17. + sin(step * .7)
					_add(p, (p - _path.points[nearest]).dot(_path.right[nearest]) > 0)
	for i in range(0, _path.count, 3):
		for side in [-1, 1]:
			var distance := _path.half_width + rng.randf_range(9.4, 13.8)
			var p := _path.at(i, side * distance)
			# At a tight switchback the next leg can be closer than the
			# source point. Never seed terrain or props inside another leg.
			var nearest := _path.nearest(p)
			if _path.clearance(p, nearest) < 9.3 or _path.near_cut(p, 10.5):
				continue
			p.y = _elevation(p, nearest)
			p = _add(p, (p - _path.points[nearest]).dot(_path.right[nearest]) > 0)
			if not has_water(_path.id) or p.y > WATER_Y + .5:
				bank.append(p)
	for z in range(-290, 291, 13):
		for x in range(-290, 291, 13):
			var p := _path.center + Vector3(x + rng.randf_range(-5, 5), 0, z + rng.randf_range(-5, 5))
			var i := _path.nearest(p)
			if _path.clearance(p, i) < 15.5 or _path.near_cut(p, 16.5):
				continue
			p.y = _elevation(p, i)
			p = _add(p, (p - _path.points[i]).dot(_path.right[i]) > 0)
			if (not has_water(_path.id) or p.y > WATER_Y + .5) and _path.clearance(p, i) < 125:
				outer.append(p)
	_land(scene, edge_count)
	_horizon(scene)


## The city, tabletop and arcade sit on continuous floors. A single grid
## avoids cracks under the flyovers and keeps valley ray hits inexpensive.
func _floor(scene: Scenery) -> void:
	var floor_mesh := Geometry.new()
	var arcade := _path.id == "junction"
	var palette: Array = FLOORS[_path.id]
	var step: float = palette[0]
	var border: float = palette[1]
	var fill := Color(palette[2])
	var grout := Color(palette[3])
	var alternate := Color(palette[4])
	for x in range(-21, 21):
		for z in range(-21, 21):
			var p := Vector3(x + .5, 0., z + .5) * step + Vector3.DOWN * 5.
			var base := fill if (x + z) % 2 == 0 else alternate
			var half := step * .5
			floor_mesh.panel(p, Vector3.RIGHT * (half - border), Vector3.FORWARD * (half - border), base)
			var edge := half - border * .5
			for side: int in [-1, 1]:
				floor_mesh.panel(p + Vector3.RIGHT * edge * side, Vector3.RIGHT * border * .5, Vector3.FORWARD * half, grout)
				floor_mesh.panel(p + Vector3.BACK * edge * side, Vector3.RIGHT * (half - border), Vector3.FORWARD * border * .5, grout)
	floor_mesh.attach(scene.root, "Terrain", false, arcade)


func _cliffs(scene: Scenery) -> void:
	var rock := Geometry.new()
	var tones: Array = STRATA[_path.id]
	for i in _path.count:
		if _path.is_gap(i):
			continue
		if _path.is_pier(i):
			_pier(rock, i)
			continue
		if _path.viaduct(i):
			_viaduct(rock, i, tones)
			continue
		if _path.is_gap(i - 1) or _path.is_pier(i - 1) or _path.viaduct(i - 1):
			_end_wall(rock, i, 1, tones)
		if _path.is_gap(i + 1) or _path.is_pier(i + 1) or _path.viaduct(i + 1):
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


## Suspended city streets. The cut ends expose the lower deck at every jump.
func _viaduct(deck: Geometry, i: int, tones: Array) -> void:
	var w := _path.half_width + Path.SHOULDER
	var abutment := _path.is_gap(i - 1) or _path.is_gap(i + 1)
	for side: int in [-1, 1]:
		var edge := w * side
		var a := _path.at(i, edge)
		var b := _path.at(i + 1, edge)
		deck.beam(a + Vector3.DOWN * .7, b + Vector3.DOWN * .7, .34, 1.38, Color(tones[0]))
		var gird := w * .80 * side
		deck.beam(_path.at(i, gird, -1.7), _path.at(i + 1, gird, -1.7), .84, 1.03, Color(tones[1]))
	deck.quad(
		_path.at(i, -w, -1.), _path.at(i, w, -1.),
		_path.at(i + 1, w, -1.), _path.at(i + 1, -w, -1.), Color(tones[5])
	)
	if _path.id == "amalfi" or _path.near_crossing(i, 13 if _path.custom else 5):
		return # The coastal aqueduct has custom stone arches.
	if i % 7 == 0 or abutment:
		var center := _path.at(i, 0., -2.2)
		var end := _path.right[i] * .96 * w
		deck.beam(center - end, center + end, 2., 1.4, Color(tones[2]))
		if _path.id != "orbit":
			deck.column(Vector3(center.x, WATER_Y - 2., center.z), center.y - WATER_Y + 2.,
				2.04, 1.48, Color(tones[1]), 8)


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


func _add(p: Vector3, right_bank: bool) -> Vector3:
	if _path.id in RAVINES:
		# Leave a floor below the opening jump and the nearby landmark.
		# A high switchback behind it can otherwise bury the entire valley.
		if not _path.custom and _path.id != "swiss":
			var rise := maxf(absf(p.x) / 91., absf(p.z + 54.) / 95.)
			var floor_y := WATER_Y - 4. if _path.id == "dino" else -6. + 2.6 * sin(p.x * .16)
			p.y = lerpf(minf(p.y, floor_y), p.y, smoothstep(1., 1.46, rise))
		# Adjacent switchbacks can be a hundred metres apart vertically.
		# Carve a continuous valley below a shortcut, including its banks.
		for cut: Dictionary in _path.shortcuts:
			var start := _path.at(int(cut.from))
			var end := _path.at(int(cut.to))
			var point := Vector2(p.x, p.z)
			var foot := Geometry2D.get_closest_point_to_segment(
				point, Vector2(start.x, start.z), Vector2(end.x, end.z))
			var weight := smoothstep(14., 30., foot.distance_to(point))
			p.y = lerpf(minf(p.y, start.y - 14.), p.y, weight)
	_points.append(p)
	_plane.append(Vector2(p.x, p.z))
	_sides.append(1 if right_bank else 0)
	return p


func _elevation(p: Vector3, i: int) -> float:
	var d := _path.clearance(p, i)
	var relief := sin(p.x * .11 + p.z * .07) * .45 + cos(p.z * .132 - p.x * .032) * .55
	var road := _path.points[i].y
	if _path.custom:
		if _path.viaduct(i) or _path.near_crossing(i, 12):
			return WATER_Y - 3.0 + 1.6 * relief
		match _path.terrain:
			1: return WATER_Y + 7.0 * (relief - .18)
			2: return road - 20.0 + minf(d, 40.) * (.35 * relief - .11)
			3: return road - 8.0 + minf(d, 43.) * (.41 + .76 * relief)
	match _path.id:
		"puncak":
			return road - 8.6 + minf(d, 39.) * (.17 + .58 * relief)
		"bolivia":
			var side := (p - _path.at(i)).dot(_path.right[i])
			return road - 8. + minf(d, 54.) * (.45 * relief + (.49 if side > 0 else -1.4))
		"bromo":
			return road - 6. + minf(d, 46.) * (.31 * relief - .03)
		"himalaya":
			return road - 8. + minf(d, 48.) * (.15 + .68 * relief)
		"wall":
			return road - 11. + minf(d, 37.) * (.2 + .51 * relief)
		"stone":
			return road - 6. + minf(d, 21.) * (.07 + .34 * relief)
		"dino":
			if d > 54. or _path.is_gap(i, 2):
				return WATER_Y - 3.
			return road - 8. + minf(d, 34.) * (.1 + .48 * relief)
		"swiss":
			var slope := road - 6.5 + minf(d, 28.) * (.21 + .61 * relief)
			var meadow := maxf(absf(p.x - 20.) / 40., absf(p.z + 71.) / 75.)
			return lerpf(-.61 + .84 * relief, slope, smoothstep(1., 1.36, meadow))
		"dragon":
			return WATER_Y - 2. if d > 26. or _path.is_gap(i, 3) else lerpf(-3., 3., .5 + relief * .5)
		"port":
			return -5.7 if p.x < -35. and p.z > -75. else WATER_Y - 2.
		"aurora":
			if p.z < -206. or p.x < -188. or p.x > 228. or _path.is_gap(i, 2):
				return WATER_Y - 3.
			if absf(p.x) < 22. and p.z < -22.:
				return WATER_Y - 3.
			return road - 6.5 + minf(d, 26.) * (.08 + .56 * relief)
		"caldera":
			if d > 36. or _path.is_gap(i, 3) or relief < -.48:
				return WATER_Y - 3.
			return road - 9. + minf(d, 18.) * relief
		"tide":
			if _path.is_pier(i) or _path.is_gap(i, 4):
				return WATER_Y - 3
			var coast := minf(road - 3., -.85) + relief * 2.
			return lerpf(coast, WATER_Y - 3, smoothstep(12, 27, d - relief * 5))
		"mesa":
			return road - 4.8 + minf(8, d * .23) * (relief + .23)
		"neon":
			if p.x < 33. or p.z > 105. or _path.is_gap(i, 2):
				return WATER_Y - 2.
			return -3.9 + .5 * relief
		"sakura", "fuji":
			var ridge := road + clampf((d - 9.) * .45, 0., 19.) * (.3 + relief) - 4.8
			if _path.id == "sakura":
				# Spread the temple ridge into a landscaped terrace.
				var garden := Vector2(p.x - 36., p.z + 27.).length()
				return lerpf(23. + relief * 2., ridge, smoothstep(14., 36., garden))
			# Keep a window on the volcano from the first rise.
			var low := smoothstep(-107., -36., p.x) * (1. - smoothstep(-115., -53., p.z))
			return lerpf(ridge, 1.6 + relief * 9., low)
		"paris":
			if absf(p.x - river_center(p.z)) < 26.:
				return WATER_Y - 2.
			return -3.0 + minf(road * .72, 14.) + .82 * relief
		"bali":
			var coast := clampf((p.x - 4.) * .023, 0., 1.)
			var hill := lerpf(-4.2, road - 6.5 + relief * minf(d, 16.), coast)
			var beach := clampf(1. - (p.x + 8.) * .04 + (d - 45.) * .026, 0., 1.)
			return lerpf(hill, WATER_Y - 3., beach)
		"monaco":
			if p.x < -6. + p.z * .09 or p.z > 210.:
				return WATER_Y - 2.
			return road - 6. + clampf(d - 17., 0., 52.) * (.4 + relief * .36)
		"amalfi":
			if p.x < 7. or p.z > 189.:
				return WATER_Y - 2.
			if _path.viaduct(i):
				return -2. + 3. * relief
			if p.z > 164. and p.x < 159.:
				return 35. - (p.z - 164.) * .95 + 2. * relief
			return road - 9. + minf(d, 46.) * (.14 + relief * .73)
		_:
			return road + clampf((d - 9) * .47, .65, 25) * (.35 + relief) - 4.5


static func river_center(z: float) -> float:
	return 61.0 + 10.0 * sin(z * .022)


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
	if _path.id not in ["tide", "neon", "jakarta", "kitchen", "dragon", "port", "junction"]:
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
		if has_water(_path.id) and height < WATER_Y - .5:
			continue
		var tint: Color
		match _path.id:
			"puncak":
				tint = Color("#95c943") if height < 84. else Color("#5cbd53")
			"bolivia":
				tint = Color("#759336") if height < 50. else Color("#7b9654")
			"bromo":
				tint = Color("#cb8062") if height < 65. else Color("#995260")
			"himalaya":
				tint = Color("#e3f0f7") if height > 54. else Color("#a1b9ea")
			"wall":
				tint = Color("#d69a62") if height > 98. else Color("#b1a43d")
			"stone":
				tint = Color("#faac5e") if height > 80. else Color("#ef864b")
			"dino":
				tint = Color("#57a744") if height > 5. else Color("#fdc66e")
			"swiss":
				tint = Color("#b2df69") if height < 68 else Color("#ebfbff")
			"dragon":
				tint = Color("#4d825e")
			"port":
				tint = Color("#8298ae")
			"aurora":
				tint = Color("#cce7ff") if height > 8 else Color("#7daed7")
			"caldera":
				tint = Color("#572c4d") if height < 23 else Color("#873749")
			"tide":
				tint = Color("#e6ac78") if height < -3.4 else Color("#80be5a")
			"mesa":
				tint = Color("#df9355") if height < 8 else Color("#e49c60")
			"neon":
				tint = Color("#222044")
			"sakura":
				tint = Color("#75ac60") if height > 16 else Color("#64a878")
			"paris":
				tint = Color("#9cad58") if height > -5 else Color("#c7ab88")
			"fuji":
				tint = Color("#c9ddf2") if height > 0 else Color("#accbec")
			"bali":
				tint = Color("#ffce81") if height < 0 else Color("#69b055")
			"monaco":
				tint = Color("#e3bfa5") if height < 4 else Color("#79934f")
			"amalfi":
				tint = Color("#d99563") if height < 2 else Color("#a7aa59")
			_:
				tint = Color("#30736a") if height < 16 else Color("#4f867e")
		tint = tint.darkened(scene.random.randf_range(0, .115))
		if _path.id in RAVINES or _path.id in ["monaco", "amalfi", "bali", "aurora", "caldera", "dragon", "port"] or _path.custom:
			# The convex hull can join opposite ends of a coastal boundary
			# into a long, thin wall stretching out over the sea.
			var a2 := _plane[faces[i]]
			var b2 := _plane[faces[i + 1]]
			var c2 := _plane[faces[i + 2]]
			if maxf(a2.distance_to(b2), maxf(b2.distance_to(c2), c2.distance_to(a2))) > 48.:
				continue
		if (c - a).cross(b - a).y > 0:
			land.tri(a, b, c, tint)
		else:
			land.tri(a, c, b, tint)
	if (_path.id in RAVINES or _path.custom) and not has_water(_path.id):
		var floor_color := Color("#509783") if _path.id == "swiss" else Color(STRATA[_path.id][4])
		land.panel(Vector3.DOWN * 31., Vector3.RIGHT * 700., Vector3.FORWARD * 700., floor_color)
	land.attach(scene.root, "Terrain", false)


func _horizon(scene: Scenery) -> void:
	if _path.id in ["neon", "paris", "jakarta", "kitchen", "junction", "dragon", "port"]:
		return # These two skylines have buildings in place of mountain ranges.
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
			"himalaya":
				var snow := height * 1.91
				peaks.column(origin, snow, radius * 1.3, radius * .56, Color("#5c679b"), 7, lean)
				var snowline := origin + lean + Vector3.UP * snow
				peaks.column(snowline, height, radius * .58, .3, Color("#ffefed"), 7, lean)
			"wall":
				peaks.column(origin, height * 1.37, radius * 1.23, radius * .36, Color("#7a4447"), 9, lean)
				var tip := origin + lean + Vector3.UP * height * 1.37
				peaks.column(tip, height * .41, radius * .38, 1.8, Color("#ffc04f"), 9, lean * .2)
			"stone":
				peaks.column(origin, height * 1.42, radius, radius * .56, Color("#b54c3f"), 7, lean)
				var tip := origin + lean + Vector3.UP * height * 1.42
				peaks.column(tip, 11., radius * .59, radius * .54, Color("#ffd174"), 7)
			"dino":
				peaks.column(origin, height * 1.6, radius * 1.3, radius * .58, Color("#226b6a"), 8, lean)
				var tip := origin + lean + Vector3.UP * height * 1.6
				peaks.column(tip, 32., radius * .62, radius * .35, Color("#80b33f"), 8)
			"swiss":
				var slope := height * 1.52
				peaks.column(origin, slope, radius * 1.2, radius * .48, Color("#727fa6"), 7, lean)
				var cap := origin + lean + Vector3.UP * slope
				peaks.column(cap, height * .67, radius * .5, .5, Color("#fbffff"), 7, lean * .48)
			"aurora":
				peaks.column(origin, height * .74, radius, radius * .4, Color("#414876"), 7, lean)
				var cap := origin + lean + Vector3.UP * height * .74
				peaks.column(cap, height * .33, radius * .43, radius * .06, Color("#d1e8ff"), 7, lean * .35)
			"caldera":
				peaks.column(origin, height * .8, radius * 1.28, radius * .32, Color("#60294c"), 8, lean)
				var cap := origin + lean + Vector3.UP * height * .8
				peaks.column(cap, height * .09, radius * .33, radius * .27, Color("#f6542f"), 8)
			"bali", "monaco", "amalfi":
				if origin.x < 20. or origin.z > 185.:
					continue
				var coastal := Color("#458e79") if _path.id == "bali" else Color("#9a7792")
				peaks.column(origin, height, radius * 1.45, radius * .26, coastal, 7, lean)
				var tip := origin + lean + Vector3.UP * height
				peaks.column(tip, 6, radius * .27, radius * .13, Color("#83a85f"), 7)
			"sakura":
				# These wide foothills must not reach the outside switchbacks.
				radius = minf(radius, (_path.clearance(origin, _path.nearest(origin)) - 14.) / 1.97)
				peaks.column(origin, height, radius * 1.97, radius * .5, Color("#64868a"), 8, lean)
				var tip := origin + lean + Vector3.UP * height
				peaks.column(tip, 17, radius * .51, radius * .16, Color("#9c9787"), 8)
			"fuji":
				if origin.x > -240. and origin.z < -180.:
					continue
				var cliff := height * .52
				peaks.column(origin, cliff, radius * 1.5, radius * .57, Color("#7995ba"), 7, lean)
				var cap := origin + lean + Vector3.UP * cliff
				peaks.column(cap, height * .34, radius * .57, 0, Color("#d9efff"), 7, lean * .25)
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
