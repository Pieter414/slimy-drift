extends Node3D
## Cosmetics only. Platform and obstacle sizes match Events.platform_surface.
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const RoadStage := preload("res://client/world/road_stage.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const INK := Color("372458")
const HONEY := Color("ffdb45")
var _disc: Node3D
var _lava: Node3D
var _event := ""
var _track: Dictionary
var _tags := {}
var _paints := {}
var _road_stage: RoadStage


func create(event: String, track: Dictionary) -> void:
	_event = event
	_track = track
	if event in ["boss", "chained", "kiri", "sabotage", "haunted", "convoy", "crown"]:
		_road_stage = RoadStage.new()
		add_child(_road_stage)
		_road_stage.build(event, track, Events.boss_kind(track.id))
		return
	if Events.platform(event):
		_disc = Node3D.new()
		_disc.position.y = Events.deck(track)
		add_child(_disc)
		_disc.scale = Vector3(Events.ring(event, 0), 1., Events.ring(event, 0))
		_cylinder(_disc, 1., 1.8, -.91, INK)
		_cylinder(_disc, 1., .36, -.20, Color("ff544d"))
		_cylinder(_disc, .963, .23, -.12, HONEY)
		_cylinder(_disc, .948, .16, -.08, Color("524188"))
		_cylinder(_disc, .71, .1, -.046, Color("694bb2"))
		_cylinder(_disc, .39, .08, -.034, Color("785cc4"))
		_cylinder(_disc, .34, .05, -.017, Color("524188"))
		for i in 32:
			var mark := _box(_disc, Vector3(.024, .025, .081), HONEY if i % 2 else Color.WHITE)
			mark.rotation.y = TAU * i / 32
			mark.position = mark.basis.z * .90
		if event == "seek":
			# A field of oversized toy drums with contrasting lids, bands
			# and knobs. Players can hide behind the exact physical radius.
			for i in 30:
				var center := Events.crate(i)
				var barrel := Node3D.new()
				barrel.position = Vector3(center.x, _disc.position.y, center.y)
				var tint: Color = [Color("6c55cb"), Color("ff5679"), Color("3bc9b0"), Color("008acb"), Color("fa884a")][i % 5]
				add_child(barrel)
				var h := 7. + 2.5 * (i % 3)
				_cylinder(barrel, 6.5, h, h * .5, tint)
				for y in [.45, h * .5, h - .45]:
					_cylinder(barrel, 6.7, .55, y, HONEY if y == h * .5 else INK)
				_cylinder(barrel, 6.4, .27, h, Color("fff6db"))
				_cylinder(barrel, 2., .82, h + .36, tint)
	if event == "lava":
		_lava = Node3D.new()
		add_child(_lava)
		for i in 26:
			var hot := _box(_lava, Vector3(1.2, 3.2, 1.1), [Color("ff332f"), Color("ff8337"), HONEY][i % 3])
			hot.position.x = (float(i % 13) - 6.) * 1.15
			hot.position.z = (i / 13) * 1.15
			hot.rotation.z = sin(i) * .15
		_lava.hide()
	SurfaceFinish.watch(self)


func _item(parent: Node3D, shape: Mesh, tint: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	if not _paints.has(tint):
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = .78
		_paints[tint] = material
	item.material_override = _paints[tint]
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	SurfaceFinish.added(self, item)
	return item


func _cylinder(parent: Node3D, radius: float, height: float, y: float, tint: Color) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.radial_segments = 80 if parent == _disc else 16
	shape.rings = 0
	shape.height = height
	var part := _item(parent, shape, tint)
	part.position.y = y
	return part


func _box(parent: Node3D, size: Vector3, tint: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _item(parent, shape, tint)


func _marker(job: int) -> Node3D:
	var tag := Node3D.new()
	add_child(tag)
	match _event:
		"potato":
			var potato := SphereMesh.new()
			potato.radius = .52
			potato.height = 1.4
			potato.radial_segments = 9
			potato.rings = 5
			_item(tag, potato, Color("e9943d")).rotation.z = .48
			for x in [-.14, .14]:
				_box(tag, Vector3(.08, .14, .12), INK).position = Vector3(x, .08, .47)
			_cylinder(tag, .19, .29, .72, Color("ff525c"))
		"cops":
			_box(tag, Vector3(1.55, .18, .46), INK)
			for side in [-1., 1.]:
				var beacon := _cylinder(tag, .32, .37, .22, Color("ff4162") if side < 0. else Color("42aaff"))
				beacon.position.x = side * .43
		"delivery":
			_box(tag, Vector3(1.28, .96, 1.03), Color("ffac4c"))
			_box(tag, Vector3(.19, .98, 1.06), Color("fff8df"))
			_box(tag, Vector3(1.3, .21, 1.05), Color("fff8df"))
		_:
			var tint: Color = [Events.MINT, Events.RED, HONEY, Color("81aaff"), Color("d793ff")][posmod(job - 1, 5)]
			var flag := _box(tag, Vector3(.62, .62, .62), tint)
			flag.rotation_degrees = Vector3(45, 0, 45)
	return tag


func sync(frame: Dictionary, fleet: Node3D, mods: int) -> void:
	if _road_stage:
		_road_stage.sync(frame, fleet)
		return
	var tick: int = frame.tick
	if _disc:
		var radius := Events.ring(_event, tick)
		_disc.scale = Vector3(radius, 1., radius)
		return
	if _lava:
		var front := ((tick - Events.GREEN) / 60. - 16.) / 360. * 1.7
		_lava.visible = front >= 0.
		var n: int = _track.path.size()
		var at := fposmod(front, 1.) * n
		var j := floori(at)
		var k := (j + 1) % n
		var a: Vector2 = _track.path[j]
		var b: Vector2 = _track.path[k]
		var p := a.lerp(b, at - j)
		_lava.position = Vector3(p.x, lerpf(_track.heights[j], _track.heights[k], at - j), p.y)
		_lava.rotation.y = atan2(a.x - b.x, a.y - b.y)
		for i in _lava.get_child_count():
			_lava.get_child(i).position.y = .28 + sin(tick * .12 + i) * .82
		return
	if _event not in ["teams", "tandem", "infection", "cops", "potato", "delivery"]:
		return
	for state in frame.cars:
		var id: int = state.id
		var car: Node3D = fleet.vehicles[id]
		var job := int(state.get("job", 0))
		if id not in _tags:
			_tags[id] = _marker(job)
			for part in _tags[id].get_children():
				part.layers = fleet.layers[id]
		var tag: Node3D = _tags[id]
		tag.visible = car.visible and not Rules.invisible(tick - Events.GREEN, mods) and state.finish_ms == 0
		if _event == "delivery":
			tag.visible = tag.visible and state.get("meter", 100) > 0
		elif _event == "cops":
			tag.visible = tag.visible and job == 2
		else:
			tag.visible = tag.visible and job > 0
		if tag.visible:
			tag.global_transform = car.global_transform
			var lift := .18 if _event == "cops" else .64 + sin(tick * .07) * .08
			tag.position += tag.basis.y * (car.tag_height() + lift - .21)
			if _event == "potato":
				tag.rotate_y(tick * .06)
