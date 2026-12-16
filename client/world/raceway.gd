extends RefCounted

const Geometry := preload("res://client/world/geometry.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Scenery := preload("res://client/world/scenery.gd")
const FieldMarks := preload("res://client/world/field_marks.gd")
const FONT := preload("res://client/ui/fonts/Nunito.ttf")
const ROAD := preload("res://client/world/road.gdshader")

const RING := preload("res://client/world/checkpoints.gdshader")

const INK := Color("#252441")
const WHITE := Color("#fff9ed")
const YELLOW := Color("#ffdc39")
const MINT := Color("#57f4c6")

# Road, racing curb and shoulder. The two bright edge markings stay legible
# against pale snow and in the unlit sections of the night expressway.
const PALETTES := {
	"tide": ["484e68", "ff4672", "65a95c"],
	"mesa": ["554f64", "ef4647", "c79049"],
	"grove": ["3f425e", "17e1c1", "2a856e"],
	"neon": ["202042", "38edff", "384673"],
	"sakura": ["574e66", "ff4471", "78bf79"],
	"paris": ["444461", "2467d8", "d3b9a0"],
	"fuji": ["445e86", "ee363f", "e4f7ff"],
	"bali": ["494662", "ff762b", "91cc49"],
	"monaco": ["36394c", "f02f39", "3372a2"],
	"amalfi": ["4f5366", "2194e1", "d4af82"],
	"aurora": ["35436c", "1bd9c5", "ccf5ff"],
	"caldera": ["42334b", "ff7529", "993442"],
	"swiss": ["4b566b", "ee343c", "81be4b"],
	"jakarta": ["48415e", "ff8f2f", "9f91ac"],
	"dragon": ["593445", "ff4e23", "bd7151"],
	"kitchen": ["64404b", "ff3464", "fea84a"],
	"port": ["344458", "ffb927", "307ca9"],
	"junction": ["232256", "13e9fc", "771d88"],
	"himalaya": ["465a81", "ef4a59", "f7edff"],
	"shibuya": ["171837", "ff276f", "332964"],
	"bath": ["314d82", "fd4383", "31d9ea"],
	"airport": ["343745", "ffb928", "a7959f"],
	"wall": ["594347", "ed4436", "c78d59"],
	"build": ["484757", "ffba26", "d66332"],
	"bedroom": ["493f69", "ff474d", "f69b42"],
	"orbit": ["201842", "8efff6", "823ec5"],
	"stone": ["513b47", "f97c32", "f4ad52"],
	"dino": ["3f4a58", "b1eb29", "5d9e34"],
	"puncak": ["485466", "baff65", "57ac47"],
	"banjir": ["343b57", "5cfeec", "e19945"],
	"kelok": ["494961", "ffd661", "e48037"],
	"pasar": ["302744", "ffd345", "e93158"],
	"bromo": ["47324e", "ff9646", "cc563c"],
	"mudik": ["505367", "e6fcff", "ff7d31"],
	"bolivia": ["413f4a", "fbdd68", "cf6a3f"],
	"venice": ["4a3955", "72eadb", "d57346"],
	"antarctic": ["405083", "b8fffc", "68cfea"],
	"volcano": ["322038", "ffb33c", "ff5a28"],
	"grocery": ["41496f", "fff979", "fc5536"],
	"stomach": ["47264d", "beff57", "e34859"],
}

var _path: Path
var _road := Geometry.new()
var _paint := Geometry.new()
var _asphalt: Color
var _stripe: Color
var _grass: Color
var _cross_lift := PackedFloat32Array()


func build(scene: Scenery) -> ShaderMaterial:
	_path = scene.path
	# At a single-height crossing keep the two painted road surfaces a
	# few centimetres apart. Rendering only, without a bump in the physics.
	_cross_lift.resize(_path.count + 1)
	if _path.custom:
		for pair: Array in _path.crossings:
			if absf(_path.at(pair[0]).y - _path.at(pair[1]).y) < .001:
				for j in range(-15, 16):
					_cross_lift[pair[0] + j] = .043 * (1. - smoothstep(11., 15., absf(j)))
	var palette: Array = PALETTES[_path.id]
	_asphalt = Color(palette[0])
	_stripe = Color(palette[1])
	_grass = Color(palette[2])
	_props(scene)
	_verge_markers(scene)
	_surface(scene)
	if not _path.shortcuts.is_empty():
		FieldMarks.new().build(scene, _stripe)
	for i in _path.count:
		if _path.is_gap(i):
			continue
		for side in [-1, 1]:
			_edge(scene, i, side)
	for index in _path.landings:
		_landing_markers(index)
		_cut_stripes(index, 1, MINT)
	for index in _path.ramps:
		if _path.two_way:
			_landing_markers(index, true)
		_cut_stripes(index, -1, YELLOW)
	_start(scene)
	_road.attach(scene.root, "Road", false)
	_paint.attach(scene.root, "Paint", false, true)
	return _gates(scene)


func _surface(scene: Scenery) -> void:
	var material := ShaderMaterial.new()
	material.shader = ROAD
	material.set_shader_parameter("half_width", _path.half_width)
	material.set_shader_parameter("two_way", _path.two_way)
	material.set_shader_parameter("lap_length", _path.count * 2.8)
	material.set_shader_parameter("asphalt", _asphalt)
	material.set_shader_parameter("curb", _stripe)
	material.set_shader_parameter("desert", _path.id == "mesa")
	material.set_shader_parameter("night", _path.id in ["grove", "neon", "aurora", "junction", "shibuya", "orbit",
		"pasar", "volcano", "stomach"])
	material.set_shader_parameter("expressway", _path.id in ["neon", "junction", "shibuya", "orbit", "mudik", "banjir"])
	var vertices := SurfaceTool.new()
	vertices.begin(Mesh.PRIMITIVE_TRIANGLES)
	vertices.set_material(material)
	for i in _path.count:
		if _path.is_gap(i):
			continue
		var step := _path.ramp_step(i)
		var landing := _path.landing_step(i)
		var surface := -1.0 if _path.is_pier(i) else -2.0
		# Refine twisting sections where the inside lane is shorter and
		# steeper than the outside. Keep flat straights at two strips.
		var height := absf(_path.at(i + 1).y - _path.at(i).y)
		var strips := 4 if height > .08 and absf(_path.bend(i)) > .08 else 1
		for half: int in range(-strips, strips):
			for corner: int in [0, 1, 3, 3, 2, 0]:
				var edge := i + corner % 2
				var x := (half + (corner >> 1)) * _path.half_width / strips
				vertices.set_uv(Vector2(x, edge * 2.8))
				var coat := float(step + corner % 2) if step >= 0 else surface
				if landing >= 0:
					coat = float(Path.LANDING_MARKS - landing - corner % 2) if _path.two_way else -3.0 - landing - corner % 2
				vertices.set_uv2(Vector2(_path.bend(edge), coat))
				vertices.add_vertex(_path.at(edge, x, _cross_lift[edge]))
	vertices.generate_normals()
	var road := MeshInstance3D.new()
	road.name = "Surface"
	road.mesh = vertices.commit()
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.root.add_child(road)


func _edge(scene: Scenery, i: int, side: int) -> void:
	var w := _path.half_width
	var inner := w if side > 0 else -w - Path.SHOULDER
	var outer := inner + Path.SHOULDER
	var color := _grass.darkened(.075 if (i % 4) < 2 else 0.0)
	if i in _path.landings or i + 1 in _path.ramps:
		color = INK
	var a := _path.at(i, inner, _cross_lift[i])
	var b := _path.at(i + 1, inner, _cross_lift[i + 1])
	var c := _path.at(i + 1, outer, _cross_lift[i + 1])
	var d := _path.at(i, outer, _cross_lift[i])
	_road.tri(a, b, c, color)
	_road.tri(c, d, a, color.darkened(.033))
	# The driveable shoulder is unobstructed. Signs stand outside the drop.
	if _path.bend(i) * side < -.17 and i % 5 == 0:
		var back := -_path.forward(i) - _path.right[i] * side * .68
		var key := &"RightTurn" if side < 0 else &"LeftTurn"
		var p := _path.at(i, (w + Path.SHOULDER + 2.2) * side)
		if _path.near_cut(p, 4.6) or _path.near_crossing(i, 6):
			return
		if _path.custom and not _path.fits(p, 1.4):
			return
		scene.place(key, p, 1, atan2(back.x, back.z))
		if _path.two_way:
			# A left turn becomes a right turn for oncoming traffic.
			var other := &"RightTurn" if side > 0 else &"LeftTurn"
			scene.place(other, p - back.normalized() * .22, 1, atan2(-back.x, -back.z))
		var brace := _path.at(i, (w + Path.SHOULDER - .4) * side, -.43)
		_road.beam(p + Vector3.DOWN, brace, .23, .23, INK)


## The landing deck is hidden by the takeoff until the car reaches the
## lip. Light the two outside corners so the driver can line up earlier.
func _landing_markers(index: int, opposite := false) -> void:
	var direction := -1 if opposite else 1
	var right := _path.right[index] * direction
	var basis := Basis(right, Vector3.UP, -_path.forward(index) * direction)
	for side: int in [-1, 1]:
		var foot := _path.at(index, (_path.half_width + Path.SHOULDER + 1.7) * side * direction)
		var brace := foot - right * side * 2.7 + Vector3.DOWN * 2.2
		_road.beam(foot, brace, .45, .48, INK)
		_paint.box(foot + Vector3.UP * 4.0, Vector3(.55, 8.4, .55), INK, basis)
		_paint.box(foot + Vector3.UP * 2.62, Vector3(.29, 5.24, .6), MINT, basis)
		var sign_center := foot + Vector3.UP * 6.75
		_paint.box(sign_center, Vector3(2.4, 3.3, .62), INK, basis)
		_paint.box(sign_center + Vector3.UP * 1.7, Vector3(2.48, .2, .7), MINT, basis)
		var tip := sign_center - right * side * .82 + basis.z * .32
		for dy: float in [-1.2, 1.2]:
			var end := tip + right * side * 1.13 + Vector3.UP * dy
			var span := right * side * .7
			if side * dy > 0:
				_paint.quad(tip, end, end + span, tip + span, MINT)
			else:
				_paint.quad(tip, tip + span, end + span, end, MINT)


func _cut_stripes(index: int, side: int, tint: Color) -> void:
	var right := _path.right[index] * side
	var edge := _path.half_width + Path.SHOULDER - .08
	var mid := _path.at(index, 0, -.65) - _path.forward(index) * side * .035
	_paint.panel(mid, right * edge, Vector3.UP * .65, INK)
	var across := right * (edge * 2.0 / 13.0)
	for n in 13:
		var p := mid + across * (n - 6.5) - _path.forward(index) * side * .025
		var a := p + Vector3.DOWN * .58
		var b := p + Vector3.UP * .58 + across * .46
		_paint.quad(a, b, b + across * .52, a + across * .52, tint)


func _gates(scene: Scenery) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = RING
	material.resource_local_to_scene = true
	var vertices := SurfaceTool.new()
	vertices.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The ring center and radius are also used by the checkpoint simulation.
	var radius := _path.half_width + .5
	for gate in Path.GATES:
		var index := _path.gate(gate)
		var origin := _path.at(index, 0, 2.1)
		vertices.set_normal(-_path.forward(index))
		vertices.set_uv2(Vector2(gate, 0))
		for arc in 80:
			for corner: int in [0, 1, 3, 3, 2, 0]:
				var u := (arc + corner % 2) / 80.0
				var v := -1.0 if corner < 2 else 1.0
				var radial := _path.right[index] * cos(TAU * u) + Vector3.UP * sin(TAU * u)
				vertices.set_uv(Vector2(u, v))
				vertices.add_vertex(origin + radial * (radius + v * .94))
	vertices.index()
	var rings := MeshInstance3D.new()
	rings.name = "CheckpointRings"
	rings.mesh = vertices.commit()
	rings.material_override = material
	rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.root.add_child(rings)
	return material


## Occasional short timber markers outside the shoulder, never a continuous
## edge. The two posts, striped slat and reflectors can break independently.
func _verge_markers(scene: Scenery) -> void:
	var marker := Geometry.new()
	var timber := Color("97604e")
	for x in [-.92, .92]:
		marker.box(Vector3(x, .18, 0.), Vector3(.19, 1.59, .19), timber)
		marker.box(Vector3(x, -.31, -.27), Vector3(.24, .19, .7), INK)
		marker.box(Vector3(x, .99, 0.), Vector3(.24, .14, .24), WHITE)
		marker.box(Vector3(x, .85, 0.), Vector3(.21, .14, .21), _stripe)
	marker.box(Vector3(0., .58, -.137), Vector3(2.34, .4, .12), WHITE)
	for j in range(-2, 3):
		marker.box(Vector3(.425 * j, .58, -.137), Vector3(.211, .402, .137), _stripe,
			Basis(Vector3.BACK, -.36))
	scene.model(&"VergeMarkers", marker)
	scene.breakable(&"VergeMarkers")
	for i in range(15, _path.count - 12, 19):
		if _path.is_gap(i, 7) or _path.near_crossing(i, 7) or _path.ramp_step(i) >= 0:
			continue
		if absf(_path.bend(i)) > .63 or absf(_path.at(i - 1).y - _path.at(i + 1).y) > 1.4:
			continue
		if not _path.tunnels.is_empty() and _path.tunnels[i]:
			continue
		var out := _path.right[i] * (1. if i % 2 else -1.)
		var p := _path.at(i) + out * (_path.half_width + Path.SHOULDER + .27)
		if _path.near_cut(p, 5.) or _path.clearance(p, _path.nearest(p)) < Path.SHOULDER:
			continue
		scene.place(&"VergeMarkers", p, 1., atan2(out.x, out.z))


func _props(scene: Scenery) -> void:
	for side in [-1, 1]:
		var sign_board := Geometry.new()
		sign_board.box(Vector3(0, .35, 0), Vector3(.22, 2.8, .22), INK)
		sign_board.box(Vector3(0, 2.26, 0), Vector3(3.3, 1.84, .18), INK)
		for x in [-.73, .73]:
			var mid := Vector3(x + .55 * side, 2.26, .1)
			for y in [-.71, .71]:
				var tip := mid + Vector3(-.72 * side, y, 0)
				var span := Vector3(-.44 * side, 0, 0)
				if side * y > 0:
					sign_board.quad(mid, mid + span, tip + span, tip, YELLOW)
				else:
					sign_board.quad(mid, tip, tip + span, mid + span, YELLOW)
		scene.model(&"RightTurn" if side > 0 else &"LeftTurn", sign_board, false, true)


func _start(scene: Scenery) -> void:
	var gantry := Geometry.new()
	var origin := _path.at(0)
	var sign_z := -1. if _path.reverse else 1.
	var w := _path.half_width + Path.SHOULDER + 2.0
	var cell := _path.half_width * 2 / 26
	for column in 26:
		for row in 3:
			var color := WHITE if (column + row) % 2 == 0 else INK
			var pos := Vector3((column - 12.5) * cell, .024, (row - 1) * cell)
			_road.panel(origin + pos, Vector3.RIGHT * cell * .5, Vector3.FORWARD * cell * .5, color)
	for side in [-1, 1]:
		for row in 5:
			var z := 5 + row * 6
			var y := _path.at(-roundi((z - 1.55) / 2.8)).y + .02
			_road.panel(Vector3(2.1 * side, y, sign_z * (z - 2.2)), Vector3(1.3, 0, 0), Vector3(0, 0, -.09), WHITE)
			for x in [-1.22, 1.22]:
				_road.panel(Vector3(2.1 * side + x, y, sign_z * (z - 1.55)), Vector3(.08, 0, 0), Vector3(0, 0, -.6), WHITE)
		gantry.box(Vector3(w * side, 0, 0), Vector3(1.14, 21, 1.12), INK)
		gantry.box(Vector3(w * side, .9, 0), Vector3(1.65, 1.8, 1.65), _stripe)
		_paint.box(origin + Vector3(w * side, 5.35, .57 * sign_z), Vector3(.46, 6.45, .06), MINT)
		for i in 6:
			for j in 3:
				var p := Vector3((w - .86 - i * .52) * side, 9.98 + j * .52, .56 * sign_z)
				_paint.panel(origin + p, Vector3(.26 * sign_z, 0, 0), Vector3(0, .26, 0), WHITE if (i + j) % 2 else INK)
	gantry.box(Vector3(0, 10.5, 0), Vector3(2 * w + 1.4, 2.26, 1.1), INK)
	_paint.box(origin + Vector3(0, 9.43, 0), Vector3(2 * w + 1.6, .19, 1.2), MINT)
	_paint.box(origin + Vector3(0, 11.62, 0), Vector3(2 * w + 1.6, .19, 1.2), _stripe)
	gantry.attach(scene.root, "StartGantry").position = origin
	var logo := Label3D.new()
	logo.name = "Finish"
	logo.font = FontVariation.new()
	logo.font.base_font = FONT
	logo.font.variation_opentype = {"weight": 1000}
	logo.font_size = 160
	logo.pixel_size = .009
	logo.outline_size = 0
	logo.text = "SLIMMY DRIFT"
	logo.position = origin + Vector3(0, 10.5, .6 * sign_z)
	if _path.reverse:
		logo.rotation.y = PI
	logo.modulate = WHITE
	scene.root.add_child(logo)
	if _path.two_way:
		var other := logo.duplicate() as Label3D
		other.name = "OppositeFinish"
		other.position.z = -logo.position.z
		other.rotation.y = PI - logo.rotation.y
		scene.root.add_child(other)
