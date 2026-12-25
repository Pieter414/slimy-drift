extends Control
## Synchronized views of one scene and one tape clock. Only the right camera
## has its own follow state. Selecting a new left driver never duplicates it.
const Chase := preload("res://client/driving/chase_camera.gd")
const UI := preload("res://client/ui/widgets.gd")
var primary := Camera3D.new()
var secondary := Chase.new()
var other := 0
var _ports: Array[SubViewport] = []
var _panels: Array[TextureRect] = []
var _labels: Array[Label] = []


func setup(source: Camera3D) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	secondary.mode_override = 0
	for camera: Camera3D in [primary, secondary]:
		var port := SubViewport.new()
		port.world_3d = source.get_world_3d()
		port.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		Profile.Pipeline.viewport(port, Profile)
		Profile.Pipeline.camera(camera, Profile)
		add_child(port)
		_ports.append(port)
		port.add_child(camera)
		camera.make_current()
		var picture := TextureRect.new()
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		picture.texture = port.get_texture()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		add_child(picture)
		_panels.append(picture)
		var label := UI.label("", 18, true, UI.PAPER)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_stylebox_override("normal", UI.shape(UI.INK, 10, 0, 7))
		picture.add_child(label)
		_labels.append(label)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if _ports.is_empty():
		return
	var safe := Profile.safe_insets(self)
	var half := Vector2(floorf(size.x * .5) - 2., size.y).max(Vector2(4., 4.))
	var scale_factor := minf(1., (422. if Profile.handheld else 810.) / half.y)
	for i in 2:
		_ports[i].size = Vector2i(half * scale_factor).max(Vector2i(2, 2))
		_panels[i].position.x = 0. if i == 0 else size.x - half.x
		_panels[i].size = half
		var room := half.x - (403. + safe.x if i == 0 else 22. + safe.z)
		_labels[i].visible = room >= 110.
		_labels[i].size = Vector2(clampf(room, 110., 280.), 40.)
		_labels[i].position = Vector2(half.x - _labels[i].size.x - (12. if i == 0 else 12. + safe.z), safe.y + 10.)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.INK)


func choose(cars: Array, focus_id: int, advance := false) -> void:
	var slot := cars.find_custom(func(s): return s.id == other)
	if slot < 0:
		slot = cars.find_custom(func(s): return s.id == focus_id)
	if advance or other == focus_id or other == 0:
		for i in cars.size():
			slot = (slot + 1) % cars.size()
			if cars[slot].id != focus_id:
				other = cars[slot].id
				break


func update_views(director: Control, dt: float, cut: bool) -> void:
	var source: Camera3D = director._lens
	primary.global_transform = source.global_transform
	primary.near = source.near
	primary.far = source.far
	primary.fov = source.fov
	primary.cull_mask = source.cull_mask
	var cars: Array = director._frame.cars
	for car in cars:
		if car.id not in [other, director.focus_id()]:
			continue
		var i := int(car.id == other)
		var speed := roundi(3.6 * Vector2(car.vx, car.vz).length())
		_labels[i].text = "  %d km/h   ·   %s" % [speed, director._roster[car.id].name]
		if i == 0:
			continue
		var road: Dictionary = director._fleet.road[car.id]
		var lead: Node3D = director._fleet.vehicles[car.id]
		if cut:
			secondary.reset_follow()
		secondary.follow(car, lead.global_position, road.grade, dt, false, cars, director._fleet)
		if director._tape.event not in ["arena", "seek"]:
			secondary.limit_to_road(director._tape.track, road.segment)
	if cut:
		primary.reset_physics_interpolation()
		secondary.reset_physics_interpolation()
