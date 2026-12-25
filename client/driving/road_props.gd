extends Node3D
## Shared physical litter, repair pads and narrowing road paint. Every
## camera sees the same objects, with at most two live items per car.
const Geometry := preload("res://client/world/geometry.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const RoadPath := preload("res://client/world/circuit_path.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const Rules := preload("res://client/game/rules.gd")
const INK := Color("272142")
const MINT := Color("21f2bd")
const HONEY := Color("ffbe23")
const MILK := Color("fffdeb")

var _meshes: Dictionary[int, Mesh] = {}
var _debris: Dictionary[int, MeshInstance3D] = {}
var _trails: Dictionary[int, MeshInstance3D] = {}
var _road: MeshInstance3D
var _original: Material
var _paint: ShaderMaterial
var _ground: Surface
var _stage := -1
var _count: int


func setup(mods: int, players: Array, track: Dictionary, circuit: Node3D, surface: Surface) -> void:
	_ground = surface
	if mods & Rules.PADS:
		_meshes[1] = _bumper()
		if track.has("points"):
			_service_pads(RoadPath.new(track))
	if mods & Rules.CARGO:
		_meshes[2] = _crate()
	if mods & Rules.SLIME:
		_meshes[3] = _slick()
	if mods & Rules.SHRINKING and circuit:
		_road = circuit.get_node_or_null("Scenery/Surface")
		if _road and _road.get_active_material(0) is ShaderMaterial:
			# The baked surface may be shared by another race or preview.
			# Weather can layer its own runtime copy over this one.
			_original = _road.material_override
			_paint = _road.get_active_material(0).duplicate()
			_road.material_override = _paint
	if track.has("path"):
		_count = track.path.size()
	for player in players:
		if mods & (Rules.DAMAGE_MASK | Rules.CARGO):
			_debris[player.id] = _item("Debris%d" % player.id)
		if mods & Rules.SLIME:
			_trails[player.id] = _item("Slime%d" % player.id)
	SurfaceFinish.watch(self)


func _exit_tree() -> void:
	if _paint:
		_paint.set_shader_parameter("lane_ratio", 1.0)
		if is_instance_valid(_road) and _road.material_override == _paint:
			_road.material_override = _original


func _item(label: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	item.hide()
	add_child(item)
	return item


func cut() -> void:
	for item in _debris.values():
		item.hide()
	for item in _trails.values():
		item.hide()
	_stage = -1


func sync(frame: Dictionary) -> void:
	var stage := 0
	for state in frame.cars:
		stage = maxi(stage, mini(4, maxi(int(state.get("narrow", 0)), int(state.get("lap", 1)) - 1)))
		if _debris.has(state.id):
			_sync_debris(_debris[state.id], state)
		if _trails.has(state.id):
			_sync_trail(_trails[state.id], state)
	if stage != _stage and is_instance_valid(_road):
		var paint := _road.get_active_material(0) as ShaderMaterial
		if paint:
			paint.set_shader_parameter("lane_ratio", Rules.lane_ratio({"narrow": stage}))
			_stage = stage


func _sync_debris(item: MeshInstance3D, state: Dictionary) -> void:
	var source: Array = state.get("debris", [])
	if source.is_empty() or state.get("finish_ms", 0) != 0 or not _meshes.has(int(source[0])):
		item.hide()
		return
	var point := Vector3(source[1], source[2], source[3])
	if not item.visible or item.position != point or item.mesh != _meshes[int(source[0])]:
		item.mesh = _meshes[int(source[0])]
		SurfaceFinish.added(self, item)
		item.position = point
		item.rotation.y = state.id * 1.715
		item.show()
	# Shrink through the final quarter-second instead of popping out.
	var age := float(source[4])
	item.scale = Vector3.ONE * clampf(age / 15.0, 0.05, 1.0)


func _sync_trail(item: MeshInstance3D, state: Dictionary) -> void:
	var source: Array = state.get("trail", [])
	if source.is_empty() or state.get("finish_ms", 0) != 0:
		item.hide()
		return
	var point := Vector3(source[0], source[1], source[2])
	if not item.visible or item.get_meta("start", Vector3.INF) != point:
		item.mesh = _meshes[3]
		SurfaceFinish.added(self, item)
		var dir := Vector3(source[3], 0, source[4]).normalized()
		var last := point + dir * 7.0
		if _ground and _count > 0:
			# Tilt each slick to the road once, without resampling the
			# entire course on every rendering frame.
			var hint := posmod(floori(float(state.get("progress", 0.0)) * _count), _count)
			var a := _ground.sample(Vector2(point.x, point.z), hint, point.y)
			point.y = a.height
			last.y = _ground.height_at(Vector2(last.x, last.z), a.segment)
			last.y = clampf(last.y, point.y - 3.0, point.y + 3.0)
		var along := point.direction_to(last)
		var right := Vector3.UP.cross(along).normalized()
		item.transform = Transform3D(Basis(right, along.cross(right), along), point.lerp(last, 0.45) + Vector3.UP * 0.055)
		item.set_meta("start", Vector3(source[0], source[1], source[2]))
		item.show()
	item.scale = Vector3(clampf(float(source[5]) / 15.0, 0.05, 1.0), 1.0, 1.0)


static func _bumper() -> Mesh:
	var g := Geometry.new()
	g.box(Vector3(0, .23, 0), Vector3(1.86, .34, .28), INK)
	g.box(Vector3(0, .34, 0), Vector3(1.93, .15, .32), Color("e5ecff"))
	g.box(Vector3(0, .23, -.16), Vector3(.55, .22, .06), HONEY)
	for side in [-1, 1]:
		g.box(Vector3(.84 * side, .22, .17), Vector3(.18, .26, .49), INK)
		g.box(Vector3(.74 * side, .18, -.15), Vector3(.23, .12, .05), Color("ff6362"))
	return g.mesh()


static func _crate() -> Mesh:
	var g := Geometry.new()
	g.box(Vector3(0, .49, 0), Vector3(1.0, .96, 1.0), Color("be6426"))
	for side: int in [-1, 1]:
		var z := float(side) * .505
		for y in [.13, .42, .71]:
			g.box(Vector3(0, y, z), Vector3(.91, .23, .05), HONEY)
		g.box(Vector3(z, .49, 0), Vector3(.06, .94, .91), HONEY)
		g.box(Vector3(0, .49, z * 1.08), Vector3(1.25, .16, .05), MILK, Basis(Vector3.BACK, .73))
	for x in [-.47, .47]:
		for z in [-.47, .47]:
			g.box(Vector3(x, .51, z), Vector3(.12, 1.02, .12), Color("95442b"))
	g.box(Vector3(0, 1.0, 0), Vector3(1.0, .05, 1.0), HONEY)
	g.box(Vector3(0, 1.03, 0), Vector3(.26, .04, 1.0), MILK)
	return g.mesh()


static func _slick() -> Mesh:
	var g := Geometry.new()
	for part in [Vector3(.11, 0, -1.6), Vector3(-.18, .02, 1.2)]:
		g.column(part, .035, 1.08, 1.01, Color("43de75"), 12, Vector3.ZERO, Vector3(1, 1, 2.16))
		g.column(part + Vector3(.48, .042, -.15), .025, .19, .13, Color("d7ff80"), 9, Vector3.ZERO, Vector3(1, 1, 4))
	for pin in [Vector3(-.97, 0, -2.9), Vector3(1.2, 0, .3), Vector3(-.87, 0, 3.2)]:
		g.column(pin, .05, .24, .21, MINT)
	return g.mesh(true)


func _service_pads(path: RoadPath) -> void:
	var g := Geometry.new()
	for gate in 8:
		var index := gate * (path.count / 8)
		for side: int in [-1, 1]:
			var inner := (path.half_width - .13) * side
			var outer := (path.half_width + 2.46) * side
			for step in range(index - 2, index + 2):
				var a := path.at(step, inner, .055)
				var b := path.at(step + 1, inner, .055)
				var c := path.at(step + 1, outer, .055)
				var d := path.at(step, outer, .055)
				if side == 1:
					g.quad(a, b, c, d, MINT)
				else:
					g.quad(d, c, b, a, MINT)
				g.beam(a, b, .13, .06, INK)
				g.beam(c, d, .13, .06, INK)
				if step == index - 2:
					g.beam(a, d, .16, .065, MILK)
				if step == index + 1:
					g.beam(b, c, .16, .065, MILK)
			var pole := path.at(index, (path.half_width + 2.85) * side)
			var basis := Basis(path.right[index], Vector3.UP, -path.forward(index))
			g.box(pole + Vector3.UP * 1.1, Vector3(.13, 2.5, .13), INK, basis)
			var sign_point := pole + Vector3.UP * 2.2
			g.box(sign_point, Vector3(1.28, 1.28, .17), INK, basis)
			g.box(sign_point, Vector3(1.12, 1.12, .20), MINT, basis)
			g.box(sign_point, Vector3(.83, .28, .26), INK, basis)
			g.box(sign_point, Vector3(.28, .83, .26), INK, basis)
	g.attach(self, "ServicePads", false, true)
