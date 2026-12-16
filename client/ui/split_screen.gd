extends Control
## One world and one simulation. Only the per-seat lenses, instruments and
## checkpoint material vary. Root audio stays on the primary chase camera.
const Chase := preload("res://client/driving/chase_camera.gd")
const Fleet := preload("res://client/driving/fleet.gd")
const Dash := preload("res://client/ui/split_hud.gd")
const FinishCard := preload("res://client/ui/finish_card.gd")
const UI := preload("res://client/ui/widgets.gd")
# Scenery occupies bit 0 and the ten cars use bits 1–10. Reserve the top
# five visibility bits for P1–P4 and the normal single-screen checkpoint.
const GATE_BIT := 15
const SHARED_LAYERS := (1 << GATE_BIT) - 1
const SEAM := 4.0


class DriverView extends TextureRect:
	var id: int
	var target := 0
	var gate := -1
	var lens := Chase.new()
	var screen := SubViewport.new()
	var dash := Dash.new()
	var finish := FinishCard.new()
	var rings := MeshInstance3D.new()

	func create(index: int, original: MeshInstance3D) -> void:
		var layer := 1 << (GATE_BIT + index)
		name = "Driver%d" % id
		mouse_filter = MOUSE_FILTER_IGNORE
		expand_mode = EXPAND_IGNORE_SIZE
		clip_contents = true
		screen.name = "View"
		screen.set_disable_input(true)
		screen.add_to_group(&"race_resolution")
		screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(screen)
		# With own_world_3d left off the circuit, cars, effects and lighting
		# come from the containing viewport. Don't rebuild them per driver.
		lens.name = "Chase"
		lens.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
		lens.mode_override = Profile.camera
		lens.cull_mask = SHARED_LAYERS | layer
		screen.add_child(lens)
		lens.make_current()
		texture = screen.get_texture()
		add_child(dash)
		add_child(finish)
		rings.name = "RingsP%d" % id
		rings.mesh = original.mesh
		rings.material_override = original.material_override.duplicate()
		rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rings.transform = original.transform
		rings.layers = layer
		rings.hide()
		original.get_parent().add_child(rings)

	func follow(
		driver: Dictionary, view: Dictionary, frame: Dictionary, delta: float,
		rear: bool, fleet: Fleet, track: Dictionary
	) -> void:
		target = view.id
		var car: Node3D = fleet.vehicles[target]
		var road: Dictionary = fleet.road[target]
		var focus := car.global_position
		if view.fall > 0:
			focus += car.global_basis.y * Fleet.CENTER_HEIGHT
		lens.follow(fleet.presented(view), focus, road.grade, delta, rear, frame.cars, fleet)
		if not frame.get("event", "") in ["arena", "seek"]:
			lens.limit_to_road(track, road.segment)
		var next := int(view.gate) if view.finish_ms == 0 else -1
		if frame.get("event", "") in ["arena", "seek"]:
			next = -1
		elif next >= 0 and view.get("opposite", false):
			next = posmod(-next, 8)
		if next != gate:
			gate = next
			rings.material_override.set_shader_parameter("next_gate", gate)
		dash.sync(driver, view, frame, road, delta)
		if view.finish_ms > 0 or finish.active:
			var title: String = "P%d   FINISH" % dash._seat if driver.id == target else dash._names[target]
			finish.follow(fleet.finish_shot(target), view, title, false)
			dash.visible = not finish.active


var _views: Array[DriverView] = []
var _track: Dictionary
var _fleet: Fleet
var _original: MeshInstance3D
var _original_layers := 1
var _root_view: Viewport
var _root_disabled := false
var _drivers := {}


func _ready() -> void:
	name = "SplitScreen"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	visibility_changed.connect(_sync_visibility)


