extends TextureRect
## The still and animated trace are cheap to page through. Only Play builds
## one actual diorama. Dropping the child cancels in-flight workshop builds.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Vistas := preload("res://client/world/vistas.gd")
const Circuit := preload("res://client/world/circuit.gd")
var _trace := Trace.new()
var _track: Dictionary
var _flight: Flight
var _caption := UI.centered(UI.label("Loading flyover…", 18, true, UI.PAPER))


class Trace extends Control:
	# Static strokes are cached by CanvasItem. Move only the timing dot.
	const WIDTH := 143.
	const HEIGHT := 112.
	var _line := PackedVector2Array()
	var _jumps := PackedVector2Array()
	var _gates := PackedVector2Array()
	var _hazards := PackedVector2Array()
	var _marker := Panel.new()
	var _phase := 0.
	var _back := UI.shape(Color(UI.NIGHT, .89), 14)

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_BOTTOM_RIGHT)
		offset_left = -WIDTH - 8.
		offset_top = -HEIGHT - 8.
		offset_right = -8.
		offset_bottom = -8.
		_marker.mouse_filter = MOUSE_FILTER_IGNORE
		_marker.size = Vector2(14, 14)
		_marker.add_theme_stylebox_override("panel", UI.shape(UI.HONEY, 7, 2))
		add_child(_marker)
		visibility_changed.connect(_active)
		_active()

	func _active() -> void:
		set_process(is_visible_in_tree() and not Profile.reduced_motion)

	func build(course: Dictionary) -> void:
		var path: PackedVector2Array = course.path
		var bounds := Rect2(path[0], Vector2.ZERO)
		for p in path:
			bounds = bounds.expand(p)
		var ratio := minf((WIDTH - 22.) / bounds.size.x, (HEIGHT - 22.) / bounds.size.y)
		var origin := Vector2(WIDTH, HEIGHT) * .5 - bounds.get_center() * ratio
		_line.clear()
		_jumps.clear()
		_gates.clear()
		_hazards.clear()
		for hazard: Dictionary in course.get("hazards", []):
			_hazards.append(origin + path[int(hazard.index)] * ratio)
		for i in range(0, path.size(), maxi(1, floori(path.size() / 200.))):
			_line.append(origin + path[i] * ratio)
		_line.append(_line[0])
		for index in course.ramps:
			_jumps.append(origin + path[index] * ratio)
		for i in 8:
			_gates.append(origin + path[floori(i * path.size() / 8.)] * ratio)
		_phase = 0.
		_process(0.)
		_active()
		queue_redraw()

	func _process(dt: float) -> void:
		if _line.size() > 1:
			_phase = fposmod(_phase + dt / 12., 1.)
			var i := _phase * (_line.size() - 1)
			_marker.position = _line[int(i)].lerp(_line[int(i) + 1], i - floorf(i)) - _marker.size * .5

	func _draw() -> void:
		if _line.size() > 1:
			draw_style_box(_back, Rect2(Vector2.ZERO, size))
			draw_polyline(_line, UI.PAPER, 2.5, true)
			for p in _gates:
				draw_circle(p, 2.8, UI.MINT, true, -1., true)
			for p in _jumps:
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(0, -5), p + Vector2(4, 3), p + Vector2(-4, 3),
				]), UI.HONEY)
			for p in _hazards:
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(0, -4), p + Vector2(4, 0), p + Vector2(0, 4), p + Vector2(-4, 0),
				]), UI.CORAL)


class Flight extends SubViewportContainer:
	var _camera := Camera3D.new()
	var _shots: Array
	var _time := 0.
	var _scene := Circuit.new()
	var _screen := SubViewport.new()

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		set_process(false)
		stretch = true
		stretch_shrink = 2 if Profile.handheld and size.x > 420. else 1
		mouse_filter = MOUSE_FILTER_IGNORE
		_screen.own_world_3d = true
		_screen.audio_listener_enable_3d = false
		_screen.handle_input_locally = false
		add_child(_screen)
		_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_screen.add_child(_camera)
		_screen.add_child(_scene)
		Vistas.configure_lens(_camera)

	func play(track: Dictionary) -> void:
		# Paint the loading label before loading a bake on single-threaded Web.
		await get_tree().process_frame
		await get_tree().process_frame
		if is_queued_for_deletion() or not is_inside_tree():
			return
		var views := Vistas.shots(track.id, track.get("reverse", false), track)
		# In this small window start with a landmark before the aerial.
		_shots = [views[1], views[0], views[2]]
		var no_op := func(_title: String, _progress: float): pass
		await _scene.build_loading(track, 0, null, no_op)
		if not is_inside_tree() or is_queued_for_deletion():
			return
		_scene.set_quality(mini(Profile.quality, 1), 0, 0, 1)
		_process(0.)
		set_process(true)

	func _process(dt: float) -> void:
		_time = fposmod(_time + dt, 3. * _shots.size())
		var shot := floori(_time / 3.)
		var phase := fmod(_time, 3.) / 3.
		Vistas.aim(_camera, _shots[shot], lerpf(phase, smoothstep(0., 1., phase), .3))
		_scene.tick(roundi(_time * 60.), true)


func _ready() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_COVERED
	custom_minimum_size.y = 153.
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	accessibility_description = "Mint checkpoints, yellow jumps and coral hazards."
	add_child(_trace)
	_caption.add_theme_stylebox_override("normal", UI.shape(Color(UI.NIGHT, .9), 9, 0, 8))
	_caption.custom_minimum_size.x = 218.
	add_child(_caption)
	_caption.set_anchors_and_offsets_preset(PRESET_CENTER)
	_caption.hide()


func show_track(course: Dictionary) -> void:
	stop()
	_track = course
	visible = not course.is_empty()
	if visible:
		texture = Data.preview(course.id)
		_trace.build(course)
	else:
		texture = null


func play() -> void:
	if _flight or not _track:
		return
	_flight = Flight.new()
	_flight.hide()
	add_child(_flight)
	_trace.hide()
	_caption.show()
	var active := _flight
	await active.play(_track)
	if _flight == active and _flight and is_inside_tree():
		_caption.hide()
		_flight.show()


func stop() -> void:
	if _flight:
		_flight.hide()
		_flight.queue_free()
		_flight = null
	_caption.hide()
	_trace.show()
