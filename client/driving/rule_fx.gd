extends Node3D
## Cheap, shared world geometry. One multi-mesh per live cable and a
## reusable shock ring per horn. All couch cameras see the same objects.
const Chaos := preload("res://client/driving/chaos.gd")
const Rules := preload("res://client/game/rules.gd")
const UI := preload("res://client/ui/widgets.gd")
const RoadProps := preload("res://client/driving/road_props.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const LINKS := 18
const LIFE := 30.0
var _cables := {}
var _rings := {}
var _starts := {}
var _roster := {}
var _props: RoadProps


func setup(mods: int, players: Array, track: Dictionary = {}, circuit: Node3D = null, surface: Surface = null) -> void:
	if mods & (Rules.PADS | Rules.SLIME | Rules.CARGO | Rules.SHRINKING):
		_props = RoadProps.new()
		add_child(_props)
		_props.setup(mods, players, track, circuit, surface)
	if mods & (Rules.SHARED_FATE | Rules.TOW):
		for player in players:
			_roster[player.id] = player
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 6
		mesh.rings = 0
		mesh.top_radius = 0.061
		mesh.bottom_radius = 0.061
		mesh.height = 1.0
		mesh.material = _material(Color.WHITE)
		mesh.material.vertex_color_use_as_albedo = true
		# Negative keys are individual rescue lines. Nonnegative
		# keys keep the existing Shared Fate links between grid slots.
		var links: Array[int] = []
		if mods & Rules.SHARED_FATE:
			for i in players.size() - 1:
				if Chaos.linked(i, players.size()):
					links.append(i)
		if mods & Rules.TOW:
			for p in players:
				links.append(-int(p.id))
		for i in links:
			var rope := MultiMeshInstance3D.new()
			rope.name = "Cable%d" % i
			rope.multimesh = MultiMesh.new()
			rope.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			rope.multimesh.use_colors = true
			rope.multimesh.mesh = mesh
			rope.multimesh.instance_count = LINKS
			rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rope.hide()
			add_child(rope)
			_cables[i] = rope
	if mods & Rules.EXPLOSIVE_HORN:
		var mesh := TorusMesh.new()
		mesh.rings = 40
		mesh.ring_segments = 5
		mesh.inner_radius = 0.97
		mesh.outer_radius = 1.03
		mesh.material = _material(UI.HONEY)
		for player in players:
			var ring := MeshInstance3D.new()
			ring.name = "Pulse%d" % player.id
			ring.mesh = mesh
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.hide()
			add_child(ring)
			_rings[player.id] = ring


func _material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func cut() -> void:
	if _props:
		_props.cut()
	_starts.clear()
	for ring in _rings.values():
		ring.hide()
	for cable in _cables.values():
		cable.hide()


func update(frame: Dictionary, vehicles: Dictionary) -> void:
	if _props:
		_props.sync(frame)
	for i in _cables:
		if i < 0:
			var car_id: int = -i
			var source := 0
			for car in frame.cars:
				if car.id == car_id and not car.finish_ms:
					source = int(car.get("tow", 0))
					break
			if not vehicles.has(source) or not vehicles.has(car_id):
				_cables[i].hide()
			else:
				_pose(_cables[i], vehicles[car_id].position + Vector3.UP * .56, vehicles[source].position + Vector3.UP * .56)
			continue
		var a: Dictionary = frame.cars[i]
		var b: Dictionary = frame.cars[i + 1]
		var cable: MultiMeshInstance3D = _cables[i]
		if not _roster[a.id].get("online", true) or not _roster[b.id].get("online", true) or not Chaos.attached(a, b):
			cable.hide()
			continue
		var p: Vector3 = vehicles[a.id].position + vehicles[a.id].basis.y * 0.70
		var q: Vector3 = vehicles[b.id].position + vehicles[b.id].basis.y * 0.70
		_pose(cable, p, q)
	if _rings.is_empty():
		return
	for state in frame.cars:
		var ring: MeshInstance3D = _rings[state.id]
		var age: float = state.get("blast_age", -1.0)
		if state.get("blast_tick", 0) > 0:
			age = maxf(frame.tick, frame.time_ms * 0.06 + 540) - state.blast_tick
		if age < 0.0 or age >= LIFE:
			ring.hide()
			_starts.erase(state.id)
			continue
		# Anchor at emission. A car can be a dozen metres down the road
		# before its wave fades out, particularly after a boosted hit.
		if not _starts.has(state.id):
			_starts[state.id] = vehicles[state.id].position + Vector3.UP * 0.65
			ring.position = _starts[state.id]
			ring.reset_physics_interpolation()
		var distance := 1.0 + 13.0 * (1.0 - (1.0 - age / LIFE) ** 2)
		ring.scale = Vector3(distance, lerpf(4.0, 0.4, age / LIFE), distance)
		ring.show()


func _pose(cable: MultiMeshInstance3D, p: Vector3, q: Vector3) -> void:
	var span := p.distance_to(q)
	if span < 0.2 or span >= 40.0:
		cable.hide()
		return
	var tension := smoothstep(8.0, 17.0, span)
	var sag := clampf((8.0 - span) * 0.08, 0.0, 0.38)
	var tint := UI.MINT.lerp(Color("ff7e46"), tension)
	var previous := p
	for i in LINKS:
		var t := float(i + 1) / LINKS
		var point := p.lerp(q, t) - Vector3.UP * (4.0 * sag * t * (1.0 - t))
		var line := point - previous
		var rotation := Basis.IDENTITY
		if line.length_squared() > .000001:
			rotation = Basis(Quaternion(Vector3.UP, line.normalized()))
		var basis := rotation.scaled_local(Vector3(1, line.length() + 0.015, 1))
		cable.multimesh.set_instance_transform(i, Transform3D(basis, (previous + point) * 0.5))
		cable.multimesh.set_instance_color(i, tint if i % 3 else UI.INK)
		previous = point
	cable.show()