func setup(
	circuit: Node3D, fleet: Node3D, track: Dictionary, players: Array[Dictionary],
	count: int, laps: int, mods := 0
) -> void:
	assert(count >= 2 and count <= 4 and count <= players.size() and _views.is_empty())
	_track = track
	_fleet = fleet
	_root_view = get_viewport()
	_root_disabled = _root_view.disable_3d
	_original = circuit.find_child("CheckpointRings", true, false)
	_original_layers = _original.layers
	for index in count:
		var view := DriverView.new()
		view.id = players[index].id
		add_child(view)
		view.create(index, _original)
		view.dash.setup(index, track, players, laps, mods)
		_views.append(view)
	_fleet.hit.connect(_hit)
	_fleet.landed.connect(_hit.bind(true))
	Profile.changed.connect(_quality)
	_quality()
	_layout()
	_sync_visibility()


func _quality() -> void:
	for view in _views:
		view.screen.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][Profile.quality]


func _layout() -> void:
	if _views.is_empty() or not size.x or not size.y:
		return
	# Canvas coordinates remain stable as the window scales. Size the 3D
	# targets in physical pixels before Profile applies dynamic resolution.
	var scale_px := get_viewport().get_screen_transform().get_scale()
	var half := ((size - Vector2.ONE * SEAM) * 0.5).floor()
	var tail := size - half - Vector2.ONE * SEAM
	for i in _views.size():
		var view := _views[i]
		var wide := _views.size() == 2 or (_views.size() == 3 and i == 0)
		var lower := i >= _views.size() / 2
		var right := not wide and i == _views.size() - 1
		if _views.size() == 4:
			right = i % 2 == 1
		view.position = Vector2(half.x + SEAM if right else 0, half.y + SEAM if lower else 0)
		var width := size.x if wide else (tail.x if right else half.x)
		view.size = Vector2(width, tail.y if lower else half.y)
		view.screen.size = Vector2i((view.size * scale_px).round()).max(Vector2i(2, 2))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.INK)


func _sync_visibility() -> void:
	if _root_view:
		_activate(is_visible_in_tree())


func _activate(enabled: bool) -> void:
	# Suppress the redundant fifth world pass only while the race tiles cover
	# it. A replay, the podium, or a return to menu restores the original.
	_root_view.disable_3d = enabled or _root_disabled
	if is_instance_valid(_original):
		_original.layers = (1 << 19) if enabled else _original_layers
	for view in _views:
		if is_instance_valid(view.rings):
			view.rings.visible = enabled
		view.screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED


func _exit_tree() -> void:
	if not _root_view:
		return
	_activate(false)
	for view in _views:
		if is_instance_valid(view.rings):
			view.rings.queue_free()
	_root_view = null


func cycle_camera(index: int) -> void:
	if index < 0 or index >= _views.size():
		return
	var view := _views[index]
	view.lens.mode_override = (view.lens.mode_override + 1) % 4
	view.dash.announce_camera(view.lens.mode_override)


func _hit(id: int, power: float, landing := false) -> void:
	for view in _views:
		if view.target == id:
			view.lens.hit(power, Vector3.UP if landing else _fleet.vehicles[id].impact_direction)


func connection_labels(links: Array[String]) -> void:
	for i in _views.size():
		_views[i].dash.connection = links[i]


func set_objective(index: int, driver: int, cue: String, target: int) -> void:
	if _views[index].id == driver:
		_views[index].dash.private_objective = cue
		_views[index].dash.private_target = target


func following(id: int) -> bool:
	for view in _views:
		if view.target == id:
			return true
	return false


func finishing() -> bool:
	for view in _views:
		if view.finish.active:
			return true
	return false


func tick(frame: Dictionary, dt: float, rear: Array[bool]) -> void:
	# Finishing one seat does not stop any other. Follow the frontmost
	# remaining driver without changing the finisher's result or controls.
	var leader := {}
	for car in frame.cars:
		_drivers[car.id] = car
		if car.finish_ms == 0 and (leader.is_empty() or car.place < leader.place):
			leader = car
	for i in _views.size():
		var view := _views[i]
		var driver: Dictionary = _drivers[view.id]
		var target := driver
		if driver.finish_ms != 0:
			if _fleet.finish_shot(view.target):
				target = _drivers[view.target]
			elif not leader.is_empty():
				target = leader
		view.follow(driver, target, frame, dt, rear[i] if i < rear.size() else false, _fleet, _track)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	for view in _views:
		if view.target:
			view.dash.project_tags(view.lens, _fleet.vehicles, view.target)
