extends Node3D
## A road cut, crossing traffic and the fridge's target all use the same
## deck samples as the physics. Scrubbing a replay never triggers a timer.
const D := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const Crossing := preload("res://client/driving/crossing.gd")
const Path := preload("res://client/world/circuit_path.gd")
const G := preload("res://client/world/geometry.gd")
const Models := preload("res://client/world/hazard_models.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const INK := Color("252241")
const GOLD := Color("ffce26")
const RED := Color("ff375f")
const MINT := Color("6afad5")
var _mods := 0
var _spans: Array[Dictionary] = []
var _models := {}
var _last := ""
var _surface: MeshInstance3D
var _material: ShaderMaterial
var _prior: Material
var _open := -1
var _warning := -1


func setup(track: Dictionary, mods: int, circuit: Node3D) -> void:
	name = "DisasterStage"
	_mods = mods
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if track.get("incident_spans", {}).is_empty():
		return
	var path := Path.new(track)
	if circuit:
		_surface = circuit.get_node_or_null("Scenery/Surface")
		if _surface and _surface.get_active_material(0) is ShaderMaterial:
			_prior = _surface.material_override
			_material = _surface.get_active_material(0).duplicate()
			_surface.material_override = _material
	if mods & Rules.DIRECTOR:
		_models.fridge = [_fridge()]
		_models.traffic = []
		_models.herd = []
		for i in 3:
			_models.traffic.append(Models.carriage("tide", false, i).mesh())
			if i < 2:
				_models.herd.append(Models.carriage("dino", false, i).mesh())
	for i: int in track.incident_spans:
		var span: Vector2i = track.incident_spans[i]
		if i != span.x:
			continue
		var step := -1 if path.two_way and path.reverse else 1
		var axis := path.at(i + step) - path.at(i)
		axis.y = 0.0
		var base := Node3D.new()
		base.transform = Transform3D(Basis.looking_at(axis.normalized()), path.at(i))
		add_child(base)
		var markers := _markers(path, i)
		var beams := _beams(path, i)
		var item := {"mid": i, "zone": span.y, "base": base, "markers": markers, "beams": beams, "pieces": []}
		if mods & Rules.DIRECTOR:
			for k in 3:
				var part := MeshInstance3D.new()
				part.hide()
				base.add_child(part)
				item.pieces.append(part)
			var target := G.new()
			target.column(Vector3(0, .09, 0), .04, 1.74, 1.74, RED, 12)
			for a in 2:
				target.box(Vector3(0, .135, 0), Vector3(.32, .04, 2.9), GOLD, Basis(Vector3.UP, a * PI * .5 + .78))
			item.target = target.attach(base, "DropZone", false, true)
			item.target.position.x = Crossing.direction(span.y) * 1.8
			item.target.hide()
		_spans.append(item)
	SurfaceFinish.watch(self)
	sync({"tick": 0})


func _fridge() -> Mesh:
	var g := G.new()
	g.box(Vector3.UP * 1.46, Vector3(1.88, 2.92, 1.52), MINT)
	g.box(Vector3(0, 1.94, 0), Vector3(1.92, .12, 1.54), INK)
	for side in [-1., 1.]:
		g.box(Vector3(-.62, 1.32, side * .85), Vector3(.15, .73, .17), INK)
		g.box(Vector3(-.62, 2.38, side * .85), Vector3(.15, .44, .17), INK)
		g.box(Vector3(.42, 1.16, side * .79), Vector3(.65, .7, .08), Color.WHITE, Basis(Vector3.BACK, .16))
		g.oval(Vector3(.41, 1.41, side * .88), Vector3(.12,.12,.08), RED, 6, 3)
		for x in [.21, .6]:
			g.oval(Vector3(x, 2.4, side * .79), Vector3(.09, .18, .05), INK, 6, 3)
	return g.mesh()


func _markers(path: Path, mid: int) -> MeshInstance3D:
	var g := G.new()
	var w := path.half_width
	for end in [mid - 2, mid + 2]:
		for k in 12:
			g.beam(path.at(end, lerpf(-w, w, k / 12.0), .075),
				path.at(end, lerpf(-w, w, (k + 1) / 12.0), .075), .47, .08, GOLD if k % 2 else INK)
		for side in [-1., 1.]:
			var p := path.at(end, (w + 2.92) * side)
			g.column(p, 1.63, .12, .12, INK, 5)
			g.oval(p + Vector3.UP * 1.66, Vector3.ONE * .32, RED, 7, 4)
	var mesh := g.attach(self, "BreakMarks", false, true)
	mesh.hide()
	return mesh


func _beams(path: Path, mid: int) -> MeshInstance3D:
	var g := G.new()
	var w := path.half_width
	var pivot := path.at(mid)
	for k in range(mid - 2, mid + 2):
		for side in [-1., 1.]:
			var p := path.at(k, w * side, -.55) - pivot
			var q := path.at(k + 1, w * side, -.55) - pivot
			g.beam(p, q, .22, .82, RED)
		g.beam(path.at(k, -w, -.2) - pivot, path.at(k, w, -.2) - pivot, 2.64, .34, INK)
		g.beam(path.at(k, -w, -.03) - pivot, path.at(k, w, -.03) - pivot, .22, .1, GOLD)
	var piece := g.attach(self, "BrokenDeck", false)
	piece.position = pivot
	piece.hide()
	return piece


func sync(frame: Dictionary) -> void:
	var tick := int(frame.get("tick", 0))
	var elapsed := maxi(0, tick - D.GREEN)
	var state: Dictionary = frame.get("director", {})
	var name_id := D.active(frame)
	var forces := D.physics(frame, _mods, tick)
	var announcing: bool = state.get("hazard", "") == "bridge" and state.start > tick
	var opens := 0
	var warnings := 0
	for s in _spans:
		var phase := (elapsed + int(s.zone) * 139) % 900
		var open := Crossing.broken(s.zone, elapsed, forces)
		var warned := announcing or (_mods & Rules.BREAKAWAY and phase >= 570 and elapsed >= 120)
		s.markers.visible = warned or open
		if open:
			opens |= 1 << (int(s.zone) - 1)
			var fall := (tick - int(state.start)) / 60.0 if name_id == "bridge" else (phase - 750) / 60.0
			s.beams.visible = fall < 1.45
			s.beams.position = s.base.position - Vector3.UP * 10.0 * fall * fall
			s.beams.rotation.z = fall * 1.32
		else:
			if warned:
				warnings |= 1 << (int(s.zone) - 1)
			s.beams.hide()
		if _models.has(name_id) or name_id != _last:
			_move(s, name_id, elapsed, forces, open)
	_last = name_id
	if _material and (_open != opens or _warning != warnings):
		_open = opens
		_warning = warnings
		var cuts := PackedFloat32Array()
		cuts.resize(8)
		for s in _spans:
			var bit := 1 << (int(s.zone) - 1)
			cuts[int(s.zone) - 1] = s.mid * 2.8 * (-1 if warnings & bit else (1 if opens & bit else 0))
		# Weather can own the outer, race-specific copy of this material.
		var active := _surface.get_active_material(0) as ShaderMaterial
		if active:
			active.set_shader_parameter("faults", cuts)
			active.set_shader_parameter("breaking", bool(opens | warnings))


func _move(item: Dictionary, key: String, elapsed: int, mods: int, open: bool) -> void:
	if item.pieces.is_empty():
		return
	var age := (elapsed + 37 * int(item.zone)) % 180
	var side := Crossing.direction(item.zone)
	var models: Array = _models.get(key, [])
	item.target.visible = key == "fridge" and age < 66 and not open
	for i in 3:
		var body: MeshInstance3D = item.pieces[i]
		body.visible = not open and i < models.size()
		if not body.visible:
			continue
		if body.mesh != models[i]:
			body.mesh = models[i]
			SurfaceFinish.added(self, body)
		body.position.x = side * Crossing.offset(age, i, mods)
		body.rotation.y = PI if side < 0.0 else 0.0
		body.position.y = 0.0
		if key == "fridge":
			var t := age / 66.0
			body.position.y = maxf(0., 16.0 * (1.0 - t * t)) + maxf(0., (age - 145) * .58)
		elif key == "herd":
			body.position.y = absf(sin(elapsed * .18 + i)) * .19


func _exit_tree() -> void:
	if is_instance_valid(_surface) and _surface.material_override == _material:
		_surface.material_override = _prior
