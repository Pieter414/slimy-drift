extends Node3D
## Visuals consume public snapshot values only. A bounty or a planned trap
## belongs on the private HUD and never appears here or in an exported replay.
const Props := preload("res://client/world/road_props.gd")
const Road := preload("res://client/driving/road_events.gd")
const Boss := preload("res://client/world/pursuer.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const COLORS := [Props.MINT, Props.ROSE, Props.HONEY, Props.PLUM, Color("57c4ff")]
const MAX_LINKS := 40
var _track: Dictionary
var _event := ""
var _boss: Boss
var _links: MultiMesh
var _crown: MeshInstance3D
var _passenger: Mesh
var _pad: Mesh
var _tags := {}
var _waiting: Array[Node3D] = []
var _icons: Array[Mesh] = []
var _echo_paints: Array[StandardMaterial3D] = []
var _segments := {}


func _part(shape: Mesh, label: String, layer := 1) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = shape
	part.layers = layer
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	if label != "PastLap":
		SurfaceFinish.added(self, part)
	return part


func build(event: String, track: Dictionary, kind: String) -> void:
	_event = event
	_track = track
	match event:
		"boss":
			_boss = Boss.new()
			add_child(_boss)
			_boss.build(kind, track)
		"chained":
			_make_links()
		"kiri":
			_passenger = Props.passenger()
			var stop := Props.stop(true)
			var exit := Props.stop(false)
			for gate in [1, 3, 5, 7]:
				var pickup: bool = gate % 4 == 1
				# Set the speed sign just before the hoop. On a sloped left
				# turn a sign at the gate is hidden behind the glowing ring.
				var pose := Road.path_pose(track, gate / 8. - 3.51 / track.distance)
				pose.origin -= pose.basis.x * (track.half_width + 1.618)
				_part(stop if pickup else exit, "Halte").transform = pose
				if pickup:
					var passenger := _part(_passenger, "Waiting")
					passenger.transform = pose.translated_local(Vector3(0., .28, .214))
					passenger.rotate_y(.466)
					_waiting.append(passenger)
		"sabotage":
			_pad = Props.spring_pad()
		"crown":
			_crown = _part(Props.crown(), "Crown")
		"convoy":
			for job in range(1, 4):
				_icons.append(Props.shield(job))
		"haunted":
			for i in 4:
				var paint := StandardMaterial3D.new()
				paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
				paint.albedo_color = Color(COLORS[(i + 4) % 5].darkened(.16), .516)
				paint.emission_enabled = true
				paint.emission = paint.albedo_color
				paint.emission_energy_multiplier = .244
				paint.rim_enabled = true
				paint.rim = .9
				_echo_paints.append(paint)
	SurfaceFinish.watch(self)


func sync(frame: Dictionary, fleet: Node3D) -> void:
	var tick: int = frame.get("render_tick", frame.tick)
	var cars: Array = frame.cars
	if cars.is_empty():
		return
	match _event:
		"boss":
			_boss.update(tick, cars[0])
		"chained":
			_draw_links(cars, fleet)
		"kiri":
			for i in _waiting.size():
				_waiting[i].rotation.z = sin(tick * .063 + i) * .125
			for s in cars:
				_accessory(s, tick, fleet)
		"convoy":
			for s in cars:
				_accessory(s, tick, fleet)
		"haunted":
			for s in cars:
				_ghosts(s, fleet)
		"sabotage":
			for s in cars:
				_trap(s, tick)
		"crown":
			_move_crown(cars, tick, fleet)


func _accessory(s: Dictionary, tick: int, fleet: Node3D) -> void:
	var id: int = s.id
	var vehicle: Node3D = fleet.vehicles[id]
	var job := int(s.get("job", 0))
	if id not in _tags:
		var model := _passenger if _event == "kiri" else _icons[clampi(job - 1, 0, 2)]
		_tags[id] = _part(model, "Badge", fleet.layers[id])
	var tag: MeshInstance3D = _tags[id]
	tag.visible = vehicle.visible and not fleet.invisible and s.finish_ms == 0 and job > 0
	if _event == "kiri":
		tag.visible = tag.visible and job == 1
		if tag.visible:
			tag.transform = vehicle.transform.translated_local(Vector3(-.255, 1.761 + absf(sin(tick * .19)) * .047, 1.034))
			tag.rotate_object_local(Vector3.BACK, clampf(s.steer * .38 + s.crash * .56, -.619, .619))
	elif tag.visible:
		tag.transform = vehicle.transform.translated_local(Vector3(0., vehicle.tag_height() + .319 + .075 * sin(tick * .08), 0.))
		tag.rotate_object_local(Vector3.UP, sin(tick * .075) * .306)


func _move_crown(cars: Array, tick: int, fleet: Node3D) -> void:
	var holder := cars.find_custom(func(s): return s.get("job", 0) == 1)
	if holder >= 0:
		var id: int = cars[holder].id
		var car: Node3D = fleet.vehicles[id]
		_crown.layers = fleet.layers[id]
		_crown.transform = car.transform.translated_local(Vector3.UP * (car.tag_height() + .1))
	else:
		_crown.layers = 1
		_crown.transform = Road.crown_pose(_track, tick).translated_local(Vector3.UP * 1.21)
		_crown.scale = Vector3.ONE * 1.741
	_crown.position.y += sin(tick * .082) * .119
	_crown.rotate_object_local(Vector3.UP, tick * .035)


func _trap(s: Dictionary, tick: int) -> void:
	var id: int = s.id
	var gate := int(s.get("job", 0))
	var lane := int(s.get("meter", 0))
	if gate < 1 or gate > 7 or lane not in [1, 2]:
		if id in _tags:
			_tags[id].hide()
		return
	if id not in _tags:
		_tags[id] = _part(_pad, "SpringPad")
	var pad: Node3D = _tags[id]
	pad.show()
	pad.transform = Road.trap(_track, gate, lane)
	var i: int = gate * (_track.path.size() / 8)
	var slope := atan2(_track.heights[i + 1] - _track.heights[i - 1], _track.path[i + 1].distance_to(_track.path[i - 1]))
	pad.rotate_object_local(Vector3.RIGHT, slope)
	if lane == 1:
		pad.rotate_object_local(Vector3.UP, PI)
	var left := maxi(0, int(s.get("until", 0)) - tick)
	# A compressed spring stays dark and flat while it rearms.
	var rise := 1. + .221 * sin(tick * .208) if not left else .223 + maxf(0., left - 157.) * .32
	pad.scale = Vector3(1., rise, 1.)


func _make_links() -> void:
	var mesh := TorusMesh.new()
	mesh.ring_segments = 5
	mesh.rings = 10
	mesh.inner_radius = .127
	mesh.outer_radius = .223
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .331
	mesh.material = material
	_links = MultiMesh.new()
	_links.transform_format = MultiMesh.TRANSFORM_3D
	_links.use_colors = true
	_links.mesh = mesh
	_links.instance_count = MAX_LINKS * 6
	_links.visible_instance_count = 0
	var rope := MultiMeshInstance3D.new()
	rope.multimesh = _links
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope)


