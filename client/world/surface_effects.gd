extends Node3D
## One ribbon per material. Stamp marks into a fixed pool, even in a
## ten-car pileup. Nothing here displaces the road or creates colliders.
const Surface := preload("res://client/driving/surface.gd")
const Rules := preload("res://client/game/rules.gd")
const Path := preload("res://client/world/circuit_path.gd")
const G := preload("res://client/world/geometry.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const SKID := preload("res://client/vehicles/skid.gdshader")
const SPRAY := preload("res://client/world/spray.gdshader")
const CAPACITY := 220
const PALETTE := [Color.WHITE, Color("30adcf"), Color("976242"), Color("ecaf48")]

var _override := false
var _pools := PackedByteArray()
var _edge := PackedFloat32Array()
var _half := 0.
var _water: MeshInstance3D
var _lift := 0.
var _age := 0.
var _marks := {}
var _last := {}
var _flecks := {}
var _trails := {}
var _particles: Array[ShaderMaterial] = []


func build(track: Dictionary, mods: int) -> void:
	name = "RoadWaterAndRuts"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_override = bool(mods & Rules.SURFACES)
	var path := Path.new(track)
	_half = path.half_width
	var paints := {}
	_pools.resize(path.count)
	_edge.resize(path.count)
	for i in path.count:
		var kind := Surface.patch(track, i, mods, true)
		if kind:
			_pools[i] = kind
			if not paints.has(kind):
				paints[kind] = G.new()
	for i in path.count:
		var kind := int(_pools[i])
		if not kind:
			continue
		# Ease the visual suspension in over the first two road samples.
		var depth := 1.
		for step in 2:
			if _pools[i - 1 - step] != kind or _pools[i + step] != kind:
				depth = minf(depth, step * .5)
		_edge[i] = depth
		_ribbon(paints[kind], path, i, kind)
	for kind: int in paints:
		var part: MeshInstance3D = paints[kind].attach(self, ["", "Flood", "Mud", "Sand"][kind], false)
		if kind == Surface.WATER:
			_water = part
		_marks[kind] = _pool(part, kind)
		_flecks[kind] = _spray_mesh(kind)
	SurfaceFinish.watch(self)
	tick(0, false)


func tick(elapsed: int, hazards: bool) -> void:
	visible = _override or hazards
	if not visible:
		return
	var now := elapsed / 60.
	if now < _age or now - _age > .25:
		cut()
	_age = now
	_lift = .09 + .41 * Surface.flood_level(elapsed)
	if _water:
		_water.position.y = _lift
	for m: Dictionary in _marks.values():
		m.shader.set_shader_parameter("now", now)
	for material in _particles:
		material.set_shader_parameter("clock", now)


func cut() -> void:
	_last.clear()
	for m: Dictionary in _marks.values():
		m.mesh.visible_instance_count = 0
		m.next = 0
	for node: MeshInstance3D in _trails.values():
		node.hide()


func sample(near: Dictionary) -> int:
	if not visible or near.get("shortcut", false) or absf(near.offset) > _half:
		return Surface.DRY
	return _pools[int(near.segment)]


func displace(near: Dictionary, kind: int, mass: float, speed: float) -> float:
	var i: int = near.segment
	var blend := lerpf(_edge[i], _edge[i + 1], float(near.t))
	if kind == Surface.WATER:
		var float_height := maxf(0., _lift - .18 * mass)
		var plane := .11 * smoothstep(7., 21., speed) * _lift
		return blend * (float_height + plane)
	return -blend * minf(.095, (.083 if kind == Surface.MUD else .058) * mass)


func _ribbon(g: G, path: Path, i: int, kind: int) -> void:
	var tint: Color = PALETTE[kind]
	var water := kind == Surface.WATER
	if water and path.id == "grocery" and not _override:
		tint = Color("eefffc")
	elif water and path.id == "stomach" and not _override:
		tint = Color("b0ed35")
	var height := .03 if water else (.133 if kind == Surface.MUD else .115)
	var j := i + 1
	for side: int in [-1, 1]:
		var edge := side * _half
		# Close the visible sides even as the flood rises.
		var a := i if side > 0 else j
		var b := j if side > 0 else i
		g.quad(path.at(a, edge, height), path.at(b, edge, height),
			path.at(b, edge, -.55), path.at(a, edge, -.55), tint.darkened(.28))
	for k in range(-4, 4):
		var left := k * _half / 4.
		var right := (k + 1) * _half / 4.
		var shade := tint.lightened(.095 * (.5 + .5 * sin(i * 8.4 + k * 23.)))
		g.quad(path.at(i, left, height), path.at(j, left, height),
			path.at(j, right, height), path.at(i, right, height), shade)
		if (i * 43 + k * 3) % 5 == 0:
			var a := path.at(i, left + .22, height + .016)
			var b := path.at(j, left + .57, height + .016)
			g.beam(a.lerp(b, .36), a.lerp(b, .63), .12, .032,
				tint.lightened(.8) if water else tint.darkened(.26))
	for end in [i, j]:
		if _pools[end - 1] == _pools[end]:
			continue
		var edge := _half if end == i else -_half
		g.quad(path.at(end, -edge, -.55), path.at(end, -edge, height),
			path.at(end, edge, height), path.at(end, edge, -.55), tint.darkened(.1))
		for side: int in [-1, 1]:
			var p := path.at(end, (_half + .35) * side, -.44)
			g.column(p, 1.48, .095, .095, Color("263251"), 5)
			g.column(p + Vector3.UP * 1.49, .15, .15, .15, tint.lightened(.82), 5)


func _pool(parent: Node3D, kind: int) -> Dictionary:
	var mat := ShaderMaterial.new()
	mat.shader = SKID
	mat.set_shader_parameter("ink", Color.WHITE if kind == Surface.WATER else PALETTE[kind].darkened(.51))
	var marks := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = CAPACITY
	batch.visible_instance_count = 0
	marks.multimesh = batch
	marks.material_override = mat
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(marks)
	return {"mesh": batch, "shader": mat, "next": 0}


func _spray_mesh(kind: int) -> Mesh:
	var flecks := G.new()
	for side: int in [-1, 1]:
		for i in 17:
			var tint: Color = PALETTE[kind]
			var tint2 := tint.lightened(.72 if kind == Surface.WATER else .21)
			var p := Vector3(side * (1. + .24 * sin(i * 7.)), .45 + .32 * cos(i * 13.), i / 17.)
			flecks.box(p, Vector3(.12, .16, .046), tint2 if i % 2 else tint)
	var mesh := flecks.mesh()
	var mat := ShaderMaterial.new()
	mat.shader = SPRAY
	mesh.surface_set_material(0, mat)
	_particles.append(mat)
	return mesh


func trail(id: int, layer: int, kind: int, pose: Transform3D, speed: float, dt: float) -> void:
	var node: MeshInstance3D = _trails.get(id)
	if not kind or speed < 1.3 or dt <= 0.:
		_last.erase(id)
		if node:
			node.hide()
		return
	if not node:
		node = MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 6.
		add_child(node)
		_trails[id] = node
	node.layers = layer
	node.mesh = _flecks[kind]
	node.visible = speed > 3.
	node.transform = pose
	node.position += pose.basis.z * 1.18
	node.scale = Vector3(1., minf(1.5, speed / 12.), minf(2., speed / 10.))
	var p := pose.origin
	if _last.has(id) and p.distance_squared_to(_last[id]) < .48:
		return
	_last[id] = p
	var marks: Dictionary = _marks[kind]
	var batch: MultiMesh = marks.mesh
	var water := kind == Surface.WATER
	for side: int in [-1, 1]:
		var y := .065 if water else (.17 if kind == Surface.MUD else .15)
		var point := p + pose.basis.x * (.84 * side) + Vector3.UP * y
		var axes := pose.basis.scaled_local(Vector3(.32 if water else .2, 1., 1.1))
		batch.set_instance_transform(marks.next, Transform3D(axes, point))
		batch.set_instance_custom_data(marks.next, Color(_age, .61, 0., 0.))
		marks.next = (marks.next + 1) % CAPACITY
	batch.visible_instance_count = mini(CAPACITY, batch.visible_instance_count + 2)