func _draw_links(cars: Array, fleet: Node3D) -> void:
	var count := 0
	for i in range(1, cars.size()):
		var a: Dictionary = cars[i - 1]
		var b: Dictionary = cars[i]
		var team := int(a.get("job", 0))
		if not team or team != b.get("job", 0) or a.finish_ms != 0 or b.finish_ms != 0:
			continue
		var p: Vector3 = fleet.vehicles[a.id].position + Vector3.UP * 1.173
		var q: Vector3 = fleet.vehicles[b.id].position + Vector3.UP * 1.173
		var span := q - p
		var length := span.length()
		if length < .33:
			continue
		var n := clampi(ceili(length * 2.046), 2, MAX_LINKS)
		var heat := maxi(int(a.get("meter", 0)), int(b.get("meter", 0))) * .01
		var tint: Color = COLORS[posmod(team - 1, 5)].lerp(Color("ff4324"), heat)
		var sag := clampf((8.6 - length) * .2, 0, .71)
		var last := p
		for j in n:
			if count >= _links.instance_count:
				break
			var u := (j + 1.) / n
			var end := p + span * u - Vector3.UP * (sag * sin(PI * u))
			var edge := end - last
			if edge.length_squared() > .0001:
				var up := Vector3.RIGHT if absf(edge.normalized().y) > .974 else Vector3.UP
				var rotation := Basis.looking_at(edge, up) * Basis(Vector3.BACK, (.173 if not j % 2 else 1.744))
				var joint := Transform3D(rotation, (end + last) * .5)
				_links.set_instance_transform(count, joint.scaled_local(Vector3(1., 1., (edge.length() + .167) / .412)))
				_links.set_instance_color(count, tint if j % 2 else tint.lightened(.43))
				count += 1
			last = end
	_links.visible_instance_count = count


func _ghosts(s: Dictionary, fleet: Node3D) -> void:
	var id: int = s.id
	var original: Node3D = fleet.vehicles[id]
	var poses: Array = s.get("echoes", [])
	if id not in _tags:
		_tags[id] = []
	var pack: Array = _tags[id]
	for i in mini(4, maxi(pack.size(), poses.size())):
		if i >= pack.size():
			# Reuse baked car meshes without instancing suspension, effects
			# or another co-driver for every recorded lap.
			var shell: MeshInstance3D = original.get_node("RunningGear/Chassis")
			var ghost := _part(shell.mesh, "PastLap")
			ghost.material_override = _echo_paints[i]
			var tires := MultiMeshInstance3D.new()
			tires.multimesh = original.get_node("RunningGear/Wheels").multimesh
			tires.material_override = _echo_paints[i]
			tires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ghost.add_child(tires)
			pack.append(ghost)
		var model: MeshInstance3D = pack[i]
		model.visible = i < poses.size()
		if not model.visible:
			continue
		var pose: Array = poses[i]
		var p := Vector3(pose[0], pose[1], pose[2])
		var key := id * 4 + i
		var ground: Dictionary = fleet.surface.sample(Vector2(p.x, p.z), _segments.get(key, -1), p.y)
		_segments[key] = ground.segment
		var heading := Basis(Vector3.UP, pose[3])
		var normal := Vector3(-ground.tangent.x * ground.slope, 1., -ground.tangent.y * ground.slope).normalized()
		if absf(ground.height - p.y) < 1.:
			heading = Basis.looking_at(-heading.z.slide(normal), normal)
			p.y = ground.height + .025
		var jump := p.distance_squared_to(model.position) > 36.
		model.transform = Transform3D(heading, p).scaled_local(original.scale)
		if jump:
			model.reset_physics_interpolation()
